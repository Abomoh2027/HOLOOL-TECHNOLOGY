-- Shared internal notification helpers. User preferences are respected before inserting in-app notifications.
CREATE OR REPLACE FUNCTION app_private.notify_user(
  p_user_id uuid,
  p_organization_id uuid,
  p_title text,
  p_body text,
  p_resource_type text,
  p_resource_id uuid,
  p_action_url text DEFAULT NULL,
  p_payload jsonb DEFAULT '{}'::jsonb
)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE
  v_enabled boolean;
  v_notification_id uuid;
BEGIN
  IF p_user_id IS NULL OR p_title IS NULL OR p_body IS NULL THEN
    RETURN NULL;
  END IF;

  SELECT in_app_enabled INTO v_enabled
  FROM public.user_notification_preferences
  WHERE user_id=p_user_id;

  IF coalesce(v_enabled,true) IS NOT TRUE THEN
    RETURN NULL;
  END IF;

  INSERT INTO public.notifications(
    user_id,organization_id,channel,category,title,body,action_url,
    resource_type,resource_id,payload,is_marketing,sent_at,created_by
  )
  VALUES(
    p_user_id,p_organization_id,'in_app','operational',left(p_title,180),left(p_body,2000),
    p_action_url,p_resource_type,p_resource_id,coalesce(p_payload,'{}'::jsonb),
    false,now(),auth.uid()
  )
  RETURNING id INTO v_notification_id;

  RETURN v_notification_id;
END;
$function$;
REVOKE ALL ON FUNCTION app_private.notify_user(uuid,uuid,text,text,text,uuid,text,jsonb) FROM PUBLIC,anon,authenticated;

CREATE OR REPLACE FUNCTION app_private.notify_customer(
  p_customer_user_id uuid,
  p_organization_id uuid,
  p_title text,
  p_body text,
  p_resource_type text,
  p_resource_id uuid,
  p_action_url text DEFAULT NULL,
  p_payload jsonb DEFAULT '{}'::jsonb
)
RETURNS integer
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE
  v_recipient uuid;
  v_count integer := 0;
BEGIN
  IF p_customer_user_id IS NOT NULL THEN
    IF app_private.notify_user(
      p_customer_user_id,p_organization_id,p_title,p_body,
      p_resource_type,p_resource_id,p_action_url,p_payload
    ) IS NOT NULL THEN
      v_count:=v_count+1;
    END IF;
  END IF;

  IF p_organization_id IS NOT NULL THEN
    FOR v_recipient IN
      SELECT DISTINCT om.user_id
      FROM public.organization_memberships om
      WHERE om.organization_id=p_organization_id
        AND om.status='active'
        AND om.user_id IS DISTINCT FROM p_customer_user_id
    LOOP
      IF app_private.notify_user(
        v_recipient,p_organization_id,p_title,p_body,
        p_resource_type,p_resource_id,p_action_url,p_payload
      ) IS NOT NULL THEN
        v_count:=v_count+1;
      END IF;
    END LOOP;
  END IF;
  RETURN v_count;
END;
$function$;
REVOKE ALL ON FUNCTION app_private.notify_customer(uuid,uuid,text,text,text,uuid,text,jsonb) FROM PUBLIC,anon,authenticated;

-- Create a default preference record for newly registered accounts.
CREATE OR REPLACE FUNCTION app_private.create_default_notification_preferences()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
BEGIN
  INSERT INTO public.user_notification_preferences(user_id)
  VALUES(NEW.id)
  ON CONFLICT (user_id) DO NOTHING;
  RETURN NEW;
END;
$function$;
REVOKE ALL ON FUNCTION app_private.create_default_notification_preferences() FROM PUBLIC,anon,authenticated;
DROP TRIGGER IF EXISTS on_auth_user_notification_preferences ON auth.users;
CREATE TRIGGER on_auth_user_notification_preferences
AFTER INSERT ON auth.users
FOR EACH ROW EXECUTE FUNCTION app_private.create_default_notification_preferences();

INSERT INTO public.user_notification_preferences(user_id)
SELECT id FROM auth.users
ON CONFLICT (user_id) DO NOTHING;

