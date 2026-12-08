#!/usr/bin/env bash
# Project Parlay — one-command setup and launch (macOS / Linux).
#
#   ./start.sh            set up on first run, then start the app
#   ./start.sh --reseed   wipe and reload the sample slate before starting
#   ./start.sh --offline  seed with built-in mock stats (no internet needed)
#
# Safe to run every time: install, migrate and build are all idempotent, and
# the seed only runs on the first launch unless you pass --reseed.
set -euo pipefail

cd "$(dirname "$0")"
ROOT="$(pwd)"
SEED_MARKER="$ROOT/.parlay-seeded"
RESEED=false
OFFLINE=false
for arg in "$@"; do
  case "$arg" in
    --reseed) RESEED=true ;;
    --offline) OFFLINE=true ;;
    -h|--help) sed -n 2,10p "$0"; exit 0 ;;
    *) echo "Unknown option: $arg (try --help)"; exit 1 ;;
  esac
done

say()  { printf '\n\033[1;36m==> %s\033[0m\n' "$*"; }
fail() { printf '\n\033[1;31mERROR:\033[0m %s\n' "$*" >&2; exit 1; }

# 1. Node 20+ --------------------------------------------------------------
say "Checking Node.js"
command -v node >/dev/null 2>&1 || fail "Node.js is not installed. Install the LTS version from https://nodejs.org, then run this again."
NODE_MAJOR="$(node -p 'process.versions.node.split(".")[0]')"
[ "$NODE_MAJOR" -ge 20 ] || fail "Node.js 20 or newer is required (you have $(node -v)). Update from https://nodejs.org."
echo "Node $(node -v)"

# 2. Config ----------------------------------------------------------------
if [ ! -f server/.env ]; then
  say "Creating server/.env from the example"
  cp server/.env.example server/.env
fi
DATABASE_URL="$(grep -E '^DATABASE_URL=' server/.env | tail -1 | cut -d= -f2-)"
DATABASE_URL="${DATABASE_URL:-postgres://parlay:parlay@localhost:5432/parlay}"
export DATABASE_URL

# 3. Dependencies ----------------------------------------------------------
say "Installing dependencies (first run takes a minute or two)"
npm install --no-fund --no-audit --loglevel=error

# 4. Database --------------------------------------------------------------
db_ready() {
  (cd server && node --input-type=module -e "
    import pg from 'pg';
    const c = new pg.Client({ connectionString: process.env.DATABASE_URL, connectionTimeoutMillis: 3000 });
    c.connect().then(() => c.end()).then(() => process.exit(0)).catch(() => process.exit(1));
  ") >/dev/null 2>&1
}

say "Checking the database"
if db_ready; then
  echo "Postgres is reachable."
else
  if command -v docker >/dev/null 2>&1 && docker info >/dev/null 2>&1; then
    echo "No database found — starting one in Docker."
    docker compose up -d db
    for _ in $(seq 1 60); do db_ready && break; sleep 1; done
    db_ready || fail "Postgres in Docker didn't come up. Check 'docker compose logs db'."
    echo "Postgres is up."
  else
    fail "Can't reach Postgres at $DATABASE_URL, and Docker isn't running.
Either:
  - install and open Docker Desktop (https://www.docker.com/products/docker-desktop), then run this again, or
  - point DATABASE_URL in server/.env at a Postgres you already have."
  fi
fi

# 5. Build shared math package, apply schema, seed -------------------------
say "Building shared package"
npm run build --workspace packages/shared --silent

say "Applying database schema"
npm run db:migrate --silent

if $RESEED || [ ! -f "$SEED_MARKER" ]; then
  say "Loading the sample NFL slate"
  if $OFFLINE; then
    STATS_SOURCE=mock npm run seed --silent
  elif ! npm run seed --silent; then
    echo "Couldn't load real nflverse stats (no internet?). Falling back to built-in mock stats."
    STATS_SOURCE=mock npm run seed --silent
  fi
  date > "$SEED_MARKER"
else
  echo "Already seeded — skipping (use --reseed to reload)."
fi

# 6. Run -------------------------------------------------------------------
say "Starting Project Parlay"
port_busy() { (exec 3<>"/dev/tcp/127.0.0.1/$1") 2>/dev/null; }
for port in 4000 5173; do
  port_busy "$port" && fail "Port $port is already in use — is Project Parlay already running in another window? Close it and try again."
done

# Each app runs in its own process group so shutdown can stop npm *and* the
# node processes it spawns, not just the npm wrapper.
set -m
PIDS=()
cleanup() {
  trap - EXIT INT TERM
  echo; echo "Shutting down..."
  for pid in "${PIDS[@]}"; do kill -TERM -- "-$pid" 2>/dev/null || true; done
  wait 2>/dev/null || true
  exit 0
}
trap cleanup EXIT INT TERM

npm run dev:server --silent & PIDS+=($!)
npm run dev:web --silent -- --strictPort & PIDS+=($!)

URL="http://localhost:5173"
for _ in $(seq 1 60); do
  curl -fs "$URL" >/dev/null 2>&1 && curl -fs "http://localhost:4000/api/health" >/dev/null 2>&1 && break
  sleep 1
done

printf '\n\033[1;32m  Project Parlay is running:  %s\033[0m\n  Press Ctrl+C to stop.\n\n' "$URL"
if [ -z "${PARLAY_NO_BROWSER:-}" ]; then
  if command -v open >/dev/null 2>&1; then open "$URL"
  elif command -v xdg-open >/dev/null 2>&1; then xdg-open "$URL" >/dev/null 2>&1 || true
  fi
fi

wait
