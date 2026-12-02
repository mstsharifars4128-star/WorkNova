import { readFileSync, existsSync } from "node:fs";
import { join } from "node:path";
import assert from "node:assert/strict";

const read = (file) => readFileSync(join(process.cwd(), file), "utf8");
const checkout = read("app/api/payments/checkout/route.ts");
const ipn = read("app/api/payments/ipn/route.ts");
const returns = read("app/api/payments/return/route.ts");
const sql = read("supabase/payment-migration.sql");
const hardening = read("supabase/payment-security-migration.sql");
const admin = read("lib/supabase/admin.ts");
const config = read("next.config.mjs");

assert.match(checkout, /auth\.getUser\(\)/, "checkout must authenticate the user");
assert.match(checkout, /payment_checkout_attempts/, "checkout must apply persistent throttling");
assert.match(checkout, /max\(500000\)/, "checkout amount must have an upper bound");
assert.match(ipn, /validateSslCommerzPayment\(valId\)/, "IPN must validate with the provider server");
for (const field of ["validStatus", "validAmount", "validCurrency", "validTransaction", "validValidationId", "lowRisk"]) {
  assert.ok(ipn.includes(field), `IPN must verify ${field}`);
}
assert.match(ipn, /worknova_complete_deposit/, "wallet credit must use atomic database RPC");
assert.match(sql, /security definer/i, "deposit RPC must be database controlled");
assert.match(sql, /revoke all on function/i, "deposit RPC must revoke client execution");
assert.match(returns, /Browser redirects are informational/, "browser return must not be authoritative");
assert.doesNotMatch(returns, /worknova_complete_deposit/, "browser return must never credit funds");
assert.match(hardening, /enable row level security/i, "checkout attempt table must have RLS");
assert.match(admin, /SUPABASE_SERVICE_ROLE_KEY/, "service role key must remain server-only");
assert.doesNotMatch(admin, /NEXT_PUBLIC_SUPABASE_SERVICE_ROLE_KEY/, "service key must not be public");
assert.match(config, /X-Frame-Options/);
assert.match(config, /X-Content-Type-Options/);
assert.ok(existsSync(".env.example"));
console.log("WorkNova payment/security smoke tests: PASS (static checks only)");
console.log("Note: provider sandbox, database RLS, live webhook and browser flows require environment-backed integration tests.");
