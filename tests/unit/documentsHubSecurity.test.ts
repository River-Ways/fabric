import { readFileSync } from 'node:fs'
import { describe, expect, it } from 'vitest'

const read = (path: string) => readFileSync(new URL(path, import.meta.url), 'utf8')
const documentsHub = read('../../src/pages/DocumentsHub.tsx')
const uploadPolicy = read('../../src/lib/documentUploadPolicy.ts')
const privateStorageMigration = read('../../supabase/migrations/20260914175438_20260914190000_harden_storage_object_boundaries.sql')
const uploadConstraintMigration = read('../../supabase/migrations/20260918090000_harden_documents_storage_type_size.sql')
const storageAudit = read('../../scripts/security/audit-storage-security.mjs')

describe('private tenant-scoped document journeys', () => {
  it('uses short-lived signed URLs for open and download, never public URLs', () => {
    expect(documentsHub).toContain("createSignedUrl(doc.url, 300)")
    expect(documentsHub).toContain("createSignedUrl(doc.url, 300, { download: doc.name })")
    expect(documentsHub).not.toContain('getPublicUrl')
  })

  it('scopes document records and starred updates to the active business', () => {
    expect(documentsHub).toContain(".eq('business_id', staff.business_id)")
    expect(documentsHub).toContain(".eq('business_id', staff?.business_id)")
  })

  it('does not remain stuck loading while auth or document queries fail', () => {
    expect(documentsHub).toContain('loading: authLoading')
    expect(documentsHub).toContain('if (authLoading)')
    expect(documentsHub).toContain('Promise.all([fetchDocuments(), fetchFolders()])')
    expect(documentsHub).toContain('Could not load documents. Please try again.')
    expect(documentsHub).toContain('Could not load document folders. Please try again.')
    expect(documentsHub).toContain('Documents are unavailable')
    expect(documentsHub).toContain('No active business workspace is available for this account.')
    expect(documentsHub).toContain('action={{ label: \'Try again\', onClick: retryLoad }}')
  })

  it('validates uploads against the production 10 MiB and four-MIME storage contract', () => {
    expect(uploadPolicy).toContain('10 * 1024 * 1024')
    expect(uploadPolicy).toContain("'image/jpeg'")
    expect(uploadPolicy).toContain("'image/webp'")
    expect(uploadPolicy).not.toContain("'image/svg+xml'")
    expect(documentsHub).toContain('validateDocumentUpload(file)')
    expect(documentsHub).toContain('contentType: mimeType')
    expect(uploadConstraintMigration).toContain("metadata->>'size')::bigint BETWEEN 0 AND 10485760")
    expect(uploadConstraintMigration).toContain("'application/pdf'")
    expect(uploadConstraintMigration).toContain("'image/png'")
    expect(storageAudit).toContain('10485760')
    expect(storageAudit).toContain('lacks 10 MiB size bound')
    expect(storageAudit).not.toContain('26214400')
  })

  it('shows management actions only to roles permitted by document and folder RLS', () => {
    expect(documentsHub).toContain("const canManageDocuments = ['owner', 'admin', 'manager']")
    expect(documentsHub).toContain('Only workspace owners, admins or managers can upload documents.')
    expect(documentsHub).toContain('{canManageDocuments &&')
    expect(documentsHub).toContain('You can view and download business documents.')
  })

  it('keeps the storage bucket private and restricts object paths to current staff tenants', () => {
    expect(privateStorageMigration).toContain('SET public = false')
    expect(privateStorageMigration).toContain("split_part(name, '/', 1)")
    expect(privateStorageMigration).toContain('SELECT business_id::text FROM public.get_current_staff()')
  })
})
