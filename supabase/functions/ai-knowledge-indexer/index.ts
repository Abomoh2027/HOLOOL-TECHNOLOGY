import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { createClient } from "npm:@supabase/supabase-js@2.120.0";

const headers = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type, x-worker-secret",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
  "Content-Type": "application/json",
  "Cache-Control": "no-store",
};

const json = (status: number, body: Record<string, unknown>) =>
  new Response(JSON.stringify(body), { status, headers });

function parseKeyMap(name: string): Record<string, string> {
  try {
    const value = JSON.parse(Deno.env.get(name) ?? "{}");
    return value && typeof value === "object" ? value : {};
  } catch {
    return {};
  }
}

function releaseClaims(
  admin: ReturnType<typeof createClient>,
  ids: string[],
  message: string,
) {
  if (!ids.length) return Promise.resolve(null);
  return admin.from("ai_knowledge_chunks")
    .update({
      embedding_status: "failed",
      embedding_error: message.slice(0, 900),
    })
    .in("id", ids)
    .eq("embedding_status", "processing");
}

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers });
  if (req.method !== "POST") return json(405, { error: "method_not_allowed" });

  const contentType = req.headers.get("content-type") ?? "";
  if (!contentType.toLowerCase().includes("application/json")) {
    return json(415, { error: "content_type_must_be_json" });
  }

  let body: Record<string, unknown> = {};
  try {
    const raw = await req.text();
    if (new TextEncoder().encode(raw).byteLength > 2_048) {
      return json(413, { error: "request_too_large" });
    }
    if (raw.trim()) {
      const parsed = JSON.parse(raw);
      if (!parsed || typeof parsed !== "object" || Array.isArray(parsed)) {
        return json(400, { error: "json_object_required" });
      }
      body = parsed as Record<string, unknown>;
    }
  } catch {
    return json(400, { error: "invalid_json" });
  }

  const url = Deno.env.get("SUPABASE_URL");
  const secretMap = parseKeyMap("SUPABASE_SECRET_KEYS");
  const serviceKey = secretMap.default ?? Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  const publishableMap = parseKeyMap("SUPABASE_PUBLISHABLE_KEYS");
  const publishableKey = publishableMap.default ?? Deno.env.get("SUPABASE_ANON_KEY");
  const apiKey = Deno.env.get("OPENAI_API_KEY");

  if (!url || !serviceKey) return json(503, { error: "supabase_configuration_missing" });
  if (!apiKey) return json(503, { error: "ai_provider_not_configured" });

  const admin = createClient(url, serviceKey, {
    auth: { persistSession: false, autoRefreshToken: false },
  });

  // Scheduled calls authenticate with a high-entropy secret stored only in Supabase Vault.
  // Interactive calls must use a real user session with the AI knowledge permission.
  const workerSecret = req.headers.get("x-worker-secret") ?? "";
  if (workerSecret) {
    const { data: validWorker, error: workerError } = await admin.rpc(
      "verify_ai_knowledge_worker_secret",
      { p_secret: workerSecret },
    );
    if (workerError || validWorker !== true) {
      return json(401, { error: "invalid_worker_secret" });
    }
  } else {
    if (!publishableKey) return json(503, { error: "supabase_publishable_key_missing" });

    const authHeader = req.headers.get("Authorization") ?? "";
    if (!authHeader.startsWith("Bearer ")) {
      return json(401, { error: "authentication_required" });
    }

    const token = authHeader.slice("Bearer ".length);
    const userClient = createClient(url, publishableKey, {
      auth: { persistSession: false, autoRefreshToken: false },
      global: { headers: { Authorization: authHeader } },
    });
    const { data: userData, error: userError } = await userClient.auth.getUser(token);
    if (userError || !userData.user) return json(401, { error: "invalid_session" });

    const { data: canManage, error: permissionError } = await userClient.rpc(
      "current_user_has_permission",
      { p_permission_key: "ai.knowledge.manage" },
    );
    if (permissionError || canManage !== true) {
      return json(403, { error: "ai_knowledge_manage_permission_required" });
    }
  }

  const requestedLimit = body.limit === undefined ? 25 : Number(body.limit);
  if (!Number.isInteger(requestedLimit) || requestedLimit < 1 || requestedLimit > 50) {
    return json(400, { error: "limit_must_be_an_integer_between_1_and_50" });
  }

  const { data: claimed, error: claimError } = await admin.rpc(
    "claim_ai_knowledge_chunks_for_service",
    { p_limit: requestedLimit },
  );
  if (claimError) {
    console.error("AI knowledge claim failed", claimError.code ?? "unknown");
    return json(500, { error: "ai_knowledge_claim_failed" });
  }

  const rows = Array.isArray(claimed) ? claimed : [];
  if (!rows.length) {
    const { count: pendingCount } = await admin.from("ai_knowledge_chunks")
      .select("id", { count: "exact", head: true })
      .eq("embedding_status", "pending");
    const { count: processingCount } = await admin.from("ai_knowledge_chunks")
      .select("id", { count: "exact", head: true })
      .eq("embedding_status", "processing");
    const { count: failedCount } = await admin.from("ai_knowledge_chunks")
      .select("id", { count: "exact", head: true })
      .eq("embedding_status", "failed");

    return json(200, {
      ok: true,
      claimed: 0,
      embedded: 0,
      pending: pendingCount ?? 0,
      processing: processingCount ?? 0,
      failed: failedCount ?? 0,
      message: "No eligible knowledge chunks are waiting for embeddings.",
    });
  }

  const ids = rows.map((row: any) => String(row.chunk_id));
  const model = String(rows[0]?.embedding_model ?? "text-embedding-3-small");
  if (rows.some((row: any) => row.embedding_model !== model)) {
    await releaseClaims(admin, ids, "A batch cannot mix embedding models.");
    return json(409, { error: "mixed_embedding_models_in_batch" });
  }

  try {
    const response = await fetch("https://api.openai.com/v1/embeddings", {
      method: "POST",
      headers: {
        Authorization: `Bearer ${apiKey}`,
        "Content-Type": "application/json",
      },
      body: JSON.stringify({
        model,
        input: rows.map((row: any) => String(row.content ?? "").slice(0, 8_000)),
        encoding_format: "float",
      }),
      signal: AbortSignal.timeout(45_000),
    });

    if (!response.ok) {
      const detail = await response.text();
      const reason = `OpenAI embeddings returned HTTP ${response.status}: ${detail.slice(0, 700)}`;
      await releaseClaims(admin, ids, reason);
      console.error("AI embeddings provider error", response.status);
      return json(502, {
        error: "embedding_provider_error",
        provider_status: response.status,
        claimed: rows.length,
      });
    }

    const result = await response.json();
    const vectors = Array.isArray(result?.data)
      ? result.data.slice().sort((a: any, b: any) => Number(a.index) - Number(b.index))
      : [];

    if (vectors.length !== rows.length) {
      await releaseClaims(admin, ids, "Embedding response item count did not match the claimed batch.");
      return json(502, { error: "embedding_response_count_mismatch" });
    }

    const items = rows.map((row: any, index: number) => {
      const embedding = vectors[index]?.embedding;
      if (!Array.isArray(embedding) || embedding.length !== 1536 || !embedding.every(Number.isFinite)) {
        throw new Error("invalid_embedding_vector");
      }
      return {
        chunk_id: row.chunk_id,
        embedding_text: JSON.stringify(embedding),
      };
    });

    const { data: embeddedCount, error: completeError } = await admin.rpc(
      "complete_ai_knowledge_embeddings_for_service",
      { p_items: items },
    );

    if (completeError || Number(embeddedCount) !== rows.length) {
      await releaseClaims(admin, ids, completeError?.code ?? "Embedding completion count mismatch.");
      console.error("AI embedding completion failed", completeError?.code ?? "count_mismatch");
      return json(500, { error: "embedding_persistence_failed" });
    }

    const { count: pendingCount } = await admin.from("ai_knowledge_chunks")
      .select("id", { count: "exact", head: true })
      .eq("embedding_status", "pending");
    const { count: processingCount } = await admin.from("ai_knowledge_chunks")
      .select("id", { count: "exact", head: true })
      .eq("embedding_status", "processing");
    const { count: failedCount } = await admin.from("ai_knowledge_chunks")
      .select("id", { count: "exact", head: true })
      .eq("embedding_status", "failed");

    return json(200, {
      ok: true,
      claimed: rows.length,
      embedded: Number(embeddedCount),
      pending: pendingCount ?? 0,
      processing: processingCount ?? 0,
      failed: failedCount ?? 0,
      model,
      provider_model: result?.model ?? model,
    });
  } catch (error) {
    const reason = error instanceof Error ? error.message : "Embedding processing failed.";
    await releaseClaims(admin, ids, reason);
    console.error("AI embedding batch failed", reason.slice(0, 200));
    return json(502, { error: "embedding_processing_failed" });
  }
});
