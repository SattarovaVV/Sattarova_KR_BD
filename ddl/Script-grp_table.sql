-- Таблицы курсовой «Проектирование БД проведения ГРП на скважинах».
-- PostgreSQL 15. Выполнять в базе grp_course_1, схема public.
-- Скрипт предназначен для первого создания таблиц в пустой схеме.
-- UUID указываются при INSERT, например через gen_random_uuid().

--CREATE DATABASE grp_course_1;
--OLLBACK;
--SELECT current_database();
BEGIN;

-- Скважина
CREATE TABLE public.well (
    id uuid NOT NULL,
    well_number text NOT NULL,
    purpose text NOT NULL,
    status text NOT NULL,
    trajectory_type text NOT NULL,

    CONSTRAINT pk_well PRIMARY KEY (id),
    CONSTRAINT uq_well_1 UNIQUE (well_number)
);

COMMENT ON TABLE public.well IS 'Скважина';
COMMENT ON COLUMN public.well.id IS 'Идентификатор скважины.';
COMMENT ON COLUMN public.well.well_number IS 'Номер скважины, уникальный в базе.';
COMMENT ON COLUMN public.well.purpose IS 'Назначение скважины.';
COMMENT ON COLUMN public.well.status IS 'Текущее состояние скважины.';
COMMENT ON COLUMN public.well.trajectory_type IS 'Тип траектории скважины.';


-- Пласт
CREATE TABLE public.formation (
    id uuid NOT NULL,
    code text NOT NULL,
    reservoir_type text NOT NULL,
    description text,

    CONSTRAINT pk_formation PRIMARY KEY (id),
    CONSTRAINT uq_formation_1 UNIQUE (code)
);

COMMENT ON TABLE public.formation IS 'Пласт';
COMMENT ON COLUMN public.formation.id IS 'Идентификатор пласта.';
COMMENT ON COLUMN public.formation.code IS 'Обозначение пласта, уникальное в базе.';
COMMENT ON COLUMN public.formation.reservoir_type IS 'Тип коллектора: терригенный или карбонатный.';
COMMENT ON COLUMN public.formation.description IS 'Описание пласта.';


-- Тип ГРП
CREATE TABLE public.frac_type (
    id uuid NOT NULL,
    name text NOT NULL,
    description text,

    CONSTRAINT pk_frac_type PRIMARY KEY (id),
    CONSTRAINT uq_frac_type_1 UNIQUE (name)
);

COMMENT ON TABLE public.frac_type IS 'Тип ГРП';
COMMENT ON COLUMN public.frac_type.id IS 'Идентификатор типа ГРП.';
COMMENT ON COLUMN public.frac_type.name IS 'Наименование варианта программы: проппантный, кислотный, водный, пенный или гибридный ГРП.';
COMMENT ON COLUMN public.frac_type.description IS 'Описание типа ГРП.';


-- Тип этапа
CREATE TABLE public.step_type (
    id uuid NOT NULL,
    name text NOT NULL,

    CONSTRAINT pk_step_type PRIMARY KEY (id),
    CONSTRAINT uq_step_type_1 UNIQUE (name)
);

COMMENT ON TABLE public.step_type IS 'Тип этапа';
COMMENT ON COLUMN public.step_type.id IS 'Идентификатор типа этапа.';
COMMENT ON COLUMN public.step_type.name IS 'Наименование действия на этапе.';


-- Жидкость ГРП
CREATE TABLE public.frac_fluid (
    id uuid NOT NULL,
    name text NOT NULL,
    fluid_type text NOT NULL,
    viscosity_mpa_s numeric(14,3),
    viscosity_conditions text,

    CONSTRAINT pk_frac_fluid PRIMARY KEY (id),

    CONSTRAINT uq_frac_fluid_2
        UNIQUE (name, viscosity_mpa_s),

    CONSTRAINT ck_frac_fluid_1
        CHECK (viscosity_mpa_s > 0)
);

