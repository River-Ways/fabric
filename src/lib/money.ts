export const parseFiniteMoneyAmount = (value: number | string | null | undefined): number | null => {
  if (typeof value === 'number') return Number.isFinite(value) ? value : null
  if (typeof value !== 'string') return null

  const normalized = value.trim().replace(/,/g, '')
  if (!/^-?(?:\d+(?:\.\d*)?|\.\d+)$/.test(normalized)) return null

  const parsed = Number(normalized)
  return Number.isFinite(parsed) ? parsed : null
}
