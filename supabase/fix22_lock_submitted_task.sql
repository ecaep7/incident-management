-- Fix #22: Khoa nhiem vu sau khi nop + chong xu ly AI trung lap
--
-- 1. submit_ticket_task: chi nop duoc 1 lan. Truoc day khong kiem tra trang thai, Handler goi API
--    truc tiep co the nop lai task da duyet / task cu da bi thay the -> ghi de ket qua va keo
--    ticket da Closed ve Pending Review.
-- 2. attachment: khong them tep vao task da nop (trigger, ap dung ca khi ghi bang service role
--    qua Edge Function upload-attachment). Edge Function cung kiem tra truoc khi tai tep len kho.
-- 3. ai_pending_alerts: danh dau "da nhan xu ly" (bang ai_claim) va bo qua dong dang bi khoa,
--    de hai luot chay n8n chong nhau khong lay cung mot canh bao. Nhan qua 10 phut ma chua co
--    ket qua thi coi nhu bo do (n8n loi giua chung) va duoc lay lai.
--
-- Chay toan bo file nay 1 lan trong Supabase > SQL Editor.

-- ============================================================
-- 1. Nop ket qua: chi mot lan
-- ============================================================
CREATE OR REPLACE FUNCTION public.submit_ticket_task(p_task_id integer, p_handler_description text)
 RETURNS TABLE(out_task_id integer, out_submitted_at timestamp without time zone, out_ticket_status character varying)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE
  v_ticket_id int;
  v_handler_id uuid;
  v_prev_submitted_at timestamptz;
  v_ticket_status varchar;
  v_submitted_at timestamp;
BEGIN
  -- Khoa dong task de hai lan bam nop cung luc khong cung lot qua buoc kiem tra
  SELECT ticket_id, handler_user_id, submitted_at INTO v_ticket_id, v_handler_id, v_prev_submitted_at
  FROM ticket_task WHERE task_id = p_task_id
  FOR UPDATE;

  IF v_ticket_id IS NULL THEN
    RAISE EXCEPTION 'TASK_NOT_FOUND';
  END IF;

  IF my_role() IS DISTINCT FROM 'Handler' THEN
    RAISE EXCEPTION 'NOT_AUTHORIZED';
  END IF;

  IF v_handler_id IS DISTINCT FROM auth.uid() THEN
    RAISE EXCEPTION 'NOT_YOUR_TASK';
  END IF;

  -- Da nop thi khong nop lai (bao gom task da duyet va task cu da bi giao lai cho nguoi khac,
  -- vi chi giao lai duoc sau khi task truoc da nop va bi danh gia khong dat)
  IF v_prev_submitted_at IS NOT NULL THEN
    RAISE EXCEPTION 'TASK_ALREADY_SUBMITTED: Nhiệm vụ này đã được nộp kết quả, không thể nộp lại';
  END IF;

  SELECT status INTO v_ticket_status FROM ticket WHERE ticket_id = v_ticket_id;
  IF v_ticket_status = 'Closed' THEN
    RAISE EXCEPTION 'TICKET_ALREADY_CLOSED: Ticket đã đóng, không thể nộp kết quả';
  END IF;

  UPDATE ticket_task
  SET handler_description = p_handler_description, submitted_at = now()
  WHERE task_id = p_task_id
  RETURNING submitted_at INTO v_submitted_at;

  UPDATE ticket SET status = 'Pending Review' WHERE ticket_id = v_ticket_id;

  RETURN QUERY SELECT p_task_id, v_submitted_at, 'Pending Review'::varchar;
END;
$function$;

-- ============================================================
-- 2. Tep dinh kem: khong them vao task da nop
-- ============================================================
CREATE OR REPLACE FUNCTION public.check_attachment_task_open()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
BEGIN
  IF NEW.entity_type = 'TASK' THEN
    IF NOT EXISTS (SELECT 1 FROM ticket_task WHERE task_id = NEW.entity_id) THEN
      RAISE EXCEPTION 'TASK_NOT_FOUND: Không tìm thấy nhiệm vụ để đính kèm' USING ERRCODE = 'check_violation';
    END IF;
    IF EXISTS (SELECT 1 FROM ticket_task WHERE task_id = NEW.entity_id AND submitted_at IS NOT NULL) THEN
      RAISE EXCEPTION 'TASK_ALREADY_SUBMITTED: Nhiệm vụ đã nộp kết quả, không thể thêm tệp' USING ERRCODE = 'check_violation';
    END IF;
  END IF;
  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS trg_attachment_task_open ON public.attachment;
