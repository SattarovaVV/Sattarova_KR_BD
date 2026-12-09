-- Пять бизнес-запросов курсовой работы.
-- PostgreSQL 15. База grp_course_1. Схема public.
-- Каждый раздел выполняется отдельно целиком, от WITH/SELECT до ;.
-- Запросы читают данные.
-- Требования: коррелированный подзапрос — запрос 1;
-- CTE (WITH) — запросы 2–5; оконная функция — запросы 4 и 5.

SELECT current_database();

-- =========================================================
-- 1. ИСТОРИЯ ОПЕРАЦИЙ ГРП
-- =========================================================
-- Какие операции ГРП зарегистрированы на выбранной скважине
-- за период и каковы их статусы?


update public.well set  well_number
VALUES ('200') 
where id = 'c2f2e420-75aa-444d-b259-405d3baf164f'


SELECT
    w.well_number AS "Скважина",
    o.operation_no AS "Номер операции",
    o.frac_kind AS "Вид ГРП",
    ft.name AS "Тип ГРП",
    f.code AS "Пласт",
    o.registered_at AS "Зарегистрирована",
    o.status AS "Статус",

    -- Коррелированный подзапрос обращается к o.id внешнего запроса.
    (
        SELECT COUNT(*)
        FROM public.frac_stage AS s
        WHERE s.operation_id = o.id
    ) AS "Количество стадий"

FROM public.frac_operation AS o
JOIN public.well AS w ON w.id = o.well_id
JOIN public.frac_type AS ft ON ft.id = o.frac_type_id
JOIN public.formation AS f ON f.id = o.formation_id

-- Здесь указываем скважину и период регистрации.
-- Нижняя граница включается, верхняя не включается.
WHERE w.well_number = '101'
  AND o.registered_at >= TIMESTAMPTZ '2026-01-01 00:00:00+05:00'
  AND o.registered_at <  TIMESTAMPTZ '2027-01-01 00:00:00+05:00'
ORDER BY o.registered_at, o.operation_no;

-- =========================================================
-- 2. ОТКЛОНЕНИЕ ПРОДОЛЖИТЕЛЬНОСТИ ОПЕРАЦИЙ
-- =========================================================
-- На сколько фактическая продолжительность завершённых
-- операций ГРП отличается от плановой?

WITH operation_actual AS (
    -- CTE: определяем фактическое начало и окончание завершенных операций.
    -- не позволят считать операцию полностью зарегистрированной.
    SELECT
        s.operation_id,
        MIN(ss.actual_start) AS actual_start,
        MAX(ss.actual_end) AS actual_end
    FROM public.frac_stage AS s
    -- LEFT JOIN сохраняет даже стадию, у которой нет этапов.
    LEFT JOIN public.stage_step AS ss ON ss.stage_id = s.id
    GROUP BY s.operation_id
    -- HAVING проверяет уже сформированные группы.
    -- COUNT(*) считает все строки группы.
    -- COUNT(ss.actual_start) считает только заполненные начала.
    -- Равенство означает, что начало заполнено во всех строках.
    HAVING COUNT(*) = COUNT(ss.actual_start)
       AND COUNT(*) = COUNT(ss.actual_end)
),
-- рассчитываем плановую и фактическую длительность в секундах.
durations AS (
    SELECT
        w.well_number,
        o.operation_no,
        o.frac_kind,
        ft.name AS frac_type_name,
        o.planned_start,
        o.planned_end,
        a.actual_start,
        a.actual_end,       
        -- Вычитаем плановое начало из планового окончания.
        -- Получаем интервал времени.
        -- EXTRACT(EPOCH FROM ...) переводит интервал в секунды.
        EXTRACT(EPOCH FROM (o.planned_end - o.planned_start))
            AS planned_seconds,
        EXTRACT(EPOCH FROM (a.actual_end - a.actual_start))
            AS actual_seconds
    FROM public.frac_operation AS o
    JOIN public.well AS w ON w.id = o.well_id
    JOIN public.frac_type AS ft ON ft.id = o.frac_type_id
    LEFT JOIN operation_actual AS a ON a.operation_id = o.id
    WHERE o.status = 'завершена'
)
SELECT
    well_number AS "Скважина",
    operation_no AS "Номер операции",
    frac_kind AS "Вид ГРП",
    frac_type_name AS "Тип ГРП",
    planned_start AS "Плановое начало",
    planned_end AS "Плановое окончание",
    actual_start AS "Фактическое начало",
    actual_end AS "Фактическое окончание",
    ROUND(planned_seconds / 3600, 2) AS "Плановая длительность, ч",
    ROUND(actual_seconds / 3600, 2) AS "Фактическая длительность, ч",
    ROUND((actual_seconds - planned_seconds) / 3600, 2)
        AS "Отклонение длительности, ч",
    ROUND(
        (actual_seconds - planned_seconds)
        / NULLIF(planned_seconds, 0) * 100,
        2
    ) AS "Отклонение длительности, %",
     -- CASE позволяет выбрать текст по условию.
    CASE
        WHEN actual_seconds IS NULL THEN 'Неполные фактические даты'
        ELSE 'Фактические даты заполнены'
    END AS "Проверка данных"
