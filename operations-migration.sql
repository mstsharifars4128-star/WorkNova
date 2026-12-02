
-- WorkNova payment operations extension. Run AFTER schema.sql and payment-migration.sql.
create extension if not exists pgcrypto;

create table if not exists public.merchant_applications (
 id uuid primary key default gen_random_uuid(),
 applicant_id uuid not null references public.profiles(id) on delete restrict,
 provider text not null check(provider in ('sslcommerz','bkash','nagad','card')),
 legal_name text not null,
 business_type text not null,
 website text,
 contact_email text not null,
 contact_phone text not null,
 trade_license_ref text,
 status text not null default 'pending' check(status in ('pending','under_review','approved','rejected')),
 reviewer_id uuid references public.profiles(id),
 review_note text,
 reviewed_at timestamptz,
 created_at timestamptz not null default now(),
 updated_at timestamptz not null default now()
);
create index if not exists merchant_applications_status_created on public.merchant_applications(status,created_at desc);
create unique index if not exists merchant_applications_one_active_provider
 on public.merchant_applications(applicant_id,provider)
 where status in ('pending','under_review','approved');
alter table public.merchant_applications enable row level security;
drop policy if exists "Applicants read own merchant applications" on public.merchant_applications;
create policy "Applicants read own merchant applications" on public.merchant_applications for select to authenticated using(applicant_id=auth.uid());
-- Writes/reviews are service-role-only through audited API routes.

create table if not exists public.withdrawal_requests (
 id uuid primary key default gen_random_uuid(),
 user_id uuid not null references public.profiles(id) on delete restrict,
 amount numeric(12,2) not null check(amount >= 100 and amount <= 200000),
 currency text not null default 'BDT' check(currency='BDT'),
 method text not null check(method in ('bkash','nagad','bank')),
 destination text not null,
 status text not null default 'pending' check(status in ('pending','approved','paid','rejected')),
 reserved_ledger_id uuid references public.ledger_entries(id),
 provider_reference text,
 admin_note text,
 reviewed_by uuid references public.profiles(id),
 reviewed_at timestamptz,
 paid_at timestamptz,
 created_at timestamptz not null default now(),
 updated_at timestamptz not null default now()
);
create index if not exists withdrawal_requests_user_created on public.withdrawal_requests(user_id,created_at desc);
create index if not exists withdrawal_requests_status_created on public.withdrawal_requests(status,created_at desc);
alter table public.withdrawal_requests enable row level security;
create policy "Users read own withdrawal requests" on public.withdrawal_requests for select to authenticated using(user_id=auth.uid());

create table if not exists public.escrow_holds (
 id uuid primary key default gen_random_uuid(),
 contract_id uuid not null unique references public.contracts(id) on delete restrict,
 client_id uuid not null references public.profiles(id),
 freelancer_id uuid not null references public.profiles(id),
 amount_bdt numeric(12,2) not null check(amount_bdt > 0),
 platform_fee_bdt numeric(12,2) not null default 0 check(platform_fee_bdt >= 0),
 status text not null default 'funded' check(status in ('funded','released','refunded','disputed')),
 funded_ledger_id uuid references public.ledger_entries(id),
 release_ledger_id uuid references public.ledger_entries(id),
 refund_ledger_id uuid references public.ledger_entries(id),
 created_at timestamptz not null default now(),
 updated_at timestamptz not null default now()
);
create table if not exists public.platform_fee_records (
 id uuid primary key default gen_random_uuid(),
 escrow_id uuid not null unique references public.escrow_holds(id) on delete restrict,
 amount_bdt numeric(12,2) not null check(amount_bdt >= 0),
 created_at timestamptz not null default now()
);
alter table public.platform_fee_records enable row level security;
create table if not exists public.escrow_disputes (
 id uuid primary key default gen_random_uuid(),
 escrow_id uuid not null references public.escrow_holds(id) on delete restrict,
 opened_by uuid not null references public.profiles(id),
 reason text not null,
 status text not null default 'open' check(status in ('open','investigating','resolved_release','resolved_refund')),
 resolution_note text,
 resolved_by uuid references public.profiles(id),
 resolved_at timestamptz,
 created_at timestamptz not null default now()
);
alter table public.escrow_holds enable row level security;
alter table public.escrow_disputes enable row level security;
drop policy if exists "Escrow parties read holds" on public.escrow_holds;
create policy "Escrow parties read holds" on public.escrow_holds for select to authenticated using(client_id=auth.uid() or freelancer_id=auth.uid());
drop policy if exists "Escrow parties read disputes" on public.escrow_disputes;
create policy "Escrow parties read disputes" on public.escrow_disputes for select to authenticated using(exists(select 1 from public.escrow_holds h where h.id=escrow_id and (h.client_id=auth.uid() or h.freelancer_id=auth.uid())));