-- Orders: notify the customer when the internal order status changes.
CREATE OR REPLACE FUNCTION app_private.notify_order_status_change()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE v_title text; v_body text;
BEGIN
  IF NEW.status IS NOT DISTINCT FROM OLD.status THEN RETURN NEW; END IF;
  CASE NEW.status
    WHEN 'confirmed' THEN v_title:='تم تأكيد طلبك'; v_body:='تم تأكيد الطلب '||NEW.order_number||'.';
    WHEN 'processing' THEN v_title:='بدأ تنفيذ طلبك'; v_body:='بدأ فريق العمل تنفيذ الطلب '||NEW.order_number||'.';
    WHEN 'completed' THEN v_title:='اكتمل طلبك'; v_body:='اكتمل الطلب '||NEW.order_number||'.';
    WHEN 'cancelled' THEN v_title:='تم إلغاء الطلب'; v_body:='تم إلغاء الطلب '||NEW.order_number||'.';
    WHEN 'refunded' THEN v_title:='تم تحديث استرداد الطلب'; v_body:='تم تسجيل حالة الاسترداد للطلب '||NEW.order_number||'.';
    ELSE RETURN NEW;
  END CASE;
  PERFORM app_private.notify_customer(
    NEW.user_id,NEW.organization_id,v_title,v_body,'order',NEW.id,
    '/portal/orders/'||NEW.id::text,
    jsonb_build_object('order_number',NEW.order_number,'status',NEW.status)
  );
  RETURN NEW;
END;
$function$;
REVOKE ALL ON FUNCTION app_private.notify_order_status_change() FROM PUBLIC,anon,authenticated;
DROP TRIGGER IF EXISTS notify_order_status_after_update ON public.orders;
CREATE TRIGGER notify_order_status_after_update
AFTER UPDATE OF status ON public.orders
FOR EACH ROW EXECUTE FUNCTION app_private.notify_order_status_change();

-- Quotes: notify on sent/accepted/rejected/revision-requested states.
CREATE OR REPLACE FUNCTION app_private.notify_quote_status_change()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE v_title text; v_body text;
BEGIN
  IF NEW.status IS NOT DISTINCT FROM OLD.status THEN RETURN NEW; END IF;
  CASE NEW.status
    WHEN 'sent' THEN v_title:='عرض سعر جديد'; v_body:='تم إرسال عرض السعر رقم '||NEW.quote_number||' ويمكنك مراجعته.';
    WHEN 'accepted' THEN v_title:='تم قبول عرض السعر'; v_body:='تم تسجيل قبول عرض السعر رقم '||NEW.quote_number||'.';
    WHEN 'rejected' THEN v_title:='تم رفض عرض السعر'; v_body:='تم تحديث حالة عرض السعر رقم '||NEW.quote_number||'.';
    WHEN 'revision_requested' THEN v_title:='طلب تعديل عرض السعر'; v_body:='يوجد طلب تعديل على عرض السعر رقم '||NEW.quote_number||'.';
    ELSE RETURN NEW;
  END CASE;
  PERFORM app_private.notify_customer(
    NEW.customer_user_id,NEW.organization_id,v_title,v_body,'quote',NEW.id,
    '/portal/quotes/'||NEW.id::text,
    jsonb_build_object('quote_number',NEW.quote_number,'status',NEW.status)
  );
  RETURN NEW;
END;
$function$;
REVOKE ALL ON FUNCTION app_private.notify_quote_status_change() FROM PUBLIC,anon,authenticated;
DROP TRIGGER IF EXISTS notify_quote_status_after_update ON public.quotes;
CREATE TRIGGER notify_quote_status_after_update
AFTER UPDATE OF status ON public.quotes
FOR EACH ROW EXECUTE FUNCTION app_private.notify_quote_status_change();