CREATE TRIGGER trg_attachment_task_open BEFORE INSERT ON public.attachment
FOR EACH ROW EXECUTE FUNCTION public.check_attachment_task_open();

-- ============================================================
-- 3. AI: danh dau canh bao da duoc nhan xu ly
-- ============================================================
CREATE TABLE IF NOT EXISTS public.ai_claim (
  incident_id integer PRIMARY KEY REFERENCES public.incident_alert(incident_id) ON DELETE CASCADE,
  claimed_at  timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE public.ai_claim ENABLE ROW LEVEL SECURITY;   -- khong co policy: chi service role dung
REVOKE ALL ON public.ai_claim FROM anon, authenticated;

CREATE OR REPLACE FUNCTION public.ai_pending_alerts(p_limit integer DEFAULT 5)
RETURNS TABLE(
  incident_id integer, source_system varchar, device_ip varchar, severity_level varchar,
  alert_summary varchar, raw_payload text, received_at timestamptz,
  device_name varchar, devicetype_name varchar, device_location varchar,
  alerts_30d bigint, false_alerts_30d bigint, tickets_30d bigint
)
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path TO 'public'
AS $function$
BEGIN
  RETURN QUERY
  WITH picked AS (
    SELECT ia.incident_id
    FROM incident_alert ia
    WHERE ia.current_status IN ('NEW', 'Verifying')
      AND NOT EXISTS (SELECT 1 FROM ai_suggestion s WHERE s.incident_id = ia.incident_id AND s.status = 'OK')
      AND (SELECT count(*) FROM ai_suggestion s WHERE s.incident_id = ia.incident_id AND s.status = 'ERROR') < 3
      -- bo qua canh bao vua duoc mot luot khac nhan trong 10 phut
      -- (nhan duoc giai phong ngay khi n8n da luu ket qua OK/ERROR sau thoi diem nhan,
      --  de lan loi duoc thu lai o luot ke tiep thay vi phai cho het 10 phut)
      AND NOT EXISTS (SELECT 1 FROM ai_claim c WHERE c.incident_id = ia.incident_id
                        AND c.claimed_at > now() - interval '10 minutes'
                        AND NOT EXISTS (SELECT 1 FROM ai_suggestion s2
                                        WHERE s2.incident_id = c.incident_id AND s2.created_at >= c.claimed_at))
    ORDER BY ia.received_at ASC
    LIMIT LEAST(GREATEST(p_limit, 1), 20)
    FOR UPDATE OF ia SKIP LOCKED      -- luot chay song song bo qua dong dang bi luot nay giu
  ),
  claimed AS (
    INSERT INTO ai_claim (incident_id, claimed_at)
    SELECT p.incident_id, now() FROM picked p
    ON CONFLICT ON CONSTRAINT ai_claim_pkey DO UPDATE SET claimed_at = EXCLUDED.claimed_at
    RETURNING ai_claim.incident_id
  )
  SELECT
    ia.incident_id, ia.source_system, ia.device_ip, ia.severity_level, ia.alert_summary,
    ia.raw_payload, ia.received_at,
    d.device_name, dt.devicetype_name, d.location,
    (SELECT count(*) FROM incident_alert h
      WHERE h.device_ip = ia.device_ip AND h.incident_id <> ia.incident_id
        AND h.received_at >= now() - interval '30 days'),
    (SELECT count(*) FROM incident_alert h
      WHERE h.device_ip = ia.device_ip AND h.incident_id <> ia.incident_id
        AND h.received_at >= now() - interval '30 days' AND h.current_status = 'Closed_False'),
    (SELECT count(*) FROM incident_alert h
      WHERE h.device_ip = ia.device_ip AND h.incident_id <> ia.incident_id
        AND h.received_at >= now() - interval '30 days' AND h.current_status = 'Ticket_Created')
  FROM claimed c
  JOIN incident_alert ia ON ia.incident_id = c.incident_id
  LEFT JOIN device d ON d.management_ip = ia.device_ip
  LEFT JOIN devicetype dt ON dt.devicetype_id = d.devicetype_id
  ORDER BY ia.received_at ASC;
END;
$function$;

REVOKE EXECUTE ON FUNCTION public.ai_pending_alerts(integer) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.ai_pending_alerts(integer) TO service_role;
