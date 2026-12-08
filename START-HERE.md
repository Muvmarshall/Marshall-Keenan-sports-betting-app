# Project Parlay — Start Here

NFL player-prop research and parlay-building tool. This gets it running on
your own computer in one step.

## What you need first (one time)

1. **Node.js 20 or newer** — download the "LTS" installer from
   <https://nodejs.org> and click through it.
2. **Docker Desktop** — <https://www.docker.com/products/docker-desktop>.
   Install it and open it once so it's running. This gives the app its
   database; you never have to touch it.
   *(Already have PostgreSQL? You can skip Docker. See "Using your own
   database" below.)*

## Start it

| Mac | Windows |
|---|---|
| Unzip the folder, then double-click **`Start Parlay (Mac).command`**. The first time, macOS may say it's from an unidentified developer: right-click the file → **Open** → **Open**. | Unzip the folder, then double-click **`Start Parlay (Windows).cmd`**. If Windows SmartScreen appears, click **More info** → **Run anyway**. |

The first launch takes a couple of minutes: it installs packages, sets up the
database, and loads one NFL slate with real 2025 stats from nflverse. Your
browser then opens **http://localhost:5173** on its own. Later launches skip
the setup and start in seconds.

**To stop it:** press `Ctrl+C` in the terminal window, or close the window.
On Windows, also close the window titled **Parlay API**.

Prefer the terminal? From this folder run `./start.sh` (Mac/Linux) or
`.\start.ps1` (Windows PowerShell).

## Options

| Mac / Linux | Windows | What it does |
|---|---|---|
| `./start.sh --reseed` | `.\start.ps1 -Reseed` | Wipe and reload the sample slate |
| `./start.sh --offline` | `.\start.ps1 -Offline` | Use built-in sample stats (no internet needed) |

If the real stats can't be downloaded, the script falls back to the built-in
sample stats automatically and tells you it did.

## What you're looking at

- Odds are **simulated** (mock feed) by default and move every 60 seconds.
  To use real sportsbook odds, get a key from <https://the-odds-api.com> and
  follow "Live odds feed" in `README.md`.
- **Edge** = how far the platform's payout sits from the market's no-vig fair
  price. It is an estimate, not a promise of a win.
- `/verify` lets anyone check the math by hand; `/results` tracks how past
  flags graded out.

## If something goes wrong

| Message | Fix |
|---|---|
| "Node.js is not installed" / "20 or newer is required" | Install or update from nodejs.org, then close and reopen the window. |
| "Can't reach Postgres … Docker isn't running" | Open Docker Desktop, wait for it to say it's running, try again. |
| "Port 4000 (or 5173) is already in use" | Parlay is already open in another window. Close that one first. |

## Using your own database

Open `server/.env` (created on first run) and set `DATABASE_URL` to your
Postgres connection string, e.g.
`DATABASE_URL=postgres://user:password@localhost:5432/parlay`. The script
uses it instead of Docker.

For the full technical write-up (math, data sources, deploying to Vercel),
see `README.md`.
