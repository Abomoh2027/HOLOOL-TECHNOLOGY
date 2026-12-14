import { getDb } from "./supabase";

export type ServiceItem = {
  id: string;
  slug: string;
  name: string;
  short_description: string;
  description: string;
  features: unknown[];
  pricing_model: string;
  is_featured: boolean;
  category_icon?: string;
};

export type StoreItem = {
  id: string;
  type: "service" | "product" | "package";
  name: string;
  description: string;
  price: number | null;
  currency: string;
  price_type?: string;
  billing_period?: string | null;
  orderable: boolean;
  pricing_model?: string;
  featured?: boolean;
};

export type OrderRecord = {
  id: string;
  order_number: string;
  status: string;
  currency_code: string;
  subtotal: number;
  discount_total: number;
  tax_total: number;
  total_amount: number;
  customer_note: string | null;
  created_at: string;
  updated_at: string;
};

const authErrors: Record<string, string> = {
  invalid_credentials: "البريد الإلكتروني أو كلمة المرور غير صحيحة.",
  email_not_confirmed: "لم يتم تأكيد البريد الإلكتروني بعد. افتح رسالة التأكيد ثم أعد المحاولة.",
  user_already_exists: "يوجد حساب مسجل بهذا البريد الإلكتروني.",
  weak_password: "كلمة المرور ضعيفة. اختر كلمة مرور أقوى.",
  over_request_rate_limit: "محاولات كثيرة. انتظر قليلاً ثم أعد المحاولة.",
  over_email_send_rate_limit: "محاولات كثيرة. انتظر قليلاً ثم أعد المحاولة."
};

export function readableError(error: unknown) {
  const fallback = "حدث خطأ غير متوقع. يرجى المحاولة مرة أخرى.";
  // Database errors from Supabase are plain objects, not Error instances.
  const info = (error || {}) as { name?: string; message?: string; code?: string; context?: { status?: number } };
  const message = typeof info.message === "string" ? info.message : "";

  if (info.name === "FunctionsHttpError") {
    const status = info.context?.status;
    if (status === 401 || status === 403) return "يرجى تسجيل الدخول ثم إعادة المحاولة.";
    if (status === 429) return "تم إرسال طلبات كثيرة. انتظر قليلاً ثم أعد المحاولة.";
    if (status === 400) return "تعذر قبول البيانات. راجع الحقول ثم أعد المحاولة.";
    return "الخدمة غير متاحة حالياً. يرجى المحاولة لاحقاً.";
  }
  if (info.name === "FunctionsFetchError" || /network request failed|failed to fetch/i.test(message)) {
    return "تعذر الاتصال. تحقق من الإنترنت ثم أعد المحاولة.";
  }
  if (info.code && authErrors[info.code]) return authErrors[info.code];
  if (/[\u0600-\u06FF]/.test(message)) return message;
  if (info.code === "42501") return "لا تملك صلاحية تنفيذ هذه العملية.";
  return info.code ? fallback + " (" + info.code + ")" : fallback;
}

export async function fetchServices(): Promise<ServiceItem[]> {
  const db = getDb();
  const now = new Date().toISOString();
  const { data: services, error } = await db
    .from("services")
    .select("id,slug,pricing_model,is_featured,sort_order,category_id")
    .eq("status", "published")
    .is("archived_at", null)
    .not("published_at", "is", null)
    .lte("published_at", now)
    .order("sort_order", { ascending: true });

  if (error) throw error;
  const ids = (services || []).map((item: any) => item.id);
  if (!ids.length) return [];

  const { data: translations, error: translationError } = await db
    .from("service_translations")
    .select("service_id,locale,name,short_description,description,features")
    .in("service_id", ids)
    .in("locale", ["ar", "en"]);

  if (translationError) throw translationError;
  const translationMap = new Map<string, any>();
  for (const row of translations || []) {
    const current = translationMap.get(row.service_id);
    if (!current || row.locale === "ar") translationMap.set(row.service_id, row);
  }

  return (services || []).map((item: any) => {
    const translation = translationMap.get(item.id);
    return {
      id: item.id,
      slug: item.slug,
      name: translation?.name || item.slug,
      short_description: translation?.short_description || "",
      description: translation?.description || "",
      features: Array.isArray(translation?.features) ? translation.features : [],
      pricing_model: item.pricing_model,
      is_featured: item.is_featured,
      category_icon: "grid"
    };
  });
}

