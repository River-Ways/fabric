import { buildNrsIrn } from './nrsIrn'

export type NrsInvoiceKind = 'B2B' | 'B2C' | 'B2G' | 'G2B'

export interface NrsPartyInput {
  partyName: string
  tin: string
  email: string
  telephone?: string
  businessDescription?: string
  postalAddress: {
    streetName: string
    cityName: string
    postalZone?: string
    country: string
  }
}

export interface NrsInvoiceLineInput {
  description: string
  quantity: number
  unitPrice: number
  priceUnit: string
}

export interface BuildNrsInvoicePayloadInput {
  /** NRS-issued BusinessID, not Avenize's internal business UUID. */
  nrsBusinessId: string
  serviceId: string
  invoiceNumber: string
  issueDate: string
  dueDate?: string
  invoiceTypeCode: string
  invoiceKind: NrsInvoiceKind
  currencyCode: string
  supplier: NrsPartyInput
  customer?: NrsPartyInput
  lines: NrsInvoiceLineInput[]
  vatRatePercent: number
  taxCategoryId: string
  note?: string
}

export interface NrsInvoicePayload {
  businessID: string
  irn: string
  issueDate: string
  dueDate?: string
  invoiceTypeCode: string
  invoiceKind: NrsInvoiceKind
  documentCurrencyCode: string
  taxCurrencyCode: string
  note?: string
  accountingSupplierParty: NrsPartyInput
  accountingCustomerParty?: NrsPartyInput
  taxTotal: Array<{
    taxAmount: number
    taxSubtotal: Array<{
      taxableAmount: number
      taxAmount: number
      taxCategory: { id: string; percent: number }
    }>
  }>
  legalMonetaryTotal: {
    lineExtensionAmount: number
    taxExclusiveAmount: number
    taxInclusiveAmount: number
    payableAmount: number
  }
  invoiceLine: Array<{
    invoicedQuantity: number
    lineExtensionAmount: number
    item: { name: string; description: string }
    price: { priceAmount: number; baseQuantity: number; priceUnit: string }
  }>
}

function required(value: string, code: string): string {
  const normalized = value.trim()
  if (!normalized) throw new Error(code)
  return normalized
}

function validDate(value: string, code: string): string {
  const match = /^(\d{4})-(\d{2})-(\d{2})$/.exec(value)
  if (!match) throw new Error(code)
  const [, y, m, d] = match
  const date = new Date(Number(y), Number(m) - 1, Number(d))
  if (date.getFullYear() !== Number(y) || date.getMonth() !== Number(m) - 1 || date.getDate() !== Number(d)) {
    throw new Error(code)
  }
  return value
}

function toCents(value: number, code: string): number {
  if (!Number.isFinite(value) || value < 0) throw new Error(code)
  return Math.round((value + Number.EPSILON) * 100)
}

function fromCents(value: number): number {
  return Number((value / 100).toFixed(2))
}

function validateParty(party: NrsPartyInput, code: string): NrsPartyInput {
  return {
    partyName: (() => { const name = required(party.partyName, code); if (name.length > 255) throw new Error(code); return name })(),
    tin: (() => { const tin = required(party.tin, code); if (tin.length > 13) throw new Error(code); return tin })(),
    email: (() => { const email = required(party.email, code); if (email.length > 100 || !/^[^\\s@]+@[^\\s@]+\\.[^\\s@]+$/.test(email)) throw new Error(code); return email })(),
    ...(party.telephone?.trim() ? { telephone: (() => { const phone = party.telephone!.trim(); if (!phone.startsWith('+') || phone.length > 100) throw new Error(code); return phone })() } : {}),
    ...(party.businessDescription?.trim() ? { businessDescription: party.businessDescription.trim() } : {}),
    postalAddress: {
      streetName: (() => { const value = required(party.postalAddress.streetName, code); if (value.length > 255) throw new Error(code); return value })(),
      cityName: (() => { const value = required(party.postalAddress.cityName, code); if (value.length > 100) throw new Error(code); return value })(),
      postalZone: required(party.postalAddress.postalZone ?? '', code),
      country: (() => { const country = required(party.postalAddress.country, code).toUpperCase(); if (!/^[A-Z]{2}$/.test(country)) throw new Error(code); return country })(),
    },
  }
}

/**
 * Maps Avenize's normalized invoice inputs into the documented NRS UBL-JSON
 * core shape. This is a pure local transformation: it does not call NRS,
 * digitally sign, validate remotely, or claim that an invoice is fiscalized.
 *
 * NRS BusinessID and Service ID are external onboarding values; neither is
 * inferred from Avenize's internal business UUID or legal-entity ID.
 */