COMMENT ON TABLE public.frac_fluid IS 'Жидкость ГРП';
COMMENT ON COLUMN public.frac_fluid.id IS 'Идентификатор жидкости.';
COMMENT ON COLUMN public.frac_fluid.name IS 'Наименование состава жидкости ГРП.';
COMMENT ON COLUMN public.frac_fluid.fluid_type IS 'Тип жидкости: слик-вотер, линейный гель, сшитый гель, кислотный состав или пенная система.';
COMMENT ON COLUMN public.frac_fluid.viscosity_mpa_s IS 'Справочная вязкость состава, мПа·с. NULL, если значение неизвестно.';
COMMENT ON COLUMN public.frac_fluid.viscosity_conditions IS 'Условия определения вязкости, например температура и скорость сдвига.';


-- Проппант
CREATE TABLE public.proppant (
    id uuid NOT NULL,
    name text NOT NULL,
    proppant_type text NOT NULL,
    mesh_fraction text NOT NULL,

    CONSTRAINT pk_proppant PRIMARY KEY (id),

    CONSTRAINT uq_proppant_1
        UNIQUE (name, proppant_type, mesh_fraction)
);

COMMENT ON TABLE public.proppant IS 'Проппант';
COMMENT ON COLUMN public.proppant.id IS 'Идентификатор позиции проппанта.';
COMMENT ON COLUMN public.proppant.name IS 'Наименование или марка проппанта.';
COMMENT ON COLUMN public.proppant.proppant_type IS 'Тип проппанта: кварцевый песок, керамический ISP или MSP, бокситовый HSP, ультралёгкий ULW или с покрытием RCP.';
COMMENT ON COLUMN public.proppant.mesh_fraction IS 'Фракция проппанта в mesh, например 20/40. Одна позиция соответствует одной марке и фракции.';


-- Оборудование
CREATE TABLE public.equipment (
    id uuid NOT NULL,
    name text NOT NULL,
    description text,

    CONSTRAINT pk_equipment PRIMARY KEY (id),
    CONSTRAINT uq_equipment_1 UNIQUE (name)
);

COMMENT ON TABLE public.equipment IS 'Оборудование';
COMMENT ON COLUMN public.equipment.id IS 'Идентификатор оборудования.';
COMMENT ON COLUMN public.equipment.name IS 'Наименование или модель насосного оборудования.';
COMMENT ON COLUMN public.equipment.description IS 'Описание насосного оборудования.';


-- Допустимый этап для типа ГРП
CREATE TABLE public.allowed_step (
    id uuid NOT NULL,
    frac_type_id uuid NOT NULL,
    step_type_id uuid NOT NULL,

    CONSTRAINT pk_allowed_step PRIMARY KEY (id),

    CONSTRAINT fk_allowed_step_frac_type_id
        FOREIGN KEY (frac_type_id)
        REFERENCES public.frac_type (id)
        ON UPDATE NO ACTION ON DELETE NO ACTION,

    CONSTRAINT fk_allowed_step_step_type_id
        FOREIGN KEY (step_type_id)
        REFERENCES public.step_type (id)
        ON UPDATE NO ACTION ON DELETE NO ACTION,

    CONSTRAINT uq_allowed_step_1
        UNIQUE (frac_type_id, step_type_id)
);

COMMENT ON TABLE public.allowed_step IS 'Допустимый этап для типа ГРП';
COMMENT ON COLUMN public.allowed_step.id IS 'Идентификатор допустимого сочетания.';
COMMENT ON COLUMN public.allowed_step.frac_type_id IS 'Тип ГРП, для которого разрешено действие.';
COMMENT ON COLUMN public.allowed_step.step_type_id IS 'Тип этапа, разрешённый для типа ГРП.';


