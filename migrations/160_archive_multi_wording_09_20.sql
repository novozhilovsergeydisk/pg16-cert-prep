-- Архив прежних формулировок вопросов тем 09–20 перед добавлением явного указания множественного выбора.
-- Повторный запуск безопасен: копия добавляется только для одной причины и только один раз.

BEGIN;
SET LOCAL standard_conforming_strings = on;
LOCK TABLE questions IN SHARE ROW EXCLUSIVE MODE;

INSERT INTO question_archive (question_id, question_text, options, correct_answer, explanation, option_notes, reason)
SELECT q.id, q.question_text, q.options, q.correct_answer, q.explanation, q.option_notes,
       'Темы 09–20: явное указание множественного выбора (миграция 161)'
FROM questions q
JOIN categories c ON c.id = q.category_id
WHERE q.question_text IN (
    'Что верно для системного каталога?',
    'Что верно для ТП по умолчанию баз данных сразу после initdb при стандартных настройках размещения объектов?',
    'Что верно для табличных пространств?',
    'Что нужно, чтобы pg_basebackup мог подключиться по протоколу репликации?',
    'Что нужно, чтобы восстановить сервер из базовой копии с архивом журналов и затем запустить его как обычный, а не как реплику?',
    'Что запрещено на реплике в режиме горячего резерва?',
    'Что верно для каскадной репликации?',
    'Что верно для значения VmRSS в /proc/PID/status?',
    'Программа на C собрана для Linux x86-64 без оптимизации. Функция печатает адрес своей локальной переменной и вызывает саму себя ещё дважды. Что верно для трёх напечатанных адресов?
```
void show(int level)
{
    int local = level;
    printf("%d: %p\n", level, (void *) &local);
    if (level < 3)
        show(level + 1);
}
```',
    'Что верно для механизма OOM killer в Linux? PostgreSQL работает с restart_after_crash по умолчанию, postmaster продолжает работать.',
    'Что верно для строки «7f58aa3a8000-7f58aa3cd000 rw-p 00000000 00:00 0» в /proc/PID/maps?',
    'Как процессор переходит из пользовательского режима в режим ядра?',
    'Программа получила через mmap новую приватную анонимную область с правом записи. Физические страницы заранее не выделялись, обращений к области ещё не было; памяти достаточно. Что верно при самой первой записи в эту область?',
    'Что верно для функции write() в программе на C?',
    'Что верно для соединения Hash Join?'
  )
  AND NOT EXISTS (
    SELECT 1 FROM question_archive a
    WHERE a.question_id = q.id
      AND a.reason = 'Темы 09–20: явное указание множественного выбора (миграция 161)'
  );

DO $check$
DECLARE n integer;
BEGIN
    SELECT count(*) INTO n FROM question_archive
    WHERE reason = 'Темы 09–20: явное указание множественного выбора (миграция 161)';
    IF n <> 15 THEN
        RAISE EXCEPTION 'В архиве % копий вместо 15', n;
    END IF;
END
$check$;

COMMIT;