-- Invoices: notify when issued, paid, partially paid or overdue.
CREATE OR REPLACE FUNCTION app_private.notify_invoice_status_change()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE v_title text; v_body text;
BEGIN
  IF NEW.status IS NOT DISTINCT FROM OLD.status THEN RETURN NEW; END IF;
  CASE NEW.status
    WHEN 'issued' THEN v_title:='صدرت فاتورة جديدة'; v_body:='صدرت الفاتورة رقم '||NEW.invoice_number||'.';
    WHEN 'partially_paid' THEN v_title:='تم تسجيل دفعة على الفاتورة'; v_body:='تم تحديث رصيد الفاتورة رقم '||NEW.invoice_number||'.';
    WHEN 'paid' THEN v_title:='تم سداد الفاتورة'; v_body:='تم تسجيل سداد الفاتورة رقم '||NEW.invoice_number||'.';
    WHEN 'overdue' THEN v_title:='تذكير بفاتورة مستحقة'; v_body:='الفاتورة رقم '||NEW.invoice_number||' تجاوزت تاريخ الاستحقاق.';
    WHEN 'cancelled' THEN v_title:='تم إلغاء الفاتورة'; v_body:='تم إلغاء الفاتورة رقم '||NEW.invoice_number||'.';
    ELSE RETURN NEW;
  END CASE;
  PERFORM app_private.notify_customer(
    NEW.customer_user_id,NEW.organization_id,v_title,v_body,'invoice',NEW.id,
    '/portal/invoices/'||NEW.id::text,
    jsonb_build_object('invoice_number',NEW.invoice_number,'status',NEW.status,'balance_due',NEW.balance_due)
  );
  RETURN NEW;
END;
$function$;
REVOKE ALL ON FUNCTION app_private.notify_invoice_status_change() FROM PUBLIC,anon,authenticated;
DROP TRIGGER IF EXISTS notify_invoice_status_after_update ON public.invoices;
CREATE TRIGGER notify_invoice_status_after_update
AFTER UPDATE OF status ON public.invoices
FOR EACH ROW EXECUTE FUNCTION app_private.notify_invoice_status_change();

-- Payments: notify customers only after a recorded status transition.
CREATE OR REPLACE FUNCTION app_private.notify_payment_status_change()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE v_title text; v_body text;
BEGIN
  IF NEW.status IS NOT DISTINCT FROM OLD.status THEN RETURN NEW; END IF;
  CASE NEW.status
    WHEN 'confirmed' THEN v_title:='تم اعتماد الدفع'; v_body:='تم اعتماد دفعتك بمبلغ '||NEW.amount::text||' '||NEW.currency_code||'.';
    WHEN 'rejected' THEN v_title:='تعذر اعتماد الدفع'; v_body:='لم يتم اعتماد دفعتك. راجع تفاصيل العملية أو تواصل مع المالية.';
    WHEN 'reversed' THEN v_title:='تم عكس عملية الدفع'; v_body:='تم تحديث حالة عملية الدفع إلى معكوسة.';
    ELSE RETURN NEW;
  END CASE;
  PERFORM app_private.notify_customer(
    NEW.customer_user_id,NEW.organization_id,v_title,v_body,'payment',NEW.id,
    '/portal/payments/'||NEW.id::text,
    jsonb_build_object('payment_number',NEW.payment_number,'status',NEW.status)
  );
  RETURN NEW;
END;
$function$;
REVOKE ALL ON FUNCTION app_private.notify_payment_status_change() FROM PUBLIC,anon,authenticated;
DROP TRIGGER IF EXISTS notify_payment_status_after_update ON public.payments;
CREATE TRIGGER notify_payment_status_after_update
AFTER UPDATE OF status ON public.payments
FOR EACH ROW EXECUTE FUNCTION app_private.notify_payment_status_change();

