SELECT current_database();

BEGIN;

CREATE SCHEMA IF NOT EXISTS normalization;

COMMENT ON SCHEMA normalization IS
    'Учебный пример нормализации данных: 0НФ → 1НФ → 2НФ → 3НФ.';


-- =====================================================
-- 0НФ. Исходная таблица
-- =====================================================

-- Каждая строка описывает операцию ГРП.
-- Назначение и траектория объединены в одном поле.
-- Сведения о скважине и пласте повторяются.
-- Все данные учебные.

CREATE TABLE normalization.operation_0nf (
    well_id uuid NOT NULL,
    well_number text NOT NULL,
    well_status text NOT NULL,
    purpose_trajectory_type text NOT NULL,

    operation_no integer NOT NULL,
    operation_status text NOT NULL,

    formation_id uuid NOT NULL,
    formation_code text NOT NULL,
    reservoir_type text NOT NULL
);

COMMENT ON TABLE normalization.operation_0nf IS
    'Исходные сведения: назначение и траектория объединены, сведения о скважине и пласте повторяются в операциях.';


INSERT INTO normalization.operation_0nf (
    well_id,
    well_number,
    well_status,
    purpose_trajectory_type,
    operation_no,
    operation_status,
    formation_id,
    formation_code,
    reservoir_type
)
VALUES
    (
        '10000000-0000-0000-0000-000000000101',
        '101',
        'в эксплуатации',
        'добывающая; вертикальная',
        1,
        'завершена',
        '20000000-0000-0000-0000-000000000001',
        'Ю1',
        'терригенный'
    ),
    (
        '10000000-0000-0000-0000-000000000101',
        '101',
        'в эксплуатации',
        'добывающая; вертикальная',
        2,
        'запланирована',
        '20000000-0000-0000-0000-000000000002',
        'Б1',
        'карбонатный'
    ),
    (
        '10000000-0000-0000-0000-000000000102',
        '102',
        'в эксплуатации',
        'добывающая; наклонно-направленная',
        1,
        'завершена',
        '20000000-0000-0000-0000-000000000001',
        'Ю1',
        'терригенный'
    ),
    (
        '10000000-0000-0000-0000-000000000103',
        '103',
        'в эксплуатации',
        'нагнетательная; горизонтальная',
        1,
        'в работе',
        '20000000-0000-0000-0000-000000000002',
        'Б1',
        'карбонатный'
    ),

    -- Полный повтор предыдущей строки.
    (
        '10000000-0000-0000-0000-000000000103',
        '103',
        'в эксплуатации',
        'нагнетательная; горизонтальная',
        1,
        'в работе',
        '20000000-0000-0000-0000-000000000002',
        'Б1',
        'карбонатный'
    );


-- =====================================================
-- 1НФ. Разделение составного поля и устранение повторов
-- =====================================================

-- Строка описывает одну операцию на одной скважине.
--
-- Ключ: (well_id, operation_no).
-- Номер операции уникален только внутри скважины.
--
-- Первичный ключ можно задавать уже в 1НФ.
-- Само его добавление не является переходом во 2НФ.

CREATE TABLE normalization.operation_1nf AS
SELECT DISTINCT
    well_id,
    well_number,
    well_status,

    trim(
        split_part(purpose_trajectory_type, ';', 1)
    ) AS purpose,

    trim(
        split_part(purpose_trajectory_type, ';', 2)
    ) AS trajectory_type,

    operation_no,
    operation_status,
    formation_id,
    formation_code,
    reservoir_type

FROM normalization.operation_0nf;


-- CREATE TABLE AS переносит строки и типы столбцов.
-- Ограничения задаём отдельно.

ALTER TABLE normalization.operation_1nf
    ALTER COLUMN well_number SET NOT NULL,
    ALTER COLUMN well_status SET NOT NULL,
    ALTER COLUMN purpose SET NOT NULL,
    ALTER COLUMN trajectory_type SET NOT NULL,
    ALTER COLUMN operation_status SET NOT NULL,
    ALTER COLUMN formation_id SET NOT NULL,
    ALTER COLUMN formation_code SET NOT NULL,
    ALTER COLUMN reservoir_type SET NOT NULL,

    ADD CONSTRAINT pk_operation_1nf
        PRIMARY KEY (well_id, operation_no),

    ADD CONSTRAINT uq_operation_1nf_number
        UNIQUE (well_number, operation_no),

    ADD CONSTRAINT ck_operation_1nf_number
        CHECK (operation_no > 0);


COMMENT ON TABLE normalization.operation_1nf IS
    '1НФ: значения разделены по смыслу, полные повторы устранены. Сведения о скважине зависят только от части составного ключа.';


-- =====================================================
-- 2НФ. Устранение частичной зависимости
-- =====================================================

