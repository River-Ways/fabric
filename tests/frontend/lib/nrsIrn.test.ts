import { describe, expect, it } from 'vitest'
import { buildNrsIrn } from '../../../src/lib/finance/nrsIrn'

describe('NRS IRN construction', () => {
  it('builds the documented invoice-ServiceID-YYYYMMDD sequence', () => {
    expect(buildNrsIrn({
      invoiceNumber: 'INV001',
      serviceId: '94ND90NR',
      issueDate: '2024-06-11',
    })).toBe('INV001-94ND90NR-20240611')
  })

  it('trims surrounding whitespace without changing identifier case', () => {
    expect(buildNrsIrn({
      invoiceNumber: ' INV001 ',
      serviceId: ' 94ND90NR ',
      issueDate: '2024-06-11',
    })).toBe('INV001-94ND90NR-20240611')
  })

  it('accepts a valid Date and uses its local calendar date', () => {
    expect(buildNrsIrn({
      invoiceNumber: 'A9',
      serviceId: 'ABCDEFGH',
      issueDate: new Date(2026, 10, 13),
    })).toBe('A9-ABCDEFGH-20261113')
  })

  it.each([
    ['', 'ABCDEFGH', '2024-06-11', 'NRS_IRN_INVALID_INVOICE_NUMBER'],
    ['INV-001', 'ABCDEFGH', '2024-06-11', 'NRS_IRN_INVALID_INVOICE_NUMBER'],
    ['INV001', '1234567', '2024-06-11', 'NRS_IRN_INVALID_SERVICE_ID'],
    ['INV001', '123456789', '2024-06-11', 'NRS_IRN_INVALID_SERVICE_ID'],
    ['INV001', 'ABCDEFGH', '2024-02-30', 'NRS_IRN_INVALID_ISSUE_DATE'],
    ['INV001', 'ABCDEFGH', '11/06/2024', 'NRS_IRN_INVALID_ISSUE_DATE'],
  ])('rejects invalid inputs (%s, %s, %s)', (invoiceNumber, serviceId, issueDate, error) => {
    expect(() => buildNrsIrn({ invoiceNumber, serviceId, issueDate })).toThrow(error)
  })
  it('enforces the NRS 80-character IRN limit', () => {
    expect(() => buildNrsIrn({
      invoiceNumber: 'A'.repeat(65),
      serviceId: 'ABCDEFGH',
      issueDate: '2024-06-11',
    })).toThrow('NRS_IRN_EXCEEDS_MAX_LENGTH')
  })
})
