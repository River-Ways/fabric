import { useEffect } from 'react'
import MarketingFooter from '../components/MarketingFooter'
import { AvenizeMark } from '../components/AvenizeMark'
import { ArrowRight, BookOpen, CheckCircle2, Search } from 'lucide-react'
import { Link, useParams } from 'react-router-dom'
import { captureAttribution } from '../lib/attribution'

type Answer = {
  title: string
  eyebrow: string
  summary: string
  points: string[]
  related: { label: string; href: string }[]
}

const ANSWERS: Record<string, Answer> = {
  'what-is-avenize': {
    eyebrow: 'Avenize answer',
    title: 'What is Avenize?',
    summary: 'Avenize is a business operating system that connects customers, sales, money, people, projects, meetings and everyday work around shared business records.',
    points: [
      'It brings related business activity into connected workflows rather than treating each department as an isolated system.',
      'Different roles can work from views and actions relevant to their responsibilities.',
      'Business intelligence is built from recorded business activity and is presented with context rather than invented certainty.',
    ],
    related: [{ label: 'Free business tools', href: '/growth' }, { label: 'Business resources', href: '/resources' }],
  },
  'business-operating-system': {
    eyebrow: 'Business operating system',
    title: 'What is a business operating system?',
    summary: 'A business operating system connects the recurring work of running a company: customers, sales, finance, people, projects, operations and decisions.',
    points: [
      'The useful unit is the relationship between business records, not simply the number of modules in a product.',
      'A connected operating view helps owners and teams follow an activity from its source through work, ownership and commercial effect.',
      'The right structure depends on the organization. A business operating system should adapt to real operating relationships and permissions.',
    ],
    related: [{ label: 'How Avenize works', href: '/' }, { label: 'Resources', href: '/resources' }],
  },
  'avenize-security': {
    eyebrow: 'Security',
    title: 'How does Avenize approach security?',
    summary: 'Avenize uses layered authorization and tenant-aware controls across application, database and operational boundaries.',
    points: [
      'Business data access is designed around authenticated membership and row-level security at the database boundary.',
      'Privileged operations use explicit backend boundaries rather than relying on browser-side checks alone.',
      'Security, privacy and payment claims should be evaluated against the current production controls and applicable documentation; this page is a plain-language overview, not a security certification.',
    ],
    related: [{ label: 'Privacy policy', href: '/privacy' }, { label: 'Contact Avenize', href: '/contact' }],
  },
  'avenize-vs-crm': {
    eyebrow: 'Product question',
    title: 'How is Avenize different from a CRM?',
    summary: 'A CRM primarily organizes customer and sales relationships. Avenize is designed to connect those relationships with the wider business work that follows.',
    points: [
      'CRM workflows cover leads, contacts, opportunities and customer activity.',
      'Avenize extends the connected view into finance, people, projects, operations, meetings and business intelligence.',
      'The practical difference is the scope of the operating model: a CRM can be one part of the business system, while Avenize aims to connect the surrounding work as well.',
    ],
    related: [{ label: 'See the business view', href: '/' }, { label: 'Compare options', href: '/compare' }],
  },
  'multi-subsidiary': {
    eyebrow: 'Organization structure',
    title: 'Can Avenize support multiple companies or subsidiaries?',
    summary: 'Avenize is designed for organizations that need business relationships, subsidiaries and operating responsibilities represented without losing the boundaries between entities.',
    points: [
      'Organizations can represent parent and subsidiary relationships as part of their business structure.',
      'Access and records remain subject to the applicable business membership and authorization rules.',
      'The operating model can keep shared governance visible while preserving entity-specific records where the data model requires separation.',
    ],
    related: [{ label: 'Industry examples', href: '/industry/professional-services' }, { label: 'Get started', href: '/signup' }],
  },
  'replace-multiple-business-apps': {
    eyebrow: 'Business systems',
    title: 'Can Avenize replace multiple business applications?',
    summary: 'Avenize is designed to consolidate connected business workflows, but whether it can replace a particular collection of tools depends on the workflows, integrations and requirements of that business.',
    points: [
      'The strongest consolidation case is where teams repeatedly move the same customer, work, people or financial context between separate systems.',
      'Specialized external systems can remain appropriate when they provide capabilities Avenize does not own or when an integration is the better boundary.',
      'The goal is not to remove software for its own sake; it is to reduce disconnected business context and make the operating picture easier to understand.',
    ],
    related: [{ label: 'Free business tools', href: '/growth' }, { label: 'Business resources', href: '/resources' }],
  },
}

