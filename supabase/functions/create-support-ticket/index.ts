import { createSupabaseContext } from "npm:@supabase/server";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, apikey, x-client-info, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
  "Content-Type": "application/json",
};

function json(data: unknown, status = 200) {
  return new Response(JSON.stringify(data), { status, headers: corsHeaders });
}
function value(input: unknown, max: number, min = 1): string | null {
  if (typeof input !== "string") return null;
  const result = input.trim();
  return result.length >= min && result.length <= max ? result : null;
}
const uuidPattern = /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i;

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: corsHeaders });
  if (req.method !== "POST") return json({ error: "Method not allowed" }, 405);
  if (!(req.headers.get("content-type") ?? "").toLowerCase().includes("application/json")) {
    return json({ error: "Content-Type must be application/json" }, 415);
  }
  const length = Number(req.headers.get("content-length") ?? "0");
  if (length > 16_384) return json({ error: "Request body is too large" }, 413);

  let body: Record<string, unknown>;
  try {
    const raw = await req.text();
    if (new TextEncoder().encode(raw).byteLength > 16_384) return json({ error: "Request body is too large" }, 413);
    const parsed = JSON.parse(raw);
    if (!parsed || typeof parsed !== "object" || Array.isArray(parsed)) return json({ error: "A JSON object is required" }, 400);
    body = parsed as Record<string, unknown>;
  } catch {
    return json({ error: "Invalid JSON body" }, 400);
  }

  const subject = value(body.subject, 200, 3);
  const description = value(body.description, 10_000, 10);
  const category = body.category === undefined || body.category === null || body.category === ""
    ? null : value(body.category, 100);
  if (!subject || !description) return json({ error: "A subject and detailed description are required" }, 400);
  if (body.category && !category) return json({ error: "Invalid category" }, 400);

  const organizationId = body.organization_id === undefined || body.organization_id === null || body.organization_id === ""
    ? null : value(body.organization_id, 36);
  const projectId = body.project_id === undefined || body.project_id === null || body.project_id === ""
    ? null : value(body.project_id, 36);
  if (organizationId && !uuidPattern.test(organizationId)) return json({ error: "Invalid organization_id" }, 400);
  if (projectId && !uuidPattern.test(projectId)) return json({ error: "Invalid project_id" }, 400);
  if (projectId && !organizationId) {
    return json({ error: "organization_id is required when linking a project ticket" }, 400);
  }

  const { data: ctx, error: authError } = await createSupabaseContext(req, { auth: "user" });
  if (authError || !ctx?.userClaims?.id) return json({ error: "Authentication is required" }, 401);

  const { data, error } = await ctx.supabase
    .from("support_tickets")
    .insert({
      requester_user_id: ctx.userClaims.id,
      created_by: ctx.userClaims.id,
      organization_id: organizationId,
      project_id: projectId,
      subject,
      description,
      category,
      source: body.source === "android" ? "android" : "website",
    })
    .select("id,ticket_number,status,priority,created_at,first_response_due_at,resolution_due_at")
    .single();

  if (error || !data) {
    console.error("create-support-ticket failed", error?.code ?? "unknown");
    return json({ error: "The support request could not be created. Check that you belong to the selected organization." }, 400);
  }

  return json({ ok: true, ticket: data }, 201);
});
