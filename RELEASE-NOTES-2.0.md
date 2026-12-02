# WorkNova Complete 2.0 — Release Notes

## Included modules

1. Core WorkNova marketplace MVP: authentication, client/freelancer roles, jobs and proposals.
2. Payment and escrow foundation: SSLCommerz hosted checkout, provider-side validation, deposit ledger, escrow holds and dispute workflow.
3. Admin panel: protected admin overview and operations routes.
4. Freelancer profile and portfolio: public directory, editable profile and portfolio projects.
5. Messaging and file sharing: participant-only conversations, realtime messages and private attachments.
6. Contract and project management: proposal acceptance, contracts, milestones, submissions and client review.
7. Payment security and tests: server-side payment verification, idempotent ledger credit, persistent checkout throttling and static smoke tests.
8. Client and Freelancer dashboards: role-specific project, proposal, contract and profile summaries.

## Improvements in this package

- Consolidated the project source and deployment notes into one release package.
- Corrected the fresh Supabase migration order: `payment-migration.sql` is required after `schema.sql`, before payment hardening and dependent operations.
- Clarified that similarly named legacy migrations are alternatives and must not be stacked on the selected fresh-install sequence.
- Added a single `npm run test:all` command for the included static smoke tests.
- Included Vercel configuration, environment template and deployment checklist.

## Verification status

- `node scripts/smoke-test.mjs`: static file/workflow checks.
- `node scripts/security-smoke-test.mjs`: static payment/security source checks.
- Archive integrity is checked when the ZIP is built.
- A successful Next.js production build, live Supabase migration, SSLCommerz sandbox transaction and Vercel deployment are NOT certified by these static checks. Those require dependency installation, project credentials and provider/account setup.

## Production safety

Keep SSLCommerz in sandbox. Do not accept real payments, operate escrow or enable withdrawals until the merchant account, business/legal requirements, settlement flow, dispute/refund handling and security review have been approved by the relevant adults, provider and qualified advisers.