export function buildNrsInvoicePayload(input: BuildNrsInvoicePayloadInput): NrsInvoicePayload {
  const businessID = required(input.nrsBusinessId, 'NRS_BUSINESS_ID_REQUIRED')
  if (!/^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i.test(businessID)) {
    throw new Error('NRS_INVALID_BUSINESS_ID')
  }
  const serviceId = required(input.serviceId, 'NRS_SERVICE_ID_REQUIRED')
  const invoiceNumber = required(input.invoiceNumber, 'NRS_INVOICE_NUMBER_REQUIRED')
  const issueDate = validDate(input.issueDate, 'NRS_INVALID_ISSUE_DATE')
  const dueDate = input.dueDate ? validDate(input.dueDate, 'NRS_INVALID_DUE_DATE') : undefined
  if (dueDate && dueDate < issueDate) throw new Error('NRS_DUE_DATE_BEFORE_ISSUE_DATE')
  const invoiceTypeCode = required(input.invoiceTypeCode, 'NRS_INVOICE_TYPE_REQUIRED')
  if (!['B2B', 'B2C', 'B2G', 'G2B'].includes(input.invoiceKind)) throw new Error('NRS_INVALID_INVOICE_KIND')
  if (!/^\d{3}$/.test(invoiceTypeCode)) throw new Error('NRS_INVALID_INVOICE_TYPE')
  const currencyCode = required(input.currencyCode, 'NRS_CURRENCY_REQUIRED').toUpperCase()
  if (!/^[A-Z]{3}$/.test(currencyCode)) throw new Error('NRS_INVALID_CURRENCY')
  const taxCategoryId = required(input.taxCategoryId, 'NRS_TAX_CATEGORY_REQUIRED')
  if (!Number.isFinite(input.vatRatePercent) || input.vatRatePercent < 0 || input.vatRatePercent > 100) {
    throw new Error('NRS_INVALID_TAX_RATE')
  }
  if (!Array.isArray(input.lines) || input.lines.length === 0) throw new Error('NRS_INVOICE_LINES_REQUIRED')

  const lines = input.lines.map((line) => {
    const description = required(line.description, 'NRS_INVALID_INVOICE_LINE')
    const priceUnit = required(line.priceUnit, 'NRS_PRICE_UNIT_REQUIRED')
    if (!Number.isFinite(line.quantity) || line.quantity <= 0) throw new Error('NRS_INVALID_QUANTITY')
    const quantity = line.quantity
    const priceCents = toCents(line.unitPrice, 'NRS_INVALID_UNIT_PRICE')
    const lineCents = Math.round(quantity * priceCents)
    if (!Number.isSafeInteger(lineCents)) throw new Error('NRS_AMOUNT_OUT_OF_RANGE')
    return {
      invoicedQuantity: quantity,
      lineExtensionAmount: fromCents(lineCents),
      item: { name: description, description },
      price: { priceAmount: fromCents(priceCents), baseQuantity: 1, priceUnit },
      cents: lineCents,
    }
  })

  const subtotalCents = lines.reduce((sum, line) => sum + line.cents, 0)
  if (!Number.isSafeInteger(subtotalCents)) throw new Error('NRS_AMOUNT_OUT_OF_RANGE')
  const taxCents = Math.round(subtotalCents * input.vatRatePercent / 100)
  const totalCents = subtotalCents + taxCents
  const subtotal = fromCents(subtotalCents)
  const tax = fromCents(taxCents)
  const total = fromCents(totalCents)

  return {
    businessID,
    irn: buildNrsIrn({ invoiceNumber, serviceId, issueDate }),
    issueDate,
    ...(dueDate ? { dueDate } : {}),
    invoiceTypeCode,
    invoiceKind: input.invoiceKind,
    documentCurrencyCode: currencyCode,
    taxCurrencyCode: currencyCode,
    ...(input.note?.trim() ? { note: input.note.trim() } : {}),
    accountingSupplierParty: validateParty(input.supplier, 'NRS_SUPPLIER_DETAILS_REQUIRED'),
    ...(input.customer ? { accountingCustomerParty: validateParty(input.customer, 'NRS_CUSTOMER_DETAILS_REQUIRED') } : {}),
    taxTotal: [{
      taxAmount: tax,
      taxSubtotal: [{
        taxableAmount: subtotal,
        taxAmount: tax,
        taxCategory: { id: taxCategoryId, percent: input.vatRatePercent },
      }],
    }],
    legalMonetaryTotal: {
      lineExtensionAmount: subtotal,
      taxExclusiveAmount: subtotal,
      taxInclusiveAmount: total,
      payableAmount: total,
    },
    invoiceLine: lines.map(({ cents: _cents, ...line }) => line),
  }
}
