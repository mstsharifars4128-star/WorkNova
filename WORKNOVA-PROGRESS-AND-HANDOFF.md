# WorkNova — একত্রিত প্রজেক্ট ও কাজের বর্তমান অবস্থা

এই ফোল্ডারে WorkNova-এর Next.js + Supabase প্রজেক্ট, SQL schema/migrations, payment/escrow, admin, freelancer profile/portfolio, messaging/file sharing, client/freelancer dashboard এবং deployment প্রস্তুতির ফাইল একত্র করা হয়েছে।

## অন্তর্ভুক্ত কাজ

- মূল WorkNova MVP (Next.js 14 + React + TypeScript)
- Supabase client/server/admin helper এবং `.env.example`
- Client ও Freelancer dashboard routes
- Freelancer profile ও portfolio
- Job, proposal, contract ও contract milestone/submission flow
- Messaging ও file sharing (private Storage bucket ও RLS policies সহ migration)
- Payment orders, wallet/ledger, escrow, dispute, withdrawal ও merchant application flow
- Admin operations routes/pages
- Payment security / checkout throttling migration
- Smoke test ও security smoke test scripts
- Vercel deployment config, `.gitignore`, deployment checklist
- Supabase migration order guide

## Supabase-এ দৃশ্যমানভাবে যাচাই হওয়া অগ্রগতি

ব্যবহারকারীর পাঠানো Supabase Dashboard screenshot-এ:

- Project status `Healthy` দেখা গেছে।
- `profiles`, `jobs`, `conversations`, `messages`, `contracts`, `escrow_holds`, `escrow_disputes`, `payment_orders`, `payment_audit_logs`, `portfolio_projects`, `proposals` ইত্যাদি টেবিল তালিকায় দেখা গেছে।
- `payment_checkout_attempts` টেবিল খোলা অবস্থায় `id`, `user_id`, `created_at` কলাম দেখা গেছে।
- SQL Editor-এ কয়েকটি migration/query চালানোর পর `Success. No rows returned` দেখা গেছে। এটি DDL/permission/function statements সফলভাবে চলার স্বাভাবিক ফল; ডেটা-রো ফেরত আসার কথা নয়।
- `profiles` টেবিল তখন খালি ছিল। নতুন/কোনো user signup না করলে এটি স্বাভাবিক।

**সীমাবদ্ধতা:** screenshot দিয়ে প্রতিটি SQL statement, প্রতিটি RLS policy, Storage upload/download, Realtime event বা live payment provider flow সম্পূর্ণভাবে পরীক্ষা করা যায় না। তাই এগুলোকে পূর্ণ production verification বলা হচ্ছে না।

## Local test ফলাফল

এই প্যাকেজ তৈরির সময় চালানো হয়েছে:

- `node scripts/smoke-test.mjs` — PASS
- `node scripts/security-smoke-test.mjs` — PASS

এগুলো static/smoke checks। Next.js production build/typecheck, live Supabase integration, browser end-to-end, payment sandbox/webhook পরীক্ষা এই প্যাকেজিং ধাপে সম্পন্ন হয়নি। আগে npm install timeout হয়েছিল।

## Supabase SQL migration order

`supabase/DEPLOYMENT-MIGRATION-ORDER.md` অনুসরণ করো। Fresh database হলে guide-এ দেওয়া ক্রমে schema ও migration চালাতে হবে। Existing database-এ কোনো migration অন্ধভাবে আবার চালাবে না; আগে backup ও বর্তমান schema যাচাই করতে হবে। একই কাজের historical alternative SQL ফাইলগুলো guide-এ চিহ্নিত আছে—সবগুলো একসাথে চালানো যাবে না।

## এখনো বাকি

1. Supabase Project URL ও public anon/publishable key নিজের `.env.local`-এ বসানো।
2. `SUPABASE_SERVICE_ROLE_KEY` শুধু server-side secret হিসেবে রাখা; কখনো browser/client code-এ বা chat-এ প্রকাশ না করা।
3. Supabase Auth redirect URLs, private Storage ও Realtime settings যাচাই।
4. Vercel-এ project import, environment variables, preview deploy ও production deploy।
5. Payment merchant approval না পাওয়া পর্যন্ত production payment collection বন্ধ রাখা।
6. Live build, typecheck, RLS, Storage, messaging, escrow ও payment sandbox tests।

## চালানোর সংক্ষিপ্ত নিয়ম

1. ZIP extract করো।
2. Node.js LTS ইনস্টল থাকা কম্পিউটারে এই `WorkNova` folder-এ terminal খোলো।
3. `npm install` চালাও।
4. `.env.example` কপি করে `.env.local` বানাও এবং নিজের Supabase project-এর প্রয়োজনীয় URL/key বসাও। Secret key কাউকে পাঠাবে না।
5. `npm run dev` চালিয়ে `http://localhost:3000` খোলো।

বিস্তারিত নির্দেশনা `README.md`, `DEPLOYMENT-CHECKLIST.md` ও `supabase/DEPLOYMENT-MIGRATION-ORDER.md`-এ আছে।
