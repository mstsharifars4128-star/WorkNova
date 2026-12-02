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