export default function PublicAnswers() {
  const { slug } = useParams()
  useEffect(() => {
    captureAttribution()
    const title = answerForSlug(slug)?.title ?? 'Avenize Answers — Business Operating System'
    const description = answerForSlug(slug)?.summary ?? 'Plain-language answers about Avenize, business operating systems, security and connected business workflows.'
    document.title = title + ' | Avenize'
    setMeta('description', description)
    setCanonical(window.location.origin + window.location.pathname)
  }, [slug])
  const answer = slug ? ANSWERS[slug] : null

  if (!answer) {
    return (
      <div>
      <main className="min-h-screen bg-[var(--av-home-bg)] text-[var(--av-text)]">
        <PublicHeader />
        <section className="max-w-6xl mx-auto px-4 sm:px-6 py-20">
          <p className="text-sm font-semibold uppercase tracking-[.14em] text-[var(--av-primary)]">Avenize answers</p>
          <h1 className="mt-3 text-4xl sm:text-5xl font-semibold tracking-tight">Clear answers about running a business with Avenize.</h1>
          <p className="mt-5 max-w-3xl text-lg leading-8 text-[var(--av-text-secondary)]">Plain-language answers for people evaluating a business operating system, its security model and the kinds of work it can connect.</p>
          <div className="grid md:grid-cols-2 lg:grid-cols-3 gap-4 mt-10">
            {Object.entries(ANSWERS).map(([key, item]) => (
              <Link key={key} to={'/answers/' + key} className="av-card p-6 hover:-translate-y-1 transition">
                <Search size={19} className="text-[var(--av-primary)]" />
                <h2 className="mt-4 font-semibold">{item.title}</h2>
                <p className="mt-2 text-sm leading-6 text-[var(--av-text-secondary)]">{item.summary}</p>
                <span className="mt-4 inline-flex items-center gap-2 text-sm font-semibold text-[var(--av-primary)]">Read answer <ArrowRight size={14} /></span>
              </Link>
            ))}
          </div>
        </section>
      </main>
      <MarketingFooter />
      </div>
    )
  }

  return (
    <div>
      <main className="min-h-screen bg-[var(--av-home-bg)] text-[var(--av-text)]">
      <PublicHeader />
      <article className="max-w-4xl mx-auto px-4 sm:px-6 py-16 sm:py-24">
        <div className="text-sm font-semibold uppercase tracking-[.14em] text-[var(--av-primary)]">{answer.eyebrow}</div>
        <h1 className="mt-3 text-4xl sm:text-6xl font-semibold tracking-tight">{answer.title}</h1>
        <p className="mt-6 text-xl leading-9 text-[var(--av-text-secondary)]">{answer.summary}</p>
        <div className="mt-10 av-card p-6 sm:p-8">
          <h2 className="text-xl font-semibold">What to know</h2>
          <div className="mt-5 space-y-5">
            {answer.points.map((point) => (
              <div key={point} className="flex gap-3 text-sm sm:text-base leading-7">
                <CheckCircle2 size={19} className="mt-1 shrink-0 text-[var(--av-success)]" />
                <p>{point}</p>
              </div>
            ))}
          </div>
        </div>
        <div className="mt-8 flex flex-wrap gap-3">
          {answer.related.map((item) => (
            <Link key={item.href} to={item.href} className="inline-flex min-h-11 items-center gap-2 rounded-xl px-4 bg-[var(--av-primary)] text-[var(--av-color-parchment)] text-sm font-semibold">
              {item.label} <ArrowRight size={15} />
            </Link>
          ))}
        </div>
        <div className="mt-12 border-t border-[var(--av-border)] pt-7">
          <Link to="/answers" className="inline-flex items-center gap-2 text-sm font-medium text-[var(--av-primary)]"><BookOpen size={16} /> Browse all answers</Link>
        </div>
      </article>
    </main>
      <MarketingFooter />
      </div>
  )
}

function answerForSlug(slug?: string) { return slug ? ANSWERS[slug] : undefined }

function setMeta(name: string, content: string) {
  let el = document.querySelector(`meta[name="${name}"]`) as HTMLMetaElement | null
  if (!el) { el = document.createElement('meta'); el.name = name; document.head.appendChild(el) }
  el.content = content
}

function setCanonical(href: string) {
  let el = document.querySelector('link[rel="canonical"]') as HTMLLinkElement | null
  if (!el) { el = document.createElement('link'); el.rel = 'canonical'; document.head.appendChild(el) }
  el.href = href
}

function PublicHeader() {
  return (
    <header className="border-b border-[var(--av-border)] bg-[var(--av-color-parchment)]/85 backdrop-blur-xl">
      <div className="max-w-6xl mx-auto px-4 sm:px-6 py-5 flex items-center justify-between gap-4">
        <Link to="/" className="inline-flex items-center gap-2 font-semibold text-lg tracking-tight"><AvenizeMark size={28} aria-label="avenize" /><span>Avenize</span></Link>
        <div className="flex items-center gap-2">
          <Link to="/resources" className="hidden sm:inline-flex min-h-10 items-center px-3 text-sm text-[var(--av-text-secondary)]">Resources</Link>
          <Link to="/signup" className="inline-flex min-h-10 items-center gap-2 rounded-xl px-4 text-sm font-semibold bg-[var(--av-primary)] text-[var(--av-color-parchment)]">Get started <ArrowRight size={15} /></Link>
        </div>
      </div>
    </header>
  )
}
