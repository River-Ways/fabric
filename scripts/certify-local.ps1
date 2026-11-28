[CmdletBinding()]
param(
  [string]$Branch = "closeout/ads-gate-brand-enforcement-fast-20261128"
)

$ErrorActionPreference = "Stop"
$RepoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
Set-Location $RepoRoot

# Never discard or overwrite local work. This checkout is expected to be isolated and clean.
$dirty = @(git -C $RepoRoot status --porcelain)
if ($LASTEXITCODE -ne 0) { throw "Git status failed; refusing to continue." }
# Certification outputs from prior attempts are expected and must be preserved.
$dirty = @($dirty | Where-Object { $_ -notmatch '^\?\? \.artifacts/ads-gate-certification/' })
if ($dirty.Count -gt 0) {
  $dirty | ForEach-Object { Write-Host $_ }
  throw "Checkout is not clean. No files were changed; preserve/review the local work before certifying."
}

$stamp = Get-Date -Format "yyyyMMdd-HHmmss"
$artifactDir = Join-Path $RepoRoot ".artifacts\ads-gate-certification\$stamp"
New-Item -ItemType Directory -Force -Path $artifactDir | Out-Null
$transcript = Join-Path $artifactDir "transcript.txt"
$evidencePath = Join-Path $artifactDir "evidence.json"
Start-Transcript -Path $transcript -Force | Out-Null

$checks = [System.Collections.Generic.List[object]]::new()
$overall = "INCOMPLETE"
$pythonAvailable = $false
$head = $null
$finalSha = $null
$nodeVersion = $null

function Invoke-LoggedCheck {
  param(
    [Parameter(Mandatory=$true)][string]$Name,
    [Parameter(Mandatory=$true)][string]$Executable,
    [Parameter(Mandatory=$true)][string[]]$Arguments
  )
  Write-Host ""
  Write-Host "=== $Name ==="
  Write-Host ("> " + $Executable + " " + ($Arguments -join " "))
  # Capture native output first, then read LASTEXITCODE before any other
  # command can overwrite it. Stream captured lines to console and transcript.
  $previousErrorActionPreference = $ErrorActionPreference
  try {
    # Windows PowerShell 5.1 can promote native stderr (Git progress output,
    # including "From https://...") to a terminating NativeCommandError even
    # when the executable exits 0. Preserve stderr as transcript output instead.
    $ErrorActionPreference = "Continue"
    $output = @(& $Executable @Arguments 2>&1)
    $code = $LASTEXITCODE
  } finally {
    $ErrorActionPreference = $previousErrorActionPreference
  }
  foreach ($line in $output) {
    $rendered = [string]$line
    Write-Host $rendered
  }
  $status = if ($code -eq 0) { "PASS" } else { "FAIL" }
  $checks.Add([pscustomobject]@{
    name = $Name
    status = $status
    exitCode = $code
    command = $Executable
    arguments = $Arguments
  })
  return $code
}

