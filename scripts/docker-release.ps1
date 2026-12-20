# Publish one explicit version of the locally built demo after docker login ghcr.io.
param([Parameter(Mandatory)][ValidatePattern('^[a-z0-9][a-z0-9._-]{0,62}$')][string]$Tag)
$ErrorActionPreference = 'Stop'
Set-Location -LiteralPath (Split-Path -Parent $PSScriptRoot)
$env:IMAGE_TAG = $Tag
$image = docker compose config --images app | Where-Object { $_ -match '^ghcr\.io/[^/]+/branchline-app:' } | Select-Object -First 1
if ($LASTEXITCODE -or -not $image -or $image -like 'ghcr.io/local/*') {
    throw 'Set GHCR_OWNER in .env to your lowercase GitHub owner.'
}
docker compose build app
if ($LASTEXITCODE) { throw 'Build failed.' }
docker compose push app
if ($LASTEXITCODE) { throw 'Push failed. Check your GHCR login.' }
$latest = $image -replace ':[^:]+$', ':latest'
if ($image -ne $latest) {
    docker tag $image $latest
    if ($LASTEXITCODE) { throw 'Tag failed.' }
    docker push $latest
    if ($LASTEXITCODE) { throw 'Push of latest failed.' }
}
Write-Host "Published $image and $latest"
