'use client';

import { useCallback, useEffect, useMemo, useState } from "react";
import { getSupabaseBrowserClient } from "../../../lib/supabase";

const permissionKeys = [
  "crm.contacts.read",
  "crm.contacts.manage",
  "sales.quotes.read",
  "sales.quotes.manage"
];

const emptyPermissions = {
  contactsRead: false,
  contactsManage: false,
  quotesRead: false,
  quotesManage: false
};

const requestStatuses = [
  ["new", "جديد"],
  ["under_review", "قيد المراجعة"],
  ["contacted", "تم التواصل"],
  ["needs_analysis", "تحليل الاحتياج"],
  ["quoted", "تم تقديم عرض"],
  ["accepted", "مقبول"],
  ["rejected", "مرفوض"],
  ["converted", "تم التحويل"],
  ["closed", "مغلق"]
];

const contactStatuses = [
  ["new", "جديد"],
  ["under_review", "قيد المراجعة"],
  ["replied", "تم الرد"],
  ["converted", "تم التحويل"],
  ["closed", "مغلق"],
  ["spam", "غير مرغوب"]
];

const opportunityStages = [
  ["new", "جديدة"],
  ["contacted", "تم التواصل"],
  ["needs_analysis", "تحليل الاحتياج"],
  ["quoted", "عرض سعر"],
  ["negotiation", "تفاوض"],
  ["won", "فوز"],
  ["lost", "خسارة"]
];

function hasPermission(result) {
  return result === true || result?.allowed === true || result?.data === true || result?.data?.allowed === true;
}

async function loadCrmData(db, permissions) {
  const next = { quotes: [], contacts: [], opportunities: [] };
  const errors = [];

  const tasks = [];
  if (permissions.quotesRead || permissions.quotesManage) {
    tasks.push(
      db.from("quote_requests")
        .select("id,reference_code,requester_name,organization_name,sector,phone,whatsapp,email,description,estimated_budget,budget_currency,expected_timeline,preferred_contact_method,source,status,priority,created_at,assigned_to,customer_user_id,organization_id")
        .order("created_at", { ascending: false })
        .limit(100)
        .then(({ data, error }) => {
          if (error) errors.push(error.message);
          else next.quotes = data || [];
        })
    );
  }

  if (permissions.contactsRead || permissions.contactsManage) {
    tasks.push(
      db.from("contact_messages")
        .select("id,reference_code,sender_name,email,phone,subject,message,preferred_contact_method,status,source,created_at,assigned_to")
        .order("created_at", { ascending: false })
        .limit(100)
        .then(({ data, error }) => {
          if (error) errors.push(error.message);
          else next.contacts = data || [];
        })
    );

    tasks.push(
      db.from("opportunities")
        .select("id,title,source,stage,estimated_amount,currency_code,probability_percent,expected_close_date,next_follow_up_at,created_at,quote_request_id,organization_id")
        .order("created_at", { ascending: false })
        .limit(100)
        .then(({ data, error }) => {
          if (error) errors.push(error.message);
          else next.opportunities = data || [];
        })
    );
  }

  await Promise.all(tasks);
  return { data: next, errors };
}

function formatDate(value) {
  if (!value) return "—";
  const date = new Date(value);
  if (Number.isNaN(date.getTime())) return "—";
  return date.toLocaleString("ar-YE", { dateStyle: "medium", timeStyle: "short" });
}

function statusLabel(options, value) {
  return options.find(([key]) => key === value)?.[1] || value || "—";
}

