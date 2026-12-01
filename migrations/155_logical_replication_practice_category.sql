-- Отдельная тренировочная категория, недоступная для экзамена.
BEGIN;
LOCK TABLE categories IN SHARE ROW EXCLUSIVE MODE;

INSERT INTO categories(name, in_exam, exam_allowed)
SELECT '22. Логическая репликация — практикум', false, false
WHERE NOT EXISTS (SELECT 1 FROM categories WHERE left(name, 3) = '22.');

DO $check$
BEGIN
    IF (SELECT count(*) FROM categories WHERE left(name, 3) = '22.') <> 1
       OR NOT EXISTS (
           SELECT 1 FROM categories
           WHERE name = '22. Логическая репликация — практикум' AND NOT in_exam AND NOT exam_allowed
       ) THEN
        RAISE EXCEPTION 'Не найдена единственная ожидаемая тренировочная категория логической репликации';
    END IF;
END
$check$;

COMMIT;
