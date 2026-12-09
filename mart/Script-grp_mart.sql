-- Мини-витрина по Кимбаллу.
-- PostgreSQL 15. База grp_course_1.
-- Одна строка фактов — одна завершённая операция ГРП.

SELECT current_database();


-- =========================================================
-- 1. СОЗДАНИЕ ТАБЛИЦ
-- =========================================================

BEGIN;

CREATE SCHEMA IF NOT EXISTS mart;


-- Измерение «Скважина».
-- Каждая историческая версия получает свой well_key.

CREATE TABLE mart.dim_well (
    well_key bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,

    source_well_id uuid NOT NULL,
    well_number text NOT NULL,
    purpose text NOT NULL,
    status text NOT NULL,
    trajectory_type text NOT NULL,

    valid_from timestamptz NOT NULL,
    valid_to timestamptz NOT NULL DEFAULT 'infinity',
    is_current boolean NOT NULL DEFAULT true,

    loaded_at timestamptz NOT NULL DEFAULT now(),

    UNIQUE (source_well_id, valid_from),

    CHECK (valid_to > valid_from),

    CHECK (
        is_current = (valid_to = 'infinity'::timestamptz)
    )
);

-- У каждой скважины только одна текущая версия.
-- Запрет иметь две текущие скважины (то есть с одинаковым id)

CREATE UNIQUE INDEX uq_dim_well_current
    ON mart.dim_well (source_well_id)
    WHERE is_current;


-- Измерение «Тип ГРП».
-- Для него историю изменений не сохраняем.

CREATE TABLE mart.dim_frac_type (
    frac_type_key bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,

    source_frac_type_id uuid NOT NULL UNIQUE,

    name text NOT NULL,
    description text
);


-- Таблица фактов ссылается на измерения.

CREATE TABLE mart.fact_frac_operation (
    operation_id uuid PRIMARY KEY,

    well_key bigint NOT NULL
        REFERENCES mart.dim_well (well_key),

    frac_type_key bigint NOT NULL
        REFERENCES mart.dim_frac_type (frac_type_key),

    operation_no integer NOT NULL
        CHECK (operation_no > 0),

    frac_kind text NOT NULL,

    -- Момент, на который выбирается версия скважины.
    well_version_at timestamptz NOT NULL,

    stage_count integer NOT NULL
        CHECK (stage_count >= 0),

    planned_duration_hours numeric(20,6) NOT NULL
        CHECK (planned_duration_hours > 0),

    actual_duration_hours numeric(20,6)
        CHECK (actual_duration_hours >= 0)
);

COMMIT;

update public.well set  well_number
VALUES ('200') 
where id = 'c2f2e420-75aa-444d-b259-405d3baf164f'

-- =========================================================
-- 2. ЗАГРУЗКА ИЗМЕРЕНИЙ И ФАКТОВ
-- =========================================================

-- Для обновления витрины повторять весь раздел 2 целиком.

BEGIN;


-- Создаём временную таблицу для хранения времени загрузки.
CREATE TEMP TABLE tmp_load_time

ON COMMIT DROP

AS

SELECT clock_timestamp() AS load_at;



-- Обновляем измерение скважин; d — его короткое обозначение.
UPDATE mart.dim_well AS d

-- Указываем, какие поля нужно изменить.
SET

    -- Старая версия заканчивает действовать в момент загрузки.
    valid_to = t.load_at,

    -- Старая версия больше не является текущей.
    is_current = false

-- Берём текущие сведения о скважинах из основной базы.
FROM public.well AS w

-- Присоединяем к каждой скважине одно время из временной таблицы.
CROSS JOIN tmp_load_time AS t

-- Сопоставляем одну и ту же скважину по её постоянному UUID.
WHERE d.source_well_id = w.id

  -- Рассматриваем только текущую версию в измерении.
  AND d.is_current

  -- Собираем характеристики из витрины для сравнения.
  AND ROW(

      -- Номер скважины, сохранённый в витрине.
      d.well_number,

      -- Назначение скважины, сохранённое в витрине.
      d.purpose,

      -- Состояние скважины, сохранённое в витрине.
      d.status,

      -- Тип траектории, сохранённый в витрине.
      d.trajectory_type

  -- Проверяем, отличается ли хотя бы одна характеристика.
  -- IS DISTINCT FROM также корректно сравнивает NULL.
  ) IS DISTINCT FROM ROW(

      -- Текущий номер скважины в основной базе.
      w.well_number,

      -- Текущее назначение скважины в основной базе.
      w.purpose,

      -- Текущее состояние скважины в основной базе.
      w.status,

      -- Текущий тип траектории в основной базе.
      w.trajectory_type

  -- Заканчиваем сравнение и команду UPDATE.
  );


-- Добавляем новые строки версий в измерение скважин.
INSERT INTO mart.dim_well (

    -- Столбец для постоянного UUID скважины.
    source_well_id,

    -- Столбец для номера скважины.
    well_number,

    -- Столбец для назначения скважины.
    purpose,

    -- Столбец для состояния скважины.
    status,

    -- Столбец для типа траектории.
    trajectory_type,

    -- Столбец для начала действия версии.
    valid_from

-- Заканчиваем список заполняемых столбцов.
)

