#!/usr/bin/env python3
"""Production governance certification.

Live certification is fail-closed. It proves the deployed governance surface,
authenticated production identity, release gate and security track. Public
Supabase URL/publishable key may be self-calibrated from the deployed app;
private credentials are never discovered from the frontend. When no dedicated
E2E identity is configured, a disposable confirmed identity is provisioned
only with a server-side service key and temporarily added to the Riverways
operator allowlist for the governance probe, then removed before exit.
"""
from __future__ import annotations
import base64, hashlib, hmac, json, os, struct, subprocess, time
from pathlib import Path
import urllib.request
HTTP_OPENER = urllib.request.build_opener(urllib.request.HTTPHandler(), urllib.request.HTTPSHandler())
ROOT = Path(__file__).resolve().parent.parent.parent
ENV_URL = os.environ.get("SUPABASE_URL", "").rstrip("/")
ENV_KEY = os.environ.get("SUPABASE_KEY", "") or os.environ.get("SUPABASE_ANON_KEY", "")
SERVICE_KEY = os.environ.get("SUPABASE_SERVICE_ROLE_KEY", "")
E2E_EMAIL = os.environ.get("E2E_EMAIL", "")
E2E_PASSWORD = os.environ.get("E2E_PASSWORD", "")
APP_URL = os.environ.get("APP_URL", "https://app.avenize.com").rstrip("/")
REQUIRE_LIVE = os.environ.get("REQUIRE_LIVE", "1").lower() in {"1", "true", "yes"}
REPORT_PATH = ROOT / "governance" / "reports" / "production-certification.json"
TEMP_USER_ID = ""
TEMP_EMAIL = ""
TEMP_ADMIN = False
TEMP_PROVISIONING_UNCERTAIN = False

def http_probe(base: str, key: str, endpoint: str, method: str = "GET", body: bytes | None = None, bearer: str | None = None):
    import urllib.error
    headers = {"apikey": key, "Authorization": f"Bearer {bearer or key}"}
    if body is not None: headers["Content-Type"] = "application/json"
    req = urllib.request.Request(base + endpoint, headers=headers, method=method, data=body)
    try:
        with HTTP_OPENER.open(req, timeout=20) as resp: return resp.status, resp.read().decode("utf-8", errors="replace")
    except urllib.error.HTTPError as e: return e.code, e.read().decode("utf-8", errors="replace")
    except Exception as e: return None, str(e)

def ensure_e2e_identity(base: str) -> tuple[str, str, str]:
    global TEMP_USER_ID, TEMP_EMAIL, TEMP_ADMIN, TEMP_PROVISIONING_UNCERTAIN
    if E2E_EMAIL and E2E_PASSWORD: return E2E_EMAIL, E2E_PASSWORD, "dedicated"
    if not SERVICE_KEY: return "", "", "E2E credentials unavailable and no service key is configured"
    stamp = str(int(time.time())); email = f"avenize-cert-{stamp}@example.com"; password = f"Cert!{stamp}aZ#x"
    payload = json.dumps({"email": email, "password": password, "email_confirm": True, "user_metadata": {"source": "production_certification"}}).encode()
    # A timeout or server error can occur after Auth created the user. Until a
    # recoverable user ID is received, cleanup cannot safely target that identity.
    TEMP_PROVISIONING_UNCERTAIN = True
    code, body = http_probe(base, SERVICE_KEY, "/auth/v1/admin/users", "POST", payload, SERVICE_KEY)
    if code not in (200, 201):
        if isinstance(code, int) and 400 <= code < 500:
            TEMP_PROVISIONING_UNCERTAIN = False
        return "", "", f"disposable E2E provisioning failed (HTTP {code})"
    try:
        provisioned = json.loads(body)
        TEMP_USER_ID = provisioned.get("id", "") if isinstance(provisioned, dict) else ""
    except (json.JSONDecodeError, TypeError):
        TEMP_USER_ID = ""
    if not isinstance(TEMP_USER_ID, str) or not TEMP_USER_ID:
        TEMP_USER_ID = ""
        return "", "", "disposable E2E provisioning returned no user id; outcome uncertain, manual reconciliation required"
    TEMP_PROVISIONING_UNCERTAIN = False
    TEMP_EMAIL = email
    # Mark the roster entry as potentially active before the network call:
    # a timeout can occur after the server committed the activation.
    TEMP_ADMIN = True
    admin_code, _ = http_probe(base, SERVICE_KEY, "/rest/v1/rpc/control_plane_set_riverways_admin", "POST", json.dumps({"p_user_id": TEMP_USER_ID, "p_active": True}).encode(), SERVICE_KEY)
    if admin_code not in (200, 201):
        cleanup_errors = cleanup_e2e_identity(base)
        detail = f"temporary Riverways admin provisioning failed (HTTP {admin_code})"
        if cleanup_errors:
            detail += "; cleanup: " + "; ".join(cleanup_errors)
        return "", "", detail
    return email, password, "disposable-admin"

