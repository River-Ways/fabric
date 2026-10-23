# CL-12 — canonical contact and portal invitation SQL change proposal

**DRAFT / SOURCE-ONLY / NOT A MIGRATION / DO NOT APPLY DIRECTLY.**

Project: Avenize Supabase `kgsgqvatyleetyquffya`. Source compared with live `pg_get_functiondef` on 2026-10-23. Branch base: PR #594, `a363287574c45beaeae7f923ddb9fae15310acdb`. This document does not alter the reviewed 30-file plan, its per-file SHA-256, or production. The actual additive migration must be generated via `supabase migration new`, reviewed with strict object/role provenance, included in one integrated convergence manifest and executed ONLY after the PG17 rehearsal, CL-21 restore proof and owner production-write approval.

## Definitive canonical choices

`docs/data/AVENIZE_CANONICAL_DATA_MODEL.md` states `customers = contacts (no separate table)` (line 37) and forbids `customers` (line 64). Live PostgreSQL has `contacts` but not `customers`. Preserve the accepted `p_entity_type='customer'` API/stored discriminant, but resolve its identity against `public.contacts` in the **same business**. Do not create `customers` or silently remap to legacy `clients`.

`public.app_config` is absent, never defined by any migration, and is not an appropriate tenant row. The portal invite base is app configuration, enforced at the email Edge Function via `APP_URL` and HTTPS allowlisted host validation. Preserve the existing SQL RPC signature and authorization, but return the **relative** path `/portal/invite/<token>` from the SQL RPC rather than querying a nonexistent global relation. Do not add client-supplied base-url parameters or tenant-writable origin settings.

## SQL for review, not automatic application

The following two `CREATE OR REPLACE` definitions are **minimal changes to the existing live function bodies**, not replacements of privilege rules. The intended future migration must also assert that the original signatures exist and preserve owner, SEC\-URITY DEFINER, search_path and effective EXECUTE grants.

### 1. Meeting→CRM

```sql
-- SQL review proposal. Never execute directly against production.
CREATE OR REPLACE FUNCTION public.link_meeting_to_crm(
    p_meeting_id uuid,
    p_entity_type text,
    p_entity_id uuid
) RETURNS boolean
LANGUAGE plpgsql SECURITY DEFINER
SET search_path TO 'public', 'extensions', 'auth', 'storage', 'pg_temp'
AS $function$
DECLARE v_business uuid;
BEGIN
    SELECT business_id INTO v_business
    FROM public.meetings WHERE id = p_meeting_id;
    IF v_business IS NULL OR NOT EXISTS (
      SELECT 1 FROM public.get_current_staff() s
      WHERE s.business_id = v_business
    ) THEN RETURN FALSE; END IF;

    IF p_entity_type NOT IN ('lead','deal','contact','customer') THEN
      RETURN FALSE;
    END IF;
    IF p_entity_type='lead' AND NOT EXISTS (
      SELECT 1 FROM public.leads
      WHERE id=p_entity_id AND business_id=v_business
    ) THEN RETURN FALSE; END IF;
    IF p_entity_type='deal' AND NOT EXISTS (
      SELECT 1 FROM public.deals
      WHERE id=p_entity_id AND business_id=v_business
    ) THEN RETURN FALSE; END IF;
    IF p_entity_type='contact' AND NOT EXISTS (
      SELECT 1 FROM public.contacts
      WHERE id=p_entity_id AND business_id=v_business
    ) THEN RETURN FALSE; END IF;
    -- "customer" is a legacy API alias for the canonical contact entity.
    IF p_entity_type='customer' AND NOT EXISTS (
      SELECT 1 FROM public.contacts
      WHERE id=p_entity_id AND business_id=v_business
    ) THEN RETURN FALSE; END IF;

    UPDATE public.meetings SET
      related_entity_type=p_entity_type,
      related_entity_id=p_entity_id
    WHERE id=p_meeting_id;
    RETURN TRUE;
END;
$function$;
```

### 2. Portal invitation generator

