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
    (a === 192 && (b === 0 || b === 168 || (b === 88 && c === 99))) ||
    (a === 198 && (b === 18 || b === 19 || (b === 51 && c === 100))) ||
    (a === 203 && b === 0 && c === 113);
}

function isPublicIPv6(address: string) {
  const value = address.toLowerCase().replace(/^\[|\]$/g, "");
  if (value.includes(".")) return false;

  const halves = value.split("::");
  if (halves.length > 2) return false;
  const left = halves[0] ? halves[0].split(":") : [];
  const right = halves.length === 2 && halves[1] ? halves[1].split(":") : [];
  const missing = 8 - left.length - right.length;
  if ((halves.length === 1 && missing !== 0) || (halves.length === 2 && missing < 1)) return false;

  const groups = [
    ...left,
    ...Array(halves.length === 2 ? missing : 0).fill("0"),
    ...right
  ].map((part) => {
    if (!/^[0-9a-f]{1,4}$/.test(part)) return -1;
    return Number.parseInt(part, 16);
  });
  if (groups.length !== 8 || groups.some((part) => part < 0)) return false;
  if (groups[0] < 0x2000 || groups[0] > 0x3fff) return false;

  if (groups[0] === 0x2001 && groups[1] <= 0x01ff) return false; // 2001:0000::/23
  if (groups[0] === 0x2001 && groups[1] === 0x0db8) return false; // 2001:db8::/32
  if (groups[0] === 0x2001 && groups[1] === 0x0002 && groups[2] === 0) return false; // 2001:2::/48
  if (groups[0] === 0x2001 && (groups[1] & 0xfff0) === 0x0020) return false; // 2001:20::/28
  if (groups[0] === 0x2002) return false; // 6to4 transition
  if (groups[0] === 0x3fff && (groups[1] & 0xfff0) === 0) return false; // documentation
  return true;
}

function isPublicAddress(address: string) {
  const value = address.replace(/^\[|\]$/g, "");
  return value.includes(":") ? isPublicIPv6(value) : !isPrivateIPv4(value);
}

type ResolvedMonitorTarget = {
  url: URL;
  addresses: string[];
};

async function assertPublicTarget(target: string): Promise<ResolvedMonitorTarget> {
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

  if (/^[0-9.]+$/.test(hostname) || hostname.includes(":")) {
    if (!isPublicAddress(hostname)) throw new Error("PRIVATE_TARGET_BLOCKED");
    return { url, addresses: [hostname] };
  }

  // Resolve once, validate every answer, then connect to one of these numeric
  // addresses directly. No later HTTP-layer DNS lookup is allowed.
  const lookups = await Promise.all(["A", "AAAA"].map(async (type) => {
    const dnsUrl = "https://dns.google/resolve?name=" +
      encodeURIComponent(hostname) + "&type=" + type;
    const response = await fetch(dnsUrl, {
      headers: { accept: "application/dns-json" },
      redirect: "error",
      signal: AbortSignal.timeout(4000)
    });
    if (!response.ok) throw new Error("DNS_LOOKUP_FAILED");
    const payload = await response.json();
    return (payload?.Answer || [])
      .filter((answer: { type?: number }) => answer.type === (type === "A" ? 1 : 28))
      .map((answer: { data?: string }) => String(answer.data || ""));
  }));

  const addresses = [...new Set(lookups.flat())];
  if (addresses.length === 0) throw new Error("DNS_LOOKUP_FAILED");
  if (addresses.some((address) => !isPublicAddress(address))) {
    throw new Error("PRIVATE_TARGET_BLOCKED");
  }
  return { url, addresses };
}

async function writeAll(connection: Deno.Conn, data: Uint8Array) {
  let offset = 0;
  while (offset < data.length) {
    const written = await connection.write(data.subarray(offset));
    if (written <= 0) throw new Error("NETWORK_ERROR");
    offset += written;
  }
}

async function readHttpStatus(connection: Deno.Conn): Promise<number> {
  const buffer = new Uint8Array(2048);
  const decoder = new TextDecoder();
  let responseLine = "";

  while (responseLine.length < 8192) {
    const count = await connection.read(buffer);
    if (count === null) break;
    responseLine += decoder.decode(buffer.subarray(0, count), { stream: true });
    const lineEnd = responseLine.indexOf("\r\n");
    if (lineEnd >= 0) {
      const match = responseLine.slice(0, lineEnd).match(/^HTTP\/1\.[01] (\d{3})(?:\s|$)/);
      if (!match) throw new Error("NETWORK_ERROR");
      return Number(match[1]);
    }
  }
  throw new Error("NETWORK_ERROR");
}