-- Операция ГРП
CREATE TABLE public.frac_operation (
    id uuid NOT NULL,
    well_id uuid NOT NULL,
    formation_id uuid NOT NULL,
    frac_type_id uuid NOT NULL,
    frac_kind text NOT NULL,
    operation_no integer NOT NULL,
    registered_at timestamptz NOT NULL DEFAULT now(),
    status text NOT NULL,
    planned_start timestamptz NOT NULL,
    planned_end timestamptz NOT NULL,
    flowback_regime text,

    CONSTRAINT pk_frac_operation PRIMARY KEY (id),

    CONSTRAINT fk_frac_operation_well_id
        FOREIGN KEY (well_id)
        REFERENCES public.well (id)
        ON UPDATE NO ACTION ON DELETE NO ACTION,

    CONSTRAINT fk_frac_operation_formation_id
        FOREIGN KEY (formation_id)
        REFERENCES public.formation (id)
        ON UPDATE NO ACTION ON DELETE NO ACTION,

    CONSTRAINT fk_frac_operation_frac_type_id
        FOREIGN KEY (frac_type_id)
        REFERENCES public.frac_type (id)
        ON UPDATE NO ACTION ON DELETE NO ACTION,

    CONSTRAINT uq_frac_operation_1
        UNIQUE (well_id, operation_no),

    CONSTRAINT ck_frac_operation_2
        CHECK (operation_no > 0),

    CONSTRAINT ck_frac_operation_3
        CHECK (planned_end > planned_start),

    CONSTRAINT ck_frac_operation_4
        CHECK (
            status IN (
                'запланирована',
                'в работе',
                'завершена',
                'отменена'
            )
        ),

    CONSTRAINT ck_frac_operation_kind
        CHECK (
            frac_kind IN (
                'обычный',
                'многостадийный'
            )
        )
);

COMMENT ON TABLE public.frac_operation IS 'Операция ГРП';
COMMENT ON COLUMN public.frac_operation.id IS 'Идентификатор операции ГРП.';
COMMENT ON COLUMN public.frac_operation.well_id IS 'Скважина проведения операции.';
COMMENT ON COLUMN public.frac_operation.formation_id IS 'Целевой пласт операции. В рамках проекта одна операция относится к одному пласту.';
COMMENT ON COLUMN public.frac_operation.frac_type_id IS 'Тип ГРП для операции.';
COMMENT ON COLUMN public.frac_operation.frac_kind IS 'Вид ГРП: обычный или многостадийный.';
COMMENT ON COLUMN public.frac_operation.operation_no IS 'Порядковый номер операции в пределах скважины.';
COMMENT ON COLUMN public.frac_operation.registered_at IS 'Дата и время регистрации операции.';
COMMENT ON COLUMN public.frac_operation.status IS 'Статус: запланирована, в работе, завершена или отменена.';
COMMENT ON COLUMN public.frac_operation.planned_start IS 'Плановое начало работ, сопоставимое с началом первого этапа.';
COMMENT ON COLUMN public.frac_operation.planned_end IS 'Плановое окончание работ, сопоставимое с окончанием последнего этапа.';
COMMENT ON COLUMN public.frac_operation.flowback_regime IS 'Описание предусмотренного режима освоения и вывода скважины на рабочий режим.';