```sql
-- SQL review proposal. Never execute directly against production.
CREATE OR REPLACE FUNCTION public.generate_portal_invitation(
    p_email text,
    p_name text DEFAULT NULL::text,
    p_can_view_invoices boolean DEFAULT true,
    p_can_view_quotes boolean DEFAULT true,
    p_can_view_projects boolean DEFAULT false,
    p_can_submit_tickets boolean DEFAULT true
) RETURNS TABLE(invitation_id uuid, token text, url text)
LANGUAGE plpgsql SECURITY DEFINER
SET search_path TO 'public', 'extensions', 'auth', 'storage', 'pg_temp'
AS $function$
DECLARE v_staff public.staff%ROWTYPE;
        v_invitation_id uuid;
        v_token text;
        v_url text;
BEGIN
  SELECT * INTO v_staff FROM public.staff
  WHERE user_id=auth.uid() AND coalesce(is_active,active,true)
  LIMIT 1;
  IF v_staff.id IS NULL OR v_staff.role NOT IN ('owner','admin','manager') THEN
    RAISE EXCEPTION 'Not authorized' USING ERRCODE='42501';
  END IF;
  IF p_email IS NULL OR btrim(p_email)='' THEN
    RAISE EXCEPTION 'Email required' USING ERRCODE='22023';
  END IF;
  v_token := encode(gen_random_bytes(32),'hex');
  INSERT INTO public.portal_invitations(
    id,business_id,email,name,token,can_view_invoices,
    can_view_quotes,can_view_projects,can_submit_tickets,created_by
  )
  VALUES(
    gen_random_uuid(),v_staff.business_id,lower(btrim(p_email)),
    p_name,v_token,p_can_view_invoices,p_can_view_quotes,
    p_can_view_projects,p_can_submit_tickets,v_staff.id
  ) RETURNING id INTO v_invitation_id;

  -- Edge email service builds an absolute URL from server APP_URL allowlist.
  -- SQL cannot trust per-tenant settings or client-provided arbitrary origins.
  v_url := '/portal/invite/' || v_token;
  RETURN QUERY SELECT v_invitation_id,v_token,v_url;
END;
$function$;
```

Both definitions deliberately retain existing `SECURITY DEFINER` behavior, signatures, role checks and membership checks; a future implementation must additionally verify *actual live ACL parity before/after* instead of granting EXECUTE to PUBLIC. Do **not** silently expand anonymous rights. A comment in SQL cannot replace a regression test.

## Frontend bug fixed on this draft branch

`src/pages/CustomerPortal.tsx` previously passed `invitation.id` from the RPC output, but the SQL RPC returns `invitation_id`. It also sent `base_url: window.location.origin`; the Edge Function rejects any field except `invitation_id` and independently computes its APP_URL origin. The frontend now sends only the correct key, derives copyable links from the canonical `https://app.avenize.com` origin, and keeps the established email-failed/manual-copy fallback.

**Route implementation prepared on this branch:** `src/App.tsx` now registers the public `/portal/invite/:token` path before NotFound, and `src/pages/PortalInvitation.tsx` invokes the existing anonymous `accept_portal_invitation(text)` RPC only when the customer explicitly clicks Accept. This prevents link previewers from automatically redeeming tokens. The RPC returns the accepted invitation UUID or NULL; the UI handles invalid/expired/used links without exposing token text. Source regression tests now distinguish the create RPC's `invitation_id` from the resend row's `id`, and compare the UI origin with the sender's default `APP_URL` (not an actual production environment value).

**Customer portal activation remains unproved:** the live `get_portal_invitation(text)` and `create_portal_session(uuid)` are not anonymous-callable. `accept_portal_invitation(text)` only marks the invitation accepted and **does not create a portal session**. The source-only route therefore prepares user-confirmed acceptance, not full authenticated portal access. A separately reviewed token-session design, deployment, production `APP_URL` alignment, replay protection, and browser E2E tests are required before claiming portal onboarding complete.

## Required PG17 production-shaped acceptance tests

1. Existing same-business active staff member with allowed role creates an invitation; one row, correct business/staff IDs, `invitation_id` key, 64-character random token, relative `/portal/invite/<token>` URL.
2. No login, inactive staff, wrong tenant and disallowed role fail with **no invitation row**; no wide grant or search_path privilege escalation.
3. Service rejects requests containing `base_url`, credentials or any unknown field; email link uses allowlisted APP_URL, never sender-controlled Host/Origin.
4. Meeting link with `p_entity_type='customer'` succeeds only for an existing same-business `contacts.id`; non-existent and cross-business IDs fail. `lead`, `deal`, and `contact` behavior remains unchanged. The stored legacy discriminant remains compatible with consumers.
5. Compare pre-/post-`pg_proc.proacl`, ownership, `prosecdef`, SECURITY INVOKER / DEFINER and existing RLS policies. No `customers` or `app_config` relation is created.
6. End-to-end load and acceptance of `/portal/invite/:token` at the configured application domain, including expiry/revocation and replay negative tests. Confirm actual email delivery and logging.
7. Run these controls within the **single checksum-pinned CL-12 candidate**, after integrating #602 audit, #604 tenant authorization, finance P0 and broader 100-object identity scope. CL-21 encrypted independent backup/restore is still a prerequisite to production apply. Real Paystack payment remains **LAST**.

**Final: CL-12 OPEN P0; CL-21 OPEN P1; ads NO-GO. No production DDL/DML, grants, migrations or deploys performed.**
