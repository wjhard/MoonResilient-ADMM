$ErrorActionPreference = "Stop"
$env:Path="$HOME\.moon\bin;$env:Path"
Set-Location "$PSScriptRoot/.."
node scripts/paired.mjs
if ($LASTEXITCODE) {throw "Paired simulation failed"}
node scripts/loopback.mjs
if ($LASTEXITCODE) {throw "TCP cross-check failed"}
