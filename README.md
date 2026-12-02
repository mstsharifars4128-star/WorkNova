# WorkNova MVP

A Next.js 14 + Supabase freelance marketplace starter.

## Included
- Email/password signup and login
- Google and Facebook OAuth buttons (provider setup required in Supabase)
- Freelancer/client account roles
- Public open-jobs listing and job detail
- Client job posting
- Freelancer proposals
- Separate role-based Client Dashboard and Freelancer Dashboard with project, proposal, contract and profile summaries
- Role-aware dashboard routing (`/dashboard/client`, `/dashboard/freelancer`, `/admin`)
- Freelancer profile editor with professional title, location, hourly rate, skills, experience and languages
- Public freelancer directory and profile pages
- Portfolio project management (create/edit/delete) with project images, descriptions, links and skills
- Private client/freelancer messaging, proposal/contract-gated conversations, realtime incoming messages and private file attachments
- Proposal acceptance creates contracts; contract details, project milestones, freelancer delivery submissions and client review/approval
- Supabase RLS policies and a 10% platform fee field
- Basic ledger schema for future payment-provider integration

## Local setup
1. Install Node.js 20+.
2. Create a Supabase project.
3. Copy `.env.example` to `.env.local` and fill in the project URL and anon key.
4. For a fresh database, run the eight SQL files in the exact order listed in `supabase/DEPLOYMENT-MIGRATION-ORDER.md`. Do not run the historical alternative migrations listed there.
5. In Supabase Authentication > URL Configuration, set Site URL to `http://localhost:3000` and add `http://localhost:3000/auth/callback` to Redirect URLs.
6. Enable OAuth providers only if you have configured valid provider credentials.
7. Run:
   ```bash
   npm install
   npm run dev
   ```

## Important MVP boundaries
- Payment integration code is present, including SSLCommerz hosted checkout and server-side validation, but it must remain in sandbox until merchant approval and end-to-end testing. Never mark deposits, withdrawals, earnings, or platform fees completed from browser code.
- Before real money movement, integrate a supported payment provider using server-side verified webhooks, idempotency, a proper escrow/contract lifecycle, dispute/refund handling, KYC/AML and required business/regulatory approvals. bKash/Nagad/card/global providers each require merchant onboarding and approved API access.
- Add admin-only server routes and audit logs before production. Never expose Supabase service-role keys in client code.
- Wallet payment foundation: BDT deposit checkout through SSLCommerz hosted payment page, server-side transaction validation, IPN listener, idempotent ledger credit, and a wallet activity page.
- SSLCommerz can present Visa/Mastercard and, where enabled on the merchant account, bKash/Nagad. Those channels are not guaranteed until the provider approves and enables them.
- Add `SUPABASE_SERVICE_ROLE_KEY`, `SSLCOMMERZ_STORE_ID`, `SSLCOMMERZ_STORE_PASSWORD`, and `SSLCOMMERZ_SANDBOX=true` to `.env.local`. The service-role key is server-only and must never use a `NEXT_PUBLIC_` prefix.
- For a fresh database, follow the complete migration order in `supabase/DEPLOYMENT-MIGRATION-ORDER.md`. If the original MVP schema is already installed, inspect the database before applying only the missing compatible migrations.
- Set the provider's IPN URL to `https://YOUR_DOMAIN/api/payments/ipn`. The server validates `val_id` directly with SSLCommerz and checks transaction ID, exact amount, currency and risk flag before crediting the ledger. Browser success redirects never credit money.
- This deposit ledger is a technical integration foundation, not a licensed stored-value wallet or escrow service. Do not accept real customer funds or enable production credentials until your business, guardian/authorized adult, payment provider, and relevant Bangladesh legal/regulatory advisers confirm the required merchant, KYC/AML, settlement, escrow and safeguarding approvals.
- For production marketplace payments, implement a contract-backed payment and split-settlement lifecycle rather than casually holding client balances. Add refunds, disputes, reconciliation, rate limiting, audit logs and monitoring.
- The 10% fee is stored as a default contract field; actual collection must be implemented server-side after legal/payment setup.
- Add CAPTCHA, rate limiting, email verification, moderation, file upload scanning, terms/privacy/refund policies and security review before public launch.

