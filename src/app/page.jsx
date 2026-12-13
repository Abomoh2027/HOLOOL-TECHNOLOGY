import { createClient } from "@supabase/supabase-js";
import HomeClient from "./HomeClient";

export const revalidate = 300;

const emptyContent = {
  company: null,
  services: [],
  projects: [],
  articles: [],
  faqs: []
};

function withTranslation(rows, key) {
  return (rows || []).map((row) => {
    const value = row?.[key];
    return {
      ...row,
      translation: Array.isArray(value) ? value[0] : value
    };
  });
}

async function getPublicContent() {
  const url = process.env.NEXT_PUBLIC_SUPABASE_URL;
  const publishableKey = process.env.NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY;
  if (!url || !publishableKey) return emptyContent;

  try {
    const supabase = createClient(url, publishableKey, {
      auth: { persistSession: false, autoRefreshToken: false }
    });

    const [companyResult, serviceResult, projectResult, articleResult, faqResult] = await Promise.all([
      supabase.from("system_settings")
        .select("value")
        .eq("key", "company")
        .maybeSingle(),
      supabase.from("services")
        .select("id, slug, is_featured, sort_order, service_translations!inner(locale, name, short_description, description)")
        .eq("status", "published")
        .eq("service_translations.locale", "ar")
        .order("is_featured", { ascending: false })
        .order("sort_order", { ascending: true })
        .limit(8),
      supabase.from("portfolio_projects")
        .select("id, slug, project_type, city, cover_url, is_demo, portfolio_project_translations!inner(locale, name, summary, technologies)")
        .eq("status", "published")
        .eq("portfolio_project_translations.locale", "ar")
        .order("published_at", { ascending: false })
        .limit(3),
      supabase.from("articles")
        .select("id, slug, published_at, article_translations!inner(locale, title, excerpt)")
        .eq("status", "published")
        .eq("article_translations.locale", "ar")
        .not("published_at", "is", null)
        .lte("published_at", new Date().toISOString())
        .order("published_at", { ascending: false })
        .limit(3),
      supabase.from("faqs")
        .select("id, sort_order, faq_translations!inner(locale, question, answer)")
        .eq("status", "published")
        .eq("faq_translations.locale", "ar")
        .order("sort_order", { ascending: true })
        .limit(5)
    ]);

    return {
      company: companyResult.error ? null : companyResult.data?.value ?? null,
      services: serviceResult.error ? [] : withTranslation(serviceResult.data, "service_translations"),
      projects: projectResult.error ? [] : withTranslation(projectResult.data, "portfolio_project_translations"),
      articles: articleResult.error ? [] : withTranslation(articleResult.data, "article_translations"),
      faqs: faqResult.error ? [] : withTranslation(faqResult.data, "faq_translations")
    };
  } catch {
    return emptyContent;
  }
}

export default async function HomePage() {
  const initialContent = await getPublicContent();
  return <HomeClient initialContent={initialContent} />;
}
