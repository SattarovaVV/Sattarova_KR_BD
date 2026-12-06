-- 1. Типы ГРП
SELECT * FROM public.frac_type;

-- 2. Типы этапов
SELECT * FROM public.step_type;

-- 3. Жидкости ГРП
SELECT * FROM public.frac_fluid;

-- 4. Проппанты
SELECT * FROM public.proppant;

-- 5. Оборудование
SELECT * FROM public.equipment;

-- 6. Допустимые этапы для типов ГРП
SELECT * FROM public.allowed_step;

-- 7. Скважины
SELECT * FROM public.well;

-- 8. Пласты
SELECT * FROM public.formation;

-- 9. Связи нагнетательных и добывающих скважин
SELECT * FROM public.well_connection;

-- 10. Операции ГРП
SELECT * FROM public.frac_operation;

-- 11. Стадии ГРП
SELECT * FROM public.frac_stage;

-- 12. Этапы стадий
SELECT * FROM public.stage_step;

-- 13. Закачка жидкости
SELECT * FROM public.fluid_injection;

-- 14. Расход проппанта
SELECT * FROM public.proppant_usage;

-- 15. Использование оборудования
SELECT * FROM public.step_equipment;

-- 16. Замеры добычи нефти
SELECT * FROM public.oil_measurement;