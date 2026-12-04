import { describe, expect, it } from 'vitest'
import { convertText, escapeHtml, parseCsv, toCsv } from '../../../src/lib/fileConversion'

describe('file conversion helpers', () => {
  it('parses CSV values with quoted commas and escaped quotes', () => {
    expect(parseCsv('name,note\r\nAda,"hello, ""world"""')).toEqual([
      ['name', 'note'],
      ['Ada', 'hello, "world"'],
    ])
  })

  it('rejects CSV with an unclosed quoted field', () => {
    expect(() => parseCsv('name,note\r\nAda,"unfinished')).toThrow('CSV contains an unclosed quoted field.')
  })

  it('converts CSV rows into JSON objects', () => {
    expect(JSON.parse(convertText('name,active\r\nAda,true\r\nGrace,false', 'csv', 'json'))).toEqual([
      { name: 'Ada', active: 'true' },
      { name: 'Grace', active: 'false' },
    ])
  })

  it('converts JSON objects into correctly escaped CSV', () => {
    expect(toCsv(JSON.stringify([{ name: 'Ada', note: 'hello, "world"' }]))).toBe(
      'name,note\r\nAda,"hello, ""world"""',
    )
  })

  it('rejects JSON arrays that cannot be represented as object rows', () => {
    expect(() => toCsv(JSON.stringify(['not', 'objects']))).toThrow('JSON to CSV requires an array of objects.')
  })

  it('escapes HTML metacharacters before wrapping plain text as HTML', () => {
    expect(escapeHtml('<script>alert("x")</script>')).toBe('&lt;script&gt;alert(&quot;x&quot;)&lt;/script&gt;')
    expect(convertText('<b>unsafe</b>', 'txt', 'html')).toContain('&lt;b&gt;unsafe&lt;/b&gt;')
  })

  it('renders Markdown headings and emphasis as safe HTML', () => {
    const html = convertText('# Heading\\n\\n**Important**', 'md', 'html')
    expect(html).toContain('<h1>Heading</h1>')
    expect(html).toContain('<strong>Important</strong>')
  })

  it('renders CSV rows as an escaped HTML table', () => {
    const html = convertText('name,note\\r\\nAda,<script>', 'csv', 'html')
    expect(html).toContain('<th scope="col">name</th>')
    expect(html).toContain('&lt;script&gt;')
  })

  it('removes common Markdown emphasis and heading markers for plain text', () => {
    expect(convertText('# Heading\n\n**Important**', 'md', 'txt')).toBe('Heading\n\nImportant')
  })

  it('formats valid JSON as readable plain text', () => {
    expect(convertText('{"ok":true}', 'json', 'txt')).toBe('{\n  "ok": true\n}')
  })
})
