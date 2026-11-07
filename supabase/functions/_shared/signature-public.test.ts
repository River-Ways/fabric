import {
  getSignatureDocumentPath,
  isValidSignatureImage,
  isValidSignatureToken,
  maskSignerEmail,
} from './signature-public.ts'

Deno.test('signature tokens must be 256-bit lowercase hex', () => {
  const token = 'a'.repeat(64)
  if (!isValidSignatureToken(token)) {
    throw new Error('valid 64-character hex token was rejected')
  }
  if (isValidSignatureToken(token.toUpperCase()) || isValidSignatureToken('a'.repeat(48)) || isValidSignatureToken('g'.repeat(64))) {
    throw new Error('weak or non-hex token was accepted')
  }
})

Deno.test('signature images accept only bounded raster data URLs', () => {
  for (const mime of ['png', 'jpeg', 'webp']) {
    if (!isValidSignatureImage(`data:image/${mime};base64,AAAA`)) throw new Error(`${mime} data URL rejected`)
  }
  if (isValidSignatureImage('data:image/svg+xml;base64,AAAA')) throw new Error('SVG data URL accepted')
  if (isValidSignatureImage('data:image/png;base64,' + 'A'.repeat(350_001))) throw new Error('oversized signature accepted')
  if (isValidSignatureImage('<svg onload=alert(1)>')) throw new Error('markup accepted as signature')
})

Deno.test('document path is confined to the signer business private bucket', () => {
  const businessId = '123e4567-e89b-12d3-a456-426614174000'
  const safe = `${businessId}/signatures/file.pdf`
  if (getSignatureDocumentPath(safe, businessId) !== safe) throw new Error('valid path rejected')
  if (getSignatureDocumentPath(`other-business/signatures/file.pdf`, businessId) !== null) throw new Error('cross-business path accepted')
  if (getSignatureDocumentPath(`${businessId}/payroll/file.pdf`, businessId) !== null) throw new Error('non-signature document path accepted')
  if (getSignatureDocumentPath(`${businessId}/signatures/../private.pdf`, businessId) !== null) throw new Error('path traversal accepted')
  if (getSignatureDocumentPath(`${businessId}/signatures/file.exe`, businessId) !== null) throw new Error('unsupported file extension accepted')
})

Deno.test('legacy private-bucket URL is reduced to a safe object path', () => {
  const businessId = '123e4567-e89b-12d3-a456-426614174000'
  const path = `${businessId}/signatures/file%20name.pdf`
  const url = `https://example.supabase.co/storage/v1/object/public/documents/${path}`
  if (getSignatureDocumentPath(url, businessId) !== `${businessId}/signatures/file name.pdf`) throw new Error('legacy URL path was not decoded')
  const traversal = `https://example.supabase.co/storage/v1/object/public/documents/${businessId}/signatures/%2e%2e/private.pdf`
  if (getSignatureDocumentPath(traversal, businessId) !== null) throw new Error('encoded traversal was accepted')
})

Deno.test('other signer emails are masked', () => {
  if (maskSignerEmail('alice@example.com') !== 'a***@example.com') throw new Error('email masking failed')
  if (maskSignerEmail('invalid') !== '') throw new Error('invalid email was not hidden')
})
