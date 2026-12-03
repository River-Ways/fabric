[CmdletBinding()]
param(
  [string]$RepositoryUrl = "https://github.com/akinsify00511-cpu/fabric.git",
  [string]$Ref = "work/ads-gate-experience-acceleration-20261128",
  [string]$Destination = (Join-Path $env:TEMP "avenize-certification-$([guid]::NewGuid().ToString('N'))"),
  [switch]$IncludeAdsReadiness
)

$ErrorActionPreference = "Stop"
$Destination = [System.IO.Path]::GetFullPath($Destination)
$checks = New-Object System.Collections.Generic.List[object]
$startedAt = (Get-Date).ToUniversalTime().ToString("o")
$transcriptStarted = $false

function Invoke-RequiredNative {
  param([string]$Name, [string[]]$Arguments)
  & $Name @Arguments
  if ($LASTEXITCODE -ne 0) {
    throw "$Name $($Arguments -join ' ') failed with exit code $LASTEXITCODE."
  }
}

function Invoke-Check {
  param([string]$Name, [string]$Command, [string[]]$Arguments)
  Write-Host ""
  Write-Host "=== $Name ===" -ForegroundColor Cyan
  $timer = [System.Diagnostics.Stopwatch]::StartNew()
  & $Command @Arguments 2>&1 | Tee-Object -FilePath $script:logPath -Append
  $exitCode = $LASTEXITCODE
  $timer.Stop()
  $status = if ($exitCode -eq 0) { "PASS" } else { "FAIL" }
  $script:checks.Add([pscustomobject]@{
    name = $Name
    status = $status
    exitCode = $exitCode
    durationSeconds = [math]::Round($timer.Elapsed.TotalSeconds, 2)
  })
  if ($exitCode -ne 0) {
    throw "$Name failed with exit code $exitCode. Fix this first failure, commit the targeted correction, then certify the new exact SHA."
  }
}

