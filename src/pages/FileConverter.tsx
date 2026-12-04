import { useMemo, useState } from 'react'
import { ArrowDownToLine, ArrowRightLeft, FileImage, Upload, X } from 'lucide-react'
import jsPDF from 'jspdf'
import { convertText, parseCsv, type FileFormat } from '../lib/fileConversion'

type Format = FileFormat

const TEXT_FORMATS: Format[] = ['txt', 'md', 'html', 'json', 'csv']
const IMAGE_FORMATS: Format[] = ['png', 'jpg', 'webp']
const LABELS: Record<Format, string> = {
  txt: 'Plain text', md: 'Markdown', html: 'HTML', json: 'JSON',
  csv: 'CSV', pdf: 'PDF', png: 'PNG image', jpg: 'JPEG image', webp: 'WebP image',
}
const ACCEPT = '.txt,.md,.html,.htm,.json,.csv,.png,.jpg,.jpeg,.webp'

function downloadBlob(blob: Blob, filename: string) {
  const url = URL.createObjectURL(blob)
  const anchor = document.createElement('a')
  anchor.href = url
  anchor.download = filename
  document.body.appendChild(anchor)
  anchor.click()
  anchor.remove()
  window.setTimeout(() => URL.revokeObjectURL(url), 1000)
}