create table if not exists public.payment_audit_logs (
 id uuid primary key default gen_random_uuid(),
 actor_id uuid references public.profiles(id),
 action text not null,
 entity_type text not null,
 entity_id uuid,
 details jsonb not null default '{}'::jsonb,
 created_at timestamptz not null default now()
);
alter table public.payment_audit_logs enable row level security;
-- No authenticated policies: audit data is server-only.

-- Atomically reserve wallet balance for a withdrawal.
create or replace function public.worknova_request_withdrawal(
 p_user_id uuid,p_amount numeric,p_method text,p_destination text
) returns uuid language plpgsql security definer set search_path=public as $$
declare v_balance numeric(12,2); v_id uuid; v_ledger uuid;
begin
 if p_amount < 100 or p_amount > 200000 or p_method not in ('bkash','nagad','bank') then raise exception 'Invalid withdrawal request'; end if;
 if length(trim(p_destination)) < 6 or length(p_destination) > 120 then raise exception 'Invalid payout destination'; end if;
 perform pg_advisory_xact_lock(hashtextextended(p_user_id::text,0));
 select coalesce(sum(case when entry_type in ('deposit','earning','refund') then amount else -amount end),0)
 into v_balance from public.ledger_entries where user_id=p_user_id and currency='BDT' and status='completed';
 if v_balance < p_amount then raise exception 'Insufficient available BDT balance'; end if;
 insert into public.ledger_entries(user_id,entry_type,amount,currency,status,provider,provider_reference)
 values(p_user_id,'withdrawal',p_amount,'BDT','completed','worknova_withdrawal', 'withdrawal-reserve:'||gen_random_uuid()::text)
 returning id into v_ledger;
 insert into public.withdrawal_requests(user_id,amount,method,destination,reserved_ledger_id)
 values(p_user_id,p_amount,p_method,trim(p_destination),v_ledger) returning id into v_id;
 return v_id;
end; $$;
revoke all on function public.worknova_request_withdrawal(uuid,numeric,text,text) from public,anon,authenticated;
grant execute on function public.worknova_request_withdrawal(uuid,numeric,text,text) to service_role;

-- Reject returns the reserved amount to the user's ledger. Approve does not send money;
-- an operator must complete the payout and then mark it paid with a provider reference.
create or replace function public.worknova_review_withdrawal(
 p_request_id uuid,p_admin_id uuid,p_decision text,p_note text,p_provider_reference text default null
) returns void language plpgsql security definer set search_path=public as $$
declare w public.withdrawal_requests%rowtype;
begin
 select * into w from public.withdrawal_requests where id=p_request_id for update;
 if not found then raise exception 'Withdrawal not found'; end if;
 if p_decision in ('reject','approve') and w.status <> 'pending' then raise exception 'Withdrawal is not pending'; end if;
 if p_decision='paid' and w.status <> 'approved' then raise exception 'Withdrawal is not approved'; end if;
 if p_decision='reject' then
  update public.withdrawal_requests set status='rejected',admin_note=p_note,reviewed_by=p_admin_id,reviewed_at=now(),updated_at=now() where id=w.id;
  insert into public.ledger_entries(user_id,entry_type,amount,currency,status,provider,provider_reference)
  values(w.user_id,'refund',w.amount,'BDT','completed','worknova_withdrawal','withdrawal-refund:'||w.id::text);
 elsif p_decision='approve' then
  update public.withdrawal_requests set status='approved',admin_note=p_note,reviewed_by=p_admin_id,reviewed_at=now(),updated_at=now() where id=w.id;
 elsif p_decision='paid' then
  if coalesce(trim(p_provider_reference),'')='' then raise exception 'Approved payout and provider reference required'; end if;
  update public.withdrawal_requests set status='paid',provider_reference=p_provider_reference,paid_at=now(),updated_at=now() where id=w.id;
 else raise exception 'Invalid decision'; end if;
end; $$;
revoke all on function public.worknova_review_withdrawal(uuid,uuid,text,text,text) from public,anon,authenticated;
grant execute on function public.worknova_review_withdrawal(uuid,uuid,text,text,text) to service_role;

