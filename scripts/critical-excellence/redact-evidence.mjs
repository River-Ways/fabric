const SECRET_ASSIGNMENT = /(?<![A-Za-z0-9])(["']?)((?:[A-Za-z0-9]+[_.-])*(?:password|passwd|passphrase|token|access[_-]?token|refresh[_-]?token|api[_-]?key|secret(?:[_-]?key)?|private[_-]?key|authorization|cookie|salary|payroll|bank[_-]?account|account[_-]?number))\1(\s*[:=]\s*)("(?:\\.|[^"\\])*"|'(?:\\.|[^'\\])*'|[^\s,;)}]+)/gi;
const EMAIL = /\b[A-Z0-9._%+-]+@[A-Z0-9.-]+\.[A-Z]{2,}\b/gi;
const JWT = /\beyJ[A-Za-z0-9_-]{8,}\.[A-Za-z0-9_-]{8,}\.[A-Za-z0-9_-]{8,}\b/g;
const BEARER = /\bBearer\s+[A-Za-z0-9._~+\/-]+=*/gi;
const CREDENTIAL_SHAPES = /\b(?:sk_live_[A-Za-z0-9]{16,}|AKIA[0-9A-Z]{16}|gh[pousr]_[A-Za-z0-9]{30,})\b/g;

/** Redact sensitive literals before heuristic source lines enter generated reports. */
export function redactEvidence(value) {
  return String(value)
    .replace(CREDENTIAL_SHAPES, "[REDACTED_CREDENTIAL]")
    .replace(JWT, "[REDACTED_JWT]")
    .replace(BEARER, "Bearer [REDACTED_TOKEN]")
    .replace(EMAIL, "[REDACTED_EMAIL]")
    .replace(SECRET_ASSIGNMENT, (_match, quote, key, separator) => quote + key + quote + separator + "[REDACTED_SENSITIVE]");
}