FROM durations
ORDER BY well_number, operation_no;

-- Длительность включает перерывы между этапами.
-- Отклонение = факт минус план: плюс — дольше, минус — быстрее.
-- При неполных датах факт и отклонение остаются NULL.

-- =========================================================
-- 3. ПРОЕКТНЫЕ И ОЦЕНЁННЫЕ ПАРАМЕТРЫ ТРЕЩИН
-- =========================================================

-- Насколько оценённые параметры трещин соответствуют проектным
-- по стадиям выбранной операции ГРП?

WITH parameters AS (

    SELECT
        '103'::text AS well_number,
        1::integer AS operation_no
)

SELECT
    w.well_number AS "Скважина",
    o.operation_no AS "Номер операции",
    o.status AS "Статус операции",
    o.frac_kind AS "Вид ГРП",
    ft.name AS "Тип ГРП",

    f.code AS "Пласт",
    f.reservoir_type AS "Тип коллектора",

    s.stage_no AS "Номер стадии",
    s.md_start_m AS "Начало интервала, м MD",
    s.md_end_m AS "Конец интервала, м MD",

    s.planned_half_length_m AS "Полудлина: проект, м",
    s.estimated_half_length_m AS "Полудлина: оценка, м",

    ROUND(
        s.estimated_half_length_m - s.planned_half_length_m,
        3
    ) AS "Полудлина: оценка минус проект, м",

    s.planned_height_m AS "Высота: проект, м",
    s.estimated_height_m AS "Высота: оценка, м",

    ROUND(
        s.estimated_height_m - s.planned_height_m,
        3
    ) AS "Высота: оценка минус проект, м",

    s.planned_width_mm AS "Средняя ширина: проект, мм",
    s.estimated_width_mm AS "Средняя ширина: оценка, мм",

    ROUND(
        s.estimated_width_mm - s.planned_width_mm,
        3
    ) AS "Средняя ширина: оценка минус проект, мм",

    s.breakdown_pressure_mpa AS "Давление разрыва на забое, МПа",
    s.closure_pressure_mpa AS "Давление смыкания, МПа"

FROM public.frac_operation AS o

JOIN public.well AS w
    ON w.id = o.well_id

JOIN public.frac_type AS ft
    ON ft.id = o.frac_type_id

JOIN public.formation AS f
    ON f.id = o.formation_id

JOIN public.frac_stage AS s
    ON s.operation_id = o.id
-- CROSS JOIN добавляет параметры к каждой полученной строке.
CROSS JOIN parameters AS p

WHERE w.well_number = p.well_number
  AND o.operation_no = p.operation_no

ORDER BY s.stage_no;

-- =========================================================
-- 4. ПЛАН И ФАКТ ПО ЭТАПАМ ВЫБРАННОЙ СТАДИИ
-- =========================================================

WITH parameters AS (
    -- Входные параметры запроса.
    SELECT
        '109'::text AS well_number,   -- Номер скважины.
        1::integer AS operation_no,   -- Номер операции.
        2::integer AS stage_no        -- Номер стадии.
),

