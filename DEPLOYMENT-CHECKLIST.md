# WorkNova launch checklist

## Before deployment
- [ ] Create/choose the Supabase project and apply `supabase/DEPLOYMENT-MIGRATION-ORDER.md`.
- [ ] Configure Supabase Auth Site URL, redirect URLs and any OAuth providers.
- [ ] Add Supabase URL and anon key to Vercel environment variables.
- [ ] Add server-only service-role key only if required by enabled admin workflows.
- [ ] Keep SSLCommerz in sandbox; do not enable live payments until merchant/provider, legal, security and operational approvals are complete.
- [ ] Run tests and verify all user flows on a Vercel Preview deployment.
- [ ] Configure the production domain and update Supabase Auth URLs to HTTPS.
- [ ] Re-test auth callbacks, RLS, storage privacy, webhooks and error monitoring on production.

## Required human/account actions
A project owner must sign in to Supabase and Vercel, create/select the projects, enter private environment variables, approve deployment, and configure DNS/domain. These actions cannot be completed from source code alone.

## Safety boundary
A successful Vercel deployment does not mean the payment gateway, escrow, merchant account, business registration or legal requirements are approved. Keep real-money features disabled until all approvals and provider tests are complete.
