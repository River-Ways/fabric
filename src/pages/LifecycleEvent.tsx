import { Link, useParams } from 'react-router-dom'
import { ArrowLeft } from 'lucide-react'
import LifecyclePanel from '../components/LifecyclePanel'

export default function LifecycleEventPage(){
 const {eventId}=useParams<{eventId:string}>()
 return <main className="min-h-full bg-[var(--av-bg)] p-4 sm:p-6"><div className="max-w-3xl mx-auto"><Link to="/app" className="inline-flex items-center gap-2 text-sm text-[var(--av-text-muted)] hover:text-[var(--av-text)] mb-4"><ArrowLeft size={16}/>Back to workspace</Link>{eventId?<LifecyclePanel eventId={eventId}/>:<div className="rounded-2xl border border-[var(--av-border)] bg-[var(--av-surface)] p-6 text-sm text-[var(--av-text-muted)]">No lifecycle event was supplied.</div>}</div></main>
}
