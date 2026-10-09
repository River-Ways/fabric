#!/usr/bin/env python3
"""Generate the scheduler-context guard repair migration.

Four core scheduled jobs (compute_business_health, run_recommendation_rules,
scan_data_quality, scan_exceptions) carry the frontend membership guard

    IF NOT EXISTS (SELECT 1 FROM public.get_current_staff()
                   cs WHERE cs.business_id = p_business_id) THEN RETURN ...;

get_current_staff() resolves the caller through auth.uid(). pg_cron runs with
no JWT, so auth.uid() is NULL and the guard is always true. Every job therefore
returned immediately and the fan-out wrappers still counted the business as
scanned. The intelligence tables were never refreshed in production.

The bodies are preserved byte-for-byte; only the guard line is replaced with a
scheduler-aware version that still fails closed for browser callers.
"""
from pathlib import Path
import subprocess

OUT = Path(__file__).resolve().parent.parent / "supabase" / "migrations"
SRC = Path("/tmp")

FUNCS = [
    ("compute_business_health", "uuid"),
    ("run_recommendation_rules", "uuid"),
    ("scan_data_quality", "uuid"),
    ("scan_exceptions", "uuid"),
    # Found by sweeping every get_current_staff()-guarded function for
    # cron/fan-out reachability after the first four were repaired. All three
    # are invoked by refresh_all_business_metrics / run_all_recommendation_rules
    # on the hourly schedule, and all three no-op'd the same way.
    ("refresh_business_metrics", "uuid"),
    ("sync_kr_from_metric", "uuid"),
    ("run_behavior_recommendation_rules", "uuid"),
]

OLD = """IF NOT EXISTS (SELECT 1 FROM public.get_current_staff() cs WHERE cs.business_id = p_business_id) THEN
    RETURN{ret};
  END IF;"""

NEW = """IF NOT EXISTS (SELECT 1 FROM public.get_current_staff() cs WHERE cs.business_id = p_business_id)
     AND NOT public.is_scheduler_context() THEN
    RETURN{ret};
  END IF;"""


def build() -> str:
    """Return ONLY the worker re-declarations; the header is maintained by hand
    in the migration file so this generator never clobbers the explanation."""
    parts = [""]
    for name, argtype in FUNCS:
        raw = (SRC / f"fn_{name}.sql").read_text()
        ret = " NULL" if "RETURN NULL;" in raw else ""
        old = OLD.format(ret=ret)
        if old in raw:
            raw = raw.replace(old, NEW.format(ret=ret), 1)
        # else: already repaired in this database, re-emit the body unchanged.
        # pg_get_functiondef() returns definitions WITHOUT the trailing
        # statement terminator. A name can have several overloads, so every
        # closing dollar-quote needs one -- not just the last line of the file.
        fixed = []
        for line in raw.splitlines():
            stripped = line.strip()
            if stripped in ("$function$", "$fn$") and not line.rstrip().endswith(";"):
                line = line.rstrip() + ";"
            fixed.append(line)
        raw = "\n".join(fixed).rstrip()
        parts.append(raw + "\n")
        parts.append(
            f"COMMENT ON FUNCTION public.{name}({argtype}) IS\n"
            f"  'Scheduled by pg_cron; guard admits service_role because a scheduled run has no JWT.';\n"
        )
    return "\n".join(parts)


if __name__ == "__main__":
    mig = OUT / "zzzzzzzzzzz_scheduler_context_intelligence_jobs.sql"
    header = mig.read_text().split("-- The four workers are re-declared below")[0]
    header += "-- The four workers are re-declared below with their bodies preserved from the\n"
    header += "-- live definitions and only the guard line changed. Bodies are copied from\n"
    header += "-- pg_get_functiondef() so they stay byte-identical to what is deployed.\n"
    mig.write_text(header + build())
    print("workers appended to", mig)
