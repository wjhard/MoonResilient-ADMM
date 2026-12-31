#requires -Version 7.0
[CmdletBinding()]
param(
  [string]$InterfaceAlias = 'WLAN',
  [ValidateRange(10,1200)][int]$Count = 600,
  [ValidateRange(100,2000)][int]$IntervalMs = 150,
  [string]$Output = 'wlan-trace.csv'
)
$ErrorActionPreference = 'Stop'
$nic = Get-NetAdapter -Name $InterfaceAlias
if (@($nic).Count -ne 1 -or $nic.Status -ne 'Up' -or $nic.NdisPhysicalMedium -notin @(1,9)) {
  throw 'Select one connected Wi-Fi adapter.'
}
$gateway = @((Get-NetIPConfiguration -InterfaceIndex $nic.ifIndex).IPv4DefaultGateway.NextHop)
if ($gateway.Count -ne 1 -or $gateway[0] -notmatch '^(10\.|172\.(1[6-9]|2[0-9]|3[01])\.|192\.168\.)') {
  throw 'Expected a single private gateway on Wi-Fi.'
}
function Confirm-WifiRoute {
  $route = @(Find-NetRoute -RemoteIPAddress $gateway[0])
  if ($route.Count -lt 1 -or @($route | Where-Object { $_.InterfaceIndex -ne $nic.ifIndex }).Count -gt 0) {
    throw 'Route moved away from Wi-Fi. Discard this incomplete trace.'
  }
}
Confirm-WifiRoute
$dest = [System.Net.IPAddress]::Parse($gateway[0])
$file = [IO.Path]::GetFullPath($Output, $PWD.Path)
$stream = [IO.File]::Open($file,[IO.FileMode]::CreateNew,[IO.FileAccess]::Write)
$writer = [IO.StreamWriter]::new($stream,[Text.UTF8Encoding]::new($false))
$writer.AutoFlush = $true
$ping = [Net.NetworkInformation.Ping]::new()
$elapsed = [Diagnostics.Stopwatch]::StartNew()
$received = 0
try {
  $writer.WriteLine('index,elapsed_ms,payload_bytes,status,rtt_ms')
  for ($i=1; $i -le $Count; $i++) {
    if ($i % 50 -eq 0) { Confirm-WifiRoute }
    $size = if ($i % 2 -eq 1) { 64 } else { 1200 }
    $when = $elapsed.ElapsedMilliseconds
    $response = $ping.Send($dest, 1000, [byte[]]::new($size))
    $status = $response.Status.ToString()
    $rtt = ''
    if ($status -eq 'Success') {
      if (!$response.Address.Equals($dest) -or $response.Buffer.Length -ne $size) { throw 'Echo mismatch' }
      $received++
      $rtt = $response.RoundtripTime
    }
    $writer.WriteLine("$i,$when,$size,$status,$rtt")
    if ($i -lt $Count) { Start-Sleep -Milliseconds $IntervalMs }
  }
  Confirm-WifiRoute
  Write-Output "Wi-Fi gateway ICMP echo, $received of $Count replies. No network identifiers recorded."
} finally {
  $ping.Dispose()
  $writer.Dispose()
}