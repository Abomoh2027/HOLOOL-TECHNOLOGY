import { createClient } from "npm:@supabase/supabase-js@2.120.0";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, apikey, content-type, x-client-info",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};
const json = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), { status, headers: { ...corsHeaders, "Content-Type": "application/json" } });
const sleep = (ms: number) => new Promise((resolve) => setTimeout(resolve, ms));

async function rateBucketHash(secret: string, value: string): Promise<string> {
  const key = await crypto.subtle.importKey(
    "raw",
    new TextEncoder().encode(secret),
    { name: "HMAC", hash: "SHA-256" },
    false,
    ["sign"],
  );
  const digest = await crypto.subtle.sign("HMAC", key, new TextEncoder().encode(value));
  return Array.from(new Uint8Array(digest))
    .map((byte) => byte.toString(16).padStart(2, "0"))
    .join("");
}

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: corsHeaders });
  if (req.method !== "POST") return json({ error: "Method not allowed" }, 405);

  try {
    const authHeader = req.headers.get("Authorization");
    if (!authHeader?.startsWith("Bearer ")) return json({ error: "Unauthorized" }, 401);

    const url = Deno.env.get("SUPABASE_URL");
    const pubKeys = JSON.parse(Deno.env.get("SUPABASE_PUBLISHABLE_KEYS") ?? "{}");
    const publishableKey = pubKeys.default ?? Deno.env.get("SUPABASE_ANON_KEY");
    const secretKeys = JSON.parse(Deno.env.get("SUPABASE_SECRET_KEYS") ?? "{}");
    const secretKey = secretKeys.default ?? Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
    if (!url || !publishableKey || !secretKey) return json({ error: "Supabase keys are not configured" }, 500);

    const token = authHeader.slice("Bearer ".length);
    const userClient = createClient(url, publishableKey, {
      auth: { persistSession: false, autoRefreshToken: false },
      global: { headers: { Authorization: authHeader } },
    });
    const { data: userData, error: userError } = await userClient.auth.getUser(token);
    if (userError || !userData.user) return json({ error: "Invalid session" }, 401);

    const admin = createClient(url, secretKey, { auth: { persistSession: false, autoRefreshToken: false } });
    const contentType = req.headers.get("content-type") ?? "";
    if (!contentType.toLowerCase().includes("application/json")) {
      return json({ error: "Content-Type must be application/json" }, 415);
    }
    const declaredLength = Number(req.headers.get("content-length") ?? "0");
    if (declaredLength > 32_768) return json({ error: "Request body is too large" }, 413);
    const rawBody = await req.text();
    if (new TextEncoder().encode(rawBody).byteLength > 32_768) {
      return json({ error: "Request body is too large" }, 413);
    }
    let input: Record<string, unknown>;
    try {
      const parsed = JSON.parse(rawBody);
      if (!parsed || typeof parsed !== "object" || Array.isArray(parsed)) {
        return json({ error: "A JSON object is required" }, 400);
      }
      input = parsed as Record<string, unknown>;
    } catch {
      return json({ error: "Invalid JSON body" }, 400);
    }
    const organizationId = String(input.organizationId ?? "");
    const channelId = String(input.channelId ?? "");
    const templateId = input.templateId ? String(input.templateId) : null;
    const message = typeof input.message === "string" ? input.message.trim() : "";
    const campaignName = String(input.campaignName ?? "WhatsApp notification").slice(0, 120);

    if (!/^[0-9a-f-]{36}$/i.test(organizationId) || !/^[0-9a-f-]{36}$/i.test(channelId)) {
      return json({ error: "organizationId and channelId must be valid UUIDs" }, 400);
    }

    const rawRecipients = Array.isArray(input.recipients)
      ? input.recipients
      : (typeof input.phone === "string" ? [{ phone: input.phone }] : []);
    if (rawRecipients.length < 1 || rawRecipients.length > 30) {
      return json({ error: "Send between 1 and 30 recipients per request" }, 400);
    }
    const recipientMap = new Map<string, { phone: string; variables?: Record<string, unknown> }>();
    for (const rawRecipient of rawRecipients) {
      const phone = String(rawRecipient?.phone ?? "");
      const variables = rawRecipient?.variables && typeof rawRecipient.variables === "object" &&
        !Array.isArray(rawRecipient.variables)
        ? rawRecipient.variables as Record<string, unknown>
        : undefined;
      if (!recipientMap.has(phone)) recipientMap.set(phone, { phone, variables });
    }
    const recipients = [...recipientMap.values()];
    if (recipients.some((r: any) => !/^\+[1-9]\d{7,14}$/.test(r.phone))) {
      return json({ error: "All recipient phone numbers must be in E.164 format" }, 400);
    }
    if (!templateId && (!message || message.length > 3500)) {
      return json({ error: "A message between 1 and 3500 characters is required when no template is selected" }, 400);
    }

    const { data: membership } = await admin.from("organization_memberships")
      .select("membership_role")
      .eq("organization_id", organizationId)
      .eq("user_id", userData.user.id)
      .eq("status", "active")
      .in("membership_role", ["owner", "admin"])
      .maybeSingle();
    if (!membership) return json({ error: "Only active organization owners or admins may send WhatsApp messages" }, 403);

    const { data: channel } = await admin.from("communication_channels")
      .select("id, sender_address, is_sandbox")
      .eq("id", channelId)
      .eq("organization_id", organizationId)
      .eq("channel", "whatsapp")
      .eq("provider", "twilio")
      .eq("is_active", true)
      .maybeSingle();
    if (!channel) return json({ error: "Active WhatsApp sender not found for this organization" }, 400);

    const bucketHash = await rateBucketHash(
      secretKey,
      "whatsapp:" + organizationId + ":" + userData.user.id,
    );
    const { data: rateAllowed, error: rateError } = await admin.rpc("check_public_form_rate_limit", {
      p_form_key: "whatsapp",
      p_bucket_hash: bucketHash,
      p_limit: 5,
      p_window_seconds: 900,
    });
    if (rateError) {
      console.error("WhatsApp rate limiter unavailable", rateError.code ?? "unknown");
      return json({ error: "WhatsApp send protection is temporarily unavailable" }, 503);
    }
    if (rateAllowed !== true) {
      return json({ error: "WhatsApp send limit reached. Try again later." }, 429);
    }

    if (channel.is_sandbox && recipients.length > 8) {
      return json({ error: "Sandbox testing is limited to 8 recipients per request to avoid timeout and respect Sandbox rate limits." }, 400);
    }

    let template: { id: string; content_sid: string; category: string } | null = null;
    if (templateId) {
      const { data } = await admin.from("communication_templates")
        .select("id, content_sid, category")
        .eq("id", templateId)
        .eq("organization_id", organizationId)
        .eq("channel", "whatsapp")
        .eq("is_active", true)
        .maybeSingle();
      if (!data) return json({ error: "Approved WhatsApp template not found" }, 400);
      template = data;
    }

    const uniquePhones = [...new Set(recipients.map((r: any) => r.phone))];
    const { data: contacts } = await admin.from("communication_contacts")
      .select("id, phone, whatsapp_opt_in, opted_out_at, last_inbound_at")
      .eq("organization_id", organizationId)
      .in("phone", uniquePhones);

    const contactMap = new Map((contacts ?? []).map((c: any) => [c.phone, c]));
    const now = Date.now();
    const eligible: Array<{ recipient: any; contact: any }> = [];
    const blocked: Array<{ phone: string; reason: string }> = [];

    for (const recipient of recipients) {
      const contact = contactMap.get(recipient.phone) as any;
      if (!contact) {
        blocked.push({ phone: recipient.phone, reason: "Contact not registered for this organization" });
        continue;
      }
      if (contact.opted_out_at) {
        blocked.push({ phone: recipient.phone, reason: "Contact has opted out of WhatsApp messages" });
        continue;
      }
      const withinServiceWindow = !!contact.last_inbound_at &&
        (now - new Date(contact.last_inbound_at).getTime()) < 24 * 60 * 60 * 1000;
      if (template) {
        if (!contact.whatsapp_opt_in) {
          blocked.push({ phone: recipient.phone, reason: "WhatsApp opt-in is required for template/bulk messages" });
          continue;
        }
      } else if (!withinServiceWindow) {
        blocked.push({ phone: recipient.phone, reason: "Free-form messages are allowed only within 24 hours of the user's latest message; otherwise use an approved template and opt-in" });
        continue;
      }
      eligible.push({ recipient, contact });
    }
    if (eligible.length === 0) return json({ error: "No eligible recipients", blocked }, 400);

    const accountSid = Deno.env.get("TWILIO_ACCOUNT_SID");
    const apiKeySid = Deno.env.get("TWILIO_API_KEY_SID");
    const apiKeySecret = Deno.env.get("TWILIO_API_KEY_SECRET");
    if (!accountSid || !apiKeySid || !apiKeySecret) {
      return json({ error: "Twilio API credentials are not configured in Edge Function Secrets" }, 500);
    }

    const callbackUrl = url + "/functions/v1/holool-whatsapp-status";
    const { data: campaign, error: campaignError } = await admin.from("communication_campaigns")
      .insert({
        organization_id: organizationId,
        created_by: userData.user.id,
        campaign_name: campaignName,
        channel: "whatsapp",
        campaign_type: eligible.length > 1 ? "bulk" : "notification",
        template_id: template?.id ?? null,
        status: "processing",
        total_recipients: eligible.length,
      })
      .select("id")
      .single();
    if (campaignError || !campaign) return json({ error: "Could not create campaign record" }, 500);

    const results: Array<{ phone: string; status: string; sid?: string; error?: string }> = [];
    let sentCount = 0;
    let failedCount = 0;

    for (let i = 0; i < eligible.length; i++) {
      const item = eligible[i];
      if (channel.is_sandbox && i > 0) await sleep(3100);

      const { data: messageRow, error: logError } = await admin.from("communication_messages")
        .insert({
          organization_id: organizationId,
          campaign_id: campaign.id,
          contact_id: item.contact.id,
          created_by: userData.user.id,
          direction: "outbound",
          channel: "whatsapp",
          sender_address: channel.sender_address,
          recipient_address: "whatsapp:" + item.recipient.phone,
          message_body: template ? null : message,
          template_id: template?.id ?? null,
          status: "queued",
        })
        .select("id")
        .single();
      if (logError || !messageRow) {
        failedCount++;
        results.push({ phone: item.recipient.phone, status: "failed", error: "Could not create message log" });
        continue;
      }

      const form = new URLSearchParams({
        To: "whatsapp:" + item.recipient.phone,
        From: channel.sender_address,
        StatusCallback: callbackUrl,
      });
      if (template) {
        form.set("ContentSid", template.content_sid);
        if (item.recipient.variables && Object.keys(item.recipient.variables).length) {
          form.set("ContentVariables", JSON.stringify(item.recipient.variables));
        }
      } else {
        form.set("Body", message);
      }

      try {
        const twilioResponse = await fetch(
          "https://api.twilio.com/2010-04-01/Accounts/" + accountSid + "/Messages.json",
          {
            method: "POST",
            headers: {
              Authorization: "Basic " + btoa(apiKeySid + ":" + apiKeySecret),
              "Content-Type": "application/x-www-form-urlencoded",
            },
            body: form.toString(),
            signal: AbortSignal.timeout(15_000),
          },
        );
        const payload = await twilioResponse.json();
        if (!twilioResponse.ok) {
          failedCount++;
          const errorText = String(payload.message ?? "Twilio rejected message").slice(0, 500);
          await admin.from("communication_messages").update({
            status: "failed",
            error_code: payload.code ? String(payload.code) : null,
            error_message: errorText,
            updated_at: new Date().toISOString(),
          }).eq("id", messageRow.id);
          results.push({ phone: item.recipient.phone, status: "failed", error: errorText });
          continue;
        }

        sentCount++;
        await admin.from("communication_messages").update({
          provider_message_sid: payload.sid,
          status: payload.status ?? "queued",
          sent_at: new Date().toISOString(),
          updated_at: new Date().toISOString(),
        }).eq("id", messageRow.id);
        results.push({ phone: item.recipient.phone, status: payload.status ?? "queued", sid: payload.sid });
      } catch (error) {
        failedCount++;
        const errorText = error instanceof Error ? error.message.slice(0, 500) : "Twilio request failed";
        await admin.from("communication_messages").update({
          status: "failed",
          error_message: errorText,
          updated_at: new Date().toISOString(),
        }).eq("id", messageRow.id);
        results.push({ phone: item.recipient.phone, status: "failed", error: errorText });
      }
    }

    const finalStatus = failedCount === 0 ? "completed" : (sentCount > 0 ? "partial" : "failed");
    await admin.from("communication_campaigns").update({
      status: finalStatus,
      sent_count: sentCount,
      failed_count: failedCount,
      completed_at: new Date().toISOString(),
    }).eq("id", campaign.id);

    return json({
      campaignId: campaign.id,
      totalRequested: recipients.length,
      acceptedByTwilio: sentCount,
      failed: failedCount,
      blocked,
      results,
      note: "Twilio acceptance is not the same as WhatsApp delivery; use status callbacks for delivered/read states.",
    });
  } catch (error) {
    const message = error instanceof Error ? error.message : "Unexpected error";
    return json({ error: message }, 400);
  }
});