import { useEffect, useRef, useState } from 'react'
import { MessageCircle, X, Send, Loader2, Sparkles, ArrowRight, Grip } from 'lucide-react'
import { useNavigate } from 'react-router-dom'
import { useAuth } from '../lib/AuthContext'
import { supabase } from '../lib/supabase'
import { AvenizeOverlay } from './ui'

type ChatMessage = {
  id: string
  role: 'user' | 'assistant'
  content: string
  suggestions?: Array<{ label: string; path: string }>
}

export type SarahIntent =
  | 'business_health' | 'next_action' | 'diagnosis' | 'value_ledger'
  | 'trial' | 'pricing' | 'whats_new' | 'greeting' | 'help'
  | 'feature_nav' | 'thanks' | 'unknown'

/** Pure compatibility router for Sarah's client-side intent contract. */
export function classifyIntent(input: string): SarahIntent {
  const q = input.trim().toLowerCase()
  if (!q) return 'unknown'

  if (/\b(hi|hello|hey|good morning|good afternoon|good evening)\b/.test(q)) return 'greeting'
  if (/\b(thanks|thank you|bye|goodbye|see you)\b/.test(q)) return 'thanks'
  if (/\b(help|what can you do|how do i use|how can i use)\b/.test(q)) return 'help'
  if (/\b(what'?s new|new features?|recent updates?|latest updates?|recent changes?)\b/.test(q)) return 'whats_new'
  if (/\b(pric(e|ing)|cost|plans?|upgrade|subscription)\b/.test(q)) return 'pricing'
  if (/\b(trial|days? left|expire|expiration)\b/.test(q)) return 'trial'
  if (/\b(how much value|how much have we saved|how much did we recover|what has avenize achieved|value (has|have) avenize)\b/.test(q)) return 'value_ledger'
  if (/\b(why|what caused|root cause|cause of|reason (for|why))\b/.test(q)) return 'diagnosis'
  if (/\b(what should i do|what do i do|what needs my attention|most important|what should i focus|focus on right now|next step|what next)\b/.test(q)) return 'next_action'
  if (/\b(how is my business|how am i doing|state of my business|business health|health score|my pulse)\b/.test(q)) return 'business_health'
  if (/\b(crm|sales|customer|customers|tasks?|inventory|meetings?|calendar|finance|invoice|invoices|payments?|cash|chat)\b/.test(q)) return 'feature_nav'

  return 'unknown'
}

const STARTERS = [
  'How is my business doing?',
  'What should I focus on right now?',
  'What is putting revenue at risk?',
  'Which customers or invoices need my attention?',
]

const ROUTES: Record<string, string> = {
  crm: '/app/crm', sales: '/app/crm', customer: '/app/crm',
  invoice: '/app/finance', payment: '/app/finance', cash: '/app/finance',
  task: '/app/tasks', meeting: '/app/meetings', calendar: '/app/calendar',
  chat: '/app/chat', finance: '/app/finance',
}

function suggestionsFor(question: string) {
  const q = question.toLowerCase()
  const found: Array<{ label: string; path: string }> = []
  for (const [key, path] of Object.entries(ROUTES)) {
    if (q.includes(key) && !found.some(s => s.path === path)) found.push({ label: path.split('/').pop()!.replace(/-/g, ' '), path })
  }
  return found.slice(0, 3)
}

type SarahPosition = { x: number; y: number }
const POSITION_KEY = 'avenize:sarah:launcher-position'
const DEFAULT_POSITION: SarahPosition = { x: 24, y: 24 }

function readPosition(): SarahPosition {
  try {
    const raw = localStorage.getItem(POSITION_KEY)
    if (!raw) return DEFAULT_POSITION
    const parsed = JSON.parse(raw) as Partial<SarahPosition>
    return Number.isFinite(parsed.x) && Number.isFinite(parsed.y)
      ? { x: Math.max(8, parsed.x!), y: Math.max(8, parsed.y!) }
      : DEFAULT_POSITION
  } catch {
    return DEFAULT_POSITION
  }
}

export default function SarahChat() {
  const { staff } = useAuth()
  const navigate = useNavigate()
  const [open, setOpen] = useState(false)
  const [messages, setMessages] = useState<ChatMessage[]>([])
  const [input, setInput] = useState('')
  const [sending, setSending] = useState(false)
  const [historyLoaded, setHistoryLoaded] = useState(false)
  const [launcherPosition, setLauncherPosition] = useState<SarahPosition>(() => readPosition())
  const endRef = useRef<HTMLDivElement>(null)
  const dragRef = useRef<{ pointerId: number; startX: number; startY: number; originX: number; originY: number } | null>(null)

  useEffect(() => {
    if (!staff?.user_id) return
    let cancelled = false
    const load = async () => {
      const { data } = await supabase.from('copilot_messages').select('id,role,content').eq('user_id', staff.user_id).order('created_at', { ascending: false }).limit(20)
      if (!cancelled && data) setMessages(data.reverse().map((m: any) => ({ id: m.id, role: m.role, content: m.content })))
      if (!cancelled) setHistoryLoaded(true)
    }
    void load()
    return () => { cancelled = true }
  }, [staff?.user_id])

  useEffect(() => { if (open) endRef.current?.scrollIntoView({ behavior: 'smooth' }) }, [messages, sending, open])

  useEffect(() => {
    try { localStorage.setItem(POSITION_KEY, JSON.stringify(launcherPosition)) } catch { /* storage is optional */ }
  }, [launcherPosition])

  const ask = async (question: string) => {
    const q = question.trim()
    if (!q || sending) return
    setInput('')
    setSending(true)
    setMessages(prev => [...prev, { id: crypto.randomUUID(), role: 'user', content: q }])
    try {
      const { data: { session } } = await supabase.auth.getSession()
      if (!session?.access_token) throw new Error('Session expired')
      const base = import.meta.env.VITE_SUPABASE_URL as string
      const response = await fetch(`${base}/functions/v1/ask-avenize`, {
        method: 'POST',
        headers: {
          apikey: import.meta.env.VITE_SUPABASE_ANON_KEY as string,
          Authorization: `Bearer ${session.access_token}`,
          'Content-Type': 'application/json',
        },
        body: JSON.stringify({ question: q }),
      })
      let data: any = {}
      try { data = await response.json() } catch { /* handled below */ }
      if (!response.ok || data?.error) throw new Error(data?.error || `Sarah request failed (${response.status})`)
      setMessages(prev => [...prev, { id: crypto.randomUUID(), role: 'assistant', content: data.answer, suggestions: suggestionsFor(q) }])
    } catch (error) {
      console.error('[sarah]', error)
      setMessages(prev => [...prev, {
        id: crypto.randomUUID(),
        role: 'assistant',
        content: 'I could not reach the live Avenize intelligence service right now. Your business data is safe. Please try again in a moment.',
      }])
    } finally { setSending(false) }
  }

  const startDrag = (event: React.PointerEvent<HTMLButtonElement>) => {
    if (event.button !== 0) return
    dragRef.current = {
      pointerId: event.pointerId,
      startX: event.clientX,
      startY: event.clientY,
      originX: launcherPosition.x,
      originY: launcherPosition.y,
    }
    event.currentTarget.setPointerCapture(event.pointerId)
  }

  const moveDrag = (event: React.PointerEvent<HTMLButtonElement>) => {
    const drag = dragRef.current
    if (!drag || drag.pointerId !== event.pointerId) return
    setLauncherPosition({
      x: Math.max(8, Math.min(window.innerWidth - 56, drag.originX + event.clientX - drag.startX)),
      y: Math.max(8, Math.min(window.innerHeight - 56, drag.originY + event.clientY - drag.startY)),
    })
  }

  const endDrag = (event: React.PointerEvent<HTMLButtonElement>) => {
    const drag = dragRef.current
    if (drag?.pointerId === event.pointerId) dragRef.current = null
  }

  return <>
    <AvenizeOverlay open={open} onOpenChange={setOpen} kind="panel" side="right" ariaLabel="Sarah assistant" closeOnScrim={false}>
      <section className="av-sarah-surface" role="document">
        <header className="av-sarah-header">
          <div className="av-sarah-identity">
            <div className="av-sarah-mark" aria-hidden="true"><Sparkles size={17} /></div>
            <div><p className="font-semibold text-sm text-[var(--av-text)]">Sarah</p><p className="text-[10px] text-[var(--av-text-muted)]">Your Avenize business intelligence assistant</p></div>
          </div>
          <button type="button" onClick={() => setOpen(false)} className="av-sarah-icon-button" aria-label="Close Sarah"><X size={18} /></button>
        </header>

        <div className="av-sarah-messages">
          {messages.length === 0 && historyLoaded && <div className="av-sarah-empty"><Sparkles size={28} className="text-[var(--av-primary)]" /><div><p className="font-medium text-sm text-[var(--av-text)]">Tell Sarah what is happening in your business.</p><p className="text-xs text-[var(--av-text-muted)] mt-1">She is here to help you make sense of your live business data — and work through the next step with you.</p></div><div className="flex flex-wrap justify-center gap-2">{STARTERS.map(s => <button type="button" key={s} onClick={() => void ask(s)} className="av-sarah-suggestion">{s}</button>)}</div></div>}
          {messages.map(m => <div key={m.id} className={`flex ${m.role === 'user' ? 'justify-end' : 'justify-start'}`}><div className={`max-w-[88%] rounded-2xl px-3.5 py-3 text-sm ${m.role === 'user' ? 'text-white bg-[var(--av-primary)]' : 'text-[var(--av-text)] bg-[var(--av-surface-2)]'}`}><p className="whitespace-pre-wrap">{m.content}</p>{m.suggestions?.length ? <div className="mt-2 pt-2 border-t border-[var(--av-border)] flex flex-wrap gap-1.5">{m.suggestions.map(s => <button type="button" key={s.path} onClick={() => { setOpen(false); navigate(s.path) }} className="text-[10px] px-2 py-1 rounded-full border border-[var(--av-border)] hover:border-[var(--av-primary)] capitalize inline-flex items-center gap-1">{s.label}<ArrowRight size={10} /></button>)}</div> : null}</div></div>)}
          {sending && <div className="flex justify-start"><div className="rounded-2xl px-3.5 py-3 bg-[var(--av-surface-2)] flex items-center gap-2 text-xs text-[var(--av-text-muted)]"><Loader2 size={14} className="animate-spin text-[var(--av-primary)]" /> Sarah is looking into that with you…</div></div>}
          <div ref={endRef} />
        </div>

        <form onSubmit={e => { e.preventDefault(); void ask(input) }} className="av-sarah-composer"><input value={input} onChange={e => setInput(e.target.value)} maxLength={2000} placeholder="Tell Sarah what's on your mind…" className="flex-1 rounded-xl border border-[var(--av-border)] bg-[var(--av-surface)] px-3 py-2.5 text-sm text-[var(--av-text)] focus:outline-none focus:ring-2 focus:ring-[var(--av-primary)]" /><button type="submit" disabled={!input.trim() || sending} className="av-sarah-send" aria-label="Send to Sarah">{sending ? <Loader2 size={16} className="animate-spin" /> : <Send size={16} />}</button></form>
      </section>
    </AvenizeOverlay>

    <button
      type="button"
      onPointerDown={startDrag}
      onPointerMove={moveDrag}
      onPointerUp={endDrag}
      onPointerCancel={endDrag}
      onDoubleClick={() => setLauncherPosition(DEFAULT_POSITION)}
      onClick={() => { if (!dragRef.current) setOpen(v => !v) }}
      className="av-sarah-launcher"
      style={{ right: launcherPosition.x, bottom: launcherPosition.y }}
      aria-label={open ? 'Close Sarah' : 'Open Sarah'}
      title="Drag Sarah anywhere · double-click to reset"
    >
      <MessageCircle size={21} />
      <span className="sr-only"><Grip size={12} /> Sarah assistant. Drag to move.</span>
    </button>
  </>
}
