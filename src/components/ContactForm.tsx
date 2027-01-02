import { useRef, useState, type FormEvent } from 'react'
import { supabase } from '../lib/supabase'

function leadSource(): string {
  const query = new URLSearchParams(window.location.search)
  const utm = ['utm_source', 'utm_medium', 'utm_campaign']
    .map((key) => query.get(key)?.trim())
    .filter((value): value is string => !!value)
    .join(' / ')
  if (utm) return utm.slice(0, 500)
  if (document.referrer) {
    try { return new URL(document.referrer).hostname.slice(0, 250) } catch { return 'referral' }
  }
  return 'direct'
}

const field = 'mt-1 w-full rounded-xl border border-black/10 bg-white px-4 py-3 text-black'

export default function ContactForm() {
  const [form, setForm] = useState({ name: '', email: '', message: '', website: '' })
  const [state, setState] = useState<'idle' | 'sending' | 'sent' | 'error'>('idle')
  const requestId = useRef<string | null>(null)
  const busy = useRef(false)
  const set = (key: 'name' | 'email' | 'message' | 'website') =>
    (event: { target: { value: string } }) => setForm((current) => ({ ...current, [key]: event.target.value }))

  async function submit(event: FormEvent<HTMLFormElement>) {
    event.preventDefault()
    if (busy.current) return
    busy.current = true
    setState('sending')
    try {
      // Honeypot submissions are silently accepted but never sent to the API.
      if (form.website) {
        setState('sent')
        return
      }
      requestId.current ??= crypto.randomUUID()
      const { error } = await supabase.functions.invoke('platform-lead-capture', {
        body: {
          request_id: requestId.current,
          name: form.name.trim(),
          email: form.email.trim().toLowerCase(),
          message: form.message.trim(),
          source: leadSource(),
        },
      })
      if (error) throw error
      setState('sent')
    } catch {
      setState('error')
    } finally {
      busy.current = false
    }
  }

  if (state === 'sent') {
    return <p role="status" className="font-medium text-black">Thank you. We have received your message.</p>
  }

  return (
    <form onSubmit={submit} className="space-y-4 text-left">
      <label className="block text-sm font-medium">Name
        <input required maxLength={120} autoComplete="name" value={form.name} onChange={set('name')} className={field} />
      </label>
      <label className="block text-sm font-medium">Email
        <input required type="email" maxLength={254} autoComplete="email" value={form.email} onChange={set('email')} className={field} />
      </label>
      <label className="block text-sm font-medium">How can we help?
        <textarea required maxLength={2000} rows={4} value={form.message} onChange={set('message')} className={field} />
      </label>
      <div className="hidden" aria-hidden="true">
        <label>Leave this field empty
          <input tabIndex={-1} autoComplete="off" value={form.website} onChange={set('website')} />
        </label>
      </div>
      {state === 'error' && (
        <p role="alert" className="text-sm text-red-700">Your message was not sent. Your details are still here. Please try again.</p>
      )}
      <button type="submit" disabled={state === 'sending'} aria-busy={state === 'sending'}
        className="w-full rounded-xl bg-[var(--av-primary)] px-6 py-3 font-medium text-white disabled:opacity-60">
        {state === 'sending' ? 'Sending…' : 'Send message'}
      </button>
    </form>
  )
}
