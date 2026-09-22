import { describe, expect, it } from 'vitest'
import { LEGAL_DOCUMENTS, FOOTER_LEGAL_LINKS, findLegalDocument } from '../../../src/lib/legalDocuments'
import { LEGAL_CONTENT, hasLegalContent } from '../../../src/lib/legalContent'

/**
 * The legal registry and the content map are two declarations of the same set.
 * If they drift, a document is either listed with no content (a blank page) or
 * has content that no route can reach. These tests make that impossible to ship
 * silently.
 */
describe('legal document registry', () => {
  it('declares a version, effective date and updated date for every document', () => {
    for (const doc of LEGAL_DOCUMENTS) {
      expect(doc.version, `${doc.path} version`).toMatch(/^\d+\.\d+$/)
      expect(doc.effectiveDate, `${doc.path} effectiveDate`).toMatch(/^\d{4}-\d{2}-\d{2}$/)
      expect(doc.updatedDate, `${doc.path} updatedDate`).toMatch(/^\d{4}-\d{2}-\d{2}$/)
    }
  })

  it('records a change history entry for the current version', () => {
    for (const doc of LEGAL_DOCUMENTS) {
      expect(doc.history.length, `${doc.path} history`).toBeGreaterThan(0)
      const latest = doc.history[doc.history.length - 1]
      expect(latest.version, `${doc.path} latest history version`).toBe(doc.version)
    }
  })

  it('uses unique paths', () => {
    const paths = LEGAL_DOCUMENTS.map(d => d.path)
    expect(new Set(paths).size).toBe(paths.length)
  })

  it('has renderable content for every registered document', () => {
    // A registered document with no content renders NotFound from a link that
    // the Trust centre advertises as available.
    for (const doc of LEGAL_DOCUMENTS) {
      expect(hasLegalContent(doc.path), `${doc.path} has content`).toBe(true)
      expect(LEGAL_CONTENT[doc.path].sections.length, `${doc.path} sections`).toBeGreaterThan(0)
    }
  })

  it('registers no content that cannot be reached by a route', () => {
    for (const path of Object.keys(LEGAL_CONTENT)) {
      expect(findLegalDocument(path), `${path} is registered`).toBeDefined()
    }
  })

  it('links only to documents that exist', () => {
    for (const link of FOOTER_LEGAL_LINKS) {
      expect(findLegalDocument(link.to), `footer link ${link.to}`).toBeDefined()
    }
  })

  it('marks jurisdiction-dependent documents as pending counsel review', () => {
    // Documents whose content asserts jurisdiction-specific obligations must
    // disclose that they have not been reviewed by a lawyer.
    for (const path of ['/legal/privacy', '/legal/terms', '/legal/data-processing', '/legal/refunds']) {
      expect(findLegalDocument(path)?.requiresCounsel, `${path} requiresCounsel`).toBe(true)
    }
  })

  it('does not assert unsubstantiated security claims', () => {
    // The previous marketing copy claimed "256-bit encryption", "bank-grade"
    // and unconditional "GDPR Compliant" status. None of those are verifiable
    // statements about this system.
    const allText = JSON.stringify(LEGAL_CONTENT).toLowerCase()
    for (const claim of ['256-bit', 'bank-grade', 'military-grade', '100% secure', 'unhackable']) {
      expect(allText, `forbidden claim: ${claim}`).not.toContain(claim)
    }
  })
})
