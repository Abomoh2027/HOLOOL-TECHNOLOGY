import { createClient } from "npm:@supabase/supabase-js@2.120.0";

// Staff-only: anonymize a customer account after an approved deletion request.
// Personal data is erased and the login is disabled; orders, invoices, quotes and tickets are
// kept without identity for accounting. The auth.users row is not deleted (RESTRICT foreign keys).

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, apikey, x-client-info, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
  "Content-Type": "application/json",
};

function json(status: number, data: unknown) {
  return new Response(JSON.stringify(data), { status, headers: corsHeaders });
}

function parseKeyMap(name: string): Record<string, string> {
  try {
    const parsed = JSON.parse(Deno.env.get(name) ?? "{}");
    return parsed && typeof parsed === "object" ? parsed : {};
  } catch {
    return {};
  }
}

const uuidPattern = /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i;

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: corsHeaders });
  if (req.method !== "POST") return json(405, { error: "method_not_allowed" });
  if (!(req.headers.get("content-type") ?? "").toLowerCase().includes("application/json")) {
    return json(415, { error: "json_content_type_required" });
  }
  if (Number(req.headers.get("content-length") ?? "0") > 2_048) return json(413, { error: "body_too_large" });

  let body: Record<string, unknown>;
  try {
    const raw = await req.text();
    if (new TextEncoder().encode(raw).byteLength > 2_048) return json(413, { error: "body_too_large" });
    const parsed = JSON.parse(raw);
    if (!parsed || typeof parsed !== "object" || Array.isArray(parsed)) return json(400, { error: "json_object_required" });
    body = parsed as Record<string, unknown>;
  } catch {
    return json(400, { error: "invalid_json" });
  }

  const userId = typeof body.user_id === "string" ? body.user_id.trim() : "";
  if (!uuidPattern.test(userId)) return json(400, { error: "valid_user_id_required" });
  // Explicit confirmation guards against accidental calls; this operation cannot be undone.
  if (body.confirm !== true) return json(400, { error: "confirm_true_required" });

  const url = Deno.env.get("SUPABASE_URL");
  const serviceKey = parseKeyMap("SUPABASE_SECRET_KEYS").default ?? Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  const publishableKey = parseKeyMap("SUPABASE_PUBLISHABLE_KEYS").default ?? Deno.env.get("SUPABASE_ANON_KEY");
  if (!url || !serviceKey || !publishableKey) return json(503, { error: "supabase_configuration_missing" });

  const authHeader = req.headers.get("Authorization") ?? "";
  if (!authHeader.startsWith("Bearer ")) return json(401, { error: "authentication_required" });
  const token = authHeader.slice("Bearer ".length);

  const userClient = createClient(url, publishableKey, {
    auth: { persistSession: false, autoRefreshToken: false },
    global: { headers: { Authorization: authHeader } },
  });
  const { data: caller, error: callerError } = await userClient.auth.getUser(token);
  if (callerError || !caller.user) return json(401, { error: "invalid_session" });

  const { data: allowed, error: permissionError } = await userClient.rpc(
    "current_user_has_permission",
    { p_permission_key: "users.manage" },
  );
  if (permissionError || allowed !== true) return json(403, { error: "users_manage_permission_required" });

  if (caller.user.id === userId) return json(409, { error: "cannot_anonymize_own_account" });

  const admin = createClient(url, serviceKey, {
    auth: { persistSession: false, autoRefreshToken: false },
  });

  // 1) Database anonymization (atomic; refuses staff and active role holders).
  const { data: counts, error: dbError } = await admin.rpc("anonymize_customer_account", {
    p_user_id: userId,
    p_actor: caller.user.id,
  });
  if (dbError) {
    console.error("Account anonymization failed", dbError.code ?? "unknown");
    if (dbError.code === "P0002") return json(404, { error: "user_not_found" });
    if (dbError.code === "42501") return json(409, { error: "account_cannot_be_anonymized" });
    return json(500, { error: "anonymization_failed" });
  }

  // 2) Disable the login: unusable credentials, permanent ban, no identifying metadata.
  // Done after step 1 so a failure here can be retried; step 1 is idempotent.
  const randomPassword = crypto.randomUUID() + crypto.randomUUID();
  const { error: authError } = await admin.auth.admin.updateUserById(userId, {
    email: "deleted-" + userId + "@deleted.invalid",
    email_confirm: true,
    password: randomPassword,
    user_metadata: {},
    ban_duration: "876000h",
  });
  if (authError) {
    console.error("Auth user disable failed", authError.status ?? "unknown");
    return json(502, { error: "login_disable_failed_retry", database: counts });
  }

  return json(200, { ok: true, user_id: userId, anonymized: counts });
});