function isCurrentPrice(row: any, now: number) {
  const start = row.valid_from ? new Date(row.valid_from).getTime() : 0;
  const end = row.valid_until ? new Date(row.valid_until).getTime() : Number.POSITIVE_INFINITY;
  return row.is_active === true && start <= now && end > now;
}

export async function fetchStoreCatalog(): Promise<StoreItem[]> {
  const db = getDb();
  const isoNow = new Date().toISOString();
  const now = Date.now();
  const currency = "YER";

  const [servicesResult, productsResult, packagesResult] = await Promise.all([
    db.from("services")
      .select("id,slug,pricing_model,is_featured,sort_order")
      .eq("status", "published")
      .is("archived_at", null)
      .not("published_at", "is", null)
      .lte("published_at", isoNow)
      .order("sort_order"),
    db.from("products")
      .select("id,slug,pricing_model,is_featured,sort_order,product_type")
      .eq("status", "published")
      .is("archived_at", null)
      .not("published_at", "is", null)
      .lte("published_at", isoNow)
      .order("sort_order"),
    db.from("packages")
      .select("id,slug,package_type,is_featured,sort_order")
      .eq("status", "published")
      .is("archived_at", null)
      .not("published_at", "is", null)
      .lte("published_at", isoNow)
      .order("sort_order")
  ]);

  if (servicesResult.error) throw servicesResult.error;
  if (productsResult.error) throw productsResult.error;
  if (packagesResult.error) throw packagesResult.error;

  const services = servicesResult.data || [];
  const products = productsResult.data || [];
  const packages = (packagesResult.data || []).filter((item: any) => item.package_type !== "subscription");

  const serviceIds = services.map((item: any) => item.id);
  const productIds = products.map((item: any) => item.id);
  const packageIds = packages.map((item: any) => item.id);

  const [serviceTranslationsResult, productTranslationsResult, packageTranslationsResult,
    servicePricesResult, productPricesResult, packagePricesResult] = await Promise.all([
    serviceIds.length ? db.from("service_translations").select("service_id,locale,name,short_description").in("service_id", serviceIds).in("locale", ["ar", "en"]) : Promise.resolve({ data: [], error: null }),
    productIds.length ? db.from("product_translations").select("product_id,locale,name,short_description").in("product_id", productIds).in("locale", ["ar", "en"]) : Promise.resolve({ data: [], error: null }),
    packageIds.length ? db.from("package_translations").select("package_id,locale,name,description").in("package_id", packageIds).in("locale", ["ar", "en"]) : Promise.resolve({ data: [], error: null }),
    serviceIds.length ? db.from("service_prices").select("id,service_id,amount,price_type,billing_period,currency_code,is_active,valid_from,valid_until").in("service_id", serviceIds).eq("currency_code", currency).eq("price_type", "fixed").eq("is_active", true).lte("valid_from", isoNow) : Promise.resolve({ data: [], error: null }),
    productIds.length ? db.from("product_prices").select("id,product_id,amount,price_type,billing_period,currency_code,is_active,valid_from,valid_until").in("product_id", productIds).eq("currency_code", currency).in("price_type", ["fixed", "per_user", "per_branch"]).eq("is_active", true).lte("valid_from", isoNow) : Promise.resolve({ data: [], error: null }),
    packageIds.length ? db.from("package_prices").select("id,package_id,amount,price_type,billing_period,currency_code,is_active,valid_from,valid_until").in("package_id", packageIds).eq("currency_code", currency).eq("price_type", "fixed").eq("is_active", true).lte("valid_from", isoNow) : Promise.resolve({ data: [], error: null })
  ]);

  const errors = [serviceTranslationsResult, productTranslationsResult, packageTranslationsResult,
    servicePricesResult, productPricesResult, packagePricesResult].find((item: any) => item.error)?.error;
  if (errors) throw errors;

  function mapTranslations(rows: any[], idKey: string) {
    const map = new Map<string, any>();
    for (const row of rows || []) {
      const id = row[idKey];
      const current = map.get(id);
      if (!current || row.locale === "ar") map.set(id, row);
    }
    return map;
  }

  function pickPrice(rows: any[], idKey: string, preferredTypes?: Map<string, string>) {
    const map = new Map<string, any>();
    const rank = (row: any, id: string) => {
      const preferred = preferredTypes?.get(id);
      if (preferred && row.price_type === preferred) return 0;
      if (row.price_type === "fixed") return 1;
      return 2;
    };
    for (const row of rows || []) {
      if (!isCurrentPrice(row, now) || row.billing_period) continue;
      const id = row[idKey];
      const current = map.get(id);
      if (!current || rank(row, id) < rank(current, id) ||
          (rank(row, id) === rank(current, id) && new Date(row.valid_from).getTime() > new Date(current.valid_from).getTime())) {
        map.set(id, row);
      }
    }
    return map;
  }

  const serviceText = mapTranslations(serviceTranslationsResult.data || [], "service_id");
  const productText = mapTranslations(productTranslationsResult.data || [], "product_id");
  const packageText = mapTranslations(packageTranslationsResult.data || [], "package_id");
  const servicePrices = pickPrice(servicePricesResult.data || [], "service_id");
  const productPricingModels = new Map(products.map((item: any) => [item.id, item.pricing_model]));
  const productPrices = pickPrice(productPricesResult.data || [], "product_id", productPricingModels);
  const packagePrices = pickPrice(packagePricesResult.data || [], "package_id");

  const serviceItems: StoreItem[] = services.map((item: any) => {
    const translation = serviceText.get(item.id);
    const price = servicePrices.get(item.id);
    return {
      id: item.id, type: "service", name: translation?.name || item.slug,
      description: translation?.short_description || "",
      price: price ? Number(price.amount) : null,
      currency, price_type: price?.price_type, billing_period: price?.billing_period || null,
      orderable: Boolean(price), pricing_model: item.pricing_model, featured: item.is_featured
    };
  });

  const productItems: StoreItem[] = products.map((item: any) => {
    const translation = productText.get(item.id);
    const price = productPrices.get(item.id);
    const recurring = item.pricing_model === "subscription";
    return {
      id: item.id, type: "product", name: translation?.name || item.slug,
      description: translation?.short_description || "",
      price: price && !recurring ? Number(price.amount) : null,
      currency, price_type: price?.price_type, billing_period: price?.billing_period || null,
      orderable: Boolean(price) && !recurring, pricing_model: item.pricing_model, featured: item.is_featured
    };
  });

  const packageItems: StoreItem[] = packages.map((item: any) => {
    const translation = packageText.get(item.id);
    const price = packagePrices.get(item.id);
    return {
      id: item.id, type: "package", name: translation?.name || item.slug,
      description: translation?.description || "",
      price: price ? Number(price.amount) : null,
      currency, price_type: price?.price_type, billing_period: price?.billing_period || null,
      orderable: Boolean(price), pricing_model: item.package_type, featured: item.is_featured
    };
  });

  return [...serviceItems, ...productItems, ...packageItems]
    .sort((a, b) => Number(Boolean(b.featured)) - Number(Boolean(a.featured)));
}

