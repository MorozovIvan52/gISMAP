# ТЗ: готовая реализация карты подсудности мировых судов РФ (с оптимизацией)

## Цель
Реализовать систему, которая:
- Загружает GeoJSON-слой мировых судов в PostGIS.
- По координатам точки определяет мировой суд:
  - сначала фильтрует по региону/городу,
  - затем использует `ST_Envelope` для быстрого отбора полигонов,
  - дальше `ST_Contains` для точного поиска.
- При неудаче ищет по улицам/домам.
- Обрабатывает загрузку CSV/Excel с адресами.
- Визуализирует полигоны мировых судов на карте.

Стек:
- Python 3.10+
- FastAPI
- PostgreSQL + PostGIS
- DaData (геокод)
- Redis (кэш)
- React + Leaflet

---

## 1. Схема БД (PostGIS + индексы)

### 1.1. `world_courts`
```sql
CREATE TABLE IF NOT EXISTS world_courts (
    court_id SERIAL PRIMARY KEY,
    name TEXT NOT NULL,
    address TEXT,
    city_fias TEXT,
    region_fias TEXT,
    court_type TEXT DEFAULT 'world',
    created_at TIMESTAMP DEFAULT NOW(),
    updated_at TIMESTAMP DEFAULT NOW()
);
```

### 1.2. `world_courts_zones`
```sql
CREATE TABLE IF NOT EXISTS world_courts_zones (
    id SERIAL PRIMARY KEY,
    court_id INTEGER REFERENCES world_courts(court_id),
    zone_name TEXT,
    geom GEOMETRY(POLYGON, 4326),
    city_fias TEXT,
    region_fias TEXT,
    created_at TIMESTAMP DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_world_courts_zones_geom
    ON world_courts_zones USING GIST (geom);

CREATE INDEX IF NOT EXISTS idx_world_courts_zones_region_city
    ON world_courts_zones (region_fias, city_fias);

CREATE INDEX IF NOT EXISTS idx_world_courts_zones_envelope
    ON world_courts_zones USING GIST (ST_Envelope(geom));
```

### 1.3. `court_addresses` (fallback по улицам/домам)
```sql
CREATE TABLE IF NOT EXISTS court_addresses (
    id SERIAL PRIMARY KEY,
    court_id INTEGER REFERENCES world_courts(court_id),
    region_fias TEXT,
    city_fias TEXT,
    street_fias TEXT,
    street_name TEXT,
    house_from TEXT,
    house_to TEXT,
    created_at TIMESTAMP DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_court_addresses_street_fias
    ON court_addresses (street_fias);

CREATE INDEX IF NOT EXISTS idx_court_addresses_region_city_street
    ON court_addresses (region_fias, city_fias, street_fias);
```

---

## 2. Поиск суда по координатам (`ST_Envelope + ST_Contains`)

### SQL-паттерн
```sql
SELECT
    c.name,
    c.court_id,
    c.address,
    z.zone_name
FROM world_courts_zones z
JOIN world_courts c ON z.court_id = c.court_id
WHERE
    z.region_fias = %s
    AND z.city_fias = %s
    AND ST_Contains(
        ST_Envelope(z.geom),
        ST_SetSRID(ST_Point(%s, %s), 4326)
    )
    AND ST_Contains(
        z.geom,
        ST_SetSRID(ST_Point(%s, %s), 4326)
    )
LIMIT 1;
```

Примечание: порядок координат в `ST_Point` всегда `lon, lat`.

### Python-паттерн
1. Попробовать поиск с `region_fias + city_fias`.
2. Если ничего не найдено, повторить глобально (без фильтров).
3. Вернуть `404`, если суда нет.

---

## 3. Fallback по улицам/домам (`court_addresses`)

### Идея
- Если точка не попала ни в один полигон, искать суд по:
  - `region_fias`,
  - `city_fias`,
  - `street_fias`,
  - диапазону дома (`house_from`..`house_to`).

### Упрощенный алгоритм
1. Нормализовать номер дома (`"1-4"` -> `(1, 4)`, `"1а"` -> `(1, 1)`).
2. Взять кандидатов из `court_addresses` по региону/городу/улице.
3. Проверить диапазон дома в Python.
4. Вернуть подходящий `court_id`.

---

## 4. Полный путь адрес -> суд
1. Геокодировать адрес в DaData.
2. Взять `lat/lon`, `region_fias`, `city_fias`, `street_fias`, `house`.
3. Найти суд по полигонам (`ST_Envelope + ST_Contains`).
4. Если не найдено, fallback в `court_addresses`.
5. Если не найдено совсем, вернуть пустой результат.

---

## 5. Redis-кэш геокодера
- Кэшировать ответы `geocode` по ключу `sha256(raw_addr)`.
- Кэшировать `geolocate` по ключу `sha256(lat:lon)`.
- TTL по умолчанию: `86400`.

---

## 6. Реализация в проекте (чеклист)

### Backend
- [x] `backend/services/geo.py` (DaData + Redis)
- [x] `backend/services/matches.py` (`ST_Envelope + ST_Contains`)
- [x] `backend/services/files.py` (CSV/XLSX -> matching)
- [x] `backend/services/zones.py` (`FeatureCollection` из PostGIS)
- [x] `backend/main.py` (роуты API)
- [ ] Добавить fallback `court_addresses` в `matches.py`

### Data/DB
- [x] `db/schema.sql` (основные таблицы + индексы)
- [x] `scripts/load_courts_geojson.py`
- [x] `geojson/courts_zones.geojson`
- [ ] Расширить `db/schema.sql` таблицей `court_addresses`
- [ ] Загрузчик `court_addresses` из внешних источников

### Frontend
- [x] React/Vite фронтенд
- [x] `frontend/src/components/Map.tsx`
- [x] Загрузка полигонов `/api/courts_geometry`
- [x] Загрузка файла адресов `/api/upload_addresses`
- [x] Отрисовка маркеров адресов

---

## 7. Запуск и проверка
1. Применить схему БД:
   - `psql -U your_user -d your_db -f db/schema.sql`
2. Загрузить полигоны:
   - `python scripts/load_courts_geojson.py`
3. Запустить API:
   - `uvicorn backend.main:app --reload`
4. Проверить Swagger:
   - `http://localhost:8000/docs`
5. Запустить frontend:
   - `cd frontend`
   - `npm install`
   - `npm run dev`
6. Проверить:
   - `POST /api/geocode`
   - `POST /api/match_court`
   - `POST /api/upload_addresses`
   - `GET /api/courts_geometry`

---

## 8. Критерий готовности
- Полигоны корректно отдаются из PostGIS и отображаются на карте.
- Для координат внутри зоны возвращается корректный мировой суд.
- Загрузка CSV/XLSX возвращает файл с найденными судами.
- Геокодирование и geolocate работают через кэш.
- Производительность поиска не деградирует на росте полигонов за счет индексов и `ST_Envelope`.
