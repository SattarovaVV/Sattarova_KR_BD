-- =========================================================
-- МИНИ-ВИТРИНА ОПЕРАЦИЙ ГРП
-- PostgreSQL 15
--
-- Одна строка фактов = одна завершённая операция ГРП.
--
-- Состав:
-- 1. mart.dim_well — скважины, история SCD-2.
-- 2. mart.dim_frac_type — типы ГРП.
-- 3. mart.fact_frac_operation — показатели операций.
--
-- =========================================================

SELECT current_database();

BEGIN;

CREATE SCHEMA IF NOT EXISTS mart;


-- Показываем, к какой базе сейчас подключены.
SELECT current_database();

-- Начинаем транзакцию.
-- Изменения будут окончательно сохранены командой COMMIT,
-- которая должна быть дальше в полном скрипте.
BEGIN;

-- Создаём схему mart, если её ещё нет.
-- Схема — пространство для размещения таблиц и других объектов базы.
CREATE SCHEMA IF NOT EXISTS mart;


-- =========================================================
-- 1. ИЗМЕРЕНИЕ «СКВАЖИНА» С ИСТОРИЕЙ SCD-2
-- =========================================================

-- Создаём таблицу dim_well внутри схемы mart.
-- dim — сокращение от dimension, то есть «измерение».
CREATE TABLE mart.dim_well (

    -- Идентификатор конкретной версии скважины.
    -- bigint — целое число большого диапазона.
    -- GENERATED ALWAYS AS IDENTITY — PostgreSQL сам выдаёт номер.
    well_key bigint GENERATED ALWAYS AS IDENTITY

        -- Первичный ключ: значение уникально и не может быть NULL.
        PRIMARY KEY,

    -- Постоянный идентификатор скважины из основной базы.
    -- У разных версий одной скважины он будет одинаковым.
    -- NOT NULL запрещает оставлять поле незаполненным.
    source_well_id uuid NOT NULL,

    -- Номер скважины. text — текстовый тип.
    well_number text NOT NULL,

    -- Назначение: добывающая или нагнетательная.
    purpose text NOT NULL,

    -- Состояние скважины в этой версии.
    status text NOT NULL,

    -- Тип траектории скважины в этой версии.
    trajectory_type text NOT NULL,

    -- Дата и время начала действия версии.
    -- timestamptz — дата и время с учётом часового пояса.
    -- Начальная граница входит в период действия.
    valid_from timestamptz NOT NULL,

    -- Дата и время окончания действия версии.
    -- Конечная граница в период действия уже не входит.
    -- DEFAULT задаёт значение, если при вставке его не указали.
    -- infinity означает, что окончание пока не установлено.
    valid_to timestamptz NOT NULL DEFAULT 'infinity',

    -- Признак текущей версии.
    -- boolean хранит true или false.
    -- По умолчанию новая строка считается текущей.
    is_current boolean NOT NULL DEFAULT true,

    -- Время загрузки строки в витрину.
    -- now() по умолчанию берёт время начала текущей транзакции.
    loaded_at timestamptz NOT NULL DEFAULT now(),

    -- CONSTRAINT задаёт имя ограничению.
    CONSTRAINT uq_dim_well_version

        -- У одной скважины не может быть двух версий
        -- с одинаковым временем начала действия.
        UNIQUE (source_well_id, valid_from),

    CONSTRAINT ck_dim_well_period

        -- Окончание версии должно быть позже её начала.
        CHECK (valid_to > valid_from),

    CONSTRAINT ck_dim_well_current

        -- Согласуем признак текущей версии с её окончанием.
        CHECK (

            -- Если valid_to = infinity, is_current должен быть true.
            -- Если окончание конечное, is_current должен быть false.
            -- ::timestamptz явно задаёт тип значения infinity.
            is_current = (valid_to = 'infinity'::timestamptz)
        )
);


-- Создаём уникальный частичный индекс.
CREATE UNIQUE INDEX uq_dim_well_current

    -- Проверяем уникальность постоянного идентификатора скважины.
    ON mart.dim_well (source_well_id)

    -- Но только среди строк, у которых is_current = true.
    -- Поэтому текущая версия у скважины может быть не более одной.
    -- Исторические версии в этот индекс не входят.
    WHERE is_current;