export async function fetchMyQuoteRequests(userId: string) {
  const db = getDb();
  const { data, error } = await db.from("quote_requests")
    .select("id,reference_code,requester_name,organization_name,description,status,priority,created_at,estimated_budget,budget_currency")
    .eq("customer_user_id", userId)
    .order("created_at", { ascending: false })
    .limit(50);
  if (error) throw error;
  return data || [];
}

export async function fetchMyOrders(userId: string) {
  const db = getDb();
  const { data, error } = await db.from("orders_api")
    .select("id,order_number,user_id,organization_id,status,currency_code,subtotal,discount_total,tax_total,total_amount,customer_note,created_at,updated_at")
    .eq("user_id", userId)
    .order("created_at", { ascending: false })
    .limit(50);
  if (error) throw error;

  const orders = data || [];
  const ids = orders.map((item: any) => item.id);
  if (!ids.length) return orders.map((item: any) => ({ ...item, lines: [] }));

  const { data: lines, error: lineError } = await db.from("order_items")
    .select("id,order_id,item_name_snapshot,quantity,unit_price,line_total")
    .in("order_id", ids)
    .order("sort_order", { ascending: true });
  if (lineError) throw lineError;

  const byOrder = new Map<string, any[]>();
  for (const line of lines || []) {
    const group = byOrder.get(line.order_id) || [];
    group.push(line);
    byOrder.set(line.order_id, group);
  }
  return orders.map((item: any) => ({ ...item, lines: byOrder.get(item.id) || [] }));
}

