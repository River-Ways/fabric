import { useEffect } from 'react';
import { useLocation } from 'react-router-dom';

type RouteSeo = {
  title: string
  description: string
}

const PUBLIC_ROUTES = new Set([
  '/', '/pricing', '/signup', '/leads', '/lead', '/resources', '/growth',
  '/privacy', '/terms', '/cookies', '/contact',
  '/alternatives', '/answers', '/compare',
])
const PUBLIC_PREFIXES = ['/book/', '/lead/', '/alternatives/', '/answers/', '/compare/', '/industry/']

const SEO: Record<string, RouteSeo> = {
  '/': {
    title: 'Avenize — Your business, in clear view',
    description: 'Your business, in clear view. See what is happening and know what to do next. Avenize connects people, customers, money and work.'
  },
  '/pricing': {
    title: 'Avenize Pricing — Business Operating System Plans',
    description: 'Compare Avenize plans for CRM, sales, finance, people, projects and connected business operations.',
  },
  '/signup': {
    title: 'Create Your Avenize Account',
    description: 'Create your Avenize workspace and bring your customer, people, money and work into one connected business system.',
  },
  '/alternatives': {
    title: 'Avenize Alternatives — Business Software Comparisons',
    description: 'Explore factual Avenize alternatives and understand how connected business operations compare across common software categories.',
  },
  '/answers': {
    title: 'Avenize Answers — Business Operating System Guide',
    description: 'Clear answers about Avenize, business operating systems, security, CRM and connected business operations.',
  },
  '/compare': {
    title: 'Avenize Comparisons — Business Software',
    description: 'Compare Avenize with popular CRM, work management and business software platforms using factual evaluation criteria.',
  },
  '/privacy': { title: 'Avenize Privacy Policy', description: 'Read the Avenize privacy policy and understand how information is handled.' },
  '/terms': { title: 'Avenize Terms of Service', description: 'Review the terms governing Avenize workspace access, account responsibilities, subscriptions, payments, acceptable use and service limitations.' },
  '/cookies': { title: 'Avenize Cookie Policy', description: 'Understand the cookies and similar technologies used by Avenize, how consent works and how to change or withdraw your preferences.' },
  '/contact': { title: 'Contact Avenize', description: 'Find the right Avenize route for product questions, existing workspace guidance, business enquiries, privacy and security information.' },
  '/knowledge': { title: 'Avenize Knowledge', description: 'Explore Avenize guidance and practical business operating information.' },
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
        const industrySeo: Record<string, RouteSeo> = {
          'professional-services': {
            title: 'Avenize for Professional Services',
            description: 'Explore how professional services firms can connect client relationships, project delivery, team responsibilities and financial context with Avenize.',
          },
          construction: {
            title: 'Avenize for Construction Businesses',
            description: 'See how construction and contracting businesses can connect project ownership, procurement activity, people, approvals and financial context.',
          },
          retail: {
            title: 'Avenize for Retail Businesses',
            description: 'Explore how retail and distribution teams can connect customer activity, stock decisions, purchasing, finance and operational follow-through.',
          },
          education: {
            title: 'Avenize for Education Businesses',
            description: 'See how education and training organizations can connect enquiries, programme operations, staff responsibilities, finance and follow-up.',
          },
        }
        if (industrySeo[slug]) return industrySeo[slug]
      }
      if (section === 'answers' && label) {
        return { title: `Avenize Answers: ${label}`, description: `Clear guidance on ${label.toLowerCase()} and connected business operations with Avenize.` }
      }
      if (section === 'compare' && label) {
        const comparisonLabel = label.replace(/^Avenize Vs /, '')
        return { title: `Avenize vs ${comparisonLabel} — Business Software Comparison`, description: `Compare Avenize with ${comparisonLabel} using practical criteria for connected business operations.` }
      }
      return {
        title: `Avenize ${section.charAt(0).toUpperCase() + section.slice(1)} — Business Operating System`,
        description: `Explore Avenize ${section} information for connected business operations.`,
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
    const hostname = window.location.hostname
    const isAppHost = hostname === 'app.avenize.com' || hostname.endsWith('.vercel.app')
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
    ensureMeta('description', isAppHost ? 'Avenize App | Business Operating System' : seo.description)

    let canonicalLink = document.querySelector<HTMLLinkElement>('link[rel="canonical"]')
    if (!canonicalLink) {
      canonicalLink = document.createElement('link')
      canonicalLink.setAttribute('rel', 'canonical')
      document.head.appendChild(canonicalLink)
    }
    canonicalLink.setAttribute('href', canonical)

    document.title = isAppHost ? 'Avenize App | Business Operating System' : seo.title
    setMeta('meta[property="og:url"]', canonical)
    setMeta('meta[name="twitter:url"]', canonical)
    setMeta('meta[property="og:title"]', isAppHost ? 'Avenize App | Business Operating System' : seo.title)
    setMeta('meta[property="og:description"]', isAppHost ? 'Avenize App | Business Operating System' : seo.description)
    setMeta('meta[name="twitter:title"]', isAppHost ? 'Avenize App | Business Operating System' : seo.title)
    setMeta('meta[name="twitter:description"]', isAppHost ? 'Avenize App | Business Operating System' : seo.description)
  }, [location.pathname, location.search])

  return null
}
