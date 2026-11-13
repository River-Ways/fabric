import { buildNrsIrn } from './nrsIrn'

export type NrsInvoiceKind = 'B2B' | 'B2C' | 'B2G' | 'G2B'

export interface NrsPostalAddressInput {
  streetName: string
  cityName: string
  postalZone: string
  lga: string
  state: string
  country: string
}

export interface NrsPartyInput {
  partyName: string
  tin: string
  email: string
  telephone?: string
  businessDescription?: string
  postalAddress: NrsPostalAddressInput
}

interface NrsInvoiceLineBase {
  description: string
  quantity: number
  unitPrice: number
  priceUnit: string
  sellerItemIdentification?: string
}

export type NrsInvoiceLineInput =
  | (NrsInvoiceLineBase & { kind: 'goods'; hsnCode: string; productCategory: string })
  | (NrsInvoiceLineBase & { kind: 'service'; isicCode: string; serviceCategory: string })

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

interface NrsPartyPayload {
  party_name: string
  tin: string
  email: string
  telephone?: string
  business_description?: string
  postal_address: {
    street_name: string
    city_name: string
    postal_zone: string
    lga: string
    state: string
    country: string
  }
}

type NrsInvoiceLinePayload = {
  invoiced_quantity: number
  line_extension_amount: number
  item: { name: string; description: string; sellers_item_identification?: string }
  price: { price_amount: number; base_quantity: number; price_unit: string }
} & (
  | { hsn_code: string; product_category: string }
  | { isic_code: string; service_category: string }
)

export interface NrsInvoicePayload {
  business_id: string
  irn: string
  issue_date: string
  due_date?: string
  invoice_type_code: string
  invoice_kind: NrsInvoiceKind
  document_currency_code: string
  tax_currency_code: string
  note?: string
  accounting_supplier_party: NrsPartyPayload
  accounting_customer_party?: NrsPartyPayload
  tax_total: Array<{
    tax_amount: number
    tax_subtotal: Array<{
      taxable_amount: number
      tax_amount: number
      tax_category: { id: string; percent: number }
    }>
  }>
  legal_monetary_total: {
    line_extension_amount: number
    tax_exclusive_amount: number
    tax_inclusive_amount: number
    payable_amount: number
  }
  invoice_line: NrsInvoiceLinePayload[]
}

function required(value: string, code: string, maxLength?: number): string {
  const normalized = value.trim()
  if (!normalized || (maxLength !== undefined && normalized.length > maxLength)) {
    throw new Error(code)
  }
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
  const cents = Math.round((value + Number.EPSILON) * 100)
  if (!Number.isSafeInteger(cents)) throw new Error('NRS_AMOUNT_OUT_OF_RANGE')
  return cents
}

function fromCents(value: number): number {
  if (!Number.isSafeInteger(value)) throw new Error('NRS_AMOUNT_OUT_OF_RANGE')
  return Number((value / 100).toFixed(2))
}

function validateParty(party: NrsPartyInput, code: string): NrsPartyPayload {
  const email = required(party.email, code, 100)
  if (!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email)) throw new Error(code)
  const telephone = party.telephone?.trim()
  if (telephone && (!telephone.startsWith('+') || telephone.length > 100)) throw new Error(code)

  return {
    party_name: required(party.partyName, code, 255),
    tin: required(party.tin, code, 100),
    email,
    ...(telephone ? { telephone } : {}),
    ...(party.businessDescription?.trim()
      ? { business_description: required(party.businessDescription, code, 255) }
      : {}),
    postal_address: {
      street_name: required(party.postalAddress.streetName, code, 255),
      city_name: required(party.postalAddress.cityName, code, 100),
      postal_zone: required(party.postalAddress.postalZone, code, 32),
      lga: required(party.postalAddress.lga, code, 32),
      state: required(party.postalAddress.state, code, 32),
      country: (() => {
        const country = required(party.postalAddress.country, code).toUpperCase()
        if (!/^[A-Z]{2}$/.test(country)) throw new Error(code)
        return country
      })(),
    },
  }
}

/**
 * Maps normalized invoice inputs to the snake_case UBL-JSON contract used by
 * the current NIBSS NInvoiceX integration guide for NRS v1.1.
 *
 * This is local preparation only. It does not authenticate, generate a signed
 * QR code, remotely validate, sign, submit, transmit, or fiscalize an invoice.
 */
