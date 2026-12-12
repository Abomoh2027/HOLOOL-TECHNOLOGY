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
  const raw = Deno.env.get(name) ?? "{}";
  try {
    const parsed = JSON.parse(raw);
    return parsed && typeof parsed === "object" ? parsed : {};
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
  if (!url || !publishableKey || !secretKey) {
    return json({ error: "Supabase function keys are not configured" }, 500);
  }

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

  let requestedLimit = 50;
  try {
    const raw = await req.text();
    if (raw.length > 4096) return json({ error: "Request body is too large" }, 413);
    if (raw.trim()) {
      const input = JSON.parse(raw);
      if (!input || typeof input !== "object" || Array.isArray(input)) {
        return json({ error: "A JSON object is required" }, 400);
      }
      if (input.limit !== undefined) requestedLimit = Number(input.limit);
    }
  } catch {
    return json({ error: "Invalid JSON body" }, 400);
  }
  if (!Number.isInteger(requestedLimit) || requestedLimit < 1 || requestedLimit > 100) {
    return json({ error: "limit must be an integer between 1 and 100" }, 400);
  }

  const admin = createClient(url, secretKey, {
    auth: { persistSession: false, autoRefreshToken: false },
  });
  const { data: deliveries, error: claimError } = await admin.rpc(
    "claim_pending_push_notifications",
    { p_limit: requestedLimit },
  );
  if (claimError) {
    console.error("claim_pending_push_notifications failed", claimError.code ?? "unknown");
    return json({ error: "Could not claim pending push notifications" }, 500);
  }
  if (!Array.isArray(deliveries) || deliveries.length === 0) {
    return json({ ok: true, claimed_devices: 0, accepted: 0, failed: 0, message: "No pending Expo push notifications" });
  }

  const expoAccessToken = Deno.env.get("EXPO_ACCESS_TOKEN");
  const expoHeaders: Record<string, string> = { "Content-Type": "application/json" };
  if (expoAccessToken) expoHeaders.Authorization = `Bearer ${expoAccessToken}`;

  let accepted = 0;
  let failed = 0;
  let batchErrors = 0;

  for (const batch of chunks(deliveries, 100)) {
    const messages = batch.map((item: any) => ({
      to: item.push_token,
      title: String(item.title ?? "").slice(0, 180),
      body: String(item.body ?? "").slice(0, 1500),
      sound: "default",
      priority: "high",
      channelId: "default",
      data: {
        notification_id: item.notification_id,
        action_url: item.action_url ?? null,
        payload: item.payload ?? {},
      },
    }));

    let tickets: any[] = [];
    try {
      const response = await fetch("https://exp.host/--/api/v2/push/send", {
        method: "POST",
        headers: expoHeaders,
        body: JSON.stringify(messages),
        signal: AbortSignal.timeout(15_000),
      });
      const result = await response.json().catch(() => ({}));
      if (!response.ok) {
        batchErrors++;
        const code = `EXPO_HTTP_${response.status}`;
        const message = String(result?.errors?.[0]?.message ?? "Expo Push Service request failed").slice(0, 900);
        for (const item of batch as any[]) {
          await admin.rpc("record_push_notification_ticket", {
            p_notification_id: item.notification_id,
            p_device_token_id: item.device_token_id,
            p_attempt_number: item.attempt_number,
            p_ticket_id: null,
            p_ticket_status: "failed",
            p_error_code: code,
            p_error_message: message,
          });
          failed++;
        }
        continue;
      }
      if (!Array.isArray(result?.data) || result.data.length !== batch.length) {
        batchErrors++;
        for (const item of batch as any[]) {
          await admin.rpc("record_push_notification_ticket", {
            p_notification_id: item.notification_id,
            p_device_token_id: item.device_token_id,
            p_attempt_number: item.attempt_number,
            p_ticket_id: null,
            p_ticket_status: "failed",
            p_error_code: "INVALID_EXPO_RESPONSE",
            p_error_message: "Expo returned an unexpected ticket response.",
          });
          failed++;
        }
        continue;
      }
      tickets = result.data;
    } catch (error) {
      batchErrors++;
      const message = error instanceof Error ? error.message.slice(0, 900) : "Network error";
      for (const item of batch as any[]) {
        await admin.rpc("record_push_notification_ticket", {
          p_notification_id: item.notification_id,
          p_device_token_id: item.device_token_id,
          p_attempt_number: item.attempt_number,
          p_ticket_id: null,
          p_ticket_status: "failed",
          p_error_code: "NETWORK_ERROR",
          p_error_message: message,
        });
        failed++;
      }
      continue;
    }

    for (let i = 0; i < batch.length; i++) {
      const item: any = batch[i];
      const ticket: any = tickets[i];
      const ok = ticket?.status === "ok" && typeof ticket?.id === "string";
      const errorCode = ticket?.details?.error ? String(ticket.details.error).slice(0, 120) : null;
      const errorMessage = ticket?.message ? String(ticket.message).slice(0, 900) : null;

      const { error: recordError } = await admin.rpc("record_push_notification_ticket", {
        p_notification_id: item.notification_id,
        p_device_token_id: item.device_token_id,
        p_attempt_number: item.attempt_number,
        p_ticket_id: ok ? ticket.id : null,
        p_ticket_status: ok ? "accepted" : "failed",
        p_error_code: errorCode,
        p_error_message: errorMessage,
      });
      if (recordError) {
        console.error("record_push_notification_ticket failed", recordError.code ?? "unknown");
        failed++;
      } else if (ok) {
        accepted++;
      } else {
        failed++;
      }
    }
  }

  return json({
    ok: true,
    claimed_devices: deliveries.length,
    accepted_by_expo: accepted,
    failed,
    batch_errors: batchErrors,
    note: "An Expo ticket means the push was accepted by Expo, not confirmed as delivered to the device.",
  });
});
