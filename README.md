# GISmap: Jurisdiction Map Prototype

FastAPI + PostGIS + React/Leaflet service for matching addresses/coordinates to magistrate court zones.

## Quick start

### 1) Backend dependencies
```bash
pip install -r requirements.txt
```

### 2) Configure env
Create `.env` from `.env.example` and set:
- `DADATA_TOKEN` or `YANDEX_GEOCODER_KEY` (at least one geocoder is required)
- `DADATA_SECRET` (optional): with `DADATA_TOKEN` enables DaData **Clean** API first, then **Suggest** fallback
- `DB_HOST`, `DB_PORT`, `DB_NAME`, `DB_USER`, `DB_PASSWORD`
- `REDIS_HOST`, `REDIS_PORT`, `REDIS_DB`, `REDIS_TTL_SECONDS`
- `CORS_ALLOW_ORIGINS` (comma-separated frontend origins)

### 3) Database
```bash
psql -U <user> -d <db> -f db/schema.sql
alembic upgrade head
```

### 4) Load data
```bash
python scripts/load_courts_geojson.py
python scripts/load_court_addresses.py
```

Репозиторий включает демо `geojson/courts_zones.geojson`: сетка **9 полигонов** по Большой Москве (условные зоны для карты) и на фронте — пунктирный контур `frontend/public/moscow_outline.geojson`. Для продакшена замените GeoJSON на официальные границы участков.

### 5) Run API
```bash
uvicorn backend.main:app --reload
```

### 6) Run frontend
```bash
cd frontend
npm install
npm run dev
```

### 7) Run preflight (one command)
```bash
python scripts/preflight.py
```

### 8) Run smoke tests
```bash
pytest -q
```

## Docker compose

Start full stack:
```bash
docker compose up --build
```

Then:
- backend: `http://localhost:8000/docs`
- frontend: `http://localhost:5173`

## Health endpoints
- `GET /health/live` -> liveness
- `GET /health` -> readiness (`db` + `redis`)
- `GET /health/ready` -> same as readiness
- `GET /metrics` -> Prometheus metrics

## Core API endpoints
- `POST /api/geocode`
- `POST /api/match_court`
- `POST /api/geocode_and_match`
- `POST /api/upload_addresses`
- `GET /api/courts_geometry`

## Legal document ingestion
- Upload of legal-style files (`.pdf`, `.docx`, `.html`, `.txt`) now supports:
  - best-effort encoding normalization to unified Unicode text,
  - address extraction from complex legal prose (Natasha + regex fallback),
  - city prefix normalization for better geocoding quality.
  - regional legal profile (`LEGAL_PROFILE_REGION`: `auto`, `moscow`, `spb`) for better recall on typical local law wording.
  - auto-detection of region profile from legal wording (Moscow/SPB hints).
  - optional Pullenti extractor (`PULLENTI_ENABLED=1`) with graceful fallback to Natasha/regex.

## External API policy
- Geocoding provider chain: **DaData** (Clean → Suggest if secret set, else Suggest only) **→ Yandex fallback**
- Retry policy for external APIs:
  - `EXTERNAL_API_RETRY_ATTEMPTS`
  - `EXTERNAL_API_RETRY_BACKOFF_SECONDS`
- Rate limit per provider:
  - `DADATA_RATE_LIMIT_RPS`
  - `YANDEX_RATE_LIMIT_RPS`
- Circuit breaker per provider:
  - `CIRCUIT_BREAKER_FAILURES`
  - `CIRCUIT_BREAKER_RESET_SECONDS`

## Logging (Grafana/Loki ready)
- Backend emits structured JSON logs to stdout.
- Configure verbosity via `LOG_LEVEL`.

## Prometheus metrics
- `external_provider_latency_seconds` (Histogram: `provider`, `operation`)
- `external_provider_retries_total` (Counter: `provider`, `operation`)
- `external_provider_circuit_state` (Gauge one-hot: `provider`, `state`)
- `pipeline_geocode_total` / `pipeline_geocode_success_total` (Counter: `source`)
- `pipeline_court_match_total` / `pipeline_court_match_success_total` (Counter: `source`)
- `pipeline_fallback_rate` (Gauge: `source`)
