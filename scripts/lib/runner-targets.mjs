// Runner-target helpers for workflow wiring gates.
//
// A literal `includes('runs-on: [self-hosted, avenize-free]')` test breaks as
// soon as a workflow adds a label, e.g. `[self-hosted, Windows, X64,
// avenize-free]`, and then reports a wiring FAILURE for a workflow that does
// target the runner. Parse the flow sequence and test label membership instead.

export function runsOnLabelSets(workflowText) {
  const text = String(workflowText ?? '')
  return [...text.matchAll(/^[ \t]*runs-on:[ \t]*\[([^\]]*)\][ \t]*$/gm)].map((match) =>
    match[1].split(',').map((label) => label.trim()).filter(Boolean),
  )
}

export function runsOnTargets(workflowText, label) {
  return runsOnLabelSets(workflowText).some((labels) => labels.includes(label))
}