## Payment integration notes
The current code is wired for the SSLCommerz hosted checkout flow (V4 session creation + IPN + validation API). Use sandbox credentials first. The hosted page shows payment channels enabled on your merchant account; the app itself never collects or stores card numbers, CVV, PINs, or OTPs.

Official references:
- https://sandbox-gw.sslcommerz.com/docs
- https://developer.sslcommerz.com/doc/v4/

## Deployment
Deploy to Vercel or another Node hosting provider. Add the same environment variables and update Supabase Site URL/redirect URLs to your production domain.

## Admin dashboard
- Open `/admin` after signing in with an account whose `profiles.role` is `admin`.
- The dashboard is server-rendered and read-only. It shows account counts, jobs, payment orders, completed deposits and an estimate of fees on completed contracts.
- Admin access is never selectable during signup. Promote a trusted administrator manually in the Supabase SQL Editor after verifying the account:
  ```sql
  update public.profiles
  set role = 'admin'
  where id = 'AUTH_USER_UUID_HERE';
  ```
  Find the UUID in Supabase Authentication > Users. Do not expose this query in the app or allow users to change their own role.
- `SUPABASE_SERVICE_ROLE_KEY` is used only by the server-side admin page after it verifies the signed-in user's profile role. Keep it secret. Do not add admin controls for refunds, withdrawals, payouts, or payment status changes until those actions have audited server-side workflows and provider authorization.
- Run `supabase/admin-migration.sql` after the base schema. It prevents ordinary users from changing their own `role` field or inserting a forged admin profile.


## Freelancer profile and portfolio
- Sign in with a freelancer account and open `/profile` to edit your public profile and manage portfolio projects.
- `/freelancers` lists freelancer accounts; `/freelancers/[id]` is each public profile.
- Run `supabase/freelancer-profile-migration.sql` once after the original schema. The migration grants authenticated users update access only to safe profile columns and applies owner-only portfolio writes with public portfolio reads.
- Portfolio image and external project links are URL fields in this MVP. For a production launch, use controlled Supabase Storage uploads, image/file validation, moderation and malware scanning rather than trusting arbitrary external URLs.

## Messaging and file sharing
- Open `/messages` to view conversations. Freelancers can start a conversation with a job owner after submitting a proposal; clients can open conversations with freelancers who submitted proposals.
- Conversation creation is handled by the `worknova_get_or_create_conversation` database function, which checks that the two users are the job owner and a freelancer with a proposal or contract for that job.
- Run `supabase/messaging-file-sharing-migration.sql` once after the base, payment, admin and freelancer profile migrations. It creates participant-only conversation/message RLS policies and a private `message-attachments` Storage bucket.
- File attachments are limited to 15 MB and allow JPEG, PNG, WebP, PDF, TXT, ZIP, DOCX and XLSX. Files are stored privately and opened using short-lived signed URLs; the app does not expose public attachment URLs.
- Supabase Realtime is used for incoming messages. Ensure the `messages` table is included in the `supabase_realtime` publication in Supabase (Database > Publications) if it is not already enabled.
- This is an MVP messaging system: it does not yet include read receipts, typing indicators, message edits/deletion, malware scanning, content moderation, or end-to-end encryption. Add server-side scanning, rate limits, moderation/reporting and retention policies before public production use.


## Contract and project management
- Run `supabase/contract-project-management-migration.sql` after the base schema, admin, payment, freelancer profile and messaging migrations.
- Clients can accept a pending proposal from the Dashboard's incoming proposals list. WorkNova creates a contract, marks the selected proposal accepted, rejects the other pending proposals for that job, and moves the job to `in_progress`.
- Open `/contracts` to see all contracts and `/contracts/[id]` to view the agreement, add milestones, submit delivery and review work.
- Clients can add project milestones. The assigned freelancer can submit work with a message and optional delivery URL. The client can approve the submission (completing the contract and job) or request revisions.
- Contract and milestone/submission writes are restricted to database RPCs with participant/role checks. This is a project workflow MVP, not escrow or proof of payment. Milestone amounts are informational and do not trigger transfers.
- Before production, add document signing/acceptance records, milestone-level payment authorization, dispute and refund workflows, audit logs, notifications, rate limits and legal review. Never release funds based only on a browser action.


