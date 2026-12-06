\set ON_ERROR_STOP on

-- Public booking must not require anonymous table access.
DO $$
DECLARE
  v_table text;
  v_verb text;
BEGIN
  FOREACH v_table IN ARRAY ARRAY['appointments','businesses','clients','services','staff'] LOOP
    FOREACH v_verb IN ARRAY ARRAY['SELECT','INSERT','UPDATE','DELETE'] LOOP
      IF has_table_privilege('anon', format('public.%I', v_table), v_verb) THEN
        RAISE EXCEPTION 'anon unexpectedly has % on public.%', v_verb, v_table;
      END IF;
    END LOOP;
  END LOOP;

  IF NOT has_function_privilege('anon', 'public.get_public_booking_page(text)', 'EXECUTE') THEN
    RAISE EXCEPTION 'anon cannot execute public booking page projection';
  END IF;
  IF NOT has_function_privilege('anon', 'public.get_public_booking_availability(text,uuid,timestamptz,timestamptz,uuid)', 'EXECUTE') THEN
    RAISE EXCEPTION 'anon cannot execute public booking availability projection';
  END IF;
  IF NOT has_function_privilege('anon', 'public.book_appointment_by_slug(text,uuid,text,text,timestamptz,text,text,uuid)', 'EXECUTE') THEN
    RAISE EXCEPTION 'anon cannot execute canonical public booking write RPC';
  END IF;

  IF has_table_privilege('anon', 'public.invites', 'SELECT')
     OR has_table_privilege('authenticated', 'public.invites', 'SELECT') THEN
    RAISE EXCEPTION 'invite bearer tokens remain readable through direct table access';
  END IF;
  IF NOT has_function_privilege('authenticated', 'public.list_pending_invites(uuid)', 'EXECUTE')
     OR NOT has_function_privilege('authenticated', 'public.get_invite_join_url(uuid)', 'EXECUTE')
     OR NOT has_function_privilege('authenticated', 'public.queue_invite_email(uuid,text)', 'EXECUTE') THEN
    RAISE EXCEPTION 'authorised invitation RPCs are not executable by authenticated users';
  END IF;
  IF has_function_privilege('anon', 'public.list_pending_invites(uuid)', 'EXECUTE')
     OR has_function_privilege('anon', 'public.get_invite_join_url(uuid)', 'EXECUTE')
     OR has_function_privilege('anon', 'public.queue_invite_email(uuid,text)', 'EXECUTE') THEN
    RAISE EXCEPTION 'anonymous callers can invoke protected invitation RPCs';
  END IF;

  IF EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname = 'public'
      AND tablename IN ('appointments','clients','invites')
      AND policyname IN (
        'clients_public_update','clients_public_insert',
        'appointments_public_select_by_ref','appointments_public_insert',
        'Invites viewable by token or business','Owners/managers manage invites'
      )
  ) THEN
    RAISE EXCEPTION 'legacy anonymous booking table policies remain active';
  END IF;
END;
$$;

-- Invitation metadata/link/email RPCs must fail closed without an authenticated actor.
DO $$
BEGIN
  BEGIN
    PERFORM * FROM public.list_pending_invites(gen_random_uuid());
    RAISE EXCEPTION 'unauthenticated caller listed pending invitations';
  EXCEPTION WHEN SQLSTATE '42501' THEN NULL;
  END;
  BEGIN
    PERFORM public.get_invite_join_url(gen_random_uuid());
    RAISE EXCEPTION 'unauthenticated caller retrieved an invitation link';
  EXCEPTION WHEN SQLSTATE '42501' THEN NULL;
  END;
  BEGIN
    PERFORM public.queue_invite_email(gen_random_uuid(), 'nobody@example.invalid');
    RAISE EXCEPTION 'unauthenticated caller queued an invitation email';
  EXCEPTION WHEN SQLSTATE '42501' THEN NULL;
  END;
END;
$$;

-- The public page RPC returns no row for an unknown slug and does not fall back
-- to an arbitrary tenant.
DO $$
DECLARE v_count integer;
BEGIN
  SELECT count(*) INTO v_count
  FROM public.get_public_booking_page('__public_booking_security_test_missing__');
  IF v_count <> 0 THEN
    RAISE EXCEPTION 'unknown public booking slug returned tenant data';
  END IF;
END;
$$;

-- The availability projection rejects unbounded or malformed time windows.
DO $$
BEGIN
  BEGIN
    PERFORM * FROM public.get_public_booking_availability(
      '__public_booking_security_test_missing__',
      gen_random_uuid(),
      now(),
      now() + interval '27 hours',
      NULL
    );
    RAISE EXCEPTION 'availability RPC accepted a window wider than a calendar day';
  EXCEPTION WHEN SQLSTATE '22023' THEN
    NULL;
  END;
END;
$$;

SELECT 'public booking RPC security: passed' AS status;
