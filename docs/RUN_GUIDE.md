# Run guide: Demo Tech Store chatbot (macOS and Windows)

This guide starts the local demo: a FastAPI server that loads the frozen E5 intent model and also serves the React storefront, chat widget and admin workspace. Everything is on one address, `http://localhost:8080`.

**Read this first**

- **No API key is needed.** The chatbot is a local classifier plus an approved knowledge base. It calls no Groq, OpenAI or other LLM service.
- The only secrets are the **admin username and password** for `/admin`. You choose them yourself in a `.env` file. Without them the storefront and chat still work; only admin login is disabled.
- The demo is simulated. It performs no real order, payment, refund or account operation.
- Internet access is needed once to download the pinned sentence encoder (about 91 MB) from Hugging Face. Docker does this while building the image, so the container itself then runs offline.

Choose **Option A (Docker)** if you only want to run the demo. It behaves the same on macOS and Windows. Choose **Option B (native)** if you want to modify the code or run the experiments.

---

## Step 0: Get the code

```bash
git clone https://github.com/Quang1226/ASM_NLP.git
cd ASM_NLP
```

The repository includes the two frozen model files the API needs (`artifacts/g3/E5_classifier.joblib` and the 26 MB training embedding bank). Do not delete them. A `.gitattributes` file keeps line endings unchanged on Windows so their SHA-256 checks still pass.

## Step 1: Create the `.env` file

Copy the template, then open `.env` in any editor and set your own values for the two admin lines.

macOS / Linux:

```bash
cp .env.example .env
```

Windows PowerShell:

```powershell
Copy-Item .env.example .env
```

Example content (choose your own values; do not reuse a real password):

```text
DEMO_ADMIN_USERNAME=reviewer
DEMO_ADMIN_PASSWORD=choose-a-password-here
```

`.env` is ignored by Git and by Docker builds. Never commit it or paste it into a report. Values already set in your shell take precedence over `.env`.

---

## Option A: Docker (recommended for markers)

**Requirements:** Docker Desktop for Mac or Windows (WSL 2 backend on Windows), at least 4 GB of memory allocated to Docker, about 6 GB of free disk space (the finished image is about 2.1 GB), and internet access for the first build. Start Docker Desktop and wait until it reports that it is running.

```bash
docker compose up --build
```

The first build takes about 5 to 15 minutes depending on your connection: it installs CPU-only PyTorch (2.14.1, not the 2.11.0 used for the original experiments) and the other pinned packages, builds the frontend and downloads the 90 MB encoder. If a download times out, run the same command again; pip keeps what it already fetched. Later starts take seconds. When the log shows `Uvicorn running on http://0.0.0.0:8000`, open:

- Store and chat: <http://localhost:8080>
- Admin workspace: <http://localhost:8080/admin>
- Health check: <http://localhost:8080/api/health> (must show `"ready":true`)

Compose publishes the port on `127.0.0.1` only, so the store, `/admin` and the saved chats can be opened from this computer but not from other devices on the same network. The container does not restart by itself after Docker Desktop restarts.

Stop with `Ctrl+C`. Useful commands:

```bash
docker compose up -d --build    # run in the background
docker compose logs -f          # follow logs
docker compose down             # stop; chats, contacts and edited answers are kept
docker compose down -v          # stop and delete the saved demo database
```

Without Compose:

```bash
docker build -t demo-tech-store .
docker run --rm -p 8080:8000 --env-file .env -v demo-data:/data demo-tech-store
```

On Windows PowerShell the same commands work unchanged. If `.env` does not exist, omit `--env-file .env`.

---

## Option B: Run natively

**Requirements:** Python **3.12**, Node.js **20 or newer** with npm, Git, and about 3 GB of free disk space. Run every command from the project root.

### macOS (Terminal)

```bash
python3.12 -m venv .venv
.venv/bin/python -m pip install -r requirements.txt
.venv/bin/python -m pip install --no-deps -e .
(cd frontend && npm ci && npm run build)
.venv/bin/python -m uvicorn backend.main:app --host 127.0.0.1 --port 8080
```

### Windows (PowerShell)