-- Сохраняем описание таблицы в базе.
-- COMMENT не меняет строки данных.
COMMENT ON TABLE mart.dim_well IS
    'Характеристики скважин с историей изменений SCD-2.';

-- Сохраняем описание ключа версии.
COMMENT ON COLUMN mart.dim_well.well_key IS
    'Ключ конкретной версии скважины.';

-- Сохраняем описание постоянного идентификатора скважины.
COMMENT ON COLUMN mart.dim_well.source_well_id IS
    'Постоянный UUID скважины из public.well.';

-- Описание начала периода действия.
COMMENT ON COLUMN mart.dim_well.valid_from IS
    'Начало действия версии, включается.';

-- Описание окончания периода действия.
COMMENT ON COLUMN mart.dim_well.valid_to IS
    'Конец действия версии, не включается.';

-- Описание признака текущей версии.
COMMENT ON COLUMN mart.dim_well.is_current IS
    'Признак текущей версии.';

-- =========================================================
-- 2. ИЗМЕРЕНИЕ «ТИП ГРП»
-- =========================================================

CREATE TABLE mart.dim_frac_type (

    frac_type_key bigint GENERATED ALWAYS AS IDENTITY
        PRIMARY KEY,

    source_frac_type_id uuid NOT NULL UNIQUE,

    name text NOT NULL,
    description text
);

COMMENT ON TABLE mart.dim_frac_type IS
    'Типы ГРП. Изменения названия и описания обновляются без сохранения истории.';