selected_steps AS (
    -- Выбираем этапы указанной стадии и их показатели.
    SELECT
        w.well_number,               -- Скважина.
        o.operation_no,              -- Операция.
        o.status AS operation_status,
        s.stage_no,                  -- Стадия.
        ss.id AS step_id,            -- Идентификатор этапа.
        ss.step_no,                  -- Номер этапа внутри стадии.
        st.name AS step_name,        -- Название типа этапа.
        ss.actual_start,             -- Фактическое начало.
        ss.actual_end,               -- Фактическое окончание.
        ss.planned_slurry_rate_m3_min,    -- Плановый расход смеси.
        ss.actual_avg_slurry_rate_m3_min, -- Средний фактический расход.


        -- Оконная функция COUNT(*) OVER (PARTITION BY s.id)
		-- считает количество этапов отдельно для каждой стадии.
		-- Каждый этап остаётся отдельной строкой, а рядом выводится
		-- общее количество этапов его стадии.
        COUNT(*) OVER (PARTITION BY s.id) AS stage_step_count

    FROM public.frac_operation AS o

    -- Соединяем операцию со скважиной.
    JOIN public.well AS w ON w.id = o.well_id

    -- Получаем стадии операции.
    JOIN public.frac_stage AS s ON s.operation_id = o.id

    -- Получаем этапы каждой стадии.
    JOIN public.stage_step AS ss ON ss.stage_id = s.id

    -- Получаем название типа этапа.
    JOIN public.step_type AS st ON st.id = ss.step_type_id

    -- Добавляем одну строку с входными параметрами.
    CROSS JOIN parameters AS p

    -- Оставляем выбранную скважину, операцию и стадию.
    WHERE w.well_number = p.well_number
      AND o.operation_no = p.operation_no
      AND s.stage_no = p.stage_no
),

material_rows AS (
    -- Приводим жидкости и проппанты к одинаковому набору столбцов.
    SELECT
        fi.step_id,
        'fluid'::text AS material_kind, -- Отметка «жидкость».
        f.id AS material_id,

        -- || соединяет текст. COALESCE заменяет NULL пояснением.
        f.name || ' (вязкость: '
            || COALESCE(f.viscosity_mpa_s::text, 'не указана')
            || ' мПа·с)' AS material_name,

        'м³'::text AS unit,                      -- Единица измерения.
        fi.planned_volume_m3 AS planned_quantity, -- Плановый объём.
        fi.actual_volume_m3 AS actual_quantity    -- Фактический объём.

    FROM public.fluid_injection AS fi

    -- Берём жидкости только выбранных этапов.
    JOIN selected_steps AS ss ON ss.step_id = fi.step_id

    -- Добавляем характеристики жидкости.
    JOIN public.frac_fluid AS f ON f.id = fi.fluid_id

    -- Добавляем строки проппантов к строкам жидкостей.
    -- Объёмы и массы при этом не складываются.
    UNION ALL

    SELECT
        pu.step_id,
        'proppant'::text AS material_kind, -- Отметка «проппант».
        p.id AS material_id,

        -- Формируем описание: название, тип и фракция.
        p.name || ' (' || p.proppant_type
            || ', фракция ' || p.mesh_fraction || ')' AS material_name,

        'кг'::text AS unit,
        pu.planned_mass_kg AS planned_quantity, -- Плановая масса.
        pu.actual_mass_kg AS actual_quantity    -- Фактическая масса.

    FROM public.proppant_usage AS pu

    -- Берём проппанты только выбранных этапов.
    JOIN selected_steps AS ss ON ss.step_id = pu.step_id

    -- Добавляем характеристики проппанта.
    JOIN public.proppant AS p ON p.id = pu.proppant_id
),

material_lists AS (
    SELECT
        step_id,
        material_kind,

        -- STRING_AGG собирает материалы в один текстовый список.
        -- ::text переводит числовое количество в текст.
        STRING_AGG(
            material_name || ': ' || planned_quantity::text || ' ' || unit,
            ' | ' ORDER BY material_name, material_id
        ) AS planned_list,

        -- Такой же список фактических количеств.
        STRING_AGG(
            material_name || ': '
                || COALESCE(
                    actual_quantity::text || ' ' || unit,
                    'не зафиксирован' -- Запись есть, но факт NULL.
                ),
            ' | ' ORDER BY material_name, material_id
        ) AS actual_list,

        -- Для каждого материала рассчитываем факт минус план.
        STRING_AGG(
            material_name || ': '
                || COALESCE(
                    (actual_quantity - planned_quantity)::text
                        || ' ' || unit,
                    'не рассчитана'
                ),
            ' | ' ORDER BY material_name, material_id
        ) AS difference_list

    FROM material_rows

    -- Формируем отдельные списки для каждого этапа:
    -- один для жидкостей, другой для проппантов.
    GROUP BY step_id, material_kind
),

equipment_by_step AS (
    SELECT
        se.step_id,

        -- Общее количество агрегатов всех моделей на этапе.
        SUM(se.unit_count) AS total_units,

        -- Перечень оборудования с количеством каждой модели.
        STRING_AGG(
            e.name || ': ' || se.unit_count::text || ' шт.',
            '; ' ORDER BY e.name, e.id
        ) AS equipment

    FROM public.step_equipment AS se

    -- Оставляем назначения оборудования выбранных этапов.
    JOIN selected_steps AS ss ON ss.step_id = se.step_id

    -- Получаем названия оборудования.
    JOIN public.equipment AS e ON e.id = se.equipment_id

    -- Получаем одну строку оборудования на каждый этап.
    GROUP BY se.step_id
)

