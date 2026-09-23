import { describe, it, expect } from 'vitest';

/**
 * RouteMeta public/private discovery boundary (Discovery Intelligence B3).
 * Locks the contract: marketing/legal surfaces indexable, app shell +
 * token-bearing + operator surfaces noindex. Must stay aligned with
 * public/robots.txt and public/sitemap.xml.
 */

// Mirror of the logic in src/components/RouteMeta.tsx (pure function copy —
// kept in lockstep so the boundary is test-covered without a DOM).
//
// The retired /privacy and /terms paths are deliberately absent: they are
// redirects now, and leaving them here would keep the old routes advertiseable.
// Legal content lives under /legal/*, which robots.txt allows and the sitemap
// lists, so the whole namespace is public.
const PUBLIC_ROUTES = new Set([
  '/', '/v1', '/pricing', '/signup', '/login', '/book', '/leads', '/lead',
  '/cookies', '/contact', '/knowledge', '/trust',
]);
const PUBLIC_PREFIXES = ['/book/', '/legal/'];
const isPublic = (pathname: string): boolean =>
  PUBLIC_ROUTES.has(pathname) || PUBLIC_PREFIXES.some((p) => pathname.startsWith(p));

describe('RouteMeta public/private boundary', () => {
  it('marketing + signup/login + legal/help routes are indexable', () => {
    for (const p of ['/', '/v1', '/pricing', '/signup', '/login', '/cookies', '/contact', '/knowledge', '/trust']) {
      expect(isPublic(p)).toBe(true);
    }
  });

  it('legal documents are indexable under their canonical path', () => {
    for (const p of ['/legal/privacy', '/legal/terms', '/legal/cookies', '/legal/subprocessors', '/legal/ai-transparency']) {
      expect(isPublic(p)).toBe(true);
    }
  });

  it('the retired legal paths stay out of the index regardless of the redirect', () => {
    // These redirect, but a redirect target is still crawlable content. Keeping
    // them non-public stops the old URLs competing with /legal/* for the same
    // queries and matches the canonical link the page emits.
    for (const p of ['/privacy', '/terms']) {
      expect(isPublic(p)).toBe(false);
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
