import { describe, expect, it } from 'vitest'
import { buildNrsInvoicePayload, type BuildNrsInvoicePayloadInput } from '../../../src/lib/finance/nrsInvoicePayload'

const base: BuildNrsInvoicePayloadInput = {
  nrsBusinessId: '6d103c76-1d83-4a39-a4de-51bd70547aef',
  serviceId: '94ND90NR',
  invoiceNumber: 'INV001',
  issueDate: '2026-11-13',
  dueDate: '2026-12-13',
  invoiceTypeCode: '381',
  invoiceKind: 'B2B',
  currencyCode: 'NGN',
  supplier: {
    partyName: 'Avenize Demo Limited',
    tin: '12345678-0001',
    email: 'billing@example.test',
    telephone: '+2348000000000',
    postalAddress: { streetName: '1 Test Road', cityName: 'Lagos', postalZone: '100001', country: 'NG' },
  },
  customer: {
    partyName: 'Buyer Limited',
    tin: '87654321-0001',
    email: 'buyer@example.test',
    telephone: '+2348111111111',
    postalAddress: { streetName: '2 Buyer Road', cityName: 'Abuja', postalZone: '900001', country: 'NG' },
  },
  lines: [
    { description: 'Service A', quantity: 2, unitPrice: 1000, priceUnit: 'EA' },
    { description: 'Service B', quantity: 1, unitPrice: 500, priceUnit: 'EA' },
  ],
  vatRatePercent: 7.5,
  taxCategoryId: 'STANDARD_VAT',
}

describe('NRS invoice payload mapping', () => {
  it('maps required UBL fields and derives totals from invoice lines', () => {
    const payload = buildNrsInvoicePayload(base)
    expect(payload.irn).toBe('INV001-94ND90NR-20261113')
    expect(payload.businessID).toBe(base.nrsBusinessId)
    expect(payload.legalMonetaryTotal).toEqual({
      lineExtensionAmount: 2500,
      taxExclusiveAmount: 2500,
      taxInclusiveAmount: 2687.5,
      payableAmount: 2687.5,
    })
    expect(payload.taxTotal[0].taxAmount).toBe(187.5)
    expect(payload.invoiceLine).toHaveLength(2)
    expect(payload.accountingSupplierParty.tin).toBe(base.supplier.tin)
    expect(payload.accountingCustomerParty?.partyName).toBe('Buyer Limited')
  })

  it('allows optional telephone while requiring the buyer postal zone', () => {
    const customer = { ...base.customer!, telephone: undefined }
    expect(buildNrsInvoicePayload({ ...base, customer }).accountingCustomerParty?.telephone).toBeUndefined()
    expect(() => buildNrsInvoicePayload({ ...base, customer: { ...customer, postalAddress: { ...customer.postalAddress, postalZone: '' } } })).toThrow('NRS_CUSTOMER_DETAILS_REQUIRED')
  })

  it('supports the documented G2B invoice classification', () => {
    expect(buildNrsInvoicePayload({ ...base, invoiceKind: 'G2B' }).invoiceKind).toBe('G2B')
  })

  it('does not infer NRS BusinessID from an Avenize business id', () => {
    expect(() => buildNrsInvoicePayload({ ...base, nrsBusinessId: '' }))
      .toThrow('NRS_BUSINESS_ID_REQUIRED')
  })

  it.each([
    [{ ...base, serviceId: 'bad' }, 'NRS_SERVICE_ID_REQUIRED'],
    [{ ...base, issueDate: '2026-02-30' }, 'NRS_INVALID_ISSUE_DATE'],
    [{ ...base, dueDate: '2026-02-30' }, 'NRS_INVALID_DUE_DATE'],
    [{ ...base, dueDate: '2026-11-12' }, 'NRS_DUE_DATE_BEFORE_ISSUE_DATE'],
    [{ ...base, invoiceTypeCode: 'ABC' }, 'NRS_INVALID_INVOICE_TYPE'],
    [{ ...base, invoiceTypeCode: '1234' }, 'NRS_INVALID_INVOICE_TYPE'],
    [{ ...base, currencyCode: 'N' }, 'NRS_INVALID_CURRENCY'],
    [{ ...base, lines: [] }, 'NRS_INVOICE_LINES_REQUIRED'],
    [{ ...base, lines: [{ description: 'Bad', quantity: 0, unitPrice: 1, priceUnit: 'EA' }] }, 'NRS_INVALID_QUANTITY'],
    [{ ...base, vatRatePercent: 101 }, 'NRS_INVALID_TAX_RATE'],
  ])('rejects incomplete or invalid invoice input', (input, error) => {
    expect(() => buildNrsInvoicePayload(input as BuildNrsInvoicePayloadInput)).toThrow(error as string)
  })
})
