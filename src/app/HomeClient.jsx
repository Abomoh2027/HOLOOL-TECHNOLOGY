'use client';

import { useEffect, useMemo, useState } from "react";
import { getSupabaseBrowserClient } from "../lib/supabase";

const companyDefaults = {
  name_ar: "حُلول للتقنية",
  name_en: "HOLOOL TECHNOLOGY",
  tagline_ar: "حلول تقنية وهندسية تُحوّل أفكارك إلى واقع",
  about_ar: "نقدم حلولاً تقنية وهندسية عملية تساعد الأفراد والمنشآت على التطور، وتحسين أعمالهم، والاستفادة من التقنية بثقة.",
  email: "Eng.allessani@gmail.com",
  phones: ["773658308"],
  whatsapp: "967773658308",
  address_ar: "اليمن - صنعاء"
};

const fallbackServices = [
  { number: "01", title: "تطوير المواقع والتطبيقات", description: "تصميم وبرمجة تجارب رقمية سريعة وعملية تناسب احتياجات مشروعك." },
  { number: "02", title: "الحلول والأنظمة التقنية", description: "أنظمة إدارية وتشغيلية تساعدك على تنظيم أعمالك ومتابعة الأداء." },
  { number: "03", title: "الاستشارات والدعم الفني", description: "مساندة فنية وتوجيه تقني من دراسة الاحتياج حتى التشغيل." },
  { number: "04", title: "الحلول الهندسية والرقمية", description: "ربط الخبرة الهندسية بالأدوات الرقمية لتقديم حلول قابلة للتطبيق." }
];

const emptyQuote = {
  requester_name: "",
  organization_name: "",
  phone: "",
  email: "",
  sector: "",
  city: "صنعاء",
  expected_timeline: "",
  preferred_contact_method: "phone",
  description: ""
};

const emptyContact = { sender_name: "", email: "", phone: "", subject: "", message: "" };

