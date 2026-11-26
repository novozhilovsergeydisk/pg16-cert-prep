-- Восемь вопросов темы 13 по практикуму о разграничении доступа в PostgreSQL 16.
-- Источник: scripts/questions/151_access_practice.js
-- Повторный запуск безопасен; несовпадение ранее добавленного вопроса отменяет пакет.
-- https://www.postgresql.org/docs/16/ddl-priv.html
-- https://www.postgresql.org/docs/16/app-psql.html
-- https://www.postgresql.org/docs/16/sql-grant.html
-- https://www.postgresql.org/docs/16/sql-insert.html
-- https://www.postgresql.org/docs/16/sql-createfunction.html
-- https://www.postgresql.org/docs/16/sql-alterdefaultprivileges.html
-- https://www.postgresql.org/docs/16/sql-set-role.html
-- https://www.postgresql.org/docs/16/functions-info.html
-- https://www.postgresql.org/docs/16/predefined-roles.html
-- https://www.postgresql.org/docs/16/sql-copy.html
-- https://www.postgresql.org/docs/16/auth-peer.html
-- https://www.postgresql.org/docs/16/auth-username-maps.html
-- https://www.postgresql.org/docs/16/view-pg-ident-file-mappings.html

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
SELECT (SELECT id FROM categories WHERE left(name, 3) = '13.'), 'В выводе psql \dn+ у схемы alice поле Access privileges пусто, владелец — alice. У схемы public среди прав есть запись =U/pg_database_owner. Какие два утверждения верны?', '{"A":"Все роли получили USAGE на схему public","B":"В записи =U получателем указан владелец базы","C":"У alice по умолчанию есть USAGE и CREATE на свою схему","D":"Все роли получили USAGE и CREATE на схему alice"}'::jsonb, 'AC', 'У пустого поля и пустого имени получателя разный смысл. В первом случае действуют стандартные привилегии объекта. Во втором есть явная запись о выдаче права псевдороли PUBLIC.', '{"A":"Пустое имя перед знаком равенства обозначает PUBLIC. Буква U даёт право находить объекты в схеме.","B":"В записи =U/pg_database_owner роль после косой черты выдала привилегию. Получатель указан перед знаком равенства.","C":"Пустое поле у схемы alice означает исходные привилегии объекта. Для схемы это USAGE и CREATE у владельца.","D":"Для новой пользовательской схемы стандартные привилегии не предусматривают доступа для PUBLIC."}'::jsonb
UNION ALL
SELECT (SELECT id FROM categories WHERE left(name, 3) = '13.'), 'В таблице alice.t2(n integer, who text) нет ограничений, триггеров и политик RLS. У bob есть USAGE на схему. Из прав на таблицу ему выдали GRANT SELECT(n), INSERT ON alice.t2 TO bob. Какие две команды он выполнит?', '{"A":"SELECT n FROM alice.t2 WHERE who IS NULL","B":"SELECT n FROM alice.t2 WHERE n = 1","C":"INSERT INTO alice.t2(who) VALUES (''bob'') RETURNING who","D":"INSERT INTO alice.t2(n, who) VALUES (1, ''bob'')"}'::jsonb, 'BD', 'В GRANT список столбцов в скобках относится к привилегии непосредственно перед ним. Здесь SELECT ограничен столбцом n, а INSERT распространяется на оба столбца.', '{"A":"Условие читает who. Для столбца в WHERE тоже требуется SELECT.","B":"И в списке вывода, и в условии запроса указан столбец n. На него у bob есть SELECT.","C":"Для вставки права есть, но RETURNING who требует ещё и SELECT на who. Сервер отклонит всю команду.","D":"INSERT выдан на таблицу целиком. Оба значения заданы явно, читать столбцы для такой вставки не требуется."}'::jsonb
UNION ALL
SELECT (SELECT id FROM categories WHERE left(name, 3) = '13.'), 'bob вызывает alice.rows_t(). У него есть USAGE на схему и EXECUTE на функцию. Внутри SQL-функции SECURITY INVOKER выполняется SELECT * FROM alice.t. Все права на таблицу принадлежат alice. Что произойдёт?', '{"A":"Функция вернёт пустой набор строк","B":"Функция прочитает таблицу с правами alice","C":"Отказ при чтении таблицы alice.t","D":"Отказ при проверке EXECUTE на rows_t()"}'::jsonb, 'C', 'EXECUTE разрешает войти в функцию. SECURITY INVOKER определяет, чьи права проверяются внутри неё. Это режим по умолчанию.', '{"A":"Отсутствие права на таблицу приводит к ошибке доступа при выполнении SELECT.","B":"С правами владельца выполняется функция SECURITY DEFINER. Здесь установлен SECURITY INVOKER.","C":"Вызов разрешён. При чтении таблицы проверяются права bob, а SELECT ему не выдан.","D":"У bob уже есть право выполнить эту функцию. Ошибка возникает при выполнении запроса в её теле."}'::jsonb
UNION ALL
SELECT (SELECT id FROM categories WHERE left(name, 3) = '13.'), 'w1 наследует права writer и может выполнить SET ROLE writer. В схеме app обе роли могут создавать таблицы. Настроено ALTER DEFAULT PRIVILEGES FOR ROLE writer IN SCHEMA app GRANT SELECT ON TABLES TO reader. Других прав на таблицы у reader нет. w1 создаёт app.t1, выполняет SET ROLE writer и создаёт app.t2. На какие таблицы reader получит SELECT?', '{"A":"На app.t1","B":"На app.t2","C":"На app.t1 и app.t2","D":"Ни на одну из таблиц"}'::jsonb, 'B', 'Привилегии по умолчанию выбираются по текущей роли в момент создания объекта. Этим объясняется SET ROLE writer перед CREATE TABLE в практикуме.', '{"A":"Первую таблицу создала роль w1. Членство в writer позволяет пользоваться его правами, но не переносит его настройки для будущих объектов.","B":"При создании t2 текущей ролью был writer. Его настройка выдала reader привилегию на новую таблицу.","C":"У таблиц разные создатели. Указание IN SCHEMA app ограничивает схему и сохраняет условие FOR ROLE writer.","D":"После SET ROLE writer именно writer создаёт t2, хотя подключение открыл w1."}'::jsonb
UNION ALL
SELECT (SELECT id FROM categories WHERE left(name, 3) = '13.'), 'У bob есть USAGE на схему alice. У функции alice.f1() отозван EXECUTE у PUBLIC, и bob не получил его другим путём. Для будущих функций alice отозвала EXECUTE у PUBLIC, выдала его bob и создала alice.f2(). В \ddp видна запись bob=X/alice. Какую функцию bob сможет вызвать?', '{"A":"Функцию alice.f2()","B":"Ни одну из двух функций","C":"Функцию alice.f1()","D":"Обе функции в схеме alice"}'::jsonb, 'A', 'Метакоманда \ddp показывает настройки для будущих объектов. Права существующих функций можно увидеть через \df+ alice.f1 или проверить запросом SELECT has_function_privilege(''bob'', ''alice.f1()'', ''EXECUTE'').', '{"A":"f2 создана после настройки. Буква X обозначает EXECUTE, выданное роли bob при создании новой функции.","B":"У bob есть и USAGE на схему, и EXECUTE на f2, полученный при создании этой функции.","C":"f1 уже существовала. Для выдачи права на неё нужна отдельная команда GRANT EXECUTE ON FUNCTION.","D":"Настройки в выводе \\ddp относятся к созданию объектов. Прежние права f1 сохранились."}'::jsonb
UNION ALL
SELECT (SELECT id FROM categories WHERE left(name, 3) = '13.'), 'Сервис мониторинга должен читать все настройки сервера, видеть полную статистику чужих сеансов и вызывать функции мониторинга из группы pg_stat_scan_tables. Какой одной предопределённой роли достаточно?', '{"A":"pg_read_all_stats","B":"pg_read_all_settings","C":"pg_stat_scan_tables","D":"pg_monitor"}'::jsonb, 'D', 'Для сбора всех трёх видов сведений достаточно выдать pg_monitor. Права на чтение строк прикладных таблиц выдаются отдельно.', '{"A":"Даёт доступ к статистике, но не объединяет все три запрошенные возможности.","B":"Открывает значения параметров сервера. Права просмотра всей статистики сеансов выдаёт другая роль.","C":"Разрешает вызывать функции мониторинга, которые могут брать блокировки ACCESS SHARE на таблицы. Это одна из трёх составляющих pg_monitor.","D":"Входит в pg_read_all_settings, pg_read_all_stats и pg_stat_scan_tables."}'::jsonb
UNION ALL
SELECT (SELECT id FROM categories WHERE left(name, 3) = '13.'), 'Отчётному сервису нужен SELECT на все прикладные таблицы во всех схемах, а службе импорта — чтение файлов, доступных процессу PostgreSQL на сервере. Политик RLS нет. Какие предопределённые роли отвечают этим задачам в указанном порядке?', '{"A":"pg_read_all_data и pg_write_server_files","B":"pg_read_server_files и pg_read_all_data","C":"pg_read_all_data и pg_read_server_files","D":"pg_read_all_stats и pg_read_server_files"}'::jsonb, 'C', 'SELECT обращается к объектам базы. Когда COPY читает файл по серверному пути, его открывает серверный процесс. Этим операциям соответствуют разные полномочия.', '{"A":"Службе импорта требуется чтение существующих файлов. pg_write_server_files предоставляет возможность записи.","B":"В этом порядке отчётный сервис получает доступ к файлам сервера, а служба импорта — права чтения таблиц.","C":"Первая даёт права чтения данных и USAGE на схемы. Вторая разрешает серверные операции чтения файлов в пределах прав пользователя ОС, под которым работает PostgreSQL.","D":"Роль для статистики открывает сведения мониторинга. Для SELECT из прикладных таблиц нужна pg_read_all_data."}'::jsonb
UNION ALL
SELECT (SELECT id FROM categories WHERE left(name, 3) = '13.'), 'Обе роли alice и bob имеют LOGIN и CONNECT. Для их подключений через сокет первой подходит строка local all alice,bob peer map=stmap. После перечитывания конфигурации пользователь ОС student входит как alice, а как bob получает ошибку peer. В pg_ident_file_mappings видна одна запись карты stmap: student → alice. Какую строку добавить в pg_ident.conf?', '{"A":"stmap student bob","B":"stmap bob student","C":"student stmap bob","D":"stmap alice bob"}'::jsonb, 'A', 'Порядок полей в pg_ident.conf — карта, пользователь ОС, роль БД. Проверьте содержимое через pg_ident_file_mappings, перечитайте конфигурацию и откройте новое соединение под bob.', '{"A":"Это разрешает пользователю ОС student подключаться под ролью БД bob. Строку для alice нужно сохранить.","B":"Такая запись разрешила бы пользователю ОС bob подключаться как роль БД student.","C":"Первое поле задаёт имя карты. Правило в pg_hba.conf ссылается на stmap.","D":"Второе поле должно содержать имя пользователя ОС, открывающего соединение. Здесь это student."}'::jsonb;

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
    IF (SELECT count(*) FROM questions q JOIN question_seed n ON q.question_text = n.question_text) <> 8 THEN
        RAISE EXCEPTION 'Неверное число вопросов после добавления';
    END IF;
END
$check$;

COMMIT;
