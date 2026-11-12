-- Quick-capture target-row RPCs must authorize against the row's own business.
BEGIN;
DO $$
DECLARE f record; d text;
BEGIN
  FOR f IN SELECT * FROM (VALUES
    ('public.finalize_capture_attachment(uuid,bigint,integer,integer,integer)'::regprocedure),
    ('public.generate_capture_attachment_url(uuid)'::regprocedure),
    ('public.link_capture_to_event(uuid,uuid)'::regprocedure),
    ('public.link_capture_to_entity(uuid,text,uuid)'::regprocedure),
    ('public.save_capture_transcript(uuid,text)'::regprocedure),
    ('public.save_capture_ocr(uuid,jsonb)'::regprocedure),
    ('public.list_capture_attachments(uuid,integer)'::regprocedure),
    ('public.delete_capture_attachment(uuid)'::regprocedure)
  ) AS x(proc)
  LOOP
    SELECT pg_get_functiondef(f.proc) INTO d;
    IF position('auth.uid()' IN d)=0 OR position('business_id' IN d)=0
       OR position('s.is_active IS TRUE' IN d)=0 OR position('s.active IS TRUE' IN d)=0 THEN
      RAISE EXCEPTION 'Target-row active-tenant authorization missing in %',f.proc;
    END IF;
    IF NOT has_function_privilege('authenticated',f.proc,'EXECUTE')
       OR has_function_privilege('anon',f.proc,'EXECUTE') THEN
      RAISE EXCEPTION 'Incorrect grants for %',f.proc;
    END IF;
  END LOOP;
  IF position('public.deals' IN pg_get_functiondef('public.link_capture_to_entity(uuid,text,uuid)'::regprocedure))=0
     OR position('public.invoices' IN pg_get_functiondef('public.link_capture_to_entity(uuid,text,uuid)'::regprocedure))=0
     OR position('public.products' IN pg_get_functiondef('public.link_capture_to_entity(uuid,text,uuid)'::regprocedure))=0
     OR position('ELSE' IN pg_get_functiondef('public.link_capture_to_entity(uuid,text,uuid)'::regprocedure))=0 THEN
    RAISE EXCEPTION 'Entity links must resolve an allowlisted target in the attachment tenant';
  END IF;
  IF position('v_attachment.staff_id' IN pg_get_functiondef(
       'public.finalize_capture_attachment(uuid,bigint,integer,integer,integer)'::regprocedure))=0 THEN
    RAISE EXCEPTION 'Pending upload finalization no longer enforces original-uploader ownership';
  END IF;
  IF position('p_event_id IS NULL' IN pg_get_functiondef(
       'public.list_capture_attachments(uuid,integer)'::regprocedure))=0 THEN
    RAISE EXCEPTION 'Event attachment listing must require a target event';
  END IF;
END;
$$;
ROLLBACK;