-- Стадия ГРП
CREATE TABLE public.frac_stage (
    id uuid NOT NULL,
    operation_id uuid NOT NULL,
    stage_no integer NOT NULL,

    md_start_m numeric(14,3) NOT NULL,
    md_end_m numeric(14,3) NOT NULL,

    planned_half_length_m numeric(14,3),
    estimated_half_length_m numeric(14,3),

    planned_height_m numeric(14,3),
    estimated_height_m numeric(14,3),

    planned_width_mm numeric(14,3),
    estimated_width_mm numeric(14,3),

    breakdown_pressure_mpa numeric(10,3),
    closure_pressure_mpa numeric(10,3),

    CONSTRAINT pk_frac_stage PRIMARY KEY (id),

    CONSTRAINT fk_frac_stage_operation_id
        FOREIGN KEY (operation_id)
        REFERENCES public.frac_operation (id)
        ON UPDATE NO ACTION ON DELETE NO ACTION,

    CONSTRAINT uq_frac_stage_1
        UNIQUE (operation_id, stage_no),

    CONSTRAINT ck_frac_stage_2
        CHECK (stage_no > 0),

    CONSTRAINT ck_frac_stage_3
        CHECK (
            md_start_m >= 0
            AND md_end_m > md_start_m
        ),

    CONSTRAINT ck_frac_stage_half_length
        CHECK (
            planned_half_length_m > 0
            AND estimated_half_length_m > 0
        ),

    CONSTRAINT ck_frac_stage_height
        CHECK (
            planned_height_m > 0
            AND estimated_height_m > 0
        ),

    CONSTRAINT ck_frac_stage_width
        CHECK (
            planned_width_mm > 0
            AND estimated_width_mm > 0
        ),

    CONSTRAINT ck_frac_stage_pressure
        CHECK (
            breakdown_pressure_mpa > 0
            AND closure_pressure_mpa > 0
        )
);

COMMENT ON TABLE public.frac_stage IS 'Стадия ГРП';
COMMENT ON COLUMN public.frac_stage.id IS 'Идентификатор стадии ГРП.';
COMMENT ON COLUMN public.frac_stage.operation_id IS 'Операция, в состав которой входит стадия.';
COMMENT ON COLUMN public.frac_stage.stage_no IS 'Порядковый номер стадии в пределах операции.';
COMMENT ON COLUMN public.frac_stage.md_start_m IS 'Начало обрабатываемого интервала по стволу скважины, м MD.';
COMMENT ON COLUMN public.frac_stage.md_end_m IS 'Конец обрабатываемого интервала по стволу скважины, м MD.';
COMMENT ON COLUMN public.frac_stage.planned_half_length_m IS 'Проектная полудлина расчётной трещины: от скважины до конца одного крыла, м.';
COMMENT ON COLUMN public.frac_stage.estimated_half_length_m IS 'Оценённая после работ полудлина расчётной трещины, м. Не является прямым замером.';
COMMENT ON COLUMN public.frac_stage.planned_height_m IS 'Проектная высота расчётной трещины, м.';
COMMENT ON COLUMN public.frac_stage.estimated_height_m IS 'Оценённая после работ высота расчётной трещины, м.';
COMMENT ON COLUMN public.frac_stage.planned_width_mm IS 'Проектная средняя ширина расчётной трещины, мм.';
COMMENT ON COLUMN public.frac_stage.estimated_width_mm IS 'Оценённая после работ средняя ширина расчётной трещины, мм.';
COMMENT ON COLUMN public.frac_stage.breakdown_pressure_mpa IS 'Давление разрыва породы на забое, МПа.';
COMMENT ON COLUMN public.frac_stage.closure_pressure_mpa IS 'Давление смыкания трещины, МПа.';


-- Этап стадии
CREATE TABLE public.stage_step (
    id uuid NOT NULL,
    stage_id uuid NOT NULL,
    step_type_id uuid NOT NULL,
    step_no integer NOT NULL,

    actual_start timestamptz,
    actual_end timestamptz,

    planned_slurry_rate_m3_min numeric(14,3),
    actual_avg_slurry_rate_m3_min numeric(14,3),

    CONSTRAINT pk_stage_step PRIMARY KEY (id),

    CONSTRAINT fk_stage_step_stage_id
        FOREIGN KEY (stage_id)
        REFERENCES public.frac_stage (id)
        ON UPDATE NO ACTION ON DELETE NO ACTION,

    CONSTRAINT fk_stage_step_step_type_id
        FOREIGN KEY (step_type_id)
        REFERENCES public.step_type (id)
        ON UPDATE NO ACTION ON DELETE NO ACTION,

    CONSTRAINT uq_stage_step_1
        UNIQUE (stage_id, step_no),

    CONSTRAINT ck_stage_step_2
        CHECK (step_no > 0),

    CONSTRAINT ck_stage_step_3
        CHECK (
            actual_end IS NULL
            OR (
                actual_start IS NOT NULL
                AND actual_end >= actual_start
            )
        ),

    CONSTRAINT ck_stage_step_rate
        CHECK (
            planned_slurry_rate_m3_min >= 0
            AND actual_avg_slurry_rate_m3_min >= 0
        )
);

