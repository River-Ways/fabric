import { readFileSync } from 'node:fs';
import { resolve } from 'node:path';
import { describe, it, expect } from 'vitest';

/**
 * RouteMeta public/private discovery boundary (Discovery Intelligence B3).
 * Locks the contract: marketing/legal surfaces indexable, app shell +
 * token-bearing + operator surfaces noindex. Must stay aligned with
 * public/robots.txt and public/sitemap.xml.
 */

// Mirror of the logic in src/components/RouteMeta.tsx (pure function copy —
// kept in lockstep so the boundary is test-covered without a DOM).
const PUBLIC_ROUTES = new Set([
  '/', '/pricing', '/leads', '/lead',
  '/privacy', '/terms', '/cookies', '/contact',
]);
const PUBLIC_PREFIXES = ['/book/'];
const isPublic = (pathname: string): boolean =>
  PUBLIC_ROUTES.has(pathname) || PUBLIC_PREFIXES.some((p) => pathname.startsWith(p));

describe('RouteMeta public/private boundary', () => {
  it('marketing + legal routes are indexable', () => {
    for (const p of ['/', '/pricing', '/privacy', '/terms', '/cookies', '/contact']) {
      expect(isPublic(p)).toBe(true);
    }
  });

  it('only business-specific booking pages + lead capture are indexable (incl. dynamic slugs)', () => {
    expect(isPublic('/book')).toBe(false);
    expect(isPublic('/book/acme-roofing')).toBe(true);
    expect(isPublic('/leads')).toBe(true);
    expect(isPublic('/lead')).toBe(true);
  });

  it('auth utility routes are never indexable', () => {
    for (const p of ['/signup', '/login', '/v1', '/forgot-password', '/update-password']) {
      expect(isPublic(p)).toBe(false);
    }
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
    for (const p of ['/onboarding', '/auth/callback', '/upgrade']) {
      expect(isPublic(p)).toBe(false);
    }
  });
});


describe('public discovery and route boundary source contract', () => {
  const app = readFileSync(resolve(process.cwd(), 'src/App.tsx'), 'utf8')
  const routeMeta = readFileSync(resolve(process.cwd(), 'src/components/RouteMeta.tsx'), 'utf8')
  const sitemap = readFileSync(resolve(process.cwd(), 'public/sitemap.xml'), 'utf8')

  it('redirects generic booking to contact and preserves business-specific booking', () => {
    expect(app).toContain('<Route path="/book" element={<Navigate to="/contact" replace />} />')
    expect(app).toContain('<Route path="/book/:slug" element={guarded(<PublicAppointments />)} />')
  })

  it('keeps signup, unverified help content and Vercel Preview hosts out of indexing', () => {
    expect(isPublic('/signup')).toBe(false)
    expect(routeMeta).not.toContain("'/signup'")
    expect(isPublic('/knowledge')).toBe(false)
    expect(routeMeta).toContain("hostname.endsWith('.vercel.app')")
  })

  it('keeps only canonical public destinations in the marketing sitemap', () => {
    for (const excluded of ['/signup', '/book', '/knowledge', '/security']) {
      expect(sitemap).not.toContain('https://avenize.com' + excluded + '</loc>')
    }
    expect(sitemap).toContain('https://avenize.com/answers/avenize-security')
  })
})
