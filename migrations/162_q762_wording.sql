-- Тема 06, вопрос 762: уточнена метрика размера heap; варианты и правильный ответ не меняются.
-- Источник: scripts/questions/162_q762_wording.js
-- Старая версия архивируется в той же транзакции до изменения текста.
-- Повторный запуск безопасен; ключи, варианты и пояснения должны остаться прежними.

BEGIN;
SET LOCAL standard_conforming_strings = on;
SET LOCAL lock_timeout = '3s';
SET LOCAL statement_timeout = '5s';
LOCK TABLE questions IN SHARE ROW EXCLUSIVE MODE;

INSERT INTO question_archive (question_id, question_text, options, correct_answer, explanation, option_notes, reason)
SELECT q.id, q.question_text, q.options, q.correct_answer, q.explanation, q.option_notes,
       'Тема 06: уточнена метрика размера таблицы в вопросе о VACUUM (миграция 162)'
FROM questions q
JOIN categories c ON c.id = q.category_id AND left(c.name, 3) = '06.'
WHERE q.question_text = 'Таблица t (n numeric) — 100 000 случайных чисел от 0 до 1, 4,3 МБ, автоочистка выключена, других сеансов нет. Четыре раза подряд выполняют UPDATE t SET n = n WHERE n < 0.5 и после каждого — VACUUM t. Каким будет размер таблицы после четвёртого раза?'
  AND q.correct_answer = 'B'
  AND NOT EXISTS (
    SELECT 1 FROM question_archive a
    WHERE a.question_id = q.id
      AND a.reason = 'Тема 06: уточнена метрика размера таблицы в вопросе о VACUUM (миграция 162)'
  );

DO $archive_check$
DECLARE n integer;
BEGIN
    SELECT count(*) INTO n FROM question_archive
    WHERE reason = 'Тема 06: уточнена метрика размера таблицы в вопросе о VACUUM (миграция 162)'
      AND question_text = 'Таблица t (n numeric) — 100 000 случайных чисел от 0 до 1, 4,3 МБ, автоочистка выключена, других сеансов нет. Четыре раза подряд выполняют UPDATE t SET n = n WHERE n < 0.5 и после каждого — VACUUM t. Каким будет размер таблицы после четвёртого раза?'
      AND correct_answer = 'B';
    IF n <> 1 THEN
        RAISE EXCEPTION 'Не найдена единственная архивная версия вопроса о повторном VACUUM';
    END IF;
END
$archive_check$;

DO $fix$
DECLARE fix record; matches integer; qid integer; k text;
BEGIN
    FOR fix IN SELECT * FROM (VALUES
        ('question', 'Таблица t (n numeric) — 100 000 случайных чисел от 0 до 1, 4,3 МБ, автоочистка выключена, других сеансов нет. Четыре раза подряд выполняют UPDATE t SET n = n WHERE n < 0.5 и после каждого — VACUUM t. Каким будет размер таблицы после четвёртого раза?', NULL, NULL, NULL, 'В учебном опыте таблицу t(n numeric) заполнили 100 000 случайных чисел от 0 до 1. По pg_relation_size(''t'') размер основного файла таблицы составил около 4,3 МБ. Автоочистку таблицы отключили, других сеансов не было. Четыре раза подряд выполняли UPDATE t SET n = n WHERE n < 0.5, после каждого — обычный VACUUM t (не VACUUM FULL). Какой размер pg_relation_size(''t'') зафиксировали после четвёртого цикла?')
    ) AS fixes(kind, question_text, opt_text, new_opt_text, old_text, new_text)
    LOOP
        -- Сначала ровно один вопрос по тексту (прежнему или новому), дальше всё только по его id.
        SELECT count(*), min(id) INTO matches, qid FROM questions
        WHERE question_text IN (fix.question_text, CASE WHEN fix.kind = 'question' THEN fix.new_text ELSE fix.question_text END);
        IF matches <> 1 THEN RAISE EXCEPTION 'Не найден единственный вопрос для исправления'; END IF;
        IF fix.kind = 'question' THEN
            UPDATE questions SET question_text = fix.new_text WHERE id = qid;
        ELSIF fix.kind = 'explanation' THEN
            PERFORM 1 FROM questions WHERE id = qid AND explanation IN (fix.old_text, fix.new_text);
            IF NOT FOUND THEN RAISE EXCEPTION 'Неожиданное пояснение вопроса'; END IF;
            UPDATE questions SET explanation = fix.new_text WHERE id = qid;
        ELSE
            SELECT count(*), min(o.key) INTO matches, k
            FROM questions q, jsonb_each_text(q.options) o
            WHERE q.id = qid AND o.value IN (fix.opt_text, coalesce(fix.new_opt_text, fix.opt_text));
            IF matches <> 1 THEN RAISE EXCEPTION 'Не найден единственный вариант ответа для исправления'; END IF;
            IF fix.new_text IS NOT NULL THEN
                PERFORM 1 FROM questions WHERE id = qid AND option_notes ->> k IN (fix.old_text, fix.new_text);
                IF NOT FOUND THEN RAISE EXCEPTION 'Неожиданное пояснение варианта'; END IF;
                UPDATE questions SET option_notes = jsonb_set(option_notes, ARRAY[k], to_jsonb(fix.new_text)) WHERE id = qid;
            END IF;
            IF fix.new_opt_text IS NOT NULL THEN
                UPDATE questions SET options = jsonb_set(options, ARRAY[k], to_jsonb(fix.new_opt_text)) WHERE id = qid;
            END IF;
        END IF;
    END LOOP;
END
$fix$;

DO $verify$
DECLARE n integer;
BEGIN
    SELECT count(*) INTO n
    FROM questions q
    JOIN categories c ON c.id = q.category_id AND left(c.name, 3) = '06.'
    JOIN question_archive a ON a.question_id = q.id
    WHERE q.question_text = 'В учебном опыте таблицу t(n numeric) заполнили 100 000 случайных чисел от 0 до 1. По pg_relation_size(''t'') размер основного файла таблицы составил около 4,3 МБ. Автоочистку таблицы отключили, других сеансов не было. Четыре раза подряд выполняли UPDATE t SET n = n WHERE n < 0.5, после каждого — обычный VACUUM t (не VACUUM FULL). Какой размер pg_relation_size(''t'') зафиксировали после четвёртого цикла?'
      AND q.correct_answer = 'B'
      AND a.reason = 'Тема 06: уточнена метрика размера таблицы в вопросе о VACUUM (миграция 162)'
      AND a.question_text = 'Таблица t (n numeric) — 100 000 случайных чисел от 0 до 1, 4,3 МБ, автоочистка выключена, других сеансов нет. Четыре раза подряд выполняют UPDATE t SET n = n WHERE n < 0.5 и после каждого — VACUUM t. Каким будет размер таблицы после четвёртого раза?'
      AND q.options IS NOT DISTINCT FROM a.options
      AND q.correct_answer IS NOT DISTINCT FROM a.correct_answer
      AND q.explanation IS NOT DISTINCT FROM a.explanation
      AND q.option_notes IS NOT DISTINCT FROM a.option_notes;
    IF n <> 1 THEN
        RAISE EXCEPTION 'Редакция вопроса или архив не прошли проверку';
    END IF;
END
$verify$;

COMMIT;
