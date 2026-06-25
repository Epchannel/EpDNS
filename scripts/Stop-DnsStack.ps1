[CmdletBinding()]
param(
  [string]$InstallRoot = ""
)

$ErrorActionPreference = "Stop"

if (-not $InstallRoot) {
  $InstallRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
}

$pidRoot = Join-Path $InstallRoot "runtime\pids"

foreach ($name in @("adguardhome", "unbound")) {
  $pidPath = Join-Path $pidRoot "$name.pid"
  if (-not (Test-Path -LiteralPath $pidPath)) {
    continue
  }

  $pidText = (Get-Content -Raw -LiteralPath $pidPath).Trim()
  if ($pidText) {
    $process = Get-Process -Id ([int]$pidText) -ErrorAction SilentlyContinue
    if ($process) {
      Stop-Process -Id $process.Id -Force
      Write-Host "Stopped $name with PID $pidText"
    }
  }

  Remove-Item -LiteralPath $pidPath -Force
}