async function requestPinnedHttpStatus(target: ResolvedMonitorTarget, timeoutMs: number): Promise<number> {
  const { url, addresses } = target;
  const port = Number(url.port || (url.protocol === "https:" ? 443 : 80));
  const tlsHostname = url.hostname.replace(/^\[|\]$/g, "");
  const requestTarget = (url.pathname || "/") + url.search;
  const request = new TextEncoder().encode(
    "GET " + requestTarget + " HTTP/1.1\r\n" +
    "Host: " + url.host + "\r\n" +
    "Accept: text/html,application/json;q=0.9,*/*;q=0.8\r\n" +
    "User-Agent: HOLOOL-NOC/1.0\r\n" +
    "Connection: close\r\n\r\n"
  );

  const controller = new AbortController();
  let connection: Deno.Conn | null = null;
  const timer = setTimeout(() => {
    controller.abort();
    try { connection?.close(); } catch { /* connection may already be closed */ }
  }, timeoutMs);

  try {
    for (const address of addresses) {
      try {
        const dialHost = address.includes(":") ? "[" + address + "]" : address;
        const tcpConnection = await Deno.connect({
          hostname: dialHost,
          port,
          transport: "tcp",
          signal: controller.signal
        });
        connection = tcpConnection;

        if (url.protocol === "https:") {
          connection = await Deno.startTls(tcpConnection, {
            hostname: tlsHostname,
            alpnProtocols: ["http/1.1"]
          });
        }

        await writeAll(connection, request);
        return await readHttpStatus(connection);
      } catch (error) {
        if (controller.signal.aborted) throw new Error("TIMEOUT");
        try { connection?.close(); } catch { /* try the next validated address */ }
        connection = null;
      }
    }
    throw new Error("NETWORK_ERROR");
  } finally {
    clearTimeout(timer);
    try { connection?.close(); } catch { /* connection may already be closed */ }
  }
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
  const schedulerToken = request.headers.get("x-noc-scheduler-token");

  const supabaseUrl = Deno.env.get("SUPABASE_URL");
  const publicKey = Deno.env.get("SUPABASE_ANON_KEY") || Deno.env.get("SUPABASE_PUBLISHABLE_KEY");
  const serviceRoleKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");

  if (!supabaseUrl || !publicKey || !serviceRoleKey) {
    return jsonResponse({ error: "The monitoring worker is not configured." }, 503);
  }

  if (schedulerToken) {
    // The database stores the expected random token in Vault. This RPC returns
    // only a boolean and never exposes the secret to the Edge Function.
    const verifierClient = createClient(supabaseUrl, publicKey, {
      auth: { persistSession: false, autoRefreshToken: false }
    });
    const { data: schedulerAllowed, error: schedulerError } = await verifierClient.rpc(
      "verify_noc_scheduler_token",
      { p_token: schedulerToken }
    );

    if (schedulerError || schedulerAllowed !== true) {
      return jsonResponse({ error: "The scheduler credential is invalid." }, 403);
    }
  } else {
    // Manual runs still require a real Auth session and support.manage.
    if (!authorization?.startsWith("Bearer ")) {
      return jsonResponse({ error: "Authentication is required." }, 401);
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
  }

  let requestedLimit = 3;
  try {
    const body = await request.json();
    if (body?.limit !== undefined) requestedLimit = Number(body.limit);
  } catch {
    // An empty request body uses the default batch size.
  }
  const batchLimit = Math.max(1, Math.min(3, Number.isFinite(requestedLimit) ? Math.floor(requestedLimit) : 3));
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
      const target = await assertPublicTarget(check.target);
      const timeoutMs = Math.min(15000, Math.max(1000, Number(check.timeout_seconds || 10) * 1000));
      httpStatus = await requestPinnedHttpStatus(target, timeoutMs);
      latencyMs = Date.now() - startedAt;
      const expected = check.expected_status_code == null
        ? httpStatus >= 200 && httpStatus < 300
        : httpStatus === check.expected_status_code;
      eventStatus = expected ? "up" : "down";
      if (!expected) errorCode = "HTTP_ERROR";
    } catch (error) {
      const message = error instanceof Error ? error.message : "";
      if (message === "PRIVATE_TARGET_BLOCKED" || message === "INVALID_TARGET") {
        errorCode = message;
        eventStatus = "unknown";
        blocked += 1;
      } else if (message === "DNS_LOOKUP_FAILED") {
        errorCode = "DNS_LOOKUP_FAILED";
      } else if (message === "TIMEOUT" || message.toLowerCase().includes("abort") || message.toLowerCase().includes("timed out")) {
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
