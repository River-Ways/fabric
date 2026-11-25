/**
 * Shared deterministic heuristic rules. Matches are investigation leads, never proof.
 */
export const RULES = [
 ["SEC-EVAL-001","security-hunter","HIGH","Security","high",/\beval\s*\(|\bnew\s+Function\s*\(/g,"Dynamic code execution","Review whether untrusted input can reach dynamic execution."],
 ["SEC-HTML-002","security-hunter","HIGH","Security","medium",/dangerouslySetInnerHTML\s*=|\binnerHTML\s*=/g,"Raw HTML injection sink","Verify sanitization and trust boundaries."],
 ["SEC-SECRET-003","secret-hunter","CRITICAL","Secrets","medium",/\b(?:sk_live_[A-Za-z0-9]{16,}|AKIA[0-9A-Z]{16}|gh[pousr]_[A-Za-z0-9]{30,})\b/g,"Possible hard-coded credential","Verify whether this credential-shaped value is genuine; rotate if exposed."],
 ["BUG-EMPTY-CATCH-001","bughunter","MEDIUM","Correctness","medium",/catch\s*(?:\([^)]*\))?\s*\{\s*\}/g,"Empty exception handler","An exception is swallowed without visible handling."],
 ["ERR-CONSOLE-001","error-hunter","LOW","Observability","low",/\bconsole\.(?:log|debug)\s*\(/g,"Console output in source","Check for noisy output or sensitive data exposure."],
 ["QUAL-TODO-001","code-quality-hunter","LOW","Maintainability","low",/\b(?:TODO|FIXME|XXX)\b/g,"Unresolved engineering marker","Triage whether this marker represents unfinished work."],
 ["QUAL-TS-IGNORE-001","code-quality-hunter","MEDIUM","Type safety","medium",/@ts-ignore\b/g,"TypeScript check suppressed","Replace with a narrow justified suppression or type-safe fix."],
 ["QUAL-LINT-DISABLE-001","code-quality-hunter","LOW","Maintainability","low",/eslint-disable(?:-next-line|-line)?\b|oxlint-disable(?:-next-line|-line)?\b/g,"Lint rule suppression","Review scope, justification and expiry."],
 ["DB-RAW-SQL-001","database-hunter","MEDIUM","Database","medium",/\$\{[^}]+\}[^\n]{0,80}(?:SELECT|INSERT|UPDATE|DELETE)\b|(?:SELECT|INSERT|UPDATE|DELETE)[^\n]{0,100}\$\{[^}]+\}/gi,"SQL keyword near template interpolation","Review whether this is actual SQL construction; keyword proximity alone is not proof of injection."],
 ["DB-RAW-SQL-002","database-hunter","HIGH","Database","high",/(?:\b(?:sql|query)\s*=\s*`(?=[^`]*\b(?:SELECT|INSERT|UPDATE|DELETE)\b)[^`]*\$\{[^}]+\}[^`]*`|\b(?:query|execute)\s*\(\s*`(?=[^`]*\b(?:SELECT|INSERT|UPDATE|DELETE)\b)[^`]*\$\{[^}]+\}[^`]*`|\bsql`(?=[^`]*\b(?:SELECT|INSERT|UPDATE|DELETE)\b)[^`]*\$\{[^}]+\}[^`]*`)/gi,"Interpolated SQL passed to query execution","Verify parameterization; interpolation in an SQL execution context can enable injection."],
 ["DB-DESTRUCTIVE-002","database-hunter","HIGH","Database","low",/(?:^|[;\n]\s*)(?:EXECUTE\s+[\'"])?DROP\s+(?:TABLE|SCHEMA|DATABASE)\b/gi,"Destructive SQL statement","Confirm migration ordering, safeguards and intended scope."],
 ["API-URL-001","api-hunter","MEDIUM","API","low",/fetch\s*\(\s*['"\`]https?:\/\//g,"Hard-coded external API endpoint","Check environment configuration and test isolation."],
 ["PERF-LOOP-001","performance-hunter","MEDIUM","Performance","low",/for\s*\([^)]*\)\s*\{[^}]{0,300}await\s+/gs,"Await inside loop","Check whether sequential work can safely be batched."],
 ["A11Y-IMG-ALT-001","accessibility-hunter","LOW","Accessibility","low",/<img\b(?![^>]*\balt\s*=)[^>]*>/gi,"Image without visible alt attribute","Verify alternative text or intentional decorative treatment."],
 ["REG-SKIP-001","regression-hunter","MEDIUM","Testing","low",/\b(?:it|test|describe)\.(?:skip|only)\s*\(/g,"Skipped or focused test","Ensure skipped tests are intentional."],
 ["TEST-ASSERT-001","test-coverage-hunter","LOW","Testing","low",/\b(?:test|it)\s*\([^\n]{0,160},\s*\(\)\s*=>\s*\{\s*\}\s*\)/g,"Test with empty body","Check for test cases without assertions or meaningful actions."],
 ["INFRA-HTTP-001","infrastructure-hunter","MEDIUM","Infrastructure","low",/\bhttp:\/\//g,"Plain HTTP URL in source/config","Verify this is not a production service endpoint."],
 ["REL-TIMEOUT-001","reliability-hunter","MEDIUM","Reliability","low",/fetch\s*\([^\n]{0,180}\)(?![^\n]{0,80}AbortSignal|signal\s*:)/g,"Network request without nearby timeout signal","Verify bounded timeouts and cancellation in context."],
 ["ARCH-CYCLE-001","architecture-hunter","LOW","Architecture","low",/from\s+['"][^'"]+\/\.\.\/\.\.\//g,"Deep relative import","Review module boundaries and coupling."],
 ["DATA-LOG-001","data-integrity-hunter","MEDIUM","Data integrity","low",/console\.(?:log|debug)\s*\([^\n]*(?:email|password|token|salary|payroll|secret)/gi,"Possible sensitive data in log statement","Verify whether sensitive data can enter logs."],
 ["THREAT-DEBUG-001","threat-hunter","MEDIUM","Threat detection","low",/\b(?:debug|test)\s*[:=]\s*true\b/gi,"Debug/test flag enabled in source","Verify the flag cannot weaken production security controls."],
 ["DEP-UNPINNED-001","dependency-hunter","LOW","Dependencies","low",/"[^"]+"\s*:\s*["'](?:\*|latest|next)["']/g,"Unpinned dependency range","Review reproducibility and supply-chain policy."]
];
export const SEVERITIES = ["CRITICAL","HIGH","MEDIUM","LOW","INFO"];
