-- Темы 09–20: явно указан множественный выбор в 15 вопросах, ключи и варианты не меняются.
-- Источник: scripts/questions/161_multi_wording_09_20.js
-- Повторный запуск безопасен: вопрос и вариант ищутся по тексту, прежнее или уже новое значение допустимо,
-- иначе пакет отменяется. Ключи ответов, число и порядок вариантов не меняются.

BEGIN;
SET LOCAL standard_conforming_strings = on;
LOCK TABLE questions IN SHARE ROW EXCLUSIVE MODE;

DO $fix$
DECLARE fix record; matches integer; qid integer; k text;
BEGIN
    FOR fix IN SELECT * FROM (VALUES
        ('question', 'Что верно для системного каталога?', NULL, NULL, NULL, 'Что верно для системного каталога? Выберите все верные утверждения.'),
        ('question', 'Что верно для ТП по умолчанию баз данных сразу после initdb при стандартных настройках размещения объектов?', NULL, NULL, NULL, 'Что верно для ТП по умолчанию баз данных сразу после initdb при стандартных настройках размещения объектов? Выберите все верные утверждения.'),
        ('question', 'Что верно для табличных пространств?', NULL, NULL, NULL, 'Что верно для табличных пространств? Выберите все верные утверждения.'),
        ('question', 'Что нужно, чтобы pg_basebackup мог подключиться по протоколу репликации?', NULL, NULL, NULL, 'Что нужно, чтобы pg_basebackup мог подключиться по протоколу репликации? Выберите все необходимые условия.'),
        ('question', 'Что нужно, чтобы восстановить сервер из базовой копии с архивом журналов и затем запустить его как обычный, а не как реплику?', NULL, NULL, NULL, 'Что нужно, чтобы восстановить сервер из базовой копии с архивом журналов и затем запустить его как обычный, а не как реплику? Выберите все необходимые условия.'),
        ('question', 'Что запрещено на реплике в режиме горячего резерва?', NULL, NULL, NULL, 'Что запрещено на реплике в режиме горячего резерва? Выберите все запрещённые действия.'),
        ('question', 'Что верно для каскадной репликации?', NULL, NULL, NULL, 'Что верно для каскадной репликации? Выберите все верные утверждения.'),
        ('question', 'Что верно для значения VmRSS в /proc/PID/status?', NULL, NULL, NULL, 'Что верно для значения VmRSS в /proc/PID/status? Выберите все верные утверждения.'),
        ('question', 'Программа на C собрана для Linux x86-64 без оптимизации. Функция печатает адрес своей локальной переменной и вызывает саму себя ещё дважды. Что верно для трёх напечатанных адресов?
```
void show(int level)
{
    int local = level;
    printf("%d: %p\n", level, (void *) &local);
    if (level < 3)
        show(level + 1);
}
```', NULL, NULL, NULL, 'Программа на C собрана для Linux x86-64 без оптимизации. Функция печатает адрес своей локальной переменной и вызывает саму себя ещё дважды. Что верно для трёх напечатанных адресов? Выберите все верные утверждения.
```
void show(int level)
{
    int local = level;
    printf("%d: %p\n", level, (void *) &local);
    if (level < 3)
        show(level + 1);
}
```'),
        ('question', 'Что верно для механизма OOM killer в Linux? PostgreSQL работает с restart_after_crash по умолчанию, postmaster продолжает работать.', NULL, NULL, NULL, 'Что верно для механизма OOM killer в Linux? PostgreSQL работает с restart_after_crash по умолчанию, postmaster продолжает работать. Выберите все верные утверждения.'),
        ('question', 'Что верно для строки «7f58aa3a8000-7f58aa3cd000 rw-p 00000000 00:00 0» в /proc/PID/maps?', NULL, NULL, NULL, 'Что верно для строки «7f58aa3a8000-7f58aa3cd000 rw-p 00000000 00:00 0» в /proc/PID/maps? Выберите все верные утверждения.'),
        ('question', 'Как процессор переходит из пользовательского режима в режим ядра?', NULL, NULL, NULL, 'Как процессор переходит из пользовательского режима в режим ядра? Выберите все подходящие способы.'),
        ('question', 'Программа получила через mmap новую приватную анонимную область с правом записи. Физические страницы заранее не выделялись, обращений к области ещё не было; памяти достаточно. Что верно при самой первой записи в эту область?', NULL, NULL, NULL, 'Программа получила через mmap новую приватную анонимную область с правом записи. Физические страницы заранее не выделялись, обращений к области ещё не было; памяти достаточно. Что верно при самой первой записи в эту область? Выберите все верные утверждения.'),
        ('question', 'Что верно для функции write() в программе на C?', NULL, NULL, NULL, 'Что верно для функции write() в программе на C? Выберите все верные утверждения.'),
        ('question', 'Что верно для соединения Hash Join?', NULL, NULL, NULL, 'Что верно для соединения Hash Join? Выберите все верные утверждения.')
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
