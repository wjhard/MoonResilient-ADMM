$ErrorActionPreference = "Stop"
$env:Path="$HOME\.moon\bin;$env:Path"
Set-Location "$PSScriptRoot/.."
node scripts/check.mjs
if ($LASTEXITCODE) {throw "library checks failed"}
Set-Location dashboard
if (!(Test-Path node_modules/.bin/vite.cmd)) {
  npm.cmd ci
  if ($LASTEXITCODE) {throw "npm ci failed"}
}
npm.cmd test
if ($LASTEXITCODE) {throw "UI tests failed"}
npm.cmd run offline
if ($LASTEXITCODE) {throw "UI build failed"}

