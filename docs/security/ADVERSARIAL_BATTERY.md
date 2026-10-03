# Avenize Security Battery

This is the free adversarial layer used before the Strix assessment.

## Evidence model

A scanner finding is not automatically a confirmed vulnerability.

Each finding is handled as:

1. Detected
2. Reproduced against the authorized Avenize target or source
3. Confirmed as exploitable
4. Remediated
5. Re-tested
6. Closed with evidence

## Coverage

- Semgrep Community Edition: source-level security patterns
- Nuclei: authorized live HTTP vulnerability templates
- OWASP ZAP: dynamic web baseline testing
- scripts/security_launch_audit.py: Avenize-specific deterministic controls
- Existing Playwright/Vitest/Supabase tests: business and authorization regression coverage
- Strix: later autonomous adversarial validation when API funding is available

Live active scanning is intentionally restricted to manual workflow_dispatch so normal pull requests do not actively probe production.
