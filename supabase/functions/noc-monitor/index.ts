import { createClient } from "https://esm.sh/@supabase/supabase-js@2.120.0";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
  "Content-Type": "application/json"
};

function jsonResponse(body: Record<string, unknown>, status = 200) {
  return new Response(JSON.stringify(body), { status, headers: corsHeaders });
}

function isPrivateIPv4(address: string) {
  const parts = address.split(".").map(Number);
  if (parts.length !== 4 || parts.some((part) => !Number.isInteger(part) || part < 0 || part > 255)) return true;
  const [a, b, c] = parts;
  return a === 0 || a === 10 || a === 127 || a >= 224 ||
    (a === 100 && b >= 64 && b <= 127) ||
    (a === 169 && b === 254) ||
    (a === 172 && b >= 16 && b <= 31) ||
    (a === 192 && b === 168) ||
    (a === 192 && b === 0 && c === 2) ||
    (a === 198 && (b === 18 || b === 19 || (b === 51 && c === 100))) ||
    (a === 203 && b === 0 && c === 113) ||
    (a === 255 && b === 255 && c === 255);
}

function isPublicIPv6(address: string) {
  const value = address.toLowerCase().replace(/^\[|\]$/g, "");
  if (value.includes(".")) return false;
  if (!(value.startsWith("2") || value.startsWith("3"))) return false;
  if (value.startsWith("2001:db8") || value.startsWith("2001:10")) return false;
  return true;
}

function isPublicAddress(address: string) {
  const value = address.replace(/^\[|\]$/g, "");
  return value.includes(":") ? isPublicIPv6(value) : !isPrivateIPv4(value);
}

async function assertPublicTarget(target: string) {
  let url: URL;
  try {
    url = new URL(target);
  } catch {
    throw new Error("INVALID_TARGET");
  }

  if (!["http:", "https:"].includes(url.protocol) || url.username || url.password) {
    throw new Error("INVALID_TARGET");
  }

  const hostname = url.hostname.toLowerCase().replace(/^\[|\]$/g, "").replace(/\.$/, "");
  if (!hostname || hostname === "localhost" ||
      hostname.endsWith(".localhost") || hostname.endsWith(".local") ||
      hostname.endsWith(".internal") || hostname.endsWith(".test") ||
      hostname.endsWith(".invalid") || hostname === "metadata.google.internal") {
    throw new Error("PRIVATE_TARGET_BLOCKED");
  }

  // Block non-public IP literals before any outbound request.
  if (/^[0-9.]+$/.test(hostname) || hostname.includes(":")) {
    if (!isPublicAddress(hostname)) throw new Error("PRIVATE_TARGET_BLOCKED");
    return url;
  }

  // Resolve both address families and reject private, loopback, link-local,
  // documentation, multicast, and other non-public ranges before probing.
  const addresses: string[] = [];
  for (const type of ["A", "AAAA"]) {
    const dnsUrl = "https://dns.google/resolve?name=" +
      encodeURIComponent(hostname) + "&type=" + type;
    const response = await fetch(dnsUrl, {
      headers: { accept: "application/dns-json" },
      redirect: "error",
      signal: AbortSignal.timeout(4000)
    });
    if (!response.ok) throw new Error("DNS_LOOKUP_FAILED");
    const payload = await response.json();
    for (const answer of payload?.Answer || []) {
      if (answer.type === 1 || answer.type === 28) addresses.push(String(answer.data || ""));
    }
  }

  if (addresses.length === 0) throw new Error("DNS_LOOKUP_FAILED");
  if (addresses.some((address) => !isPublicAddress(address))) {
    throw new Error("PRIVATE_TARGET_BLOCKED");
  }
  return url;
}

function publicError(code: string) {
  const messages: Record<string, string> = {
    INVALID_TARGET: "عنوان الفحص غير صالح أو يستخدم بروتوكولاً غير مسموح.",
    PRIVATE_TARGET_BLOCKED: "تم حظر الهدف لأنه ليس عنواناً عاماً قابلاً للمراقبة من الخدمة السحابية.",
    DNS_LOOKUP_FAILED: "تعذر التحقق من سجل DNS العام للهدف.",
    TIMEOUT: "انتهت مهلة الاستجابة.",
    HTTP_ERROR: "أعاد الخادم رمز استجابة غير متوقع.",
    NETWORK_ERROR: "تعذر الاتصال بالخدمة المستهدفة."
  };
  return messages[code] || "تعذر إكمال فحص الخدمة.";
}

