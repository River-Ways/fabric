#!/usr/bin/env python3
"""Production governance certification.

Live certification is fail-closed. It proves the deployed governance surface,
authenticated production identity, release gate and security track. Public
Supabase URL/publishable key may be self-calibrated from the deployed app;
private credentials are never discovered from the frontend. When no dedicated
E2E identity is configured, a disposable confirmed identity is provisioned
only with a server-side service key, provisioned in the active River Ways user-id
roster, and elevated through a verified native Supabase TOTP challenge to AAL2.
The temporary identity and roster membership are removed before exit.
"""
from __future__ import annotations
import json, os, subprocess, time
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
TEMP_USER_PROVISION_UNCERTAIN = False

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
    global TEMP_USER_ID, TEMP_EMAIL, TEMP_ADMIN, TEMP_USER_PROVISION_UNCERTAIN
    if E2E_EMAIL and E2E_PASSWORD: return E2E_EMAIL, E2E_PASSWORD, "dedicated"
    if not SERVICE_KEY: return "", "", "E2E credentials unavailable and no service key is configured"
    stamp = str(int(time.time())); email = f"avenize-cert-{stamp}@example.com"; password = f"Cert!{stamp}aZ#x"
    payload = json.dumps({"email": email, "password": password, "email_confirm": True, "user_metadata": {"source": "production_certification"}}).encode()
    # Retain the generated email before the network call: a timeout/5xx can
    # occur after Auth has committed the create request but before an id is
    # returned. The finalizer can then identify the possibly-created account
    # in its explicit cleanup error instead of losing the only recovery handle.
    TEMP_EMAIL = email
    TEMP_USER_PROVISION_UNCERTAIN = True
    code, body = http_probe(base, SERVICE_KEY, "/auth/v1/admin/users", "POST", payload, SERVICE_KEY)
    if code not in (200, 201):
        if code is not None and 400 <= code < 500:
            TEMP_USER_PROVISION_UNCERTAIN = False
            TEMP_EMAIL = ""
        return "", "", f"disposable E2E provisioning failed (HTTP {code})"
    try: TEMP_USER_ID = json.loads(body).get("id", "")
    except (json.JSONDecodeError, AttributeError): TEMP_USER_ID = ""
    if not TEMP_USER_ID:
        return "", "", "disposable E2E provisioning may have succeeded but returned no usable user id; cleanup cannot yet be confirmed"
    TEMP_USER_PROVISION_UNCERTAIN = False
    admin_code, _ = http_probe(base, SERVICE_KEY, "/rest/v1/rpc/control_plane_set_riverways_admin", "POST", json.dumps({"p_user_id": TEMP_USER_ID, "p_active": True}).encode(), SERVICE_KEY)
    if admin_code not in (200, 201):
        cleanup_e2e_identity(base); return "", "", f"temporary Riverways admin provisioning failed (HTTP {admin_code})"
    TEMP_ADMIN = True
    return email, password, "disposable-admin"

def cleanup_e2e_identity(base: str) -> None:
    global TEMP_ADMIN, TEMP_USER_ID, TEMP_EMAIL, TEMP_USER_PROVISION_UNCERTAIN
    if not TEMP_USER_ID:
        if TEMP_USER_PROVISION_UNCERTAIN:
            raise RuntimeError(
                "Disposable certification identity provisioning may have committed"
                f" for {TEMP_EMAIL or 'an unknown email'}, but no user id was returned; "
                "refusing to report cleanup as complete"
            )
        return
    if not SERVICE_KEY:
        raise RuntimeError(
            "Disposable certification identity exists but service-role cleanup credentials are unavailable"
        )

    # Deactivate even when the activation request timed out: the server may
    # have committed it even if the client never received its success response.
    deactivate_code, _ = http_probe(
        base, SERVICE_KEY, "/rest/v1/rpc/control_plane_set_riverways_admin",
        "POST",
        json.dumps({"p_user_id": TEMP_USER_ID, "p_active": False}).encode(),
        SERVICE_KEY
    )
    delete_code, _ = http_probe(
        base, SERVICE_KEY, f"/auth/v1/admin/users/{TEMP_USER_ID}",
        "DELETE", None, SERVICE_KEY
    )
    if deactivate_code not in (200, 204) or delete_code not in (200, 204):
        raise RuntimeError(
            "Disposable certification identity cleanup incomplete "
            f"(roster_deactivation_http={deactivate_code}, user_deletion_http={delete_code})"
        )

    TEMP_ADMIN = False
    TEMP_USER_ID = ""
    TEMP_EMAIL = ""
    TEMP_USER_PROVISION_UNCERTAIN = False

def _totp_code(secret: str) -> str:
    """Generate the current RFC 6238 TOTP without logging or persisting the secret."""
    import base64, hashlib, hmac, struct
    normalized = secret.replace(" ", "").upper()
    normalized += "=" * ((8 - len(normalized) % 8) % 8)
    key = base64.b32decode(normalized, casefold=True)
    counter = int(time.time()) // 30
    digest = hmac.new(key, struct.pack(">Q", counter), hashlib.sha1).digest()
    offset = digest[-1] & 0x0F
    binary = struct.unpack(">I", digest[offset:offset + 4])[0] & 0x7FFFFFFF
    return f"{binary % 1_000_000:06d}"