SELECT
    -- AS задаёт понятные заголовки столбцов результата.
    ss.well_number AS "Скважина",
    ss.operation_no AS "Номер операции",
    ss.operation_status AS "Статус операции",
    ss.stage_no AS "Номер стадии",
    ss.stage_step_count AS "Всего этапов в стадии",
    ss.step_no AS "Номер этапа",
    ss.step_name AS "Тип этапа",
    ss.actual_start AS "Фактическое начало",
    ss.actual_end AS "Фактическое окончание",

    ss.planned_slurry_rate_m3_min
        AS "Расход смеси: план, м³/мин",

    ss.actual_avg_slurry_rate_m3_min
        AS "Расход смеси: средний факт, м³/мин",

    -- Отклонение расхода смеси с округлением до трёх знаков.
    ROUND(
        ss.actual_avg_slurry_rate_m3_min - ss.planned_slurry_rate_m3_min,
        3
    ) AS "Расход смеси: факт минус план, м³/мин",

    -- Выводим списки жидкостей.
    -- Если списка нет, COALESCE подставляет поясняющий текст.
    COALESCE(fl.planned_list, 'не предусмотрены')
        AS "Жидкости: план, м³",

    COALESCE(fl.actual_list, 'нет записей о закачке')
        AS "Жидкости: факт, м³",

    COALESCE(fl.difference_list, 'нет записей о закачке')
        AS "Жидкости: факт минус план, м³",

    -- Аналогично выводим списки проппантов.
    COALESCE(pr.planned_list, 'не предусмотрены')
        AS "Проппанты: план, кг",

    COALESCE(pr.actual_list, 'нет записей о расходе')
        AS "Проппанты: факт, кг",

    COALESCE(pr.difference_list, 'нет записей о расходе')
        AS "Проппанты: факт минус план, кг",

    -- Перечень оборудования и общее количество агрегатов.
    COALESCE(eq.equipment, 'не указано') AS "Оборудование",
    COALESCE(eq.total_units, 0) AS "Всего агрегатов, шт."

FROM selected_steps AS ss

-- Присоединяем списки жидкостей.
LEFT JOIN material_lists AS fl
    ON fl.step_id = ss.step_id
   AND fl.material_kind = 'fluid'

-- Присоединяем списки проппантов.
LEFT JOIN material_lists AS pr
    ON pr.step_id = ss.step_id
   AND pr.material_kind = 'proppant'

-- Присоединяем оборудование.
-- LEFT JOIN сохраняет этап даже при отсутствии ресурсов.
LEFT JOIN equipment_by_step AS eq ON eq.step_id = ss.step_id

-- Сортируем этапы по порядковому номеру.
ORDER BY ss.step_no;

-- Если запись материала есть, но факт NULL, выводится «не зафиксирован».
-- Если записей о материале нет, это отдельно указано в результате.
-- Количество оборудования показывается без разделения на план и факт:
-- отдельных планового и фактического количеств в ФМД нет.

-- =========================================================
-- 5. ИЗМЕНЕНИЕ ДЕБИТА ДОБЫВАЮЩЕЙ СКВАЖИНЫ
-- =========================================================

-- Расчёт для суточных непересекающихся замеров.
-- Одна строка результата — одна завершённая операция ГРП.

WITH operations AS (
    -- Находим операции и определяем их фактические даты.
    SELECT
        o.id AS operation_id,
        pw.id AS production_id,
        pw.well_number AS production_number,
        sw.well_number AS source_number,
        sw.purpose AS source_purpose,
        o.operation_no,

        MIN(ss.actual_start) AS actual_start,
        MAX(ss.actual_end) AS actual_end,

        -- Местные календарные даты начала и окончания.
        (MIN(ss.actual_start) AT TIME ZONE 'Asia/Yekaterinburg')::date
            AS start_date,

        (MAX(ss.actual_end) AT TIME ZONE 'Asia/Yekaterinburg')::date
            AS end_date

    FROM public.well AS pw

    JOIN public.frac_operation AS o
        -- Операция на самой добывающей скважине.
        ON o.well_id = pw.id

        -- Или на связанном с ней нагнетателе.
        -- OR EXISTS: также выбираем операции на нагнетательных скважинах,
		-- связанных с выбранной добывающей скважиной.
		-- EXISTS проверяет, есть ли такая связь в таблице well_connection.
        OR EXISTS (
            SELECT 1
            FROM public.well_connection AS wc
            WHERE wc.production_well_id = pw.id
              AND wc.injection_well_id = o.well_id
        )

    JOIN public.well AS sw ON sw.id = o.well_id

    LEFT JOIN public.frac_stage AS s ON s.operation_id = o.id
    LEFT JOIN public.stage_step AS ss ON ss.stage_id = s.id

    -- Здесь меняем номер выбранной скважины.
    WHERE pw.well_number = '101'
      AND pw.purpose = 'добывающая'
      AND o.status = 'завершена'
      AND (sw.id = pw.id OR sw.purpose = 'нагнетательная')

    GROUP BY
        o.id,
        pw.id,
        pw.well_number,
        sw.well_number,
        sw.purpose,
        o.operation_no

    -- Берём операции с заполненными датами всех этапов.
    HAVING COUNT(*) = COUNT(ss.actual_start)
       AND COUNT(*) = COUNT(ss.actual_end)
),

