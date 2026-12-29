/**
 * Read GitHub Actions runs-on declarations and test exact runner-label membership.
 * Supports scalar labels (ubuntu-24.04) and flow sequences
 * ([self-hosted, Windows, X64, avenize-free]). GitHub runner labels are
 * case-insensitive; substring matches are intentionally not accepted.
 */
export function hasRunnerLabel(workflow, expectedLabel) {
  if (typeof workflow !== 'string' || typeof expectedLabel !== 'string' || !expectedLabel.trim()) {
    return false
  }

  const expected = expectedLabel.trim().toLowerCase()
  const declarations = workflow.matchAll(/^\s*runs-on:\s*(.*?)\s*$/gmi)

  for (const [, rawValue] of declarations) {
    const value = rawValue.trim()
    if (value.startsWith('[') && value.endsWith(']')) {
      const labels = value.slice(1, -1).split(',').map((label) => {
        const trimmed = label.trim()
        return trimmed.replace(/^(['"])(.*)\1$/, '$2').toLowerCase()
      })
      if (labels.includes(expected)) return true
      continue
    }

    const scalar = value.replace(/^(['"])(.*)\1$/, '$2').toLowerCase()
    if (scalar === expected) return true
  }

  return false
}
