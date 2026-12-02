-- WorkNova Freelancer Profile + Portfolio migration.
-- Run once in Supabase SQL Editor after the base schema and admin/payment migrations.
alter table public.profiles
  add column if not exists professional_title text,
  add column if not exists location text,
  add column if not exists hourly_rate numeric(12,2) check (hourly_rate is null or hourly_rate >= 0),
  add column if not exists skills text[] not null default '{}',
  add column if not exists experience_years integer check (experience_years is null or experience_years between 0 and 60),
  add column if not exists languages text[] not null default '{}';

-- Keep profile editing limited to safe profile fields; role and account IDs stay protected.
revoke update on table public.profiles from authenticated;
grant update (full_name, avatar_url, bio, professional_title, location, hourly_rate, skills, experience_years, languages)
  on table public.profiles to authenticated;

create table if not exists public.portfolio_projects (
  id uuid primary key default gen_random_uuid(),
  freelancer_id uuid not null references public.profiles(id) on delete cascade,
  title text not null check (char_length(title) between 1 and 120),
  description text not null check (char_length(description) between 1 and 3000),
  image_url text,
  project_url text,
  skills text[] not null default '{}',
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index if not exists portfolio_projects_freelancer_created
  on public.portfolio_projects(freelancer_id, created_at desc);
alter table public.portfolio_projects enable row level security;

drop policy if exists "Public can view portfolio projects" on public.portfolio_projects;
create policy "Public can view portfolio projects" on public.portfolio_projects
  for select using (true);
drop policy if exists "Freelancers manage own portfolio projects" on public.portfolio_projects;
create policy "Freelancers manage own portfolio projects" on public.portfolio_projects
  for all using (
    auth.uid() = freelancer_id
    and exists (select 1 from public.profiles p where p.id = auth.uid() and p.role = 'freelancer')
  ) with check (
    auth.uid() = freelancer_id
    and exists (select 1 from public.profiles p where p.id = auth.uid() and p.role = 'freelancer')
  );

-- Public profile reads use the existing "Profiles readable" policy.
