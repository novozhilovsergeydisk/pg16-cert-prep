// Два вопроса раздела «08. Базы данных и схемы» о доступе к удалённым данным.
// Пересборка: node scripts/gen-questions.js scripts/questions/157_fdw_dblink.js
const { S, questions } = require('../lib/question-builder')();
const docs = 'https://www.postgresql.org/docs/16/';
const source = (...pages) => { questions.at(-1).sources = pages; };

S('08', 'Приложению нужно читать удалённую таблицу orders обычным SELECT без передачи текста удалённого запроса в каждой команде. Данные должны оставаться на удалённом сервере. Что настроить?', [
    ['Включить postgres_fdw, создать foreign server, user mapping и foreign table', true, 'Foreign table выглядит для локальных запросов как отношение, а postgres_fdw обращается к удалённой таблице без копирования её строк.'],
    ['Настроить dblink и передавать удалённый SELECT в каждом запросе', false, 'dblink выполняет переданный SQL, но не создаёт отношение, которое можно запрашивать без текста удалённой команды.'],
    ['Создать публикацию и подписку, чтобы читать локальную копию таблицы', false, 'Логическая репликация доставляет строки в локальную таблицу, а не оставляет их только на удалённом сервере.'],
    ['Указать удалённую базу перед схемой в имени таблицы', false, 'Имя отношения PostgreSQL может включать схему и таблицу, но не имя другой базы.'],
], 'postgres_fdw предоставляет удалённые таблицы как foreign tables. Для доступа включают расширение, настраивают foreign server и user mapping, затем создают foreign table или импортируют описание таблиц. Строки остаются на удалённом сервере.');
source(docs + 'postgres-fdw.html');

S('08', 'В текущем сеансе уже открыто соединение dblink с именем remote. Нужно разово выполнить SELECT на удалённом сервере и получить его строки в локальном запросе; foreign table нет. Как вызвать функцию?', [
    ["SELECT * FROM dblink_exec('remote', 'SELECT id, name FROM public.items')", false, 'dblink_exec предназначена для команд без набора строк и возвращает статус выполнения.'],
    ["SELECT * FROM dblink('remote', 'SELECT id, name FROM public.items') AS r(id bigint, name text)", true, 'dblink возвращает record; список столбцов с типами задают в определении псевдонима результата.'],
    ['SELECT * FROM remote.public.items', false, 'Обычная ссылка на отношение не может включать имя другой базы PostgreSQL.'],
    ["SELECT * FROM postgres_fdw('remote', 'SELECT id, name FROM public.items') AS r(id bigint, name text)", false, 'postgres_fdw — расширение и оболочка для foreign tables, а не функция удалённого выполнения SQL.'],
], 'Функция dblink принимает имя соединения и текст удалённой команды. Результат имеет тип record, поэтому в FROM нужно указать псевдоним и структуру возвращаемых столбцов.');
source(docs + 'contrib-dblink-function.html', docs + 'contrib-dblink-exec.html');

module.exports = {
    migration: '157_fdw_dblink',
    header: 'Два вопроса раздела «08. Базы данных и схемы» о postgres_fdw, foreign tables и выполнении удалённого SQL через dblink.',
    seed: 20270114,
    target: { '08': 2 },
    strictInsert: true,
    questions,
};
