-- Два вопроса раздела «08. Базы данных и схемы» о postgres_fdw, foreign tables и выполнении удалённого SQL через dblink.
-- Источник: scripts/questions/157_fdw_dblink.js
-- Повторный запуск безопасен; несовпадение ранее добавленного вопроса отменяет пакет.
-- https://www.postgresql.org/docs/16/postgres-fdw.html
-- https://www.postgresql.org/docs/16/contrib-dblink-function.html
-- https://www.postgresql.org/docs/16/contrib-dblink-exec.html

BEGIN;
SET LOCAL standard_conforming_strings = on;
LOCK TABLE questions IN SHARE ROW EXCLUSIVE MODE;

CREATE TEMP TABLE question_seed (
    category_id integer NOT NULL,
    question_text text NOT NULL UNIQUE,
    options jsonb NOT NULL,
    correct_answer text NOT NULL,
    explanation text NOT NULL,
    option_notes jsonb NOT NULL
) ON COMMIT DROP;

INSERT INTO question_seed
SELECT (SELECT id FROM categories WHERE left(name, 3) = '08.'), 'Приложению нужно читать удалённую таблицу orders обычным SELECT без передачи текста удалённого запроса в каждой команде. Данные должны оставаться на удалённом сервере. Что настроить?', '{"A":"Настроить dblink и передавать удалённый SELECT в каждом запросе","B":"Указать удалённую базу перед схемой в имени таблицы","C":"Включить postgres_fdw, создать foreign server, user mapping и foreign table","D":"Создать публикацию и подписку, чтобы читать локальную копию таблицы"}'::jsonb, 'C', 'postgres_fdw предоставляет удалённые таблицы как foreign tables. Для доступа включают расширение, настраивают foreign server и user mapping, затем создают foreign table или импортируют описание таблиц. Строки остаются на удалённом сервере.', '{"A":"dblink выполняет переданный SQL, но не создаёт отношение, которое можно запрашивать без текста удалённой команды.","B":"Имя отношения PostgreSQL может включать схему и таблицу, но не имя другой базы.","C":"Foreign table выглядит для локальных запросов как отношение, а postgres_fdw обращается к удалённой таблице без копирования её строк.","D":"Логическая репликация доставляет строки в локальную таблицу, а не оставляет их только на удалённом сервере."}'::jsonb
UNION ALL
SELECT (SELECT id FROM categories WHERE left(name, 3) = '08.'), 'В текущем сеансе уже открыто соединение dblink с именем remote. Нужно разово выполнить SELECT на удалённом сервере и получить его строки в локальном запросе; foreign table нет. Как вызвать функцию?', '{"A":"SELECT * FROM dblink(''remote'', ''SELECT id, name FROM public.items'') AS r(id bigint, name text)","B":"SELECT * FROM postgres_fdw(''remote'', ''SELECT id, name FROM public.items'') AS r(id bigint, name text)","C":"SELECT * FROM dblink_exec(''remote'', ''SELECT id, name FROM public.items'')","D":"SELECT * FROM remote.public.items"}'::jsonb, 'A', 'Функция dblink принимает имя соединения и текст удалённой команды. Результат имеет тип record, поэтому в FROM нужно указать псевдоним и структуру возвращаемых столбцов.', '{"A":"dblink возвращает record; список столбцов с типами задают в определении псевдонима результата.","B":"postgres_fdw — расширение и оболочка для foreign tables, а не функция удалённого выполнения SQL.","C":"dblink_exec предназначена для команд без набора строк и возвращает статус выполнения.","D":"Обычная ссылка на отношение не может включать имя другой базы PostgreSQL."}'::jsonb;

DO $check$
DECLARE candidate record; matches integer;
BEGIN
    FOR candidate IN SELECT * FROM question_seed LOOP
        SELECT count(*) INTO matches FROM questions q
        WHERE regexp_replace(trim(q.question_text), '[[:space:]]+', ' ', 'g') =
              regexp_replace(trim(candidate.question_text), '[[:space:]]+', ' ', 'g');
        IF matches > 1 OR (matches = 1 AND NOT EXISTS (
            SELECT 1 FROM questions q WHERE q.question_text = candidate.question_text
              AND q.category_id = candidate.category_id AND q.options = candidate.options
              AND q.correct_answer = candidate.correct_answer AND q.explanation = candidate.explanation
              AND q.option_notes = candidate.option_notes
        )) THEN
            RAISE EXCEPTION 'Конфликт содержимого или повтор нового вопроса';
        END IF;
    END LOOP;
END
$check$;

INSERT INTO questions(category_id, question_text, options, correct_answer, explanation, option_notes)
SELECT n.* FROM question_seed n
WHERE NOT EXISTS (SELECT 1 FROM questions q WHERE q.question_text = n.question_text);

DO $check$
BEGIN
    IF (SELECT count(*) FROM questions q JOIN question_seed n ON q.question_text = n.question_text) <> 2 THEN
        RAISE EXCEPTION 'Неверное число вопросов после добавления';
    END IF;
END
$check$;

COMMIT;
