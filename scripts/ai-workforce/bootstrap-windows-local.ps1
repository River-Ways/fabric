[CmdletBinding()]
param(
  [switch]$InstallOllama,
  [switch]$InstallOpenCode,
  [switch]$InstallPaperclip,
  [switch]$PullModel,
  [string]$Model
)
$ErrorActionPreference = "Stop"
function Get-CommandPath([string]$Name) {
  $command = Get-Command $Name -ErrorAction SilentlyContinue
  if ($command) { return $command.Source }
  return $null
}
function Write-Check([string]$Name, [bool]$Passed, [string]$Detail) {
  $status = if ($Passed) { "PASS" } else { "BLOCKED" }
  Write-Host ("[{0}] {1}: {2}" -f $status, $Name, $Detail)
}
Write-Host ""
Write-Host "Avenize local AI workforce bootstrap (Windows)" -ForegroundColor Cyan
Write-Host "This installs only local developer tools when their switches are supplied."
Write-Host "It does not configure production credentials, deploy, migrate, merge, or push."
Write-Host ""
$os = Get-CimInstance Win32_OperatingSystem
$build = [int]$os.BuildNumber
$windowsSupported = ($os.Caption -match "Windows 11" -and $build -ge 22000) -or
                    ($os.Caption -match "Windows 10" -and $build -ge 19045)