def cleanup_e2e_identity(base: str) -> list[str]:
    """Deactivate and delete a disposable probe identity; report failed cleanup actions."""
    global TEMP_USER_ID, TEMP_EMAIL, TEMP_ADMIN, TEMP_PROVISIONING_UNCERTAIN
    if not TEMP_USER_ID:
        if TEMP_PROVISIONING_UNCERTAIN:
            return ["disposable Auth provisioning may have succeeded but returned no recoverable user ID; manual reconciliation required"]
        return []
    if not SERVICE_KEY:
        return ["service-role credential unavailable; disposable certification identity could not be cleaned up"]

    errors: list[str] = []
    user_id = TEMP_USER_ID
    if TEMP_ADMIN:
        code, _ = http_probe(
            base, SERVICE_KEY, "/rest/v1/rpc/control_plane_set_riverways_admin", "POST",
            json.dumps({"p_user_id": user_id, "p_active": False}).encode(), SERVICE_KEY)
        if code in (200, 204):
            TEMP_ADMIN = False

    delete_code, _ = http_probe(
        base, SERVICE_KEY, f"/auth/v1/admin/users/{user_id}", "DELETE", None, SERVICE_KEY)
    if delete_code not in (200, 204):
        delete_code, _ = http_probe(
            base, SERVICE_KEY, f"/auth/v1/admin/users/{user_id}", "DELETE", None, SERVICE_KEY)

    if delete_code in (200, 204, 404):
        # HTTP 404 is idempotent success: the Auth identity is already absent.
        if TEMP_ADMIN:
            code, _ = http_probe(
                base, SERVICE_KEY, "/rest/v1/rpc/control_plane_set_riverways_admin", "POST",
                json.dumps({"p_user_id": user_id, "p_active": False}).encode(), SERVICE_KEY)
            if code in (200, 204):
                TEMP_ADMIN = False
            else:
                errors.append("Auth user is absent, but its River Ways operator roster entry could not be deactivated")
        if not TEMP_ADMIN:
            TEMP_USER_ID = ""
            TEMP_EMAIL = ""
            TEMP_PROVISIONING_UNCERTAIN = False
    else:
        errors.append(f"disposable Auth user deletion failed (HTTP {delete_code}); operator was {'deactivated' if not TEMP_ADMIN else 'not confirmed deactivated'}")
    return errors

