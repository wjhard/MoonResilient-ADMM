$ErrorActionPreference = "Stop"
$env:Path="$HOME\.moon\bin;$env:Path"
Set-Location "$PSScriptRoot/../dashboard"
if (!(Test-Path node_modules/.bin/vite.cmd)) {
  npm.cmd ci
  if ($LASTEXITCODE) {throw "npm ci failed"}
}
npm.cmd run dev -- --open

