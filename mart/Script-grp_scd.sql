-- =========================================================
-- ДЕМОНСТРАЦИЯ SCD-2
-- =========================================================

BEGIN;

LOCK TABLE
    mart.dim_well,
    mart.fact_frac_operation
IN SHARE ROW EXCLUSIVE MODE;


-- Выбираем текущую версию скважины,
-- у которой уже есть операции в витрине.
CREATE TEMP TABLE tmp_demo_well
ON COMMIT DROP
AS
SELECT d.*
FROM mart.dim_well AS d
WHERE d.is_current
  AND EXISTS (
      SELECT 1
      FROM mart.fact_frac_operation AS f
      JOIN mart.dim_well AS used_version
          ON used_version.well_key = f.well_key
      WHERE used_version.source_well_id = d.source_well_id
  )
ORDER BY
    d.well_number,
    d.source_well_id
LIMIT 1;


-- Момент учебного изменения.
CREATE TEMP TABLE tmp_demo_time
ON COMMIT DROP
AS
SELECT clock_timestamp() AS change_at;


-- Закрываем старую версию выбранной скважины.
UPDATE mart.dim_well AS d
SET
    valid_to = t.change_at,
    is_current = false
FROM tmp_demo_well AS old_version
CROSS JOIN tmp_demo_time AS t
WHERE d.well_key = old_version.well_key;


-- Добавляем новую версию с другим состоянием.
-- UUID скважины остаётся прежним.
-- Новый well_key будет создан автоматически.
INSERT INTO mart.dim_well (
    source_well_id,
    well_number,
    purpose,
    status,
    trajectory_type,
    valid_from,
    valid_to,
    is_current,
    loaded_at
)
SELECT
    old_version.source_well_id,
    old_version.well_number,
    old_version.purpose,

    CASE
        WHEN old_version.status = 'в консервации'
        THEN 'в эксплуатации'
        ELSE 'в консервации'
    END,

    old_version.trajectory_type,
    t.change_at,
    'infinity'::timestamptz,
    true,
    t.change_at

FROM tmp_demo_well AS old_version
CROSS JOIN tmp_demo_time AS t;


-- РЕЗУЛЬТАТ 1.
-- Две версии одной скважины:
-- одинаковый UUID, разные ключи и периоды.
SELECT
    d.well_key AS "Ключ версии",
    d.source_well_id AS "UUID скважины",
    d.well_number AS "Скважина",
    d.status AS "Состояние",
    d.valid_from AS "Действует с",
    d.valid_to AS "Действует до",
    d.is_current AS "Текущая версия"

FROM mart.dim_well AS d

JOIN tmp_demo_well AS chosen
    ON chosen.source_well_id = d.source_well_id

ORDER BY d.valid_from;


-- РЕЗУЛЬТАТ 2.
-- Старые операции продолжают ссылаться
-- на прежнюю версию скважины.
SELECT
    d.well_number AS "Скважина",
    f.operation_no AS "Номер операции",
    f.well_key AS "Версия в факте",
    d.status AS "Состояние по версии факта",
    d.is_current AS "Эта версия текущая"

FROM mart.fact_frac_operation AS f

JOIN mart.dim_well AS d
    ON d.well_key = f.well_key

JOIN tmp_demo_well AS chosen
    ON chosen.source_well_id = d.source_well_id

ORDER BY f.operation_no;


-- РЕЗУЛЬТАТ 3.
-- Для события на момент изменения
-- выбирается уже новая версия.
SELECT
    d.well_number AS "Скважина",
    t.change_at AS "Момент нового события",
    d.well_key AS "Версия для нового события",
    d.status AS "Новое состояние"

FROM mart.dim_well AS d

JOIN tmp_demo_well AS chosen
    ON chosen.source_well_id = d.source_well_id

CROSS JOIN tmp_demo_time AS t

WHERE t.change_at >= d.valid_from
  AND t.change_at < d.valid_to;


-- Отменяем только учебные изменения.
-- Результаты SELECT можно сохранить для README.
ROLLBACK;