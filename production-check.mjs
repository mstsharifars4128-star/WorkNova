const required = [
  "NEXT_PUBLIC_SUPABASE_URL",
  "NEXT_PUBLIC_SUPABASE_ANON_KEY",
  "SUPABASE_SERVICE_ROLE_KEY",
  "SSLCOMMERZ_STORE_ID",
  "SSLCOMMERZ_STORE_PASSWORD"
];
const missing = required.filter((key) => !process.env[key]);
const production = process.env.NODE_ENV === "production" || process.env.SSLCOMMERZ_SANDBOX === "false";
const errors = [];
if (missing.length) errors.push(`Missing environment variables: ${missing.join(", ")}`);
if (process.env.SSLCOMMERZ_SANDBOX === "false" && process.env.WORKNOVA_PRODUCTION_APPROVED !== "true") errors.push("Live gateway blocked: set WORKNOVA_PRODUCTION_APPROVED=true only after legal, provider, security and operational sign-off.");
if (errors.length) { console.error("WORKNOVA PRODUCTION CHECK FAILED"); errors.forEach((e) => console.error(`- ${e}`)); process.exit(1); }
console.log("Environment preflight passed. This does NOT certify provider approval, legal compliance, payout settlement, security, or production readiness.");
