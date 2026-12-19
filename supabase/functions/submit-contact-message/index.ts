
import { createClient } from "npm:@supabase/supabase-js@2.120.0";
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
function secretMap(name: string): Record<string,string> {
  try {
    const parsed = JSON.parse(Deno.env.get(name) ?? "{}");
    return parsed && typeof parsed === "object" ? parsed : {};
  } catch {
    return {};
  }
}
function adminClient() {
  const url = Deno.env.get("SUPABASE_URL");
  const secrets = secretMap("SUPABASE_SECRET_KEYS");
  const key = secrets.default ?? Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  if (!url || !key) return null;
  return createClient(url,key,{auth:{persistSession:false,autoRefreshToken:false}});
}
async function rateBucketHash(req: Request, secret: string, form: string): Promise<string> {
  const forwarded = (req.headers.get("x-forwarded-for") ?? "").split(",")[0].trim();
  const ip = req.headers.get("cf-connecting-ip")?.trim() || forwarded || "unknown";
  const cryptoKey = await crypto.subtle.importKey(
    "raw",new TextEncoder().encode(secret),{name:"HMAC",hash:"SHA-256"},false,["sign"]
  );
  const signature = await crypto.subtle.sign("HMAC",cryptoKey,new TextEncoder().encode(form+":"+ip));
  return Array.from(new Uint8Array(signature)).map(v=>v.toString(16).padStart(2,"0")).join("");
}
async function allowedRate(admin: ReturnType<typeof createClient>, req: Request, secret: string, form: "contact"|"quote", limit: number) {
  const bucket_hash = await rateBucketHash(req,secret,form);
  const {data,error}=await admin.rpc("check_public_form_rate_limit",{
    p_form_key:form,p_bucket_hash:bucket_hash,p_limit:limit,p_window_seconds:900
  });
  return !error && data === true;
}

function text(value: unknown, max: number, min = 1): string | null {
  if (typeof value !== "string") return null;
  const v = value.trim();
  return v.length >= min && v.length <= max ? v : null;
}
const emailPattern = /^[^\s@]+@[^\s@]+\.[^\s@]+$/;

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: corsHeaders });
  if (req.method !== "POST") return json({ error: "Method not allowed" }, 405);
  if (!(req.headers.get("content-type") ?? "").toLowerCase().includes("application/json")) {
    return json({ error: "Content-Type must be application/json" }, 415);
  }
  const declaredLength = Number(req.headers.get("content-length") ?? "0");
  if (declaredLength > 12_288) return json({ error: "Request body is too large" }, 413);

  let body: Record<string, unknown>;
  try {
    const raw = await req.text();
    if (new TextEncoder().encode(raw).byteLength > 12_288) return json({ error: "Request body is too large" }, 413);
    const value = JSON.parse(raw);
    if (!value || typeof value !== "object" || Array.isArray(value)) return json({ error: "A JSON object is required" }, 400);
    body = value as Record<string, unknown>;
  } catch {
    return json({ error: "Invalid JSON body" }, 400);
  }

  const senderName = text(body.sender_name, 150, 2);
  const subject = text(body.subject, 200, 2);
  const message = text(body.message, 8_000, 5);
  const email = body.email === undefined || body.email === null || body.email === "" ? null : text(body.email, 254);
  const phone = body.phone === undefined || body.phone === null || body.phone === "" ? null : text(body.phone, 40, 5);
  if (!senderName || !subject || !message) return json({ error: "Name, subject, and message are required" }, 400);
  if (!email && !phone) return json({ error: "Provide an email address or phone number" }, 400);
  if (email && !emailPattern.test(email)) return json({ error: "Invalid email address" }, 400);

  const preferred = body.preferred_contact_method ?? (email ? "email" : "phone");
  if (!["phone", "whatsapp", "email"].includes(String(preferred))) {
    return json({ error: "Invalid preferred contact method" }, 400);
  }
  if (preferred === "email" && !email) return json({ error: "An email address is required for the selected contact method" }, 400);
  if ((preferred === "phone" || preferred === "whatsapp") && !phone) return json({ error: "A phone number is required for the selected contact method" }, 400);
  const source = body.source ?? "website";
  if (!["website", "android"].includes(String(source))) return json({ error: "Invalid source" }, 400);
  const rawSubmissionId = body.client_submission_id;
  const clientSubmissionId = rawSubmissionId === undefined || rawSubmissionId === null || rawSubmissionId === ""
    ? null : text(rawSubmissionId, 36, 36);
  if (rawSubmissionId !== undefined && rawSubmissionId !== null && rawSubmissionId !== "" &&
      (!clientSubmissionId || !/^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i.test(clientSubmissionId))) {
    return json({ error: "Invalid client_submission_id" }, 400);
  }

  const {data:ctx,error:authError}=await createSupabaseContext(req,{auth:["user","publishable"]});
  if(authError || !ctx) return json({error:"A valid Supabase publishable key or user session is required"},401);

  const admin=adminClient();
  const secrets=secretMap("SUPABASE_SECRET_KEYS");
  const rateSecret=secrets.default ?? Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  if(!admin || !rateSecret) return json({error:"Contact service is not configured"},500);

  if (clientSubmissionId) {
    const existing = await admin.from("contact_messages")
      .select("id,reference_code,status,created_at")
      .eq("client_submission_id", clientSubmissionId)
      .maybeSingle();
    if (existing.error) return json({error:"Could not verify the message submission"},500);
    if (existing.data) return json({ok:true,message:existing.data,replayed:true},201);
  }

  const permitted=await allowedRate(admin,req,rateSecret,"contact",10);
  if(!permitted) return json({error:"Too many contact requests. Please try again later."},429);

  const {data,error}=await admin.from("contact_messages").insert({
    client_submission_id:clientSubmissionId,
    sender_name:senderName,email,phone,subject,message,
    preferred_contact_method:preferred,source,
  }).select("id,reference_code,status,created_at").single();

  if(error || !data){
    if (error?.code === "23505" && clientSubmissionId) {
      const duplicate = await admin.from("contact_messages")
        .select("id,reference_code,status,created_at")
        .eq("client_submission_id", clientSubmissionId)
        .maybeSingle();
      if (!duplicate.error && duplicate.data) return json({ok:true,message:duplicate.data,replayed:true},201);
    }
    console.error("submit-contact-message failed",error?.code ?? "unknown");
    return json({error:"The message could not be submitted. Please review the details and try again."},400);
  }
  return json({ok:true,message:data},201);
});