-- =========================================================
-- 3. ТАБЛИЦА ФАКТОВ
-- =========================================================
-- Создаём таблицу фактов fact_frac_operation в схеме mart.
CREATE TABLE mart.fact_frac_operation (

    -- UUID — тип уникального идентификатора операции.
    -- PRIMARY KEY запрещает NULL и повторение идентификатора.
    -- Поэтому одна операция не сможет попасть в таблицу дважды.
    operation_id uuid PRIMARY KEY,

    -- Ссылка на конкретную версию скважины.
    -- bigint — целое число большого диапазона.
    -- NOT NULL — значение обязательно.
    well_key bigint NOT NULL

        -- Внешний ключ: такой well_key должен существовать
        -- в таблице измерения mart.dim_well.
        REFERENCES mart.dim_well (well_key),

    -- Ключ типа ГРП. Значение обязательно.
    frac_type_key bigint NOT NULL

        -- Внешний ключ: тип должен существовать
        -- в таблице mart.dim_frac_type.
        REFERENCES mart.dim_frac_type (frac_type_key),

    -- Номер операции в пределах скважины.
    -- integer — целочисленный тип.
    operation_no integer NOT NULL

        -- Номер должен быть положительным: 1, 2, 3 и так далее.
        CHECK (operation_no > 0),

    -- Вид ГРП хранится текстом и обязательно заполняется.
    frac_kind text NOT NULL

        -- IN разрешает только два перечисленных значения.
        CHECK (frac_kind IN ('обычный', 'многостадийный')),

    -- Дата и время регистрации операции.
    -- timestamptz — дата и время с учётом часового пояса.
    registered_at timestamptz NOT NULL,

    -- Плановое начало операции. Обязательное значение.
    planned_start timestamptz NOT NULL,

    -- Плановое окончание операции. Обязательное значение.
    planned_end timestamptz NOT NULL,

    -- Фактическое начало.
    -- Нет NOT NULL, поэтому неизвестную дату можно оставить NULL.
    actual_start timestamptz,

    -- Фактическое окончание. Также допускается NULL.
    actual_end timestamptz,

    -- Момент времени, по которому загрузочный скрипт выбирает
    -- подходящую историческую версию скважины.
    -- В твоём скрипте это окончание операции,
    -- а при неполных фактических датах — дата регистрации.
    well_version_at timestamptz NOT NULL,

    -- Количество стадий операции. Обязательно заполняется.
    stage_count integer NOT NULL

        -- Отрицательное количество стадий запрещено.
        -- Ноль допускается.
        CHECK (stage_count >= 0),

    -- Плановая длительность в часах.
    -- numeric(20,6): всего до 20 цифр, из них 6 после запятой.
    planned_duration_hours numeric(20,6) NOT NULL

        -- Плановая длительность должна быть больше нуля.
        CHECK (planned_duration_hours > 0),

    -- Фактическая длительность в часах.
    -- Допускается NULL, если её невозможно определить.
    actual_duration_hours numeric(20,6)

        -- Заполненная длительность не может быть отрицательной.
        CHECK (actual_duration_hours >= 0),

    -- Общий плановый объём жидкости по операции, м³.
    -- numeric(20,3): всего до 20 цифр, из них 3 после запятой.
    planned_fluid_volume_m3 numeric(20,3)

        -- Запрещаем отрицательный объём.
        -- NULL этим ограничением не запрещается.
        CHECK (planned_fluid_volume_m3 >= 0),

    -- Общий фактический объём жидкости по операции, м³.
    actual_fluid_volume_m3 numeric(20,3)

        -- Фактический объём может быть нулевым или положительным.
        -- Неизвестное значение может остаться NULL.
        CHECK (actual_fluid_volume_m3 >= 0),

    -- Общая плановая масса проппанта по операции, кг.
    planned_proppant_mass_kg numeric(20,3)

        -- Отрицательная масса запрещена.
        CHECK (planned_proppant_mass_kg >= 0),

    -- Общая фактическая масса проппанта по операции, кг.
    actual_proppant_mass_kg numeric(20,3)

        -- Отрицательная масса запрещена.
        CHECK (actual_proppant_mass_kg >= 0),

    -- Время загрузки строки в витрину.
    -- Если значение не передано, DEFAULT now() подставит
    -- время начала текущей транзакции.
    loaded_at timestamptz NOT NULL DEFAULT now(),

    -- CONSTRAINT задаёт имя ограничению.
    CONSTRAINT ck_fact_frac_plan

        -- Плановое окончание должно быть позже начала.
        CHECK (planned_end > planned_start),

    -- Ограничение для согласованности фактических дат и длительности.
    CONSTRAINT ck_fact_frac_actual

        -- Допускаем один из двух вариантов ниже.
        CHECK (

            -- Вариант 1: фактические показатели неизвестны.
            (
                -- Начало не заполнено.
                actual_start IS NULL

                -- Окончание тоже не заполнено.
                AND actual_end IS NULL

                -- Длительность также не заполнена.
                AND actual_duration_hours IS NULL
            )

            -- OR означает, что допустим первый ИЛИ второй вариант.
            OR

            -- Вариант 2: фактические показатели заполнены.
            (
                -- Есть фактическое начало.
                actual_start IS NOT NULL

                -- Есть фактическое окончание.
                AND actual_end IS NOT NULL

                -- Окончание не раньше начала.
                AND actual_end >= actual_start

                -- Фактическая длительность тоже указана.
                AND actual_duration_hours IS NOT NULL
            )

        )

-- Заканчиваем описание таблицы.
);

-- Сохраняем описание назначения таблицы в базе.
-- Этот комментарий можно посмотреть в свойствах таблицы.
COMMENT ON TABLE mart.fact_frac_operation IS
    'Одна строка на завершённую операцию ГРП: длительность, расход материалов и количество стадий.';


-- =========================================================
-- 4. ПОДГОТОВКА ЗАГРУЗКИ
-- =========================================================
-- BEGIN;
-- При последующих загрузках выполнять разделы 4–8
-- в одной транзакции: BEGIN; ... COMMIT;
--
-- Блокировка предотвращает одновременное изменение
-- витрины двумя загрузками.

LOCK TABLE
    mart.dim_well,
    mart.dim_frac_type,
    mart.fact_frac_operation
IN SHARE ROW EXCLUSIVE MODE;


-- Одно время для всех изменений текущей загрузки.
CREATE TEMP TABLE tmp_load_context
ON COMMIT DROP
AS
SELECT clock_timestamp() AS load_at;


