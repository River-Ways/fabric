const repository = process.env.GITHUB_REPOSITORY
const token = process.env.GH_TOKEN || process.env.GITHUB_TOKEN
const requiredCheck = 'Avenize Release Evidence'

function stop(message) {
  console.error(`PRODUCTION GUARD BLOCKED: ${message}`)
  process.exit(1)
}

if (!repository || !/^[^/]+\/[^/]+$/.test(repository)) stop('GITHUB_REPOSITORY is missing or invalid')
if (!token) stop('GH_TOKEN or GITHUB_TOKEN is required')

const headers = {
  Accept: 'application/vnd.github+json',
  Authorization: `Bearer ${token}`,
  'X-GitHub-Api-Version': '2022-11-28',
}

async function github(path) {
  const response = await fetch(`https://api.github.com/repos/${repository}${path}`, { headers })
  if (!response.ok) {
    const body = await response.text()
    stop(`GitHub API returned HTTP ${response.status} for ${path}: ${body.slice(0, 500)}`)
  }
  return response.json()
}

const rulesetResponse = await github('/rulesets?per_page=100')
const rulesets = Array.isArray(rulesetResponse) ? rulesetResponse : []
const protectMainSummary = rulesets.find((item) => item.name === 'Protect main' && item.enforcement === 'active')

if (!protectMainSummary) stop('active Protect main ruleset was not found')

const protectMain = await github(`/rulesets/${protectMainSummary.id}`)
const rules = protectMain.rules || []
const requiredChecksRule = rules.find((rule) => rule.type === 'required_status_checks')
const contexts = requiredChecksRule?.parameters?.required_status_checks?.map((item) => item.context) || []

if (!contexts.includes(requiredCheck)) {
  stop(`Protect main does not require the '${requiredCheck}' status check`)
}

const pullRequestRule = rules.find((rule) => rule.type === 'pull_request')
const approvals = pullRequestRule?.parameters?.required_approving_review_count || 0
if (approvals < 1) stop('Protect main must require at least one approving review')
if ((protectMain.bypass_actors || []).length > 0) {
  stop('Protect main has bypass actors; remove them before production promotion')
}

console.log(`PASS: Protect main requires ${requiredCheck} and at least one approving review, with no bypass actors.`)

const environment = await github('/environments/production')
const protections = environment.protection_rules || []
const reviewerRule = protections.find((rule) => rule.type === 'required_reviewers')
const reviewerCount = reviewerRule?.reviewers?.length || 0

if (reviewerCount < 1) stop('production environment has no required reviewers')
if (reviewerRule.prevent_self_review !== true) {
  stop('production environment must prevent the deployment initiator from approving their own deployment')
}

const branchPolicy = environment.deployment_branch_policy
if (!branchPolicy || branchPolicy.protected_branches !== true) {
  stop('production environment must restrict deployments to protected branches; the workflow separately enforces main')
}

console.log(`PASS: production environment requires ${reviewerCount} reviewer(s), prevents self-review, and allows protected branches only.`)
console.log('PRODUCTION GUARDS PASS: repository and environment protections are configured.')
