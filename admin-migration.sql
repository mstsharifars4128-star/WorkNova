-- Security hardening required before enabling the admin dashboard.
-- Authenticated users may edit profile details, but cannot promote themselves.
revoke update on table public.profiles from authenticated;
grant update (full_name, avatar_url, bio) on table public.profiles to authenticated;

-- Profiles are created by the trusted auth.users trigger in schema.sql.
-- Do not grant authenticated users permission to insert arbitrary role values.
revoke insert on table public.profiles from authenticated;

-- Promote a verified administrator manually in Supabase SQL Editor only:
-- update public.profiles set role = 'admin' where id = 'AUTH_USER_UUID_HERE';