export default function FileConverter() {
  const [file, setFile] = useState<File | null>(null)
  const [from, setFrom] = useState<Format>('txt')
  const [to, setTo] = useState<Format>('pdf')
  const [text, setText] = useState('')
  const [error, setError] = useState('')
  const [busy, setBusy] = useState(false)
  const isImage = IMAGE_FORMATS.includes(from) && IMAGE_FORMATS.includes(to)
  const isText = TEXT_FORMATS.includes(from) && (TEXT_FORMATS.includes(to) || to === 'pdf')

  const formats = useMemo(() => from === 'pdf' ? ['txt'] as Format[] : from === 'png' || from === 'jpg' || from === 'webp' ? IMAGE_FORMATS : [...TEXT_FORMATS, 'pdf'] as Format[], [from])

  const handleFile = async (selected: File | null) => {
    setError('')
    setFile(selected)
    if (!selected) { setText(''); return }
    if (selected.size > 25 * 1024 * 1024) { setFile(null); setError('Choose a file smaller than 25 MB.'); return }
    const extension = selected.name.split('.').pop()?.toLowerCase() ?? ''
    const normalized = extension === 'jpeg' ? 'jpg' : extension === 'htm' ? 'html' : extension
    if (![...TEXT_FORMATS, ...IMAGE_FORMATS].includes(normalized as Format)) {
      setFile(null); setError('This file type is not supported in the browser converter yet.'); return
    }
    setFrom(normalized as Format)
    setTo(normalized === 'png' || normalized === 'jpg' || normalized === 'webp' ? 'webp' : 'pdf')
    if (IMAGE_FORMATS.includes(normalized as Format)) { setText(''); return }
    try { setText(await selected.text()) } catch { setFile(null); setText(''); setError('We could not read this file. Try another file.') }
  }

  const convert = async () => {
    setError('')
    if (!file) { setError('Choose a file first.'); return }
    setBusy(true)
    try {
      const base = file.name.replace(/\.[^.]+$/, '') || 'converted-file'
      if (IMAGE_FORMATS.includes(from) && IMAGE_FORMATS.includes(to)) {
        const objectUrl = URL.createObjectURL(file)
        try {
          const image = new Image()
          image.src = objectUrl
          await image.decode()
          const canvas = document.createElement('canvas')
          if (image.naturalWidth * image.naturalHeight > 40000000) throw new Error('This image is too large to convert in your browser (maximum 40 megapixels).')
          canvas.width = image.naturalWidth
          canvas.height = image.naturalHeight
          const context = canvas.getContext('2d')
          if (!context) throw new Error('Your browser could not create an image canvas.')
          if (to === 'jpg') { context.fillStyle = getComputedStyle(document.documentElement).getPropertyValue('--av-surface-elevated').trim() || 'white'; context.fillRect(0, 0, canvas.width, canvas.height) }
          context.drawImage(image, 0, 0)
          const mime = to === 'jpg' ? 'image/jpeg' : 'image/' + to
          const blob = await new Promise<Blob>((resolve, reject) => canvas.toBlob(result => result && result.type === mime ? resolve(result) : reject(new Error('Your browser does not support this output image format.')), mime, 0.92))
          downloadBlob(blob, base + '.' + to)
        } finally { URL.revokeObjectURL(objectUrl) }
      } else if (to === 'pdf') {
        const pdf = new jsPDF({ unit: 'pt', format: 'a4' })
        const margin = 48
        let pdfText = text
        if (from === 'html') pdfText = convertText(text, 'html', 'txt')
        else if (from === 'md') pdfText = convertText(text, 'md', 'txt')
        else if (from === 'json') pdfText = JSON.stringify(JSON.parse(text), null, 2)
        else if (from === 'csv') pdfText = parseCsv(text).map(row => row.join(' | ')).join('\n')
        const lines = pdf.splitTextToSize(pdfText, 595 - margin * 2)
        let y = margin
        for (const line of lines) {
          if (y > 790) { pdf.addPage(); y = margin }
          pdf.text(line, margin, y)
          y += 15
        }
        pdf.save(base + '.pdf')
      } else {
        const output = convertText(text, from, to)
        const mime = to === 'json' ? 'application/json' : to === 'html' ? 'text/html' : to === 'csv' ? 'text/csv' : 'text/plain'
        downloadBlob(new Blob([output], { type: mime + ';charset=utf-8' }), base + '.' + to)
      }
    } catch (cause) {
      setError(cause instanceof Error ? cause.message : 'Conversion failed. Please try again.')
    } finally { setBusy(false) }
  }

  return (
    <div className="mx-auto w-full max-w-5xl space-y-6 p-4 md:p-8" data-avenize-surface="file-converter">
      <header className="space-y-2">
        <p className="text-xs font-semibold uppercase tracking-[0.18em] text-[var(--av-primary)]">Workspace utility</p>
        <h1 className="text-2xl font-semibold tracking-tight text-[var(--av-text)] md:text-3xl">File converter</h1>
        <p className="max-w-2xl text-sm text-[var(--av-text-muted)]">Convert common document and image formats directly in your browser. Files stay on this device; nothing is uploaded.</p>
      </header>

      <section className="rounded-2xl border border-[var(--av-border)] bg-[var(--av-surface-elevated)] p-5 md:p-7 space-y-6">
        <label className="flex min-h-36 cursor-pointer flex-col items-center justify-center gap-2 rounded-xl border border-dashed border-[var(--av-border)] bg-[var(--av-surface)] p-6 text-center hover:border-[var(--av-primary)]">
          <Upload size={24} className="text-[var(--av-primary)]" />
          <span className="text-sm font-semibold text-[var(--av-text)]">{file ? file.name : 'Choose a file to convert'}</span>
          <span className="text-xs text-[var(--av-text-muted)]">Maximum 25 MB · TXT, MD, HTML, JSON, CSV, PNG, JPG, WebP</span>
          <input type="file" accept={ACCEPT} className="sr-only" onChange={event => void handleFile(event.target.files?.[0] ?? null)} />
        </label>

        {file && <div className="flex items-center justify-between gap-3 rounded-lg bg-[var(--av-surface)] px-3 py-2 text-sm"><span className="truncate text-[var(--av-text)]">{file.name} · {(file.size / 1024).toFixed(1)} KB</span><button type="button" onClick={() => void handleFile(null)} aria-label="Remove selected file" className="rounded-md p-1 text-[var(--av-text-muted)] hover:bg-[var(--av-border)]"><X size={16} /></button></div>}

        <div className="grid gap-4 md:grid-cols-[1fr_auto_1fr] md:items-end">
          <label className="space-y-2 text-sm font-medium text-[var(--av-text)]">Convert from
            <select value={from} disabled={!!file} onChange={event => { setFrom(event.target.value as Format); setError('') }} className="w-full rounded-lg border border-[var(--av-border)] bg-[var(--av-surface)] px-3 py-3">
              {[...TEXT_FORMATS, ...IMAGE_FORMATS].map(format => <option key={format} value={format}>{LABELS[format]}</option>)}
            </select>
          </label>
          <div className="flex justify-center pb-1 text-[var(--av-text-muted)]"><ArrowRightLeft size={20} /></div>
          <label className="space-y-2 text-sm font-medium text-[var(--av-text)]">Convert to
            <select value={to} onChange={event => { setTo(event.target.value as Format); setError('') }} className="w-full rounded-lg border border-[var(--av-border)] bg-[var(--av-surface)] px-3 py-3">
              {formats.map(format => <option key={format} value={format}>{LABELS[format]}</option>)}
            </select>
          </label>
        </div>

        {!IMAGE_FORMATS.includes(from) && <label className="block space-y-2 text-sm font-medium text-[var(--av-text)]">Preview / edit content
          <textarea value={text} onChange={event => setText(event.target.value)} rows={10} spellCheck={false} className="w-full rounded-xl border border-[var(--av-border)] bg-[var(--av-surface)] p-3 font-mono text-xs text-[var(--av-text)]" placeholder="Choose a text-based file or paste content here." />
        </label>}

        {error && <p role="alert" className="rounded-lg bg-[var(--av-danger-soft)] px-3 py-2 text-sm text-[var(--av-danger)]">{error}</p>}
        <div className="flex flex-wrap items-center justify-between gap-3">
          <p className="text-xs text-[var(--av-text-muted)]">Supported conversions are shown in the format selector. DOCX, XLSX, PPTX, video and specialist formats require additional conversion engines and are not enabled yet.</p>
          <button type="button" onClick={() => void convert()} disabled={busy || !file || (!isImage && !isText)} className="inline-flex items-center gap-2 rounded-lg bg-[var(--av-primary)] px-5 py-3 text-sm font-semibold text-white disabled:cursor-not-allowed disabled:opacity-50">
            <ArrowDownToLine size={16} />{busy ? 'Converting…' : 'Convert and download'}
          </button>
        </div>
      </section>
      <p className="flex items-center gap-2 text-xs text-[var(--av-text-muted)]"><FileImage size={14} />Image conversions use your browser canvas. Text and CSV conversions run locally. No file is sent to Avenize.</p>
    </div>
  )
}
