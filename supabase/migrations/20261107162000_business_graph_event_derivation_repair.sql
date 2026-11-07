-- Restore business-graph event derivation and cover current CRM/project events.
-- Additive only: no source business records are changed. Historical graph edges
-- are rebuilt from already-recorded events using the idempotent link_entities RPC.
-- This migration is staged in the feature branch and has NOT been applied live.

CREATE OR REPLACE FUNCTION public.handler_derive_relationships(p_event_id UUID)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, extensions, auth, storage, pg_temp
AS $function$
DECLARE
  ev RECORD;
  v_deal_id UUID;
  v_invoice_id UUID;
  v_staff_id UUID;
  v_customer_id UUID;
  v_payment_id UUID;
  v_name TEXT;
  v_owner_id UUID;
  v_project_id UUID;
  v_assignee_id UUID;
  v_rel JSONB;
  i INTEGER;
BEGIN
  SELECT * INTO ev FROM public.business_events WHERE id = p_event_id;
  IF NOT FOUND THEN RETURN; END IF;

  BEGIN
    IF ev.event_type = 'DealWon' THEN
      SELECT id, owner_id INTO v_deal_id, v_owner_id
      FROM public.deals
      WHERE id = ev.entity_id AND business_id = ev.business_id;
      v_name := COALESCE(ev.payload->>'name', ev.payload->>'customer', ev.payload->>'client');

      IF v_deal_id IS NOT NULL THEN
        -- Prefer the direct contact.deal_id relationship; use a name match only
        -- as a lower-confidence fallback when the direct relation is absent.
        SELECT id INTO v_customer_id
        FROM public.contacts
        WHERE business_id = ev.business_id AND deal_id = v_deal_id
        ORDER BY updated_at DESC LIMIT 1;
        IF v_customer_id IS NULL AND v_name IS NOT NULL THEN
          SELECT id INTO v_customer_id
          FROM public.contacts
          WHERE business_id = ev.business_id AND name ILIKE v_name
          ORDER BY updated_at DESC LIMIT 1;
        END IF;
        IF v_customer_id IS NOT NULL THEN
          PERFORM public.link_entities(ev.business_id, 'deal', v_deal_id, 'for_customer',
            'customer', v_customer_id, 'derived',
            CASE WHEN EXISTS (
              SELECT 1 FROM public.contacts
              WHERE id = v_customer_id AND business_id = ev.business_id AND deal_id = v_deal_id
            ) THEN 1.0 ELSE 0.8 END,
            jsonb_build_object('source_event_id', ev.id, 'derivation', 'deal contact foreign key or name fallback'));
        END IF;
      END IF;

      IF v_deal_id IS NOT NULL THEN
        IF v_owner_id IS NOT NULL AND EXISTS (
          SELECT 1 FROM public.staff
          WHERE id = v_owner_id AND business_id = ev.business_id
        ) THEN
          PERFORM public.link_entities(ev.business_id, 'deal', v_deal_id, 'owned_by',
            'staff', v_owner_id, 'derived', 1.0,
            jsonb_build_object('source_event_id', ev.id, 'derivation', 'deal owner foreign key'));
        END IF;

        FOR v_invoice_id IN
          SELECT id FROM public.invoices
          WHERE business_id = ev.business_id AND deal_id = v_deal_id
        LOOP
          PERFORM public.link_entities(ev.business_id, 'deal', v_deal_id, 'created_invoice',
            'invoice', v_invoice_id, 'derived', 1.0,
            jsonb_build_object('source_event_id', ev.id, 'derivation', 'invoice deal foreign key'));
          IF v_customer_id IS NOT NULL THEN
            PERFORM public.link_entities(ev.business_id, 'invoice', v_invoice_id, 'for_customer',
              'customer', v_customer_id, 'derived', 1.0,
              jsonb_build_object('source_event_id', ev.id, 'derivation', 'invoice deal/customer chain'));
          END IF;
        END LOOP;
      END IF;

    ELSIF ev.event_type = 'PaymentReceived' THEN
      v_invoice_id := ev.entity_id;
      IF v_invoice_id IS NOT NULL THEN
        SELECT deal_id INTO v_deal_id
        FROM public.invoices
        WHERE id = v_invoice_id AND business_id = ev.business_id;
        IF v_deal_id IS NOT NULL THEN
          SELECT id INTO v_customer_id
          FROM public.contacts
          WHERE business_id = ev.business_id AND deal_id = v_deal_id
          ORDER BY updated_at DESC LIMIT 1;
          IF v_customer_id IS NOT NULL THEN
            PERFORM public.link_entities(ev.business_id, 'invoice', v_invoice_id, 'for_customer',
              'customer', v_customer_id, 'derived', 1.0,
              jsonb_build_object('source_event_id', ev.id, 'derivation', 'invoice deal/customer foreign-key chain'));
          END IF;
        END IF;
        FOR v_payment_id IN
          SELECT id FROM public.payments
          WHERE invoice_id = v_invoice_id AND business_id = ev.business_id
        LOOP
          PERFORM public.link_entities(ev.business_id, 'invoice', v_invoice_id, 'received_payment',
            'payment', v_payment_id, 'derived', 1.0,
            jsonb_build_object('source_event_id', ev.id, 'derivation', 'payment invoice foreign key'));
        END LOOP;
      END IF;

    ELSIF ev.event_type = 'EmployeeJoined' THEN
      v_staff_id := ev.entity_id;
      IF v_staff_id IS NOT NULL AND EXISTS (
        SELECT 1 FROM public.staff
        WHERE id = v_staff_id AND business_id = ev.business_id
      ) THEN
        PERFORM public.link_entities(ev.business_id, 'staff', v_staff_id, 'member_of',
          'business', ev.business_id, 'derived', 1.0,
          jsonb_build_object('source_event_id', ev.id, 'derivation', 'staff business membership'));
      END IF;

    ELSIF ev.event_type = 'lead_created' THEN
      IF ev.entity_id IS NOT NULL THEN
        SELECT assigned_to INTO v_owner_id
        FROM public.leads
        WHERE id = ev.entity_id AND business_id = ev.business_id;
        IF v_owner_id IS NOT NULL AND EXISTS (
          SELECT 1 FROM public.staff
          WHERE id = v_owner_id AND business_id = ev.business_id
        ) THEN
          PERFORM public.link_entities(ev.business_id, 'lead', ev.entity_id, 'assigned_to',
            'staff', v_owner_id, 'derived', 1.0,
            jsonb_build_object('source_event_id', ev.id, 'derivation', 'lead assigned_to foreign key'));
        END IF;
      END IF;

    ELSIF ev.event_type = 'task_created' THEN
      IF ev.entity_id IS NOT NULL THEN
        SELECT project_id, assignee_id INTO v_project_id, v_assignee_id
        FROM public.tasks
        WHERE id = ev.entity_id AND business_id = ev.business_id;
        IF v_project_id IS NOT NULL AND EXISTS (
          SELECT 1 FROM public.projects
          WHERE id = v_project_id AND business_id = ev.business_id
        ) THEN
          PERFORM public.link_entities(ev.business_id, 'task', ev.entity_id, 'belongs_to_project',
            'project', v_project_id, 'derived', 1.0,
            jsonb_build_object('source_event_id', ev.id, 'derivation', 'task project foreign key'));
        END IF;
        IF v_assignee_id IS NOT NULL AND EXISTS (
          SELECT 1 FROM public.staff
          WHERE id = v_assignee_id AND business_id = ev.business_id
        ) THEN
          PERFORM public.link_entities(ev.business_id, 'task', ev.entity_id, 'assigned_to',
            'staff', v_assignee_id, 'derived', 1.0,
            jsonb_build_object('source_event_id', ev.id, 'derivation', 'task assignee foreign key'));
        END IF;
      END IF;
    END IF;

    -- Generic event links are accepted only when the event producer explicitly
    -- supplies typed related_entities with UUID identifiers.
    IF ev.related_entities IS NOT NULL
       AND jsonb_typeof(ev.related_entities) = 'array'
       AND ev.entity_id IS NOT NULL
       AND jsonb_array_length(ev.related_entities) > 0 THEN
      FOR i IN 0..jsonb_array_length(ev.related_entities) - 1 LOOP
        v_rel := ev.related_entities->i;
        IF (v_rel->>'id') ~* '^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$'
           AND NULLIF(v_rel->>'type', '') IS NOT NULL THEN
          PERFORM public.link_entities(
            ev.business_id,
            ev.entity_type,
            ev.entity_id,
            COALESCE(NULLIF(v_rel->>'relationship', ''), ev.event_type),
            v_rel->>'type',
            (v_rel->>'id')::UUID,
            'derived',
            NULL,
            jsonb_build_object('source_event_id', ev.id, 'derivation', 'explicit related_entities')
          );
        END IF;
      END LOOP;
    END IF;

  EXCEPTION WHEN OTHERS THEN
    UPDATE public.business_events
    SET processing_error = COALESCE(processing_error, '') ||
      ' derive_relationships: ' || SQLERRM || E'\\n'
    WHERE id = p_event_id;
  END;
END;
$function$;

-- The handler is internal to the event dispatcher, never a client RPC.
REVOKE ALL ON FUNCTION public.handler_derive_relationships(UUID)
  FROM PUBLIC, anon, authenticated;

INSERT INTO public.business_event_handlers (event_type, handler_fn, run_order, is_active, description)
VALUES
  ('DealWon', 'handler_derive_relationships', 6, TRUE, 'Derive deal, customer, owner and invoice graph edges'),
  ('PaymentReceived', 'handler_derive_relationships', 6, TRUE, 'Derive invoice and payment graph edges'),
  ('EmployeeJoined', 'handler_derive_relationships', 6, TRUE, 'Derive staff membership graph edge'),
  ('lead_created', 'handler_derive_relationships', 6, TRUE, 'Derive lead assignment graph edge'),
  ('task_created', 'handler_derive_relationships', 6, TRUE, 'Derive task project and assignee graph edges')
ON CONFLICT (event_type, handler_fn) DO UPDATE
SET run_order = EXCLUDED.run_order,
    is_active = TRUE,
    description = EXCLUDED.description;
