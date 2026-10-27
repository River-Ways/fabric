import { assertEquals, assert } from "https://deno.land/std@0.224.0/assert/mod.ts";
import {
  resolveRelyingParty,
  defaultOriginsFor,
  isLocalHost,
  PRODUCTION_RP_ID,
  PRODUCTION_ORIGINS,
  LOCAL_RP_ID,
} from "./webauthnRelyingParty.ts";

// The production regression this suite exists for: an unconfigured deployment
// previously advertised `localhost` as its RP ID, which can never match
// app.avenize.com, so every passkey ceremony on the production host failed.

Deno.test("unconfigured production resolves to the production RP ID, never localhost", () => {
  const rp = resolveRelyingParty({});
  assertEquals(rp.rpID, PRODUCTION_RP_ID);
  assertEquals(rp.isLocal, false);
  assert(rp.rpID !== LOCAL_RP_ID, "an unconfigured deployment must not default to localhost");
});

Deno.test("production origins match the production RP ID", () => {
  const rp = resolveRelyingParty({});
  assertEquals(rp.origins, [...PRODUCTION_ORIGINS]);
  // The origin must be an origin the RP ID can actually satisfy.
  for (const origin of rp.origins) {
    assert(origin.endsWith(rp.rpID), `${origin} does not belong to RP ID ${rp.rpID}`);
  }
});

Deno.test("empty and whitespace-only env values are treated as unset", () => {
  for (const value of ["", "   "]) {
    const rp = resolveRelyingParty({ WEBAUTHN_RP_ID: value, WEBAUTHN_ORIGINS: value });
    assertEquals(rp.rpID, PRODUCTION_RP_ID);
    assertEquals(rp.origins, [...PRODUCTION_ORIGINS]);
  }
});

Deno.test("localhost requires an explicit opt-in", () => {
  const withoutOptIn = resolveRelyingParty({ WEBAUTHN_ALLOW_LOCALHOST: 'false' });
  assertEquals(withoutOptIn.rpID, PRODUCTION_RP_ID);

  const withOptIn = resolveRelyingParty({ WEBAUTHN_ALLOW_LOCALHOST: 'true' });
  assertEquals(withOptIn.rpID, LOCAL_RP_ID);
  assertEquals(withOptIn.isLocal, true);
  assert(withOptIn.origins.every((o) => o.includes('localhost') || o.includes('127.0.0.1')));
});

Deno.test("only the exact string true unlocks localhost", () => {
  for (const value of ["TRUE", "True", "1", "yes", " true", "true "]) {
    const rp = resolveRelyingParty({ WEBAUTHN_ALLOW_LOCALHOST: value });
    assertEquals(rp.rpID, PRODUCTION_RP_ID, `WEBAUTHN_ALLOW_LOCALHOST=${JSON.stringify(value)} must not unlock localhost`);
  }
});

Deno.test("an explicit RP ID always wins", () => {
  const rp = resolveRelyingParty({ WEBAUTHN_RP_ID: 'passkeys.example.com', WEBAUTHN_ALLOW_LOCALHOST: 'true' });
  assertEquals(rp.rpID, 'passkeys.example.com');
  assertEquals(rp.isLocal, false);
});

Deno.test("explicit origins are honoured for an explicit RP ID", () => {
  const rp = resolveRelyingParty({
    WEBAUTHN_RP_ID: PRODUCTION_RP_ID,
    WEBAUTHN_ORIGINS: 'https://app.avenize.com, https://preview.avenize.com',
  });
  assertEquals(rp.origins, ['https://app.avenize.com', 'https://preview.avenize.com']);
});

Deno.test("an explicit RP ID with no origins derives them from the RP ID", () => {
  const rp = resolveRelyingParty({ WEBAUTHN_RP_ID: 'preview.avenize.com' });
  assertEquals(rp.origins, ['https://preview.avenize.com']);

  const local = resolveRelyingParty({ WEBAUTHN_RP_ID: 'localhost' });
  assertEquals(local.isLocal, true);
  assert(local.origins.length > 0);
});

Deno.test("defaultOriginsFor derives a matching origin for every RP ID", () => {
  assertEquals(defaultOriginsFor(PRODUCTION_RP_ID), ['https://app.avenize.com']);
  assertEquals(defaultOriginsFor('preview.avenize.com'), ['https://preview.avenize.com']);
  assert(defaultOriginsFor('localhost').every((o) => o.startsWith('http://')));
});

Deno.test("isLocalHost recognises loopback forms only", () => {
  assertEquals(isLocalHost('localhost'), true);
  assertEquals(isLocalHost('127.0.0.1'), true);
  assertEquals(isLocalHost('[::1]'), true);
  assertEquals(isLocalHost('app.avenize.com'), false);
  // A host that merely contains "localhost" is not loopback.
  assertEquals(isLocalHost('localhost.avenize.com'), false);
  assertEquals(isLocalHost('notlocalhost'), false);
});

Deno.test("the production RP ID is an effective domain of the production origin", () => {
  // WebAuthn requires the RP ID to be equal to or a registrable suffix of the
  // origin's host. This guards against a future edit that changes one without
  // the other.
  for (const origin of PRODUCTION_ORIGINS) {
    const host = new URL(origin).hostname;
    assert(
      host === PRODUCTION_RP_ID || host.endsWith('.' + PRODUCTION_RP_ID),
      `${host} cannot satisfy RP ID ${PRODUCTION_RP_ID}`,
    );
  }
});

Deno.test("no configuration path returns an empty origin list", () => {
  const cases = [
    {},
    { WEBAUTHN_ALLOW_LOCALHOST: 'true' },
    { WEBAUTHN_RP_ID: PRODUCTION_RP_ID },
    { WEBAUTHN_RP_ID: 'localhost' },
    { WEBAUTHN_ORIGINS: '   ' },
  ];
  for (const env of cases) {
    const rp = resolveRelyingParty(env);
    assert(rp.origins.length > 0, `empty origins for ${JSON.stringify(env)}`);
    assert(rp.rpID.length > 0, `empty RP ID for ${JSON.stringify(env)}`);
  }
});
