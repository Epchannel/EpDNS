[CmdletBinding()]
param(
  [string]$InstallRoot = "",
  [string]$AdGuardHomeZipUrl = "https://github.com/AdguardTeam/AdGuardHome/releases/latest/download/AdGuardHome_windows_amd64.zip",
  [string]$UnboundExePath = "",
  [switch]$OverwriteConfig,
  [switch]$SkipDownloads
)

$ErrorActionPreference = "Stop"

if (-not $InstallRoot) {
  $InstallRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
}

function New-Directory {
  param([string]$Path)
  if (-not (Test-Path -LiteralPath $Path)) {
    New-Item -ItemType Directory -Path $Path | Out-Null
  }
}

function Copy-IfMissing {
  param(
    [string]$Source,
    [string]$Destination,
    [switch]$Force
  )
  if ($Force -or -not (Test-Path -LiteralPath $Destination)) {
    Copy-Item -LiteralPath $Source -Destination $Destination
  }
}

function Find-UnboundExe {
  param([string]$ExplicitPath)

  $candidates = @()
  if ($ExplicitPath) { $candidates += $ExplicitPath }

  $cmd = Get-Command unbound.exe -ErrorAction SilentlyContinue
  if ($cmd) { $candidates += $cmd.Source }

  $programFiles = @($env:ProgramFiles, ${env:ProgramFiles(x86)}) | Where-Object { $_ }
  foreach ($root in $programFiles) {
    $candidates += (Join-Path $root "Unbound\unbound.exe")
    $candidates += (Join-Path $root "NLnet Labs\Unbound\unbound.exe")
  }

  foreach ($candidate in $candidates | Select-Object -Unique) {
    if ($candidate -and (Test-Path -LiteralPath $candidate)) {
      return (Resolve-Path -LiteralPath $candidate).Path
    }
  }

  return $null
}

$runtimeRoot = Join-Path $InstallRoot "runtime"
$downloadRoot = Join-Path $runtimeRoot "downloads"
$adguardRoot = Join-Path $runtimeRoot "adguardhome"
$adguardConf = Join-Path $adguardRoot "conf"
$adguardWork = Join-Path $adguardRoot "work"
$unboundRoot = Join-Path $runtimeRoot "unbound"
$logRoot = Join-Path $runtimeRoot "logs"
$pidRoot = Join-Path $runtimeRoot "pids"

@($runtimeRoot, $downloadRoot, $adguardRoot, $adguardConf, $adguardWork, $unboundRoot, $logRoot, $pidRoot) | ForEach-Object {
  New-Directory $_
}

$sourceAdGuardConfig = Join-Path $InstallRoot "config\adguardhome\AdGuardHome.yaml"
$targetAdGuardConfig = Join-Path $adguardConf "AdGuardHome.yaml"
Copy-IfMissing -Source $sourceAdGuardConfig -Destination $targetAdGuardConfig -Force:$OverwriteConfig
Copy-IfMissing -Source (Join-Path $InstallRoot "config\adguardhome\user-rules.txt") -Destination (Join-Path $adguardConf "user-rules.txt") -Force:$OverwriteConfig

$rootHints = Join-Path $unboundRoot "root.hints"
$rootKey = Join-Path $unboundRoot "root.key"
Copy-IfMissing -Source (Join-Path $InstallRoot "config\unbound\root.hints") -Destination $rootHints -Force:$OverwriteConfig
Copy-IfMissing -Source (Join-Path $InstallRoot "config\unbound\root.key") -Destination $rootKey -Force:$OverwriteConfig

$unboundConfigTemplate = Get-Content -Raw -LiteralPath (Join-Path $InstallRoot "config\unbound\unbound.conf")
$unboundConfig = $unboundConfigTemplate.
  Replace('root-hints: "runtime/unbound/root.hints"', ('root-hints: "{0}"' -f ($rootHints -replace "\\", "/"))).
  Replace('auto-trust-anchor-file: "runtime/unbound/root.key"', ('auto-trust-anchor-file: "{0}"' -f ($rootKey -replace "\\", "/")))
$unboundConfigPath = Join-Path $unboundRoot "unbound.conf"
Set-Content -LiteralPath $unboundConfigPath -Value $unboundConfig -Encoding ASCII

if (-not $SkipDownloads) {
  $adguardExe = Join-Path $adguardRoot "AdGuardHome.exe"
  if (-not (Test-Path -LiteralPath $adguardExe)) {
    $zipPath = Join-Path $downloadRoot "AdGuardHome_windows_amd64.zip"
    Write-Host "Downloading AdGuard Home..."
    Invoke-WebRequest -Uri $AdGuardHomeZipUrl -OutFile $zipPath

    $extractRoot = Join-Path $downloadRoot "adguardhome-extract"
    if (Test-Path -LiteralPath $extractRoot) {
      Remove-Item -LiteralPath $extractRoot -Recurse -Force
    }
    Expand-Archive -LiteralPath $zipPath -DestinationPath $extractRoot -Force

    $downloadedExe = Get-ChildItem -LiteralPath $extractRoot -Recurse -Filter "AdGuardHome.exe" | Select-Object -First 1
    if (-not $downloadedExe) {
      throw "AdGuardHome.exe was not found in downloaded archive."
    }
    Copy-Item -LiteralPath $downloadedExe.FullName -Destination $adguardExe -Force
  }

  if ((Get-Content -Raw -LiteralPath $rootHints).TrimStart().StartsWith("; Placeholder")) {
    try {
      Write-Host "Downloading root hints..."
      Invoke-WebRequest -Uri "https://www.internic.net/domain/named.cache" -OutFile $rootHints
    } catch {
      Write-Warning "Could not download root hints. Unbound may fail until runtime/unbound/root.hints is replaced."
    }
  }
}

$unboundExe = Find-UnboundExe -ExplicitPath $UnboundExePath
if ($unboundExe) {
  Set-Content -LiteralPath (Join-Path $unboundRoot "unbound.exe.path") -Value $unboundExe -Encoding ASCII

  $anchorExe = Join-Path (Split-Path -Parent $unboundExe) "unbound-anchor.exe"
  if ((Test-Path -LiteralPath $anchorExe) -and -not $SkipDownloads) {
    try {
      & $anchorExe -a $rootKey | Out-Null
    } catch {
      Write-Warning "unbound-anchor failed. Existing root.key was left in place."
    }
  }
} else {
  Write-Warning "Unbound was not found. Install Unbound for Windows, then rerun with -UnboundExePath."
}

Write-Host "Prepared native DNS stack in $runtimeRoot"
Write-Host "AdGuard Home config: $targetAdGuardConfig"
Write-Host "Unbound config: $unboundConfigPath"
