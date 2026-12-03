export const MAX_DOCUMENT_SIZE_BYTES = 25 * 1024 * 1024

export const ALLOWED_DOCUMENT_MIME_TYPES = [
  'application/pdf',
  'application/msword',
  'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
  'application/vnd.ms-excel',
  'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
  'application/vnd.ms-powerpoint',
  'application/vnd.openxmlformats-officedocument.presentationml.presentation',
  'application/vnd.oasis.opendocument.text',
  'application/vnd.oasis.opendocument.spreadsheet',
  'application/rtf',
  'text/plain',
  'text/csv',
  'text/markdown',
  'application/json',
  'image/png',
  'image/jpeg',
  'image/webp',
  'image/gif',
  'image/tiff',
  'image/svg+xml',
] as const

export const DOCUMENT_UPLOAD_ACCEPT = [
  '.pdf', '.doc', '.docx', '.xls', '.xlsx', '.ppt', '.pptx',
  '.odt', '.ods', '.rtf', '.txt', '.csv', '.md', '.json',
  '.png', '.jpg', '.jpeg', '.webp', '.gif', '.tif', '.tiff', '.svg',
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
    return { ok: false, message: 'Files must be 25MB or smaller.' }
  }

  return { ok: true, mimeType }
}
