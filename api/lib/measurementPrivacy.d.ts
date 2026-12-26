export const GOOGLE_TAG_ID: string
export function sanitizeMeasurementParams(params: URLSearchParams): void
export function sanitizeMeasurementBody(raw: string, contentType: string): string | null
export function buildGatewayTarget(incomingUrl: URL): URL | null
