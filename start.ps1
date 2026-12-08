# Project Parlay — one-command setup and launch (Windows PowerShell).
#
#   .\start.ps1            set up on first run, then start the app
#   .\start.ps1 -Reseed    wipe and reload the sample slate before starting
#   .\start.ps1 -Offline   seed with built-in mock stats (no internet needed)
#
# Or just double-click "Start Parlay (Windows).cmd".
param([switch]$Reseed, [switch]$Offline)
$ErrorActionPreference = 'Stop'
Set-Location $PSScriptRoot
$SeedMarker = Join-Path $PSScriptRoot '.parlay-seeded'

function Say($msg)  { Write-Host "`n==> $msg" -ForegroundColor Cyan }
function Fail($msg) { Write-Host "`nERROR: $msg" -ForegroundColor Red; Read-Host 'Press Enter to close'; exit 1 }
function Run($cmd)  { & cmd.exe /c $cmd; if ($LASTEXITCODE -ne 0) { Fail "Step failed: $cmd" } }

# 1. Node 20+
Say 'Checking Node.js'
if (-not (Get-Command node -ErrorAction SilentlyContinue)) { Fail 'Node.js is not installed. Install the LTS version from https://nodejs.org, then run this again.' }
$major = [int](node -p 'process.versions.node.split(".")[0]')
if ($major -lt 20) { Fail "Node.js 20 or newer is required (you have $(node -v)). Update from https://nodejs.org." }
Write-Host "Node $(node -v)"

# 2. Config
if (-not (Test-Path 'server\.env')) { Say 'Creating server\.env from the example'; Copy-Item 'server\.env.example' 'server\.env' }
$line = Get-Content 'server\.env' | Where-Object { $_ -match '^DATABASE_URL=' } | Select-Object -Last 1
$env:DATABASE_URL = if ($line) { $line.Substring(13) } else { 'postgres://parlay:parlay@localhost:5432/parlay' }

# 3. Dependencies
Say 'Installing dependencies (first run takes a minute or two)'
Run 'npm install --no-fund --no-audit --loglevel=error'

# 4. Database
function Test-Db {
  Push-Location server
  $js = "import pg from 'pg'; const c = new pg.Client({ connectionString: process.env.DATABASE_URL, connectionTimeoutMillis: 3000 }); c.connect().then(() => c.end()).then(() => process.exit(0)).catch(() => process.exit(1));"
  node --input-type=module -e $js 2>$null | Out-Null
  $ok = ($LASTEXITCODE -eq 0)
  Pop-Location
  return $ok
}

Say 'Checking the database'
if (Test-Db) { Write-Host 'Postgres is reachable.' }
else {
  $dockerOk = $false
  if (Get-Command docker -ErrorAction SilentlyContinue) { docker info 2>$null | Out-Null; $dockerOk = ($LASTEXITCODE -eq 0) }
  if (-not $dockerOk) {
    Fail "Can't reach Postgres at $env:DATABASE_URL, and Docker isn't running.`nEither install and open Docker Desktop (https://www.docker.com/products/docker-desktop) and run this again,`nor point DATABASE_URL in server\.env at a Postgres you already have."
  }
  Write-Host 'No database found - starting one in Docker.'
  Run 'docker compose up -d db'
  $up = $false
  for ($i = 0; $i -lt 60; $i++) { if (Test-Db) { $up = $true; break }; Start-Sleep 1 }
  if (-not $up) { Fail "Postgres in Docker didn't come up. Check 'docker compose logs db'." }
  Write-Host 'Postgres is up.'
}

# 5. Build, migrate, seed
Say 'Building shared package'
Run 'npm run build --workspace packages/shared --silent'
Say 'Applying database schema'
Run 'npm run db:migrate --silent'

if ($Reseed -or -not (Test-Path $SeedMarker)) {
  Say 'Loading the sample NFL slate'
  if ($Offline) { $env:STATS_SOURCE = 'mock'; Run 'npm run seed --silent' }
  else {
    & cmd.exe /c 'npm run seed --silent'
    if ($LASTEXITCODE -ne 0) {
      Write-Host 'Could not load real nflverse stats (no internet?). Falling back to built-in mock stats.'
      $env:STATS_SOURCE = 'mock'; Run 'npm run seed --silent'
    }
  }
  Remove-Item Env:STATS_SOURCE -ErrorAction SilentlyContinue
  Get-Date | Out-File $SeedMarker
} else { Write-Host 'Already seeded - skipping (use -Reseed to reload).' }

# 6. Run
Say 'Starting Project Parlay'
foreach ($port in 4000, 5173) {
  if (Get-NetTCPConnection -LocalPort $port -State Listen -ErrorAction SilentlyContinue) {
    Fail "Port $port is already in use - is Project Parlay already running in another window? Close it and try again."
  }
}

# The API runs in its own window (close it to stop the server); the web app runs here.
$api = Start-Process cmd.exe -ArgumentList '/k', 'title Parlay API && npm run dev:server' -PassThru
$web = Start-Process cmd.exe -ArgumentList '/c', 'npm run dev:web -- --strictPort' -NoNewWindow -PassThru

$url = 'http://localhost:5173'
for ($i = 0; $i -lt 60; $i++) {
  try { Invoke-WebRequest "$url" -UseBasicParsing -TimeoutSec 2 | Out-Null; Invoke-WebRequest 'http://localhost:4000/api/health' -UseBasicParsing -TimeoutSec 2 | Out-Null; break } catch { Start-Sleep 1 }
}
Write-Host "`n  Project Parlay is running:  $url" -ForegroundColor Green
Write-Host '  Close this window (and the "Parlay API" window) to stop.' 
Start-Process $url
try { Wait-Process -Id $web.Id } finally {
  & taskkill /T /F /PID $api.Id 2>$null | Out-Null
  & taskkill /T /F /PID $web.Id 2>$null | Out-Null
}