periods AS (
    -- Период до: 14 дней перед днём начала ГРП.
    SELECT
        operation_id,
        production_id,
        'до'::text AS period_kind,
        start_date - 14 AS period_start,
        start_date AS period_end
    FROM operations

    UNION ALL

    -- Период после: 14 дней со следующего дня после окончания.
    SELECT
        operation_id,
        production_id,
        'после'::text AS period_kind,
        end_date + 1 AS period_start,
        end_date + 15 AS period_end
    FROM operations
),

rates AS (
    -- Рассчитываем средний суточный дебит для каждого периода.
    SELECT
        p.operation_id,
        p.period_kind,
        p.period_start,
        p.period_end,
        COUNT(m.id) AS measurement_count,

        -- В суточном датасете нужны 14 замеров за 14 дней.
        -- AVG находит среднее значение объёма нефти за сутки.
        CASE
            WHEN COUNT(m.id) = 14
            THEN AVG(m.oil_volume_m3)
        END AS average_rate

    FROM periods AS p

    LEFT JOIN public.oil_measurement AS m
        ON m.well_id = p.production_id

       -- Учитываем замеры, целиком входящие в период.
       AND m.measured_from >= (
           p.period_start::timestamp AT TIME ZONE 'Asia/Yekaterinburg'
       )
       AND m.measured_to <= (
           p.period_end::timestamp AT TIME ZONE 'Asia/Yekaterinburg'
       )

    GROUP BY
        p.operation_id,
        p.period_kind,
        p.period_start,
        p.period_end
)

SELECT
    o.production_number AS "Выбранная добывающая скважина",
    o.source_number AS "Скважина проведения ГРП",
    o.source_purpose AS "Назначение скважины проведения ГРП",
    o.operation_no AS "Номер операции",
    o.actual_start AS "Начало ГРП",
    o.actual_end AS "Окончание ГРП",

    b.period_start AS "Период до: с",
    b.period_end - 1 AS "Период до: по",
    a.period_start AS "Период после: с",
    a.period_end - 1 AS "Период после: по",

    b.measurement_count AS "Количество замеров до",
    a.measurement_count AS "Количество замеров после",
	-- Округляем средний дебит до ГРП до трёх знаков после запятой.
    ROUND(b.average_rate, 3) AS "Средний дебит до, м³/сут",
    ROUND(a.average_rate, 3) AS "Средний дебит после, м³/сут",

    -- Абсолютное изменение: после минус до.
    ROUND(a.average_rate - b.average_rate, 3)
        AS "Изменение дебита, м³/сут",

    -- Относительное изменение. NULLIF защищает от деления на ноль.
    ROUND(
        (a.average_rate - b.average_rate)
        / NULLIF(b.average_rate, 0) * 100,
        2
    ) AS "Изменение дебита, %",

    CASE
        WHEN b.average_rate IS NULL OR a.average_rate IS NULL
            THEN 'Недостаточно суточных замеров'
        WHEN b.average_rate = 0
            THEN 'Исходный дебит нулевой: процент не рассчитан'
        ELSE 'Данные за оба периода есть'
    END AS "Проверка данных"

FROM operations AS o

-- Присоединяем показатели до ГРП.
JOIN rates AS b
    ON b.operation_id = o.operation_id
   AND b.period_kind = 'до'

-- Присоединяем показатели после ГРП.
JOIN rates AS a
    ON a.operation_id = o.operation_id
   AND a.period_kind = 'после'

ORDER BY o.actual_start, o.source_number, o.operation_no;