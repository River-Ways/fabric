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
    postalAddress: {
      streetName: '1 Test Road', cityName: 'Lagos', postalZone: '100001',
      lga: 'NG-LA-IKJ', state: 'NG-LA', country: 'NG',
    },
  },
  customer: {
    partyName: 'Buyer Limited',
    tin: '87654321-0001',
    email: 'buyer@example.test',
    telephone: '+2348111111111',
    postalAddress: {
      streetName: '2 Buyer Road', cityName: 'Abuja', postalZone: '900001',
      lga: 'NG-FC-ABJ', state: 'NG-FC', country: 'NG',
    },
  },
  lines: [
    {
      kind: 'service', description: 'Service A', quantity: 2,
      unitPrice: 1000, priceUnit: 'E48', isicCode: '6201',
      serviceCategory: 'Computer programming activities',
    },
    {
      kind: 'goods', description: 'Service B', quantity: 1,
      unitPrice: 500, priceUnit: 'EA', hsnCode: '1006.30',
      productCategory: 'Cereals; rice',
    },
  ],
  vatRatePercent: 7.5,
  taxCategoryId: 'STANDARD_VAT',
}

describe('NRS invoice payload mapping', () => {
  it('maps the documented snake_case contract and derives totals from invoice lines', () => {
    const payload = buildNrsInvoicePayload(base)
    expect(payload.irn).toBe('INV001-94ND90NR-20261113')
    expect(payload.business_id).toBe(base.nrsBusinessId)
    expect(payload.legal_monetary_total).toEqual({
      line_extension_amount: 2500,
      tax_exclusive_amount: 2500,
      tax_inclusive_amount: 2687.5,
      payable_amount: 2687.5,
    })
    expect(payload.tax_total[0].tax_amount).toBe(187.5)
    expect(payload.invoice_line).toHaveLength(2)
    expect(payload.invoice_line[0]).toHaveProperty('isic_code', '6201')
    expect(payload.invoice_line[1]).toHaveProperty('hsn_code', '1006.30')
    expect(payload.accounting_supplier_party.tin).toBe(base.supplier.tin)
    expect(payload.accounting_customer_party?.party_name).toBe('Buyer Limited')
    expect(payload.accounting_supplier_party.postal_address).toMatchObject({
      lga: 'NG-LA-IKJ', state: 'NG-LA', country: 'NG',
    })
  })

  it('allows optional telephone while requiring buyer LGA, state and postal zone', () => {
    const customer = { ...base.customer!, telephone: undefined }
    expect(buildNrsInvoicePayload({ ...base, customer }).accounting_customer_party?.telephone).toBeUndefined()
    expect(() => buildNrsInvoicePayload({
      ...base,
      customer: { ...customer, postalAddress: { ...customer.postalAddress, postalZone: '' } },
    })).toThrow('NRS_CUSTOMER_DETAILS_REQUIRED')
    expect(() => buildNrsInvoicePayload({
      ...base,
      customer: { ...customer, postalAddress: { ...customer.postalAddress, lga: '' } },
    })).toThrow('NRS_CUSTOMER_DETAILS_REQUIRED')
    expect(() => buildNrsInvoicePayload({
      ...base,
      customer: { ...customer, postalAddress: { ...customer.postalAddress, state: '' } },
    })).toThrow('NRS_CUSTOMER_DETAILS_REQUIRED')
  })

  it('supports the documented G2B invoice classification', () => {
    expect(buildNrsInvoicePayload({ ...base, invoiceKind: 'G2B' }).invoice_kind).toBe('G2B')
  })

  it('does not infer NRS BusinessID from an Avenize business id', () => {
    expect(() => buildNrsInvoicePayload({ ...base, nrsBusinessId: '' }))
      .toThrow('NRS_BUSINESS_ID_REQUIRED')
  })

  it('rejects taxpayer identifiers longer than the documented limit', () => {
    expect(() => buildNrsInvoicePayload({
      ...base,
      supplier: { ...base.supplier, tin: '12345678901234' },
    })).toThrow('NRS_SUPPLIER_DETAILS_REQUIRED')
  })

  it('rejects malformed email addresses', () => {
    expect(() => buildNrsInvoicePayload({
      ...base,
      supplier: { ...base.supplier, email: 'not-an-email' },
    })).toThrow('NRS_SUPPLIER_DETAILS_REQUIRED')
  })

  it.each([
    [{ ...base, serviceId: 'bad' }, 'NRS_SERVICE_ID_REQUIRED'],
    [{ ...base, issueDate: '2026-02-30' }, 'NRS_INVALID_ISSUE_DATE'],
    [{ ...base, dueDate: '2026-02-30' }, 'NRS_INVALID_DUE_DATE'],
    [{ ...base, dueDate: '2026-11-12' }, 'NRS_DUE_DATE_BEFORE_ISSUE_DATE'],
    [{ ...base, dueDate: '2026-11-13' }, 'NRS_DUE_DATE_BEFORE_ISSUE_DATE'],
    [{ ...base, invoiceTypeCode: 'ABC' }, 'NRS_INVALID_INVOICE_TYPE'],
    [{ ...base, invoiceTypeCode: '1234' }, 'NRS_INVALID_INVOICE_TYPE'],
    [{ ...base, currencyCode: 'N' }, 'NRS_INVALID_CURRENCY'],
    [{ ...base, lines: [] }, 'NRS_INVOICE_LINES_REQUIRED'],
    [{ ...base, lines: [{ ...base.lines[0], quantity: 0 }] }, 'NRS_INVALID_QUANTITY'],
    [{ ...base, lines: [{ ...base.lines[0], unitPrice: 0 }] }, 'NRS_INVALID_UNIT_PRICE'],
    [{ ...base, lines: [{ ...base.lines[0], isicCode: '', serviceCategory: '' }] }, 'NRS_SERVICE_CLASSIFICATION_REQUIRED'],
    [{ ...base, lines: [{ ...base.lines[1], hsnCode: '', productCategory: '' }] }, 'NRS_GOODS_CLASSIFICATION_REQUIRED'],
    [{ ...base, vatRatePercent: 101 }, 'NRS_INVALID_TAX_RATE'],
  ])('rejects incomplete or invalid invoice input', (input, error) => {
    expect(() => buildNrsInvoicePayload(input as BuildNrsInvoicePayloadInput)).toThrow(error as string)
  })
})
