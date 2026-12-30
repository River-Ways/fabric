/**
 * Select only the newest CI workflow run for the exact commit being certified.
 * A successful run for another SHA is not evidence for this candidate.
 */
export function latestExactHeadCiRun(runs, headSha) {
  return (Array.isArray(runs) ? runs : [])
    .filter((run) => run?.name === 'CI' && run?.head_sha === headSha)
    .sort((a, b) => Date.parse(b.created_at ?? '') - Date.parse(a.created_at ?? ''))[0] ?? null
}
