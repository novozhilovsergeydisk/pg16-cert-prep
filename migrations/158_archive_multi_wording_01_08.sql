-- Архив прежних формулировок вопросов тем 01–08 перед добавлением явного указания множественного выбора.
-- Повторный запуск безопасен: копия добавляется только для одной причины и только один раз.

BEGIN;
SET LOCAL standard_conforming_strings = on;
LOCK TABLE questions IN SHARE ROW EXCLUSIVE MODE;

INSERT INTO question_archive (question_id, question_text, options, correct_answer, explanation, option_notes, reason)
SELECT q.id, q.question_text, q.options, q.correct_answer, q.explanation, q.option_notes,
       'Темы 01–08: явное указание множественного выбора (миграция 159)'
FROM questions q
JOIN categories c ON c.id = q.category_id
WHERE c.name LIKE '0_. %'
  AND q.question_text IN (
    'Что умеет утилита pg_ctl?',
    'Как узнать, включены ли контрольные суммы страниц в кластере?',
    'Что верно о справке в psql?',
    'Что верно для переменных psql?',
    'Что можно понять по стандартному приглашению psql?',
    'Что хранится в локальной памяти обслуживающего процесса?',
    'Что можно добавить в PostgreSQL расширениями, не меняя исходный код сервера?',
    'Для чего нужны блокировки на уровне таблиц?',
    'Запрос ждёт блокировку. Что поможет найти блокирующий сеанс или ограничить ожидание?',
    'Что верно для места, которое освободил обычный VACUUM?',
    'Таблица bloat — 6,6 МБ, автоочистка для неё отключена, других сеансов нет. После UPDATE каждой второй строки pgstattuple(''bloat'') показал: tuple_percent 60, dead_tuple_percent 30, free_percent 0,3. Выполнили VACUUM bloat. Что покажет pgstattuple теперь?',
    'К чему могут привести регулярные изменения данных, если отключить обычную автоочистку и не выполнять VACUUM и ANALYZE вручную?',
    'Что верно для контрольной точки?',
    'Почему изменённую страницу можно не записывать на диск сразу?',
    'Что верно для шаблонов баз данных и базы postgres?',
    'Администратор выполнил ALTER DATABASE appdb SET search_path = app, public. Что верно?',
    'Что верно для пути поиска search_path?'
  )
  AND NOT EXISTS (
    SELECT 1 FROM question_archive a
    WHERE a.question_id = q.id
      AND a.reason = 'Темы 01–08: явное указание множественного выбора (миграция 159)'
  );

DO $check$
DECLARE n integer;
BEGIN
    SELECT count(*) INTO n FROM question_archive
    WHERE reason = 'Темы 01–08: явное указание множественного выбора (миграция 159)';
    IF n <> 17 THEN
        RAISE EXCEPTION 'В архиве % копий вместо 17', n;
    END IF;
END
$check$;

COMMIT;
