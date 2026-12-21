<p align="center">
  <a href="https://github.com/ayushr2345/time-tracker-v2" rel="noopener">
    <img width="180" height="180" src="./frontend/public/favicon.ico" alt="Time Tracker logo" />
  </a>
</p>

<h3 align="center">Time Tracker v2</h3>

<p align="center">
  A self-hosted, full-stack productivity tracker for capturing focused work, reviewing past activity, and visualizing trends over time.
</p>

<div align="center">

[![Status](https://img.shields.io/badge/status-active-success.svg)]()
[![GitHub Issues](https://img.shields.io/github/issues/ayushr2345/time-tracker-v2.svg)](https://github.com/ayushr2345/time-tracker-v2/issues)
[![GitHub Pull Requests](https://img.shields.io/github/issues-pr/ayushr2345/time-tracker-v2.svg)](https://github.com/ayushr2345/time-tracker-v2/pulls)
[![License](https://img.shields.io/badge/license-MIT-blue.svg)](LICENSE)

</div>

---

## Overview

Time Tracker v2 is a modern monorepo application for personal productivity logging. It combines a real-time timer, retroactive manual entry, activity management, and a visual history dashboard into one cohesive experience.

The project is built to be practical and resilient:

- capture work as it happens with timer-based logging
- add past sessions manually when you forget to start the timer
- organize activities and review historical entries
- visualize intensity with a GitHub-style contribution heatmap
- run locally or self-host it with Docker and automated deployments

## Key Features

- Real-time timer mode for live activity tracking
- Manual entry mode for retroactive logging across dates and time ranges
- Activity management for defining reusable categories and labels
- Historical activity log views with delete/edit workflows
- Intensity-based heatmap visualization for recurring patterns
- Shared TypeScript models and constants across frontend, backend, and tooling
- Hardened Docker development and production environments (MongoDB 8, healthchecks, localhost DB binding, and WiredTiger cache limits)
- Automated daily MongoDB backups with failure cleanup and configurable retention pruning
- Config-driven continuous deployment script (`scripts/deploy.sh`) with cron overlap locking and pre-deploy test gating

## Architecture

This repository is organized as a TypeScript monorepo:

- frontend: React + Vite + Tailwind UI
- backend: Express + MongoDB + Mongoose API
- shared: reusable types and constants used across the app

## Tech Stack

- [React 19](https://react.dev/) with [Vite](https://vite.dev/)
- [TypeScript](https://www.typescriptlang.org/)
- [Tailwind CSS](https://tailwindcss.com/)
- [Express.js](https://expressjs.com/)
- [MongoDB 8](https://www.mongodb.com/) with [Mongoose](https://mongoosejs.com/)
- [Docker](https://www.docker.com/) and [Docker Compose](https://docs.docker.com/compose/)
- [Vitest](https://vitest.dev/) and [React Testing Library](https://testing-library.com/docs/react-testing-library/intro/)
- [ESLint](https://eslint.org/) and [Prettier](https://prettier.io/)

## Getting Started

### Prerequisites

Make sure the following are available on your machine:

- Node.js 24 LTS
- npm 10+
- Docker and Docker Compose
- MongoDB 8 (for native local development; host CPU must expose AVX instructions if running inside a VM)

### 1. Clone the repository

```bash
git clone [https://github.com/ayushr2345/time-tracker-v2.git](https://github.com/ayushr2345/time-tracker-v2.git)
cd time-tracker-v2
```

### 2. Install dependencies

```bash
npm install
```

### 3. Configure environment variables

```bash
cp .env.example .env
```

Default ports and addresses:

- backend: `5050`
- frontend: `5051`
- MongoDB (production): `127.0.0.1:27017` (localhost-only by default; use an SSH tunnel for MongoDB Compass)
- MongoDB (Docker dev): `127.0.0.1:27018`

### Option A: Run locally

For native development, start the shared package, backend, and frontend separately:

```bash
npm run build --workspace=@time-tracker/shared
npm run dev --workspace=backend
npm run dev --workspace=frontend
```

Then open the app in your browser at:

- frontend: http://localhost:5051
- backend API: http://localhost:5050

### Option B: Run with Docker for development

```bash
docker compose -f docker-compose.dev.yml up -d --build
```

This spins up the full stack with hot reloading, a healthcheck-gated MongoDB 8 instance seeded from `./seed`, and isolated dev backups saved under `./backups/dev` (retained for 7 days by default).

### Option C: Run with Docker for production (Self-Hosted)

Production deployments use an external `.conf` file passed to both `docker compose --env-file` and `scripts/deploy.sh`, keeping host paths and secrets outside the Git repository.

#### Recommended Server Directory Layout

```text
/opt/apps/time-tracker-v2/          # Git repository
/opt/deploy/time-tracker/           # Runner script (deploy.sh) & app.conf
/srv/appdata/time-tracker/mongo/    # Persistent MongoDB data directory
/srv/appdata/time-tracker/backups/  # Daily compressed (.gz) MongoDB dumps
/var/log/apps/time-tracker/         # Deployment logs (deploy.log)
```

Create the directories and assign ownership to your deploy user (keeping `/var/log` owned by `root`):

```bash
sudo mkdir -p /opt/apps /opt/deploy/time-tracker /var/log/apps/time-tracker /srv/appdata/time-tracker/mongo /srv/appdata/time-tracker/backups
sudo chown -R "$USER:$USER" /opt/apps /opt/deploy /var/log/apps /srv/appdata/time-tracker
```

#### Create `/opt/deploy/time-tracker/app.conf`

```ini
# Paths
PROJECT_DIR=/opt/apps/time-tracker-v2
SCRIPT_DIR=/opt/deploy/time-tracker
LOG_DIR=/var/log/apps/time-tracker
MONGO_DATA_DIR=/srv/appdata/time-tracker/mongo
BACKUP_DATA_DIR=/srv/appdata/time-tracker/backups

# Git & Compose
BRANCH=master
COMPOSE_FILE=docker-compose.prod.yml

# App & Container Settings
BACKEND_PORT=5050
FRONTEND_PORT=5051
VITE_API_BASE_URL=/api
MONGO_BIND_IP=127.0.0.1
BACKUP_RETENTION_DAYS=14
DOCKER_CACHE_KEEP=2GB
```

> **Note on `VITE_API_BASE_URL`:** Vite bakes this value into the production frontend bundle at build time. Do not leave it empty—if blank, `vite.config.ts` falls back to `http://localhost:5050/api`. Use `/api` when Nginx or a reverse proxy forwards `/api` to the backend, or `http://<SERVER_IP>:5050/api` for direct IP access. Rebuild the `frontend` image whenever this value changes.

#### Initial Production Launch

```bash
cd /opt/apps/time-tracker-v2
docker compose --env-file /opt/deploy/time-tracker/app.conf -f docker-compose.prod.yml up -d --build
```

#### Automated Deployments & Log Rotation

Install the config-driven deployment runner into the app's deploy directory:

```bash
install -m 755 /opt/apps/time-tracker-v2/scripts/deploy.sh /opt/deploy/time-tracker/deploy.sh
```

Schedule it via `crontab -e` to check for new commits on `master`, run `npm ci`, build `@time-tracker/shared`, pass frontend unit tests, rebuild changed images without stopping MongoDB, prune old images/build cache, and self-update the runner script on success:

```cron
*/2 * * * * /opt/deploy/time-tracker/deploy.sh /opt/deploy/time-tracker/app.conf
```

Add `/etc/logrotate.d/apps` to rotate logs across all apps under `/var/log/apps/`:

```text
/var/log/apps/*/*.log {
    su <your-user> <your-user>
    weekly
    rotate 4
    compress
    missingok
    notifempty
    copytruncate
}
```

## Usage

### Timer Mode

Use Timer Mode when you want to track a task in real time. Start the timer when work begins, stop it when it ends, and the app records the session and updates the dashboard.

### Manual Entry Mode

Use Manual Entry Mode when you need to log work retroactively. Enter a date, start time, and end time to add a historical entry.

### Activity History and Heatmap

The overview and history pages let you inspect existing entries, manage activities, and review visual activity density over time.

## Testing

Frontend unit tests are written with Vitest and React Testing Library.

Run the frontend test suite:

```bash
npm run test --workspace=frontend
```

Run lint checks:

```bash
npm run lint --workspace=frontend
```

## Project Structure

```text
backend/        Express API and MongoDB integration
frontend/       React application and UI components
shared/         Shared TypeScript models and constants
seed/           Database seed assets
scripts/        Config-driven deployment and operational helpers
```

## Roadmap

The current roadmap and planned enhancements are documented in [ROADMAP.md](ROADMAP.md).

## Contributing

Contributions are welcome. If you would like to improve the app, please open an issue or submit a pull request with a clear summary of the change.

## License

This project is licensed under the MIT License. See [LICENSE](LICENSE) for details.

## Authors

- Ayush Ranjan - project development and architecture