try {
  $git = (Get-Command git.exe -ErrorAction Stop).Source
  $npm = (Get-Command npm.cmd -ErrorAction Stop).Source

  if ((Invoke-LoggedCheck "Fetch exact PR branch" $git @("-C", $RepoRoot, "fetch", "origin", $Branch, "--no-tags")) -ne 0) {
    throw "Git fetch failed."
  }
  if ((Invoke-LoggedCheck "Checkout fetched branch tip without resetting other worktrees" $git @("-C", $RepoRoot, "checkout", "--detach", "FETCH_HEAD")) -ne 0) {
    throw "Could not check out fetched branch tip."
  }

  $head = (& $git -C $RepoRoot rev-parse HEAD).Trim()
  $fetched = (& $git -C $RepoRoot rev-parse FETCH_HEAD).Trim()
  if ($LASTEXITCODE -ne 0 -or $head -ne $fetched) { throw "HEAD does not match the fetched remote commit." }
  Write-Host "CERTIFIED_SOURCE_SHA=$head"

  $nodeVersion = (Get-Content (Join-Path $RepoRoot ".nvmrc") -Raw).Trim()
  if ($nodeVersion -ne "24.18.0") { throw "Unexpected .nvmrc Node version: $nodeVersion" }

  # Fetch the exact Node runtime from the npm registry, not a GitHub Actions runner/action.
  $nodePathLines = & $npm exec --yes --package="node@$nodeVersion" -- node -p "process.execPath" 2>&1
  if ($LASTEXITCODE -ne 0) { throw "Could not obtain pinned Node $nodeVersion from npm: $($nodePathLines -join ' ')" }
  $nodeExe = ($nodePathLines | ForEach-Object { "$_".Trim() } | Where-Object { $_ -match 'node\.exe$' } | Select-Object -Last 1)
  if (-not $nodeExe -or -not (Test-Path $nodeExe)) { throw "Pinned Node executable path was not returned." }
  $env:PATH = "$(Split-Path $nodeExe);$env:PATH"
  if ((Invoke-LoggedCheck "Verify pinned Node runtime" "node.exe" @("--version")) -ne 0) { throw "Pinned Node failed." }
  if ((node --version).Trim() -ne "v$nodeVersion") { throw "Node runtime does not match .nvmrc." }

  if ((Invoke-LoggedCheck "Install exact lockfile dependencies" $npm @("ci", "--no-audit", "--no-fund")) -ne 0) {
    throw "npm ci failed; stop at the first dependency failure."
  }

  foreach ($check in @(
    @{ Name = "TypeScript typecheck"; Args = @("run", "typecheck") },
    @{ Name = "Oxlint"; Args = @("run", "lint") },
    @{ Name = "Localization catalog"; Args = @("run", "avenize:localization:gate") },
    @{ Name = "Localization formatting"; Args = @("run", "avenize:localization:format-gate") },
    @{ Name = "Unit tests"; Args = @("run", "test:unit") },
    @{ Name = "Dependency integrity"; Args = @("exec", "--", "node", "scripts/verify-dependency-integrity.mjs") },
    @{ Name = "CSP static HTML check"; Args = @("exec", "--", "node", "scripts/check_csp_inline_scripts.mjs") }
  )) {
    if ((Invoke-LoggedCheck $check.Name $npm $check.Args) -ne 0) {
      throw "$($check.Name) failed; stopped at the first source/test failure."
    }
  }

  # Python-backed gates are mandatory. Probe launchers without installing system software.
  foreach ($candidate in @("python3.exe", "python.exe", "py.exe")) {
    $cmd = Get-Command $candidate -ErrorAction SilentlyContinue
    if ($cmd) {
      $probeArgs = if ($candidate -eq "py.exe") { @("-3", "--version") } else { @("--version") }
      $previousErrorActionPreference = $ErrorActionPreference
      try {
        $ErrorActionPreference = "Continue"
        try {
          $probeOutput = @(& $cmd.Source @probeArgs 2>&1)
          $probeExitCode = $LASTEXITCODE
        } catch {
          # Windows App Execution Aliases can resolve through Get-Command but
          # fail at process launch (e.g. python3.exe points to an inaccessible
          # Microsoft Store stub). Treat that as an unavailable launcher and
          # continue probing python.exe / py.exe instead of aborting the run.
          $probeOutput = @($_.Exception.Message)
          $probeExitCode = 127
        }
      } finally {
        $ErrorActionPreference = $previousErrorActionPreference
      }
      foreach ($line in $probeOutput) { Write-Host ([string]$line) }
      if ($probeExitCode -eq 0) {
        if ($candidate -ne "python3.exe") {
          $shim = Join-Path $artifactDir "python3.cmd"
          if ($candidate -eq "py.exe") {
            $shimContent = "@echo off" + [Environment]::NewLine + "call py -3 %*"
          } else {
            $shimContent = "@echo off" + [Environment]::NewLine + 'call "' + $cmd.Source + '" %*'
          }
          Set-Content -Path $shim -Value $shimContent -Encoding ASCII
          $env:PATH = "$artifactDir;$env:PATH"
        }
        $pythonAvailable = $true
        break
      }
    }
  }

  if ($pythonAvailable) {
    foreach ($check in @(
      @{ Name = "Brand constitution"; Args = @("run", "avenize:brand:check") },
      @{ Name = "UI constitution"; Args = @("run", "avenize:ui:constitution") },
      @{ Name = "Replay source safety"; Args = @("exec", "--", "python3", "scripts/check_replay_source_safety.py") }
    )) {
      if ((Invoke-LoggedCheck $check.Name $npm $check.Args) -ne 0) {
        throw "$($check.Name) failed; stop at the first source failure."
      }
    }
  } else {
    $checks.Add([pscustomobject]@{ name = "Python-backed brand/UI/replay gates"; status = "BLOCKED_ENVIRONMENT"; exitCode = $null; command = $null; arguments = @("python3", "python", "py -3 unavailable") })
    Write-Warning "Python launchers are unavailable. Python-backed gates remain BLOCKED; they are not treated as passes."
  }

  if ($pythonAvailable) {
    if ((Invoke-LoggedCheck "Full security and production build" $npm @("run", "build")) -ne 0) {
      throw "Full build/security gate failed; inspect the first failing command in the transcript."
    }
    $overall = "PASS"
  } else {
    # Independent frontend build evidence; this does not replace npm run build.
    if ((Invoke-LoggedCheck "Vite frontend build only (full build remains blocked)" $npm @("exec", "--", "vite", "build")) -ne 0) {
      throw "Vite frontend build failed."
    }
    $overall = "BLOCKED_PYTHON_GATES"
  }

  $finalSha = (& $git -C $RepoRoot rev-parse HEAD).Trim()
  if ($finalSha -ne $head) { throw "Source SHA changed during certification." }
}
catch {
  Write-Error $_
  if ($overall -eq "INCOMPLETE") { $overall = "FAIL_OR_BLOCKED" }
}
finally {
  $evidence = [ordered]@{
    gate = "AVENIZE_ADS_GATE_LOCAL_CERTIFICATION"
    status = $overall
    branch = $Branch
    sourceSha = $head
    finalSha = $finalSha
    nodeVersion = $nodeVersion
    pythonAvailable = $pythonAvailable
    checks = @($checks)
    transcript = $transcript
    generatedAtUtc = (Get-Date).ToUniversalTime().ToString("o")
  }
  $evidence | ConvertTo-Json -Depth 8 | Set-Content -Path $evidencePath -Encoding UTF8
  Stop-Transcript | Out-Null
  Write-Host ""
  Write-Host "CERTIFICATION_STATUS=$overall"
  Write-Host "EVIDENCE=$evidencePath"
  Write-Host "TRANSCRIPT=$transcript"
}
if ($overall -ne "PASS") { exit 1 }