-- Projects: notify customer on status changes and customer-visible progress updates.
CREATE OR REPLACE FUNCTION app_private.notify_project_status_change()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE v_title text; v_body text;
BEGIN
  IF NEW.status IS NOT DISTINCT FROM OLD.status THEN RETURN NEW; END IF;
  CASE NEW.status
    WHEN 'in_progress' THEN v_title:='بدأ تنفيذ المشروع'; v_body:='بدأ العمل على مشروع '||NEW.name||'.';
    WHEN 'on_hold' THEN v_title:='تم تعليق المشروع'; v_body:='تم تحديث حالة مشروع '||NEW.name||' إلى متوقف مؤقتاً.';
    WHEN 'delayed' THEN v_title:='تحديث موعد المشروع'; v_body:='تم تحديث حالة مشروع '||NEW.name||'. يرجى مراجعة آخر التحديثات.';
    WHEN 'completed' THEN v_title:='اكتمل المشروع'; v_body:='تم تسجيل اكتمال مشروع '||NEW.name||'.';
    WHEN 'cancelled' THEN v_title:='تم إلغاء المشروع'; v_body:='تم تحديث حالة مشروع '||NEW.name||' إلى ملغى.';
    ELSE RETURN NEW;
  END CASE;
  PERFORM app_private.notify_customer(
    NEW.customer_user_id,NEW.organization_id,v_title,v_body,'project',NEW.id,
    '/portal/projects/'||NEW.id::text,
    jsonb_build_object('project_code',NEW.project_code,'status',NEW.status,'progress',NEW.progress_percent)
  );
  RETURN NEW;
END;
$function$;
REVOKE ALL ON FUNCTION app_private.notify_project_status_change() FROM PUBLIC,anon,authenticated;
DROP TRIGGER IF EXISTS notify_project_status_after_update ON public.projects;
CREATE TRIGGER notify_project_status_after_update
AFTER UPDATE OF status ON public.projects
FOR EACH ROW EXECUTE FUNCTION app_private.notify_project_status_change();

CREATE OR REPLACE FUNCTION app_private.notify_project_update_created()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE v_customer uuid; v_org uuid; v_name text;
BEGIN
  IF NEW.visibility<>'customer' THEN RETURN NEW; END IF;
  SELECT p.customer_user_id,p.organization_id,p.name
  INTO v_customer,v_org,v_name
  FROM public.projects p WHERE p.id=NEW.project_id;
  PERFORM app_private.notify_customer(
    v_customer,v_org,'تحديث جديد للمشروع',
    coalesce(NEW.title,'تمت إضافة تحديث جديد')||' - '||coalesce(v_name,'المشروع'),
    'project',NEW.project_id,'/portal/projects/'||NEW.project_id::text,
    jsonb_build_object('update_id',NEW.id,'progress',NEW.progress_snapshot)
  );
  RETURN NEW;
END;
$function$;
REVOKE ALL ON FUNCTION app_private.notify_project_update_created() FROM PUBLIC,anon,authenticated;
DROP TRIGGER IF EXISTS notify_customer_project_update_after_insert ON public.project_updates;
CREATE TRIGGER notify_customer_project_update_after_insert
AFTER INSERT ON public.project_updates
FOR EACH ROW EXECUTE FUNCTION app_private.notify_project_update_created();

-- Support: notify the requester when ticket status changes or a non-internal reply is added.
CREATE OR REPLACE FUNCTION app_private.notify_ticket_status_change()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE v_title text; v_body text;
BEGIN
  IF NEW.status IS NOT DISTINCT FROM OLD.status THEN RETURN NEW; END IF;
  CASE NEW.status
    WHEN 'open' THEN v_title:='تم فتح بلاغ الدعم'; v_body:='تم فتح بلاغ الدعم رقم '||NEW.ticket_number||'.';
    WHEN 'in_progress' THEN v_title:='يجري العمل على البلاغ'; v_body:='بدأ المختص معالجة بلاغ الدعم رقم '||NEW.ticket_number||'.';
    WHEN 'waiting_customer' THEN v_title:='نحتاج إلى ردك'; v_body:='نحتاج إلى معلومات إضافية لاستكمال بلاغ الدعم رقم '||NEW.ticket_number||'.';
    WHEN 'resolved' THEN v_title:='تم حل البلاغ'; v_body:='تم تسجيل حل بلاغ الدعم رقم '||NEW.ticket_number||'.';
    WHEN 'closed' THEN v_title:='تم إغلاق البلاغ'; v_body:='تم إغلاق بلاغ الدعم رقم '||NEW.ticket_number||'.';
    WHEN 'cancelled' THEN v_title:='تم إلغاء البلاغ'; v_body:='تم إلغاء بلاغ الدعم رقم '||NEW.ticket_number||'.';
    ELSE RETURN NEW;
  END CASE;
  PERFORM app_private.notify_customer(
    NEW.requester_user_id,NEW.organization_id,v_title,v_body,'support_ticket',NEW.id,
    '/portal/support/'||NEW.id::text,
    jsonb_build_object('ticket_number',NEW.ticket_number,'status',NEW.status)
  );
  RETURN NEW;
