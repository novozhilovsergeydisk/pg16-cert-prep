-- Темы 01–08: явно указан множественный выбор в 17 вопросах, ключи и варианты не меняются.
-- Источник: scripts/questions/159_multi_wording_01_08.js
-- Повторный запуск безопасен: вопрос и вариант ищутся по тексту, прежнее или уже новое значение допустимо,
-- иначе пакет отменяется. Ключи ответов, число и порядок вариантов не меняются.

BEGIN;
SET LOCAL standard_conforming_strings = on;
LOCK TABLE questions IN SHARE ROW EXCLUSIVE MODE;

DO $fix$
DECLARE fix record; matches integer; qid integer; k text;
BEGIN
    FOR fix IN SELECT * FROM (VALUES
        ('question', 'Что умеет утилита pg_ctl?', NULL, NULL, NULL, 'Что умеет утилита pg_ctl? Выберите все подходящие варианты.'),
        ('question', 'Как узнать, включены ли контрольные суммы страниц в кластере?', NULL, NULL, NULL, 'Как узнать, включены ли контрольные суммы страниц в кластере? Выберите все подходящие способы.'),
        ('question', 'Что верно о справке в psql?', NULL, NULL, NULL, 'Что верно о справке в psql? Выберите все верные утверждения.'),
        ('question', 'Что верно для переменных psql?', NULL, NULL, NULL, 'Что верно для переменных psql? Выберите все верные утверждения.'),
        ('question', 'Что можно понять по стандартному приглашению psql?', NULL, NULL, NULL, 'Что можно понять по стандартному приглашению psql? Выберите все верные утверждения.'),
        ('question', 'Что хранится в локальной памяти обслуживающего процесса?', NULL, NULL, NULL, 'Что хранится в локальной памяти обслуживающего процесса? Выберите все подходящие варианты.'),
        ('question', 'Что можно добавить в PostgreSQL расширениями, не меняя исходный код сервера?', NULL, NULL, NULL, 'Что можно добавить в PostgreSQL расширениями, не меняя исходный код сервера? Выберите все подходящие варианты.'),
        ('question', 'Для чего нужны блокировки на уровне таблиц?', NULL, NULL, NULL, 'Для чего нужны блокировки на уровне таблиц? Выберите все подходящие варианты.'),
        ('question', 'Запрос ждёт блокировку. Что поможет найти блокирующий сеанс или ограничить ожидание?', NULL, NULL, NULL, 'Запрос ждёт блокировку. Что поможет найти блокирующий сеанс или ограничить ожидание? Выберите все подходящие способы.'),
        ('question', 'Что верно для места, которое освободил обычный VACUUM?', NULL, NULL, NULL, 'Что верно для места, которое освободил обычный VACUUM? Выберите все верные утверждения.'),
        ('question', 'Таблица bloat — 6,6 МБ, автоочистка для неё отключена, других сеансов нет. После UPDATE каждой второй строки pgstattuple(''bloat'') показал: tuple_percent 60, dead_tuple_percent 30, free_percent 0,3. Выполнили VACUUM bloat. Что покажет pgstattuple теперь?', NULL, NULL, NULL, 'Таблица bloat — 6,6 МБ, автоочистка для неё отключена, других сеансов нет. После UPDATE каждой второй строки pgstattuple(''bloat'') показал: tuple_percent 60, dead_tuple_percent 30, free_percent 0,3. Выполнили VACUUM bloat. Что покажет pgstattuple теперь? Выберите все верные утверждения.'),
        ('question', 'К чему могут привести регулярные изменения данных, если отключить обычную автоочистку и не выполнять VACUUM и ANALYZE вручную?', NULL, NULL, NULL, 'К чему могут привести регулярные изменения данных, если отключить обычную автоочистку и не выполнять VACUUM и ANALYZE вручную? Выберите все верные последствия.'),
        ('question', 'Что верно для контрольной точки?', NULL, NULL, NULL, 'Что верно для контрольной точки? Выберите все верные утверждения.'),
        ('question', 'Почему изменённую страницу можно не записывать на диск сразу?', NULL, NULL, NULL, 'Почему изменённую страницу можно не записывать на диск сразу? Выберите все верные причины.'),
        ('question', 'Что верно для шаблонов баз данных и базы postgres?', NULL, NULL, NULL, 'Что верно для шаблонов баз данных и базы postgres? Выберите все верные утверждения.'),
        ('question', 'Администратор выполнил ALTER DATABASE appdb SET search_path = app, public. Что верно?', NULL, NULL, NULL, 'Администратор выполнил ALTER DATABASE appdb SET search_path = app, public. Что верно? Выберите все верные утверждения.'),
        ('question', 'Что верно для пути поиска search_path?', NULL, NULL, NULL, 'Что верно для пути поиска search_path? Выберите все верные утверждения.')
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
