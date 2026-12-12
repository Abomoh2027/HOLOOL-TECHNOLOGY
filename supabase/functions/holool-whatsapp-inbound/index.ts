import { createClient } from "npm:@supabase/supabase-js@2.120.0";
import twilio from "npm:twilio@6.3.1";

const xml = (status = 200) =>
  new Response("<Response/>", { status, headers: { "Content-Type": "text/xml; charset=utf-8" } });

Deno.serve(async (req: Request) => {
  if (req.method !== "POST") return xml(405);

  try {
    const authToken = Deno.env.get("TWILIO_AUTH_TOKEN");
    const url = Deno.env.get("SUPABASE_URL");
    const secretKeys = JSON.parse(Deno.env.get("SUPABASE_SECRET_KEYS") ?? "{}");
    const secretKey = secretKeys.default ?? Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
    if (!authToken || !url || !secretKey) return xml(500);

    const signature = req.headers.get("X-Twilio-Signature") ?? "";
    const formData = await req.formData();
    const params: Record<string, string> = {};
    formData.forEach((value, key) => { params[key] = String(value); });

    if (!twilio.validateRequest(authToken, signature, req.url, params)) return xml(403);

    const to = params.To ?? "";
    const from = params.From ?? "";
    const body = (params.Body ?? "").slice(0, 5000);
    const messageSid = params.MessageSid ?? "";
    const profileName = (params.ProfileName ?? "").slice(0, 120);
    if (!to.startsWith("whatsapp:") || !from.startsWith("whatsapp:") || !messageSid) return xml(400);

    const admin = createClient(url, secretKey, { auth: { persistSession: false, autoRefreshToken: false } });
    const { data: channel } = await admin.from("communication_channels")
      .select("id, organization_id, sender_address")
      .eq("sender_address", to)
      .eq("channel", "whatsapp")
      .eq("provider", "twilio")
      .eq("is_active", true)
      .maybeSingle();
    if (!channel) return xml(404);

    const phone = from.replace(/^whatsapp:/, "");
    if (!/^\+[1-9]\d{7,14}$/.test(phone)) return xml(400);

    const now = new Date().toISOString();
    const keyword = body.trim().toUpperCase();
    const isStop = ["STOP", "STOPALL", "UNSUBSCRIBE", "CANCEL", "END", "QUIT"].includes(keyword);
    const isStart = ["START", "UNSTOP"].includes(keyword);

    const contactUpdate: Record<string, unknown> = {
      organization_id: channel.organization_id,
      phone,
      last_inbound_at: now,
      updated_at: now,
    };
    if (profileName) contactUpdate.display_name = profileName;
    if (isStart) {
      contactUpdate.whatsapp_opt_in = true;
      contactUpdate.consent_source = "whatsapp_keyword_start";
      contactUpdate.consented_at = now;
      contactUpdate.opted_out_at = null;
    }
    if (isStop) {
      contactUpdate.whatsapp_opt_in = false;
      contactUpdate.opted_out_at = now;
    }

    const { data: contact, error: contactError } = await admin.from("communication_contacts")
      .upsert(contactUpdate, { onConflict: "organization_id,phone" })
      .select("id")
      .single();
    if (contactError || !contact) return xml(500);

    await admin.from("communication_messages").upsert({
      organization_id: channel.organization_id,
      contact_id: contact.id,
      direction: "inbound",
      channel: "whatsapp",
      sender_address: to,
      recipient_address: from,
      message_body: body,
      provider_message_sid: messageSid,
      status: "received",
      received_at: now,
      updated_at: now,
    }, { onConflict: "provider_message_sid", ignoreDuplicates: true });

    return xml(200);
  } catch (_error) {
    return xml(500);
  }
});