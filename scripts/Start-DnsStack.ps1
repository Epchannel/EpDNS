[CmdletBinding()]
param(
  [string]$InstallRoot = ""
)

$ErrorActionPreference = "Stop"

if (-not $InstallRoot) {
  $InstallRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
}

function Read-PathFile {
  param([string]$Path)
  if (Test-Path -LiteralPath $Path) {
    return (Get-Content -Raw -LiteralPath $Path).Trim()
  }
  return $null
}

function Start-TrackedProcess {
  param(
    [string]$Name,
    [string]$FilePath,
    [string[]]$ArgumentList,
    [string]$WorkingDirectory,
    [string]$PidPath,
    [string]$LogPath
  )

  if (Test-Path -LiteralPath $PidPath) {
    $existingPid = (Get-Content -Raw -LiteralPath $PidPath).Trim()
    if ($existingPid -and (Get-Process -Id ([int]$existingPid) -ErrorAction SilentlyContinue)) {
      Write-Host "$Name is already running with PID $existingPid"
      return
    }
  }

  $process = Start-Process `
    -FilePath $FilePath `
    -ArgumentList $ArgumentList `
    -WorkingDirectory $WorkingDirectory `
    -RedirectStandardOutput $LogPath `
    -RedirectStandardError ($LogPath -replace "\.log$", ".err.log") `
    -WindowStyle Hidden `
    -PassThru

  Set-Content -LiteralPath $PidPath -Value $process.Id -Encoding ASCII
  Write-Host "Started $Name with PID $($process.Id)"
}

$runtimeRoot = Join-Path $InstallRoot "runtime"
$adguardRoot = Join-Path $runtimeRoot "adguardhome"
$unboundRoot = Join-Path $runtimeRoot "unbound"
$logRoot = Join-Path $runtimeRoot "logs"
$pidRoot = Join-Path $runtimeRoot "pids"

foreach ($path in @($logRoot, $pidRoot)) {
  if (-not (Test-Path -LiteralPath $path)) {
    New-Item -ItemType Directory -Path $path | Out-Null
  }
}

$unboundExe = Read-PathFile -Path (Join-Path $unboundRoot "unbound.exe.path")
if (-not $unboundExe -or -not (Test-Path -LiteralPath $unboundExe)) {
  throw "Unbound executable was not found. Run scripts/Install-DnsStack.ps1 -UnboundExePath <path-to-unbound.exe>."
}

$adguardExe = Join-Path $adguardRoot "AdGuardHome.exe"
if (-not (Test-Path -LiteralPath $adguardExe)) {
  throw "AdGuardHome.exe was not found. Run scripts/Install-DnsStack.ps1."
}

Start-TrackedProcess `
  -Name "Unbound" `
  -FilePath $unboundExe `
  -ArgumentList @("-c", (Join-Path $unboundRoot "unbound.conf")) `
  -WorkingDirectory $InstallRoot `
  -PidPath (Join-Path $pidRoot "unbound.pid") `
  -LogPath (Join-Path $logRoot "unbound.log")

Start-Sleep -Seconds 2

Start-TrackedProcess `
  -Name "AdGuard Home" `
  -FilePath $adguardExe `
  -ArgumentList @("-c", (Join-Path $adguardRoot "conf\AdGuardHome.yaml"), "-w", (Join-Path $adguardRoot "work")) `
  -WorkingDirectory $adguardRoot `
  -PidPath (Join-Path $pidRoot "adguardhome.pid") `
  -LogPath (Join-Path $logRoot "adguardhome.log")

Write-Host "DNS stack started. UI: http://127.0.0.1:3000"
