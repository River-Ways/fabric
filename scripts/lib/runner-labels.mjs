export function parseRunnerLabels(workflowText) {
  const match = workflowText.match(/^\s*runs-on:\s*\[([^\]]+)\]\s*$/m)
  if (!match) return []
  return match[1]
    .split(',')
    .map((label) => label.trim().replace(/^['"]|['"]$/g, ''))
    .filter(Boolean)
}

export function hasRequiredRunnerLabels(workflowText, requiredLabels) {
  const labels = new Set(parseRunnerLabels(workflowText))
  return requiredLabels.every((label) => labels.has(label))
}
