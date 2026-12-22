#!/usr/bin/env python3
"""Generate the functional module integration map.

Why this exists
---------------
Avenize ships ~160 pages over one Postgres schema. A page can look finished and
still be an island: it reads and writes its own table, and nothing else in the
product ever sees the rows. That failure is invisible to typecheck, to unit
tests and to the object-level production contract (which proves an object
exists, not that a user journey crosses it).

This script derives the integration surface mechanically from the source:

  * which module (page) touches which table, and whether it reads or writes it
  * which tables are shared by more than one module -- the real integration seams
  * which tables are read but never written anywhere (a projection whose writer
    lives in another module, or an orphan read)
  * which tables are written but never read anywhere (a write-only island)
  * whether the canonical cross-module link columns are referenced at all

Output is deterministic (sorted, no timestamps) so it can be committed and
diffed. Run:

    python3 scripts/audit_module_integration.py            # write the doc
    python3 scripts/audit_module_integration.py --check    # fail if stale
"""

from __future__ import annotations

import argparse
import re
import sys
from collections import defaultdict
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SRC = ROOT / "src"
OUTPUT = ROOT / "docs" / "architecture" / "MODULE_INTEGRATION_MAP.md"

RE_FROM = re.compile(r"\.from\(\s*['\"]([A-Za-z0-9_]+)['\"]\s*\)")
RE_RPC = re.compile(r"\.rpc\(\s*['\"]([A-Za-z0-9_]+)['\"]")
OPS = (".select(", ".insert(", ".update(", ".upsert(", ".delete(")
WRITE_OPS = {".insert(", ".update(", ".upsert(", ".delete("}

# PostgREST embedded resources: select('*, items:purchase_order_items(id)')
# reads purchase_order_items without a .from() call. Missing this made the first
# version of this audit report line items as "written but never read", which is
# wrong -- verify a finding before publishing it.
RE_SELECT_STRING = re.compile(r"\.select\(\s*(['\"`])(.+?)\1", re.S)
RE_EMBEDDED = re.compile(r"(?<![A-Za-z0-9_.])([a-z][a-z0-9_]*)\s*\(")
# Names that appear inside a select string but are functions, not tables.
NON_TABLE = {
    "count", "sum", "avg", "min", "max", "coalesce", "cast", "case", "when",
    "then", "else", "end", "and", "or", "not", "null", "true", "false",
    "distinct", "over", "filter", "as", "in", "is", "like", "ilike",
    "inner", "left", "foreign", "table",
}

# Core modules named by the release mission. Anything not listed is grouped
# under "other" so the map stays focused on the connected-platform claim.
MODULES: dict[str, tuple[str, ...]] = {
    "CRM": ("CRM.tsx", "Leads.tsx", "Contact.tsx", "LeadCapture.tsx"),
    "Projects": ("ProjectsNigeria.tsx", "ProjectTemplates.tsx", "ProjectSettings.tsx"),
    "Inventory": ("InventoryNigeria.tsx", "PurchaseOrders.tsx", "Vendors.tsx"),
    "Automations": ("Automations.tsx", "WorkflowBuilder.tsx", "Webhooks.tsx"),
    "Finance": ("FinanceCenter.tsx", "FinanceNigeria.tsx", "Accounting.tsx", "CashFlow.tsx",
                "Invoices", "Budgets.tsx", "ExpenseClaims.tsx", "Receipts.tsx", "Payments.tsx"),
    "Tasks": ("Tasks.tsx", "TimeTracking.tsx", "Approvals.tsx"),
    "Calendar": ("Calendar.tsx", "Events.tsx", "ResourceBooking.tsx"),
    "People": ("People.tsx", "HumanResources.tsx", "Payroll.tsx", "Attendance.tsx",
               "LeaveManagement.tsx", "Recruitment.tsx", "StaffProfile.tsx"),
    "Knowledge": ("Knowledge.tsx", "HelpCenter.tsx"),
    "Meetings": ("Meetings.tsx", "MeetingCapture.tsx", "MeetingIntelligenceView.tsx"),
}

# Canonical cross-module relationships the schema defines. If the frontend never
# references one, the relationship exists only in SQL.
LINK_COLUMNS = (
    "project_id",
    "deal_id",
    "contact_id",
    "lead_id",
    "invoice_id",
    "task_id",
    "meeting_id",
    "objective_id",
    "owner_id",
    "assignee_id",
    "client_id",
)


