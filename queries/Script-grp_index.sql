-- Задание 7. Три индекса и сравнение запросов до и после.
-- PostgreSQL 15. Выполнять после заполнения таблиц в grp_course_1.
-- Запускайте разделы последовательно и сохраняйте результаты EXPLAIN.

SELECT current_database();

-- =========================================================
-- 1. ПОДГОТОВКА
-- =========================================================

-- Удаляем только три индекса данного эксперимента.
-- Индексы первичных и уникальных ключей остаются.

DROP INDEX IF EXISTS public.idx_kr_step_equipment_unit_count_btree;
DROP INDEX IF EXISTS public.idx_kr_stage_step_in_progress_partial;
DROP INDEX IF EXISTS public.idx_kr_oil_measurement_time_brin;

-- Обновляем статистику после загрузки данных.
-- ANALYZE не удаляет строки таблиц.

ANALYZE public.step_equipment;
ANALYZE public.stage_step;
ANALYZE public.oil_measurement;

-- Три самые большие таблицы public по общему размеру
-- до создания экспериментальных индексов.


-- =========================================================
-- 2. ОБЫЧНЫЙ B-TREE
-- =========================================================

-- Задача: найти назначения шести и более агрегатов одной модели
-- на отдельный этап.
-- В новом датасете условию соответствуют 22 из 857 записей.
-- Это количество выбранной модели, а не сумма всех моделей этапа.

-- ДО. Сохраните весь результат QUERY PLAN.

EXPLAIN (ANALYZE, BUFFERS)
SELECT
    id,
    step_id,
    equipment_id,
    unit_count
FROM public.step_equipment
WHERE unit_count >= 6;

-- B-tree хранит значения в упорядоченной структуре
-- со ссылками на строки и поддерживает поиск по диапазону.

CREATE INDEX idx_kr_step_equipment_unit_count_btree
    ON public.step_equipment USING btree (unit_count);

COMMENT ON INDEX public.idx_kr_step_equipment_unit_count_btree IS
    'B-tree для поиска назначений оборудования по количеству агрегатов одной модели на этапе.';

-- ПОСЛЕ. Запрос совпадает с запросом ДО.

EXPLAIN (ANALYZE, BUFFERS)
SELECT
    id,
    step_id,
    equipment_id,
    unit_count
FROM public.step_equipment
WHERE unit_count >= 6;

-- =========================================================
-- 3. ЧАСТИЧНЫЙ ИНДЕКС
-- =========================================================

-- Задача: найти начатые, но не завершённые этапы
-- и вывести их в порядке фактического начала.
-- В новом датасете таких этапов 2 из 670.

-- ДО.

EXPLAIN (ANALYZE, BUFFERS)
SELECT
    id,
    stage_id,
    step_no,
    actual_start
FROM public.stage_step
WHERE actual_start IS NOT NULL
  AND actual_end IS NULL
ORDER BY actual_start;

-- Частичный индекс содержит только строки, подходящие под WHERE.
-- Метод хранения — B-tree, ключ — фактическое начало.

CREATE INDEX idx_kr_stage_step_in_progress_partial
    ON public.stage_step USING btree (actual_start)
    WHERE actual_start IS NOT NULL
      AND actual_end IS NULL;

COMMENT ON INDEX public.idx_kr_stage_step_in_progress_partial IS
    'Частичный B-tree для поиска начатых, но не завершённых этапов по фактическому началу.';

-- ПОСЛЕ.

BEGIN;

-- Временно предлагаем PostgreSQL выбрать другой способ поиска.
SET LOCAL enable_seqscan = off;

EXPLAIN (ANALYZE, BUFFERS)
SELECT
    id,
    stage_id,
    step_no,
    actual_start
FROM public.stage_step
WHERE actual_start IS NOT NULL
  AND actual_end IS NULL
ORDER BY actual_start;

-- Возвращаем обычные настройки. Данные не меняются.
ROLLBACK;

-- =========================================================
-- 4. BRIN
-- =========================================================

-- Задача: найти замеры, начавшиеся 15 и 16 сентября 2026 года.
-- Верхняя граница не включается.
-- В новом датасете условию соответствуют 32 из 5360 замеров.

-- BRIN хранит сводки по группам физических страниц таблицы.
-- Для timestamptz стандартная сводка содержит минимум и максимум.
-- Неподходящие группы можно пропустить, остальные строки проверить.
-- Результат зависит от физического расположения строк.

-- ДО.

EXPLAIN (ANALYZE, BUFFERS)
SELECT
    id,
    well_id,
    measured_from,
    measured_to,
    oil_volume_m3
FROM public.oil_measurement
WHERE measured_from >= TIMESTAMPTZ '2026-09-15 00:00:00+05:00'
  AND measured_from <  TIMESTAMPTZ '2026-09-17 00:00:00+05:00';

-- Для небольшой учебной таблицы сводка строится по одной странице.
-- Меньшие группы дают более точные сводки, увеличивая число записей
-- индекса. Это параметр данного эксперимента.

CREATE INDEX idx_kr_oil_measurement_time_brin
    ON public.oil_measurement USING brin (measured_from)
    WITH (pages_per_range = 1);

COMMENT ON INDEX public.idx_kr_oil_measurement_time_brin IS
    'BRIN по началу замера; pages_per_range = 1 для учебной таблицы небольшого объёма.';

-- ПОСЛЕ.

EXPLAIN (ANALYZE, BUFFERS)
SELECT
    id,
    well_id,
    measured_from,
    measured_to,
    oil_volume_m3
FROM public.oil_measurement
WHERE measured_from >= TIMESTAMPTZ '2026-09-15 00:00:00+05:00'
  AND measured_from <  TIMESTAMPTZ '2026-09-17 00:00:00+05:00';

-- =========================================================
-- 5. ПРОВЕРКА СОЗДАННЫХ ИНДЕКСОВ
-- =========================================================

SELECT
    tablename AS table_name,
    indexname AS index_name,
    indexdef AS index_definition
FROM pg_indexes
WHERE schemaname = 'public'
  AND indexname IN (
      'idx_kr_step_equipment_unit_count_btree',
      'idx_kr_stage_step_in_progress_partial',
      'idx_kr_oil_measurement_time_brin'
  )
ORDER BY tablename, indexname;

-- В README сохраняются шесть полных планов: ДО и ПОСЛЕ для каждого
-- индекса, времена Execution Time, сведения Buffers и вывод.
-- Seq Scan после создания индекса тоже является результатом:
-- PostgreSQL может предпочесть его на небольшой таблице.
-- Для частичного индекса в запуске ПОСЛЕ временно используется
-- SET LOCAL enable_seqscan = off. После ROLLBACK обычные настройки
-- возвращаются. B-tree и BRIN проверяются при обычных настройках.