def _elevate_to_aal2(base: str, key: str, access_token: str) -> tuple[str, str]:
    """Verify a native Supabase TOTP factor and return the AAL2 access token."""
    global TEMP_USER_ID
    headers_token = access_token
    factor_id = ""
    secret = ""

    if TEMP_USER_ID:
        # Disposable identities are enrolled for this run and deleted during cleanup.
        enroll_code, enroll_body = http_probe(
            base, key, "/auth/v1/factors", "POST",
            json.dumps({"factor_type": "totp", "friendly_name": "Avenize certification"}).encode(),
            headers_token
        )
        if enroll_code not in (200, 201):
            return "", f"native TOTP enrollment failed (HTTP {enroll_code})"
        try:
            enrolled = json.loads(enroll_body)
            factor_id = enrolled.get("id", "")
            secret = (enrolled.get("totp") or {}).get("secret", "")
        except (json.JSONDecodeError, AttributeError):
            return "", "native TOTP enrollment returned an invalid response"
        if not factor_id or not secret:
            return "", "native TOTP enrollment omitted factor id or secret"
    else:
        # A persistent E2E identity must have a verified factor and a CI-held secret.
        secret = os.environ.get("E2E_TOTP_SECRET", "")
        if not secret:
            return "", "dedicated E2E identity requires E2E_TOTP_SECRET; refusing AAL1 fallback"
        factors_code, factors_body = http_probe(
            base, key, "/auth/v1/factors", "GET", None, headers_token
        )
        if factors_code != 200:
            return "", f"could not inspect dedicated E2E MFA factors (HTTP {factors_code})"
        try:
            factors = json.loads(factors_body)
            verified = [f for f in factors.get("totp", []) if f.get("status") == "verified"]
            factor_id = verified[0].get("id", "") if verified else ""
        except (json.JSONDecodeError, AttributeError, TypeError):
            return "", "dedicated E2E MFA factor response was invalid"
        if not factor_id:
            return "", "dedicated E2E identity has no verified TOTP factor"

    challenge_code, challenge_body = http_probe(
        base, key, f"/auth/v1/factors/{factor_id}/challenge", "POST", b"{}", headers_token
    )
    if challenge_code not in (200, 201):
        return "", f"native TOTP challenge failed (HTTP {challenge_code})"
    try:
        challenge_id = json.loads(challenge_body).get("id", "")
    except (json.JSONDecodeError, AttributeError):
        challenge_id = ""
    if not challenge_id:
        return "", "native TOTP challenge returned no challenge id"

    verify_code, verify_body = http_probe(
        base, key, f"/auth/v1/factors/{factor_id}/verify", "POST",
        json.dumps({"challenge_id": challenge_id, "code": _totp_code(secret)}).encode(),
        headers_token
    )
    if verify_code != 200:
        return "", f"native TOTP verification failed (HTTP {verify_code})"
    try:
        elevated_token = json.loads(verify_body).get("access_token", "")
    except (json.JSONDecodeError, AttributeError):
        elevated_token = ""
    if not elevated_token:
        return "", "native TOTP verification returned no elevated access token"
    return elevated_token, "native Supabase TOTP verified (AAL2)"

def authenticate_admin(base: str, key: str) -> tuple[str, str]:
    email, password, source = ensure_e2e_identity(base)
    if not email or not password: return "", source
    payload = json.dumps({"email": email, "password": password}).encode()
    code, body = http_probe(base, key, "/auth/v1/token?grant_type=password", "POST", payload)
    if code != 200: return "", f"authentication failed (HTTP {code})"
    try: token = json.loads(body).get("access_token", "")
    except json.JSONDecodeError: token = ""
    if not token: return "", "authentication returned no access token"
    elevated, assurance = _elevate_to_aal2(base, key, token)
    if not elevated: return "", assurance
    return elevated, "authenticated (" + source + "); " + assurance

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

def _run_certification() -> int:
    base, key = self_calibrate(); print("Certification target:", base if base else "(not configured)")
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
    had_temporary_identity = bool(TEMP_USER_ID)
    cleanup_e2e_identity(base)
    cleanup_status = "confirmed" if had_temporary_identity else "not_required"
    report={"verdict":verdict,"require_live":REQUIRE_LIVE,"governance_schema":{"expected":expected,"ok":ok_total,"rows":rows,"pass":governance_schema_pass},"governance_authenticated":{"status":auth_status,"overview_http":gov_code,"overview_authorized":gov_json.get("authorized") is True,"self_health_http":health_code,"self_health_status":health_json.get("status"),"pass":governance_auth_pass},"release_gate":{"pass":release_pass,"probe_out":release_out[-1200:]},"rls_security_track":rls_track,"temporary_identity_cleanup":cleanup_status}
    REPORT_PATH.parent.mkdir(parents=True,exist_ok=True); REPORT_PATH.write_text(json.dumps(report,indent=2)+"\n",encoding="utf-8")
    print(f"Governance probes: {ok_total}/{expected}"); print(f"Authenticated governance: {'PASS' if governance_auth_pass else 'FAIL'}"); print(f"Release gate: {'PASS' if release_pass else 'FAIL'}"); print(f"Security track: {'PASS' if security_pass else 'BLOCKED'}"); print(f"VERDICT: {verdict}")
    return 0 if verdict=="PASS" else 1
def main() -> int:
    # Always revoke the temporary platform-admin grant and delete the disposable
    # identity, including when a later probe, report write, or subprocess raises.
    cleanup_base, _ = self_calibrate()
    try:
        return _run_certification()
    finally:
        cleanup_e2e_identity(cleanup_base)

if __name__=="__main__": raise SystemExit(main())
