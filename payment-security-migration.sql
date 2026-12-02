-- WorkNova payment hardening migration. Run after schema.sql and payment-migration.sql.
-- Persistent checkout throttling; no client access is granted.
create table if not exists public.payment_checkout_attempts (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles(id) on delete cascade,
  created_at timestamptz not null default now()
);
create index if not exists payment_checkout_attempts_user_created
  on public.payment_checkout_attempts(user_id, created_at desc);
alter table public.payment_checkout_attempts enable row level security;
revoke all on public.payment_checkout_attempts from anon, authenticated;

-- Keep operational history bounded. Schedule this statement daily with Supabase Cron
-- or run it from a trusted maintenance job; do not expose it to client roles.
