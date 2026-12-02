-- Freelancer profile and portfolio extension. Run after schema.sql and existing payment/operations migrations.
alter table public.profiles
  add column if not exists headline text not null default '',
  add column if not exists location text not null default '',
  add column if not exists hourly_rate numeric(12,2) check (hourly_rate is null or hourly_rate >= 0),
  add column if not exists availability text not null default 'available'
    check (availability in ('available','limited','unavailable')),
  add column if not exists website_url text not null default '',
  add column if not exists linkedin_url text not null default '',
  add column if not exists github_url text not null default '',
  add column if not exists skills text[] not null default '{}';

-- Existing column-level profile update grants are intentionally preserved; add only safe editable fields.
grant update (headline, location, hourly_rate, availability, website_url, linkedin_url, github_url, skills)
  on table public.profiles to authenticated;

create table if not exists public.portfolio_projects (
  id uuid primary key default gen_random_uuid(),
  freelancer_id uuid not null references public.profiles(id) on delete cascade,
  title text not null check (char_length(title) between 3 and 100),
  description text not null default '' check (char_length(description) <= 2000),
  project_url text not null default '',
  image_url text not null default '',
  skills text[] not null default '{}',
  is_published boolean not null default true,
  sort_order integer not null default 0,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index if not exists portfolio_projects_owner_sort
  on public.portfolio_projects(freelancer_id, sort_order, created_at desc);

alter table public.portfolio_projects enable row level security;
drop policy if exists "Published portfolio projects are public" on public.portfolio_projects;
create policy "Published portfolio projects are public" on public.portfolio_projects
  for select using (is_published = true or auth.uid() = freelancer_id);
drop policy if exists "Freelancers manage own portfolio projects" on public.portfolio_projects;
create policy "Freelancers manage own portfolio projects" on public.portfolio_projects
  for all using (auth.uid() = freelancer_id and exists (
    select 1 from public.profiles p where p.id = auth.uid() and p.role = 'freelancer'
  )) with check (auth.uid() = freelancer_id and exists (
    select 1 from public.profiles p where p.id = auth.uid() and p.role = 'freelancer'
  ));

-- Keep the public profile directory limited to freelancer accounts in application queries.