export async function fetchMySupportTickets(userId: string) {
  const db = getDb();
  const { data, error } = await db.from("v_tickets")
    .select("id,reference,subject,category,priority,status,profile_id,organization_id,project_id,created_at,updated_at")
    .eq("profile_id", userId)
    .order("created_at", { ascending: false })
    .limit(50);
  if (error) throw error;
  return data || [];
}

export async function fetchNotifications(userId: string) {
  const db = getDb();
  const { data, error } = await db.from("notifications")
    .select("id,title,body,action_url,category,read_at,created_at,is_marketing")
    .eq("user_id", userId)
    .order("created_at", { ascending: false })
    .limit(100);
  if (error) throw error;
  return data || [];
}

export async function markNotificationRead(notificationId: string | null) {
  const db = getDb();
  const { data, error } = await db.rpc("mark_my_notifications_read", {
    p_notification_id: notificationId
  });
  if (error) throw error;
  return data;
}

export async function fetchProfile(userId: string) {
  const db = getDb();
  const { data, error } = await db.from("profiles")
    .select("id,display_name,phone,locale,address")
    .eq("id", userId)
    .maybeSingle();
  if (error) throw error;
  return data;
}

export async function updateProfile(userId: string, input: {
  display_name: string;
  phone: string;
  address: string;
}) {
  const db = getDb();
  const { data, error } = await db.from("profiles")
    .update({
      display_name: input.display_name.trim(),
      phone: input.phone.trim(),
      address: input.address.trim(),
      locale: "ar",
      updated_at: new Date().toISOString()
    })
    .eq("id", userId)
    .select("id,display_name,phone,locale,address")
    .single();
  if (error) throw error;
  return data;
}

export async function fetchNotificationPreferences(userId: string) {
  const db = getDb();
  const { data, error } = await db.from("user_notification_preferences")
    .select("in_app_enabled,push_enabled,email_enabled,whatsapp_enabled,marketing_push_opt_in")
    .eq("user_id", userId)
    .maybeSingle();
  if (error) throw error;
  return data || {
    in_app_enabled: true,
    push_enabled: true,
    email_enabled: true,
    whatsapp_enabled: false,
    marketing_push_opt_in: false
  };
}

export async function saveNotificationPreferences(userId: string, input: {
  in_app_enabled: boolean;
  push_enabled: boolean;
  email_enabled: boolean;
  whatsapp_enabled: boolean;
  marketing_push_opt_in: boolean;
}) {
  const db = getDb();
  const { error } = await db.from("user_notification_preferences")
    .upsert({ user_id: userId, ...input, updated_at: new Date().toISOString() }, { onConflict: "user_id" });
  if (error) throw error;
}

export async function submitQuoteRequest(input: {
  requester_name: string;
  phone: string;
  email?: string;
  organization_name?: string;
  sector?: string;
  city?: string;
  description: string;
  service_id?: string | null;
  preferred_contact_method?: string;
}) {
  const db = getDb();
  const { data, error } = await db.functions.invoke("submit-quote-request", {
    body: {
      ...input,
      source: "android",
      preferred_contact_method: input.preferred_contact_method || "phone"
    }
  });
  if (error) throw error;
  if (data?.error) throw new Error(data.error);
  return data;
}

export async function submitContactMessage(input: {
  sender_name: string;
  email?: string;
  phone?: string;
  subject: string;
  message: string;
  preferred_contact_method: "email" | "phone" | "whatsapp";
}) {
  const db = getDb();
  const { data, error } = await db.functions.invoke("submit-contact-message", {
    body: { ...input, source: "android" }
  });
  if (error) throw error;
  if (data?.error) throw new Error(data.error);
  return data;
}

