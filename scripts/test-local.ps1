# Run in the project folder with the local demo stack running.
$ErrorActionPreference = 'Stop'
Set-Location -LiteralPath (Split-Path -Parent $PSScriptRoot)
$portLine = Get-Content -LiteralPath .env | Where-Object { $_ -match '^APP_PORT=\d+$' }
if (-not $portLine) { throw 'Set APP_PORT in .env.' }
$env:TEST_URL = 'http://127.0.0.1:' + $portLine.Split('=')[1]
docker compose config --quiet
if ($LASTEXITCODE) { throw 'Compose configuration failed.' }
Get-Content -Raw -LiteralPath tests/merge.sql | docker compose exec -T db sh -c 'SQLCMDPASSWORD="$MSSQL_SA_PASSWORD" /opt/mssql-tools18/bin/sqlcmd -S localhost -U sa -C -b'
if ($LASTEXITCODE) { throw 'SQL regression checks failed.' }
npm.cmd test
if ($LASTEXITCODE) { throw 'API checks failed.' }
node tests/browser.cjs
if ($LASTEXITCODE) { throw 'Browser checks failed.' }