END;
$function$;
REVOKE ALL ON FUNCTION app_private.notify_ticket_status_change() FROM PUBLIC,anon,authenticated;
DROP TRIGGER IF EXISTS notify_ticket_status_after_update ON public.support_tickets;
CREATE TRIGGER notify_ticket_status_after_update
AFTER UPDATE OF status ON public.support_tickets
FOR EACH ROW EXECUTE FUNCTION app_private.notify_ticket_status_change();

CREATE OR REPLACE FUNCTION app_private.notify_ticket_message_created()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE v_requester uuid; v_org uuid; v_assigned uuid; v_ticket_number text;
BEGIN
  IF NEW.is_internal THEN RETURN NEW; END IF;
  SELECT requester_user_id,organization_id,assigned_to,ticket_number
  INTO v_requester,v_org,v_assigned,v_ticket_number
  FROM public.support_tickets WHERE id=NEW.ticket_id;

  IF v_requester IS NULL THEN RETURN NEW; END IF;

  IF NEW.sender_user_id IS DISTINCT FROM v_requester THEN
    PERFORM app_private.notify_customer(
      v_requester,v_org,'رد جديد من فريق الدعم',
      'تمت إضافة رد على بلاغ الدعم رقم '||coalesce(v_ticket_number,'')||'.',
      'support_ticket',NEW.ticket_id,'/portal/support/'||NEW.ticket_id::text,
      jsonb_build_object('ticket_message_id',NEW.id)
    );
  ELSIF v_assigned IS NOT NULL THEN
    PERFORM app_private.notify_user(
      v_assigned,v_org,'رسالة جديدة من العميل',
      'أضاف العميل رداً على بلاغ الدعم رقم '||coalesce(v_ticket_number,'')||'.',
      'support_ticket',NEW.ticket_id,'/admin/support/'||NEW.ticket_id::text,
      jsonb_build_object('ticket_message_id',NEW.id)
    );
  END IF;
  RETURN NEW;
END;
$function$;
REVOKE ALL ON FUNCTION app_private.notify_ticket_message_created() FROM PUBLIC,anon,authenticated;
DROP TRIGGER IF EXISTS notify_ticket_message_after_insert ON public.ticket_messages;
CREATE TRIGGER notify_ticket_message_after_insert
AFTER INSERT ON public.ticket_messages
FOR EACH ROW EXECUTE FUNCTION app_private.notify_ticket_message_created();

-- Contracts and subscriptions.
CREATE OR REPLACE FUNCTION app_private.notify_contract_status_change()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE v_title text; v_body text;
BEGIN
  IF NEW.status IS NOT DISTINCT FROM OLD.status THEN RETURN NEW; END IF;
  CASE NEW.status
    WHEN 'pending_signature' THEN v_title:='عقد بانتظار توقيعك'; v_body:='العقد رقم '||NEW.contract_number||' بانتظار المراجعة والتوقيع.';
    WHEN 'active' THEN v_title:='تم تفعيل العقد'; v_body:='تم تفعيل العقد رقم '||NEW.contract_number||'.';
    WHEN 'completed' THEN v_title:='اكتمل العقد'; v_body:='تم تسجيل اكتمال العقد رقم '||NEW.contract_number||'.';
    WHEN 'expired' THEN v_title:='انتهت مدة العقد'; v_body:='انتهت مدة العقد رقم '||NEW.contract_number||'.';
    WHEN 'cancelled' THEN v_title:='تم إلغاء العقد'; v_body:='تم إلغاء العقد رقم '||NEW.contract_number||'.';
    ELSE RETURN NEW;
  END CASE;
  PERFORM app_private.notify_customer(
    NEW.customer_user_id,NEW.organization_id,v_title,v_body,'contract',NEW.id,
    '/portal/contracts/'||NEW.id::text,
    jsonb_build_object('contract_number',NEW.contract_number,'status',NEW.status)
  );
  RETURN NEW;
