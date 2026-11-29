import test from "node:test";
import assert from "node:assert/strict";
import {redactEvidence} from "./redact-evidence.mjs";

test("redacts credential-shaped strings, JWTs and bearer tokens", () => {
  const source = "token=ghp_abcdefghijklmnopqrstuvwxyz1234567890 Bearer abc.def.ghi eyJabcdefgh.abcdefgh.abcdefgh";
  const result = redactEvidence(source);
  assert.doesNotMatch(result, /ghp_abcdefghijklmnopqrstuvwxyz1234567890/);
  assert.doesNotMatch(result, /Bearer abc\.def\.ghi/);
  assert.doesNotMatch(result, /eyJabcdefgh\.abcdefgh\.abcdefgh/);
  assert.match(result, /REDACTED/);
});

test("redacts email addresses and sensitive field values", () => {
  const result = redactEvidence("email=ceo@example.org password=hunter2 salary=450000");
  assert.doesNotMatch(result, /ceo@example\.org|hunter2|450000/);
  assert.match(result, /REDACTED_EMAIL/);
  assert.equal((result.match(/REDACTED_SENSITIVE/g) ?? []).length, 2);
});

test("redacts complete quoted multi-word secrets and JSON-style keys", () => {
  const source = 'password="correct horse battery staple" \'api_key\': \'secret phrase with spaces\'';
  const result = redactEvidence(source);
  assert.doesNotMatch(result, /correct horse battery staple|secret phrase with spaces/);
  assert.equal((result.match(/REDACTED_SENSITIVE/g) ?? []).length, 2);
});

test("redacts quoted secrets behind compound (underscore/hyphen) keys", () => {
  const source = [
    'client_secret="oauth client value"',
    'db_password="primary db value"',
    'user_token="session value here"',
    'private_key="rsa private value"',
    'passphrase="signing key phrase"',
    '{"client_secret": "json client value"}',
  ].join(" ");
  const result = redactEvidence(source);
  for (const leaked of [
    "oauth client value",
    "primary db value",
    "session value here",
    "rsa private value",
    "signing key phrase",
    "json client value",
  ]) {
    assert.doesNotMatch(result, new RegExp(leaked.replaceAll(" ", "\\s+")));
  }
  assert.equal((result.match(/REDACTED_SENSITIVE/g) ?? []).length, 6);
});

test("preserves non-sensitive evidence and is safe for repeated application", () => {
  const source = "route=/projects status=401 policy=tenant_scoped";
  assert.equal(redactEvidence(source), source);
  assert.equal(redactEvidence(redactEvidence(source)), source);
});
