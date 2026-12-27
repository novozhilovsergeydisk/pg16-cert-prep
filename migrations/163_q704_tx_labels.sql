-- Тема 05, вопрос 704: транзакции обозначены T1/T2 вместо A/B, «точки сохранения» заменены на SAVEPOINT; смысл и ключ не меняются.
-- Источник: scripts/questions/163_q704_tx_labels.js
-- Повторный запуск безопасен: вопрос и вариант ищутся по тексту, прежнее или уже новое значение допустимо,
-- иначе пакет отменяется. Ключи ответов, число и порядок вариантов не меняются.

BEGIN;
SET LOCAL standard_conforming_strings = on;
LOCK TABLE questions IN SHARE ROW EXCLUSIVE MODE;

DO $fix$
DECLARE fix record; matches integer; qid integer; k text;
BEGIN
    FOR fix IN SELECT * FROM (VALUES
        ('question', 'В t одна зафиксированная строка. A на Read Committed прочитала её обычным SELECT. B без точек сохранения обновила строку и оставила транзакцию открытой; других блокировок строки нет. A выполняет SELECT xmin, xmax, * FROM t. Что она увидит?', NULL, NULL, NULL, 'В t одна зафиксированная строка. Первая транзакция (T1) на Read Committed прочитала её обычным SELECT. Вторая транзакция (T2) без SAVEPOINT обновила строку и оставила транзакцию открытой; других блокировок строки нет. T1 выполняет SELECT xmin, xmax, * FROM t. Что она увидит?'),
        ('explanation', 'В t одна зафиксированная строка. Первая транзакция (T1) на Read Committed прочитала её обычным SELECT. Вторая транзакция (T2) без SAVEPOINT обновила строку и оставила транзакцию открытой; других блокировок строки нет. T1 выполняет SELECT xmin, xmax, * FROM t. Что она увидит?', NULL, NULL, 'В заданном сценарии UPDATE записывает номер B в xmax старой версии. Пока B не завершилась, обычное чтение A видит эту старую версию. Когда B зафиксирует изменения, следующий запрос A на Read Committed увидит новую версию. В общем случае xmax может быть идентификатором MultiXact, и его нельзя всегда считать номером изменившей транзакции.', 'В заданном сценарии UPDATE записывает номер T2 в xmax старой версии. Пока T2 не завершилась, обычное чтение T1 видит эту старую версию. Когда T2 зафиксирует изменения, следующий запрос T1 на Read Committed увидит новую версию. В общем случае xmax может быть идентификатором MultiXact, и его нельзя всегда считать номером изменившей транзакции.'),
        ('option', 'В t одна зафиксированная строка. Первая транзакция (T1) на Read Committed прочитала её обычным SELECT. Вторая транзакция (T2) без SAVEPOINT обновила строку и оставила транзакцию открытой; других блокировок строки нет. T1 выполняет SELECT xmin, xmax, * FROM t. Что она увидит?', 'Старую версию с xmax = 0 до фиксации транзакции B', 'Старую версию с xmax = 0 до фиксации T2', 'xmax записывается сразу при UPDATE, а видимость решают снимок и статус B.', 'xmax записывается сразу при UPDATE, а видимость решают снимок и статус T2.'),
        ('option', 'В t одна зафиксированная строка. Первая транзакция (T1) на Read Committed прочитала её обычным SELECT. Вторая транзакция (T2) без SAVEPOINT обновила строку и оставила транзакцию открытой; других блокировок строки нет. T1 выполняет SELECT xmin, xmax, * FROM t. Что она увидит?', 'Старую версию, в xmax уже номер транзакции B', 'Старую версию, в xmax уже номер T2', 'B заменила версию, но её изменения ещё не зафиксированы, поэтому в снимок A они не попадают.', 'T2 заменила версию, но её изменения ещё не зафиксированы, поэтому в снимок T1 они не попадают.'),
        ('option', 'В t одна зафиксированная строка. Первая транзакция (T1) на Read Committed прочитала её обычным SELECT. Вторая транзакция (T2) без SAVEPOINT обновила строку и оставила транзакцию открытой; других блокировок строки нет. T1 выполняет SELECT xmin, xmax, * FROM t. Что она увидит?', 'Новую версию, созданную транзакцией B', 'Новую версию, созданную T2', NULL, NULL),
        ('option', 'В t одна зафиксированная строка. Первая транзакция (T1) на Read Committed прочитала её обычным SELECT. Вторая транзакция (T2) без SAVEPOINT обновила строку и оставила транзакцию открытой; других блокировок строки нет. T1 выполняет SELECT xmin, xmax, * FROM t. Что она увидит?', 'Запрос будет ждать завершения транзакции B', 'Запрос будет ждать завершения T2', NULL, NULL)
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

COMMIT;
