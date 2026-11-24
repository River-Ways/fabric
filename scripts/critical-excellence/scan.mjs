#!/usr/bin/env node
/**
 * Critical Excellence Engine — read-only static risk scanner.
 * Findings are heuristic until independently reproduced; this tool never edits source.
 */
import { execFileSync } from "node:child_process";
import { readFileSync, mkdirSync, writeFileSync } from "node:fs";
import { dirname, extname, join, relative } from "node:path";

const ROOT = process.cwd();
const args = new Set(process.argv.slice(2));
const strict = args.has("--strict");
const outputDir = join(ROOT, "reports", "critical-excellence");
const ignored = /(^|\/)(node_modules|dist|build|coverage|\.git|\.next|\.wrangler|android|ios|vendor|reports)(\/|$)/;
const extensions = new Set([".js", ".jsx", ".mjs", ".cjs", ".ts", ".tsx", ".sql", ".py", ".sh", ".ps1", ".yml", ".yaml", ".json", ".html"]);

const rules = [
  { id: "SEC-EVAL-001", hunter: "security-hunter", severity: "HIGH", category: "Security", confidence: "high", re: /\beval\s*\(|\bnew\s+Function\s*\(/g, title: "Dynamic code execution", why: "Dynamic code execution can turn untrusted input into executable code." },
  { id: "SEC-HTML-002", hunter: "security-hunter", severity: "HIGH", category: "Security", confidence: "medium", re: /dangerouslySetInnerHTML\s*=|\binnerHTML\s*=/g, title: "Raw HTML injection sink", why: "Raw HTML sinks require a verified sanitization and trust boundary." },
  { id: "SEC-SECRET-003", hunter: "secret-hunter", severity: "CRITICAL", category: "Secrets", confidence: "medium", re: /\b(?:sk_live_[A-Za-z0-9]{16,}|AKIA[0-9A-Z]{16}|gh[pousr]_[A-Za-z0-9]{30,})\b/g, title: "Possible hard-coded credential", why: "A credential-shaped value appears in tracked source; verify and rotate if genuine." },
  { id: "BUG-EMPTY-CATCH-001", hunter: "bughunter", severity: "MEDIUM", category: "Correctness", confidence: "medium", re: /catch\s*(?:\([^)]*\))?\s*\{\s*\}/g, title: "Empty exception handler", why: "An exception is swallowed without visible handling or diagnostic evidence." },
  { id: "ERR-CONSOLE-001", hunter: "error-hunter", severity: "LOW", category: "Observability", confidence: "low", re: /\bconsole\.(?:log|debug)\s*\(/g, title: "Console output in application code", why: "Unstructured console output may be noisy or expose data; confirm whether it is intentional." },
  { id: "QUAL-TODO-001", hunter: "code-quality-hunter", severity: "LOW", category: "Maintainability", confidence: "low", re: /\b(?:TODO|FIXME|XXX)\b/g, title: "Unresolved engineering marker", why: "A tracked TODO/FIXME/XXX marker may represent unfinished work." },
  { id: "QUAL-TS-IGNORE-001", hunter: "code-quality-hunter", severity: "MEDIUM", category: "Type safety", confidence: "medium", re: /@ts-ignore\b/g, title: "TypeScript check suppressed", why: "A TypeScript diagnostic is suppressed; prefer a narrow, justified fix or documented exception." },
  { id: "QUAL-DISABLE-001", hunter: "code-quality-hunter", severity: "LOW", category: "Maintainability", confidence: "low", re: /eslint-disable(?:-next-line|-line)?\b|oxlint-disable(?:-next-line|-line)?\b/g, title: "Lint rule suppression", why: "A lint rule is disabled; verify scope, justification and expiry." },
];

function trackedFiles() {
  try {
    return execFileSync("git", ["ls-files", "-co", "--exclude-standard"], { encoding: "utf8", maxBuffer: 20 * 1024 * 1024 })
      .split(/\r?\n/).filter(Boolean)
      .filter(p => !ignored.test(p) && extensions.has(extname(p).toLowerCase()));
  } catch {
    console.error("ERROR: Run this scanner from a Git working tree.");
    process.exit(2);
  }
}

function scanFile(path) {
  let source;
  try { source = readFileSync(join(ROOT, path), "utf8"); } catch { return []; }
  const findings = [];
  for (const rule of rules) {
    rule.re.lastIndex = 0;
    let match;
    while ((match = rule.re.exec(source)) !== null) {
      const before = source.slice(0, match.index);
      const line = before.split("\n").length;
      const lineText = source.split(/\r?\n/)[line - 1]?.trim().slice(0, 220) ?? "";
      // Avoid matching comments/docs for selected marker rules only when clearly commented.
      findings.push({
        id: rule.id, hunter: rule.hunter, severity: rule.severity,
        category: rule.category, confidence: rule.confidence,
        title: rule.title, path, line, evidence: lineText, rationale: rule.why,
      });
      if (match[0].length === 0) rule.re.lastIndex++;
    }
  }
  return findings;
}

const files = trackedFiles();
const findings = files.flatMap(scanFile).sort((a, b) =>
  ["CRITICAL", "HIGH", "MEDIUM", "LOW"].indexOf(a.severity) - ["CRITICAL", "HIGH", "MEDIUM", "LOW"].indexOf(b.severity)
  || a.path.localeCompare(b.path) || a.line - b.line
);
const counts = Object.fromEntries(["CRITICAL", "HIGH", "MEDIUM", "LOW"].map(s => [s, findings.filter(f => f.severity === s).length]));
const report = {
  schema_version: "1.0.0",
  generated_at: new Date().toISOString(),
  repository: (() => { try { return execFileSync("git", ["config", "--get", "remote.origin.url"], { encoding: "utf8" }).trim(); } catch { return "unknown"; } })(),
  commit: (() => { try { return execFileSync("git", ["rev-parse", "HEAD"], { encoding: "utf8" }).trim(); } catch { return "unknown"; } })(),
  mode: "read-only-static-heuristics",
  files_scanned: files.length,
  findings_total: findings.length,
  counts,
  findings,
  limitations: [
    "Static pattern matches are leads, not proof of exploitability or runtime failure.",
    "No dependency advisory, live endpoint, database, browser, load or production probe is performed.",
    "A clean scan does not prove the absence of defects.",
    "Every finding requires triage and independent reproduction before certification."
  ]
};

const md = [
  "# Critical Excellence Report",
  "",
  `- Generated: ${report.generated_at}`,
  `- Repository: ${report.repository}`,
  `- Commit: ${report.commit}`,
  `- Mode: ${report.mode}`,
  `- Files scanned: ${report.files_scanned}`,
  `- Findings: ${report.findings_total}`,
  "",
  "## Severity summary",
  "",
  "| Severity | Findings |",
  "|---|---:|",
  ...Object.entries(counts).map(([s, n]) => `| ${s} | ${n} |`),
  "",
  "## Findings",
  "",
  ...(findings.length ? findings.map((f, i) => [
    `### ${i + 1}. [${f.severity}] ${f.title}`,
    `- Hunter: \`${f.hunter}\``,
    `- Rule: \`${f.id}\``,
    `- Location: \`${f.path}:${f.line}\``,
    `- Confidence: ${f.confidence}`,
    `- Evidence: \`${f.evidence.replaceAll("\`", "'")}\``,
    `- Why it matters: ${f.rationale}`,
    "- Status: Needs triage; not independently reproduced",
    ""
  ].join("\n")) : ["No heuristic findings were detected by the current rule set.", "" ]),
  "## Limitations",
  ...report.limitations.map(x => `- ${x}`),
  "",
  "## Certification",
  "",
  "**NOT CERTIFIED.** This report is an initial automated screening result. A human or independent agent must validate findings, run targeted tests and record remediation evidence."
].join("\n");

mkdirSync(outputDir, { recursive: true });
writeFileSync(join(outputDir, "latest.json"), JSON.stringify(report, null, 2) + "\n");
writeFileSync(join(outputDir, "latest.md"), md + "\n");
console.log(md);
if (strict && counts.CRITICAL + counts.HIGH > 0) process.exitCode = 1;
