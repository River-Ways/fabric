#!/usr/bin/env bash
# Verify the public Cloudflare R2 Tesseract asset contract before PR #100 is merged.
# This deliberately performs real HTTP requests from both production origins and
# never uploads or mutates R2. Upload/configuration remains an infrastructure step.
set -euo pipefail

ASSET_BASE="${TESSERACT_ASSET_BASE:-https://assets.avenize.com/tesseract}"
ORIGINS=("https://avenize.com" "https://app.avenize.com")
ASSETS=(
  "worker.min.js"
  "tesseract-core-lstm.wasm"
  "tesseract-core-lstm.wasm.js"
  "tesseract-core-relaxedsimd-lstm.wasm"
  "tesseract-core-relaxedsimd-lstm.wasm.js"
  "lang/eng.traineddata.gz"
)

failures=0

check_asset() {
  local asset="$1"
  local url="${ASSET_BASE}/${asset}"
  local origin="$2"
  local headers

  if ! headers="$(curl -fsSIL --max-time 20 -H "Origin: ${origin}" "$url")"; then
    echo "FAIL  ${origin}  ${asset}  HTTP request failed"
    failures=$((failures + 1))
    return
  fi

  local status
  status="$(printf '%s\n' "$headers" | awk '$1 ~ /^HTTP\// {code=$2} END {print code}')"
  local allow_origin
  allow_origin="$(printf '%s\n' "$headers" | awk -F': ' 'tolower($1)=="access-control-allow-origin" {print $2}' | tr -d '\r' | tail -1)"

  if [[ "$status" != "200" ]]; then
    echo "FAIL  ${origin}  ${asset}  HTTP ${status}"
    failures=$((failures + 1))
  elif [[ "$allow_origin" != "*" && "$allow_origin" != "$origin" ]]; then
    echo "FAIL  ${origin}  ${asset}  ACAO=${allow_origin:-<missing>}"
    failures=$((failures + 1))
  else
    echo "PASS  ${origin}  ${asset}  HTTP 200  ACAO=${allow_origin}"
  fi
}

echo "R2 OCR asset verification: ${ASSET_BASE}"
for origin in "${ORIGINS[@]}"; do
  for asset in "${ASSETS[@]}"; do
    check_asset "$asset" "$origin"
  done
done

if (( failures > 0 )); then
  echo
  echo "R2 OCR ASSET CONTRACT: FAIL (${failures} failed checks)"
  exit 1
fi

echo
echo "R2 OCR ASSET CONTRACT: PASS"
