-- Четыре вопроса темы 15 по лекции и практикуму о физической репликации.
-- Источник: scripts/questions/154_physical_replication_practice.js
-- Повторный запуск безопасен; несовпадение ранее добавленного вопроса отменяет пакет.
-- https://www.postgresql.org/docs/16/app-pgbasebackup.html
-- https://www.postgresql.org/docs/16/warm-standby.html
-- https://www.postgresql.org/docs/16/monitoring-stats.html
-- https://www.postgresql.org/docs/16/hot-standby.html
-- https://www.postgresql.org/docs/16/warm-standby-failover.html
-- https://www.postgresql.org/docs/16/runtime-config-replication.html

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
SELECT (SELECT id FROM categories WHERE left(name, 3) = '15.'), 'Вы разворачиваете потоковую реплику PostgreSQL 16 из копии pg_basebackup -R. Какие настройки уже подготовлены в каталоге копии?', '{"A":"standby.signal включает режим реплики, restore_command задаёт подключение к источнику WAL","B":"recovery.signal включает режим реплики, primary_conninfo задаёт подключение к источнику WAL","C":"standby.signal включает режим реплики, primary_conninfo задаёт подключение к источнику WAL","D":"recovery.signal включает режим реплики, restore_command задаёт подключение к источнику WAL"}'::jsonb, 'C', 'Сигнальный файл определяет режим запуска, а строка подключения задаёт источник потока WAL.', '{"A":"restore_command извлекает сегменты из архива. Для потокового подключения используется primary_conninfo.","B":"Режим реплики включает standby.signal. Файл recovery.signal служит для целевого восстановления, например из архива WAL.","C":"Ключ -R создаёт standby.signal и дописывает primary_conninfo в postgresql.auto.conf. При запуске сервер входит в режим реплики и использует эти параметры для потокового подключения.","D":"Для режима реплики нужен standby.signal, а для подключения по потоку — primary_conninfo."}'::jsonb
UNION ALL
SELECT (SELECT id FROM categories WHERE left(name, 3) = '15.'), 'На основном сервере в pg_stat_replication значения sent_lsn, write_lsn и flush_lsn равны 0/4000300, а replay_lsn равен 0/4000200. Запись о фиксации вставки находится между этими позициями. Что следует из отчёта реплики?', '{"A":"WAL с фиксацией сохранён на диске реплики, но ещё не применён","B":"WAL с фиксацией отправлен, но запись на диск реплики ещё не подтверждена","C":"WAL с фиксацией применён, но новый снимок ждёт подтверждения от источника","D":"WAL с фиксацией записан на реплике, но сброс на диск ещё не подтверждён"}'::jsonb, 'A', 'Сохранение WAL на диске и его применение — отдельные этапы. Видимость вставки на реплике зависит от применения записи о фиксации.', '{"A":"flush_lsn дошёл до записи о фиксации, а replay_lsn ещё нет. На момент отчёта новый снимок на этой реплике ещё не видел вставку.","B":"write_lsn и flush_lsn уже прошли позицию записи о фиксации. Реплика подтвердила и запись, и сброс WAL на диск.","C":"replay_lsn ещё не дошёл до записи о фиксации. После её применения вставка видна в новых снимках без дополнительного подтверждения от источника.","D":"flush_lsn подтверждает сброс WAL на диск. Отстаёт позиция применения replay_lsn."}'::jsonb
UNION ALL
SELECT (SELECT id FROM categories WHERE left(name, 3) = '15.'), 'Во время сетевого сбоя реплика потеряла связь с основным сервером. Часть клиентов может ещё иметь к нему доступ. Что сделать перед pg_promote(), чтобы исключить split brain?', '{"A":"Гарантированно остановить прежний основной сервер или исключить запись на него","B":"Дождаться окончания wal_receiver_timeout и проверить, что приёмник WAL отключился","C":"Дождаться совпадения позиций получения и применения WAL на реплике","D":"Перевести клиентский DNS на реплику и дождаться истечения времени кеширования"}'::jsonb, 'A', 'Потеря связи между узлами не доказывает отказ основного сервера. Перед повышением реплики нужно гарантировать, что остаётся единственный сервер, на который можно писать.', '{"A":"При повышении реплика становится самостоятельным сервером на запись. До этого нужно лишить старый сервер возможности принимать запись, в том числе по уже открытым соединениям.","B":"Тайм-аут подтверждает отсутствие трафика по соединению репликации. Основной сервер может по-прежнему обслуживать клиентов в другом сегменте сети.","C":"Равные позиции показывают, что реплика применила полученный WAL. Они ничего не говорят о том, может ли старый сервер принимать новые записи.","D":"Смена DNS не завершает уже открытые соединения и не исключает запись клиентов, которые знают прежний адрес."}'::jsonb
UNION ALL
SELECT (SELECT id FROM categories WHERE left(name, 3) = '15.'), 'На реплике задано recovery_min_apply_delay = ''5min''. WAL со свежей вставкой и её COMMIT уже получен, но новый SELECT ещё не видит строку. Что PostgreSQL откладывает этим параметром?', '{"A":"Сброс на диск сегмента WAL с этой транзакцией","B":"Создание новых снимков для запросов к таблице","C":"Применение всех записей WAL этой транзакции","D":"Применение записи о фиксации транзакции"}'::jsonb, 'D', 'Задержка считается от времени фиксации на основном сервере. Если передача WAL заняла весь заданный интервал, дополнительное ожидание может не понадобиться.', '{"A":"Параметр регулирует применение WAL. Полученный журнал по-прежнему записывается и сбрасывается на диск.","B":"Запросы получают снимки без такой задержки и видят состояние, доступное на момент снимка.","C":"Задержка относится к записи о фиксации. Другие записи WAL могут быть воспроизведены раньше.","D":"При воспроизведении записи COMMIT сервер ждёт, пока с момента фиксации на основном сервере пройдёт заданный интервал. До этого изменения транзакции не видны снимкам на реплике."}'::jsonb;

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
    IF (SELECT count(*) FROM questions q JOIN question_seed n ON q.question_text = n.question_text) <> 4 THEN
        RAISE EXCEPTION 'Неверное число вопросов после добавления';
    END IF;
END
$check$;

COMMIT;
