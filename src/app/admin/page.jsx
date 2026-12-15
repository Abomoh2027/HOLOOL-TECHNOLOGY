'use client';

import { useCallback, useEffect, useMemo, useState } from "react";
import { getSupabaseBrowserClient } from "../../lib/supabase";

const modules = [
  ["website", "الموقع الإلكتروني"],
  ["catalog", "كتالوج الخدمات"],
  ["crm", "إدارة العملاء"],
  ["sales", "المبيعات"],
  ["projects", "المشاريع"],
  ["support", "الدعم الفني"],
  ["finance", "المالية"],
  ["mobile", "تطبيق الجوال"]
];
const statuses = [["draft", "مسودة"], ["active", "نشط"], ["completed", "مكتمل"], ["archived", "مؤرشف"]];
const emptyRecord = { module_key: "website", title: "", description: "", status: "draft", details: "{}" };

export default function AdminPage() {
  const db = useMemo(() => getSupabaseBrowserClient(), []);
  const [session, setSession] = useState(null);
  const [ready, setReady] = useState(false);
  const [allowed, setAllowed] = useState(false);
  const [tab, setTab] = useState("records");
  const [rows, setRows] = useState([]);
  const [record, setRecord] = useState(emptyRecord);
  const [editingId, setEditingId] = useState(null);
  const [companyJson, setCompanyJson] = useState("");
  const [login, setLogin] = useState({ email: "", password: "" });
  const [notice, setNotice] = useState("");
  const [error, setError] = useState("");
  const [busy, setBusy] = useState(false);

  const loadRows = useCallback(async () => {
    if (!db) return;
    const { data, error: loadError } = await db.from("admin_demo_records").select("*").order("created_at", { ascending: false });
    if (loadError) throw loadError;
    setRows(data || []);
  }, [db]);

  const verifyAccess = useCallback(async (activeSession) => {
    if (!db || !activeSession?.user) return;
    setBusy(true);
    setError("");
    const { data, error: permissionError } = await db.rpc("current_user_has_permission", { p_permission_key: "settings.manage" });
    if (permissionError) {
      setAllowed(false);
      setError(permissionError.message);
      setBusy(false);
      return;
    }
    const permitted = data === true || data?.allowed === true;
    setAllowed(permitted);
    if (!permitted) {
      setError("لا يملك هذا الحساب صلاحية settings.manage.");
      setBusy(false);
      return;
    }
    try {
      await loadRows();
      const { data: companyRow, error: companyError } = await db.from("system_settings").select("value").eq("key", "company").maybeSingle();
      if (companyError) throw companyError;
      setCompanyJson(JSON.stringify(companyRow?.value || {}, null, 2));
    } catch (loadError) {
      setError(loadError?.message || "تعذر تحميل بيانات لوحة الإدارة.");
    } finally {
      setBusy(false);
    }
  }, [db, loadRows]);

  useEffect(() => {
    let mounted = true;
    if (!db) {
      setReady(true);
      setError("إعدادات Supabase غير مكتملة. أضف متغيرات البيئة الموضحة في ملف .env.example.");
      return () => { mounted = false; };
    }
    db.auth.getSession().then(({ data, error: sessionError }) => {
      if (!mounted) return;
      if (sessionError) setError(sessionError.message);
      const activeSession = data?.session || null;
      setSession(activeSession);
      setReady(true);
      if (activeSession) verifyAccess(activeSession);
    }).catch((sessionError) => {
      if (mounted) {
        setError(sessionError?.message || "تعذر التحقق من جلسة الدخول.");
        setReady(true);
      }
    });
    const { data: authListener } = db.auth.onAuthStateChange((_event, nextSession) => {
      if (!mounted) return;
      setSession(nextSession);
      setAllowed(false);
      if (nextSession) verifyAccess(nextSession);
      else {
        setRows([]);
        setCompanyJson("");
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
    setBusy(true); setError(""); setNotice("");
    const { data, error: signInError } = await db.auth.signInWithPassword(login);
    if (signInError) setError(signInError.message);
    else {
      setSession(data.session);
      await verifyAccess(data.session);
    }
    setBusy(false);
  }

  async function signOut() {
    if (!db) return;
    await db.auth.signOut();
    setSession(null); setAllowed(false); setRows([]);
  }

  function updateRecord(field, value) {
    setRecord((current) => ({ ...current, [field]: value }));
  }

  function editRow(row) {
    setEditingId(row.id);
    setRecord({
      module_key: row.module_key,
      title: row.title || "",
      description: row.description || "",
      status: row.status || "draft",
      details: JSON.stringify(row.details || {}, null, 2)
    });
    setTab("records");
    setNotice("");
  }

  function resetRecord() {
    setEditingId(null);
    setRecord(emptyRecord);
  }

  async function saveRecord(event) {
    event.preventDefault();
    if (!db || !session?.user || !allowed) return;
    setBusy(true); setError(""); setNotice("");
    let details;
    try { details = JSON.parse(record.details || "{}"); }
    catch { setError("صيغة JSON في حقل التفاصيل غير صحيحة."); setBusy(false); return; }
    const payload = {
      module_key: record.module_key,
      title: record.title.trim(),
      description: record.description.trim(),
      status: record.status,
      details,
      is_demo: true,
      created_by: session.user.id
    };
    const result = editingId
      ? await db.from("admin_demo_records").update(payload).eq("id", editingId)
      : await db.from("admin_demo_records").insert(payload);
    if (result.error) setError(result.error.message);
    else {
      setNotice(editingId ? "تم تحديث السجل التجريبي." : "تمت إضافة السجل التجريبي.");
      resetRecord();
      await loadRows();
    }
    setBusy(false);
  }

  async function deleteRow(id) {
    if (!db || !allowed || !window.confirm("هل تريد حذف هذا السجل التجريبي؟")) return;
    setBusy(true); setError(""); setNotice("");
    const { error: deleteError } = await db.from("admin_demo_records").delete().eq("id", id);
    if (deleteError) setError(deleteError.message);
    else { setNotice("تم حذف السجل."); await loadRows(); }
    setBusy(false);
  }

  async function saveCompany(event) {
    event.preventDefault();
    if (!db || !allowed) return;
    setBusy(true); setError(""); setNotice("");
    let value;
    try { value = JSON.parse(companyJson); }
    catch { setError("صيغة JSON لبيانات الشركة غير صحيحة."); setBusy(false); return; }
    const { error: saveError } = await db.from("system_settings").upsert(
      { key: "company", value, updated_at: new Date().toISOString() },
      { onConflict: "key" }
    );
    if (saveError) setError(saveError.message);
    else setNotice("تم حفظ بيانات الشركة.");
    setBusy(false);
  }

  if (!ready) return <main className="admin-shell"><div className="admin-loading">جارٍ التحقق من الجلسة...</div></main>;

  if (!session) {
    return (
      <main className="admin-shell">
        <div className="login-card">
          <a className="admin-back" href="/">← العودة إلى الموقع</a>
          <div className="login-brand"><span className="brand-mark">ح</span><span><strong>حُلول للتقنية</strong><small>لوحة الإدارة</small></span></div>
          <h1>تسجيل الدخول</h1>
          <p>سجّل الدخول بحساب إداري مصرح له.</p>
          <form onSubmit={signIn}>
            <label>البريد الإلكتروني<input type="email" autoComplete="username" required value={login.email} onChange={(e) => setLogin({ ...login, email: e.target.value })} /></label>
            <label>كلمة المرور<input type="password" autoComplete="current-password" required value={login.password} onChange={(e) => setLogin({ ...login, password: e.target.value })} /></label>
            <button className="admin-primary" disabled={busy}>{busy ? "جارٍ الدخول..." : "دخول آمن"}</button>
          </form>
          {error && <p className="admin-alert error">{error}</p>}
        </div>
      </main>
    );
  }

  return (
    <main className="admin-shell">
      <header className="admin-topbar">
        <a className="login-brand" href="/"><span className="brand-mark">ح</span><span><strong>حُلول للتقنية</strong><small>مركز الإدارة</small></span></a>
        <div className="admin-user"><span>{session.user.email}</span><button onClick={signOut}>تسجيل الخروج</button></div>
      </header>
      <div className="admin-container">
        <div className="admin-heading">
          <div><span className="admin-kicker">CONTROL CENTER</span><h1>لوحة الإدارة</h1><p>إدارة سجلات العرض التجريبية وبيانات هوية الشركة.</p></div>
          <div className="admin-heading-actions"><a href="/admin/operations" className="admin-view-site">مركز العمليات ↗</a><a href="/admin/crm" className="admin-view-site">العملاء والمبيعات ↗</a><a href="/" className="admin-view-site">عرض الموقع ↗</a></div>
        </div>
        {!allowed ? (
          <div className="admin-panel"><h2>لا توجد صلاحية إدارية</h2><p>يتطلب هذا القسم صلاحية <code>settings.manage</code> حتى يتم عرض البيانات أو تعديلها.</p>{error && <p className="admin-alert error">{error}</p>}</div>
        ) : (
          <>
            <div className="admin-tabs">
              <button className={tab === "records" ? "selected" : ""} onClick={() => setTab("records")}>السجلات التجريبية <span>{rows.length}</span></button>
              <button className={tab === "company" ? "selected" : ""} onClick={() => setTab("company")}>هوية الشركة</button>
            </div>
            {notice && <p className="admin-alert success">{notice}</p>}
            {error && <p className="admin-alert error">{error}</p>}
            {tab === "records" ? (
              <div className="admin-workspace">
                <section className="admin-panel">
                  <div className="panel-title"><div><h2>{editingId ? "تعديل سجل" : "إضافة سجل تجريبي"}</h2><p>هذه البيانات مخصصة للعرض والتجربة ولا تمثل معاملات فعلية.</p></div></div>
                  <form className="admin-form" onSubmit={saveRecord}>
                    <label>القسم<select value={record.module_key} onChange={(e) => updateRecord("module_key", e.target.value)}>{modules.map(([key, label]) => <option key={key} value={key}>{label}</option>)}</select></label>
                    <label>العنوان<input required value={record.title} onChange={(e) => updateRecord("title", e.target.value)} /></label>
                    <label>الوصف<textarea rows="3" value={record.description} onChange={(e) => updateRecord("description", e.target.value)} /></label>
                    <label>الحالة<select value={record.status} onChange={(e) => updateRecord("status", e.target.value)}>{statuses.map(([key, label]) => <option key={key} value={key}>{label}</option>)}</select></label>
                    <label>تفاصيل إضافية (JSON)<textarea className="json-field" rows="5" value={record.details} onChange={(e) => updateRecord("details", e.target.value)} /></label>
                    <div className="admin-form-actions"><button className="admin-primary" disabled={busy}>{busy ? "جارٍ الحفظ..." : editingId ? "حفظ التعديلات" : "إضافة السجل"}</button>{editingId && <button type="button" className="admin-secondary" onClick={resetRecord}>إلغاء التعديل</button>}</div>
                  </form>
                </section>
                <section className="admin-panel records-panel">
                  <div className="panel-title"><div><h2>السجلات الحالية</h2><p>كل السجلات في هذا الجدول موسومة بأنها تجريبية.</p></div><button className="admin-secondary" onClick={() => loadRows()}>تحديث</button></div>
                  {rows.length === 0 ? <div className="admin-empty">لا توجد سجلات بعد.</div> : (
                    <div className="record-list">
                      {rows.map((row) => (
                        <article className="record-item" key={row.id}>
                          <div className="record-item-main"><div className="record-meta"><span>{modules.find((item) => item[0] === row.module_key)?.[1] || row.module_key}</span><b>{statuses.find((item) => item[0] === row.status)?.[1] || row.status}</b><em>تجريبي</em></div><h3>{row.title}</h3><p>{row.description}</p></div>
                          <div className="record-actions"><button onClick={() => editRow(row)}>تعديل</button><button className="danger" onClick={() => deleteRow(row.id)}>حذف</button></div>
                        </article>
                      ))}
                    </div>
                  )}
                </section>
              </div>
            ) : (
              <section className="admin-panel company-editor">
                <h2>بيانات هوية الشركة</h2>
                <p>تُحفظ هذه القيم ضمن إعداد الشركة في قاعدة البيانات.</p>
                <form onSubmit={saveCompany}>
                  <label>بيانات الشركة بصيغة JSON<textarea className="json-field" rows="18" value={companyJson} onChange={(e) => setCompanyJson(e.target.value)} /></label>
                  <button className="admin-primary" disabled={busy}>{busy ? "جارٍ الحفظ..." : "حفظ بيانات الشركة"}</button>
                </form>
              </section>
            )}
          </>
        )}
      </div>
      <footer className="admin-footer">HOLOOL TECHNOLOGY · لوحة داخلية محمية بالصلاحيات</footer>
    </main>
  );
}
