import { createClient } from "npm:@supabase/supabase-js@2.120.0";
import twilio from "npm:twilio@6.3.1";

const response = (status = 200) =>
  new Response("", { status, headers: { "Content-Type": "text/plain" } });

Deno.serve(async (req: Request) => {
  if (req.method !== "POST") return response(405);
  try {
    const authToken = Deno.env.get("TWILIO_AUTH_TOKEN");
    const url = Deno.env.get("SUPABASE_URL");
    const secretKeys = JSON.parse(Deno.env.get("SUPABASE_SECRET_KEYS") ?? "{}");
    const secretKey = secretKeys.default ?? Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
    if (!authToken || !url || !secretKey) return response(500);

    const signature = req.headers.get("X-Twilio-Signature") ?? "";
    const formData = await req.formData();
    const params: Record<string, string> = {};
    formData.forEach((value, key) => { params[key] = String(value); });

    const valid = twilio.validateRequest(authToken, signature, req.url, params);
    if (!valid) return response(403);

    const sid = params.MessageSid ?? "";
    const rawStatus = (params.MessageStatus ?? "").toLowerCase();
    const allowed = ["queued", "accepted", "sending", "sent", "delivered", "read", "failed", "undelivered"];
    if (!sid || !allowed.includes(rawStatus)) return response(400);

    const admin = createClient(url, secretKey, { auth: { persistSession: false, autoRefreshToken: false } });
    const now = new Date().toISOString();
    const update: Record<string, unknown> = {
      status: rawStatus,
      updated_at: now,
      error_code: params.ErrorCode || null,
      error_message: params.ErrorMessage ? params.ErrorMessage.slice(0, 500) : null,
    };
    if (rawStatus === "delivered") update.delivered_at = now;
    if (rawStatus === "read") update.read_at = now;

    const { error } = await admin.from("communication_messages")
      .update(update)
      .eq("provider_message_sid", sid);
    if (error) return response(500);
    return response(200);
  } catch (_error) {
    return response(500);
  }
});