export async function createSupportTicket(input: {
  subject: string;
  description: string;
  category?: string;
}) {
  const db = getDb();
  const { data, error } = await db.functions.invoke("create-support-ticket", {
    body: { ...input, source: "android" }
  });
  if (error) throw error;
  if (data?.error) throw new Error(data.error);
  return data;
}

// A retry of the same order must reuse its key, so a lost response cannot create a duplicate.
const pendingOrderKeys = new Map<string, string>();

export async function createMobileOrder(input: {
  items: Array<{ type: "service" | "product" | "package"; id: string; quantity: number }>;
  customerNote?: string;
}) {
  const db = getDb();
  const signature = JSON.stringify(input.items);
  const idempotencyKey = pendingOrderKeys.get(signature) ||
    "android-" + Date.now().toString(36) + "-" + Math.random().toString(36).slice(2, 14);
  pendingOrderKeys.set(signature, idempotencyKey);
  const { data, error } = await db.rpc("create_mobile_order", {
    p_currency_code: "YER",
    p_items: input.items,
    p_organization_id: null,
    p_coupon_code: null,
    p_idempotency_key: idempotencyKey,
    p_customer_note: input.customerNote || null
  });
  if (error) throw error;
  if (!data?.ok) throw new Error(data?.error || "لم يتم إنشاء الطلب.");
  pendingOrderKeys.delete(signature);
  return data;
}

export async function askAssistant(message: string) {
  const db = getDb();
  const { data, error } = await db.functions.invoke("ai-assistant-chat", {
    body: { message, locale: "ar" }
  });
  if (error) throw error;
  if (data?.error) throw new Error(data.error);
  return data as { answer: string; message_id?: string; citations?: Array<{ title: string; source_id: string }>; conversation_id: string };
}

export function formatMoney(value: number | string | null | undefined, currency = "YER") {
  if (value === null || value === undefined || value === "") return "حسب الاتفاق";
  const amount = Number(value);
  if (!Number.isFinite(amount)) return "—";
  try {
    return new Intl.NumberFormat("ar-YE", {
      style: "currency",
      currency,
      maximumFractionDigits: 0
    }).format(amount);
  } catch {
    return amount.toLocaleString("ar-YE") + " " + currency;
  }
}

export function formatDate(value: string | null | undefined) {
  if (!value) return "—";
  const date = new Date(value);
  if (Number.isNaN(date.getTime())) return "—";
  return date.toLocaleDateString("ar-YE", { year: "numeric", month: "short", day: "numeric" });
}

export function statusText(value: string | null | undefined) {
  const labels: Record<string, string> = {
    new: "جديد",
    under_review: "قيد المراجعة",
    contacted: "تم التواصل",
    needs_analysis: "تحليل الاحتياج",
    quoted: "تم تقديم عرض",
    accepted: "مقبول",
    rejected: "مرفوض",
    converted: "تم التحويل",
    closed: "مغلق",
    pending_payment: "بانتظار اعتماد الفاتورة",
    draft: "مسودة",
    processing: "قيد التنفيذ",
    confirmed: "مؤكد",
    completed: "مكتمل",
    cancelled: "ملغي",
    refunded: "مسترد",
    on_hold: "معلق",
    replied: "تم الرد",
    open: "مفتوح",
    in_progress: "قيد المعالجة",
    waiting_customer: "بانتظار ردك",
    waiting_vendor: "بانتظار المورد",
    resolved: "تم الحل"
  };
  return value ? labels[value] || value : "—";
}

export function priorityText(value: string | null | undefined) {
  const labels: Record<string, string> = { low: "منخفضة", normal: "عادية", high: "عالية", urgent: "عاجلة" };
  return value ? labels[value] || value : "—";
}

export async function registerPushDevice(token: string, deviceLabel?: string) {
  const db = getDb();
  const { data, error } = await db.rpc("register_push_device", {
    p_token: token,
    p_platform: "android",
    p_device_label: deviceLabel || "Android"
  });
  if (error) throw error;
  return data;
}