-- Ключ операции: (well_id, operation_no).
--
-- Номер скважины, состояние, назначение и траектория
-- зависят только от well_id, а не от всей пары.
--
-- Поэтому сведения о скважине выносим отдельно.


-- Сведения о скважинах.

CREATE TABLE normalization.well_2nf AS
SELECT DISTINCT
    well_id,
    well_number,
    well_status,
    purpose,
    trajectory_type

FROM normalization.operation_1nf;


ALTER TABLE normalization.well_2nf
    ALTER COLUMN well_number SET NOT NULL,
    ALTER COLUMN well_status SET NOT NULL,
    ALTER COLUMN purpose SET NOT NULL,
    ALTER COLUMN trajectory_type SET NOT NULL,

    ADD CONSTRAINT pk_well_2nf
        PRIMARY KEY (well_id),

    ADD CONSTRAINT uq_well_2nf_number
        UNIQUE (well_number);


COMMENT ON TABLE normalization.well_2nf IS
    '2НФ: сведения о скважине хранятся отдельно от её операций.';


-- Сведения об операциях.

CREATE TABLE normalization.operation_2nf AS
SELECT
    well_id,
    operation_no,
    operation_status,
    formation_id,
    formation_code,
    reservoir_type

FROM normalization.operation_1nf;


ALTER TABLE normalization.operation_2nf
    ALTER COLUMN operation_status SET NOT NULL,
    ALTER COLUMN formation_id SET NOT NULL,
    ALTER COLUMN formation_code SET NOT NULL,
    ALTER COLUMN reservoir_type SET NOT NULL,

    ADD CONSTRAINT pk_operation_2nf
        PRIMARY KEY (well_id, operation_no),

    ADD CONSTRAINT fk_operation_2nf_well
        FOREIGN KEY (well_id)
        REFERENCES normalization.well_2nf (well_id),

    ADD CONSTRAINT ck_operation_2nf_number
        CHECK (operation_no > 0);


COMMENT ON TABLE normalization.operation_2nf IS
    '2НФ: частичная зависимость устранена. Обозначение пласта и тип коллектора пока зависят транзитивно через formation_id.';


-- =====================================================
-- Аномалии до перехода в 3НФ
-- =====================================================


-- АНОМАЛИЯ ВСТАВКИ
--
-- Нельзя сохранить новый пласт без операции:
-- обязательные сведения об операции отсутствуют.
--
-- Перехватываем ожидаемую ошибку,
-- чтобы основная транзакция продолжилась.
-- Сообщение появится в выводе выполнения скрипта.

DO $$
BEGIN
    INSERT INTO normalization.operation_2nf (
        formation_id,
        formation_code,
        reservoir_type
    )
    VALUES (
        '20000000-0000-0000-0000-000000000003',
        'Ю2',
        'терригенный'
    );

EXCEPTION
    WHEN not_null_violation THEN
        RAISE NOTICE
            'Аномалия вставки: пласт нельзя добавить без обязательных данных операции.';
END;
$$;


-- АНОМАЛИЯ ОБНОВЛЕНИЯ
--
-- Сведения об одном пласте повторяются в разных операциях.
-- Обновление одной строки создаёт разные обозначения
-- для одного formation_id.

SAVEPOINT before_update_example;

UPDATE normalization.operation_2nf
SET formation_code = 'Ю1 — новое обозначение'
WHERE well_id = '10000000-0000-0000-0000-000000000101'
  AND operation_no = 1;


-- Показываем противоречие.

SELECT
    well_id,
    operation_no,
    formation_id,
    formation_code

FROM normalization.operation_2nf
ORDER BY well_id, operation_no;


-- Возвращаем исходные данные.

ROLLBACK TO SAVEPOINT before_update_example;

RELEASE SAVEPOINT before_update_example;


-- АНОМАЛИЯ УДАЛЕНИЯ
--
-- Вместе с последней операцией по пласту
-- теряются сведения о самом пласте.

SAVEPOINT before_delete_example;

DELETE FROM normalization.operation_2nf
WHERE formation_id =
    '20000000-0000-0000-0000-000000000001';


-- Сведений о пласте Ю1 больше нет.

SELECT *
FROM normalization.operation_2nf
WHERE formation_id =
    '20000000-0000-0000-0000-000000000001';


-- Восстанавливаем строки.

ROLLBACK TO SAVEPOINT before_delete_example;

RELEASE SAVEPOINT before_delete_example;


-- =====================================================
-- 3НФ. Устранение транзитивной зависимости
-- =====================================================

-- Зависимость:
--
-- (well_id, operation_no)
--          ↓
--     formation_id
--          ↓
-- formation_code, reservoir_type
--
-- Обозначение пласта и тип коллектора определяются пластом.
-- Выносим эти сведения в отдельную сущность.
--
-- Пласт связан с операцией, как в основной модели проекта.


