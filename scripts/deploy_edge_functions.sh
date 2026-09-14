#!/usr/bin/env bash
# Deploy all Supabase edge functions to the live project.
# Run after the migration chain is applied. Secrets are never set by this script.
set -u

PROJECT_REF="${PROJECT_REF:-kgsgqvatyleetyquffya}"
if [ -z "${SUPABASE_ACCESS_TOKEN:-}" ]; then
  echo "ERROR: set SUPABASE_ACCESS_TOKEN" >&2
  exit 2
fi
if ! command -v supabase > /dev/null 2>&1; then
  echo "ERROR: supabase CLI not found" >&2
  exit 2
fi
if [ -n "${ONLY:-}" ]; then
  FUNCTIONS="$ONLY"
else
  FUNCTIONS=$(ls -d supabase/functions/*/ | xargs -n1 basename | grep -v '^_shared$')
fi

# Browser-called functions with user JWTs keep platform verification enabled.
VERIFY_JWT="ask-avenize data-export parse-intent paystack-verify subscription-management"
FAIL=0
for fn in $FUNCTIONS; do
  JWT_FLAG="--no-verify-jwt"
  case " $VERIFY_JWT " in
    *" $fn "*) JWT_FLAG="" ;;
  esac
  echo "── deploying $fn ${JWT_FLAG:-(verify-jwt)}"
  if supabase functions deploy "$fn" --project-ref "$PROJECT_REF" $JWT_FLAG 2>&1 | tail -2; then
    echo "   ok"
  else
    echo "   FAILED"
    FAIL=1
  fi
done

echo
[ "$FAIL" = "0" ] && echo "all functions deployed. Next: bash scripts/verify-production.sh" || echo "some functions failed — re-run with ONLY=\"<name>\""
exit $FAIL