```powershell
py -3.12 -m venv .venv
.\.venv\Scripts\python -m pip install -r requirements.txt
.\.venv\Scripts\python -m pip install --no-deps -e .
cd frontend; npm ci; npm run build; cd ..
.\.venv\Scripts\python -m uvicorn backend.main:app --host 127.0.0.1 --port 8080
```

The commands call the virtual environment's Python directly, so you do not need to activate it (this avoids PowerShell's script-execution policy). If `py -3.12` is not found, install Python 3.12 from python.org and tick "Add python.exe to PATH".

The first start downloads the encoder, so keep internet access on. Afterwards you may start offline:

- macOS: `HF_HUB_OFFLINE=1 .venv/bin/python -m uvicorn backend.main:app --host 127.0.0.1 --port 8080`
- Windows: `$env:HF_HUB_OFFLINE = "1"` and then the same uvicorn command.

Open <http://127.0.0.1:8080>. The server reads `.env` from the project root automatically.

**Developer mode (optional).** Run the API as above and, in a second terminal, `cd frontend && npm run dev`. Open <http://127.0.0.1:5173>; Vite proxies `/api` to port 8080.

**Tests.** `.venv/bin/python -m pip install "pytest>=8,<10"` and then `.venv/bin/python -m pytest -q` (Windows: `.\.venv\Scripts\python`).

---

## Verify that it works

1. `/api/health` shows `"ready": true` and `"model_version": "g3-v1-2026-10-28"`.
2. Open the chat widget and send these messages. Click the bug icon in the widget header to show the AI diagnostics card.

| Message | Expected action | KB reference |
| --- | --- | --- |
| What shipping options do you offer for a graphics card? | `guide` | `KB-DELIVERY-OPTIONS` |
| My laptop order says pending. What does that mean? | `clarify` | `KB-CLARIFY` |
| Explain the causes of the French Revolution. | `scope boundary` | `KB-SCOPE` |
| I want to talk to a real support person about my damaged graphics card. | `handoff` | `KB-HUMAN-AGENT` |
| where is my order | `guide` | `KB-TRACK-ORDER` |

3. Sign in at `/admin` with the username and password from `.env`. The knowledge base lists 27 intent answers. Without a valid token the admin API returns HTTP 401.

## Troubleshooting

| Symptom | Fix |
| --- | --- |
| `/api/health` shows `"ready": false`, or chat returns 503 | Read the server log (`docker compose logs`, or the uvicorn terminal). A hash mismatch means a model file changed: run `git checkout -- artifacts/g3 reports/g3`. A download error means the first start had no internet. |
| `Port 8080 is already in use` (or another program already uses it) | Docker Compose: `DEMO_PORT=9090 docker compose up` (PowerShell: `$env:DEMO_PORT="9090"; docker compose up`). Plain `docker run`: `-p 9090:8000`. Native: `--port 9090` (and change the proxy target in `frontend/vite.config.js` if you use developer mode). Then open the new port. |
| Admin login says "not configured" | `.env` is missing or both admin values are empty. Create it as in Step 1 and restart the server. |
| `ModuleNotFoundError: backend` | Run the command from the project root, not from `backend/` or `frontend/`. |
| `npm ci` fails | Use Node.js 20 or newer and delete `frontend/node_modules`. |
| The page shows the API but no storefront | The frontend is not built. Run `cd frontend && npm run build`, then restart. |
| Docker build is killed or very slow | Give Docker Desktop at least 4 GB memory (Settings > Resources). The first build downloads about 1 GB; a slow connection can make it take longer. |
| Windows: a file hash check fails after cloning | Clone again with the committed `.gitattributes`, or run `git config core.autocrlf false` and re-checkout. |

## Reset and privacy

The demo database holds chat messages and any contact details a visitor submits with consent. It lives in `data/demo/demo_store.sqlite` (native) or the `demo-data` Docker volume. It is ignored by Git and Docker builds. Delete it to reset the demo (`docker compose down -v` for Docker). Do not submit or share it.

To reproduce the experiments themselves (data split, E1 to E5, frozen evaluation), see the main [README](../README.md).