-- Снимок характеристик скважин из источника.
CREATE TEMP TABLE tmp_well_source
ON COMMIT DROP
AS
SELECT
    id AS source_well_id,
    well_number,
    purpose,
    status,
    trajectory_type
FROM public.well;


-- =========================================================
-- 5. ЗАГРУЗКА СКВАЖИН: SCD-2
-- =========================================================

-- Если характеристики изменились,
-- закрываем прежнюю текущую версию.

UPDATE mart.dim_well AS d

SET
    valid_to = c.load_at,
    is_current = false

FROM tmp_well_source AS s

CROSS JOIN tmp_load_context AS c

WHERE d.source_well_id = s.source_well_id

  AND d.is_current

  AND ROW(
      d.well_number,
      d.purpose,
      d.status,
      d.trajectory_type
  ) IS DISTINCT FROM ROW(
      s.well_number,
      s.purpose,
      s.status,
      s.trajectory_type
  );


-- Добавляем версию:
-- либо для новой скважины,
-- либо после закрытия изменившейся версии.
--
-- Неизменившиеся скважины новую версию не получают.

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
    s.source_well_id,
    s.well_number,
    s.purpose,
    s.status,
    s.trajectory_type,

    CASE
        WHEN EXISTS (
            SELECT 1
            FROM mart.dim_well AS previous
            WHERE previous.source_well_id = s.source_well_id
        )
        THEN c.load_at

        -- В источнике нет дат прежних изменений.
        -- Первая известная версия служит начальным срезом
        -- для загрузки ранее проведённых операций.
        -- Это не восстановленная история скважины.
        ELSE '-infinity'::timestamptz

    END AS valid_from,

    'infinity'::timestamptz,
    true,
    c.load_at

FROM tmp_well_source AS s

CROSS JOIN tmp_load_context AS c

WHERE NOT EXISTS (
    SELECT 1
    FROM mart.dim_well AS current_version
    WHERE current_version.source_well_id = s.source_well_id
      AND current_version.is_current
);


-- =========================================================
-- 6. ЗАГРУЗКА ТИПОВ ГРП
-- =========================================================

-- Для этого измерения историю не сохраняем.
-- Существующие названия и описания обновляем на месте.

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


-- =========================================================
-- 7. РАСЧЁТ ПОКАЗАТЕЛЕЙ ОПЕРАЦИЙ
-- =========================================================

-- Создаём временную таблицу для подготовленных показателей.
CREATE TEMP TABLE tmp_operation_source

-- После COMMIT временная таблица автоматически удалится.
ON COMMIT DROP

-- Заполняем таблицу результатом запроса ниже.
AS

WITH completed_operations AS (

    -- Выбираем все столбцы только завершённых операций.
    SELECT *
    FROM public.frac_operation
    WHERE status = 'завершена'
),

stage_summary AS (

    -- Для каждой операции считаем стадии
    -- и определяем фактические границы работ.
    SELECT
        o.id AS operation_id,

        -- DISTINCT позволяет посчитать каждую стадию один раз,
        -- даже если к ней присоединено несколько этапов.
        -- ::integer переводит результат в целочисленный тип.
        COUNT(DISTINCT s.id)::integer AS stage_count,

        -- Проверяем два условия:
        -- 1. У операции есть хотя бы одна стадия.
        -- 2. У каждой заведённой стадии есть хотя бы один этап.
        COUNT(DISTINCT s.id) > 0
            AND COUNT(*) = COUNT(ss.id)
            AS structure_complete,

        -- COUNT(*) считает все строки после соединения.
        -- COUNT(столбец) считает только заполненные значения.
        -- Если начала и окончания заполнены во всех строках,
        -- берём самое раннее начало этапа.
        CASE
            WHEN COUNT(*) = COUNT(ss.actual_start)
             AND COUNT(*) = COUNT(ss.actual_end)
            THEN MIN(ss.actual_start)

            -- Если условие не выполнено, возвращается NULL.
        END AS actual_start,

        -- При тех же условиях берём самое позднее окончание.
        CASE
            WHEN COUNT(*) = COUNT(ss.actual_start)
             AND COUNT(*) = COUNT(ss.actual_end)
            THEN MAX(ss.actual_end)
        END AS actual_end

    FROM completed_operations AS o

    -- LEFT JOIN сохраняет операцию даже без стадий.
    LEFT JOIN public.frac_stage AS s
        ON s.operation_id = o.id

    -- Сохраняет стадию даже без этапов.
    -- Тогда ss.id и даты этапа будут NULL.
    LEFT JOIN public.stage_step AS ss
        ON ss.stage_id = s.id

    -- Получаем одну строку итогов на каждую операцию.
    GROUP BY o.id
),

