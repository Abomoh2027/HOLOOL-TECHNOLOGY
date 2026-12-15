'use client';

import { useCallback, useEffect, useMemo, useState } from "react";
import { getSupabaseBrowserClient } from "../../../lib/supabase";
import "./operations.css";

const permissionKeys = ["support.read", "support.manage"];
const blankOverview = {
  tracked_configuration_items: 0,
  enabled_checks: 0,
  currently_down_checks: 0,
  currently_degraded_checks: 0,
  open_incidents: 0,
  open_major_incidents: 0,
  upcoming_maintenance_windows: 0
};

const tabs = [
  ["overview", "نظرة عامة", "◫"],
  ["checks", "مراقبة الخدمات", "⌁"],
  ["incidents", "الحوادث", "△"],
  ["assets", "الأصول التقنية", "▤"],
  ["changes", "التغييرات", "⇄"],
  ["postmortems", "مراجعة الحوادث", "✓"]
];

const assetTypes = [
  ["server", "خادم"],
  ["workstation", "محطة عمل"],
  ["network_device", "جهاز شبكي"],
  ["firewall", "جدار ناري"],
  ["router", "موجّه"],
  ["switch", "مبدّل شبكي"],
  ["database", "قاعدة بيانات"],
  ["application", "تطبيق"],
  ["cloud_service", "خدمة سحابية"],
  ["storage", "وحدة تخزين"],
  ["endpoint", "جهاز طرفي"],
  ["license", "ترخيص برمجي"],
  ["other", "أخرى"]
];

const incidentStatuses = [
  ["new", "جديد"],
  ["investigating", "قيد التحقيق"],
  ["identified", "تم تحديد السبب"],
  ["monitoring", "تحت المراقبة"],
  ["resolved", "تم الحل"],
  ["closed", "مغلق"]
];

const emptyAsset = {
  name: "", ci_type: "server", environment: "production",
  criticality: "medium", organization_id: "", manufacturer: "",
  model: "", hostname: "", location: ""
};

const emptyCheck = {
  configuration_item_id: "", check_name: "", target: "",
  severity: "high", interval_seconds: 60, timeout_seconds: 10,
  failure_threshold: 3
};

const emptyChange = {
  title: "", description: "", change_type: "normal", risk_level: "medium",
  planned_start_at: "", planned_end_at: "",
  implementation_plan: "", rollback_plan: "", impact_analysis: "", test_plan: ""
};

const emptyAction = {
  action_title: "", description: "", action_type: "corrective",
  priority: "medium", due_at: ""
};

const postmortemCategories = [
  ["software_defect", "خلل برمجي"],
  ["infrastructure", "البنية التحتية"],
  ["human_error", "خطأ بشري"],
  ["capacity", "السعة والأداء"],
  ["security", "أمني"],
  ["third_party", "طرف خارجي"],
  ["process", "إجراء تشغيلي"],
  ["unknown", "غير محدد"]
];

const actionTypes = [
  ["corrective", "تصحيحي"],
  ["preventive", "وقائي"],
  ["detective", "كاشف"],
  ["process_improvement", "تحسين إجراء"]
];

const actionStatuses = [
  ["open", "مفتوح"],
  ["in_progress", "قيد التنفيذ"],
  ["blocked", "متعثر"],
  ["completed", "مكتمل"],
  ["cancelled", "ملغى"]
];

function allowed(result) {
  return result === true || result?.allowed === true ||
    result?.data === true || result?.data?.allowed === true;
}

function formatDate(value) {
  if (!value) return "—";
  const date = new Date(value);
  if (Number.isNaN(date.getTime())) return "—";
  return date.toLocaleString("ar-YE", { dateStyle: "medium", timeStyle: "short" });
}

function formatNumber(value) {
  return new Intl.NumberFormat("ar-YE").format(Number(value || 0));
}

function label(options, value) {
  return options.find((item) => item[0] === value)?.[1] || value || "—";
}

function requiredApproverCount(change) {
  if (change?.change_type === "standard") return 0;
  return change?.risk_level === "critical" ? 2 : 1;
}

function decisionLabel(decision) {
  return decision === "approved" ? "موافق" : decision === "rejected" ? "مرفوض" : "بانتظار القرار";
}

function StatusPill({ value }) {
  const tone = {
    up: "good", active: "good", resolved: "good", completed: "good",
    down: "danger", critical: "danger", p1: "danger",
    degraded: "warn", investigating: "warn", monitoring: "warn", in_review: "warn", blocked: "warn",
    new: "info", draft: "info", planned: "info", open: "info",
    published: "good", in_progress: "warn"
  }[value] || "muted";
  const names = {
    up: "يعمل", down: "متوقف", degraded: "متدهور", unknown: "غير معروف",
    active: "نشط", new: "جديد", investigating: "قيد التحقيق",
    identified: "تم تحديد السبب", monitoring: "تحت المراقبة",
    resolved: "تم الحل", closed: "مغلق", draft: "مسودة",
    in_review: "قيد المراجعة", published: "منشور",
    submitted: "مرسل", assessment: "قيد التقييم", approved: "معتمد",
    scheduled: "مجدول", implementing: "قيد التنفيذ", completed: "مكتمل",
    in_progress: "قيد التنفيذ", open: "مفتوح", blocked: "متعثر",
    failed: "فشل", rolled_back: "تم التراجع", rejected: "مرفوض",
    cancelled: "ملغى", planned: "مجدول", maintenance: "صيانة",
    p1: "حرج جداً", p2: "مرتفع", p3: "متوسط", p4: "منخفض",
    critical: "حرج", high: "مرتفع", medium: "متوسط", low: "منخفض",
    standard: "قياسي", normal: "اعتيادي", emergency: "طارئ"
  };
  return <span className={"ops-pill " + tone}>{names[value] || value || "—"}</span>;
}

function EmptyState({ title, detail }) {
  return (
    <div className="ops-empty">
      <span className="ops-empty-icon">⌁</span>
      <strong>{title}</strong>
      <p>{detail}</p>
    </div>
  );
}

