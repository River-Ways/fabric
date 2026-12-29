#!/usr/bin/env python3
"""Production governance certification.

Live certification is fail-closed. It proves the deployed governance surface,
authenticated production identity, release gate and security track. Public
Supabase URL/publishable key may be self-calibrated from the deployed app;
private credentials are never discovered from the frontend. When no dedicated
E2E identity is configured, a disposable confirmed identity is provisioned
only with a server-side service key and temporarily added to the existing
RLS-protected River Ways roster for the governance probe, then removed before exit.
Persistent or dedicated E2E identities are refused by this certification script.
"""
from __future__ import annotations
import atexit, base64, hashlib, hmac, json, os, signal, struct, subprocess, time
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
CLEANUP_BASE = ENV_URL
CLEANUP_FAILED = False

def http_probe(base: str, key: str, endpoint: str, method: str = "GET", body: bytes | None = None, bearer: str | None = None):
    import urllib.error
    headers = {"apikey": key, "User-Agent": "AvenizeProductionCertification/1.0 (+https://avenize.com)"}
    token = bearer or (key if key.startswith("eyJ") else "")
    if token: headers["Authorization"] = f"Bearer {token}"
    if body is not None: headers["Content-Type"] = "application/json"
    req = urllib.request.Request(base + endpoint, headers=headers, method=method, data=body)
    try:
        with HTTP_OPENER.open(req, timeout=20) as resp: return resp.status, resp.read().decode("utf-8", errors="replace")
    except urllib.error.HTTPError as e: return e.code, e.read().decode("utf-8", errors="replace")
    except Exception as e: return None, str(e)

def find_user_id_by_email(base: str, email: str) -> str:
    if not base or not SERVICE_KEY or not email: return ""
    code, body = http_probe(base, SERVICE_KEY, "/auth/v1/admin/users?page=1&perPage=1000", "GET", None, SERVICE_KEY)
    if code != 200: return ""
    try:
        payload = json.loads(body)
        users = payload.get("users", []) if isinstance(payload, dict) else payload
        return next((str(user.get("id") or "") for user in users if str(user.get("email") or "").lower() == email.lower()), "")
    except (json.JSONDecodeError, AttributeError, TypeError):
        return ""


def ensure_e2e_identity(base: str) -> tuple[str, str, str]:
    global TEMP_USER_ID, TEMP_EMAIL, TEMP_ADMIN, CLEANUP_FAILED
    if E2E_EMAIL or E2E_PASSWORD:
        return "", "", "persistent/dedicated E2E identities are refused; use disposable provisioning"
    if not SERVICE_KEY:
        return "", "", "E2E credentials unavailable and no service key is configured"
    stamp = str(int(time.time())); email = f"avenize-cert-{stamp}@example.com"; password = f"Cert!{stamp}aZ#x"
    payload = json.dumps({"email": email, "password": password, "email_confirm": True, "user_metadata": {"source": "production_certification"}}).encode()
    code, body = http_probe(base, SERVICE_KEY, "/auth/v1/admin/users", "POST", payload, SERVICE_KEY)
    if code not in (200, 201): return "", "", f"disposable E2E provisioning failed (HTTP {code})"
    TEMP_EMAIL = email
    try: TEMP_USER_ID = json.loads(body).get("id", "")
    except json.JSONDecodeError: TEMP_USER_ID = ""
    if not TEMP_USER_ID: TEMP_USER_ID = find_user_id_by_email(base, email)
    if not TEMP_USER_ID:
        CLEANUP_FAILED = True
        print("WARNING: disposable identity was created but its user id could not be recovered for cleanup.")
        return "", "", "disposable E2E provisioning returned no recoverable user id"
    admin_code, _ = http_probe(base, SERVICE_KEY, "/rest/v1/rpc/control_plane_set_riverways_admin", "POST", json.dumps({"p_user_id": TEMP_USER_ID, "p_active": True}).encode(), SERVICE_KEY)
    if admin_code not in (200, 201):
        cleanup_e2e_identity(base); return "", "", f"temporary Riverways admin provisioning failed (HTTP {admin_code})"
    TEMP_ADMIN = True
    return email, password, "disposable-admin"

def cleanup_e2e_identity(base: str) -> None:
    global TEMP_ADMIN, TEMP_USER_ID, TEMP_EMAIL, CLEANUP_FAILED
    if not TEMP_USER_ID and TEMP_EMAIL and base and SERVICE_KEY:
        TEMP_USER_ID = find_user_id_by_email(base, TEMP_EMAIL)
    if not TEMP_USER_ID and not TEMP_ADMIN: return
    if not base or not SERVICE_KEY:
        CLEANUP_FAILED = True
        print("WARNING: temporary River Ways identity remains but cleanup credentials/URL are unavailable.")
        return
    if TEMP_ADMIN:
        if not TEMP_USER_ID:
            CLEANUP_FAILED = True
            print("WARNING: temporary River Ways admin cannot be deactivated without its user id.")
            return
        code, body = http_probe(base, SERVICE_KEY, "/rest/v1/rpc/control_plane_set_riverways_admin", "POST",
            json.dumps({"p_user_id": TEMP_USER_ID, "p_active": False}).encode(), SERVICE_KEY)
        if code in (200, 204):
            TEMP_ADMIN = False
        else:
            CLEANUP_FAILED = True
            print(f"WARNING: temporary River Ways admin removal was not confirmed (HTTP {code}): {body[:160]}")
            return
    if TEMP_USER_ID:
        code, body = http_probe(base, SERVICE_KEY, f"/auth/v1/admin/users/{TEMP_USER_ID}", "DELETE", None, SERVICE_KEY)
        if code in (200, 204, 404):
            TEMP_USER_ID = ""; TEMP_EMAIL = ""
        else:
            CLEANUP_FAILED = True
            print(f"WARNING: temporary certification identity deletion was not confirmed (HTTP {code}): {body[:160]}")