def totp_code(secret: str, at: float | None = None) -> str:
    """Generate a six-digit RFC 6238 TOTP code without logging or persisting the secret."""
    if not isinstance(secret, str):
        raise ValueError("TOTP secret must be text")
    normalized = "".join(secret.split()).upper()
    if not normalized:
        raise ValueError("TOTP secret must not be empty")
    key = base64.b32decode(normalized + "=" * ((8 - len(normalized) % 8) % 8))
    if not key:
        raise ValueError("TOTP secret decoded to an empty key")
    counter = int((time.time() if at is None else at) // 30)
    digest = hmac.new(key, struct.pack(">Q", counter), hashlib.sha1).digest()
    offset = digest[-1] & 0x0F
    binary = struct.unpack(">I", digest[offset:offset + 4])[0] & 0x7FFFFFFF
    return f"{binary % 1_000_000:06d}"


def jwt_claims_without_verification(token: str) -> dict:
    """Read claims from an Auth-issued JWT for assurance-level assertions only.

    This does not validate the signature; Supabase Auth validates the session on
    every protected request. It prevents this probe from calling a token AAL2
    merely because the factor verification endpoint returned HTTP 200.
    """
    try:
        parts = token.split(".")
        if len(parts) != 3:
            return {}
        payload = parts[1]
        payload += "=" * ((4 - len(payload) % 4) % 4)
        claims = json.loads(base64.urlsafe_b64decode(payload.encode("ascii")))
        return claims if isinstance(claims, dict) else {}
    except (ValueError, UnicodeError, json.JSONDecodeError):
        return {}


def verify_totp_factor(base: str, key: str, access_token: str, factor_id: str, secret: str) -> tuple[str, str]:
    challenge_code, challenge_body = http_probe(
        base, key, f"/auth/v1/factors/{factor_id}/challenge", "POST", b"{}", access_token)
    if challenge_code != 200:
        return "", f"MFA challenge failed (HTTP {challenge_code})"
    try:
        challenge = json.loads(challenge_body)
        challenge_id = challenge.get("id", "") if isinstance(challenge, dict) else ""
    except (json.JSONDecodeError, TypeError):
        challenge_id = ""
    if not isinstance(challenge_id, str) or not challenge_id:
        return "", "MFA challenge returned no challenge id"
    try:
        code = totp_code(secret)
    except (ValueError, TypeError):
        return "", "MFA TOTP secret is invalid"
    verify_payload = json.dumps({
        "challenge_id": challenge_id,
        "code": code,
    }).encode()
    verify_code, verify_body = http_probe(
        base, key, f"/auth/v1/factors/{factor_id}/verify", "POST", verify_payload, access_token)
    if verify_code != 200:
        return "", f"MFA verification failed (HTTP {verify_code})"
    try:
        verification = json.loads(verify_body)
        elevated_token = verification.get("access_token", "") if isinstance(verification, dict) else ""
    except (json.JSONDecodeError, TypeError):
        elevated_token = ""
    if not isinstance(elevated_token, str) or not elevated_token:
        return "", "MFA verification returned no elevated session"
    claims = jwt_claims_without_verification(elevated_token)
    original_claims = jwt_claims_without_verification(access_token)
    original_subject = original_claims.get("sub")
    if claims.get("aal") != "aal2":
        return "", "MFA verification did not return a session asserting aal2"
    if not isinstance(original_subject, str) or not original_subject:
        return "", "pre-MFA session has no verifiable subject"
    if claims.get("sub") != original_subject:
        return "", "MFA verification returned a session for an unexpected subject"
    return elevated_token, "verified TOTP (server-issued aal2 session)"


def authenticate_admin(base: str, key: str) -> tuple[str, str]:
    email, password, source = ensure_e2e_identity(base)
    if not email or not password: return "", source
    payload = json.dumps({"email": email, "password": password}).encode()
    code, body = http_probe(base, key, "/auth/v1/token?grant_type=password", "POST", payload)
    if code != 200: return "", f"authentication failed (HTTP {code})"
    try:
        auth_response = json.loads(body)
        token = auth_response.get("access_token", "") if isinstance(auth_response, dict) else ""
    except (json.JSONDecodeError, TypeError):
        token = ""
    if not isinstance(token, str) or not token:
        return "", "authentication returned no access token"

    if source == "disposable-admin":
        # This disposable identity is created solely for this probe. Enrol a
        # short-lived TOTP factor, prove possession, and keep its secret in
        # memory only. Cleanup deletes the disposable user and factor.
        enroll_payload = json.dumps({
            "factor_type": "totp",
            "friendly_name": "Avenize disposable certification probe",
        }).encode()
        enroll_code, enroll_body = http_probe(
            base, key, "/auth/v1/factors", "POST", enroll_payload, token)
        if enroll_code != 200:
            return "", f"disposable MFA enrollment failed (HTTP {enroll_code})"
        try:
            enrollment = json.loads(enroll_body)
            totp_details = enrollment.get("totp", {}) if isinstance(enrollment, dict) else {}
            factor_id = enrollment.get("id", "") if isinstance(enrollment, dict) else ""
            secret = totp_details.get("secret", "") if isinstance(totp_details, dict) else ""
        except (json.JSONDecodeError, TypeError):
            factor_id, secret = "", ""
        if not isinstance(factor_id, str) or not factor_id or not isinstance(secret, str) or not secret:
            return "", "disposable MFA enrollment returned incomplete factor data"
        elevated, status = verify_totp_factor(base, key, token, factor_id, secret)
        return elevated, status if elevated else status

    # Dedicated certification identities must bring their own protected TOTP
    # secret through the CI secret store. Never silently bypass the AAL2 gate.
    secret = os.environ.get("E2E_TOTP_SECRET", "")
    if not secret:
        return "", "dedicated certification identity requires E2E_TOTP_SECRET for MFA"
    factors_code, factors_body = http_probe(base, key, "/auth/v1/factors", "GET", None, token)
    if factors_code != 200:
        return "", f"dedicated MFA factor lookup failed (HTTP {factors_code})"
    try:
        factors = json.loads(factors_body)
        available = factors.get("totp", []) if isinstance(factors, dict) else []
        if not isinstance(available, list):
            available = []
        factor_id = next((factor.get("id", "") for factor in available
                          if isinstance(factor, dict) and factor.get("status") == "verified"
                          and isinstance(factor.get("id"), str) and factor.get("id")), "")
    except (json.JSONDecodeError, TypeError, AttributeError):
        factor_id = ""
    if not factor_id:
        return "", "dedicated certification identity has no verified TOTP factor"
    return verify_totp_factor(base, key, token, factor_id, secret)

def self_calibrate() -> tuple[str, str]:
    if ENV_URL and ENV_KEY: return ENV_URL, ENV_KEY
    try:
        idx = subprocess.run(["curl", "-fsSL", APP_URL + "/"], capture_output=True, text=True, timeout=20).stdout
        import re
        bundle = re.search(r"/assets/[A-Za-z0-9_\-]+\.js", idx)
        if bundle:
            js = subprocess.run(["curl", "-fsSL", APP_URL + bundle.group(0)], capture_output=True, text=True, timeout=20).stdout
            url_target = (re.search(r"https://[0-9a-z]+\.supabase\.co", js) or [""])[0]
            key_target = (re.search(r"sb_(?:publishable|anon)_[A-Za-z0-9_\-]+", js) or [""])[0]
            if url_target and key_target: return url_target.rstrip("/"), key_target
    except Exception: pass
    return "", ""

GOVERNANCE_TARGETS = {"tables": ["governance_events", "governance_incidents", "autonomy_actions", "governance_audit_log", "human_decisions", "governance_reports"], "rpcs": ["governance_overview", "transition_incident", "decide_human_decision"]}

def _run_certification(base: str, key: str) -> int:
    print("Certification target:", base if base else "(not configured)")
    rows=[]; ok_total=0; expected=len(GOVERNANCE_TARGETS["tables"])+len(GOVERNANCE_TARGETS["rpcs"])
    schema_key = SERVICE_KEY or key
    for table in GOVERNANCE_TARGETS["tables"]:
        code, _ = http_probe(base, schema_key, f"/rest/v1/{table}?select=*&limit=0") if base and schema_key else (None, "")
        ok = code == 200; rows.append({"object":table,"kind":"table","http":code,"pass":ok}); ok_total += int(ok)
    for rpc in GOVERNANCE_TARGETS["rpcs"]:
        code, _ = http_probe(base, schema_key, f"/rest/v1/rpc/{rpc}", "POST", b"{}") if base and schema_key else (None, "")
        ok = code in (200,400,401,403); rows.append({"object":rpc,"kind":"rpc","http":code,"pass":ok}); ok_total += int(ok)
    auth_token, auth_status = authenticate_admin(base,key) if base and key else ("", "live credentials unavailable")
    gov_code=gov_body=health_code=health_body=None
    if auth_token:
        gov_code,gov_body=http_probe(base,key,"/rest/v1/rpc/governance_overview","POST",b"{}",auth_token)
        health_code,health_body=http_probe(base,key,"/rest/v1/rpc/governance_self_health","POST",b"{}",auth_token)
    try: gov_json=json.loads(gov_body or "{}")
    except json.JSONDecodeError: gov_json={}
    try: health_json=json.loads(health_body or "{}")
    except json.JSONDecodeError: health_json={}
    governance_auth_pass=bool(auth_token and gov_code==200 and gov_json.get("authorized") is True and health_code==200 and health_json.get("authorized") is True and health_json.get("status")=="healthy")
    if not base or not key:
        release_pass=False; release_out="Live Supabase URL/publishable key unavailable."
    else:
        try:
            proc=subprocess.run(["bash",str(ROOT/"scripts/verify-production.sh")],capture_output=True,text=True,env={**os.environ,"APP_URL":APP_URL,"SUPABASE_URL":base,"SUPABASE_KEY":key},timeout=900)
            release_pass=proc.returncode==0; release_out=proc.stdout+proc.stderr
        except Exception as e: release_pass=False; release_out=f"error: {e}"
    rls_plan_path=ROOT/"governance"/"rls_remediation_plan.json"; rls_track={"status":"unknown","blocking":True}
    if rls_plan_path.exists():
        rls_plan=json.loads(rls_plan_path.read_text(encoding="utf-8")); rls_status=rls_plan.get("status"); unresolved=sum(rls_plan.get("summary",{}).get(k,0) for k in ("FIX_NOW","FIX_WITH_MIGRATION")); rls_track={"status":rls_status,"unresolved":unresolved,"blocking":rls_status=="blocked" or unresolved>0}
    governance_schema_pass=bool(base and schema_key and ok_total==expected); migration_pass=governance_schema_pass and release_pass; security_pass=not rls_track["blocking"]
    verdict="PASS" if migration_pass and security_pass and governance_auth_pass else "BLOCKED"
    report={"verdict":verdict,"require_live":REQUIRE_LIVE,"governance_schema":{"expected":expected,"ok":ok_total,"rows":rows,"pass":governance_schema_pass},"governance_authenticated":{"status":auth_status,"overview_http":gov_code,"overview_authorized":gov_json.get("authorized") is True,"self_health_http":health_code,"self_health_status":health_json.get("status"),"pass":governance_auth_pass},"release_gate":{"pass":release_pass,"probe_out":release_out[-1200:]},"rls_security_track":rls_track}
    REPORT_PATH.parent.mkdir(parents=True,exist_ok=True); REPORT_PATH.write_text(json.dumps(report,indent=2)+"\n",encoding="utf-8"); # cleanup handled by main finally
    print(f"Governance probes: {ok_total}/{expected}"); print(f"Authenticated governance: {'PASS' if governance_auth_pass else 'FAIL'}"); print(f"Release gate: {'PASS' if release_pass else 'FAIL'}"); print(f"Security track: {'PASS' if security_pass else 'BLOCKED'}"); print(f"VERDICT: {verdict}")
    return 0 if verdict=="PASS" else 1
def main() -> int:
    base, key = self_calibrate()
    try:
        return _run_certification(base, key)
    finally:
        cleanup_errors = cleanup_e2e_identity(base)
        if cleanup_errors:
            # Never leave a PASS report when temporary identity cleanup is
            # uncertain, even if every preceding probe succeeded.
            try:
                report = json.loads(REPORT_PATH.read_text(encoding="utf-8"))
                report["verdict"] = "BLOCKED"
                report["disposable_identity_cleanup"] = {"pass": False, "errors": cleanup_errors}
                REPORT_PATH.write_text(json.dumps(report, indent=2) + "\n", encoding="utf-8")
            except (OSError, json.JSONDecodeError):
                pass
            print("Disposable identity cleanup: FAIL — " + "; ".join(cleanup_errors))
            raise SystemExit(1)


if __name__=="__main__": raise SystemExit(main())