COMMENT ON TABLE public.stage_step IS 'Этап стадии';
COMMENT ON COLUMN public.stage_step.id IS 'Идентификатор конкретного этапа стадии.';
COMMENT ON COLUMN public.stage_step.stage_id IS 'Стадия, к которой относится этап.';
COMMENT ON COLUMN public.stage_step.step_type_id IS 'Тип выполняемого действия.';
COMMENT ON COLUMN public.stage_step.step_no IS 'Порядковый номер этапа внутри стадии.';
COMMENT ON COLUMN public.stage_step.actual_start IS 'Фактическое начало этапа. NULL, пока время неизвестно.';
COMMENT ON COLUMN public.stage_step.actual_end IS 'Фактическое окончание этапа. NULL, пока время неизвестно или этап не закончен.';
COMMENT ON COLUMN public.stage_step.planned_slurry_rate_m3_min IS 'Плановый объём закачиваемой смеси в минуту, м³/мин.';
COMMENT ON COLUMN public.stage_step.actual_avg_slurry_rate_m3_min IS 'Фактический средний расход смеси за этап, м³/мин. NULL, пока значение неизвестно.';


-- Закачка жидкости
CREATE TABLE public.fluid_injection (
    id uuid NOT NULL,
    step_id uuid NOT NULL,
    fluid_id uuid NOT NULL,

    planned_volume_m3 numeric(14,3) NOT NULL,
    actual_volume_m3 numeric(14,3),

    CONSTRAINT pk_fluid_injection PRIMARY KEY (id),

    CONSTRAINT fk_fluid_injection_step_id
        FOREIGN KEY (step_id)
        REFERENCES public.stage_step (id)
        ON UPDATE NO ACTION ON DELETE NO ACTION,

    CONSTRAINT fk_fluid_injection_fluid_id
        FOREIGN KEY (fluid_id)
        REFERENCES public.frac_fluid (id)
        ON UPDATE NO ACTION ON DELETE NO ACTION,

    CONSTRAINT uq_fluid_injection_1
        UNIQUE (step_id, fluid_id),

    CONSTRAINT ck_fluid_injection_2
        CHECK (planned_volume_m3 >= 0),

    CONSTRAINT ck_fluid_injection_3
        CHECK (actual_volume_m3 >= 0)
);

COMMENT ON TABLE public.fluid_injection IS 'Закачка жидкости';
COMMENT ON COLUMN public.fluid_injection.id IS 'Идентификатор записи о закачке жидкости.';
COMMENT ON COLUMN public.fluid_injection.step_id IS 'Этап закачки. На одном этапе допускается несколько разных жидкостей.';
COMMENT ON COLUMN public.fluid_injection.fluid_id IS 'Выбранная жидкость ГРП.';
COMMENT ON COLUMN public.fluid_injection.planned_volume_m3 IS 'Плановый объём жидкости, м³. Для пенного состава учитывается жидкая основа.';
COMMENT ON COLUMN public.fluid_injection.actual_volume_m3 IS 'Фактический объём жидкости, м³. Для пенного состава учитывается жидкая основа. NULL — объём не зафиксирован; 0 — закачка этой жидкости не выполнялась.';


