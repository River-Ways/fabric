import { describe, it, expect } from 'vitest';
import { readFileSync } from 'node:fs';
import { resolve } from 'node:path';

/**
 * RouteMeta public/private discovery boundary (Discovery Intelligence B3).
 *
 * This test reads the REAL source of src/components/RouteMeta.tsx and the REAL
 * route table in src/App.tsx instead of mirroring the lists by hand. The hand
 * copy this replaced had drifted: it asserted '/v1' was indexable while no such
 * route existed, so crawlers were invited to index a 404. Deriving both sides
 * from source makes that class of drift impossible.
 */

const ROOT = resolve(__dirname, '../../..');
const routeMetaSrc = readFileSync(resolve(ROOT, 'src/components/RouteMeta.tsx'), 'utf8');
const appSrc = readFileSync(resolve(ROOT, 'src/App.tsx'), 'utf8');

function readStringList(name: string): string[] {
  const match = routeMetaSrc.match(new RegExp(`${name}\\s*=\\s*(?:new Set\\()?\\[([^\\]]*)\\]`));
  if (!match) throw new Error(`could not parse ${name} from RouteMeta.tsx`);
  return [...match[1].matchAll(/'([^']+)'/g)].map((m) => m[1]);
}

const PUBLIC_ROUTES = readStringList('PUBLIC_ROUTES');
const PUBLIC_PREFIXES = readStringList('PUBLIC_PREFIXES');

const isPublic = (pathname: string): boolean =>
  PUBLIC_ROUTES.includes(pathname) ||
  PUBLIC_PREFIXES.some((p) => pathname.startsWith(p));

/** Every static path registered in App.tsx. */
const REGISTERED_ROUTES = new Set(
  [...appSrc.matchAll(/path="(\/[^"]*)"/g)].map((m) => m[1]),
);

/** Prefixes App.tsx registers as dynamic routes, e.g. "/book/:slug" -> "/book/". */
const REGISTERED_PREFIXES = [...REGISTERED_ROUTES]
  .filter((r) => r.includes(':'))
  .map((r) => r.slice(0, r.indexOf('/:')) + '/');

/**
 * A route whose trailing segment is an optional param is also valid without it,
 * e.g. "/lead/:source?" serves both "/lead" and "/lead/x". Treat the bare form
 * as registered so the audit does not report a phantom orphan.
 */
const REGISTERED_OPTIONAL_BASES = [...REGISTERED_ROUTES]
  .filter((r) => /\/:[^/]+\?$/.test(r))
  .map((r) => r.slice(0, r.indexOf('/:')));

function hasRoute(pathname: string): boolean {
  if (REGISTERED_ROUTES.has(pathname)) return true;
  if (REGISTERED_OPTIONAL_BASES.includes(pathname)) return true;
  return REGISTERED_PREFIXES.some((p) => pathname.startsWith(p));
}

describe('RouteMeta public/private boundary', () => {
  it('every public route corresponds to a real registered route', () => {
    const orphans = PUBLIC_ROUTES.filter((p) => !hasRoute(p));
    expect(
      orphans,
      `public routes with no route in App.tsx (crawlers would index a 404): ${orphans.join(', ')}`,
    ).toEqual([]);
  });

  it('every public prefix has a matching dynamic route', () => {
    const orphans = PUBLIC_PREFIXES.filter(
      (p) => !REGISTERED_PREFIXES.some((r) => r.startsWith(p)),
    );
    expect(orphans, `public prefixes with no dynamic route: ${orphans.join(', ')}`).toEqual([]);
  });

  it('marketing + signup/login + legal/help routes are indexable', () => {
    for (const p of ['/', '/pricing', '/signup', '/login', '/privacy', '/terms', '/cookies', '/contact', '/knowledge']) {
      expect(isPublic(p), `${p} should be public`).toBe(true);
    }
  });

  it('public booking + lead capture are indexable (incl. dynamic slugs)', () => {
    expect(isPublic('/book')).toBe(true);
    expect(isPublic('/book/acme-roofing')).toBe(true);
    expect(isPublic('/leads')).toBe(true);
    expect(isPublic('/lead')).toBe(true);
  });

  it('the app shell is never indexable', () => {
    for (const p of ['/app', '/app/crm', '/app/finance', '/app/settings', '/app/owner-intelligence']) {
      expect(isPublic(p)).toBe(false);
    }
  });

  it('token-bearing routes are never indexable', () => {
    for (const p of ['/sign/some-token', '/join/invite-123']) {
      expect(isPublic(p)).toBe(false);
    }
  });

  it('operator surfaces are never indexable', () => {
    for (const p of ['/builder', '/platform-ops', '/app/discovery']) {
      expect(isPublic(p)).toBe(false);
    }
  });

  it('auth flow utility routes are never indexable', () => {
    for (const p of ['/onboarding', '/forgot-password', '/update-password', '/auth/callback', '/upgrade']) {
      expect(isPublic(p)).toBe(false);
    }
  });
});
