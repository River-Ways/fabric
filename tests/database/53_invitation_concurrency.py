#!/usr/bin/env python3
"""Invitation acceptance under concurrency - test-only, implementation untouched.

Two independent connections, barrier-synchronised, real commits. Asserts exactly
one winner, one membership, one consumed invitation. Author-run evidence, not
independent validation. The guarantee is the unique constraint on staff (the
loser fails 23505), so SELECT ... FOR UPDATE is not required.

Usage: PGCONCURRENCY_DSN="host=... dbname=..." python3 tests/database/53_invitation_concurrency.py
"""
import json, os, sys, threading, uuid
import psycopg

DSN = os.environ.get("PGCONCURRENCY_DSN")
RUNS = int(os.environ.get("PGCONCURRENCY_RUNS", "2"))


def run_once(n):
    owner, guest = str(uuid.uuid4()), str(uuid.uuid4())
    s = psycopg.connect(DSN, autocommit=True)
    cur = s.cursor()
    cur.execute("insert into auth.users (id,email) values (%s,%s)", (owner, f"cc-owner-{n}@example.com"))
    cur.execute("select set_config('request.jwt.claims',%s,false)", (json.dumps({"sub": owner, "role": "authenticated"}),))
    cur.execute("select public.create_business_and_owner(%s,'professional_services','Owner','Founder')", (f"CC {n}",))
    cur.execute("select business_id from public.staff where user_id=%s", (owner,))
    biz = cur.fetchone()[0]
    cur.execute("select p_token from public.create_invite(%s,'staff','staff',%s,7)", (f"cc-guest-{n}@example.com", biz))
    token = cur.fetchone()[0]
    cur.execute("insert into auth.users (id,email) values (%s,%s)", (guest, f"cc-guest-{n}@example.com"))
    before = {}
    for t in ("staff", "invites", "notifications", "business_events"):
        cur.execute(f"select count(*) from public.{t}")
        before[t] = cur.fetchone()[0]

    results, barrier = {}, threading.Barrier(2)

    def attempt(k):
        conn = psycopg.connect(DSN, autocommit=False)
        c = conn.cursor()
        c.execute("select set_config('request.jwt.claims',%s,true)", (json.dumps({"sub": guest, "role": "authenticated"}),))
        barrier.wait()
        try:
            c.execute("select p_business_id from public.accept_invite(%s,'Guest')", (token,))
            c.fetchone(); conn.commit(); results[k] = "SUCCESS"
        except psycopg.Error as e:
            conn.rollback(); results[k] = f"REJECTED {getattr(e,'sqlstate','?')}"
        finally:
            conn.close()

    ts = [threading.Thread(target=attempt, args=(i,)) for i in (1, 2)]
    [t.start() for t in ts]; [t.join() for t in ts]

    cur.execute("select count(*) from public.staff where user_id=%s and business_id=%s", (guest, biz))
    members = cur.fetchone()[0]
    cur.execute("select count(*) from public.invites where token=%s and used", (token,))
    consumed = cur.fetchone()[0]
    wins = sum(1 for v in results.values() if v == "SUCCESS")
    after = {}
    for t in ("staff", "invites", "notifications", "business_events"):
        cur.execute(f"select count(*) from public.{t}")
        after[t] = cur.fetchone()[0]
    print(f"run {n}: {results} members={members} consumed={consumed} winners={wins}")
    print("  delta: " + ", ".join(f"{t}{after[t]-before[t]:+d}" for t in before))
    s.close()
    return wins == 1 and members == 1 and consumed == 1


if not DSN:
    print("ERROR: set PGCONCURRENCY_DSN", file=sys.stderr); sys.exit(2)
res = [run_once(i + 1) for i in range(RUNS)]
print(("PASS" if all(res) else "FAIL") + f": {sum(res)}/{RUNS} runs had exactly one winner")
sys.exit(0 if all(res) else 1)
