import { useEffect } from 'react';
import { useLocation } from 'react-router-dom';

/** Runtime robots/canonical boundary for the SPA. */
// Every entry here must correspond to a real registered route. A path that has
// no route is served the NotFound surface, so listing it as public would invite
// crawlers to index a 404. '/v1', '/alternatives', '/answers' and '/compare'
// were listed here with no matching route in App.tsx and were removed.
const PUBLIC_ROUTES = new Set([
  '/', '/pricing', '/signup', '/login', '/book', '/leads', '/lead',
  '/privacy', '/terms', '/cookies', '/contact', '/knowledge',
]);
const PUBLIC_PREFIXES = ['/book/'];

function isPublic(pathname: string): boolean {
  if (PUBLIC_ROUTES.has(pathname)) return true;
  return PUBLIC_PREFIXES.some((prefix) => pathname.startsWith(prefix));
}

function setUrlMeta(selector: string, url: string, attribute: 'href' | 'content') {
  const element = document.querySelector<HTMLLinkElement | HTMLMetaElement>(selector);
  if (element) element.setAttribute(attribute, url);
}

export function RouteMeta() {
  const location = useLocation();

  useEffect(() => {
    const isAppHost = window.location.hostname === 'app.avenize.com';
    const appUrl = `https://app.avenize.com${location.pathname}${location.search}`;
    const marketingUrl = `https://avenize.com${location.pathname}`;
    const content = isAppHost
      ? 'noindex, nofollow'
      : isPublic(location.pathname)
        ? 'index, follow, max-image-preview:large, max-snippet:-1'
        : 'noindex, nofollow';

    let robots = document.querySelector<HTMLMetaElement>('meta[name="robots"]');
    if (!robots) {
      robots = document.createElement('meta');
      robots.setAttribute('name', 'robots');
      document.head.appendChild(robots);
    }
    robots.setAttribute('content', content);

    const canonical = isAppHost ? appUrl : marketingUrl;
    let canonicalLink = document.querySelector<HTMLLinkElement>('link[rel="canonical"]');
    if (!canonicalLink) {
      canonicalLink = document.createElement('link');
      canonicalLink.setAttribute('rel', 'canonical');
      document.head.appendChild(canonicalLink);
    }
    canonicalLink.setAttribute('href', canonical);
    setUrlMeta('meta[property="og:url"]', canonical, 'content');
    setUrlMeta('meta[name="twitter:url"]', canonical, 'content');
    if (isAppHost) {
      document.title = 'Avenize App | Business Operating System';
      setUrlMeta('meta[name="googlebot"]', 'noindex, nofollow', 'content');
    } else {
      document.title = 'Avenize - The Business Operating System | CRM, Projects, Finance in One Platform';
      setUrlMeta('meta[name="googlebot"]', content, 'content');
    }
  }, [location.pathname, location.search]);

  return null;
}
