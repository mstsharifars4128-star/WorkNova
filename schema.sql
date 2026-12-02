-- Run this in Supabase SQL Editor. MVP schema with RLS.
create extension if not exists pgcrypto;
create table public.profiles (
 id uuid primary key references auth.users(id) on delete cascade,
 full_name text not null default '',
 role text not null default 'freelancer' check (role in ('freelancer','client','admin')),
 avatar_url text,
 bio text,
 created_at timestamptz not null default now()
);
create table public.jobs (
 id uuid primary key default gen_random_uuid(),
 client_id uuid not null references public.profiles(id) on delete cascade,
 title text not null,
 description text not null,
 budget_min numeric(12,2) not null check (budget_min > 0),
 budget_max numeric(12,2) not null check (budget_max >= budget_min),
 skills text[] not null default '{}',
 status text not null default 'open' check (status in ('open','in_progress','completed','cancelled')),
 created_at timestamptz not null default now()
);
create table public.proposals (
 id uuid primary key default gen_random_uuid(),
 job_id uuid not null references public.jobs(id) on delete cascade,
 freelancer_id uuid not null references public.profiles(id) on delete cascade,
 cover_letter text not null,
 bid_amount numeric(12,2) not null check (bid_amount > 0),
 delivery_days integer not null check (delivery_days > 0),
 status text not null default 'pending' check (status in ('pending','accepted','rejected','withdrawn')),
 created_at timestamptz not null default now(),
 unique(job_id,freelancer_id)
);
create table public.contracts (
 id uuid primary key default gen_random_uuid(),
 job_id uuid not null references public.jobs(id),
 client_id uuid not null references public.profiles(id),
 freelancer_id uuid not null references public.profiles(id),
 agreed_amount numeric(12,2) not null check (agreed_amount > 0),
 platform_fee_percent numeric(5,2) not null default 10 check (platform_fee_percent between 0 and 30),
 status text not null default 'active' check (status in ('active','submitted','completed','cancelled','disputed')),
 created_at timestamptz not null default now()
);
-- Immutable accounting records; do not let clients insert arbitrary credits.
create table public.ledger_entries (
 id uuid primary key default gen_random_uuid(),
 user_id uuid not null references public.profiles(id),
 contract_id uuid references public.contracts(id),
 entry_type text not null check (entry_type in ('deposit','withdrawal','earning','platform_fee','refund')),
 amount numeric(12,2) not null check (amount > 0),
 currency text not null default 'USD',
 status text not null default 'pending' check (status in ('pending','completed','failed')),
 provider text,
 provider_reference text,
 created_at timestamptz not null default now()
);
create index jobs_status_created on public.jobs(status,created_at desc);
create index proposals_job on public.proposals(job_id);
alter table public.profiles enable row level security;
alter table public.jobs enable row level security;
alter table public.proposals enable row level security;
alter table public.contracts enable row level security;
alter table public.ledger_entries enable row level security;
create policy "Profiles readable" on public.profiles for select using (true);
create policy "Users update own profile" on public.profiles for update using (auth.uid()=id) with check (auth.uid()=id);
create policy "Users create own profile" on public.profiles for insert with check (auth.uid()=id);
create policy "Open jobs public" on public.jobs for select using (status='open' or auth.uid()=client_id);
create policy "Clients create jobs" on public.jobs for insert with check (auth.uid()=client_id and exists(select 1 from profiles p where p.id=auth.uid() and p.role='client'));
create policy "Clients update own jobs" on public.jobs for update using (auth.uid()=client_id) with check (auth.uid()=client_id);
create policy "Proposal owners and job clients read" on public.proposals for select using (auth.uid()=freelancer_id or exists(select 1 from jobs j where j.id=job_id and j.client_id=auth.uid()));
create policy "Freelancers submit proposals" on public.proposals for insert with check (auth.uid()=freelancer_id and exists(select 1 from profiles p where p.id=auth.uid() and p.role='freelancer'));
create policy "Freelancers update own pending proposals" on public.proposals for update using (auth.uid()=freelancer_id and status='pending') with check (auth.uid()=freelancer_id);
create policy "Contract parties read" on public.contracts for select using (auth.uid()=client_id or auth.uid()=freelancer_id);
create policy "No direct contract creation" on public.contracts for insert with check (false);
create policy "Ledger owner read" on public.ledger_entries for select using (auth.uid()=user_id);
create policy "No client ledger writes" on public.ledger_entries for all using (false) with check (false);
-- Create profile automatically from auth signup metadata.
create or replace function public.handle_new_user() returns trigger language plpgsql security definer set search_path=public as $$
begin
 insert into public.profiles(id,full_name,role)
 values(new.id,coalesce(new.raw_user_meta_data->>'full_name',''),case when new.raw_user_meta_data->>'role'='client' then 'client' else 'freelancer' end);
 return new;
end; $$;
create trigger on_auth_user_created after insert on auth.users for each row execute procedure public.handle_new_user();


-- Payment checkout orders. Amounts are stored in BDT and created server-side only.
create table public.payment_orders (
 id uuid primary key default gen_random_uuid(),
 user_id uuid not null references public.profiles(id) on delete restrict,
 tran_id text not null unique,
 amount numeric(12,2) not null check (amount >= 10 and amount <= 500000),
 currency text not null default 'BDT' check (currency='BDT'),
 provider text not null default 'sslcommerz',
 provider_session text,
 provider_validation_id text,
 provider_bank_transaction_id text,
 provider_card_type text,
 provider_payload jsonb,
 status text not null default 'initiating'
   check (status in ('initiating','pending','completed','failed','cancelled','review')),
 created_at timestamptz not null default now(),
 updated_at timestamptz not null default now()
);
create index payment_orders_user_created on public.payment_orders(user_id,created_at desc);
alter table public.payment_orders enable row level security;
create policy "Users can read own payment orders" on public.payment_orders
 for select using (auth.uid()=user_id);
-- No client insert/update/delete policies. Server service-role key handles payment writes.
create unique index ledger_provider_reference_unique
 on public.ledger_entries(provider_reference)
 where provider_reference is not null;

-- Atomic and idempotent: only called by the server after provider-side validation.
create or replace function public.worknova_complete_deposit(
 p_order_id uuid, p_val_id text, p_bank_tran_id text, p_card_type text
) returns void
language plpgsql security definer set search_path=public as $$
declare o public.payment_orders%rowtype;
begin
 select * into o from public.payment_orders where id=p_order_id for update;
 if not found then raise exception 'Payment order not found'; end if;
 if o.status='completed' then return; end if;
 if o.status not in ('pending','initiating','review') then raise exception 'Payment order is not payable'; end if;
 update public.payment_orders set status='completed',
   provider_validation_id=p_val_id,
   provider_bank_transaction_id=p_bank_tran_id,
   provider_card_type=p_card_type,
   updated_at=now()
 where id=o.id;
 insert into public.ledger_entries(user_id,entry_type,amount,currency,status,provider,provider_reference)
 values(o.user_id,'deposit',o.amount,o.currency,'completed','sslcommerz','sslcommerz:'||o.tran_id)
 on conflict (provider_reference) where provider_reference is not null do nothing;
end; $$;
revoke all on function public.worknova_complete_deposit(uuid,text,text,text) from public, anon, authenticated;
grant execute on function public.worknova_complete_deposit(uuid,text,text,text) to service_role;

-- Prevent role escalation: authenticated users can edit profile details only.
revoke update on table public.profiles from authenticated;
grant update (full_name, avatar_url, bio) on table public.profiles to authenticated;
revoke insert on table public.profiles from authenticated;
