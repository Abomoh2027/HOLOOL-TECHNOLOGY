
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

function cleanString(value: unknown,max: number): string|null {
  if(typeof value!=="string") return null;
  const result=value.trim();
  return result.length>0 && result.length<=max ? result : null;
}
function optionalString(value: unknown,max: number): string|null {
  if(value===undefined || value===null || value==="") return null;
  return cleanString(value,max);
}
const uuidPattern=/^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i;
const emailPattern=/^[^\s@]+@[^\s@]+\.[^\s@]+$/;

Deno.serve(async (req: Request)=>{
  if(req.method==="OPTIONS") return new Response("ok",{headers:corsHeaders});
  if(req.method!=="POST") return json({error:"Method not allowed"},405);
  const contentType=req.headers.get("content-type") ?? "";
  if(!contentType.toLowerCase().includes("application/json")) return json({error:"Content-Type must be application/json"},415);
  const declaredLength=Number(req.headers.get("content-length") ?? "0");
  if(declaredLength>16_384) return json({error:"Request body is too large"},413);

  let body:Record<string,unknown>;
  try{
    const raw=await req.text();
    if(new TextEncoder().encode(raw).byteLength>16_384) return json({error:"Request body is too large"},413);
    const parsed=JSON.parse(raw);
    if(!parsed || typeof parsed!=="object" || Array.isArray(parsed)) return json({error:"A JSON object is required"},400);
    body=parsed as Record<string,unknown>;
  }catch{return json({error:"Invalid JSON body"},400);}

  const requesterName=cleanString(body.requester_name,150);
  const phone=cleanString(body.phone,40);
  const description=cleanString(body.description,10_000);
  if(!requesterName || requesterName.length<2) return json({error:"A valid requester_name is required"},400);
  if(!phone || phone.length<5) return json({error:"A valid phone number is required"},400);
  if(!description || description.length<10) return json({error:"Please provide a more detailed description"},400);

  const organizationName=optionalString(body.organization_name,200);
  const sector=optionalString(body.sector,120);
  const whatsapp=optionalString(body.whatsapp,40);
  const email=optionalString(body.email,254);
  const countryCode=optionalString(body.country_code,3);
  const city=optionalString(body.city,120);
  const expectedTimeline=optionalString(body.expected_timeline,160);

  if(email && !emailPattern.test(email)) return json({error:"Invalid email address"},400);
  if(countryCode && !/^[A-Za-z]{2,3}$/.test(countryCode)) return json({error:"country_code must be a 2- or 3-letter code"},400);

  const serviceId=body.service_id===undefined || body.service_id===null || body.service_id==="" ? null : cleanString(body.service_id,36);
  if(serviceId && !uuidPattern.test(serviceId)) return json({error:"Invalid service_id"},400);

  const estimatedBudget=body.estimated_budget===undefined || body.estimated_budget===null || body.estimated_budget==="" ? null : Number(body.estimated_budget);
  if(estimatedBudget!==null && (!Number.isFinite(estimatedBudget) || estimatedBudget<0)) return json({error:"estimated_budget must be a non-negative number"},400);

  const budgetCurrency=optionalString(body.budget_currency,3);
  if(budgetCurrency && !/^[A-Za-z]{3}$/.test(budgetCurrency)) return json({error:"budget_currency must be a 3-letter currency code"},400);
  if(estimatedBudget!==null && !budgetCurrency) return json({error:"budget_currency is required when estimated_budget is provided"},400);

  const preferredContactMethod=body.preferred_contact_method ?? "phone";
  if(!["phone","whatsapp","email"].includes(String(preferredContactMethod))) return json({error:"Invalid preferred_contact_method"},400);
  if(preferredContactMethod === "email" && !email) return json({error:"An email address is required for the selected contact method"},400);
  if(preferredContactMethod === "whatsapp" && !whatsapp) return json({error:"A WhatsApp number is required for the selected contact method"},400);

  const dynamicAnswers=body.dynamic_answers ?? {};
  if(!dynamicAnswers || typeof dynamicAnswers!=="object" || Array.isArray(dynamicAnswers)) return json({error:"dynamic_answers must be a JSON object"},400);
  if(JSON.stringify(dynamicAnswers).length>8_000) return json({error:"dynamic_answers is too large"},400);

  const source=body.source ?? "website";
  if(!["website","android"].includes(String(source))) return json({error:"Invalid source"},400);
  const rawSubmissionId = body.client_submission_id;
  const clientSubmissionId = rawSubmissionId === undefined || rawSubmissionId === null || rawSubmissionId === ""
    ? null : cleanString(rawSubmissionId, 36);
  if (rawSubmissionId !== undefined && rawSubmissionId !== null && rawSubmissionId !== "" &&
      (!clientSubmissionId || !uuidPattern.test(clientSubmissionId))) {
    return json({error:"Invalid client_submission_id"},400);
  }

  const {data:ctx,error:contextError}=await createSupabaseContext(req,{auth:["user","publishable"]});
  if(contextError || !ctx) return json({error:"A valid Supabase publishable key or user session is required"},401);

  const isSignedIn=ctx.authMode==="user";
  const customerUserId=isSignedIn ? ctx.userClaims?.id ?? null : null;
  const requestedOrganizationId=body.organization_id===undefined || body.organization_id===null || body.organization_id==="" ? null : cleanString(body.organization_id,36);

  if(requestedOrganizationId && (!isSignedIn || !uuidPattern.test(requestedOrganizationId))) {
    return json({error:"A valid signed-in organization context is required"},400);
  }

  if(requestedOrganizationId){
    const {data:membership,error:membershipError}=await ctx.supabase
      .from("organization_memberships")
      .select("id")
      .eq("organization_id",requestedOrganizationId)
      .eq("user_id",customerUserId)
      .eq("status","active")
      .maybeSingle();
    if(membershipError || !membership) return json({error:"You are not an active member of the selected organization"},403);
  }

  const admin=adminClient();
  const secrets=secretMap("SUPABASE_SECRET_KEYS");
  const rateSecret=secrets.default ?? Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  if(!admin || !rateSecret) return json({error:"Quotation service is not configured"},500);

  if (clientSubmissionId) {
    const lookup = customerUserId
      ? await admin.from("quote_requests").select("id,reference_code,status,created_at")
          .eq("client_submission_id", clientSubmissionId).eq("customer_user_id", customerUserId).maybeSingle()
      : await admin.from("quote_requests").select("id,reference_code,status,created_at")
          .eq("client_submission_id", clientSubmissionId).is("customer_user_id", null).maybeSingle();
    if (lookup.error) return json({error:"Could not verify the request submission"},500);
    if (lookup.data) return json({ok:true,request:lookup.data,replayed:true},201);
  }

  const permitted=await allowedRate(admin,req,rateSecret,"quote",5);
  if(!permitted) return json({error:"Too many quotation requests. Please try again later."},429);

  const insertRecord={
    client_submission_id:clientSubmissionId,
    customer_user_id:customerUserId,
    organization_id:requestedOrganizationId,
    requester_name:requesterName,
    organization_name:organizationName,
    sector,phone,whatsapp,email,
    country_code:countryCode?.toUpperCase() ?? null,
    city,service_id:serviceId,description,
    estimated_budget:estimatedBudget,
    budget_currency:budgetCurrency?.toUpperCase() ?? null,
    expected_timeline:expectedTimeline,
    preferred_contact_method:preferredContactMethod,
    dynamic_answers:dynamicAnswers,
    source,
  };

  const {data,error}=await admin.from("quote_requests")
    .insert(insertRecord)
    .select("id,reference_code,status,created_at")
    .single();

  if(error || !data){
    if (error?.code === "23505" && clientSubmissionId) {
      const duplicate = customerUserId
        ? await admin.from("quote_requests").select("id,reference_code,status,created_at")
            .eq("client_submission_id", clientSubmissionId).eq("customer_user_id", customerUserId).maybeSingle()
        : await admin.from("quote_requests").select("id,reference_code,status,created_at")
            .eq("client_submission_id", clientSubmissionId).is("customer_user_id", null).maybeSingle();
      if (!duplicate.error && duplicate.data) return json({ok:true,request:duplicate.data,replayed:true},201);
    }
    console.error("submit-quote-request failed",error?.code ?? "unknown");
    return json({error:"The request could not be submitted. Please review the details and try again."},400);
  }

  return json({ok:true,request:data},201);
});
