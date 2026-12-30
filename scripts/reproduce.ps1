$ErrorActionPreference = "Stop"
$env:Path="$HOME\.moon\bin;$env:Path"
Set-Location "$PSScriptRoot/.."
node scripts/paired.mjs --check
if ($LASTEXITCODE) {throw "Paired simulation failed"}
node scripts/resilience.mjs
if ($LASTEXITCODE) {throw "Resilience comparisons failed"}
node scripts/udp.mjs
if ($LASTEXITCODE) {throw "UDP check failed"}
node scripts/loopback.mjs
if ($LASTEXITCODE) {throw "TCP cross-check failed"}
