# websites.md — источники и что брать в код

## 1) Геокодирование

### DaData (основной)
- URL: https://dadata.ru/
- Что использовать:
  - `suggest/address` для `raw address -> lat/lon + fias`.
  - `geolocate/address` для `lat/lon -> region_fias/city_fias`.
- Куда вставлять:
  - `backend/services/geo.py`
  - `DADATA_TOKEN` в `.env`

Пример endpoint:
- `https://suggestions.dadata.ru/suggestions/api/4_1/rs/suggest/address`

### Yandex Geocoder (резерв)
- URL: https://developer.tech.yandex.ru/
- Что использовать:
  - fallback-геокодер, если DaData недоступен.
- Куда вставлять:
  - отдельный провайдер в `backend/services/geo.py`

---

## 2) Данные по судам (Москва / СПб / РФ)

### Москва OpenData (judicial magistrates)
- URL: https://data.apicrafter.ru/packages/datamos-judicialmagistrates
- Что использовать:
  - geo-поля участков мировых судей.
  - конвертация в `FeatureCollection`.
- Куда вставлять:
  - `geojson/courts_zones.geojson`
  - загрузка через `scripts/load_courts_geojson.py`

### ГАС Правосудие / региональные порталы
- URL: https://www.sudrf.ru/
- Что использовать:
  - территориальная подсудность (улицы/дома) для fallback.
- Куда вставлять:
  - таблица `court_addresses` (диапазоны домов).

---

## 3) Геоданные районов (для расширения по РФ)

### OSM / Overpass
- URL: https://overpass-turbo.eu/
- Что использовать:
  - полигоны административных районов.
- Куда вставлять:
  - промежуточный GeoJSON для маппинга на суды.

---

## 4) PostGIS: ключевые SQL

### `ST_GeomFromGeoJSON` (загрузка полигонов)
```sql
INSERT INTO world_courts_zones (court_id, zone_name, geom, city_fias, region_fias)
VALUES (
  1001,
  'Центральный район, участок 10',
  ST_GeomFromGeoJSON('{
    "type":"Polygon",
    "coordinates":[[
      [37.5021,55.7558],
      [37.5032,55.7562],
      [37.5045,55.7559],
      [37.5038,55.7552],
      [37.5021,55.7558]
    ]]
  }'),
  'city-fias',
  'region-fias'
);
```

### Оптимизированный поиск суда (`ST_Envelope + ST_Contains`)
```sql
SELECT
  c.court_id,
  c.name,
  c.address,
  z.zone_name
FROM world_courts_zones z
JOIN world_courts c ON c.court_id = z.court_id
WHERE
  z.region_fias = $1
  AND z.city_fias = $2
  AND ST_Contains(
    ST_Envelope(z.geom),
    ST_SetSRID(ST_Point($3, $4), 4326) -- lon, lat
  )
  AND ST_Contains(
    z.geom,
    ST_SetSRID(ST_Point($3, $4), 4326)
  )
LIMIT 1;
```

### Проверка плана
```sql
EXPLAIN ANALYZE
SELECT c.court_id
FROM world_courts_zones z
JOIN world_courts c ON c.court_id = z.court_id
WHERE
  z.region_fias = 'region-fias'
  AND z.city_fias = 'city-fias'
  AND ST_Contains(ST_Envelope(z.geom), ST_SetSRID(ST_Point(37.5030, 55.7557), 4326))
  AND ST_Contains(z.geom, ST_SetSRID(ST_Point(37.5030, 55.7557), 4326));
```

### Индексы
```sql
CREATE INDEX IF NOT EXISTS idx_world_courts_zones_geom
  ON world_courts_zones USING GIST (geom);

CREATE INDEX IF NOT EXISTS idx_world_courts_zones_envelope
  ON world_courts_zones USING GIST (ST_Envelope(geom));

CREATE INDEX IF NOT EXISTS idx_world_courts_zones_region_city
  ON world_courts_zones (region_fias, city_fias);
```

---

## 5) Leaflet / React карта

### Leaflet docs
- URL: https://leafletjs.com/
- Что использовать:
  - отображение `GeoJSON` слоев судов.
  - popup для полигона/точки.
- Куда вставлять:
  - `frontend/src/components/Map.tsx`

---

## 6) Redis кэш

### Redis
- URL: https://redis.io/
- Что использовать:
  - кэш `geocode(raw_addr)` и `geolocate(lat,lon)`.
- Куда вставлять:
  - `backend/services/geo.py`
  - env: `REDIS_HOST`, `REDIS_PORT`, `REDIS_DB`, `REDIS_TTL_SECONDS`

---

## 7) Мини-чеклист реализации по источникам
1. Взять токен DaData -> проверить `/api/geocode`.
2. Подготовить `courts_zones.geojson` -> загрузить скриптом.
3. Применить индексы PostGIS -> проверить `EXPLAIN ANALYZE`.
4. Запустить API -> проверить `/api/match_court`.
5. Запустить React-карту -> проверить `/api/courts_geometry`.
6. Проверить upload CSV/XLSX -> точки отображаются на карте.
