# postgres_tips.md — мини-курс по `ST_Envelope` + `ST_Contains`

## Цель
Быстро и точно определять, в какой полигон суда попадает точка адреса.

---

## 1) Базовые правила
- `ST_Point` всегда принимает координаты в порядке `lon, lat`.
- Всегда задавайте SRID: `ST_SetSRID(..., 4326)`.
- Сначала быстрый фильтр по bbox (`ST_Envelope`), потом точный (`ST_Contains`).

---

## 2) Базовый точный поиск
```sql
SELECT *
FROM world_courts_zones z
WHERE ST_Contains(
    z.geom,
    ST_SetSRID(ST_Point(37.5030, 55.7557), 4326)
)
LIMIT 1;
```

---

## 3) Оптимизированный поиск
```sql
SELECT
    c.name,
    c.court_id,
    z.zone_name
FROM world_courts_zones z
JOIN world_courts c ON z.court_id = c.court_id
WHERE
    z.region_fias = '...'
    AND z.city_fias = '...'
    AND ST_Contains(
        ST_Envelope(z.geom),
        ST_SetSRID(ST_Point(37.5030, 55.7557), 4326)
    )
    AND ST_Contains(
        z.geom,
        ST_SetSRID(ST_Point(37.5030, 55.7557), 4326)
    )
LIMIT 1;
```

---

## 4) Индексы, без которых будет медленно
```sql
CREATE INDEX IF NOT EXISTS idx_world_courts_zones_geom
    ON world_courts_zones USING GIST (geom);

CREATE INDEX IF NOT EXISTS idx_world_courts_zones_envelope
    ON world_courts_zones USING GIST (ST_Envelope(geom));

CREATE INDEX IF NOT EXISTS idx_world_courts_zones_region_city
    ON world_courts_zones (region_fias, city_fias);
```

---

## 5) Проверка плана
```sql
EXPLAIN ANALYZE
SELECT
    c.name,
    c.court_id,
    z.zone_name
FROM world_courts_zones z
JOIN world_courts c ON z.court_id = c.court_id
WHERE
    z.region_fias = '...'
    AND z.city_fias = '...'
    AND ST_Contains(
        ST_Envelope(z.geom),
        ST_SetSRID(ST_Point(37.5030, 55.7557), 4326)
    )
    AND ST_Contains(
        z.geom,
        ST_SetSRID(ST_Point(37.5030, 55.7557), 4326)
    );
```

Смотрите, чтобы план использовал индексы `GIST`, а не полный `Seq Scan`.

---

## 6) Частые ошибки
- Перепутали порядок координат (`lat, lon` вместо `lon, lat`).
- Не поставили SRID `4326`.
- Фильтруют только `ST_Contains` без bbox и регионального фильтра.
- Неправильно типизирована геометрия (не POLYGON/MULTIPOLYGON).