-- Расход проппанта
CREATE TABLE public.proppant_usage (
    id uuid NOT NULL,
    step_id uuid NOT NULL,
    proppant_id uuid NOT NULL,

    planned_mass_kg numeric(14,3) NOT NULL,
    actual_mass_kg numeric(14,3),

    CONSTRAINT pk_proppant_usage PRIMARY KEY (id),

    CONSTRAINT fk_proppant_usage_step_id
        FOREIGN KEY (step_id)
        REFERENCES public.stage_step (id)
        ON UPDATE NO ACTION ON DELETE NO ACTION,

    CONSTRAINT fk_proppant_usage_proppant_id
        FOREIGN KEY (proppant_id)
        REFERENCES public.proppant (id)
        ON UPDATE NO ACTION ON DELETE NO ACTION,

    CONSTRAINT uq_proppant_usage_1
        UNIQUE (step_id, proppant_id),

    CONSTRAINT ck_proppant_usage_planned_mass
        CHECK (planned_mass_kg >= 0),

    CONSTRAINT ck_proppant_usage_actual_mass
        CHECK (actual_mass_kg >= 0)
);

COMMENT ON TABLE public.proppant_usage IS 'Расход проппанта';
COMMENT ON COLUMN public.proppant_usage.id IS 'Идентификатор записи о расходе проппанта.';
COMMENT ON COLUMN public.proppant_usage.step_id IS 'Этап использования. На одном этапе допускается несколько разных позиций проппанта.';
COMMENT ON COLUMN public.proppant_usage.proppant_id IS 'Выбранная позиция проппанта.';
COMMENT ON COLUMN public.proppant_usage.planned_mass_kg IS 'Плановая масса проппанта на этапе, кг.';
COMMENT ON COLUMN public.proppant_usage.actual_mass_kg IS 'Фактическая масса использованного проппанта, кг. NULL — расход не зафиксирован; 0 — проппант не использован.';


-- Использование оборудования
CREATE TABLE public.step_equipment (
    id uuid NOT NULL,
    step_id uuid NOT NULL,
    equipment_id uuid NOT NULL,
    unit_count integer NOT NULL,

    CONSTRAINT pk_step_equipment PRIMARY KEY (id),

    CONSTRAINT fk_step_equipment_step_id
        FOREIGN KEY (step_id)
        REFERENCES public.stage_step (id)
        ON UPDATE NO ACTION ON DELETE NO ACTION,

    CONSTRAINT fk_step_equipment_equipment_id
        FOREIGN KEY (equipment_id)
        REFERENCES public.equipment (id)
        ON UPDATE NO ACTION ON DELETE NO ACTION,

    CONSTRAINT uq_step_equipment_1
        UNIQUE (step_id, equipment_id),

    CONSTRAINT ck_step_equipment_2
        CHECK (unit_count > 0)
);

COMMENT ON TABLE public.step_equipment IS 'Использование оборудования';
COMMENT ON COLUMN public.step_equipment.id IS 'Идентификатор записи об использовании оборудования.';
COMMENT ON COLUMN public.step_equipment.step_id IS 'Этап использования. На одном этапе допускается несколько разных моделей оборудования.';
COMMENT ON COLUMN public.step_equipment.equipment_id IS 'Модель оборудования из справочника.';
COMMENT ON COLUMN public.step_equipment.unit_count IS 'Количество агрегатов выбранной модели на этапе, шт. План и факт отдельно не учитываются.';


-- Замер добычи нефти
CREATE TABLE public.oil_measurement (
    id uuid NOT NULL,
    well_id uuid NOT NULL,

    measured_from timestamptz NOT NULL,
    measured_to timestamptz NOT NULL,
    oil_volume_m3 numeric(14,3) NOT NULL,

    CONSTRAINT pk_oil_measurement PRIMARY KEY (id),

    CONSTRAINT fk_oil_measurement_well_id
        FOREIGN KEY (well_id)
        REFERENCES public.well (id)
        ON UPDATE NO ACTION ON DELETE NO ACTION,

    CONSTRAINT uq_oil_measurement_1
        UNIQUE (well_id, measured_from, measured_to),

    CONSTRAINT ck_oil_measurement_2
        CHECK (measured_to > measured_from),

    CONSTRAINT ck_oil_measurement_3
        CHECK (oil_volume_m3 >= 0)
);