try {
  if (-not (Get-Command git -ErrorAction SilentlyContinue)) { throw "Git is required. Install Git for Windows and authenticate with your normal Git Credential Manager; do not paste tokens into this script." }
  if (-not (Get-Command node -ErrorAction SilentlyContinue)) { throw "Node.js is required. Install the version pinned in the repository .nvmrc." }
  if (-not (Get-Command npm -ErrorAction SilentlyContinue)) { throw "npm is required and must match the installed Node.js runtime." }

  Write-Host "Resolving the exact trusted commit for $Ref ..."
  $remoteLine = git ls-remote $RepositoryUrl "refs/heads/$Ref" | Select-Object -First 1
  if ($LASTEXITCODE -ne 0 -or [string]::IsNullOrWhiteSpace($remoteLine)) {
    throw "Could not resolve refs/heads/$Ref. Check repository access and Git Credential Manager authentication."
  }
  $commitSha = ($remoteLine -split "\s+")[0].Trim()
  if ($commitSha -notmatch "^[0-9a-f]{40}$") { throw "Git returned an invalid commit SHA: $commitSha" }

  if (Test-Path $Destination) {
    throw "Destination already exists: $Destination. Choose a fresh destination; existing files will never be deleted by this script."
  }

  New-Item -ItemType Directory -Path $Destination -Force | Out-Null
  Push-Location $Destination
  git init
  if ($LASTEXITCODE -ne 0) { throw "git init failed." }
  git remote add origin $RepositoryUrl
  if ($LASTEXITCODE -ne 0) { throw "Could not configure the repository remote." }

  Write-Host "Fetching only trusted SHA $commitSha (no GitHub Actions or codeload downloads) ..."
  Invoke-RequiredNative -Name "git" -Arguments @("fetch", "--no-tags", "--depth=1", "origin", $commitSha)
  Invoke-RequiredNative -Name "git" -Arguments @("checkout", "--force", "--detach", "FETCH_HEAD")
  $actualSha = (git rev-parse HEAD).Trim()
  if ($actualSha -ne $commitSha) { throw "Checked out $actualSha but expected $commitSha." }

  $auditDir = Join-Path $Destination ".local-audit"
  New-Item -ItemType Directory -Path $auditDir -Force | Out-Null
  $script:logPath = Join-Path $auditDir "certification.log"
  $reportPath = Join-Path $auditDir "certification.json"
  Start-Transcript -Path (Join-Path $auditDir "transcript.txt") -Force | Out-Null
  $transcriptStarted = $true

  Write-Host "Trusted revision: $actualSha"
  Write-Host "Working directory: $Destination"
  Write-Host "Runner: local Windows PowerShell (no self-hosted or hosted runner)"

  $expectedNode = (Get-Content ".nvmrc" -Raw).Trim().TrimStart("v")
  $actualNode = (node --version).Trim().TrimStart("v")
  if ($actualNode -ne $expectedNode) {
    throw "Node version mismatch. Repository requires $expectedNode; local machine has $actualNode. Install the pinned version and rerun."
  }
  Write-Host "Pinned Node: $actualNode"
  Write-Host "npm: $((npm --version).Trim())"

  Invoke-Check -Name "Install locked dependencies" -Command "npm" -Arguments @("ci", "--no-audit", "--no-fund")
  Invoke-Check -Name "TypeScript typecheck" -Command "npm" -Arguments @("run", "typecheck")
  Invoke-Check -Name "Lint" -Command "npm" -Arguments @("run", "lint")
  Invoke-Check -Name "Unit tests" -Command "npm" -Arguments @("run", "test:unit")
  Invoke-Check -Name "Localization catalog gate" -Command "npm" -Arguments @("run", "avenize:localization:gate")
  Invoke-Check -Name "Localization formatting gate" -Command "npm" -Arguments @("run", "avenize:localization:format-gate")
  Invoke-Check -Name "Design anti-slop gate" -Command "npm" -Arguments @("run", "avenize:anti-slop")
  Invoke-Check -Name "Design skill-stack gate" -Command "npm" -Arguments @("run", "avenize:design:skill-stack")
  Invoke-Check -Name "UI contract gate" -Command "npm" -Arguments @("run", "test:ui-contract")

  $python = Get-Command python -ErrorAction SilentlyContinue
  if (-not $python) { throw "Python is required for the brand and UI constitution checks. Install Python 3.12 and ensure python.exe is on PATH." }
  Invoke-Check -Name "Brand constitution" -Command "python" -Arguments @("scripts/check_brand_constitution.py")
  Invoke-Check -Name "UI/UX constitution" -Command "python" -Arguments @("scripts/check_ui_constitution.py")
  Invoke-Check -Name "Production build and build-time security gates" -Command "npm" -Arguments @("run", "build")

  if ($IncludeAdsReadiness) {
    Write-Host ""
    Write-Host "=== Read-only live Ads Readiness probe ===" -ForegroundColor Cyan
    $timer = [System.Diagnostics.Stopwatch]::StartNew()
    & npm run avenize:ads-readiness 2>&1 | Tee-Object -FilePath $script:logPath -Append
    $exitCode = $LASTEXITCODE
    $timer.Stop()
    $status = if ($exitCode -eq 0) { "PASS" } else { "BLOCKED_OR_FAIL" }
    $checks.Add([pscustomobject]@{
      name = "Read-only live Ads Readiness"
      status = $status
      exitCode = $exitCode
      durationSeconds = [math]::Round($timer.Elapsed.TotalSeconds, 2)
    })
  }

  $report = [pscustomobject]@{
    repository = $RepositoryUrl
    ref = $Ref
    commit = $actualSha
    startedAt = $startedAt
    completedAt = (Get-Date).ToUniversalTime().ToString("o")
    machine = $env:COMPUTERNAME
    operatingSystem = [System.Environment]::OSVersion.VersionString
    node = $actualNode
    npm = (npm --version).Trim()
    checks = @($checks)
    overall = if (@($checks | Where-Object { $_.status -ne "PASS" }).Count -eq 0) { "PASS" } else { "REVIEW" }
  }
  $report | ConvertTo-Json -Depth 6 | Set-Content -Path $reportPath -Encoding UTF8
  Write-Host ""
  Write-Host "LOCAL CERTIFICATION COMPLETE: $($report.overall)" -ForegroundColor Green
  Write-Host "Evidence: $reportPath"
  Write-Host "Commit: $actualSha"
}
catch {
  $failure = $_.Exception.Message
  Write-Error $failure
  if ($Destination -and (Test-Path $Destination)) {
    $auditDir = Join-Path $Destination ".local-audit"
    if (-not (Test-Path $auditDir)) { New-Item -ItemType Directory -Path $auditDir -Force | Out-Null }
    $failureReport = [pscustomobject]@{
      repository = $RepositoryUrl
      ref = $Ref
      startedAt = $startedAt
      failedAt = (Get-Date).ToUniversalTime().ToString("o")
      failure = $failure
      checks = @($checks)
      overall = "FAIL"
    }
    $failureReport | ConvertTo-Json -Depth 6 | Set-Content -Path (Join-Path $auditDir "certification.json") -Encoding UTF8
  }
  exit 1
}
finally {
  if ($transcriptStarted) { Stop-Transcript | Out-Null }
  if ((Get-Location).Path -eq $Destination) { Pop-Location }
}
