import { createClient } from "npm:@supabase/supabase-js@2.120.0";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, apikey, content-type, x-client-info",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};
const json = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders, "Content-Type": "application/json" },
  });

function parseKeyMap(name: string): Record<string, string> {
  try {
    const value = JSON.parse(Deno.env.get(name) ?? "{}");
    return value && typeof value === "object" ? value : {};
  } catch {
    return {};
  }
}
function chunks<T>(items: T[], size: number): T[][] {
  const result: T[][] = [];
  for (let i = 0; i < items.length; i += size) result.push(items.slice(i, i + size));
  return result;
}

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: corsHeaders });
  if (req.method !== "POST") return json({ error: "Method not allowed" }, 405);

  const authHeader = req.headers.get("Authorization") ?? "";
  if (!authHeader.startsWith("Bearer ")) return json({ error: "Authentication is required" }, 401);

  const url = Deno.env.get("SUPABASE_URL");
  const publishableKeys = parseKeyMap("SUPABASE_PUBLISHABLE_KEYS");
  const secretKeys = parseKeyMap("SUPABASE_SECRET_KEYS");
  const publishableKey = publishableKeys.default ?? Deno.env.get("SUPABASE_ANON_KEY");
  const secretKey = secretKeys.default ?? Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  if (!url || !publishableKey || !secretKey) return json({ error: "Supabase function keys are not configured" }, 500);

  const token = authHeader.slice("Bearer ".length);
  const userClient = createClient(url, publishableKey, {
    auth: { persistSession: false, autoRefreshToken: false },
    global: { headers: { Authorization: authHeader } },
  });
  const { data: userData, error: userError } = await userClient.auth.getUser(token);
  if (userError || !userData.user) return json({ error: "Invalid session" }, 401);

  const { data: canSend, error: permissionError } = await userClient.rpc(
    "current_user_has_permission",
    { p_permission_key: "messaging.send" },
  );
  if (permissionError || canSend !== true) return json({ error: "Messaging send permission is required" }, 403);

  const admin = createClient(url, secretKey, {
    auth: { persistSession: false, autoRefreshToken: false },
  });
  const { data: attempts, error: claimError } = await admin.rpc(
    "claim_pending_push_receipts",
    { p_limit: 100 },
  );
  if (claimError) {
    console.error("claim_pending_push_receipts failed", claimError.code ?? "unknown");
    return json({ error: "Could not claim pending push receipts" }, 500);
  }
  if (!Array.isArray(attempts) || attempts.length === 0) {
    return json({ ok: true, checked: 0, delivered: 0, failed: 0, message: "No pending Expo receipts are ready" });
  }

  const expoAccessToken = Deno.env.get("EXPO_ACCESS_TOKEN");
  const headers: Record<string, string> = { "Content-Type": "application/json" };
  if (expoAccessToken) headers.Authorization = `Bearer ${expoAccessToken}`;

  let delivered = 0;
  let failed = 0;
  let pending = 0;

  for (const batch of chunks(attempts, 100)) {
    const ids = batch.map((item: any) => item.provider_ticket_id);
    try {
      const response = await fetch("https://exp.host/--/api/v2/push/getReceipts", {
        method: "POST",
        headers,
        body: JSON.stringify({ ids }),
        signal: AbortSignal.timeout(15_000),
      });
      const result = await response.json().catch(() => ({}));
      if (!response.ok || !result?.data) {
        for (const item of batch as any[]) {
          await admin.rpc("release_push_receipt_claim", { p_attempt_id: item.attempt_id });
          pending++;
        }
        continue;
      }

      for (const item of batch as any[]) {
        const receipt = result.data[item.provider_ticket_id];
        if (!receipt) {
          await admin.rpc("release_push_receipt_claim", { p_attempt_id: item.attempt_id });
          pending++;
          continue;
        }
        const ok = receipt.status === "ok";
        const errorCode = receipt?.details?.error ? String(receipt.details.error).slice(0, 120) : null;
        const errorMessage = receipt?.message ? String(receipt.message).slice(0, 900) : null;
        const { error: recordError } = await admin.rpc("record_push_notification_receipt", {
          p_attempt_id: item.attempt_id,
          p_receipt_status: ok ? "delivered" : "failed",
          p_error_code: errorCode,
          p_error_message: errorMessage,
        });
        if (recordError) {
          await admin.rpc("release_push_receipt_claim", { p_attempt_id: item.attempt_id });
          pending++;
        } else if (ok) {
          delivered++;
        } else {
          failed++;
        }
      }
    } catch {
      for (const item of batch as any[]) {
        await admin.rpc("release_push_receipt_claim", { p_attempt_id: item.attempt_id });
        pending++;
      }
    }
  }

  return json({
    ok: true,
    checked: attempts.length,
    confirmed_by_provider: delivered,
    failed,
    still_pending: pending,
    note: "Provider receipts confirm acceptance by FCM/APNs, not necessarily display or reading by the user.",
  });
});
