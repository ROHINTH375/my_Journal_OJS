param(
  [string]$OjsBranch = "stable-3_3_0"
)

$ErrorActionPreference = "Stop"
Set-Location $PSScriptRoot

if (-not (Test-Path ".env")) {
  Copy-Item ".env.example" ".env"
  Write-Host "Created .env from .env.example — review DB_PASS before production use."
}

$configPath = Join-Path $PSScriptRoot "volumes\config\pkp.config.inc.php"
if (Test-Path $configPath -PathType Container) {
  throw "$configPath is a directory (left over from an earlier docker mount). Remove it before continuing."
}

if (-not (Test-Path $configPath)) {
  Write-Host "Downloading config.TEMPLATE.inc.php ($OjsBranch)..."
  New-Item -ItemType Directory -Force -Path (Split-Path $configPath) | Out-Null
  Invoke-WebRequest -Uri "https://raw.githubusercontent.com/pkp/ojs/$OjsBranch/config.TEMPLATE.inc.php" -OutFile $configPath
}

Write-Host "Starting OJS containers..."
docker-compose up -d
Write-Host "OJS is starting at http://localhost:8080"
