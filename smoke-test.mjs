import fs from "node:fs";
import path from "node:path";
const root=process.cwd();
const requiredFiles=[
 "supabase/operations-migration.sql",
 "app/api/merchant/apply/route.ts",
 "app/api/withdrawals/route.ts",
 "app/api/admin/operations/route.ts",
 "app/api/escrow/fund/route.ts",
 "app/api/escrow/dispute/route.ts",
 "app/admin/operations/page.tsx",
 "app/merchant/page.tsx",
 "app/withdrawals/page.tsx",
 "app/escrow/page.tsx",
 "scripts/production-check.mjs",
 "supabase/profile-portfolio-migration.sql",
 "app/profile/edit/page.tsx",
 "app/freelancers/page.tsx",
 "app/freelancers/[id]/page.tsx",
 "components/ProfileEditor.tsx",
 "components/PortfolioManager.tsx",
 "supabase/messaging-migration.sql",
 "app/messages/page.tsx",
 "app/messages/[id]/page.tsx",
 "components/ChatRoom.tsx",
 "components/StartConversationButton.tsx"
];
const failures=[];
for(const f of requiredFiles) if(!fs.existsSync(path.join(root,f))) failures.push(`Missing ${f}`);
const sql=fs.readFileSync(path.join(root,"supabase/operations-migration.sql"),"utf8");
for(const token of ["worknova_request_withdrawal","worknova_review_withdrawal","worknova_fund_escrow","worknova_open_escrow_dispute","worknova_resolve_escrow","payment_audit_logs","platform_fee_records"]) if(!sql.includes(token)) failures.push(`Migration missing ${token}`);
const profileSql=fs.readFileSync(path.join(root,"supabase/profile-portfolio-migration.sql"),"utf8");
for(const token of ["portfolio_projects","Published portfolio projects are public","Freelancers manage own portfolio projects","headline","hourly_rate"]) if(!profileSql.includes(token)) failures.push(`Profile migration missing ${token}`);
const messagingSql=fs.readFileSync(path.join(root,"supabase/messaging-migration.sql"),"utf8");
for(const token of ["worknova_start_conversation","worknova_is_conversation_participant","worknova-chat-files","Participants can send messages","file_size_limit=10485760"]) if(!messagingSql.includes(token)) failures.push(`Messaging migration missing ${token}`);
const clientFiles=["components/ChatRoom.tsx","components/StartConversationButton.tsx","components/ProfileEditor.tsx","components/PortfolioManager.tsx","components/MerchantApplicationForm.tsx","components/WithdrawalForm.tsx","components/EscrowActions.tsx","app/admin/operations/panel.tsx"];
for(const f of clientFiles){const s=fs.readFileSync(path.join(root,f),"utf8");if(s.includes("SUPABASE_SERVICE_ROLE_KEY")||s.includes("createAdminClient"))failures.push(`Server credential usage found in client module: ${f}`);}
if(failures.length){console.error("WorkNova smoke tests FAILED");for(const x of failures)console.error("- "+x);process.exit(1);}
console.log(`WorkNova smoke tests passed (${requiredFiles.length} required files, 7 payment SQL workflow markers, profile/portfolio and messaging migration markers, client-secret scan).`);