## Payment security and production-readiness checks
- Run `supabase/payment-security-migration.sql` after `supabase/payment-migration.sql`. It creates a private persistent checkout-attempt table used to throttle repeated checkout starts (5 per user per 10 minutes).
- Checkout is authenticated, validates BDT amount and Bangladesh mobile format, creates the order server-side, and never accepts card/PIN/OTP data in WorkNova.
- The SSLCommerz IPN handler validates the `val_id` with the provider and checks status, exact transaction reference, amount, currency, returned validation ID and an explicit low-risk result before calling the idempotent ledger RPC. Unknown or elevated risk is held for review.
- Browser return URLs are informational only. Browser return parameters never mutate payment state or credit a wallet.
- Security response headers include frame denial, MIME sniffing protection, strict referrer policy, restricted browser permissions and HSTS. Enable HSTS only on HTTPS production domains.
- Run `npm run test:security` for static payment/security smoke checks and `npm run typecheck` plus `npm run build` after installing dependencies. Static checks are not a substitute for provider sandbox tests, database policy tests, penetration testing or a security audit.
- Before production: complete SSLCommerz merchant approval, set `SSLCOMMERZ_SANDBOX=false` only after approval, configure HTTPS callback/IPN URLs, run all migrations in order, test success/fail/cancel/duplicate-IPN/wrong-amount/wrong-currency/high-risk scenarios in sandbox, configure monitoring/alerts/backups, and obtain required Bangladesh legal, KYC/AML and safeguarding approvals. Do not accept real funds or describe this MVP as escrow until these gates are completed.


## Combined modules and dashboard routes
- `/dashboard` automatically routes signed-in users to the correct workspace based on their protected profile role. Clients go to `/dashboard/client`, freelancers go to `/dashboard/freelancer`, and administrators go to `/admin`.
- Client workspace: job overview, incoming proposals, project contracts, messaging and quick links to post jobs, wallet and freelancer discovery.
- Freelancer workspace: proposal tracking, active contracts, open job count, portfolio count, profile completion prompt and quick links to messages and wallet.
- Additional merged modules include merchant onboarding (`/merchant`), withdrawals (`/withdrawals`), escrow and dispute views (`/escrow`), admin payment operations (`/admin/operations`), contract workflows, messaging/file attachments and portfolio management.
- For the additional merchant, withdrawal and escrow tables/RPCs, run `supabase/operations-migration.sql` after the base schema and payment migration. It depends on `profiles`, `contracts` and `ledger_entries`.
- The combined project preserves the newest security/checkout implementation where source archives overlapped. Older duplicate migrations are retained for reference; do not run both `messaging-migration.sql` and `messaging-file-sharing-migration.sql`, or both `profile-portfolio-migration.sql` and `freelancer-profile-migration.sql`. Use the migration sequence documented above.
- Dashboard data is loaded server-side through the signed-in Supabase session and existing row-level security policies. The dashboards are operational UI, not a claim that payment providers or escrow are approved for production.

### Suggested database migration order for a fresh combined deployment
Follow `supabase/DEPLOYMENT-MIGRATION-ORDER.md` exactly. The selected sequence includes `payment-migration.sql` before `payment-security-migration.sql`; the base `schema.sql` alone does not create payment orders or the deposit RPC.

If you already have a WorkNova database, do not blindly rerun the fresh-install sequence. Check which tables, columns and RPCs already exist first, then apply only the missing migrations. The original MVP and later ZIPs contain overlapping schema files, so migration order matters.


## Consolidated setup and deployment (2026-11)

For a fresh Supabase project, follow [`supabase/DEPLOYMENT-MIGRATION-ORDER.md`](supabase/DEPLOYMENT-MIGRATION-ORDER.md) exactly. It identifies the selected current migrations and explicitly excludes overlapping historical alternatives. Do not blindly rerun migrations on an existing database.

Vercel deployment settings are included in `vercel.json`; use the Next.js framework and add environment variables in the Vercel project settings (never commit secrets). Follow [`DEPLOYMENT-CHECKLIST.md`](DEPLOYMENT-CHECKLIST.md) for Auth URLs, environment setup, preview testing and production verification. A deployment requires the owner to create/select Supabase and Vercel projects, enter credentials and approve the deploy.

The local build could not be verified in the preparation environment if dependency installation is unavailable. Static smoke tests are useful checks, not proof of a successful TypeScript/Next.js build or live integration.