export function buildNrsInvoicePayload(input: BuildNrsInvoicePayloadInput): NrsInvoicePayload {
  const businessId = required(input.nrsBusinessId, 'NRS_BUSINESS_ID_REQUIRED')
  if (!/^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i.test(businessId)) {
    throw new Error('NRS_INVALID_BUSINESS_ID')
  }
  const serviceId = required(input.serviceId, 'NRS_SERVICE_ID_REQUIRED')
  const invoiceNumber = required(input.invoiceNumber, 'NRS_INVOICE_NUMBER_REQUIRED')
  const issueDate = validDate(input.issueDate, 'NRS_INVALID_ISSUE_DATE')
  const dueDate = input.dueDate ? validDate(input.dueDate, 'NRS_INVALID_DUE_DATE') : undefined
  if (dueDate && dueDate <= issueDate) throw new Error('NRS_DUE_DATE_BEFORE_ISSUE_DATE')

  const invoiceTypeCode = required(input.invoiceTypeCode, 'NRS_INVOICE_TYPE_REQUIRED')
  if (!/^\d{3}$/.test(invoiceTypeCode)) throw new Error('NRS_INVALID_INVOICE_TYPE')
  if (!['B2B', 'B2C', 'B2G', 'G2B'].includes(input.invoiceKind)) {
    throw new Error('NRS_INVALID_INVOICE_KIND')
  }
  const currencyCode = required(input.currencyCode, 'NRS_CURRENCY_REQUIRED').toUpperCase()
  if (!/^[A-Z]{3}$/.test(currencyCode)) throw new Error('NRS_INVALID_CURRENCY')
  const taxCategoryId = required(input.taxCategoryId, 'NRS_TAX_CATEGORY_REQUIRED')
  if (!Number.isFinite(input.vatRatePercent) || input.vatRatePercent < 0 || input.vatRatePercent > 100) {
    throw new Error('NRS_INVALID_TAX_RATE')
  }
  if (!Array.isArray(input.lines) || input.lines.length === 0) throw new Error('NRS_INVOICE_LINES_REQUIRED')

  const lines = input.lines.map((line): NrsInvoiceLinePayload & { cents: number } => {
    const description = required(line.description, 'NRS_INVALID_INVOICE_LINE', 255)
    const priceUnit = required(line.priceUnit, 'NRS_PRICE_UNIT_REQUIRED', 32)
    if (!Number.isFinite(line.quantity) || line.quantity <= 0) throw new Error('NRS_INVALID_QUANTITY')
    const priceCents = toCents(line.unitPrice, 'NRS_INVALID_UNIT_PRICE')
    if (priceCents <= 0) throw new Error('NRS_INVALID_UNIT_PRICE')
    const lineCents = Math.round(line.quantity * priceCents)
    if (!Number.isSafeInteger(lineCents)) throw new Error('NRS_AMOUNT_OUT_OF_RANGE')
    if (lineCents <= 0) throw new Error('NRS_INVALID_INVOICE_LINE_AMOUNT')
    const common = {
      invoiced_quantity: line.quantity,
      line_extension_amount: fromCents(lineCents),
      item: {
        name: description,
        description,
        ...(line.sellerItemIdentification?.trim()
          ? { sellers_item_identification: required(line.sellerItemIdentification, 'NRS_INVALID_INVOICE_LINE', 100) }
          : {}),
      },
      price: { price_amount: fromCents(priceCents), base_quantity: 1, price_unit: priceUnit },
      cents: lineCents,
    }
    if (line.kind === 'goods') {
      return {
        ...common,
        hsn_code: required(line.hsnCode, 'NRS_GOODS_CLASSIFICATION_REQUIRED', 32),
        product_category: required(line.productCategory, 'NRS_GOODS_CLASSIFICATION_REQUIRED', 255),
      }
    }
    return {
      ...common,
      isic_code: required(line.isicCode, 'NRS_SERVICE_CLASSIFICATION_REQUIRED', 32),
      service_category: required(line.serviceCategory, 'NRS_SERVICE_CLASSIFICATION_REQUIRED', 255),
    }
  })

  const subtotalCents = lines.reduce((sum, line) => sum + line.cents, 0)
  if (!Number.isSafeInteger(subtotalCents)) throw new Error('NRS_AMOUNT_OUT_OF_RANGE')
  const taxCents = Math.round(subtotalCents * input.vatRatePercent / 100)
  if (!Number.isSafeInteger(taxCents)) throw new Error('NRS_AMOUNT_OUT_OF_RANGE')
  const totalCents = subtotalCents + taxCents
  const subtotal = fromCents(subtotalCents)
  const tax = fromCents(taxCents)
  const total = fromCents(totalCents)

  return {
    business_id: businessId,
    irn: buildNrsIrn({ invoiceNumber, serviceId, issueDate }),
    issue_date: issueDate,
    ...(dueDate ? { due_date: dueDate } : {}),
    invoice_type_code: invoiceTypeCode,
    invoice_kind: input.invoiceKind,
    document_currency_code: currencyCode,
    tax_currency_code: currencyCode,
    ...(input.note?.trim() ? { note: required(input.note, 'NRS_INVALID_NOTE', 1000) } : {}),
    accounting_supplier_party: validateParty(input.supplier, 'NRS_SUPPLIER_DETAILS_REQUIRED'),
    ...(input.customer
      ? { accounting_customer_party: validateParty(input.customer, 'NRS_CUSTOMER_DETAILS_REQUIRED') }
      : {}),
    tax_total: [{
      tax_amount: tax,
      tax_subtotal: [{
        taxable_amount: subtotal,
        tax_amount: tax,
        tax_category: { id: taxCategoryId, percent: input.vatRatePercent },
      }],
    }],
    legal_monetary_total: {
      line_extension_amount: subtotal,
      tax_exclusive_amount: subtotal,
      tax_inclusive_amount: total,
      payable_amount: total,
    },
    invoice_line: lines.map(({ cents: _cents, ...line }) => line),
  }
}
