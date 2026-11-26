#!/usr/bin/env bash
# Consolidated free staging verification. This script never deploys or writes
# to Supabase. Cloudflare Workers Preview deployment is a separate build step.
set -euo pipefail

echo "== Avenize frontend checks =="
npm run lint
npm run test:unit -- --pool=threads --maxWorkers=2 --reporter=dot
npm run test:ui-contract
npm run avenize:localization:format-gate
npm run avenize:brand:check
npm run avenize:ui:constitution

echo "== Avenize production build and static release checks =="
npm run build
npm run verify:cloudflare-build
npm run verify:cloudflare-config

echo "== Rust shared-core verification (pinned toolchain) =="
if ! command -v cargo >/dev/null 2>&1; then
  command -v curl >/dev/null 2>&1 || {
    echo "::error::curl is required to install the pinned Rust toolchain."
    exit 1
  }
  curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs \
    | sh -s -- -y --profile minimal --default-toolchain 1.95.0
  # shellcheck disable=SC1091
  . "$HOME/.cargo/env"
fi
rustup component add rustfmt clippy
cargo fmt --all -- --check
cargo clippy --workspace --all-targets -- -D warnings
cargo test --workspace --locked

echo "== Erlang/OTP verification =="
if command -v erl >/dev/null 2>&1 && command -v rebar3 >/dev/null 2>&1; then
  (cd runtime/beam && rebar3 compile && rebar3 eunit)
elif [ "$(id -u)" -eq 0 ] && command -v apt-get >/dev/null 2>&1; then
  if apt-get update -qq &&
     DEBIAN_FRONTEND=noninteractive apt-get install -y -qq erlang-base erlang-dev erlang-eunit rebar3; then
    (cd runtime/beam && rebar3 compile && rebar3 eunit)
  else
    echo "::warning::Erlang/OTP toolchain could not be installed in this build image; the pinned Dockerfile test remains required."
  fi
else
  echo "::warning::Erlang/OTP toolchain is unavailable in this build image; the pinned Dockerfile test remains required."
fi

echo "STAGING_SOURCE_VERIFICATION_COMPLETE"
