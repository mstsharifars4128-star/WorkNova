# WorkNova Supabase setup and migration order

Use a new Supabase project for a clean install. These SQL files contain overlapping historical migrations; do not run both similarly named alternatives.

## Fresh database (run once, in this exact order)

1. `schema.sql` — core profiles, jobs, proposals, contracts and ledger.
2. `admin-migration.sql` — prevents users from changing their own role.
3. `payment-migration.sql` — creates payment orders and the server-only deposit completion RPC.
4. `payment-security-migration.sql` — creates persistent checkout throttling.
5. `freelancer-profile-migration.sql` — freelancer profile fields and portfolio permissions.
6. `messaging-file-sharing-migration.sql` — participant messaging and private attachments.
7. `contract-project-management-migration.sql` — milestones, delivery and review workflow.
8. `operations-migration.sql` — merchant applications, withdrawals and escrow/dispute operations.

Do NOT run `messaging-migration.sql` or `profile-portfolio-migration.sql` on top of the chosen migrations above. They are retained historical alternatives. `payment-migration.sql` IS required for a fresh install: `schema.sql` does not create `payment_orders` or the deposit completion RPC.

## Existing database

Do not replay the fresh-install sequence blindly. Back up the database first, inspect existing tables, columns, policies, functions and storage buckets, then apply only missing compatible migrations. If the database was created from a different ZIP/version, get a schema inventory before deciding which migration to apply.

## Supabase dashboard configuration

- Authentication > URL Configuration: set Site URL to the final HTTPS domain and add `https://YOUR_DOMAIN/auth/callback` to Redirect URLs. During local development also add `http://localhost:3000/auth/callback`.
- Authentication > Providers: enable only OAuth providers for which you have valid provider credentials and callback configuration.
- Storage: the messaging migration creates the private attachment bucket and access policies. Verify it exists and remains private.
- Database > Publications: enable the `messages` table in `supabase_realtime` if realtime messages are required and it is not already enabled.
- Create and verify the first admin account, then promote it manually in SQL Editor using the UUID from Authentication > Users. Never expose the service role key in the browser.

## Environment variables

Set `NEXT_PUBLIC_SUPABASE_URL` and `NEXT_PUBLIC_SUPABASE_ANON_KEY` in Vercel for Production, Preview and Development as appropriate. Keep `SUPABASE_SERVICE_ROLE_KEY` server-only and set it only when admin/server workflows that require it are enabled. SSLCommerz credentials are separate and must remain sandbox until merchant approval and end-to-end review. Never commit `.env.local`.

## Verification

Run `npm ci` (or `npm install` if no lockfile exists), `npm run typecheck`, `npm run test:security`, `node scripts/smoke-test.mjs`, and `node scripts/production-check.mjs` with the appropriate production secrets configured. Then test signup/login, role routing, posting/applying, proposal acceptance, contracts, private messaging/attachments, admin access and provider sandbox callbacks against the deployed preview.