def cleanup_on_signal(signum, _frame):
    if CLEANUP_BASE:
        cleanup_e2e_identity(CLEANUP_BASE)
    raise SystemExit(128 + signum)

signal.signal(signal.SIGTERM, cleanup_on_signal)
signal.signal(signal.SIGINT, cleanup_on_signal)
atexit.register(lambda: cleanup_e2e_identity(CLEANUP_BASE) if CLEANUP_BASE else None)

def totp_code(secret: str) -> str:
    normalized = secret.replace(" ", "").replace("-", "").upper()
    normalized += "=" * ((8 - len(normalized) % 8) % 8)
    key = base64.b32decode(normalized, casefold=True)
    counter = int(time.time() // 30)
    digest = hmac.new(key, struct.pack(">Q", counter), hashlib.sha1).digest()
    offset = digest[-1] & 0x0F
    value = int.from_bytes(digest[offset:offset + 4], "big") & 0x7FFFFFFF
    return f"{value % 1000000:06d}"


def authenticate_admin(base: str, key: str) -> tuple[str, str]:
    email, password, source = ensure_e2e_identity(base)
    if not email or not password: return "", source
    payload = json.dumps({"email": email, "password": password}).encode()
    code, body = http_probe(base, key, "/auth/v1/token?grant_type=password", "POST", payload)
    if code != 200: return "", f"authentication failed (HTTP {code})"
    try: token = json.loads(body).get("access_token", "")
    except json.JSONDecodeError: token = ""
    if not token: return "", "authentication returned no access token"
    enroll_code, enroll_body = http_probe(base, key, "/auth/v1/factors", "POST",
        json.dumps({"factor_type":"totp","friendly_name":"River Ways certification"}).encode(), token)
    if enroll_code not in (200,201): return "", f"native MFA enrollment failed (HTTP {enroll_code})"
    try:
        enrolled=json.loads(enroll_body); factor_id=enrolled.get("id",""); secret=enrolled.get("totp",{}).get("secret","")
    except (json.JSONDecodeError,AttributeError,TypeError): factor_id,secret="",""
    if not factor_id or not secret: return "", "native MFA enrollment returned no factor id or TOTP secret"
    challenge_code,challenge_body=http_probe(base,key,f"/auth/v1/factors/{factor_id}/challenge","POST",b"{}",token)
    if challenge_code not in (200,201): return "", f"native MFA challenge failed (HTTP {challenge_code})"
    try: challenge_id=json.loads(challenge_body).get("id","")
    except (json.JSONDecodeError,AttributeError): challenge_id=""
    if not challenge_id: return "", "native MFA challenge returned no challenge id"
    verify_code,verify_body=http_probe(base,key,f"/auth/v1/factors/{factor_id}/verify","POST",
        json.dumps({"challenge_id":challenge_id,"code":totp_code(secret)}).encode(),token)
    if verify_code!=200: return "", f"native MFA verification failed (HTTP {verify_code})"
    try:
        verified=json.loads(verify_body)
        aal2_token=verified.get("access_token") or (verified.get("session") or {}).get("access_token","")
    except (json.JSONDecodeError,AttributeError,TypeError): aal2_token=""
    return aal2_token, "authenticated ("+source+" + native TOTP aal2)" if aal2_token else "MFA verification returned no upgraded access token"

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

def main() -> int:
    if os.environ.get("ENABLE_PRODUCTION_MUTATION_TESTS", "").lower() not in {"1", "true", "yes"}:
        print("BLOCKED: production certification may provision a temporary River Ways admin identity; explicit mutation opt-in is required.")
        return 2
    global CLEANUP_BASE
    base, key = self_calibrate()
    CLEANUP_BASE = base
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
    cleanup_e2e_identity(base)
    cleanup_pass = not CLEANUP_FAILED and not TEMP_ADMIN and not TEMP_USER_ID
    verdict="PASS" if migration_pass and security_pass and governance_auth_pass and cleanup_pass else "BLOCKED"
    report={"verdict":verdict,"require_live":REQUIRE_LIVE,"governance_schema":{"expected":expected,"ok":ok_total,"rows":rows,"pass":governance_schema_pass},"governance_authenticated":{"status":auth_status,"overview_http":gov_code,"overview_authorized":gov_json.get("authorized") is True,"self_health_http":health_code,"self_health_status":health_json.get("status"),"pass":governance_auth_pass},"release_gate":{"pass":release_pass,"probe_out":release_out[-1200:]},"rls_security_track":rls_track,"temporary_identity_cleanup":{"pass":cleanup_pass,"admin_remaining":TEMP_ADMIN,"user_remaining":bool(TEMP_USER_ID)}}
    REPORT_PATH.parent.mkdir(parents=True,exist_ok=True); REPORT_PATH.write_text(json.dumps(report,indent=2)+"\n",encoding="utf-8")
    print(f"Governance probes: {ok_total}/{expected}"); print(f"Authenticated governance: {'PASS' if governance_auth_pass else 'FAIL'}"); print(f"Release gate: {'PASS' if release_pass else 'FAIL'}"); print(f"Security track: {'PASS' if security_pass else 'BLOCKED'}"); print(f"Temporary identity cleanup: {'PASS' if cleanup_pass else 'FAIL'}"); print(f"VERDICT: {verdict}")
    return 0 if verdict=="PASS" else 1
if __name__=="__main__": raise SystemExit(main())
