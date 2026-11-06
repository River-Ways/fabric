// GitHub Actions `runs-on` label matching.
//
// A self-hosted runner is selected by a SET of labels, not by a fixed string.
// The documented zero-cost runner deliberately declares all four labels
// `self-hosted`, `Windows`, `X64` and the custom `avenize-free` label (see
// docs/operations/GITHUB_ACTIONS_ZERO_COST_RECOVERY.md). A workflow therefore
// targets that lane when its label set CONTAINS `avenize-free` alongside
// `self-hosted`. Requiring the literal `[self-hosted, avenize-free]` rejects a
// more precise declaration and reports a false failure.

const RUNS_ON_LINE = /^[ \t]*runs-on:[ \t]*(.+?)[ \t]*$/gm

const HOSTED_LABEL = /^(ubuntu|windows|macos)-/

/** Parse every `runs-on:` declaration in a workflow into an array of label arrays. */
export function parseRunsOnLabels(workflowText) {
  if (typeof workflowText !== 'string') return []
  const declarations = []
  for (const match of workflowText.matchAll(RUNS_ON_LINE)) {
    const raw = match[1]
    const list = raw.startsWith('[') && raw.endsWith(']') ? raw.slice(1, -1) : raw
    declarations.push(
      list
        .split(',')
        .map((label) => label.trim().replace(/^['"]|['"]$/g, ''))
        .filter(Boolean),
    )
  }
  return declarations
}

/** True when the workflow targets the `avenize-free` self-hosted lane. */
export function runsOnSelfHostedFree(workflowText) {
  return parseRunsOnLabels(workflowText).some(
    (labels) => labels.includes('self-hosted') && labels.includes('avenize-free'),
  )
}

/** True when the workflow targets a GitHub-hosted runner. */
export function runsOnHosted(workflowText) {
  return parseRunsOnLabels(workflowText).some((labels) =>
    labels.some((label) => HOSTED_LABEL.test(label)),
  )
}