export default function OperationsPage() {
  const db = useMemo(() => getSupabaseBrowserClient(), []);
  const [session, setSession] = useState(null);
  const [ready, setReady] = useState(false);
  const [canRead, setCanRead] = useState(false);
  const [canManage, setCanManage] = useState(false);
  const [activeTab, setActiveTab] = useState("overview");
  const [overview, setOverview] = useState(blankOverview);
  const [checks, setChecks] = useState([]);
  const [incidents, setIncidents] = useState([]);
  const [assets, setAssets] = useState([]);
  const [organizations, setOrganizations] = useState([]);
  const [windows, setWindows] = useState([]);
  const [changes, setChanges] = useState([]);
  const [approvals, setApprovals] = useState([]);
  const [approvers, setApprovers] = useState([]);
  const [selectedApprovalChangeId, setSelectedApprovalChangeId] = useState(null);
  const [approvalSelection, setApprovalSelection] = useState([]);
  const [postmortems, setPostmortems] = useState([]);
  const [postmortemActions, setPostmortemActions] = useState([]);
  const [editingPostmortemId, setEditingPostmortemId] = useState(null);
  const [postmortemDraft, setPostmortemDraft] = useState({});
  const [activeActionPostmortemId, setActiveActionPostmortemId] = useState(null);
  const [actionForm, setActionForm] = useState(emptyAction);
  const [assignActionToMe, setAssignActionToMe] = useState(true);
  const [selectedIncident, setSelectedIncident] = useState(null);
  const [assetForm, setAssetForm] = useState(emptyAsset);
  const [checkForm, setCheckForm] = useState(emptyCheck);
  const [changeForm, setChangeForm] = useState(emptyChange);
  const [postmortemSummary, setPostmortemSummary] = useState("");
  const [search, setSearch] = useState("");
  const [statusFilter, setStatusFilter] = useState("all");
  const [login, setLogin] = useState({ email: "", password: "" });
  const [busy, setBusy] = useState(false);
  const [loading, setLoading] = useState(false);
  const [error, setError] = useState("");
  const [notice, setNotice] = useState("");
  const [lastUpdated, setLastUpdated] = useState(null);
  const [monitorSummary, setMonitorSummary] = useState(null);
  const [showAssetForm, setShowAssetForm] = useState(false);
  const [showCheckForm, setShowCheckForm] = useState(false);
  const [showChangeForm, setShowChangeForm] = useState(false);

  const refreshData = useCallback(async () => {
    if (!db) return;
    setLoading(true);
    setError("");

    const now = new Date().toISOString();
    const results = await Promise.all([
      db.from("v_noc_overview").select("*").maybeSingle(),
      db.from("monitoring_checks")
        .select("id,check_name,check_type,target,interval_seconds,timeout_seconds,severity,is_enabled,last_checked_at,last_status,last_latency_ms,next_check_at,consecutive_failures,failure_threshold,configuration_item_id,organization_id")
        .order("next_check_at", { ascending: true, nullsFirst: true }).limit(100),
      db.from("itsm_incidents")
        .select("id,incident_number,title,description,impact,urgency,priority,status,is_major,origin,detected_at,acknowledged_at,resolved_at,closed_at,assigned_to,configuration_item_id,monitoring_check_id")
        .order("detected_at", { ascending: false }).limit(100),
      db.from("cmdb_configuration_items")
        .select("id,ci_number,name,description,ci_type,lifecycle_status,environment,criticality,manufacturer,model,hostname,location,organization_id,updated_at")
        .order("updated_at", { ascending: false }).limit(150),
      db.from("maintenance_windows")
        .select("id,title,impact,status,starts_at,ends_at,configuration_item_id")
        .gte("ends_at", now).order("starts_at", { ascending: true }).limit(30),
      db.from("itsm_changes")
        .select("id,change_number,title,description,change_type,risk_level,status,planned_start_at,planned_end_at,requested_by,created_at,implementation_plan,rollback_plan")
        .order("created_at", { ascending: false }).limit(100),
      db.from("itsm_incident_postmortems")
        .select("id,incident_id,status,executive_summary,customer_impact,technical_impact,detection_method,root_cause_category,root_cause,contributing_factors,what_went_well,what_went_poorly,timeline,reviewed_by,reviewed_at,published_at,created_at,updated_at")
        .order("created_at", { ascending: false }).limit(100),
      db.from("itsm_postmortem_actions")
        .select("id,postmortem_id,action_title,description,action_type,priority,status,assigned_to,due_at,completed_at,created_at,updated_at")
        .order("created_at", { ascending: true }).limit(300),
      db.from("customer_organizations")
        .select("id,display_name").order("display_name", { ascending: true }).limit(150),
      db.from("itsm_change_approvals")
        .select("id,change_id,approver_user_id,decision,comments,decided_at,created_at")
        .order("created_at", { ascending: true }).limit(500),
      db.rpc("list_support_approvers")
    ]);

    const [overviewResult, checksResult, incidentsResult, assetsResult,
      windowsResult, changesResult, postmortemsResult, actionsResult, organizationsResult,
      approvalsResult, approversResult] = results;
    const coreErrors = [
      overviewResult.error, checksResult.error, incidentsResult.error,
      assetsResult.error, changesResult.error, postmortemsResult.error, actionsResult.error
    ].filter(Boolean).map((item) => item.message);

    setOverview(overviewResult.data || blankOverview);
    setChecks(checksResult.data || []);
    setIncidents(incidentsResult.data || []);
    setAssets(assetsResult.data || []);
    setWindows(windowsResult.data || []);
    setChanges(changesResult.data || []);
    setPostmortems(postmortemsResult.data || []);
    setPostmortemActions(actionsResult.data || []);
    setOrganizations(organizationsResult.data || []);
    setApprovals(approvalsResult.data || []);
    setApprovers(approversResult.error ? [] : (approversResult.data || []));
    if (approvalsResult.error) coreErrors.push(approvalsResult.error.message);
    if (coreErrors.length) setError(coreErrors.join(" · "));
    setLastUpdated(new Date());
    setLoading(false);
  }, [db]);

  const verifyAccess = useCallback(async (activeSession) => {
    if (!db || !activeSession?.user) {
      setCanRead(false);
      setCanManage(false);
      setReady(true);
      return;
    }

    setBusy(true);
    setError("");
    const checksResult = await Promise.all(
      permissionKeys.map((key) => db.rpc("current_user_has_permission", { p_permission_key: key }))
    );

    const permissionError = checksResult.find((result) => result.error)?.error;
    if (permissionError) {
      setCanRead(false);
      setCanManage(false);
      setError(permissionError.message || "تعذر التحقق من الصلاحيات.");
      setBusy(false);
      setReady(true);
      return;
    }

    const read = allowed(checksResult[0].data);
    const manage = allowed(checksResult[1].data);
    setCanRead(read || manage);
    setCanManage(manage);

    if (!(read || manage)) {
      setError("يتطلب الوصول إلى مركز العمليات صلاحية support.read أو support.manage.");
      setBusy(false);
      setReady(true);
      return;
    }

    await refreshData();
    setBusy(false);
    setReady(true);
  }, [db, refreshData]);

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
      setCanRead(false);
      setCanManage(false);
      if (nextSession) {
        setReady(false);
        verifyAccess(nextSession);
      } else {
        setChecks([]);
        setIncidents([]);
        setAssets([]);
        setReady(true);
      }
    });

    return () => {
      mounted = false;
      authListener?.subscription?.unsubscribe();
    };
  }, [db, verifyAccess]);

  useEffect(() => {
    if (!db || !session?.user?.id || !canRead) return undefined;
    const channel = db.channel("operations-live-" + session.user.id)
      .on("postgres_changes", { event: "*", schema: "public", table: "monitoring_checks" }, refreshData)
      .on("postgres_changes", { event: "*", schema: "public", table: "monitoring_events" }, refreshData)
      .on("postgres_changes", { event: "*", schema: "public", table: "itsm_incidents" }, refreshData)
      .on("postgres_changes", { event: "*", schema: "public", table: "itsm_change_approvals" }, refreshData)
      .on("postgres_changes", { event: "*", schema: "public", table: "itsm_incident_postmortems" }, refreshData)
      .on("postgres_changes", { event: "*", schema: "public", table: "itsm_postmortem_actions" }, refreshData)
      .on("postgres_changes", { event: "*", schema: "public", table: "maintenance_windows" }, refreshData)
      .subscribe();
    return () => { db.removeChannel(channel); };
  }, [db, session?.user?.id, canRead, refreshData]);

  async function runMonitorCycle() {
    if (!db || !canManage || busy) return;
    setBusy(true);
    setError("");
    setNotice("");
    setMonitorSummary(null);
    const { data, error: invokeError } = await db.functions.invoke("noc-monitor", { body: { limit: 3 } });
    if (invokeError) {
      setError(invokeError.message || "تعذر تشغيل دورة المراقبة.");
    } else {
      setMonitorSummary(data || null);
      notifySuccess(
        "اكتملت دورة الفحص: " + formatNumber(data?.checked) +
        " فحص، " + formatNumber(data?.succeeded) + " ناجح، " +
        formatNumber(data?.failed) + " متعثر، " +
        formatNumber(data?.blocked) + " محظور لأسباب أمنية."
      );
      await refreshData();
    }
    setBusy(false);
  }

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
    setCanRead(false);
    setCanManage(false);
    setChecks([]);
    setIncidents([]);
    setAssets([]);
    setOverview(blankOverview);
  }

  function notifySuccess(message) {
    setNotice(message);
    setError("");
  }

  async function createAsset(event) {
    event.preventDefault();
    if (!db || !canManage || !session?.user) return;
    setBusy(true);
    setNotice("");
    setError("");

    const payload = {
      name: assetForm.name.trim(),
      ci_type: assetForm.ci_type,
      environment: assetForm.environment,
      criticality: assetForm.criticality,
      organization_id: assetForm.organization_id || null,
      manufacturer: assetForm.manufacturer.trim() || null,
      model: assetForm.model.trim() || null,
      hostname: assetForm.hostname.trim() || null,
      location: assetForm.location.trim() || null,
      lifecycle_status: "active",
      created_by: session.user.id
    };

    const { error: insertError } = await db.from("cmdb_configuration_items").insert(payload);
    if (insertError) setError(insertError.message);
    else {
      setAssetForm(emptyAsset);
      setShowAssetForm(false);
      notifySuccess("تم تسجيل الأصل التقني في سجل CMDB.");
      await refreshData();
    }
    setBusy(false);
  }

  async function createCheck(event) {
    event.preventDefault();
    if (!db || !canManage || !session?.user) return;
    const asset = assets.find((item) => item.id === checkForm.configuration_item_id);
    if (!asset) {
      setError("اختر أصلاً تقنياً صالحاً قبل إنشاء فحص المراقبة.");
      return;
    }
    if (!asset.organization_id) {
      setError("لا يمكن مراقبة أصل غير مرتبط بمؤسسة. اربط الأصل بمؤسسة عميلة في سجل CMDB أولاً.");
      return;
    }

    let parsedTarget;
    try {
      parsedTarget = new URL(checkForm.target.trim());
      if (!["http:", "https:"].includes(parsedTarget.protocol)) throw new Error("protocol");
    } catch {
      setError("عنوان فحص HTTP يجب أن يبدأ بـ https:// أو http://.");
      return;
    }

    setBusy(true);
    setNotice("");
    setError("");
    const { error: insertError } = await db.from("monitoring_checks").insert({
      organization_id: asset.organization_id,
      configuration_item_id: asset.id,
      check_name: checkForm.check_name.trim(),
      check_type: "http",
      target: parsedTarget.toString(),
      severity: checkForm.severity,
      interval_seconds: Number(checkForm.interval_seconds),
      timeout_seconds: Number(checkForm.timeout_seconds),
      failure_threshold: Number(checkForm.failure_threshold),
      is_enabled: true,
      last_status: "unknown",
      next_check_at: new Date().toISOString(),
      created_by: session.user.id,
      check_config: {}
    });

    if (insertError) setError(insertError.message);
    else {
      setCheckForm(emptyCheck);
      setShowCheckForm(false);
      notifySuccess("تم إنشاء فحص الخدمة. سيظهر آخر قياس بعد تشغيل عامل المراقبة.");
      await refreshData();
    }
    setBusy(false);
  }

  async function setIncidentStatus(incident, nextStatus) {
    if (!db || !canManage || !incident) return;
    setBusy(true);
    setError("");
    setNotice("");
    const now = new Date().toISOString();
    const patch = { status: nextStatus };
    if (nextStatus === "resolved") {
      patch.resolved_at = incident.resolved_at || now;
      patch.closed_at = null;
    } else if (nextStatus === "closed") {
      patch.resolved_at = incident.resolved_at || now;
      patch.closed_at = now;
    } else {
      patch.resolved_at = null;
      patch.closed_at = null;
    }
    const { error: updateError } = await db.from("itsm_incidents")
      .update(patch).eq("id", incident.id);
    if (updateError) setError(updateError.message);
    else {
      notifySuccess("تم تحديث حالة الحادث.");
      setSelectedIncident(null);
      await refreshData();
    }
    setBusy(false);
  }

  async function createPostmortem(event, incident) {
    event.preventDefault();
    if (!db || !canManage || !session?.user || !incident) return;
    if (postmortemSummary.trim().length < 10) {
      setError("اكتب ملخصاً لا يقل عن 10 أحرف.");
      return;
    }
    setBusy(true);
    setError("");
    setNotice("");
    const { error: insertError } = await db.from("itsm_incident_postmortems").insert({
      incident_id: incident.id,
      status: "draft",
      executive_summary: postmortemSummary.trim(),
      created_by: session.user.id
    });
    if (insertError) setError(insertError.message);
    else {
      setPostmortemSummary("");
      notifySuccess("تم إنشاء مسودة مراجعة ما بعد الحادث.");
      await refreshData();
    }
    setBusy(false);
  }

  function openPostmortemEditor(item) {
    setEditingPostmortemId(item.id);
    setPostmortemDraft({
      executive_summary: item.executive_summary || "",
      customer_impact: item.customer_impact || "",
      technical_impact: item.technical_impact || "",
      detection_method: item.detection_method || "",
      root_cause_category: item.root_cause_category || "",
      root_cause: item.root_cause || "",
      contributing_factors: item.contributing_factors || "",
      what_went_well: item.what_went_well || "",
      what_went_poorly: item.what_went_poorly || ""
    });
    setError("");
    setNotice("");
  }

  async function savePostmortem(event, item) {
    event.preventDefault();
    if (!db || !canManage || !session?.user || !item || item.status === "published") return;
    if (postmortemDraft.executive_summary?.trim().length < 10) {
      setError("يجب ألا يقل الملخص التنفيذي عن 10 أحرف.");
      return;
    }

    setBusy(true);
    setError("");
    setNotice("");
    const { data, error: saveError } = await db.from("itsm_incident_postmortems")
      .update({
        executive_summary: postmortemDraft.executive_summary.trim(),
        customer_impact: postmortemDraft.customer_impact.trim() || null,
        technical_impact: postmortemDraft.technical_impact.trim() || null,
        detection_method: postmortemDraft.detection_method.trim() || null,
        root_cause_category: postmortemDraft.root_cause_category || null,
        root_cause: postmortemDraft.root_cause.trim() || null,
        contributing_factors: postmortemDraft.contributing_factors.trim() || null,
        what_went_well: postmortemDraft.what_went_well.trim() || null,
        what_went_poorly: postmortemDraft.what_went_poorly.trim() || null,
        updated_by: session.user.id
      })
      .eq("id", item.id)
      .neq("status", "published")
      .select("id")
      .maybeSingle();

    if (saveError || !data) {
      setError(saveError?.message || "لم يتم حفظ المراجعة؛ قد تكون نُشرت أو تغيرت حالتها.");
    } else {
      setEditingPostmortemId(null);
      notifySuccess("تم حفظ تفاصيل مراجعة ما بعد الحادث.");
      await refreshData();
    }
    setBusy(false);
  }

  async function transitionPostmortem(item) {
    if (!db || !canManage || !session?.user || !item) return;
    const nextStatus = {
      draft: "in_review",
      in_review: "approved",
      approved: "published"
    }[item.status];
    if (!nextStatus) return;

    setBusy(true);
    setError("");
    setNotice("");
    const patch = { status: nextStatus, updated_by: session.user.id };
    if (nextStatus === "approved") {
      patch.reviewed_by = session.user.id;
      patch.reviewed_at = new Date().toISOString();
    }
    if (nextStatus === "published") patch.published_at = new Date().toISOString();

    const { data, error: transitionError } = await db.from("itsm_incident_postmortems")
      .update(patch)
      .eq("id", item.id)
      .eq("status", item.status)
      .select("id")
      .maybeSingle();

    if (transitionError || !data) {
      setError(transitionError?.message || "تعذر تغيير حالة المراجعة؛ تحقق من حالتها الحالية.");
    } else {
      const labels = { in_review: "أُرسلت للمراجعة", approved: "تم اعتماد المراجعة", published: "تم نشر المراجعة" };
      notifySuccess(labels[nextStatus] + ".");
      await refreshData();
    }
    setBusy(false);
  }

  async function createPostmortemAction(event, item) {
    event.preventDefault();
    if (!db || !canManage || !session?.user || !item || item.status === "published") return;
    if (actionForm.action_title.trim().length < 5) {
      setError("عنوان الإجراء يجب ألا يقل عن 5 أحرف.");
      return;
    }

    setBusy(true);
    setError("");
    setNotice("");
    const { error: insertError } = await db.from("itsm_postmortem_actions").insert({
      postmortem_id: item.id,
      action_title: actionForm.action_title.trim(),
      description: actionForm.description.trim() || null,
      action_type: actionForm.action_type,
      priority: actionForm.priority,
      status: "open",
      assigned_to: assignActionToMe ? session.user.id : null,
      due_at: actionForm.due_at ? new Date(actionForm.due_at).toISOString() : null,
      created_by: session.user.id
    });

    if (insertError) {
      setError(insertError.message);
    } else {
      setActionForm(emptyAction);
      setActiveActionPostmortemId(null);
      notifySuccess("تم تسجيل الإجراء ضمن خطة المعالجة.");
      await refreshData();
    }
    setBusy(false);
  }

  async function updatePostmortemAction(action, nextStatus) {
    if (!db || !canManage || !session?.user || !action ||
        !actionStatuses.some(([key]) => key === nextStatus)) return;

    setBusy(true);
    setError("");
    setNotice("");
    const { data, error: updateError } = await db.from("itsm_postmortem_actions")
      .update({
        status: nextStatus,
        completed_at: nextStatus === "completed" ? new Date().toISOString() : null,
        updated_by: session.user.id
      })
      .eq("id", action.id)
      .select("id")
      .maybeSingle();

    if (updateError || !data) {
      setError(updateError?.message || "تعذر تحديث حالة الإجراء.");
    } else {
      notifySuccess("تم تحديث حالة الإجراء.");
      await refreshData();
    }
    setBusy(false);
  }

  async function createChange(event) {
    event.preventDefault();
    if (!db || !canManage || !session?.user) return;
    if (!changeForm.title.trim() || !changeForm.description.trim() ||
        !changeForm.implementation_plan.trim() || !changeForm.rollback_plan.trim()) {
      setError("أكمل عنوان التغيير ووصفه وخطة التنفيذ والتراجع.");
      return;
    }

    setBusy(true);
    setError("");
    setNotice("");
    const { error: insertError } = await db.from("itsm_changes").insert({
      title: changeForm.title.trim(),
      description: changeForm.description.trim(),
      change_type: changeForm.change_type,
      risk_level: changeForm.risk_level,
      status: "draft",
      planned_start_at: changeForm.planned_start_at ? new Date(changeForm.planned_start_at).toISOString() : null,
      planned_end_at: changeForm.planned_end_at ? new Date(changeForm.planned_end_at).toISOString() : null,
      implementation_plan: changeForm.implementation_plan.trim(),
      rollback_plan: changeForm.rollback_plan.trim(),
      impact_analysis: changeForm.impact_analysis.trim() || null,
      test_plan: changeForm.test_plan.trim() || null,
      requested_by: session.user.id
    });
    if (insertError) setError(insertError.message);
    else {
      setChangeForm(emptyChange);
      setShowChangeForm(false);
      notifySuccess("تم حفظ طلب التغيير كمسودة.");
      await refreshData();
    }
    setBusy(false);
  }

  async function submitChange(change) {
    if (!db || !canManage || !change || change.status !== "draft") return;
    const required = requiredApproverCount(change);
    if (approvalSelection.length !== required) {
      setError("اختر " + formatNumber(required) + " من الموافقين قبل إرسال طلب التغيير.");
      return;
    }

    setBusy(true);
    setError("");
    setNotice("");
    const { data, error: submitError } = await db.rpc("submit_itsm_change_for_approval", {
      p_change_id: change.id,
      p_approver_ids: approvalSelection
    });
    if (submitError) {
      setError(submitError.message || "تعذر إرسال طلب التغيير.");
    } else {
      setSelectedApprovalChangeId(null);
      setApprovalSelection([]);
      notifySuccess(
        required === 0
          ? "تم إرسال التغيير القياسي إلى التقييم؛ لا يحتاج موافقة منفصلة."
          : "تم إرسال طلب التغيير إلى مرحلة التقييم وتعيين " + formatNumber(data?.assigned_approvals) + " موافق."
      );
      await refreshData();
    }
    setBusy(false);
  }

  async function decideChange(approval, decision) {
    if (!db || !canManage || !session?.user ||
        approval.approver_user_id !== session.user.id || approval.decision !== "pending" ||
        !["approved", "rejected"].includes(decision)) return;

    setBusy(true);
    setError("");
    setNotice("");
    const { data, error: decisionError } = await db.rpc("decide_itsm_change_approval", {
      p_approval_id: approval.id,
      p_decision: decision,
      p_comments: null
    });

    if (decisionError) {
      setError(decisionError.message || "تعذر تسجيل قرار الموافقة.");
    } else {
      notifySuccess(
        decision === "approved"
          ? (data?.status === "approved"
            ? "اكتملت الموافقات وتم اعتماد طلب التغيير."
            : "تم تسجيل موافقتك، وما زال الطلب بانتظار بقية الموافقين.")
          : "تم رفض طلب التغيير."
      );
    }
    await refreshData();
    setBusy(false);
  }

  async function approveStandardChange(change) {
    if (!db || !canManage || !change || change.change_type !== "standard" ||
        change.status !== "assessment") return;
    setBusy(true);
    setError("");
    setNotice("");
    const { data, error: updateError } = await db.from("itsm_changes")
      .update({ status: "approved" })
      .eq("id", change.id)
      .eq("change_type", "standard")
      .eq("status", "assessment")
      .select("id")
      .maybeSingle();

    if (updateError || !data) {
      setError(updateError?.message || "تعذر اعتماد التغيير القياسي؛ تحقق من حالته الحالية.");
    } else {
      notifySuccess("تم اعتماد التغيير القياسي.");
    }
    await refreshData();
    setBusy(false);
  }

  const filteredChecks = useMemo(() => {
    const term = search.trim().toLocaleLowerCase();
    return checks.filter((item) => {
      const matchSearch = !term || [item.check_name, item.target, item.check_type]
        .some((value) => String(value || "").toLocaleLowerCase().includes(term));
      const matchStatus = statusFilter === "all" || item.last_status === statusFilter;
      return matchSearch && matchStatus;
    });
  }, [checks, search, statusFilter]);

  const filteredIncidents = useMemo(() => {
    const term = search.trim().toLocaleLowerCase();
    return incidents.filter((item) => {
      const matchSearch = !term || [item.incident_number, item.title, item.description, item.priority, item.origin]
        .some((value) => String(value || "").toLocaleLowerCase().includes(term));
      const matchStatus = statusFilter === "all" || item.status === statusFilter;
      return matchSearch && matchStatus;
    });
  }, [incidents, search, statusFilter]);

  const openIncidentCount = incidents.filter((item) => !["resolved", "closed"].includes(item.status)).length;
  const downCheckCount = checks.filter((item) => item.last_status === "down").length;
  const degradedCheckCount = checks.filter((item) => item.last_status === "degraded").length;

  function switchTab(nextTab) {
    setActiveTab(nextTab);
    setSearch("");
    setStatusFilter("all");
    setNotice("");
    setError("");
    setSelectedIncident(null);
  }

  if (!ready) {
    return <main className="admin-shell"><div className="admin-loading">جارٍ التحقق من الجلسة والصلاحيات...</div></main>;
  }

  if (!session) {
    return (
      <main className="admin-shell ops-shell">
        <div className="login-card">
          <a className="admin-back" href="/">← العودة إلى الموقع</a>
          <div className="login-brand"><span className="brand-mark">ح</span><span><strong>حُلول للتقنية</strong><small>مركز العمليات التقنية</small></span></div>
          <h1>تسجيل الدخول</h1>
          <p>استخدم حساب الشركة المصرح له بالدعم الفني.</p>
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

  if (!canRead) {
    return (
      <main className="admin-shell ops-shell">
        <header className="admin-topbar">
          <a className="login-brand" href="/"><span className="brand-mark">ح</span><span><strong>حُلول للتقنية</strong><small>مركز الإدارة</small></span></a>
          <div className="admin-user"><a href="/admin">إعدادات الإدارة</a><button onClick={signOut}>تسجيل الخروج</button></div>
        </header>
        <div className="admin-container"><div className="admin-panel">
          <h2>لا توجد صلاحية للوصول</h2>
          <p>{error || "تحتاج إلى support.read أو support.manage لفتح مركز العمليات."}</p>
          <a className="admin-view-site" href="/admin">العودة إلى لوحة الإدارة</a>
        </div></div>
      </main>
    );
  }

  return (
    <main className="admin-shell ops-shell">
      <header className="admin-topbar">
        <a className="login-brand" href="/"><span className="brand-mark">ح</span><span><strong>حُلول للتقنية</strong><small>مركز العمليات التقنية</small></span></a>
        <div className="admin-user"><span>{session.user.email}</span><a href="/admin">لوحة الإدارة</a><a href="/admin/crm">العملاء والمبيعات</a><button onClick={signOut}>تسجيل الخروج</button></div>
      </header>

      <div className="admin-container ops-container">
        <div className="admin-heading ops-heading">
          <div><span className="admin-kicker">IT SERVICE OPERATIONS</span><h1>مركز العمليات التقنية</h1><p>مراقبة الخدمات وإدارة الحوادث والأصول والتغييرات التقنية من مكان واحد.</p></div>
          <div className="ops-heading-actions">
            <span className="ops-live"><i /> مراقبة مجدولة كل دقيقة</span>
            {canManage && <button className="admin-primary" onClick={runMonitorCycle} disabled={busy}>{busy ? "جارٍ الفحص..." : "▶ تشغيل دورة الفحص"}</button>}
            <button className="admin-secondary" onClick={() => refreshData()} disabled={loading}>{loading ? "جارٍ التحديث..." : "↻ تحديث البيانات"}</button>
          </div>
        </div>

        {notice && <p className="admin-alert success">{notice}</p>}
        {error && <p className="admin-alert error">{error}</p>}
        {monitorSummary && <div className="ops-run-summary"><strong>نتائج آخر دورة فحص</strong><span>{formatNumber(monitorSummary.checked)} فحص</span><span>{formatNumber(monitorSummary.succeeded)} ناجح</span><span>{formatNumber(monitorSummary.failed)} متعثر</span><span>{formatNumber(monitorSummary.blocked)} محظور أمنياً</span></div>}

        <div className="ops-tabbar" role="tablist" aria-label="أقسام مركز العمليات">
          {tabs.map(([key, title, icon]) => (
            <button key={key} role="tab" aria-selected={activeTab === key}
              className={activeTab === key ? "active" : ""} onClick={() => switchTab(key)}>
              <span>{icon}</span>{title}
              {key === "incidents" && openIncidentCount > 0 && <b>{formatNumber(openIncidentCount)}</b>}
            </button>
          ))}
        </div>

        {activeTab === "overview" && (
          <>
            <div className="ops-stat-grid">
              <article className="ops-stat"><span>الأصول المسجلة</span><strong>{formatNumber(overview.tracked_configuration_items ?? assets.length)}</strong><small>مكوّنات البنية التحتية</small><i className="ops-stat-icon">▤</i></article>
              <article className="ops-stat"><span>فحوصات المراقبة</span><strong>{formatNumber(overview.enabled_checks ?? checks.length)}</strong><small>فحوصات مفعّلة</small><i className="ops-stat-icon">⌁</i></article>
              <article className="ops-stat danger"><span>خدمات متوقفة</span><strong>{formatNumber(overview.currently_down_checks ?? downCheckCount)}</strong><small>تحتاج إلى متابعة فورية</small><i className="ops-stat-icon">!</i></article>
              <article className="ops-stat warning"><span>حوادث مفتوحة</span><strong>{formatNumber(overview.open_incidents ?? openIncidentCount)}</strong><small>{formatNumber(overview.open_major_incidents)} حوادث كبرى</small><i className="ops-stat-icon">△</i></article>
            </div>

            <div className="ops-overview-grid">
              <section className="admin-panel">
                <div className="panel-title"><div><h2>صحة الخدمات</h2><p>آخر حالة مسجلة لكل فحص مراقبة.</p></div><button className="ops-text-button" onClick={() => switchTab("checks")}>عرض الكل ←</button></div>
                {checks.length === 0 ? <EmptyState title="لا توجد فحوصات مراقبة" detail="سجّل أصلاً تقنياً ثم أضف فحص HTTP لبدء تجهيز المراقبة." /> : (
                  <div className="ops-compact-list">
                    {checks.slice(0, 6).map((item) => (
                      <div className="ops-compact-row" key={item.id}>
                        <span className={"ops-status-dot " + (item.last_status || "unknown")} />
                        <div className="ops-compact-main"><strong>{item.check_name}</strong><small>{item.target}</small></div>
                        <StatusPill value={item.last_status || "unknown"} />
                        <small className="ops-latency">{item.last_latency_ms == null ? "—" : formatNumber(item.last_latency_ms) + " ms"}</small>
                      </div>
                    ))}
                  </div>
                )}
              </section>

              <section className="admin-panel">
                <div className="panel-title"><div><h2>أحدث الحوادث</h2><p>الحوادث المسجلة في نظام ITSM.</p></div><button className="ops-text-button" onClick={() => switchTab("incidents")}>إدارة الحوادث ←</button></div>
                {incidents.length === 0 ? <EmptyState title="لا توجد حوادث مسجلة" detail="عند تسجيل حادث أو ربط نظام المراقبة ستظهر الأحداث هنا." /> : (
                  <div className="ops-compact-list">
                    {incidents.slice(0, 6).map((incident) => (
                      <button className="ops-incident-row" key={incident.id} onClick={() => { setSelectedIncident(incident); setActiveTab("incidents"); }}>
                        <span className="ops-incident-number">{incident.incident_number}</span>
                        <strong>{incident.title}</strong>
                        <StatusPill value={incident.priority} />
                        <small>{formatDate(incident.detected_at)}</small>
                      </button>
                    ))}
                  </div>
                )}
              </section>
            </div>

            <div className="ops-bottom-grid">
              <section className="admin-panel">
                <div className="panel-title"><div><h2>نوافذ الصيانة القادمة</h2><p>مواعيد الصيانة التي قد تؤثر على توفر الخدمات.</p></div></div>
                {windows.length === 0 ? <EmptyState title="لا توجد صيانة مجدولة" detail="أضف نافذة صيانة لإعلام الفرق والعملاء بالتوقف المخطط." /> : (
                  <div className="ops-window-list">
                    {windows.slice(0, 5).map((item) => (
                      <div className="ops-window-row" key={item.id}>
                        <div><strong>{item.title}</strong><small>{formatDate(item.starts_at)} — {formatDate(item.ends_at)}</small></div>
                        <StatusPill value={item.status} />
                      </div>
                    ))}
                  </div>
                )}
              </section>
              <section className="admin-panel ops-health-panel">
                <div className="panel-title"><div><h2>مؤشرات التشغيل</h2><p>ملخص آخر قراءة متاحة.</p></div></div>
                <div className="ops-health-line"><span>الخدمات المتدهورة</span><strong>{formatNumber(overview.currently_degraded_checks ?? degradedCheckCount)}</strong></div>
                <div className="ops-health-line"><span>نوافذ الصيانة خلال 7 أيام</span><strong>{formatNumber(overview.upcoming_maintenance_windows)}</strong></div>
                <div className="ops-health-line"><span>آخر تحديث</span><strong>{lastUpdated ? formatDate(lastUpdated) : "—"}</strong></div>
                <p className="ops-footnote">ينفذ عامل المراقبة الفحوصات المستحقة تلقائياً كل دقيقة، بحد أقصى 3 فحوصات في الدورة، مع إمكانية التشغيل اليدوي من حساب مخوّل.</p>
              </section>
            </div>
          </>
        )}

        {activeTab === "checks" && (
          <>
            <div className="ops-section-heading">
              <div><h2>مراقبة الخدمات</h2><p>إدارة فحوصات التوفر وزمن الاستجابة للخدمات المسجلة.</p></div>
              {canManage && <button className="admin-primary" onClick={() => setShowCheckForm(!showCheckForm)}>＋ إضافة فحص مراقبة</button>}
            </div>

            {showCheckForm && canManage && (
              <section className="admin-panel ops-form-panel">
                <div className="panel-title"><div><h2>إعداد فحص HTTP جديد</h2><p>تُتاح المراقبة للأصول المرتبطة بمؤسسة لضمان حفظ نتائج الفحص ضمن نطاقها الصحيح. تُفحص الوجهات العامة فقط.</p></div><button className="ops-close" onClick={() => setShowCheckForm(false)}>×</button></div>
                {assets.length === 0 ? <EmptyState title="لا توجد أصول تقنية" detail="سجّل خادماً أو تطبيقاً في قسم الأصول التقنية أولاً." /> : assets.every((asset) => !asset.organization_id) ? <EmptyState title="لا توجد أصول مرتبطة بمؤسسة" detail="اربط أصلاً تقنياً بمؤسسة عميلة من قسم الأصول أولاً، ثم أضف فحص المراقبة." /> : (
                  <form className="ops-form-grid" onSubmit={createCheck}>
                    <label>الأصل التقني<select required value={checkForm.configuration_item_id} onChange={(event) => setCheckForm({ ...checkForm, configuration_item_id: event.target.value })}><option value="">اختر الأصل</option>{assets.filter((asset) => asset.organization_id).map((asset) => <option key={asset.id} value={asset.id}>{asset.ci_number} — {asset.name}</option>)}</select></label>
                    <label>اسم الفحص<input required maxLength="160" value={checkForm.check_name} onChange={(event) => setCheckForm({ ...checkForm, check_name: event.target.value })} placeholder="مثال: الصفحة الرئيسية" /></label>
                    <label className="wide">عنوان الخدمة<input required type="url" value={checkForm.target} onChange={(event) => setCheckForm({ ...checkForm, target: event.target.value })} placeholder="https://example.com/health" dir="ltr" /></label>
                    <label>درجة الخطورة<select value={checkForm.severity} onChange={(event) => setCheckForm({ ...checkForm, severity: event.target.value })}><option value="critical">حرج</option><option value="high">مرتفع</option><option value="medium">متوسط</option><option value="low">منخفض</option></select></label>
                    <label>الفاصل بين الفحوصات (60–86400 ثانية)<input type="number" min="60" max="86400" required value={checkForm.interval_seconds} onChange={(event) => setCheckForm({ ...checkForm, interval_seconds: event.target.value })} /></label>
                    <label>مهلة الاستجابة (ثانية)<input type="number" min="1" max="300" required value={checkForm.timeout_seconds} onChange={(event) => setCheckForm({ ...checkForm, timeout_seconds: event.target.value })} /></label>
                    <label>عدد الإخفاقات قبل فتح حادث<input type="number" min="1" max="20" required value={checkForm.failure_threshold} onChange={(event) => setCheckForm({ ...checkForm, failure_threshold: event.target.value })} /></label>
                    <div className="ops-form-actions wide"><button className="admin-primary" disabled={busy}>{busy ? "جارٍ الحفظ..." : "حفظ فحص المراقبة"}</button><button type="button" className="admin-secondary" onClick={() => setShowCheckForm(false)}>إلغاء</button></div>
                  </form>
                )}
              </section>
            )}

            <section className="admin-panel">
              <div className="ops-toolbar">
                <label>بحث<input value={search} onChange={(event) => setSearch(event.target.value)} placeholder="اسم الفحص أو عنوان الخدمة..." /></label>
                <label>الحالة<select value={statusFilter} onChange={(event) => setStatusFilter(event.target.value)}><option value="all">كل الحالات</option><option value="up">يعمل</option><option value="down">متوقف</option><option value="degraded">متدهور</option><option value="unknown">غير معروف</option></select></label>
                <span>{formatNumber(filteredChecks.length)} فحص</span>
              </div>
              {filteredChecks.length === 0 ? <EmptyState title="لا توجد فحوصات مطابقة" detail="أنشئ أول فحص HTTP أو غيّر مرشحات البحث." /> : (
                <div className="ops-table-wrap"><table className="ops-table">
                  <thead><tr><th>الفحص</th><th>العنوان</th><th>الحالة</th><th>الاستجابة</th><th>الإخفاقات</th><th>آخر قياس</th><th>التكرار</th></tr></thead>
                  <tbody>{filteredChecks.map((item) => (
                    <tr key={item.id}>
                      <td><strong>{item.check_name}</strong><small>{item.check_type.toUpperCase()}</small></td>
                      <td dir="ltr" className="ops-url">{item.target}</td>
                      <td><StatusPill value={item.last_status || "unknown"} /></td>
                      <td>{item.last_latency_ms == null ? "—" : formatNumber(item.last_latency_ms) + " ms"}</td>
                      <td>{formatNumber(item.consecutive_failures)} / {formatNumber(item.failure_threshold)}</td>
                      <td>{formatDate(item.last_checked_at)}</td>
                      <td>{formatNumber(item.interval_seconds)} ث</td>
                    </tr>
                  ))}</tbody>
                </table></div>
              )}
            </section>
          </>
        )}

        {activeTab === "incidents" && (
          <>
            <div className="ops-section-heading"><div><h2>إدارة الحوادث</h2><p>تتبع الأعطال وتأثيرها ومراحل معالجتها.</p></div><span className="ops-count-label">{formatNumber(openIncidentCount)} حادث مفتوح</span></div>
            <section className="admin-panel">
              <div className="ops-toolbar">
                <label>بحث<input value={search} onChange={(event) => setSearch(event.target.value)} placeholder="رقم الحادث أو العنوان..." /></label>
                <label>الحالة<select value={statusFilter} onChange={(event) => setStatusFilter(event.target.value)}><option value="all">كل الحالات</option>{incidentStatuses.map(([key, name]) => <option key={key} value={key}>{name}</option>)}</select></label>
                <span>{formatNumber(filteredIncidents.length)} حادث</span>
              </div>
              {filteredIncidents.length === 0 ? <EmptyState title="لا توجد حوادث" detail="ستظهر الحوادث المسجلة أو المنشأة تلقائياً من نظام المراقبة هنا." /> : (
                <div className="ops-incident-grid">
                  {filteredIncidents.map((incident) => (
                    <article className={"ops-incident-card " + (incident.is_major ? "major" : "")} key={incident.id}>
                      <div className="ops-card-top"><span>{incident.incident_number}</span><StatusPill value={incident.priority} /></div>
                      <h3>{incident.title}</h3>
                      <p>{incident.description || "لا يوجد وصف إضافي."}</p>
                      <div className="ops-card-meta"><StatusPill value={incident.status} /><span>{incident.origin === "monitoring" ? "مراقبة آلية" : "تسجيل يدوي"}</span><span>{formatDate(incident.detected_at)}</span></div>
                      {canManage && <div className="ops-incident-actions">
                        <select aria-label="تحديث حالة الحادث" value={incident.status} onChange={(event) => setIncidentStatus(incident, event.target.value)} disabled={busy}>
                          {incidentStatuses.map(([key, name]) => <option key={key} value={key}>{name}</option>)}
                        </select>
                        {["resolved", "closed"].includes(incident.status) && !postmortems.some((item) => item.incident_id === incident.id) && (
                          <button className="ops-text-button" onClick={() => { setSelectedIncident(incident); setPostmortemSummary(""); }}>إنشاء مراجعة ما بعد الحادث</button>
                        )}
                      </div>}
                      {selectedIncident?.id === incident.id && (
                        <form className="ops-postmortem-inline" onSubmit={(event) => createPostmortem(event, incident)}>
                          <label>الملخص التنفيذي لمراجعة الحادث<textarea rows="3" required minLength="10" value={postmortemSummary} onChange={(event) => setPostmortemSummary(event.target.value)} placeholder="صف ما حدث وتأثيره وما تم تعلمه..." /></label>
                          <div><button className="admin-primary" disabled={busy}>حفظ مسودة المراجعة</button><button type="button" className="admin-secondary" onClick={() => setSelectedIncident(null)}>إلغاء</button></div>
                        </form>
                      )}
                    </article>
                  ))}
                </div>
              )}
            </section>
          </>
        )}

        {activeTab === "assets" && (
          <>
            <div className="ops-section-heading"><div><h2>الأصول التقنية وCMDB</h2><p>سجل مركزي للخوادم والأجهزة والتطبيقات ومكوّنات البنية التحتية.</p></div>{canManage && <button className="admin-primary" onClick={() => setShowAssetForm(!showAssetForm)}>＋ تسجيل أصل تقني</button>}</div>
            {showAssetForm && canManage && (
              <section className="admin-panel ops-form-panel">
                <div className="panel-title"><div><h2>تسجيل أصل جديد</h2><p>اربط الأصل بمؤسسة عميلة إذا كانت ظاهرة ضمن صلاحيات حسابك.</p></div><button className="ops-close" onClick={() => setShowAssetForm(false)}>×</button></div>
                <form className="ops-form-grid" onSubmit={createAsset}>
                  <label>اسم الأصل<input required minLength="2" maxLength="200" value={assetForm.name} onChange={(event) => setAssetForm({ ...assetForm, name: event.target.value })} /></label>
                  <label>نوع الأصل<select value={assetForm.ci_type} onChange={(event) => setAssetForm({ ...assetForm, ci_type: event.target.value })}>{assetTypes.map(([key, name]) => <option key={key} value={key}>{name}</option>)}</select></label>
                  <label>المؤسسة المرتبطة<select value={assetForm.organization_id} onChange={(event) => setAssetForm({ ...assetForm, organization_id: event.target.value })}><option value="">أصل داخلي / غير مرتبط بمؤسسة</option>{organizations.map((item) => <option key={item.id} value={item.id}>{item.display_name}</option>)}</select></label>
                  <label>البيئة<select value={assetForm.environment} onChange={(event) => setAssetForm({ ...assetForm, environment: event.target.value })}><option value="production">إنتاج</option><option value="staging">تجريبية</option><option value="development">تطوير</option><option value="testing">اختبار</option><option value="disaster_recovery">تعافٍ من الكوارث</option><option value="other">أخرى</option></select></label>
                  <label>الأهمية<select value={assetForm.criticality} onChange={(event) => setAssetForm({ ...assetForm, criticality: event.target.value })}><option value="critical">حرج</option><option value="high">مرتفع</option><option value="medium">متوسط</option><option value="low">منخفض</option></select></label>
                  <label>الشركة المصنعة<input value={assetForm.manufacturer} onChange={(event) => setAssetForm({ ...assetForm, manufacturer: event.target.value })} /></label>
                  <label>الطراز<input value={assetForm.model} onChange={(event) => setAssetForm({ ...assetForm, model: event.target.value })} /></label>
                  <label>اسم المضيف<input dir="ltr" value={assetForm.hostname} onChange={(event) => setAssetForm({ ...assetForm, hostname: event.target.value })} /></label>
                  <label className="wide">الموقع / الفرع<input value={assetForm.location} onChange={(event) => setAssetForm({ ...assetForm, location: event.target.value })} /></label>
                  <div className="ops-form-actions wide"><button className="admin-primary" disabled={busy}>{busy ? "جارٍ الحفظ..." : "حفظ الأصل التقني"}</button><button type="button" className="admin-secondary" onClick={() => setShowAssetForm(false)}>إلغاء</button></div>
                </form>
              </section>
            )}
            <section className="admin-panel">
              <div className="ops-toolbar"><label>بحث<input value={search} onChange={(event) => setSearch(event.target.value)} placeholder="اسم الأصل، الرقم، المضيف..." /></label><span>{formatNumber(assets.filter((item) => [item.name,item.ci_number,item.hostname,item.location].some((v) => String(v || "").toLowerCase().includes(search.toLowerCase()))).length)} أصل</span></div>
              {assets.filter((item) => [item.name,item.ci_number,item.hostname,item.location].some((v) => String(v || "").toLowerCase().includes(search.toLowerCase()))).length === 0 ? <EmptyState title="لا توجد أصول مطابقة" detail="سجّل الخوادم والأجهزة والتطبيقات ضمن سجل الأصول التقنية." /> : (
                <div className="ops-asset-grid">
                  {assets.filter((item) => [item.name,item.ci_number,item.hostname,item.location].some((v) => String(v || "").toLowerCase().includes(search.toLowerCase()))).map((asset) => (
                    <article className="ops-asset-card" key={asset.id}>
                      <div className="ops-asset-icon">▤</div>
                      <div className="ops-asset-title"><span>{asset.ci_number}</span><StatusPill value={asset.lifecycle_status} /></div>
                      <h3>{asset.name}</h3>
                      <p>{label(assetTypes, asset.ci_type)} · {asset.environment === "production" ? "بيئة إنتاج" : asset.environment}</p>
                      <div className="ops-asset-details"><span>الأهمية</span><StatusPill value={asset.criticality} /></div>
                      {asset.hostname && <div className="ops-asset-details"><span>المضيف</span><b dir="ltr">{asset.hostname}</b></div>}
                      {asset.location && <div className="ops-asset-details"><span>الموقع</span><b>{asset.location}</b></div>}
                    </article>
                  ))}
                </div>
              )}
            </section>
          </>
        )}

        {activeTab === "changes" && (
          <>
            <div className="ops-section-heading"><div><h2>إدارة التغييرات</h2><p>توثيق طلبات التغيير وخطط التنفيذ والتراجع ومراحل الاعتماد.</p></div>{canManage && <button className="admin-primary" onClick={() => setShowChangeForm(!showChangeForm)}>＋ طلب تغيير جديد</button>}</div>
            {showChangeForm && canManage && (
              <section className="admin-panel ops-form-panel">
                <div className="panel-title"><div><h2>طلب تغيير تقني</h2><p>يبدأ الطلب كمسودة، ثم يمر بمسار التقييم والاعتماد.</p></div><button className="ops-close" onClick={() => setShowChangeForm(false)}>×</button></div>
                <form className="ops-form-grid" onSubmit={createChange}>
                  <label className="wide">عنوان التغيير<input required maxLength="240" value={changeForm.title} onChange={(event) => setChangeForm({ ...changeForm, title: event.target.value })} /></label>
                  <label className="wide">الوصف<textarea rows="2" required value={changeForm.description} onChange={(event) => setChangeForm({ ...changeForm, description: event.target.value })} /></label>
                  <label>نوع التغيير<select value={changeForm.change_type} onChange={(event) => setChangeForm({ ...changeForm, change_type: event.target.value })}><option value="standard">قياسي</option><option value="normal">اعتيادي</option><option value="emergency">طارئ</option></select></label>
                  <label>مستوى المخاطر<select value={changeForm.risk_level} onChange={(event) => setChangeForm({ ...changeForm, risk_level: event.target.value })}><option value="low">منخفض</option><option value="medium">متوسط</option><option value="high">مرتفع</option><option value="critical">حرج</option></select></label>
                  <label>موعد البدء<input type="datetime-local" value={changeForm.planned_start_at} onChange={(event) => setChangeForm({ ...changeForm, planned_start_at: event.target.value })} /></label>
                  <label>موعد الانتهاء<input type="datetime-local" value={changeForm.planned_end_at} onChange={(event) => setChangeForm({ ...changeForm, planned_end_at: event.target.value })} /></label>
                  <label className="wide">خطة التنفيذ<textarea rows="3" required value={changeForm.implementation_plan} onChange={(event) => setChangeForm({ ...changeForm, implementation_plan: event.target.value })} /></label>
                  <label className="wide">خطة التراجع<textarea rows="3" required value={changeForm.rollback_plan} onChange={(event) => setChangeForm({ ...changeForm, rollback_plan: event.target.value })} /></label>
                  <label>تحليل التأثير<textarea rows="2" value={changeForm.impact_analysis} onChange={(event) => setChangeForm({ ...changeForm, impact_analysis: event.target.value })} /></label>
                  <label>خطة الاختبار<textarea rows="2" value={changeForm.test_plan} onChange={(event) => setChangeForm({ ...changeForm, test_plan: event.target.value })} /></label>
                  <div className="ops-form-actions wide"><button className="admin-primary" disabled={busy}>{busy ? "جارٍ الحفظ..." : "حفظ المسودة"}</button><button type="button" className="admin-secondary" onClick={() => setShowChangeForm(false)}>إلغاء</button></div>
                </form>
              </section>
            )}
            <section className="admin-panel">
              {changes.length === 0 ? <EmptyState title="لا توجد طلبات تغيير" detail="أضف طلب تغيير لتوثيق تحديثات الأنظمة والبنية التحتية." /> : (
                <div className="ops-change-list">
                  {changes.map((change) => {
                    const changeApprovals = approvals.filter((item) => item.change_id === change.id);
                    const required = requiredApproverCount(change);
                    const pendingForMe = change.status === "assessment"
                      ? changeApprovals.find((item) =>
                          item.approver_user_id === session.user.id && item.decision === "pending"
                        )
                      : null;
                    const approvedCount = changeApprovals.filter((item) => item.decision === "approved").length;
                    return (
                      <article className="ops-change-card" key={change.id}>
                        <div className="ops-change-main">
                          <div className="ops-card-top"><span>{change.change_number}</span><StatusPill value={change.risk_level} /><StatusPill value={change.status} /></div>
                          <h3>{change.title}</h3><p>{change.description}</p>
                          <div className="ops-change-meta"><span>{label([["standard","قياسي"],["normal","اعتيادي"],["emergency","طارئ"]], change.change_type)}</span><span>أُنشئ في {formatDate(change.created_at)}</span>{change.planned_start_at && <span>التنفيذ المخطط: {formatDate(change.planned_start_at)}</span>}</div>
                          {(changeApprovals.length > 0 || required === 0) && (
                            <div className="ops-change-approvals">
                              <strong>الموافقات: {formatNumber(approvedCount)} / {formatNumber(required)}</strong>
                              {required === 0 && <span>تغيير قياسي — لا يتطلب موافقة منفصلة.</span>}
                              {changeApprovals.map((approval) => (
                                <div className="ops-approval-row" key={approval.id}>
                                  <span>{approvers.find((item) => item.user_id === approval.approver_user_id)?.display_name || ("مستخدم " + approval.approver_user_id.slice(0, 8))}</span>
                                  <StatusPill value={approval.decision} />
                                  {approval.decided_at && <small>{formatDate(approval.decided_at)}</small>}
                                </div>
                              ))}
                            </div>
                          )}
                        </div>
                        {canManage && change.status === "draft" && (
                          <div className="ops-change-controls">
                            {selectedApprovalChangeId !== change.id ? (
                              <button className="admin-secondary" disabled={busy} onClick={() => {
                                setSelectedApprovalChangeId(change.id);
                                setApprovalSelection(approvers.slice(0, required).map((item) => item.user_id));
                              }}>إعداد الإرسال والموافقات</button>
                            ) : (
                              <form className="ops-approval-editor" onSubmit={(event) => { event.preventDefault(); submitChange(change); }}>
                                <strong>{required === 0 ? "مسار تغيير قياسي" : "حدد الموافقين المطلوبين (" + formatNumber(required) + ")"}</strong>
                                {required === 0 ? (
                                  <p>التغيير القياسي لا يحتاج موافقة منفصلة؛ يمكن لمسؤول العمليات اعتماده بعد التقييم.</p>
                                ) : approvers.length === 0 ? (
                                  <p className="ops-approval-warning">لا يوجد مستخدمون لديهم صلاحية support.manage لتعيينهم كموافقين.</p>
                                ) : (
                                  <div className="ops-approver-options">
                                    {approvers.map((person) => (
                                      <label key={person.user_id}>
                                        <input type="checkbox" checked={approvalSelection.includes(person.user_id)}
                                          onChange={(event) => setApprovalSelection((current) =>
                                            event.target.checked
                                              ? [...current, person.user_id]
                                              : current.filter((id) => id !== person.user_id)
                                          )} />
                                        <span>{person.display_name}</span>
                                      </label>
                                    ))}
                                  </div>
                                )}
                                {required > approvers.length && required > 0 && (
                                  <p className="ops-approval-warning">هذا التغيير يتطلب {formatNumber(required)} موافقين، والمتاح حالياً {formatNumber(approvers.length)} فقط. أضف مستخدماً آخر بصلاحية support.manage أولاً.</p>
                                )}
                                <div className="ops-form-actions">
                                  <button className="admin-primary" disabled={busy || approvalSelection.length !== required || (required > 0 && approvers.length < required)}>
                                    {busy ? "جارٍ الإرسال..." : "إرسال للتقييم"}
                                  </button>
                                  <button type="button" className="admin-secondary" onClick={() => {
                                    setSelectedApprovalChangeId(null);
                                    setApprovalSelection([]);
                                  }}>إلغاء</button>
                                </div>
                              </form>
                            )}
                          </div>
                        )}
                        {canManage && change.change_type === "standard" && change.status === "assessment" && (
                          <div className="ops-my-approval">
                            <strong>تغيير قياسي — لا يتطلب موافقات منفصلة</strong>
                            <div className="ops-form-actions">
                              <button className="admin-primary" disabled={busy} onClick={() => approveStandardChange(change)}>اعتماد التغيير القياسي</button>
                            </div>
                          </div>
                        )}
                        {pendingForMe && (
                          <div className="ops-my-approval">
                            <strong>هذا الطلب بانتظار قرارك</strong>
                            <div className="ops-form-actions">
                              <button className="admin-primary" disabled={busy} onClick={() => decideChange(pendingForMe, "approved")}>اعتماد الطلب</button>
                              <button className="admin-secondary" disabled={busy} onClick={() => decideChange(pendingForMe, "rejected")}>رفض الطلب</button>
                            </div>
                          </div>
                        )}
                      </article>
                    );
                  })}
                </div>
              )}
            </section>
          </>
        )}

        {activeTab === "postmortems" && (
          <>
            <div className="ops-section-heading">
              <div><h2>مراجعات ما بعد الحوادث</h2><p>وثّق الأسباب الجذرية، أثر الانقطاع، والدروس والإجراءات الوقائية حتى إغلاقها.</p></div>
              <span className="ops-count-label">{formatNumber(postmortems.length)} مراجعة · {formatNumber(postmortemActions.length)} إجراء</span>
            </div>
            <section className="admin-panel">
              {postmortems.length === 0 ? (
                <EmptyState title="لا توجد مراجعات بعد" detail="أنشئ مراجعة من حادث تم حله أو إغلاقه لتوثيق الدروس والإجراءات اللازمة." />
              ) : (
                <div className="ops-postmortem-list">
                  {postmortems.map((item) => {
                    const itemActions = postmortemActions.filter((action) => action.postmortem_id === item.id);
                    const completedActions = itemActions.filter((action) => action.status === "completed").length;
                    const nextStatus = { draft: "in_review", in_review: "approved", approved: "published" }[item.status];
                    const transitionLabels = { in_review: "إرسال للمراجعة", approved: "اعتماد المراجعة", published: "نشر المراجعة" };
                    const categoryName = label(postmortemCategories, item.root_cause_category);
                    return (
                      <article className="ops-postmortem-card ops-postmortem-workspace" key={item.id}>
                        <div className="ops-postmortem-header">
                          <div className="ops-postmortem-heading">
                            <StatusPill value={item.status} />
                            <small>أُنشئت {formatDate(item.created_at)}</small>
                            {item.reviewed_at && <small>رُوجعت {formatDate(item.reviewed_at)}</small>}
                          </div>
                          <span className="ops-postmortem-progress">{formatNumber(completedActions)} / {formatNumber(itemActions.length)} إجراء مكتمل</span>
                        </div>
                        <p className="ops-postmortem-summary">{item.executive_summary}</p>
                        {item.root_cause_category && <span className="ops-postmortem-category">السبب الجذري: {categoryName}</span>}

                        {editingPostmortemId === item.id ? (
                          <form className="ops-postmortem-editor" onSubmit={(event) => savePostmortem(event, item)}>
                            <label className="wide">الملخص التنفيذي<textarea rows="3" required minLength="10" value={postmortemDraft.executive_summary || ""} onChange={(event) => setPostmortemDraft({ ...postmortemDraft, executive_summary: event.target.value })} /></label>
                            <label>أثر الحادث على العميل<textarea rows="2" value={postmortemDraft.customer_impact || ""} onChange={(event) => setPostmortemDraft({ ...postmortemDraft, customer_impact: event.target.value })} /></label>
                            <label>الأثر التقني<textarea rows="2" value={postmortemDraft.technical_impact || ""} onChange={(event) => setPostmortemDraft({ ...postmortemDraft, technical_impact: event.target.value })} /></label>
                            <label>طريقة اكتشاف الحادث<textarea rows="2" value={postmortemDraft.detection_method || ""} onChange={(event) => setPostmortemDraft({ ...postmortemDraft, detection_method: event.target.value })} /></label>
                            <label>تصنيف السبب الجذري<select value={postmortemDraft.root_cause_category || ""} onChange={(event) => setPostmortemDraft({ ...postmortemDraft, root_cause_category: event.target.value })}><option value="">غير محدد</option>{postmortemCategories.map(([key, name]) => <option key={key} value={key}>{name}</option>)}</select></label>
                            <label className="wide">السبب الجذري<textarea rows="3" value={postmortemDraft.root_cause || ""} onChange={(event) => setPostmortemDraft({ ...postmortemDraft, root_cause: event.target.value })} /></label>
                            <label className="wide">العوامل المساهمة<textarea rows="2" value={postmortemDraft.contributing_factors || ""} onChange={(event) => setPostmortemDraft({ ...postmortemDraft, contributing_factors: event.target.value })} /></label>
                            <label>ما الذي سار جيداً؟<textarea rows="2" value={postmortemDraft.what_went_well || ""} onChange={(event) => setPostmortemDraft({ ...postmortemDraft, what_went_well: event.target.value })} /></label>
                            <label>ما الذي يحتاج إلى تحسين؟<textarea rows="2" value={postmortemDraft.what_went_poorly || ""} onChange={(event) => setPostmortemDraft({ ...postmortemDraft, what_went_poorly: event.target.value })} /></label>
                            <div className="ops-form-actions wide">
                              <button className="admin-primary" disabled={busy}>{busy ? "جارٍ الحفظ..." : "حفظ تفاصيل المراجعة"}</button>
                              <button type="button" className="admin-secondary" onClick={() => setEditingPostmortemId(null)}>إلغاء</button>
                            </div>
                          </form>
                        ) : (
                          <>
                            {(item.customer_impact || item.technical_impact || item.root_cause || item.contributing_factors || item.what_went_well || item.what_went_poorly) && (
                              <div className="ops-postmortem-details">
                                {item.customer_impact && <div><strong>أثر العميل</strong><p>{item.customer_impact}</p></div>}
                                {item.technical_impact && <div><strong>الأثر التقني</strong><p>{item.technical_impact}</p></div>}
                                {item.detection_method && <div><strong>الاكتشاف</strong><p>{item.detection_method}</p></div>}
                                {item.root_cause && <div><strong>السبب الجذري</strong><p>{item.root_cause}</p></div>}
                                {item.contributing_factors && <div><strong>العوامل المساهمة</strong><p>{item.contributing_factors}</p></div>}
                                {item.what_went_well && <div><strong>ما سار جيداً</strong><p>{item.what_went_well}</p></div>}
                                {item.what_went_poorly && <div><strong>فرص التحسين</strong><p>{item.what_went_poorly}</p></div>}
                              </div>
                            )}
                            {canManage && item.status !== "published" && (
                              <div className="ops-postmortem-controls">
                                <button className="admin-secondary" disabled={busy} onClick={() => openPostmortemEditor(item)}>تحرير تفاصيل المراجعة</button>
                                {nextStatus && <button className="admin-primary" disabled={busy} onClick={() => transitionPostmortem(item)}>{transitionLabels[nextStatus]}</button>}
                              </div>
                            )}
                          </>
                        )}

                        <div className="ops-action-plan">
                          <div className="ops-action-plan-heading">
                            <div><strong>خطة الإجراءات</strong><small>التصحيحات والوقاية والتحسين</small></div>
                            {canManage && item.status !== "published" && (
                              <button className="ops-text-button" onClick={() => {
                                setActiveActionPostmortemId(activeActionPostmortemId === item.id ? null : item.id);
                                setActionForm(emptyAction);
                              }}>{activeActionPostmortemId === item.id ? "إغلاق النموذج" : "＋ إضافة إجراء"}</button>
                            )}
                          </div>
                          {activeActionPostmortemId === item.id && canManage && item.status !== "published" && (
                            <form className="ops-action-form" onSubmit={(event) => createPostmortemAction(event, item)}>
                              <label className="wide">عنوان الإجراء<input required minLength="5" maxLength="200" value={actionForm.action_title} onChange={(event) => setActionForm({ ...actionForm, action_title: event.target.value })} /></label>
                              <label className="wide">التفاصيل<textarea rows="2" value={actionForm.description} onChange={(event) => setActionForm({ ...actionForm, description: event.target.value })} /></label>
                              <label>نوع الإجراء<select value={actionForm.action_type} onChange={(event) => setActionForm({ ...actionForm, action_type: event.target.value })}>{actionTypes.map(([key, name]) => <option key={key} value={key}>{name}</option>)}</select></label>
                              <label>الأولوية<select value={actionForm.priority} onChange={(event) => setActionForm({ ...actionForm, priority: event.target.value })}><option value="low">منخفضة</option><option value="medium">متوسطة</option><option value="high">مرتفعة</option><option value="critical">حرجة</option></select></label>
                              <label>تاريخ الاستحقاق<input type="date" value={actionForm.due_at} onChange={(event) => setActionForm({ ...actionForm, due_at: event.target.value })} /></label>
                              <label className="ops-action-assign"><input type="checkbox" checked={assignActionToMe} onChange={(event) => setAssignActionToMe(event.target.checked)} /> إسناد الإجراء إلى حسابي</label>
                              <div className="ops-form-actions wide"><button className="admin-primary" disabled={busy}>{busy ? "جارٍ الحفظ..." : "حفظ الإجراء"}</button></div>
                            </form>
                          )}
                          {itemActions.length === 0 ? (
                            <p className="ops-no-actions">لا توجد إجراءات مسجلة لهذه المراجعة.</p>
                          ) : (
                            <div className="ops-action-list">
                              {itemActions.map((action) => (
                                <div className="ops-action-row" key={action.id}>
                                  <div className="ops-action-main">
                                    <strong>{action.action_title}</strong>
                                    {action.description && <p>{action.description}</p>}
                                    <div><StatusPill value={action.priority} /><span>{label(actionTypes, action.action_type)}</span><span>{action.assigned_to === session.user.id ? "مسند إليّ" : "غير مسند"}</span>{action.due_at && <small>الاستحقاق {formatDate(action.due_at)}</small>}</div>
                                  </div>
                                  {canManage ? (
                                    <select aria-label="حالة الإجراء" value={action.status} disabled={busy || item.status === "published"} onChange={(event) => updatePostmortemAction(action, event.target.value)}>
                                      {actionStatuses.map(([key, name]) => <option key={key} value={key}>{name}</option>)}
                                    </select>
                                  ) : <StatusPill value={action.status} />}
                                </div>
                              ))}
                            </div>
                          )}
                        </div>
                      </article>
                    );
                  })}
                </div>
              )}
            </section>
          </>
        )}

        <footer className="ops-footer">
          <span>HOLOOL TECHNOLOGY · IT OPERATIONS</span>
          <span>آخر تحديث {lastUpdated ? formatDate(lastUpdated) : "—"}</span>
          <span>{canManage ? "صلاحية إدارة" : "صلاحية قراءة"}</span>
        </footer>
      </div>
    </main>
  );
}