fluid_totals AS (

    -- Считаем жидкости отдельно от проппантов,
    -- чтобы соединения ресурсов не создавали повторений.
    SELECT
        s.operation_id,

        -- Если плановый объём заполнен во всех записях,
        -- суммируем его по всей операции.
        CASE
            WHEN COUNT(*) = COUNT(fi.planned_volume_m3)
            THEN SUM(fi.planned_volume_m3)
        END AS planned_volume_m3,

        -- Фактический объём суммируем только при полном заполнении.
        -- Иначе возвращаем NULL, а не неполную сумму.
        CASE
            WHEN COUNT(*) = COUNT(fi.actual_volume_m3)
            THEN SUM(fi.actual_volume_m3)
        END AS actual_volume_m3

    FROM completed_operations AS o

    -- Переходим от операции к её стадиям.
    JOIN public.frac_stage AS s
        ON s.operation_id = o.id

    -- От стадий — к этапам.
    JOIN public.stage_step AS ss
        ON ss.stage_id = s.id

    -- От этапов — к записям о закачке жидкостей.
    JOIN public.fluid_injection AS fi
        ON fi.step_id = ss.id

    -- Складываем объёмы отдельно для каждой операции.
    GROUP BY s.operation_id
),

proppant_totals AS (

    -- Аналогично рассчитываем массу проппанта по операциям.
    SELECT
        s.operation_id,

        -- Суммируем плановую массу при заполненных значениях.
        CASE
            WHEN COUNT(*) = COUNT(pu.planned_mass_kg)
            THEN SUM(pu.planned_mass_kg)
        END AS planned_mass_kg,

        -- Если хотя бы одна фактическая масса неизвестна,
        -- общий фактический расход оставляем NULL.
        CASE
            WHEN COUNT(*) = COUNT(pu.actual_mass_kg)
            THEN SUM(pu.actual_mass_kg)
        END AS actual_mass_kg

    FROM completed_operations AS o

    -- Находим стадии операции.
    JOIN public.frac_stage AS s
        ON s.operation_id = o.id

    -- Находим этапы стадий.
    JOIN public.stage_step AS ss
        ON ss.stage_id = s.id

    -- Получаем записи о расходе проппанта.
    JOIN public.proppant_usage AS pu
        ON pu.step_id = ss.id

    -- Складываем массы отдельно для каждой операции.
    GROUP BY s.operation_id
)