export default function CrmPage() {
  const db = useMemo(() => getSupabaseBrowserClient(), []);
  const [session, setSession] = useState(null);
  const [ready, setReady] = useState(false);
  const [permissions, setPermissions] = useState(emptyPermissions);
  const [activeTab, setActiveTab] = useState("quotes");
  const [quoteRows, setQuoteRows] = useState([]);
  const [contactRows, setContactRows] = useState([]);
  const [opportunityRows, setOpportunityRows] = useState([]);
  const [selected, setSelected] = useState(null);
  const [statusDraft, setStatusDraft] = useState("");
  const [search, setSearch] = useState("");
  const [login, setLogin] = useState({ email: "", password: "" });
  const [busy, setBusy] = useState(false);
  const [loading, setLoading] = useState(false);
  const [error, setError] = useState("");
  const [notice, setNotice] = useState("");

  const refreshData = useCallback(async (permissionSnapshot = permissions) => {
    if (!db) return;
    setLoading(true);
    setError("");
    const { data, errors } = await loadCrmData(db, permissionSnapshot);
    setQuoteRows(data.quotes);
    setContactRows(data.contacts);
    setOpportunityRows(data.opportunities);
    if (errors.length) setError(errors.join(" · "));
    setLoading(false);
  }, [db, permissions]);

  const verifyAccess = useCallback(async (activeSession) => {
    if (!db || !activeSession?.user) {
      setPermissions(emptyPermissions);
      setReady(true);
      return;
    }

    setBusy(true);
    setError("");
    const checks = await Promise.all(
      permissionKeys.map((key) => db.rpc("current_user_has_permission", { p_permission_key: key }))
    );

    const permissionError = checks.find((item) => item.error)?.error;
    if (permissionError) {
      setPermissions(emptyPermissions);
      setError(permissionError.message || "تعذر التحقق من الصلاحيات.");
      setBusy(false);
      setReady(true);
      return;
    }

    const next = {
      contactsRead: hasPermission(checks[0].data),
      contactsManage: hasPermission(checks[1].data),
      quotesRead: hasPermission(checks[2].data),
      quotesManage: hasPermission(checks[3].data)
    };
    setPermissions(next);
    if (!(next.quotesRead || next.quotesManage) && (next.contactsRead || next.contactsManage)) setActiveTab("contacts");

    const canOpen = next.contactsRead || next.contactsManage || next.quotesRead || next.quotesManage;
    if (!canOpen) {
      setError("لا يملك هذا الحساب صلاحية الوصول إلى وحدة العملاء والمبيعات.");
      setBusy(false);
      setReady(true);
      return;
    }

    const { data, errors } = await loadCrmData(db, next);
    setQuoteRows(data.quotes);
    setContactRows(data.contacts);
    setOpportunityRows(data.opportunities);
    if (errors.length) setError(errors.join(" · "));
    setBusy(false);
    setReady(true);
  }, [db]);

  useEffect(() => {
    let mounted = true;
    if (!db) {
      setError("إعدادات Supabase غير مكتملة.");
      setReady(true);
      return () => { mounted = false; };
    }

    db.auth.getSession().then(({ data, error: sessionError }) => {
      if (!mounted) return;
      if (sessionError) setError(sessionError.message);
      const activeSession = data?.session || null;
      setSession(activeSession);
      if (activeSession) verifyAccess(activeSession);
      else setReady(true);
    }).catch((sessionError) => {
      if (mounted) {
        setError(sessionError?.message || "تعذر التحقق من جلسة الدخول.");
        setReady(true);
      }
    });

    const { data: authListener } = db.auth.onAuthStateChange((_event, nextSession) => {
      if (!mounted) return;
      setSession(nextSession);
      setPermissions(emptyPermissions);
      setSelected(null);
      setQuoteRows([]);
      setContactRows([]);
      setOpportunityRows([]);
      if (nextSession) {
        setReady(false);
        verifyAccess(nextSession);
      } else {
        setReady(true);
      }
    });

    return () => {
      mounted = false;
      authListener?.subscription?.unsubscribe();
    };
  }, [db, verifyAccess]);

  async function signIn(event) {
    event.preventDefault();
    if (!db) return;
    setBusy(true);
    setError("");
    const { data, error: signInError } = await db.auth.signInWithPassword(login);
    if (signInError) {
      setError(signInError.message);
      setBusy(false);
      return;
    }
    setSession(data.session);
    await verifyAccess(data.session);
  }

  async function signOut() {
    if (!db) return;
    await db.auth.signOut();
    setSession(null);
    setPermissions(emptyPermissions);
    setQuoteRows([]);
    setContactRows([]);
    setOpportunityRows([]);
    setSelected(null);
  }

  const activeRows = useMemo(() => {
    if (activeTab === "quotes") return quoteRows;
    if (activeTab === "contacts") return contactRows;
    return opportunityRows;
  }, [activeTab, quoteRows, contactRows, opportunityRows]);

  const filteredRows = useMemo(() => {
    const term = search.trim().toLocaleLowerCase();
    if (!term) return activeRows;
    return activeRows.filter((row) => {
      const values = [
        row.reference_code, row.requester_name, row.sender_name, row.organization_name,
        row.sector, row.phone, row.email, row.subject, row.title, row.description, row.message
      ];
      return values.some((value) => String(value || "").toLocaleLowerCase().includes(term));
    });
  }, [activeRows, search]);

  const selectedRecord = useMemo(() => {
    if (!selected) return null;
    const source = selected.type === "quotes" ? quoteRows
      : selected.type === "contacts" ? contactRows : opportunityRows;
    return source.find((row) => row.id === selected.id) || null;
  }, [selected, quoteRows, contactRows, opportunityRows]);

  function chooseRecord(type, row) {
    setSelected({ type, id: row.id });
    setStatusDraft(type === "opportunities" ? row.stage : row.status);
    setNotice("");
  }

  function switchTab(tab) {
    setActiveTab(tab);
    setSelected(null);
    setStatusDraft("");
    setSearch("");
    setNotice("");
  }

  async function saveStatus() {
    if (!db || !selectedRecord) return;
    const canManage = selected.type === "quotes" ? permissions.quotesManage : permissions.contactsManage;
    if (!canManage) return;

    const table = selected.type === "quotes" ? "quote_requests"
      : selected.type === "contacts" ? "contact_messages" : "opportunities";
    const column = selected.type === "opportunities" ? "stage" : "status";
    setBusy(true);
    setError("");
    setNotice("");

    const { error: updateError } = await db.from(table)
      .update({ [column]: statusDraft })
      .eq("id", selectedRecord.id);

    if (updateError) {
      setError(updateError.message);
    } else {
      setNotice("تم تحديث الحالة بنجاح.");
      await refreshData();
    }
    setBusy(false);
  }

  async function createOpportunity(request) {
    if (!db || !permissions.contactsManage || !request) return;
    const alreadyExists = opportunityRows.some((item) => item.quote_request_id === request.id);
    if (alreadyExists) {
      setNotice("توجد فرصة مرتبطة بطلب التسعير هذا بالفعل.");
      return;
    }

    setBusy(true);
    setError("");
    setNotice("");
    const { data, error: createError } = await db.from("opportunities").insert({
      quote_request_id: request.id,
      customer_user_id: request.customer_user_id,
      organization_id: request.organization_id,
      title: "طلب عرض سعر - " + request.reference_code,
      description: request.description,
      source: request.source || "website",
      stage: "new",
      estimated_amount: request.estimated_budget,
      currency_code: request.budget_currency,
      probability_percent: 10,
      created_by: session.user.id
    }).select("id,title,source,stage,estimated_amount,currency_code,probability_percent,expected_close_date,next_follow_up_at,created_at,quote_request_id,organization_id").single();

    if (createError) {
      setError(createError.code === "23505"
        ? "توجد فرصة مرتبطة بهذا الطلب بالفعل."
        : createError.message);
    } else {
      setOpportunityRows((current) => [data, ...current]);
      setNotice("تم إنشاء فرصة وربطها بطلب التسعير.");
      setActiveTab("opportunities");
      setSelected({ type: "opportunities", id: data.id });
      setStatusDraft(data.stage);
    }
    setBusy(false);
  }

  const canOpen = permissions.contactsRead || permissions.contactsManage || permissions.quotesRead || permissions.quotesManage;
  const canManageSelected = selected?.type === "quotes" ? permissions.quotesManage : permissions.contactsManage;
  const statusOptions = selected?.type === "quotes" ? requestStatuses
    : selected?.type === "contacts" ? contactStatuses : opportunityStages;

  if (!ready) {
    return <main className="admin-shell"><div className="admin-loading">جارٍ التحقق من الجلسة والصلاحيات...</div></main>;
  }

  if (!session) {
    return (
      <main className="admin-shell crm-shell">
        <div className="login-card">
          <a className="admin-back" href="/">← العودة إلى الموقع</a>
          <div className="login-brand"><span className="brand-mark">ح</span><span><strong>حُلول للتقنية</strong><small>إدارة العملاء والمبيعات</small></span></div>
          <h1>تسجيل الدخول</h1>
          <p>استخدم حساب الشركة للوصول إلى وحدة CRM.</p>
          <form onSubmit={signIn}>
            <label>البريد الإلكتروني<input type="email" autoComplete="username" required value={login.email} onChange={(event) => setLogin({ ...login, email: event.target.value })} /></label>
            <label>كلمة المرور<input type="password" autoComplete="current-password" required value={login.password} onChange={(event) => setLogin({ ...login, password: event.target.value })} /></label>
            <button className="admin-primary" disabled={busy}>{busy ? "جارٍ الدخول..." : "دخول آمن"}</button>
          </form>
          {error && <p className="admin-alert error">{error}</p>}
        </div>
      </main>
    );
  }

  if (!canOpen) {
    return (
      <main className="admin-shell">
        <header className="admin-topbar">
          <a className="login-brand" href="/"><span className="brand-mark">ح</span><span><strong>حُلول للتقنية</strong><small>مركز الإدارة</small></span></a>
          <button onClick={signOut}>تسجيل الخروج</button>
        </header>
        <div className="admin-container">
          <div className="admin-panel">
            <h2>لا توجد صلاحية للوصول</h2>
            <p>{error || "تحتاج إلى صلاحية CRM أو المبيعات لاستخدام هذه الوحدة."}</p>
          </div>
        </div>
      </main>
    );
  }

  return (
    <main className="admin-shell crm-shell">
      <header className="admin-topbar">
        <a className="login-brand" href="/"><span className="brand-mark">ح</span><span><strong>حُلول للتقنية</strong><small>إدارة العملاء والمبيعات</small></span></a>
        <div className="admin-user"><span>{session.user.email}</span><a href="/admin/operations">مركز العمليات</a><a href="/admin">إعدادات الإدارة</a><button onClick={signOut}>تسجيل الخروج</button></div>
      </header>

      <div className="admin-container">
        <div className="admin-heading">
          <div><span className="admin-kicker">CUSTOMER RELATIONSHIP MANAGEMENT</span><h1>العملاء والمبيعات</h1><p>متابعة طلبات التسعير ورسائل العملاء والفرص التجارية من قاعدة البيانات الفعلية.</p></div>
          <button className="admin-secondary crm-refresh" onClick={() => refreshData()} disabled={loading}>{loading ? "جارٍ التحديث..." : "تحديث البيانات"}</button>
        </div>

        <div className="crm-stat-grid">
          {permissions.quotesRead || permissions.quotesManage ? <div className="crm-stat"><span>طلبات التسعير</span><strong>{quoteRows.length}</strong><small>آخر 100 طلب</small></div> : null}
          {permissions.contactsRead || permissions.contactsManage ? <div className="crm-stat"><span>رسائل التواصل</span><strong>{contactRows.length}</strong><small>آخر 100 رسالة</small></div> : null}
          {permissions.contactsRead || permissions.contactsManage ? <div className="crm-stat"><span>الفرص التجارية</span><strong>{opportunityRows.length}</strong><small>آخر 100 فرصة</small></div> : null}
        </div>

        <div className="admin-tabs crm-tabs">
          {(permissions.quotesRead || permissions.quotesManage) && <button className={activeTab === "quotes" ? "selected" : ""} onClick={() => switchTab("quotes")}>طلبات التسعير <span>{quoteRows.length}</span></button>}
          {(permissions.contactsRead || permissions.contactsManage) && <button className={activeTab === "contacts" ? "selected" : ""} onClick={() => switchTab("contacts")}>رسائل التواصل <span>{contactRows.length}</span></button>}
          {(permissions.contactsRead || permissions.contactsManage) && <button className={activeTab === "opportunities" ? "selected" : ""} onClick={() => switchTab("opportunities")}>الفرص التجارية <span>{opportunityRows.length}</span></button>}
        </div>

        {notice && <p className="admin-alert success">{notice}</p>}
        {error && <p className="admin-alert error">{error}</p>}

        <div className="crm-toolbar">
          <label className="crm-search">بحث في السجلات<input value={search} onChange={(event) => setSearch(event.target.value)} placeholder="رقم الطلب، الاسم، الهاتف، البريد..." /></label>
          <span>{filteredRows.length} سجل ظاهر</span>
        </div>

        <div className="crm-workspace">
          <section className="admin-panel crm-list-panel">
            <div className="panel-title"><div><h2>{activeTab === "quotes" ? "طلبات التسعير الواردة" : activeTab === "contacts" ? "رسائل العملاء" : "مسار الفرص التجارية"}</h2><p>يتم عرض البيانات المسموح بها وفق صلاحيات الحساب.</p></div></div>

            {loading ? <div className="admin-empty">جارٍ تحميل السجلات...</div> : filteredRows.length === 0 ? (
              <div className="admin-empty">{search ? "لا توجد نتائج مطابقة للبحث." : "لا توجد سجلات في هذا القسم حالياً."}</div>
            ) : (
              <div className="crm-record-list">
                {filteredRows.map((row) => {
                  const isSelected = selected?.type === activeTab && selected.id === row.id;
                  const primary = activeTab === "quotes" ? row.requester_name : activeTab === "contacts" ? row.sender_name : row.title;
                  const secondary = activeTab === "quotes" ? row.organization_name || row.sector || row.phone
                    : activeTab === "contacts" ? row.subject : row.source;
                  const state = activeTab === "opportunities" ? row.stage : row.status;
                  const options = activeTab === "quotes" ? requestStatuses : activeTab === "contacts" ? contactStatuses : opportunityStages;
                  return (
                    <button type="button" className={"crm-record" + (isSelected ? " selected" : "")} key={row.id} onClick={() => chooseRecord(activeTab, row)}>
                      <span className="crm-record-top"><b>{row.reference_code || row.title}</b><em>{statusLabel(options, state)}</em></span>
                      <strong>{primary || "بدون اسم"}</strong>
                      <span className="crm-record-sub">{secondary || "—"}</span>
                      <small>{formatDate(row.created_at)}</small>
                    </button>
                  );
                })}
              </div>
            )}
          </section>

          <section className="admin-panel crm-detail-panel">
            {!selectedRecord ? (
              <div className="admin-empty crm-detail-empty"><strong>اختر سجلاً من القائمة</strong><span>ستظهر هنا تفاصيل الطلب وإجراءات المتابعة المتاحة لحسابك.</span></div>
            ) : (
              <>
                <div className="panel-title">
                  <div><span className="admin-kicker">{selected.type === "quotes" ? "QUOTE REQUEST" : selected.type === "contacts" ? "CONTACT MESSAGE" : "SALES OPPORTUNITY"}</span><h2>{selectedRecord.reference_code || selectedRecord.title}</h2></div>
                  <span className="crm-status-pill">{statusLabel(statusOptions, selected.type === "opportunities" ? selectedRecord.stage : selectedRecord.status)}</span>
                </div>

                <div className="crm-detail-fields">
                  <div><small>الاسم / العنوان</small><strong>{selectedRecord.requester_name || selectedRecord.sender_name || selectedRecord.title || "—"}</strong></div>
                  <div><small>المنشأة / الموضوع</small><strong>{selectedRecord.organization_name || selectedRecord.subject || selectedRecord.sector || "—"}</strong></div>
                  <div><small>الهاتف</small><strong dir="ltr">{selectedRecord.phone || selectedRecord.whatsapp || "—"}</strong></div>
                  <div><small>البريد الإلكتروني</small><strong dir="ltr">{selectedRecord.email || "—"}</strong></div>
                  <div><small>قناة الوصول</small><strong>{selectedRecord.source || "—"}</strong></div>
                  <div><small>تاريخ الإنشاء</small><strong>{formatDate(selectedRecord.created_at)}</strong></div>
                  {selected.type === "quotes" && <>
                    <div><small>الميزانية التقديرية</small><strong>{selectedRecord.estimated_budget == null ? "غير محددة" : String(selectedRecord.estimated_budget) + " " + (selectedRecord.budget_currency || "")}</strong></div>
                    <div><small>المدة المتوقعة</small><strong>{selectedRecord.expected_timeline || "—"}</strong></div>
                    <div><small>الأولوية</small><strong>{selectedRecord.priority || "—"}</strong></div>
                  </>}
                  {selected.type === "opportunities" && <>
                    <div><small>القيمة التقديرية</small><strong>{selectedRecord.estimated_amount == null ? "غير محددة" : String(selectedRecord.estimated_amount) + " " + (selectedRecord.currency_code || "")}</strong></div>
                    <div><small>احتمال الإغلاق</small><strong>{selectedRecord.probability_percent ?? 0}%</strong></div>
                    <div><small>المتابعة القادمة</small><strong>{formatDate(selectedRecord.next_follow_up_at)}</strong></div>
                  </>}
                </div>

                <div className="crm-message-body">
                  <small>{selected.type === "contacts" ? "نص الرسالة" : "تفاصيل الطلب"}</small>
                  <p>{selectedRecord.message || selectedRecord.description || "لا توجد تفاصيل إضافية."}</p>
                </div>

                {canManageSelected && (
                  <div className="crm-action-box">
                    <label>تحديث الحالة
                      <select value={statusDraft} onChange={(event) => setStatusDraft(event.target.value)}>
                        {statusOptions.map(([key, label]) => <option key={key} value={key}>{label}</option>)}
                      </select>
                    </label>
                    <button className="admin-primary" onClick={saveStatus} disabled={busy || statusDraft === (selected.type === "opportunities" ? selectedRecord.stage : selectedRecord.status)}>{busy ? "جارٍ الحفظ..." : "حفظ الحالة"}</button>
                  </div>
                )}

                {selected.type === "quotes" && permissions.contactsManage && (
                  <div className="crm-action-box crm-convert-box">
                    {opportunityRows.some((item) => item.quote_request_id === selectedRecord.id) ? (
                      <p className="crm-linked-note">هذا الطلب مرتبط بالفعل بفرصة تجارية.</p>
                    ) : (
                      <>
                        <div><strong>تحويل إلى فرصة تجارية</strong><small>إنشاء بطاقة فرصة وربطها بطلب التسعير الحالي.</small></div>
                        <button className="admin-secondary" onClick={() => createOpportunity(selectedRecord)} disabled={busy}>{busy ? "جارٍ الإنشاء..." : "إنشاء فرصة"}</button>
                      </>
                    )}
                  </div>
                )}
              </>
            )}
          </section>
        </div>
      </div>
      <footer className="admin-footer">HOLOOL TECHNOLOGY · CRM & SALES</footer>
    </main>
  );
}
