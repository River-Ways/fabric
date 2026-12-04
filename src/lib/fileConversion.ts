export type FileFormat = 'txt' | 'md' | 'html' | 'json' | 'csv' | 'pdf' | 'png' | 'jpg' | 'webp'

export function escapeHtml(value: string): string {
  return value.replace(/[&<>"']/g, char => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' })[char]!)
}

export function parseCsv(value: string): string[][] {
  const rows: string[][] = []
  let row: string[] = []
  let cell = ''
  let quoted = false
  for (let i = 0; i < value.length; i += 1) {
    const char = value[i]
    if (char === '"' && quoted && value[i + 1] === '"') { cell += '"'; i += 1 }
    else if (char === '"') quoted = !quoted
    else if (char === ',' && !quoted) { row.push(cell); cell = '' }
    else if ((char === '\n' || char === '\r') && !quoted) {
      if (char === '\r' && value[i + 1] === '\n') i += 1
      row.push(cell); rows.push(row); row = []; cell = ''
    } else cell += char
  }
  if (quoted) throw new Error('CSV contains an unclosed quoted field.')
  row.push(cell)
  if (row.some(item => item.length) || !rows.length) rows.push(row)
  return rows
}

export function toCsv(value: string): string {
  const parsed: unknown = JSON.parse(value)
  if (!Array.isArray(parsed) || parsed.some(row => !row || typeof row !== 'object' || Array.isArray(row))) {
    throw new Error('JSON to CSV requires an array of objects.')
  }
  if (!parsed.length) return ''
  const headers = Array.from(new Set(parsed.flatMap(row => Object.keys(row as Record<string, unknown>))))
  const cell = (item: unknown) => {
    const raw = item == null ? '' : typeof item === 'object' ? JSON.stringify(item) : String(item)
    return /[",\r\n]/.test(raw) ? '"' + raw.replace(/"/g, '""') + '"' : raw
  }
  return [headers, ...parsed.map(row => headers.map(key => (row as Record<string, unknown>)[key]))]
    .map(row => row.map(cell).join(',')).join('\r\n')
}

export function convertText(source: string, from: FileFormat, to: FileFormat): string {
  if (from === to) return source
  if (to === 'json' && from === 'csv') {
    const rows = parseCsv(source)
    const headers = rows.shift() ?? []
    return JSON.stringify(rows.filter(row => row.some(cell => cell.length)).map(row =>
      Object.fromEntries(headers.map((header, index) => [header, row[index] ?? '']))
    ), null, 2)
  }
  if (to === 'csv' && from === 'json') return toCsv(source)
  if (from === 'html' && to === 'json') return JSON.stringify({ text: convertText(source, from, 'txt') }, null, 2)
  if (to === 'json') {
    return JSON.stringify({ content: source, source_format: from }, null, 2)
  }
  if (from === 'json' && to === 'txt') return JSON.stringify(JSON.parse(source), null, 2)
  if (from === 'html' && to === 'html') return source
  if (from === 'md' && to === 'html') {
    const inline = (value: string) => escapeHtml(value)
      .replace(/\*\*(.+?)\*\*/g, '<strong>$1</strong>')
      .replace(/\*(.+?)\*/g, '<em>$1</em>')
      .replace(/`([^`]+)`/g, '<code>$1</code>')
    const blocks: string[] = []
    let paragraph: string[] = []
    const flushParagraph = () => {
      if (paragraph.length) {
        blocks.push('<p>' + paragraph.map(inline).join('<br>') + '</p>')
        paragraph = []
      }
    }
    for (const line of source.replace(/\r\n?/g, '\n').split('\n')) {
      const heading = /^(#{1,6})\s+(.+)$/.exec(line)
      if (!line.trim() || heading) {
        flushParagraph()
        if (heading) {
          const level = heading[1].length
          blocks.push('<h' + level + '>' + inline(heading[2]) + '</h' + level + '>')
        }
      } else {
        paragraph.push(line)
      }
    }
    flushParagraph()
    return '<!doctype html><html lang="en"><meta charset="utf-8"><body>' + blocks.join('') + '</body></html>'
  }
  if (from === 'csv' && to === 'html') {
    const rows = parseCsv(source)
    if (!rows.length) return '<!doctype html><html lang="en"><meta charset="utf-8"><body></body></html>'
    const [header, ...body] = rows
    const headings = header.map(cell => '<th scope="col">' + escapeHtml(cell) + '</th>').join('')
    const records = body.map(row => '<tr>' + header.map((_, index) => '<td>' + escapeHtml(row[index] || '') + '</td>').join('') + '</tr>').join('')
    return '<!doctype html><html lang="en"><meta charset="utf-8"><body><table><thead><tr>' + headings + '</tr></thead><tbody>' + records + '</tbody></table></body></html>'
  }
  if (to === 'html') {
    const body = '<pre>' + escapeHtml(source) + '</pre>'
    return '<!doctype html><html lang="en"><meta charset="utf-8"><body>' + body + '</body></html>'
  }
  if (from === 'html' && (to === 'txt' || to === 'md')) {
    const doc = new DOMParser().parseFromString(source, 'text/html')
    doc.querySelectorAll('script,style,noscript').forEach(node => node.remove())
    return (doc.body.textContent ?? '').replace(/\n{3,}/g, '\n\n').trim()
  }
  if (from === 'json' && to === 'md') return '```json\n' + JSON.stringify(JSON.parse(source), null, 2) + '\n```'
  if (from === 'md' && to === 'txt') return source.replace(/^#{1,6}\s+/gm, '').replace(/\*\*(.*?)\*\*/g, '$1').replace(/\*(.*?)\*/g, '$1')
  if (from === 'txt' && to === 'md') return source
  if (from === 'csv' && to === 'txt') return parseCsv(source).map(row => row.join(' | ')).join('\n')
  if (from === 'txt' && to === 'csv') return source.split(/\r?\n/).map(line => '"' + line.replace(/"/g, '""') + '"').join('\r\n')
  if (to === 'txt' || to === 'md') return source
  throw new Error('This conversion pair is not supported yet.')
}
