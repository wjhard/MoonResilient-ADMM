#requires -Version 7.0
[CmdletBinding()]
param(
 [Parameter(Mandatory)][ValidateSet('run','serve')][string]$Role,
 [Parameter(Mandatory)][ipaddress]$LocalAddress,
 [Parameter(Mandatory)][ipaddress]$PeerAddress,
 [Parameter(Mandatory)][ValidatePattern('^[a-zA-Z0-9_-]{6,48}$')][string]$Experiment,
 [switch]$CheckOnly
)
$ErrorActionPreference = 'Stop'
$Role=$Role.ToLowerInvariant()
foreach ($ip in @($LocalAddress,$PeerAddress)) {
  if ($ip.AddressFamily -ne 'InterNetwork' -or $ip.IPAddressToString -notmatch '^(10\.|172\.(1[6-9]|2[0-9]|3[01])\.|192\.168\.)') {
    throw 'Use two private IPv4 addresses on the authorized test network.'
  }
}
if ($PeerAddress.Equals($LocalAddress)) { throw 'Choose two different hosts.' }
function Confirm-WirelessPeerRoute {
  $addr=Get-NetIPAddress -IPAddress $LocalAddress.IPAddressToString -AddressFamily IPv4
  if (@($addr).Count -ne 1 -or $addr.AddressState -ne 'Preferred') {throw 'Expected a usable local address.'}
  if (Get-NetIPAddress -IPAddress $PeerAddress.IPAddressToString -ErrorAction SilentlyContinue) { throw 'Peer is local.' }
  $wifi=Get-NetAdapter -InterfaceIndex $addr.InterfaceIndex
  if ($wifi.Status -ne 'Up' -or $wifi.NdisPhysicalMedium -notin @(1,9)) {throw 'Wi-Fi adapter required.'}
  $route=@(Find-NetRoute -RemoteIPAddress $PeerAddress.IPAddressToString)
  if (!$route.Count -or @($route | Where-Object {$_.InterfaceIndex -ne $wifi.ifIndex}).Count) {
    throw 'The peer route does not use this Wi-Fi adapter.'
  }
}
Confirm-WirelessPeerRoute
if ($CheckOnly) { Write-Output 'Wi-Fi route verified locally. No UDP packets sent.'; return }
$target=Join-Path $PWD.Path "$Experiment-$Role.json"
if (Test-Path -LiteralPath $target) {throw 'Choose a new experiment ID to retain earlier results.'}
$answer=& node (Join-Path $PSScriptRoot 'field.mjs') $Role $LocalAddress.IPAddressToString $PeerAddress.IPAddressToString $Experiment
if ($LASTEXITCODE -ne 0) {throw 'UDP experiment incomplete. Keep the terminal diagnostic.'}
Confirm-WirelessPeerRoute
$result=$answer | ConvertFrom-Json
$result | Add-Member -NotePropertyName wifiRouteCheckedBeforeAndAfter -NotePropertyValue $true
$result | ConvertTo-Json | Out-File -LiteralPath $target -Encoding utf8NoBOM -NoClobber
Write-Output "Recorded $Experiment-$Role.json"