create or replace function public.worknova_fund_escrow(
 p_contract_id uuid,p_client_id uuid,p_amount_bdt numeric
) returns uuid language plpgsql security definer set search_path=public as $$
declare c public.contracts%rowtype; v_balance numeric(12,2); v_ledger uuid; v_id uuid;
begin
 if p_amount_bdt <= 0 or p_amount_bdt > 2000000 then raise exception 'Invalid escrow amount'; end if;
 select * into c from public.contracts where id=p_contract_id for update;
 if not found or c.client_id<>p_client_id or c.status not in ('active','submitted') then raise exception 'Contract cannot be funded by this user'; end if;
 if exists(select 1 from public.escrow_holds where contract_id=p_contract_id) then raise exception 'Escrow already exists'; end if;
 perform pg_advisory_xact_lock(hashtextextended(p_client_id::text,0));
 select coalesce(sum(case when entry_type in ('deposit','earning','refund') then amount else -amount end),0)
 into v_balance from public.ledger_entries where user_id=p_client_id and currency='BDT' and status='completed';
 if v_balance < p_amount_bdt then raise exception 'Insufficient available BDT balance'; end if;
 insert into public.ledger_entries(user_id,entry_type,amount,currency,status,provider,provider_reference)
 values(p_client_id,'withdrawal',p_amount_bdt,'BDT','completed','worknova_escrow','escrow-fund:'||p_contract_id::text) returning id into v_ledger;
 insert into public.escrow_holds(contract_id,client_id,freelancer_id,amount_bdt,funded_ledger_id)
 values(p_contract_id,c.client_id,c.freelancer_id,p_amount_bdt,v_ledger) returning id into v_id;
 return v_id;
end; $$;
revoke all on function public.worknova_fund_escrow(uuid,uuid,numeric) from public,anon,authenticated;
grant execute on function public.worknova_fund_escrow(uuid,uuid,numeric) to service_role;

create or replace function public.worknova_open_escrow_dispute(
 p_escrow_id uuid,p_actor_id uuid,p_reason text
) returns uuid language plpgsql security definer set search_path=public as $$
declare h public.escrow_holds%rowtype; v_id uuid;
begin
 select * into h from public.escrow_holds where id=p_escrow_id for update;
 if not found or p_actor_id not in (h.client_id,h.freelancer_id) or h.status<>'funded' then raise exception 'Escrow cannot be disputed'; end if;
 if length(trim(p_reason))<10 then raise exception 'Please provide a clearer dispute reason'; end if;
 update public.escrow_holds set status='disputed',updated_at=now() where id=h.id;
 insert into public.escrow_disputes(escrow_id,opened_by,reason) values(h.id,p_actor_id,trim(p_reason)) returning id into v_id;
 return v_id;
end; $$;
revoke all on function public.worknova_open_escrow_dispute(uuid,uuid,text) from public,anon,authenticated;
grant execute on function public.worknova_open_escrow_dispute(uuid,uuid,text) to service_role;

create or replace function public.worknova_resolve_escrow(
 p_escrow_id uuid,p_admin_id uuid,p_decision text,p_note text
) returns void language plpgsql security definer set search_path=public as $$
declare h public.escrow_holds%rowtype; v_fee numeric(12,2); v_ledger uuid;
begin
 select * into h from public.escrow_holds where id=p_escrow_id for update;
 if not found or h.status not in ('funded','disputed') then raise exception 'Escrow is not resolvable'; end if;
 if p_decision='release' then
  v_fee=round(h.amount_bdt*0.10,2);
  insert into public.ledger_entries(user_id,entry_type,amount,currency,status,provider,provider_reference)
  values(h.freelancer_id,'earning',h.amount_bdt-v_fee,'BDT','completed','worknova_escrow','escrow-release:'||h.id::text)
  returning id into v_ledger;
  insert into public.platform_fee_records(escrow_id,amount_bdt) values(h.id,v_fee)
  on conflict (escrow_id) do nothing;
  update public.escrow_holds set status='released',platform_fee_bdt=v_fee,release_ledger_id=v_ledger,updated_at=now() where id=h.id;
  update public.escrow_disputes set status='resolved_release',resolution_note=p_note,resolved_by=p_admin_id,resolved_at=now() where escrow_id=h.id and status in ('open','investigating');
 elsif p_decision='refund' then
  insert into public.ledger_entries(user_id,entry_type,amount,currency,status,provider,provider_reference)
  values(h.client_id,'refund',h.amount_bdt,'BDT','completed','worknova_escrow','escrow-refund:'||h.id::text)
  returning id into v_ledger;
  update public.escrow_holds set status='refunded',refund_ledger_id=v_ledger,updated_at=now() where id=h.id;
  update public.escrow_disputes set status='resolved_refund',resolution_note=p_note,resolved_by=p_admin_id,resolved_at=now() where escrow_id=h.id and status in ('open','investigating');
 else raise exception 'Invalid escrow resolution'; end if;
end; $$;
revoke all on function public.worknova_resolve_escrow(uuid,uuid,text,text) from public,anon,authenticated;
grant execute on function public.worknova_resolve_escrow(uuid,uuid,text,text) to service_role;
