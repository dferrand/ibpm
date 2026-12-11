# IBPM — IBM i Backup Progress Monitor

IBM i restricted-state save monitoring.

## Stack
- IBM i 7.3+ agent: fully free-format ILE RPG, TOBi build.
- Server: Kotlin + Spring Boot, UDP collector, REST and Server-Sent Events.
- UI: SvelteKit and Carbon Components Svelte.
- Protocol: versioned JSON event notifications.

## Status
The initial milestone provides a build scaffold, backend receiver, test and event simulator. The RPG program is a **TOBi smoke test**, not yet a socket sender. BRMS/MSE exit installation is deliberately absent until the IBM i 7.3 MEDI0100 ABI and restricted-state behavior have been validated. Do not deploy untested exits into production.

## Development
```sh
cd server && gradle bootRun
cd web && npm install && npm run dev
python3 simulator/send.py
```

UDP 127.0.0.1:5514; REST GET /api/events and /api/systems; SSE GET /api/stream. Initial receiver has no authentication or durable persistence, so bind to localhost only.
