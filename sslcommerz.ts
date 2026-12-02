type CheckoutInput = {
  tranId: string; amount: number; customerName: string; customerEmail: string;
  successUrl: string; failUrl: string; cancelUrl: string; ipnUrl: string; phone: string;
};
const configured = () => Boolean(process.env.SSLCOMMERZ_STORE_ID && process.env.SSLCOMMERZ_STORE_PASSWORD);
export async function createSslCommerzSession(input: CheckoutInput) {
  if (!configured()) throw new Error("SSLCommerz merchant credentials are not configured.");
  const sandbox = process.env.SSLCOMMERZ_SANDBOX !== "false";
  const endpoint = sandbox
    ? "https://sandbox.sslcommerz.com/gwprocess/v4/api.php"
    : "https://securepay.sslcommerz.com/gwprocess/v4/api.php";
  const form = new URLSearchParams({
    store_id: process.env.SSLCOMMERZ_STORE_ID!,
    store_passwd: process.env.SSLCOMMERZ_STORE_PASSWORD!,
    total_amount: input.amount.toFixed(2),
    currency: "BDT",
    tran_id: input.tranId,
    success_url: input.successUrl,
    fail_url: input.failUrl,
    cancel_url: input.cancelUrl,
    ipn_url: input.ipnUrl,
    cus_name: input.customerName.slice(0, 50) || "WorkNova user",
    cus_email: input.customerEmail.slice(0, 50),
    cus_add1: "Not provided",
    cus_city: "Not provided",
    cus_country: "Bangladesh",
    cus_phone: input.phone.replace(/\D/g, "").replace(/^88/, "").slice(-11),
    shipping_method: "NO",
    product_name: "WorkNova wallet deposit",
    product_category: "Digital Service",
    product_profile: "general",
    value_a: "worknova_wallet_deposit"
  });
  const response = await fetch(endpoint, { method: "POST", headers: { "Content-Type": "application/x-www-form-urlencoded" }, body: form, cache: "no-store" });
  if (!response.ok) throw new Error("Payment provider could not create a checkout session.");
  const result = await response.json();
  if (result.status !== "SUCCESS" || !result.GatewayPageURL) throw new Error("Payment provider rejected the checkout request.");
  return { url: String(result.GatewayPageURL), sessionKey: result.sessionkey ? String(result.sessionkey) : null };
}
export async function validateSslCommerzPayment(valId: string) {
  if (!configured()) throw new Error("SSLCommerz merchant credentials are not configured.");
  const sandbox = process.env.SSLCOMMERZ_SANDBOX !== "false";
  const endpoint = sandbox
    ? "https://sandbox.sslcommerz.com/validator/api/validationserverAPI.php"
    : "https://securepay.sslcommerz.com/validator/api/validationserverAPI.php";
  const url = new URL(endpoint);
  url.searchParams.set("val_id", valId);
  url.searchParams.set("store_id", process.env.SSLCOMMERZ_STORE_ID!);
  url.searchParams.set("store_passwd", process.env.SSLCOMMERZ_STORE_PASSWORD!);
  url.searchParams.set("format", "json");
  const response = await fetch(url, { cache: "no-store" });
  if (!response.ok) throw new Error("Payment validation service unavailable.");
  return await response.json() as {
    status?: string; tran_id?: string; amount?: string; currency?: string;
    risk_level?: string; val_id?: string; bank_tran_id?: string; card_type?: string;
  };
}