-- Получаем значения для вставки в указанном выше порядке.
SELECT

    -- Записываем постоянный UUID из основной базы.
    w.id,

    -- Записываем текущий номер скважины.
    w.well_number,

    -- Записываем текущее назначение скважины.
    w.purpose,

    -- Записываем текущее состояние скважины.
    w.status,

    -- Записываем текущий тип траектории.
    w.trajectory_type,

    -- Выбираем начало действия добавляемой версии.
    CASE

        -- Проверяем, существовала ли любая версия этой скважины.
        WHEN EXISTS (

            -- Для EXISTS важно наличие строки, а не её содержимое.
            SELECT 1

            -- Ищем среди всех версий измерения.
            FROM mart.dim_well AS previous

            -- Ищем версии именно рассматриваемой скважины.
            WHERE previous.source_well_id = w.id

        -- Заканчиваем внутренний запрос проверки.
        )

        -- Если версия уже была, новая начинается сейчас.
        THEN t.load_at

        -- Если версий ещё не было, задаём условную начальную границу.
        -- ::timestamptz приводит значение к типу даты и времени.
        ELSE '-infinity'::timestamptz

    -- Заканчиваем выбор значения для valid_from.
    END

-- Берём текущие характеристики скважин из основной базы.
FROM public.well AS w

-- Присоединяем то же время, которое использовалось в UPDATE.
CROSS JOIN tmp_load_time AS t

-- Добавляем версию, только если текущая версия отсутствует.
WHERE NOT EXISTS (

    -- Проверяем наличие подходящей строки.
    SELECT 1

    -- Ищем в измерении скважин.
    FROM mart.dim_well AS current_version

    -- Ищем версии именно рассматриваемой скважины.
    WHERE current_version.source_well_id = w.id

      -- Проверяем наличие именно текущей версии.
      AND current_version.is_current

-- Заканчиваем проверку и команду INSERT.
);

-- well_key создаётся автоматически.
-- valid_to получает DEFAULT 'infinity'.
-- is_current получает DEFAULT true.
-- loaded_at получает DEFAULT now().
commit;


INSERT INTO mart.dim_frac_type (
    source_frac_type_id,
    name,
    description
)
SELECT
    id,
    name,
    description
FROM public.frac_type
WHERE true

ON CONFLICT (source_frac_type_id)
DO UPDATE SET
    name = EXCLUDED.name,
    description = EXCLUDED.description;


-- Рассчитываем количество стадий
-- и фактические границы операций.

WITH operation_actual AS (
    SELECT
        s.operation_id,

        COUNT(DISTINCT s.id)::integer AS stage_count,

        CASE
            WHEN COUNT(*) = COUNT(ss.actual_start)
             AND COUNT(*) = COUNT(ss.actual_end)
            THEN MIN(ss.actual_start)
        END AS actual_start,

        CASE
            WHEN COUNT(*) = COUNT(ss.actual_start)
             AND COUNT(*) = COUNT(ss.actual_end)
            THEN MAX(ss.actual_end)
        END AS actual_end

    FROM public.frac_stage AS s

    LEFT JOIN public.stage_step AS ss
        ON ss.stage_id = s.id

    GROUP BY s.operation_id
)

-- Загружаем факты только по завершённым операциям.

INSERT INTO mart.fact_frac_operation (
    operation_id,
    well_key,
    frac_type_key,
    operation_no,
    frac_kind,
    well_version_at,
    stage_count,
    planned_duration_hours,
    actual_duration_hours
)
SELECT
    o.id,
    w.well_key,
    ft.frac_type_key,
    o.operation_no,
    o.frac_kind,

    -- Если фактические даты неполные,
    -- используем дату регистрации для выбора версии.
    COALESCE(a.actual_end, o.registered_at),

    COALESCE(a.stage_count, 0),
-- рассчитывает плановую продолжительность операции в часах
    EXTRACT(
        EPOCH FROM (o.planned_end - o.planned_start)
    ) / 3600,

    EXTRACT(
        EPOCH FROM (a.actual_end - a.actual_start)
    ) / 3600

FROM public.frac_operation AS o

LEFT JOIN operation_actual AS a
    ON a.operation_id = o.id

-- Выбираем версию скважины,
-- действовавшую на нужный момент времени.
JOIN mart.dim_well AS w
    ON w.source_well_id = o.well_id
-- COALESCE возвращает первое значение, которое не равно NULL, проверяя слева направо.
   AND COALESCE(a.actual_end, o.registered_at)
       >= w.valid_from

   AND COALESCE(a.actual_end, o.registered_at)
       < w.valid_to

JOIN mart.dim_frac_type AS ft
    ON ft.source_frac_type_id = o.frac_type_id

WHERE o.status = 'завершена'

ON CONFLICT (operation_id) DO NOTHING;

-- Повторная загрузка добавляет новые операции.
-- Уже загруженные факты не переписываются.

COMMIT;


-- =========================================================
-- 3. ПРОСМОТР ВИТРИНЫ
-- =========================================================

SELECT
    w.well_number AS "Скважина",
    f.operation_no AS "Операция",
    ft.name AS "Тип ГРП",

    f.stage_count AS "Количество стадий",

    ROUND(
        f.planned_duration_hours, 2
    ) AS "Плановая длительность, ч",

    ROUND(
        f.actual_duration_hours, 2
    ) AS "Фактическая длительность, ч"

FROM mart.fact_frac_operation AS f

JOIN mart.dim_well AS w
    ON w.well_key = f.well_key

JOIN mart.dim_frac_type AS ft
    ON ft.frac_type_key = f.frac_type_key

ORDER BY
    w.well_number,
    f.operation_no;