-- Собираем рассчитанные показатели в итоговую строку операции.
SELECT
    o.id AS operation_id,

    -- Исходные идентификаторы скважины и типа ГРП из public.
    -- При загрузке фактов по ним будут найдены ключи измерений.
    o.well_id AS source_well_id,
    o.frac_type_id AS source_frac_type_id,

    -- Основные сведения об операции.
    o.operation_no,
    o.frac_kind,
    o.registered_at,

    -- Плановые даты из исходной таблицы операций.
    o.planned_start,
    o.planned_end,

    -- Фактические даты, рассчитанные по этапам.
    a.actual_start,
    a.actual_end,

    -- COALESCE выбирает первое значение, которое не равно NULL.
    -- Для выбора версии скважины используем окончание операции.
    -- Если оно неизвестно — дату регистрации операции.
    COALESCE(a.actual_end, o.registered_at)
        AS well_version_at,

    -- Рассчитанное количество стадий.
    a.stage_count,

    -- Вычитаем плановое начало из окончания.
    -- EXTRACT(EPOCH FROM ...) переводит интервал в секунды.
    -- Деление на 3600 переводит секунды в часы.
    EXTRACT(
        EPOCH FROM (o.planned_end - o.planned_start)
    ) / 3600 AS planned_duration_hours,

    -- Аналогично рассчитываем фактическую длительность.
    -- Если фактические даты NULL, длительность тоже будет NULL.
    EXTRACT(
        EPOCH FROM (a.actual_end - a.actual_start)
    ) / 3600 AS actual_duration_hours,

    -- Плановый объём жидкости.
    -- Если структура операции неполная, возвращаем NULL.
    CASE WHEN a.structure_complete THEN
        CASE
            -- По принятому правилу: если структура полная,
            -- но записей о жидкости нет, считаем объём равным 0.
            WHEN fl.operation_id IS NULL THEN 0

            -- Если записи есть, берём рассчитанный итог.
            ELSE fl.planned_volume_m3
        END
    END AS planned_fluid_volume_m3,

    -- Фактический объём жидкости.
    CASE WHEN a.structure_complete THEN
        CASE
            -- Нет записей о жидкости — 0.
            WHEN fl.operation_id IS NULL THEN 0

            -- Записи есть — берём итог, который может быть NULL,
            -- если хотя бы один фактический объём неизвестен.
            ELSE fl.actual_volume_m3
        END
    END AS actual_fluid_volume_m3,

    -- Плановая масса проппанта.
    CASE WHEN a.structure_complete THEN
        CASE
            -- При полной структуре отсутствие записей
            -- о проппанте принимаем за нулевой расход.
            WHEN pr.operation_id IS NULL THEN 0

            ELSE pr.planned_mass_kg
        END
    END AS planned_proppant_mass_kg,

    -- Фактическая масса проппанта.
    CASE WHEN a.structure_complete THEN
        CASE
            WHEN pr.operation_id IS NULL THEN 0

            -- Неизвестный фактический итог сохраняется как NULL.
            ELSE pr.actual_mass_kg
        END
    END AS actual_proppant_mass_kg

FROM completed_operations AS o

-- Присоединяем количество стадий, проверку структуры и даты.
JOIN stage_summary AS a
    ON a.operation_id = o.id

-- Присоединяем итоги по жидкостям.
-- LEFT JOIN сохраняет операцию, даже если записей о жидкости нет.
LEFT JOIN fluid_totals AS fl
    ON fl.operation_id = o.id

-- Присоединяем итоги по проппанту.
-- Операция без записей о проппанте также сохраняется.
LEFT JOIN proppant_totals AS pr
    ON pr.operation_id = o.id;
-- =========================================================
-- 8. ЗАГРУЗКА ТАБЛИЦЫ ФАКТОВ
-- =========================================================

-- Если исходную операцию удалили или перевели
-- из «завершена» в другой статус, исключаем её из витрины.
-- Удаляются только строки mart, не public.

DELETE FROM mart.fact_frac_operation AS f

WHERE NOT EXISTS (
    SELECT 1
    FROM tmp_operation_source AS s
    WHERE s.operation_id = f.operation_id
);


INSERT INTO mart.fact_frac_operation (
    operation_id,
    well_key,
    frac_type_key,
    operation_no,
    frac_kind,
    registered_at,
    planned_start,
    planned_end,
    actual_start,
    actual_end,
    well_version_at,
    stage_count,
    planned_duration_hours,
    actual_duration_hours,
    planned_fluid_volume_m3,
    actual_fluid_volume_m3,
    planned_proppant_mass_kg,
    actual_proppant_mass_kg,
    loaded_at
)

SELECT
    s.operation_id,
    w.well_key,
    ft.frac_type_key,
    s.operation_no,
    s.frac_kind,
    s.registered_at,
    s.planned_start,
    s.planned_end,
    s.actual_start,
    s.actual_end,
    s.well_version_at,
    s.stage_count,
    s.planned_duration_hours,
    s.actual_duration_hours,
    s.planned_fluid_volume_m3,
    s.actual_fluid_volume_m3,
    s.planned_proppant_mass_kg,
    s.actual_proppant_mass_kg,
    c.load_at

