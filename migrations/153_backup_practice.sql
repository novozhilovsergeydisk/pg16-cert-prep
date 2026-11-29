-- Два вопроса темы 14 по Практике+: завершение сегмента WAL и проверка окончания восстановления.
-- Источник: scripts/questions/153_backup_practice.js
-- Повторный запуск безопасен; несовпадение ранее добавленного вопроса отменяет пакет.
-- https://www.postgresql.org/docs/16/functions-admin.html
-- https://www.postgresql.org/docs/16/app-pgreceivewal.html
-- https://www.postgresql.org/docs/16/hot-standby.html
-- https://www.postgresql.org/docs/16/continuous-archiving.html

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
SELECT (SELECT id FROM categories WHERE left(name, 3) = '14.'), 'pg_receivewal получает WAL основного кластера. Вы зафиксировали контрольную вставку, а текущий сегмент ещё не завершён. Что выполнить на основном кластере, чтобы закрыть этот сегмент и затем дождаться его появления в архиве?', '{"A":"SELECT pg_create_restore_point(''check'')","B":"CHECKPOINT","C":"SELECT pg_switch_wal()","D":"SELECT pg_current_wal_lsn()"}'::jsonb, 'C', 'Переключение сегмента и получение файла архивом — два события. Сначала закрывают сегмент на основном кластере, затем проверяют, что получатель записал его как завершённый файл.', '{"A":"Функция добавляет именованную отметку в WAL. Сегмент с такой отметкой может оставаться текущим.","B":"Команда выполняет контрольную точку. Она сама по себе не требует переключения сегмента.","C":"Функция переключает журнал на следующий сегмент. После этого проверьте появление завершённого файла в архиве.","D":"Функция показывает позицию записи WAL. Текущий сегмент от этого не меняется."}'::jsonb
UNION ALL
SELECT (SELECT id FROM categories WHERE left(name, 3) = '14.'), 'Кластер запустили из базовой копии с recovery.signal, без целевой точки. В журнале уже сказано, что он принимает подключения для чтения. Как подтвердить, что восстановление завершилось перед проверкой базы, созданной после копирования?', '{"A":"pg_is_in_recovery() вернула false","B":"pg_isready сообщает о приёме подключений","C":"SHOW transaction_read_only вернула on","D":"pg_last_wal_replay_lsn() вернула позицию"}'::jsonb, 'A', 'Согласованное состояние позволяет читать уже восстановленные данные. Для проверки результата восстановления до конца архива сначала убеждаются, что сервер вышел из recovery, затем проверяют контрольные данные.', '{"A":"Сервер больше не находится в режиме восстановления. Теперь можно проверить наличие базы и контрольных строк.","B":"При включённом hot_standby сервер может принимать запросы для чтения до того, как применит все доступные записи WAL.","C":"Режим чтения совместим с продолжающимся восстановлением. Он также может быть задан для обычной сессии.","D":"Это последняя воспроизведённая позиция WAL. Значение показывает ход воспроизведения, но не доказывает, что оно завершилось."}'::jsonb;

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