$ramGB = [math]::Floor((Get-CimInstance Win32_ComputerSystem).TotalPhysicalMemory / 1GB)
$gpuNames = @(Get-CimInstance Win32_VideoController | ForEach-Object { $_.Name } | Where-Object { $_ })
Write-Check "Windows version" $windowsSupported "$($os.Caption), build $build (Windows 10 22H2 / Windows 11 required)"
Write-Check "System memory" ($ramGB -ge 8) "$ramGB GB RAM detected; 16 GB+ is preferable for coding models"
Write-Check "GPU" ($gpuNames.Count -gt 0) ($gpuNames -join "; ")
if (-not $windowsSupported) { throw "Unsupported Windows version. Update to Windows 10 22H2 or Windows 11 before continuing." }
$winget = Get-CommandPath "winget"
$npm = Get-CommandPath "npm"
$node = Get-CommandPath "node"
$ollama = Get-CommandPath "ollama"
$opencode = Get-CommandPath "opencode"
if ($InstallOllama -and -not $ollama) {
  if (-not $winget) { throw "winget is not available. Install Ollama manually from https://ollama.com/download/windows." }
  Write-Host "Installing Ollama for the current Windows user..."
  & $winget install --id Ollama.Ollama --exact --accept-package-agreements --accept-source-agreements
  if ($LASTEXITCODE -ne 0) { throw "Ollama installation failed with exit code $LASTEXITCODE." }
  $ollama = Get-CommandPath "ollama"
}
if ($InstallOpenCode -and -not $opencode) {
  if (-not $npm) { throw "npm is required. Install Node.js 24 LTS, open a new PowerShell window, then rerun." }
  Write-Host "Installing OpenCode CLI (open-source; local model provider)..."
  & $npm install --global opencode-ai
  if ($LASTEXITCODE -ne 0) { throw "OpenCode installation failed with exit code $LASTEXITCODE." }
  $opencode = Get-CommandPath "opencode"
}
if (-not $node) { $node = Get-CommandPath "node" }
if (-not $npm) { $npm = Get-CommandPath "npm" }
$nodeMajor = 0
if ($node) {
  $nodeVersion = (& $node --version).Trim().TrimStart("v")
  $nodeMajor = [int](($nodeVersion -split "\.")[0])
}
$nodeReady = $nodeMajor -ge 24
Write-Check "Node.js 24+" $nodeReady $(if ($node) { "node $nodeVersion" } else { "Node.js not installed" })
if ($InstallPaperclip) {
  if (-not $nodeReady -or -not $npm) { throw "Paperclip requires Node.js 24+ and npm. Install Node.js 24 LTS, open a new PowerShell window, then rerun." }
  Write-Host "Starting Paperclip's local onboarding. Keep its default loopback-only local mode."
  & $npm exec --yes --package=paperclipai -- paperclipai onboard --yes
  if ($LASTEXITCODE -ne 0) { throw "Paperclip onboarding failed with exit code $LASTEXITCODE." }
}
if (-not $ollama) { $ollama = Get-CommandPath "ollama" }
if (-not $ollama -and $InstallOllama) { throw "Ollama was installed but is not on PATH yet. Close PowerShell, reopen it, then rerun this script." }
$ollamaApi = $false
if ($ollama) {
  try {
    $null = Invoke-RestMethod -Uri "http://127.0.0.1:11434/api/tags" -TimeoutSec 3
    $ollamaApi = $true
  } catch {
    Write-Host "Starting the local Ollama service..."
    Start-Process -FilePath $ollama -ArgumentList "serve" -WindowStyle Hidden
    Start-Sleep -Seconds 3
    try {
      $null = Invoke-RestMethod -Uri "http://127.0.0.1:11434/api/tags" -TimeoutSec 5
      $ollamaApi = $true
    } catch { Write-Host "Ollama is installed but its local API is not ready. Start Ollama from the Start menu and rerun." }
  }
}
Write-Check "Ollama local API" $ollamaApi "http://127.0.0.1:11434 (loopback only)"
if ($PullModel) {
  if (-not $ollamaApi) { throw "Ollama must be running before downloading a model." }
  if (-not $Model) { $Model = if ($ramGB -ge 20) { "qwen3:8b" } else { "qwen3:4b" } }
  Write-Host "Downloading local model $Model. This can use several GB of disk space."
  & $ollama pull $Model
  if ($LASTEXITCODE -ne 0) { throw "Model download failed with exit code $LASTEXITCODE." }
}
$modelList = @()
if ($ollamaApi) {
  $tags = Invoke-RestMethod -Uri "http://127.0.0.1:11434/api/tags" -TimeoutSec 5
  $modelList = @($tags.models | ForEach-Object { $_.name })
}
$modelReady = $modelList.Count -gt 0
Write-Check "Local model available" $modelReady $(if ($modelReady) { $modelList -join ", " } else { "No model downloaded. Rerun with -PullModel after checking available RAM and disk." })
if (-not $opencode) { $opencode = Get-CommandPath "opencode" }
$opencodeReady = [bool]$opencode
if ($opencodeReady) { $opencodeVersion = (& $opencode --version 2>&1 | Select-Object -First 1) }
Write-Check "OpenCode CLI" $opencodeReady $(if ($opencodeReady) { "$opencodeVersion" } else { "Not installed. Rerun with -InstallOpenCode after Node.js/npm are available." })
$paperclipReady = $false
try {
  $response = Invoke-WebRequest -Uri "http://127.0.0.1:3100" -TimeoutSec 2 -UseBasicParsing
  $paperclipReady = $response.StatusCode -ge 200 -and $response.StatusCode -lt 500
} catch { $paperclipReady = $false }
Write-Check "Paperclip control plane" $paperclipReady "Expected local UI: http://127.0.0.1:3100"
Write-Host ""
Write-Host "Next actions:"
Write-Host "1. If required, install Node.js 24 LTS and reopen PowerShell."
Write-Host "2. Run this script with -InstallOllama -InstallOpenCode -InstallPaperclip -PullModel."
Write-Host "3. Open Paperclip at http://127.0.0.1:3100 and create the Avenize company."
Write-Host "4. Add an OpenCode local agent. Select opencode_local and an ollama/<model> listed by 'opencode models'."
Write-Host "5. Set dangerouslySkipPermissions=false. Keep the workspace isolated and do not add production secrets."
Write-Host "6. Give agents only development tasks; require human approval for deploys, migrations, merges, billing, payments and production data."
if (-not ($ollamaApi -and $modelReady -and $opencodeReady -and $paperclipReady)) {
  Write-Host ""
  Write-Host "SETUP STATUS: NOT READY — resolve the BLOCKED checks above." -ForegroundColor Yellow
  exit 2
}
Write-Host ""
Write-Host "SETUP STATUS: LOCAL COMPONENTS DETECTED. Complete the Paperclip agent smoke test before calling agents operational." -ForegroundColor Green