MIGRATIONS = ROOT / "supabase" / "migrations"
RE_CREATE = re.compile(
    r"create\s+(?:or\s+replace\s+)?(?:table|view)\s+(?:if\s+not\s+exists\s+)?(?:public\.)?([a-z_][a-z0-9_]*)",
    re.I,
)
# Column-shaped identifiers that a select string can produce but that are never
# tables (`staff_id`, `assigned_to`, `owner_id_uuid`). Filtering on the schema
# instead would silently hide genuine frontend drift, so these are excluded by
# shape and everything else is cross-checked against the migrations.
RE_COLUMN_SHAPED = re.compile(r"(^|_)(id|ids|by|at|to|uuid)$")


def known_tables() -> set[str]:
    names: set[str] = set()
    for path in MIGRATIONS.glob("*.sql"):
        try:
            text = path.read_text(encoding="utf-8", errors="ignore")
        except OSError:
            continue
        names.update(m.group(1).lower() for m in RE_CREATE.finditer(text))
    return names


def module_for(path: Path) -> str:
    name = path.name
    for module, members in MODULES.items():
        if any(name == m or name.startswith(m) for m in members):
            return module
    return "other"


def scan() -> tuple[dict[str, dict[str, set[str]]], dict[str, set[str]], dict[str, set[str]]]:
    """Return (table -> {"read": {...}, "write": {...}}), rpc -> {modules}, unbacked -> {modules}.

    `unbacked` holds names the frontend queries that no migration creates. They
    are reported rather than dropped: a page reading a table the schema does not
    have is drift, and hiding it would defeat the point of the map.
    """
    tables: dict[str, dict[str, set[str]]] = defaultdict(lambda: {"read": set(), "write": set()})
    rpcs: dict[str, set[str]] = defaultdict(set)
    unbacked: dict[str, set[str]] = defaultdict(set)
    schema = known_tables()

    def classify(name: str) -> str | None:
        if name in NON_TABLE or RE_COLUMN_SHAPED.search(name):
            return None
        return name

    for path in sorted(list(SRC.rglob("*.ts")) + list(SRC.rglob("*.tsx"))):
        try:
            text = path.read_text(encoding="utf-8", errors="ignore")
        except OSError:
            continue
        module = module_for(path)

        for m in RE_FROM.finditer(text):
            # supabase.storage.from('bucket') is not a table query.
            if re.search(r"storage\s*\.?\s*$", text[max(0, m.start() - 40):m.start()]):
                continue
            table = classify(m.group(1))
            if table is None:
                continue
            if table not in schema:
                unbacked[table].add(module)
                continue
            window = text[m.end():m.end() + 600]
            cut = window.find(".from(")
            if cut != -1:
                window = window[:cut]
            op = None
            for candidate in OPS:
                idx = window.find(candidate)
                if idx != -1 and (op is None or idx < op[0]):
                    op = (idx, candidate)
            if op is None:
                continue
            if op[1] in WRITE_OPS:
                tables[table]["write"].add(module)
            else:
                tables[table]["read"].add(module)
                # Embedded resources read related tables through the same call.
                select = RE_SELECT_STRING.search(window)
                if select:
                    for embedded in RE_EMBEDDED.findall(select.group(2)):
                        embedded = classify(embedded)
                        if embedded is None or embedded == table:
                            continue
                        if embedded not in schema:
                            unbacked[embedded].add(module)
                            continue
                        tables[embedded]["read"].add(module)

        for m in RE_RPC.finditer(text):
            rpcs[m.group(1)].add(module)

    return tables, rpcs, unbacked


def link_references() -> dict[str, int]:
    counts: dict[str, int] = {}
    files = list(SRC.rglob("*.ts")) + list(SRC.rglob("*.tsx"))
    for column in LINK_COLUMNS:
        pattern = re.compile(rf"\b{re.escape(column)}\b")
        total = 0
        for path in files:
            try:
                total += len(pattern.findall(path.read_text(encoding="utf-8", errors="ignore")))
            except OSError:
                continue
        counts[column] = total
    return counts


def fmt(values: set[str]) -> str:
    return ", ".join(sorted(values)) if values else "—"


