/**
 * Read GitHub Actions runs-on declarations and test exact runner-label membership.
 * Supports scalar labels, flow sequences and block sequences. GitHub runner
 * labels are case-insensitive; substring matches are intentionally rejected.
 */

function stripYamlComment(value) {
  let quote = null
  for (let i = 0; i < value.length; i += 1) {
    const char = value[i]
    if (quote === '"') {
      if (char === '\\\\') { i += 1; continue }
      if (char === '"') quote = null
      continue
    }
    if (quote === "'") {
      if (char === "'" && value[i + 1] === "'") { i += 1; continue }
      if (char === "'") quote = null
      continue
    }
    if (char === '"' || char === "'") { quote = char; continue }
    if (char === '#' && (i === 0 || /\\s/.test(value[i - 1]))) return value.slice(0, i).trim()
  }
  return value.trim()
}

function unquote(value) {
  const trimmed = value.trim()
  if (trimmed.length >= 2 && trimmed[0] === trimmed.at(-1) && (trimmed[0] === "'" || trimmed[0] === '"')) {
    return trimmed[0] === "'" ? trimmed.slice(1, -1).replace(/''/g, "'") : trimmed.slice(1, -1).replace(/\\\\(["\\\\])/g, '$1')
  }
  return trimmed
}

function splitFlowSequence(value) {
  const labels = []
  let quote = null
  let start = 0
  for (let i = 0; i < value.length; i += 1) {
    const char = value[i]
    if (quote === '"') {
      if (char === '\\\\') { i += 1; continue }
      if (char === '"') quote = null
      continue
    }
    if (quote === "'") {
      if (char === "'" && value[i + 1] === "'") { i += 1; continue }
      if (char === "'") quote = null
      continue
    }
    if (char === '"' || char === "'") { quote = char; continue }
    if (char === ',') {
      labels.push(value.slice(start, i))
      start = i + 1
    }
  }
  if (quote !== null) return null
  labels.push(value.slice(start))
  return labels.map((label) => unquote(stripYamlComment(label))).filter(Boolean)
}

export function hasRunnerLabel(workflow, expectedLabel) {
  if (typeof workflow !== 'string' || typeof expectedLabel !== 'string' || !expectedLabel.trim()) return false

  const expected = expectedLabel.trim().toLowerCase()
  const lines = workflow.split(/\\r?\\n/)
  for (let i = 0; i < lines.length; i += 1) {
    const match = lines[i].match(/^\\s*runs-on:\\s*(.*?)\\s*$/i)
    if (!match) continue

    const rawValue = stripYamlComment(match[1])
    if (rawValue.startsWith('[')) {
      if (!rawValue.endsWith(']')) continue
      const labels = splitFlowSequence(rawValue.slice(1, -1))
      if (labels?.some((label) => label.toLowerCase() === expected)) return true
      continue
    }

    if (rawValue) {
      if (unquote(rawValue).toLowerCase() === expected) return true
      continue
    }

    // YAML also permits a block sequence:
    // runs-on:
    //   - self-hosted
    //   - avenize-free
    const parentIndent = lines[i].match(/^\\s*/)?.[0].length ?? 0
    for (let j = i + 1; j < lines.length; j += 1) {
      const child = lines[j].match(/^(\\s*)-\\s*(.*?)\\s*$/)
      if (child && child[1].length > parentIndent) {
        const label = unquote(stripYamlComment(child[2]))
        if (label.toLowerCase() === expected) return true
        continue
      }
      if (lines[j].trim() && (lines[j].match(/^\\s*/)?.[0].length ?? 0) <= parentIndent) break
      if (lines[j].trim() && !child) break
    }
  }
  return false
}
