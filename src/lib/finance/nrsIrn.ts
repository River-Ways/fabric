/**
 * Deterministic NRS Invoice Reference Number (IRN) construction.
 *
 * This is a local identifier helper only. It does not register an invoice,
 * validate a tax document, sign it, obtain an NRS response, or establish
 * regulatory compliance. The taxpayer's Service ID must be issued/configured
 * through the applicable NRS onboarding path.
 */

export interface NrsIrnInput {
  invoiceNumber: string
  serviceId: string
  issueDate: string | Date
}

const INVOICE_NUMBER_PATTERN = /^[A-Za-z0-9]+$/
const SERVICE_ID_PATTERN = /^[A-Za-z0-9]{8}$/

function toNrsIssueDate(value: string | Date): string {
  if (value instanceof Date) {
    if (Number.isNaN(value.getTime())) {
      throw new Error('NRS_IRN_INVALID_ISSUE_DATE')
    }
    const year = value.getFullYear()
    const month = String(value.getMonth() + 1).padStart(2, '0')
    const day = String(value.getDate()).padStart(2, '0')
    return `${year}${month}${day}`
  }

  const match = /^(\d{4})-(\d{2})-(\d{2})$/.exec(value.trim())
  if (!match) throw new Error('NRS_IRN_INVALID_ISSUE_DATE')

  const [, year, month, day] = match
  const parsed = new Date(Number(year), Number(month) - 1, Number(day))
  if (
    parsed.getFullYear() !== Number(year) ||
    parsed.getMonth() !== Number(month) - 1 ||
    parsed.getDate() !== Number(day)
  ) {
    throw new Error('NRS_IRN_INVALID_ISSUE_DATE')
  }
  return `${year}${month}${day}`
}

/**
 * Builds the NRS IRN string: invoiceNumber-ServiceID-YYYYMMDD.
 * The input invoice number and service ID are preserved exactly as supplied.
 */
export function buildNrsIrn({ invoiceNumber, serviceId, issueDate }: NrsIrnInput): string {
  const normalizedInvoiceNumber = invoiceNumber.trim()
  const normalizedServiceId = serviceId.trim()

  if (!normalizedInvoiceNumber || !INVOICE_NUMBER_PATTERN.test(normalizedInvoiceNumber)) {
    throw new Error('NRS_IRN_INVALID_INVOICE_NUMBER')
  }
  if (!SERVICE_ID_PATTERN.test(normalizedServiceId)) {
    throw new Error('NRS_IRN_INVALID_SERVICE_ID')
  }

  const irn = `${normalizedInvoiceNumber}-${normalizedServiceId}-${toNrsIssueDate(issueDate)}`
  if (irn.length > 80) throw new Error('NRS_IRN_EXCEEDS_MAX_LENGTH')
  return irn
}
