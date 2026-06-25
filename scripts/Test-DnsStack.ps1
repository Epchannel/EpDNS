[CmdletBinding()]
param(
  [string]$Domain = "example.com",
  [string]$InstallRoot = ""
)

$ErrorActionPreference = "Stop"

if (-not $InstallRoot) {
  $InstallRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
}

function Test-TcpPort {
  param([int]$Port)
  $client = [System.Net.Sockets.TcpClient]::new()
  try {
    $async = $client.BeginConnect("127.0.0.1", $Port, $null, $null)
    if (-not $async.AsyncWaitHandle.WaitOne(1500)) {
      return $false
    }
    $client.EndConnect($async)
    return $true
  } catch {
    return $false
  } finally {
    $client.Close()
  }
}

Write-Host "Checking TCP listeners..."
Write-Host ("AdGuard Home UI :3000 = {0}" -f (Test-TcpPort -Port 3000))
Write-Host ("AdGuard DNS :53 = {0}" -f (Test-TcpPort -Port 53))
Write-Host ("Unbound :5335 = {0}" -f (Test-TcpPort -Port 5335))

Write-Host ""
Write-Host "Testing Unbound directly..."
& nslookup -port=5335 $Domain 127.0.0.1

Write-Host ""
Write-Host "Testing AdGuard Home..."
& nslookup $Domain 127.0.0.1

Write-Host ""
Write-Host "Recent logs:"
$logRoot = Join-Path $InstallRoot "runtime\logs"
foreach ($log in @("unbound.err.log", "adguardhome.err.log")) {
  $path = Join-Path $logRoot $log
  if (Test-Path -LiteralPath $path) {
    Write-Host "== $log =="
    Get-Content -LiteralPath $path -Tail 20
  }
}