export default function Home({ initialContent = {} }) {
  const db = useMemo(() => getSupabaseBrowserClient(), []);
  const [company, setCompany] = useState(
    initialContent.company && typeof initialContent.company === "object"
      ? { ...companyDefaults, ...initialContent.company }
      : companyDefaults
  );
  const [quote, setQuote] = useState(emptyQuote);
  const [contact, setContact] = useState(emptyContact);
  const [quoteState, setQuoteState] = useState({ busy: false, message: "", error: false });
  const [contactState, setContactState] = useState({ busy: false, message: "", error: false });
  const [services, setServices] = useState(initialContent.services || []);
  const [projects, setProjects] = useState(initialContent.projects || []);
  const [articles, setArticles] = useState(initialContent.articles || []);
  const [faqs, setFaqs] = useState(initialContent.faqs || []);
  const [mobileMenuOpen, setMobileMenuOpen] = useState(false);

  useEffect(() => {
    let active = true;
    if (typeof window !== "undefined" && "serviceWorker" in navigator) {
      navigator.serviceWorker.register("/sw.js", { scope: "/", updateViaCache: "none" }).catch(() => {});
    }

    if (db) {
      db.from("system_settings")
        .select("value")
        .eq("key", "company")
        .maybeSingle()
        .then(({ data }) => {
          if (active && data && data.value && typeof data.value === "object") {
            setCompany((current) => ({ ...current, ...data.value }));
          }
        })
        .catch(() => {});

      if (
        !initialContent.services?.length ||
        !initialContent.projects?.length ||
        !initialContent.articles?.length ||
        !initialContent.faqs?.length
      ) {
        Promise.all([
          db.from("services")
            .select("id, slug, is_featured, sort_order, service_translations!inner(locale, name, short_description, description)")
            .eq("status", "published")
            .eq("service_translations.locale", "ar")
            .order("is_featured", { ascending: false })
            .order("sort_order", { ascending: true })
            .limit(8),
          db.from("portfolio_projects")
            .select("id, slug, project_type, city, cover_url, is_demo, portfolio_project_translations!inner(locale, name, summary, technologies)")
            .eq("status", "published")
            .eq("portfolio_project_translations.locale", "ar")
            .order("published_at", { ascending: false })
            .limit(3),
          db.from("articles")
            .select("id, slug, published_at, article_translations!inner(locale, title, excerpt)")
            .eq("status", "published")
            .eq("article_translations.locale", "ar")
            .not("published_at", "is", null)
            .lte("published_at", new Date().toISOString())
            .order("published_at", { ascending: false })
            .limit(3),
          db.from("faqs")
            .select("id, sort_order, faq_translations!inner(locale, question, answer)")
            .eq("status", "published")
            .eq("faq_translations.locale", "ar")
            .order("sort_order", { ascending: true })
            .limit(5)
        ]).then(([serviceResult, projectResult, articleResult, faqResult]) => {
          if (!active) return;
          const firstTranslation = (row, key) => {
            const value = row?.[key];
            return Array.isArray(value) ? value[0] : value;
          };
          if (!serviceResult.error && Array.isArray(serviceResult.data)) {
            setServices(serviceResult.data.map((row) => ({
              ...row,
              translation: firstTranslation(row, "service_translations")
            })));
          }
          if (!projectResult.error && Array.isArray(projectResult.data)) {
            setProjects(projectResult.data.map((row) => ({
              ...row,
              translation: firstTranslation(row, "portfolio_project_translations")
            })));
          }
          if (!articleResult.error && Array.isArray(articleResult.data)) {
            setArticles(articleResult.data.map((row) => ({
              ...row,
              translation: firstTranslation(row, "article_translations")
            })));
          }
          if (!faqResult.error && Array.isArray(faqResult.data)) {
            setFaqs(faqResult.data.map((row) => ({
              ...row,
              translation: firstTranslation(row, "faq_translations")
            })));
          }
        }).catch(() => {});
      }
    }

    return () => { active = false; };
  }, [db, initialContent]);

  const setQuoteField = (field, value) => setQuote((current) => ({ ...current, [field]: value }));
  const setContactField = (field, value) => setContact((current) => ({ ...current, [field]: value }));

  async function submitQuote(event) {
    event.preventDefault();
    if (!db) {
      setQuoteState({ busy: false, error: true, message: "نموذج الطلب غير متاح حالياً. يرجى التواصل معنا هاتفياً أو عبر واتساب." });
      return;
    }
    setQuoteState({ busy: true, error: false, message: "" });
    try {
      const { error } = await db.functions.invoke("submit-quote-request", { body: quote });
      if (error) throw error;
      setQuote(emptyQuote);
      setQuoteState({ busy: false, error: false, message: "وصل طلبك بنجاح. سنتواصل معك في أقرب فرصة." });
    } catch (error) {
      setQuoteState({ busy: false, error: true, message: error?.message || "تعذر إرسال الطلب. حاول مرة أخرى أو تواصل معنا مباشرة." });
    }
  }

  async function submitContact(event) {
    event.preventDefault();
    if (!db) {
      setContactState({ busy: false, error: true, message: "تعذر إرسال الرسالة حالياً. يرجى استخدام الهاتف أو واتساب." });
      return;
    }
    if (!contact.email.trim() && !contact.phone.trim()) {
      setContactState({ busy: false, error: true, message: "أدخل البريد الإلكتروني أو رقم الهاتف حتى نتمكن من الرد عليك." });
      return;
    }
    setContactState({ busy: true, error: false, message: "" });
    try {
      const { error } = await db.functions.invoke("submit-contact-message", { body: contact });
      if (error) throw error;
      setContact(emptyContact);
      setContactState({ busy: false, error: false, message: "شكراً لتواصلك. تم استلام رسالتك." });
    } catch (error) {
      setContactState({ busy: false, error: true, message: error?.message || "تعذر إرسال الرسالة. حاول لاحقاً." });
    }
  }

  const phone = Array.isArray(company.phones) ? company.phones[0] : company.phone;
  const phoneLink = String(phone || "").replace(/[^\d+]/g, "");
  const whatsapp = String(company.whatsapp || "967773658308").replace(/[^\d]/g, "");
  const serviceCards = services.length
    ? services.map((item, index) => ({
        number: String(index + 1).padStart(2, "0"),
        title: item.translation?.name || item.slug,
        description: item.translation?.short_description || item.translation?.description || "",
      }))
    : fallbackServices;

  return (
    <main id="main-content" tabIndex={-1}>
      <a className="skip-link" href="#main-content">تخطي إلى المحتوى</a>
      <header className="site-header">
        <div className="container nav-wrap">
          <a className="brand" href="#home" aria-label="حلول للتقنية">
            <span className="brand-mark">ح</span>
            <span><strong>{company.name_ar}</strong><small>{company.name_en}</small></span>
          </a>
          <nav className="main-nav" aria-label="التنقل الرئيسي">
            <a href="#home">الرئيسية</a>
            <a href="#services">خدماتنا</a>
            {projects.length > 0 && <a href="#projects">نماذج الأعمال</a>}
            <a href="#about">من نحن</a>
            <a href="#request">اطلب خدمة</a>
            <a href="#contact">تواصل معنا</a>
            {faqs.length > 0 && <a href="#faq">الأسئلة الشائعة</a>}
          </nav>
          <button
            className="menu-toggle"
            type="button"
            aria-label={mobileMenuOpen ? "إغلاق القائمة" : "فتح القائمة"}
            aria-expanded={mobileMenuOpen}
            aria-controls="mobile-nav"
            onClick={() => setMobileMenuOpen((open) => !open)}
          >
            <span />
            <span />
            <span />
          </button>
          <nav id="mobile-nav" className={mobileMenuOpen ? "mobile-nav open" : "mobile-nav"} aria-label="التنقل على الهاتف">
            <a href="#home" onClick={() => setMobileMenuOpen(false)}>الرئيسية</a>
            <a href="#services" onClick={() => setMobileMenuOpen(false)}>خدماتنا</a>
            {projects.length > 0 && <a href="#projects" onClick={() => setMobileMenuOpen(false)}>نماذج الأعمال</a>}
            <a href="#about" onClick={() => setMobileMenuOpen(false)}>من نحن</a>
            <a href="#request" onClick={() => setMobileMenuOpen(false)}>اطلب خدمة</a>
            <a href="#contact" onClick={() => setMobileMenuOpen(false)}>تواصل معنا</a>
            {faqs.length > 0 && <a href="#faq" onClick={() => setMobileMenuOpen(false)}>الأسئلة الشائعة</a>}
          </nav>
          <a className="nav-call" href={phoneLink ? "tel:" + phoneLink : "#contact"}>تواصل معنا</a>
        </div>
      </header>

      <section className="hero" id="home">
        <div className="hero-glow glow-one" /><div className="hero-glow glow-two" />
        <div className="container hero-grid">
          <div className="hero-copy">
            <span className="eyebrow"><i /> شريكك في التحول الرقمي والهندسي</span>
            <h1>تقنية تصنع الفرق،<br /><em>وحلول تبني المستقبل.</em></h1>
            <p>{company.tagline_ar || companyDefaults.tagline_ar}. نساعدك على الانتقال من الفكرة إلى الحل، بخطوات واضحة وتنفيذ يركز على النتائج.</p>
            <div className="hero-actions">
              <a className="btn btn-primary" href="#request">ابدأ مشروعك <span>←</span></a>
              <a className="btn btn-ghost" href="#services">اكتشف خدماتنا</a>
            </div>
            <div className="hero-trust"><span className="trust-dot" /><span>حلول تقنية وهندسية من مكان واحد</span><b>•</b><span>اليمن - صنعاء</span></div>
          </div>
          <div className="hero-visual" aria-label="رسم تجريدي للتقنية">
            <div className="orbit orbit-a" /><div className="orbit orbit-b" /><div className="orbit orbit-c" />
            <div className="visual-core"><span className="core-symbol">ح</span><strong>HOLOOL</strong><small>TECHNOLOGY</small></div>
            <div className="float-card card-top"><span className="float-icon">⌘</span><span><b>حلول ذكية</b><small>Smart solutions</small></span></div>
            <div className="float-card card-bottom"><span className="float-icon">↗</span><span><b>نمو مستدام</b><small>Built for growth</small></span></div>
            <span className="visual-point point-a" /><span className="visual-point point-b" /><span className="visual-point point-c" />
          </div>
        </div>
      </section>

      <section className="quick-strip">
        <div className="container quick-grid">
          <div><span className="quick-icon">01</span><span><b>نفهم احتياجك</b><small>نبدأ بالاستماع والتحليل</small></span></div>
          <div><span className="quick-icon">02</span><span><b>نخطط للحل</b><small>خطة واضحة وقابلة للتنفيذ</small></span></div>
          <div><span className="quick-icon">03</span><span><b>ننّفذ وندعم</b><small>متابعة ودعم بعد التسليم</small></span></div>
        </div>
      </section>

      <section className="section services-section" id="services">
        <div className="container">
          <div className="section-heading">
            <span className="eyebrow dark"><i /> ماذا نقدم؟</span>
            <h2>خدمات متكاملة، <em>لأهداف أكبر</em></h2>
            <p>نجمع بين التقنية والهندسة لنقدم لك خدمات مترابطة تدعم عملك في كل مرحلة.</p>
          </div>
          <div className="service-grid">
            {serviceCards.map((service) => (
              <article className="service-card" key={service.number}>
                <div className="service-top"><span className="service-number">{service.number}</span><span className="service-arrow">↗</span></div>
                <h3>{service.title}</h3>
                <p>{service.description}</p>
                <a href="#request">ناقش احتياجك <span>←</span></a>
              </article>
            ))}
          </div>
        </div>
      </section>

      {projects.length > 0 && (
        <section className="section portfolio-section" id="projects">
          <div className="container">
            <div className="section-heading">
              <span className="eyebrow dark"><i /> نماذج من أعمالنا</span>
              <h2>حلول عملية، <em>وتجارب قابلة للتطوير</em></h2>
              <p>أمثلة مختارة من بنية الحلول التي نعمل عليها. نوضح بجلاء ما هو نموذج توضيحي وما هو مشروع منشور.</p>
            </div>
            <div className="portfolio-grid">
              {projects.map((project) => (
                <article className="portfolio-card" key={project.id}>
                  <div className="portfolio-card-top">
                    <span>{project.is_demo ? "نموذج توضيحي" : "مشروع منشور"}</span>
                    <span>{project.project_type || "حل تقني"}</span>
                  </div>
                  <h3>{project.translation?.name || project.slug}</h3>
                  <p>{project.translation?.summary || "حل تقني مصمم وفق احتياج المشروع."}</p>
                  {Array.isArray(project.translation?.technologies) && project.translation.technologies.length > 0 && (
                    <div className="portfolio-tags">
                      {project.translation.technologies.slice(0, 4).map((technology) => (
                        <span key={technology}>{technology}</span>
                      ))}
                    </div>
                  )}
                </article>
              ))}
            </div>
            <p className="portfolio-note">النماذج التوضيحية ليست ادعاءً بتنفيذ مشاريع فعلية لدى عملاء.</p>
          </div>
        </section>
      )}

      <section className="about-section" id="about">
        <div className="container about-grid">
          <div className="about-art">
            <div className="about-frame"><div className="about-logo">ح</div><div className="about-lines"><i /><i /><i /></div><strong>IDEA → SOLUTION</strong></div>
            <span className="about-badge">HOLOOL<br />TECHNOLOGY</span>
          </div>
          <div className="about-copy">
            <span className="eyebrow dark"><i /> نبذة عن حلول</span>
            <h2>نؤمن أن الحل الجيد<br /><em>يبدأ بفهم التحدي.</em></h2>
            <p>{company.about_ar || companyDefaults.about_ar}</p>
            <div className="about-points">
              <div><span>✓</span><b>حلول مبنية على احتياج حقيقي</b></div>
              <div><span>✓</span><b>تنفيذ واضح وتواصل مستمر</b></div>
              <div><span>✓</span><b>تركيز على الجودة والاستدامة</b></div>
            </div>
            <a className="btn btn-dark" href="#contact">تعرف علينا أكثر <span>←</span></a>
          </div>
        </div>
      </section>

      <section className="request-section" id="request">
        <div className="container request-grid">
          <div className="request-copy">
            <span className="eyebrow"><i /> لنبدأ معاً</span>
            <h2>لديك فكرة أو تحدٍ؟<br /><em>دعنا نساعدك.</em></h2>
            <p>شاركنا بعض التفاصيل عن مشروعك، وسنعود إليك لمناقشة المتطلبات والخطوات المناسبة.</p>
            <div className="contact-mini">
              <div><span>☎</span><span><small>اتصل بنا</small><b>{phone || "773658308"}</b></span></div>
              <div><span>✉</span><span><small>البريد الإلكتروني</small><b>{company.email}</b></span></div>
            </div>
          </div>
          <form className="request-form" onSubmit={submitQuote}>
            <h3>طلب خدمة أو عرض سعر</h3>
            <p>املأ النموذج وسنتواصل معك.</p>
            <div className="form-grid">
              <label>الاسم الكامل<input required minLength={2} maxLength={150} autoComplete="name" value={quote.requester_name} onChange={(e) => setQuoteField("requester_name", e.target.value)} placeholder="اسمك" /></label>
              <label>اسم المنشأة<input value={quote.organization_name} onChange={(e) => setQuoteField("organization_name", e.target.value)} placeholder="اسم الشركة (اختياري)" /></label>
              <label>رقم الهاتف<input type="tel" required minLength={5} maxLength={40} autoComplete="tel" value={quote.phone} onChange={(e) => setQuoteField("phone", e.target.value)} placeholder="رقم التواصل" /></label>
              <label>البريد الإلكتروني<input type="email" maxLength={254} autoComplete="email" value={quote.email} onChange={(e) => setQuoteField("email", e.target.value)} placeholder="name@example.com" /></label>
              <label>مجال العمل<input value={quote.sector} onChange={(e) => setQuoteField("sector", e.target.value)} placeholder="مجال أو نشاط المشروع" /></label>
              <label>المدة المتوقعة<select value={quote.expected_timeline} onChange={(e) => setQuoteField("expected_timeline", e.target.value)}><option value="">اختر المدة</option><option>عاجل</option><option>أسبوع إلى شهر</option><option>شهر إلى ثلاثة أشهر</option><option>أكثر من ثلاثة أشهر</option><option>غير محدد</option></select></label>
            </div>
            <label>تفاصيل الطلب<textarea required minLength={10} maxLength={10000} rows="4" value={quote.description} onChange={(e) => setQuoteField("description", e.target.value)} placeholder="صف لنا ما تحتاج إليه..." /></label>
            <button className="btn btn-primary form-submit" type="submit" disabled={quoteState.busy}>{quoteState.busy ? "جارٍ الإرسال..." : "إرسال الطلب"} <span>←</span></button>
            {quoteState.message && <p className={quoteState.error ? "form-message error" : "form-message success"} role="status">{quoteState.message}</p>}
          </form>
        </div>
      </section>

      <section className="contact-section section" id="contact">
        <div className="container contact-grid">
          <div>
            <span className="eyebrow dark"><i /> تواصل معنا</span>
            <h2>قنوات تواصل<br /><em>مباشرة وسهلة.</em></h2>
            <p>يسعدنا استقبال استفسارك ومناقشة كيف يمكننا مساعدتك.</p>
            <div className="contact-details">
              <a href={"mailto:" + company.email}><span>✉</span><span><small>البريد الإلكتروني</small><b>{company.email}</b></span></a>
              <a href={phoneLink ? "tel:" + phoneLink : "#"}><span>☎</span><span><small>الهاتف</small><b>{phone || "773658308"}</b></span></a>
              <div><span>⌖</span><span><small>العنوان</small><b>{company.address_ar || companyDefaults.address_ar}</b></span></div>
            </div>
          </div>
          <form className="contact-form" onSubmit={submitContact}>
            <h3>أرسل لنا رسالة</h3>
            <label>الاسم<input required minLength={2} maxLength={150} autoComplete="name" value={contact.sender_name} onChange={(e) => setContactField("sender_name", e.target.value)} /></label>
            <label>البريد الإلكتروني<input type="email" maxLength={254} autoComplete="email" value={contact.email} onChange={(e) => setContactField("email", e.target.value)} /></label>
            <label>رقم الهاتف<input type="tel" minLength={5} maxLength={40} autoComplete="tel" value={contact.phone} onChange={(e) => setContactField("phone", e.target.value)} /></label>
            <label>الموضوع<input required minLength={2} maxLength={200} value={contact.subject} onChange={(e) => setContactField("subject", e.target.value)} /></label>
            <label>الرسالة<textarea required minLength={5} maxLength={8000} rows="4" value={contact.message} onChange={(e) => setContactField("message", e.target.value)} /></label>
            <button className="btn btn-dark" type="submit" disabled={contactState.busy}>{contactState.busy ? "جارٍ الإرسال..." : "إرسال الرسالة"} <span>←</span></button>
            {contactState.message && <p className={contactState.error ? "form-message error" : "form-message success"} role="status">{contactState.message}</p>}
          </form>
        </div>
      </section>

      {faqs.length > 0 && (
        <section className="section faq-section" id="faq">
          <div className="container">
            <div className="section-heading">
              <span className="eyebrow dark"><i /> إجابات واضحة</span>
              <h2>أسئلة <em>تتكرر كثيراً</em></h2>
              <p>إجابات مباشرة تساعدك على فهم خدماتنا وآلية العمل معنا.</p>
            </div>
            <div className="faq-list">
              {faqs.map((faq) => (
                <details className="faq-item" key={faq.id}>
                  <summary>{faq.translation?.question || "سؤال"}</summary>
                  <p>{faq.translation?.answer || ""}</p>
                </details>
              ))}
            </div>
          </div>
        </section>
      )}

      {articles.length > 0 && (
        <section className="section insights-section" id="insights">
          <div className="container">
            <div className="section-heading">
              <span className="eyebrow dark"><i /> معرفة تقنية</span>
              <h2>أفكار <em>ومقالات مختارة</em></h2>
              <p>محتوى معرفي منشور حول الأنظمة والتحول الرقمي والبنية التقنية.</p>
            </div>
            <div className="insights-grid">
              {articles.map((article) => (
                <article className="insight-card" key={article.id}>
                  <time dateTime={article.published_at}>
                    {new Date(article.published_at).toLocaleDateString("ar", { year: "numeric", month: "long", day: "numeric" })}
                  </time>
                  <h3>{article.translation?.title || article.slug}</h3>
                  <p>{article.translation?.excerpt || ""}</p>
                </article>
              ))}
            </div>
          </div>
        </section>
      )}

      <footer className="site-footer">
        <div className="container footer-main">
          <a className="brand footer-brand" href="#home"><span className="brand-mark">ح</span><span><strong>{company.name_ar}</strong><small>{company.name_en}</small></span></a>
          <p>حلول تقنية وهندسية تساعدك على بناء المستقبل.</p>
          <div className="footer-links"><a href="#services">الخدمات</a><a href="#about">من نحن</a><a href="#request">طلب خدمة</a><a href="/admin">إدارة الموقع</a></div>
        </div>
        <div className="container footer-bottom"><span>© {new Date().getFullYear()} {company.name_en}. جميع الحقوق محفوظة.</span><span>صُنع بعناية في اليمن</span></div>
      </footer>
      {whatsapp && <a className="whatsapp-fab" href={"https://wa.me/" + whatsapp} target="_blank" rel="noreferrer" aria-label="تواصل عبر واتساب">W</a>}
    </main>
  );
}
