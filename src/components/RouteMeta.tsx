import { useEffect } from 'react';
import { useLocation } from 'react-router-dom';

type RouteSeo = {
  title: string
  description: string
}

const PUBLIC_ROUTES = new Set([
  '/', '/pricing', '/signup', '/book', '/leads', '/lead', '/resources', '/growth',
  '/privacy', '/terms', '/cookies', '/contact', '/knowledge',
  '/alternatives', '/answers', '/compare',
])
const PUBLIC_PREFIXES = ['/book/', '/lead/', '/alternatives/', '/answers/', '/compare/', '/industry/']

const SEO: Record<string, RouteSeo> = {
  '/': {
    title: 'avenize — The Home of Human Progress',
    description: 'Run it all. One place. avenize brings customers, people, money and work together so you can see what is happening, understand what matters and move forward.',
  },
  '/pricing': {
    title: 'avenize pricing — Run it all. One place.',
    description: 'Compare avenize plans for CRM, sales, finance, people, projects and connected business operations.',
  },
  '/signup': {
    title: 'Create your avenize account',
    description: 'Create your avenize workspace and bring your customer, people, money and work into one connected business system.',
  },
  '/book': {
    title: 'Book an avenize business consultation',
    description: 'Talk with avenize about bringing your business operations, customers, money and work into one connected system.',
  },
  '/alternatives': {
    title: 'avenize alternatives — business software comparisons',
    description: 'Explore factual avenize alternatives and understand how connected business operations compare across common software categories.',
  },
  '/answers': {
    title: 'avenize answers — connected business guidance',
    description: 'Clear answers about avenize, business operating systems, security, CRM and connected business operations.',
  },
  '/compare': {
    title: 'avenize comparisons — business software',
    description: 'Compare avenize with popular CRM, work management and business software platforms using factual evaluation criteria.',
  },
  '/privacy': { title: 'avenize privacy policy', description: 'Read the avenize privacy policy and understand how information is handled.' },
  '/terms': { title: 'avenize terms of service', description: 'Read the avenize terms of service governing use of the platform.' },
  '/cookies': { title: 'avenize cookie policy', description: 'Read the avenize cookie policy and manage your cookie preferences.' },
  '/contact': { title: 'Contact avenize', description: 'Contact avenize for product, support and business enquiries.' },
  '/knowledge': { title: 'avenize knowledge', description: 'Explore avenize guidance and practical business operating information.' },
}

function isPublic(pathname: string): boolean {
  if (PUBLIC_ROUTES.has(pathname)) return true
  return PUBLIC_PREFIXES.some((prefix) => pathname.startsWith(prefix))
}

function routeSeo(pathname: string): RouteSeo {
  if (SEO[pathname]) return SEO[pathname]
  for (const prefix of PUBLIC_PREFIXES) {
    if (pathname.startsWith(prefix)) {
      const section = prefix.slice(1, -1)
      const slug = pathname.slice(prefix.length).split('/')[0]
      const label = slug.split('-').map((word) => word.charAt(0).toUpperCase() + word.slice(1)).join(' ')
      if (section === 'industry' && label) {
        return { title: `avenize for ${label.toLowerCase()} businesses`, description: `Connect customers, people, money and work for ${label.toLowerCase()} businesses with avenize.` }
      }
      if (section === 'answers' && label) {
        return { title: `avenize answers: ${label.toLowerCase()}`, description: `Clear guidance on ${label.toLowerCase()} and connected business operations with avenize.` }
      }
      if (section === 'compare' && label) {
        const comparisonLabel = label.replace(/^avenize Vs /, '')
        return { title: `avenize vs ${comparisonLabel} — business software comparison`, description: `Compare avenize with ${comparisonLabel} using practical criteria for connected business operations.` }
      }
      return {
        title: `avenize ${section} — Run it all. One place.`,
        description: `Explore avenize ${section} information for connected business operations.`,
      }
    }
  }
  return SEO['/']
}

function setMeta(selector: string, value: string, attribute = 'content'): void {
  const element = document.querySelector<HTMLMetaElement>(selector)
  if (element) element.setAttribute(attribute, value)
}

function ensureMeta(name: string, value: string): void {
  let element = document.querySelector<HTMLMetaElement>(`meta[name="${name}"]`)
  if (!element) {
    element = document.createElement('meta')
    element.setAttribute('name', name)
    document.head.appendChild(element)
  }
  element.setAttribute('content', value)
}

export function RouteMeta() {
  const location = useLocation()

  useEffect(() => {
    const isAppHost = window.location.hostname === 'app.avenize.com'
    const seo = routeSeo(location.pathname)
    const appUrl = `https://app.avenize.com${location.pathname}`
    const marketingUrl = `https://avenize.com${location.pathname}`
    const content = isAppHost
      ? 'noindex, nofollow'
      : isPublic(location.pathname)
        ? 'index, follow, max-image-preview:large, max-snippet:-1'
        : 'noindex, nofollow'
    const canonical = isAppHost ? appUrl : marketingUrl

    ensureMeta('robots', content)
    ensureMeta('googlebot', content)
    ensureMeta('description', isAppHost ? 'avenize app' : seo.description)

    let canonicalLink = document.querySelector<HTMLLinkElement>('link[rel="canonical"]')
    if (!canonicalLink) {
      canonicalLink = document.createElement('link')
      canonicalLink.setAttribute('rel', 'canonical')
      document.head.appendChild(canonicalLink)
    }
    canonicalLink.setAttribute('href', canonical)

    document.title = isAppHost ? 'avenize app' : seo.title
    setMeta('meta[property="og:url"]', canonical)
    setMeta('meta[name="twitter:url"]', canonical)
    setMeta('meta[property="og:title"]', isAppHost ? 'avenize app' : seo.title)
    setMeta('meta[property="og:description"]', isAppHost ? 'avenize app' : seo.description)
    setMeta('meta[name="twitter:title"]', isAppHost ? 'avenize app' : seo.title)
    setMeta('meta[name="twitter:description"]', isAppHost ? 'avenize app' : seo.description)
  }, [location.pathname, location.search])

  return null
}
