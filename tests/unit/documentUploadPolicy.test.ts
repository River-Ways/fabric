import { describe, expect, it } from 'vitest'
import {
  ALLOWED_DOCUMENT_MIME_TYPES,
  DOCUMENT_UPLOAD_ACCEPT,
  MAX_DOCUMENT_SIZE_BYTES,
  validateDocumentUpload,
} from '../../src/lib/documentUploadPolicy'

describe('document upload policy', () => {
  it('accepts a supported PDF within the storage policy limit', () => {
    expect(validateDocumentUpload({
      name: 'invoice.pdf',
      type: 'application/pdf',
      size: 1024,
    })).toEqual({ ok: true, mimeType: 'application/pdf' })
  })

  it('accepts only the four MIME types allowed by the production storage bucket', () => {
    for (const mimeType of ALLOWED_DOCUMENT_MIME_TYPES) {
      expect(validateDocumentUpload({ name: 'file', type: mimeType, size: 1024 }).ok).toBe(true)
    }
  })

  it('rejects executable and unknown MIME types even when the filename looks safe', () => {
    expect(validateDocumentUpload({
      name: 'invoice.pdf',
      type: 'application/javascript',
      size: 1024,
    })).toMatchObject({ ok: false })
    expect(validateDocumentUpload({
      name: 'unknown.bin',
      type: 'application/octet-stream',
      size: 1024,
    })).toMatchObject({ ok: false })
  })

  it('rejects unknown MIME types and empty file types', () => {
    expect(validateDocumentUpload({ name: 'unknown', type: '', size: 1024 })).toMatchObject({ ok: false })
    expect(validateDocumentUpload({ name: 'empty.pdf', type: 'application/pdf', size: 0 })).toMatchObject({ ok: false })
  })

  it('enforces the same 10 MiB maximum as the production storage bucket', () => {
    expect(MAX_DOCUMENT_SIZE_BYTES).toBe(10 * 1024 * 1024)
    expect(validateDocumentUpload({
      name: 'too-large.pdf',
      type: 'application/pdf',
      size: MAX_DOCUMENT_SIZE_BYTES + 1,
    })).toMatchObject({ ok: false, message: 'Files must be 10MB or smaller.' })
  })

  it('advertises the full supported extension set in the file picker', () => {
    expect(DOCUMENT_UPLOAD_ACCEPT).toContain('.pdf')
    expect(DOCUMENT_UPLOAD_ACCEPT).toContain('.jpg')
    expect(DOCUMENT_UPLOAD_ACCEPT).not.toContain('.pptx')
    expect(DOCUMENT_UPLOAD_ACCEPT).toContain('.webp')
    expect(DOCUMENT_UPLOAD_ACCEPT).not.toContain('.exe')
  })
})