-- Пласты.

CREATE TABLE normalization.formation_3nf AS
SELECT DISTINCT
    formation_id,
    formation_code,
    reservoir_type

FROM normalization.operation_2nf;


ALTER TABLE normalization.formation_3nf
    ALTER COLUMN formation_code SET NOT NULL,
    ALTER COLUMN reservoir_type SET NOT NULL,

    ADD CONSTRAINT pk_formation_3nf
        PRIMARY KEY (formation_id),

    ADD CONSTRAINT uq_formation_3nf_code
        UNIQUE (formation_code);


COMMENT ON TABLE normalization.formation_3nf IS
    '3НФ: сведения о пласте хранятся один раз для каждого пласта.';

COMMENT ON COLUMN normalization.formation_3nf.formation_id IS
    'Идентификатор пласта.';

COMMENT ON COLUMN normalization.formation_3nf.formation_code IS
    'Уникальное обозначение пласта.';

COMMENT ON COLUMN normalization.formation_3nf.reservoir_type IS
    'Тип коллектора.';


-- Скважины после 2НФ уже соответствуют 3НФ.
-- Создаём копию для отдельного просмотра итогового этапа.

CREATE TABLE normalization.well_3nf AS
SELECT *
FROM normalization.well_2nf;


ALTER TABLE normalization.well_3nf
    ALTER COLUMN well_number SET NOT NULL,
    ALTER COLUMN well_status SET NOT NULL,
    ALTER COLUMN purpose SET NOT NULL,
    ALTER COLUMN trajectory_type SET NOT NULL,

    ADD CONSTRAINT pk_well_3nf
        PRIMARY KEY (well_id),

    ADD CONSTRAINT uq_well_3nf_number
        UNIQUE (well_number);


COMMENT ON TABLE normalization.well_3nf IS
    '3НФ: сведения о скважинах.';

COMMENT ON COLUMN normalization.well_3nf.well_id IS
    'Идентификатор скважины.';

COMMENT ON COLUMN normalization.well_3nf.well_number IS
    'Уникальный номер скважины.';

COMMENT ON COLUMN normalization.well_3nf.well_status IS
    'Состояние скважины.';

COMMENT ON COLUMN normalization.well_3nf.purpose IS
    'Назначение скважины.';

COMMENT ON COLUMN normalization.well_3nf.trajectory_type IS
    'Тип траектории скважины.';


-- Операции со ссылками на скважины и пласты.

CREATE TABLE normalization.operation_3nf AS
SELECT
    well_id,
    operation_no,
    operation_status,
    formation_id

FROM normalization.operation_2nf;


ALTER TABLE normalization.operation_3nf
    ALTER COLUMN operation_status SET NOT NULL,
    ALTER COLUMN formation_id SET NOT NULL,

    ADD CONSTRAINT pk_operation_3nf
        PRIMARY KEY (well_id, operation_no),

    ADD CONSTRAINT fk_operation_3nf_well
        FOREIGN KEY (well_id)
        REFERENCES normalization.well_3nf (well_id),

    ADD CONSTRAINT fk_operation_3nf_formation
        FOREIGN KEY (formation_id)
        REFERENCES normalization.formation_3nf (formation_id),

    ADD CONSTRAINT ck_operation_3nf_number
        CHECK (operation_no > 0);


COMMENT ON TABLE normalization.operation_3nf IS
    '3НФ: операции со ссылками на скважины и пласты; сведения о скважинах и пластах не дублируются.';

COMMENT ON COLUMN normalization.operation_3nf.well_id IS
    'Ссылка на скважину; часть первичного ключа операции.';

COMMENT ON COLUMN normalization.operation_3nf.operation_no IS
    'Номер операции внутри скважины; часть первичного ключа.';

COMMENT ON COLUMN normalization.operation_3nf.operation_status IS
    'Статус операции ГРП.';

COMMENT ON COLUMN normalization.operation_3nf.formation_id IS
    'Ссылка на целевой пласт операции.';


COMMIT;


-- =====================================================
-- Просмотр результатов
-- =====================================================

SELECT *
FROM normalization.operation_0nf
ORDER BY well_number, operation_no;

SELECT *
FROM normalization.operation_1nf
ORDER BY well_number, operation_no;

SELECT *
FROM normalization.well_2nf
ORDER BY well_number;

SELECT *
FROM normalization.operation_2nf
ORDER BY well_id, operation_no;

SELECT *
FROM normalization.formation_3nf
ORDER BY formation_code;

SELECT *
FROM normalization.well_3nf
ORDER BY well_number;

SELECT *
FROM normalization.operation_3nf
ORDER BY well_id, operation_no;