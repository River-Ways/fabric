#!/usr/bin/env bash
# Canonical production-host definition, shared by every script that probes or
# certifies a host.
#
# WHY THIS IS A SHARED FILE: the approved host was previously defined in five
# places with three different values (app.avenize.com in verify-production.sh,
# production_certification.py, avenize_control_plane.py; avenize.riverwayse.com
# in engineering_health.py and contract-sentinel.yml). Any one of them could
# therefore certify a host the others did not consider production. One
# definition, sourced everywhere, removes the divergence at its source rather
# than re-adding an allowlist per script.
#
# Default-DENY: only hosts listed in AVENIZE_APPROVED_HOSTS can certify.
#
# Usage (from a script):
#   . "$(dirname "$0")/lib/production-hosts.sh"
#   is_approved_production_host "$APP_URL" || { ...refuse...; }
#
# Sourced, not executed: defines functions only.

# The approved production host(s). Comma-separated. Overriding this is an
# explicit, auditable act (e.g. a deliberate production host migration) and is
# never a default.
AVENIZE_APPROVED_HOSTS="${AVENIZE_APPROVED_HOSTS:-app.avenize.com}"

# Extract a bare lowercase hostname from a URL.
# Handles scheme, credentials, port, path, query; keeps an IPv6 literal intact.
avenize_host_of() {
  printf '%s' "$1" \
    | sed -E 's#^[a-zA-Z][a-zA-Z0-9+.-]*://##' \
    | sed -E 's#^[^/@]*@##' \
    | sed -E 's#^(\[[^]]*\]).*#\1#' \
    | sed -E 's#^([^]:/]*).*#\1#' \
    | tr 'A-Z' 'a-z'
}

# Exact-match allowlist check. Returns 0 when approved, 1 otherwise.
# Exact match (not suffix/prefix) is what makes host spoofing impossible:
# app.avenize.com.evil.net resolves to itself and is therefore not approved.
is_approved_production_host() {
  local host
  host="$(avenize_host_of "$1")"
  case ",${AVENIZE_APPROVED_HOSTS}," in
    *",${host},"*) return 0 ;;
    *) return 1 ;;
  esac
}