FROM tmp_operation_source AS s

-- Выбираем версию, действовавшую в нужный момент,
-- а не просто последнюю текущую версию.
JOIN mart.dim_well AS w
    ON w.source_well_id = s.source_well_id
   AND s.well_version_at >= w.valid_from
   AND s.well_version_at < w.valid_to

JOIN mart.dim_frac_type AS ft
    ON ft.source_frac_type_id = s.source_frac_type_id

CROSS JOIN tmp_load_context AS c

WHERE true

-- Повторная загрузка обновляет операцию,
-- не создавая вторую строку с тем же UUID.
ON CONFLICT (operation_id)
DO UPDATE SET
    well_key = EXCLUDED.well_key,
    frac_type_key = EXCLUDED.frac_type_key,
    operation_no = EXCLUDED.operation_no,
    frac_kind = EXCLUDED.frac_kind,
    registered_at = EXCLUDED.registered_at,
    planned_start = EXCLUDED.planned_start,
    planned_end = EXCLUDED.planned_end,
    actual_start = EXCLUDED.actual_start,
    actual_end = EXCLUDED.actual_end,
    well_version_at = EXCLUDED.well_version_at,
    stage_count = EXCLUDED.stage_count,
    planned_duration_hours = EXCLUDED.planned_duration_hours,
    actual_duration_hours = EXCLUDED.actual_duration_hours,
    planned_fluid_volume_m3 = EXCLUDED.planned_fluid_volume_m3,
    actual_fluid_volume_m3 = EXCLUDED.actual_fluid_volume_m3,
    planned_proppant_mass_kg = EXCLUDED.planned_proppant_mass_kg,
    actual_proppant_mass_kg = EXCLUDED.actual_proppant_mass_kg,
    loaded_at = EXCLUDED.loaded_at;


-- Проверяем, что все операции получили ссылки на измерения.
DO $check$
BEGIN

    IF (
        SELECT COUNT(*)
        FROM mart.fact_frac_operation
    ) <> (
        SELECT COUNT(*)
        FROM tmp_operation_source
    ) THEN

        RAISE EXCEPTION
            'Не все операции сопоставлены с измерениями. Проверьте периоды dim_well.';

    END IF;

END;
$check$;

COMMIT;


-- =========================================================
-- 9. ПРОСМОТР РЕЗУЛЬТАТОВ
-- =========================================================

SELECT
    'dim_well' AS table_name,
    COUNT(*) AS row_count
FROM mart.dim_well

UNION ALL

SELECT
    'dim_frac_type',
    COUNT(*)
FROM mart.dim_frac_type

UNION ALL

SELECT
    'fact_frac_operation',
    COUNT(*)
FROM mart.fact_frac_operation;


-- Детальные показатели операций.
SELECT
    w.well_number AS "Скважина",
    w.purpose AS "Назначение",

    f.operation_no AS "Номер операции",
    f.frac_kind AS "Вид ГРП",
    t.name AS "Тип ГРП",

    f.actual_start AS "Фактическое начало",
    f.actual_end AS "Фактическое окончание",

    f.stage_count AS "Количество стадий",

    ROUND(f.planned_duration_hours, 2)
        AS "Плановая длительность, ч",

    ROUND(f.actual_duration_hours, 2)
        AS "Фактическая длительность, ч",

    ROUND(
        f.actual_duration_hours - f.planned_duration_hours,
        2
    ) AS "Длительность: факт минус план, ч",

    f.planned_fluid_volume_m3 AS "Жидкость: план, м³",
    f.actual_fluid_volume_m3 AS "Жидкость: факт, м³",

    f.planned_proppant_mass_kg AS "Проппант: план, кг",
    f.actual_proppant_mass_kg AS "Проппант: факт, кг"

FROM mart.fact_frac_operation AS f

JOIN mart.dim_well AS w
    ON w.well_key = f.well_key

JOIN mart.dim_frac_type AS t
    ON t.frac_type_key = f.frac_type_key

ORDER BY
    w.well_number,
    f.operation_no;

-- COMMIT;