END;
$function$;
REVOKE ALL ON FUNCTION app_private.notify_contract_status_change() FROM PUBLIC,anon,authenticated;
DROP TRIGGER IF EXISTS notify_contract_status_after_update ON public.contracts;
CREATE TRIGGER notify_contract_status_after_update
AFTER UPDATE OF status ON public.contracts
FOR EACH ROW EXECUTE FUNCTION app_private.notify_contract_status_change();

CREATE OR REPLACE FUNCTION app_private.notify_subscription_status_change()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE v_title text; v_body text;
BEGIN
  IF NEW.status IS NOT DISTINCT FROM OLD.status THEN RETURN NEW; END IF;
  CASE NEW.status
    WHEN 'active' THEN v_title:='تم تفعيل الاشتراك'; v_body:='تم تفعيل الاشتراك رقم '||NEW.subscription_number||'.';
    WHEN 'past_due' THEN v_title:='اشتراكك يحتاج إلى متابعة'; v_body:='يوجد مبلغ مستحق على الاشتراك رقم '||NEW.subscription_number||'.';
    WHEN 'paused' THEN v_title:='تم إيقاف الاشتراك مؤقتاً'; v_body:='تم إيقاف الاشتراك رقم '||NEW.subscription_number||' مؤقتاً.';
    WHEN 'cancelled' THEN v_title:='تم إلغاء الاشتراك'; v_body:='تم إلغاء الاشتراك رقم '||NEW.subscription_number||'.';
    WHEN 'expired' THEN v_title:='انتهى الاشتراك'; v_body:='انتهت صلاحية الاشتراك رقم '||NEW.subscription_number||'.';
    ELSE RETURN NEW;
  END CASE;
  PERFORM app_private.notify_customer(
    NEW.customer_user_id,NEW.organization_id,v_title,v_body,'subscription',NEW.id,
    '/portal/subscriptions/'||NEW.id::text,
    jsonb_build_object('subscription_number',NEW.subscription_number,'status',NEW.status)
  );
  RETURN NEW;
END;
$function$;
REVOKE ALL ON FUNCTION app_private.notify_subscription_status_change() FROM PUBLIC,anon,authenticated;
DROP TRIGGER IF EXISTS notify_subscription_status_after_update ON public.subscriptions;
CREATE TRIGGER notify_subscription_status_after_update
AFTER UPDATE OF status ON public.subscriptions
FOR EACH ROW EXECUTE FUNCTION app_private.notify_subscription_status_change();

-- Maintenance visits: customer-facing schedule/visit state notifications.
CREATE OR REPLACE FUNCTION app_private.notify_maintenance_visit_change()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE v_customer uuid; v_org uuid; v_contract_number text; v_title text; v_body text;
BEGIN
  IF TG_OP='UPDATE' AND NEW.status IS NOT DISTINCT FROM OLD.status
     AND NEW.scheduled_at IS NOT DISTINCT FROM OLD.scheduled_at THEN
    RETURN NEW;
  END IF;
  SELECT c.customer_user_id,c.organization_id,c.contract_number
  INTO v_customer,v_org,v_contract_number
  FROM public.maintenance_contracts c WHERE c.id=NEW.contract_id;
  CASE NEW.status
    WHEN 'scheduled' THEN v_title:='تم جدولة زيارة صيانة'; v_body:='تم جدولة زيارة الصيانة بتاريخ '||NEW.scheduled_at::text||'.';
    WHEN 'confirmed' THEN v_title:='تم تأكيد زيارة الصيانة'; v_body:='تم تأكيد زيارة الصيانة للعقد '||coalesce(v_contract_number,'')||'.';
    WHEN 'in_progress' THEN v_title:='بدأت زيارة الصيانة'; v_body:='بدأ الفني تنفيذ زيارة الصيانة.';
    WHEN 'completed' THEN v_title:='اكتملت زيارة الصيانة'; v_body:='اكتملت زيارة الصيانة ويمكنك مراجعة التقرير.';
    WHEN 'missed' THEN v_title:='تعذر تنفيذ زيارة الصيانة'; v_body:='تم تسجيل تعذر تنفيذ زيارة الصيانة.';
    WHEN 'cancelled' THEN v_title:='تم إلغاء زيارة الصيانة'; v_body:='تم إلغاء موعد زيارة الصيانة.';
    ELSE RETURN NEW;
  END CASE;
  PERFORM app_private.notify_customer(
    v_customer,v_org,v_title,v_body,'maintenance_visit',NEW.id,
    '/portal/maintenance/'||NEW.id::text,
    jsonb_build_object('visit_number',NEW.visit_number,'status',NEW.status)
  );
  RETURN NEW;