def render() -> str:
    tables, rpcs, unbacked = scan()
    links = link_references()

    lines: list[str] = []
    add = lines.append

    add("# Module Integration Map")
    add("")
    add("> GENERATED by `scripts/audit_module_integration.py` — do not edit by hand.")
    add("> Regenerate with `python3 scripts/audit_module_integration.py`;")
    add("> `--check` fails when this file is stale.")
    add("")
    add("This map is derived from the source, not from intent. It answers one")
    add("question per row: **does anything else in the product see this table?**")
    add("A module that writes a table no other module reads is an island; a module")
    add("that reads a table nobody writes is showing an empty state forever.")
    add("")

    # 1. per-module surface
    add("## 1. Module surface")
    add("")
    add("| Module | Tables read | Tables written |")
    add("| --- | --- | --- |")
    for module in sorted(set(MODULES) | {"other"}):
        read = {t for t, v in tables.items() if module in v["read"]}
        write = {t for t, v in tables.items() if module in v["write"]}
        add(f"| {module} | {fmt(read)} | {fmt(write)} |")
    add("")

    # 2. shared tables = integration seams
    add("## 2. Shared tables (the integration seams)")
    add("")
    add("A table touched by two or more modules is where modules actually meet.")
    add("")
    add("| Table | Read by | Written by |")
    add("| --- | --- | --- |")
    shared = 0
    for table in sorted(tables):
        v = tables[table]
        if len(v["read"] | v["write"]) > 1:
            shared += 1
            add(f"| `{table}` | {fmt(v['read'])} | {fmt(v['write'])} |")
    add("")
    add(f"**{shared}** shared tables out of **{len(tables)}** referenced tables.")
    add("")

    # 3. read but never written
    add("## 3. Read but never written by any module")
    add("")
    add("Either the writer is a database trigger/RPC (fine — verify it exists),")
    add("or the surface is permanently empty (a defect).")
    add("")
    read_only = sorted(t for t, v in tables.items() if v["read"] and not v["write"])
    if read_only:
        add("| Table | Read by |")
        add("| --- | --- |")
        for table in read_only:
            add(f"| `{table}` | {fmt(tables[table]['read'])} |")
    else:
        add("_None._")
    add("")

    # 4. written but never read
    add("## 4. Written but never read by any module")
    add("")
    add("A write-only table is a dead end: the user records something no screen")
    add("ever shows again.")
    add("")
    write_only = sorted(t for t, v in tables.items() if v["write"] and not v["read"])
    if write_only:
        add("| Table | Written by |")
        add("| --- | --- |")
        for table in write_only:
            add(f"| `{table}` | {fmt(tables[table]['write'])} |")
    else:
        add("_None._")
    add("")

    # 5. link columns
    add("## 4b. Queried but absent from the schema")
    add("")
    add("These names are queried by the frontend but no migration creates them.")
    add("An entry here is either genuine schema drift (a page querying a table")
    add("that does not exist, which fails the whole query and shows an empty")
    add("state) or a parser artefact worth removing. The schema-drift gate is the")
    add("authority; this section exists so the map cannot hide the case.")
    add("")
    if unbacked:
        add("| Name | Queried by |")
        add("| --- | --- |")
        for name in sorted(unbacked):
            add(f"| `{name}` | {fmt(unbacked[name])} |")
    else:
        add("None: every table the frontend queries is created by a migration.")
    add("")
    add("## 5. Canonical link columns")
    add("")
    add("Counts are references in `src/` (queries, payloads, type fields). A link")
    add("column with a low count is a relationship the schema supports and the")
    add("product does not use.")
    add("")
    add("| Column | Frontend references |")
    add("| --- | --- |")
    for column in LINK_COLUMNS:
        add(f"| `{column}` | {links[column]} |")
    add("")

    # 6. RPC surface
    add("## 6. RPC surface used by modules")
    add("")
    add("| RPC | Called by |")
    add("| --- | --- |")
    for rpc in sorted(rpcs):
        add(f"| `{rpc}` | {fmt(rpcs[rpc])} |")
    add("")

    return "\n".join(lines) + "\n"


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true", help="fail if the committed map is stale")
    args = parser.parse_args()

    rendered = render()

    if args.check:
        if not OUTPUT.exists():
            print(f"MISSING: {OUTPUT.relative_to(ROOT)}")
            return 1
        if OUTPUT.read_text(encoding="utf-8") != rendered:
            print(f"STALE: {OUTPUT.relative_to(ROOT)} — regenerate with "
                  "`python3 scripts/audit_module_integration.py`")
            return 1
        print("Module integration map is current.")
        return 0

    OUTPUT.parent.mkdir(parents=True, exist_ok=True)
    OUTPUT.write_text(rendered, encoding="utf-8")
    print(f"Wrote {OUTPUT.relative_to(ROOT)}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
