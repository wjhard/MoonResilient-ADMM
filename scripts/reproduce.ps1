$ErrorActionPreference = "Stop"
$env:Path="$HOME\.moon\bin;$env:Path"
Set-Location "$PSScriptRoot/.."
py -3.12 -s -c "import matplotlib, numpy, scipy"
if ($LASTEXITCODE) {throw "Install scripts/requirements.txt in the Python 3.12 environment first"}
node scripts/run.mjs
if ($LASTEXITCODE) {throw "trials failed"}
py -3.12 -s scripts/figures.py
if ($LASTEXITCODE) {throw "analysis failed"}

py -3.12 -s scripts/architecture.py
if ($LASTEXITCODE) {throw "architecture rendering failed"}