Deno.serve(async (request: Request) => {
  if (request.method === "OPTIONS") return new Response("ok", { headers: corsHeaders });
  if (request.method !== "POST") return jsonResponse({ error: "Method not allowed" }, 405);

  const authorization = request.headers.get("Authorization");
  if (!authorization?.startsWith("Bearer ")) {
    return jsonResponse({ error: "Authentication is required." }, 401);
  }

  const supabaseUrl = Deno.env.get("SUPABASE_URL");
  const publicKey = Deno.env.get("SUPABASE_ANON_KEY") || Deno.env.get("SUPABASE_PUBLISHABLE_KEY");
  const serviceRoleKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");

  if (!supabaseUrl || !publicKey || !serviceRoleKey) {
    return jsonResponse({ error: "The monitoring worker is not configured." }, 503);
  }

  const userClient = createClient(supabaseUrl, publicKey, {
    auth: { persistSession: false, autoRefreshToken: false },
    global: { headers: { Authorization: authorization } }
  });

  const { data: userResult, error: userError } = await userClient.auth.getUser();
  if (userError || !userResult?.user) {
    return jsonResponse({ error: "The session is invalid or expired." }, 401);
  }

  const { data: permission, error: permissionError } = await userClient.rpc(
    "current_user_has_permission",
    { p_permission_key: "support.manage" }
  );
  const canManage = permission === true || permission?.allowed === true ||
    permission?.data === true || permission?.data?.allowed === true;

  if (permissionError || !canManage) {
    return jsonResponse({ error: "The support.manage permission is required." }, 403);
  }

  let requestedLimit = 12;
  try {
    const body = await request.json();
    if (body?.limit !== undefined) requestedLimit = Number(body.limit);
  } catch {
    // An empty request body uses the default batch size.
  }
  const batchLimit = Math.max(1, Math.min(12, Number.isFinite(requestedLimit) ? Math.floor(requestedLimit) : 12));
  const now = new Date().toISOString();

  const serviceClient = createClient(supabaseUrl, serviceRoleKey, {
    auth: { persistSession: false, autoRefreshToken: false }
  });

  const { data: checks, error: checksError } = await serviceClient
    .from("monitoring_checks")
    .select("id,organization_id,configuration_item_id,check_name,check_type,target,timeout_seconds,expected_status_code,interval_seconds")
    .eq("is_enabled", true)
    .eq("check_type", "http")
    .or("next_check_at.is.null,next_check_at.lte." + now)
    .order("next_check_at", { ascending: true, nullsFirst: true })
    .limit(batchLimit);

  if (checksError) {
    return jsonResponse({ error: "Unable to load due monitoring checks." }, 500);
  }

  const results: Array<Record<string, unknown>> = [];
  let succeeded = 0;
  let failed = 0;
  let blocked = 0;

  for (const check of checks || []) {
    const startedAt = Date.now();
    let eventStatus = "down";
    let errorCode: string | null = null;
    let httpStatus: number | null = null;
    let latencyMs: number | null = null;

    try {
      const url = await assertPublicTarget(check.target);
      const controller = new AbortController();
      const timeoutMs = Math.min(30000, Math.max(1000, Number(check.timeout_seconds || 10) * 1000));
      const timer = setTimeout(() => controller.abort(), timeoutMs);

      try {
        const response = await fetch(url.toString(), {
          method: "GET",
          redirect: "manual",
          headers: {
            accept: "text/html,application/json;q=0.9,*/*;q=0.8",
            "user-agent": "HOLOOL-NOC/1.0"
          },
          signal: controller.signal
        });
        httpStatus = response.status;
        await response.body?.cancel();
        latencyMs = Date.now() - startedAt;
        const expected = check.expected_status_code == null
          ? response.status >= 200 && response.status < 300
          : response.status === check.expected_status_code;
        eventStatus = expected ? "up" : "down";
        if (!expected) errorCode = "HTTP_ERROR";
      } finally {
        clearTimeout(timer);
      }
    } catch (error) {
      const message = error instanceof Error ? error.message : "";
      if (message === "PRIVATE_TARGET_BLOCKED" || message === "INVALID_TARGET") {
        errorCode = message;
        eventStatus = "unknown";
        blocked += 1;
      } else if (message === "DNS_LOOKUP_FAILED") {
        errorCode = "DNS_LOOKUP_FAILED";
      } else if (message.toLowerCase().includes("abort") || message.toLowerCase().includes("timed out")) {
        errorCode = "TIMEOUT";
      } else {
        errorCode = "NETWORK_ERROR";
      }
      latencyMs = Date.now() - startedAt;
    }

    const observedAt = new Date().toISOString();
    const errorSummary = errorCode ? publicError(errorCode) : null;
    const { error: eventError } = await serviceClient.from("monitoring_events").insert({
      organization_id: check.organization_id,
      check_id: check.id,
      configuration_item_id: check.configuration_item_id,
      event_status: eventStatus,
      latency_ms: latencyMs,
      duration_ms: Date.now() - startedAt,
      error_code: errorCode,
      error_summary: errorSummary,
      observed_at: observedAt,
      metadata: { http_status: httpStatus, probe_type: "http" }
    });

    if (eventError) {
      results.push({ check_id: check.id, status: "not_recorded", error: "Unable to save monitoring result." });
      failed += 1;
      continue;
    }

    if (eventStatus === "up") succeeded += 1;
    else if (eventStatus === "down") failed += 1;

    results.push({
      check_id: check.id,
      check_name: check.check_name,
      status: eventStatus,
      http_status: httpStatus,
      latency_ms: latencyMs,
      error_code: errorCode
    });
  }

  return jsonResponse({
    ok: true,
    checked: results.length,
    succeeded,
    failed,
    blocked,
    skipped: Math.max(0, batchLimit - results.length),
    results,
    executed_at: new Date().toISOString()
  });
});
