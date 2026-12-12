import { createClient } from "npm:@supabase/supabase-js@2.120.0";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, apikey, content-type, x-client-info",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};
const json = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), { status, headers: { ...corsHeaders, "Content-Type": "application/json" } });

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: corsHeaders });
  if (req.method !== "POST") return json({ error: "Method not allowed" }, 405);

  try {
    const authHeader = req.headers.get("Authorization");
    if (!authHeader?.startsWith("Bearer ")) return json({ error: "Unauthorized" }, 401);

    const supabaseUrl = Deno.env.get("SUPABASE_URL");
    const publishableKeys = JSON.parse(Deno.env.get("SUPABASE_PUBLISHABLE_KEYS") ?? "{}");
    const publishableKey = publishableKeys.default ?? Deno.env.get("SUPABASE_ANON_KEY");
    const secretKeys = JSON.parse(Deno.env.get("SUPABASE_SECRET_KEYS") ?? "{}");
    const secretKey = secretKeys.default ?? Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
    if (!supabaseUrl || !publishableKey || !secretKey) return json({ error: "Supabase keys are not configured" }, 500);

    const userClient = createClient(supabaseUrl, publishableKey, {
      auth: { persistSession: false, autoRefreshToken: false },
      global: { headers: { Authorization: authHeader } },
    });
    const token = authHeader.slice("Bearer ".length);
    const { data: userData, error: userError } = await userClient.auth.getUser(token);
    if (userError || !userData.user) return json({ error: "Invalid session" }, 401);

    const admin = createClient(supabaseUrl, secretKey, {
      auth: { persistSession: false, autoRefreshToken: false },
    });

    const input = await req.json();
    const organizationId = String(input.organizationId ?? "");
    const phone = String(input.phone ?? "");
    const consentConfirmed = input.consentConfirmed === true;
    const consentSource = String(input.consentSource ?? "").slice(0, 120);
    const displayName = input.displayName ? String(input.displayName).slice(0, 120) : null;

    if (!/^[0-9a-f-]{36}$/i.test(organizationId) || !/^\+[1-9]\d{7,14}$/.test(phone)) {
      return json({ error: "A valid organizationId and E.164 phone number are required" }, 400);
    }
    if (consentConfirmed && !consentSource.trim()) {
      return json({ error: "consentSource is required when recording opt-in" }, 400);
    }

    const { data: hasGlobalMessagingManage, error: permissionError } = await userClient
      .rpc("current_user_has_permission", { p_permission_key: "messaging.manage" });
    const isGlobalMessagingManager = !permissionError && hasGlobalMessagingManage === true;

    if (!isGlobalMessagingManager) {
      const { data: membership, error: membershipError } = await admin
        .from("organization_memberships")
        .select("membership_role")
        .eq("organization_id", organizationId)
        .eq("user_id", userData.user.id)
        .eq("status", "active")
        .in("membership_role", ["owner", "admin"])
        .maybeSingle();

      if (membershipError || !membership) {
        return json({ error: "Only an active organization owner/admin or a global messaging manager may manage contacts" }, 403);
      }
    }

    const now = new Date().toISOString();
    const record: Record<string, unknown> = {
      organization_id: organizationId,
      phone,
      display_name: displayName,
      whatsapp_opt_in: consentConfirmed,
      consent_source: consentConfirmed ? consentSource : null,
      consented_at: consentConfirmed ? now : null,
      opted_out_at: consentConfirmed ? null : now,
      updated_at: now,
    };

    const { data, error } = await admin
      .from("communication_contacts")
      .upsert(record, { onConflict: "organization_id,phone" })
      .select("id, organization_id, phone, whatsapp_opt_in, consented_at, opted_out_at")
      .single();

    if (error) return json({ error: "Could not save contact consent" }, 500);
    return json({ contact: data });
  } catch (error) {
    return json({ error: error instanceof Error ? error.message : "Unexpected error" }, 400);
  }
});