END;
$function$;
REVOKE ALL ON FUNCTION app_private.notify_maintenance_visit_change() FROM PUBLIC,anon,authenticated;
DROP TRIGGER IF EXISTS notify_maintenance_visit_after_change ON public.maintenance_visits;
CREATE TRIGGER notify_maintenance_visit_after_change
AFTER INSERT OR UPDATE OF status,scheduled_at ON public.maintenance_visits
FOR EACH ROW EXECUTE FUNCTION app_private.notify_maintenance_visit_change();

-- Secure read-state updates through RPC only; users cannot update notification rows directly.
CREATE OR REPLACE FUNCTION app_private.mark_notification_read_internal(p_notification_id uuid)
RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE v_rows integer;
BEGIN
  IF auth.uid() IS NULL THEN RAISE EXCEPTION 'Authentication is required' USING ERRCODE='28000'; END IF;
  UPDATE public.notifications
  SET read_at=coalesce(read_at,now())
  WHERE id=p_notification_id AND user_id=auth.uid();
  GET DIAGNOSTICS v_rows = ROW_COUNT;
  RETURN v_rows=1;
END;
$function$;
REVOKE ALL ON FUNCTION app_private.mark_notification_read_internal(uuid) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION app_private.mark_notification_read_internal(uuid) TO authenticated;

CREATE OR REPLACE FUNCTION public.mark_notification_read(p_notification_id uuid)
RETURNS boolean
LANGUAGE sql
SECURITY INVOKER
SET search_path TO ''
AS $function$
  SELECT app_private.mark_notification_read_internal(p_notification_id);
$function$;
REVOKE ALL ON FUNCTION public.mark_notification_read(uuid) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.mark_notification_read(uuid) TO authenticated;

CREATE OR REPLACE FUNCTION app_private.mark_all_notifications_read_internal()
RETURNS integer
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE v_rows integer;
BEGIN
  IF auth.uid() IS NULL THEN RAISE EXCEPTION 'Authentication is required' USING ERRCODE='28000'; END IF;
  UPDATE public.notifications
  SET read_at=coalesce(read_at,now())
  WHERE user_id=auth.uid() AND read_at IS NULL;
  GET DIAGNOSTICS v_rows = ROW_COUNT;
  RETURN v_rows;
END;
$function$;
REVOKE ALL ON FUNCTION app_private.mark_all_notifications_read_internal() FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION app_private.mark_all_notifications_read_internal() TO authenticated;

CREATE OR REPLACE FUNCTION public.mark_all_notifications_read()
RETURNS integer
LANGUAGE sql
SECURITY INVOKER
SET search_path TO ''
AS $function$
  SELECT app_private.mark_all_notifications_read_internal();
$function$;
REVOKE ALL ON FUNCTION public.mark_all_notifications_read() FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.mark_all_notifications_read() TO authenticated;

-- The inbox remains read-only except for these owner-checked RPCs.
REVOKE INSERT,UPDATE,DELETE ON public.notifications FROM PUBLIC,anon,authenticated;
GRANT SELECT ON public.notifications TO authenticated;
