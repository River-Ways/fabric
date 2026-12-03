export const MAX_DOCUMENT_SIZE_BYTES = 10 * 1024 * 1024

export const ALLOWED_DOCUMENT_MIME_TYPES = [
  'application/pdf',
  'image/jpeg',
  'image/png',
  'image/webp',
] as const

export const DOCUMENT_UPLOAD_ACCEPT = [
  '.pdf', '.jpg', '.jpeg', '.png', '.webp',
].join(',')

export type DocumentUploadCandidate = Pick<File, 'name' | 'type' | 'size'>

export type DocumentUploadValidation =
  | { ok: true; mimeType: string }
  | { ok: false; message: string }

const ALLOWED_MIME_TYPES = new Set<string>(ALLOWED_DOCUMENT_MIME_TYPES)

export function validateDocumentUpload(file: DocumentUploadCandidate): DocumentUploadValidation {
  if (!file.type.trim()) {
    return { ok: false, message: 'The file type could not be determined. Choose a supported document format.' }
  }

  const mimeType = file.type.trim().toLowerCase()
  if (!ALLOWED_MIME_TYPES.has(mimeType)) {
    return { ok: false, message: 'This file type is not supported for business documents.' }
  }

  if (!Number.isFinite(file.size) || file.size <= 0) {
    return { ok: false, message: 'The file is empty or has an invalid size.' }
  }

  if (file.size > MAX_DOCUMENT_SIZE_BYTES) {
    return { ok: false, message: 'Files must be 10MB or smaller.' }
  }

  return { ok: true, mimeType }
}