COMMENT ON TABLE public.oil_measurement IS 'Замер добычи нефти';
COMMENT ON COLUMN public.oil_measurement.id IS 'Идентификатор замера добычи нефти.';
COMMENT ON COLUMN public.oil_measurement.well_id IS 'Скважина, по которой выполнен замер.';
COMMENT ON COLUMN public.oil_measurement.measured_from IS 'Начало периода замера добычи.';
COMMENT ON COLUMN public.oil_measurement.measured_to IS 'Окончание периода замера добычи.';
COMMENT ON COLUMN public.oil_measurement.oil_volume_m3 IS 'Объём добытой нефти за период замера по скважине в целом, м³.';


-- Связь нагнетательных и добывающих скважин
CREATE TABLE public.well_connection (
    id uuid NOT NULL,
    injection_well_id uuid NOT NULL,
    production_well_id uuid NOT NULL,

    CONSTRAINT pk_well_connection PRIMARY KEY (id),

    CONSTRAINT fk_well_connection_injection_well_id
        FOREIGN KEY (injection_well_id)
        REFERENCES public.well (id)
        ON UPDATE NO ACTION ON DELETE NO ACTION,

    CONSTRAINT fk_well_connection_production_well_id
        FOREIGN KEY (production_well_id)
        REFERENCES public.well (id)
        ON UPDATE NO ACTION ON DELETE NO ACTION,

    CONSTRAINT uq_well_connection_1
        UNIQUE (injection_well_id, production_well_id),

    CONSTRAINT ck_well_connection_2
        CHECK (injection_well_id <> production_well_id)
);

COMMENT ON TABLE public.well_connection IS 'Связь нагнетательных и добывающих скважин';
COMMENT ON COLUMN public.well_connection.id IS 'Идентификатор связи скважин.';
COMMENT ON COLUMN public.well_connection.injection_well_id IS 'Идентификатор нагнетательной скважины.';
COMMENT ON COLUMN public.well_connection.production_well_id IS 'Идентификатор добывающей скважины.';

-- Связь скважины и пласта
CREATE TABLE public.well_formation (
    id uuid NOT NULL,
    well_id uuid NOT NULL,
    formation_id uuid NOT NULL,

    md_start_m numeric(14,3) NOT NULL,
    md_end_m numeric(14,3) NOT NULL,

    CONSTRAINT pk_well_formation
        PRIMARY KEY (id),

    CONSTRAINT fk_well_formation_well_id
        FOREIGN KEY (well_id)
        REFERENCES public.well (id)
        ON UPDATE NO ACTION ON DELETE NO ACTION,

    CONSTRAINT fk_well_formation_formation_id
        FOREIGN KEY (formation_id)
        REFERENCES public.formation (id)
        ON UPDATE NO ACTION ON DELETE NO ACTION,

    CONSTRAINT uq_well_formation_1
        UNIQUE (well_id, formation_id),

    CONSTRAINT ck_well_formation_md
        CHECK (
            md_start_m >= 0
            AND md_end_m > md_start_m
        )
);
COMMENT ON TABLE public.well_formation IS
    'Связь скважины и пласта';

COMMENT ON COLUMN public.well_formation.id IS
    'Идентификатор связи скважины и пласта.';

COMMENT ON COLUMN public.well_formation.well_id IS
    'Ссылка на скважину.';

COMMENT ON COLUMN public.well_formation.formation_id IS
    'Ссылка на пласт, вскрытый скважиной.';

COMMENT ON COLUMN public.well_formation.md_start_m IS
    'Начало интервала пласта по стволу данной скважины, м MD.';

COMMENT ON COLUMN public.well_formation.md_end_m IS
    'Конец интервала пласта по стволу данной скважины, м MD.';

ALTER TABLE public.frac_operation
ADD CONSTRAINT fk_frac_operation_well_formation
    FOREIGN KEY (well_id, formation_id)
    REFERENCES public.well_formation (well_id, formation_id);

COMMIT;
