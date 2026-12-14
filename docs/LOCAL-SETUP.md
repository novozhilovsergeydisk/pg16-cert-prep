# Локальная настройка для разработки

Эта инструкция описывает настройку локальной среды разработки для проекта pg16-cert-prep. Она дополняет основную [README.md](../README.md) специфичными шагами для macOS с общим PostgreSQL-кластером.

## Локальный PostgreSQL

### Общий кластер для нескольких проектов

На этой машине используется **общий PostgreSQL 17.11**, который обслуживает несколько проектов:
- **Расположение данных:** `~/Library/Application Support/PostgreSQL/17/data`
- **Порт:** 5432 (localhost-only)
- **Unix-сокет:** `~/Library/Caches/PostgreSQL/socket`
- **LaunchAgent:** `com.novozhilovsergey.pg-project-cluster`
- **Базы данных:** `pg16_cert_db`, `youdo_cabinet`

### Запуск PostgreSQL

LaunchAgent запускается автоматически при входе пользователя. Если база недоступна:

```bash
# Проверить доступность
pg_isready -h "$HOME/Library/Caches/PostgreSQL/socket" -p 5432 -d pg16_cert_db

# Если не отвечает, перезапустить LaunchAgent
launchctl kickstart -k gui/$(id -u)/com.novozhilovsergey.pg-project-cluster

# Если LaunchAgent не загружен
launchctl bootstrap gui/$(id -u) "$HOME/Library/LaunchAgents/com.novozhilovsergey.pg-project-cluster.plist"
```

### Отдельный Homebrew PostgreSQL

На машине также установлен **Homebrew PostgreSQL 17** на порту **5433**. Он не содержит `pg16_cert_db` и для этого проекта не используется.

---

## Настройка базы данных для разработки

### Вариант 1: Peer-аутентификация через Unix-сокет (рекомендуется)

Самый простой способ для локальной разработки — использовать peer-аутентификацию. PostgreSQL доверяет вашему пользователю ОС.

**Настройка `.env`:**

```bash
# .env для peer-аутентификации
PORT=3000
HOST=127.0.0.1
NODE_ENV=development

# Подключение через Unix-сокет
DB_HOST=/Users/YOUR_USERNAME/Library/Caches/PostgreSQL/socket
DB_PORT=5432
DB_NAME=pg16_cert_db
DB_USER=YOUR_USERNAME
DB_PASS=
# DB_PASS оставить пустым для peer-auth

# Почта (для разработки можно использовать Ethereal или локальный MailHog)
SMTP_HOST=smtp.ethereal.email
SMTP_PORT=587
SMTP_USER=your.ethereal@ethereal.email
SMTP_PASS=your_ethereal_password
SMTP_FROM=pg16-cert-prep@example.com

# Для разработки AUTH_SECRET не обязателен (генерируется случайно)
# В production обязателен: openssl rand -hex 32
# AUTH_SECRET=
```

**Преимущества:**
- Не нужно создавать отдельную роль
- Не нужно помнить пароль
- Не нужно настраивать `pg_hba.conf`

**Недостатки:**
- Работает только через Unix-сокет (localhost)
- Ваша роль ОС — владелец всех объектов БД

### Вариант 2: TCP-подключение с отдельной ролью

Для эмуляции production-окружения или если нужно TCP-подключение.

#### Шаг 1: Создать роль для приложения

```bash
psql -h "$HOME/Library/Caches/PostgreSQL/socket" -p 5432 -d pg16_cert_db << 'EOF'
-- Создать роль для приложения (если ещё не создана)
DO $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'cert_app') THEN
        CREATE ROLE cert_app LOGIN PASSWORD 'your_local_password_here';
    END IF;
END $$;

-- Выдать права на все таблицы
GRANT SELECT ON ALL TABLES IN SCHEMA public TO cert_app;
GRANT INSERT ON users, login_tokens, sessions, answer_log, exam_history, 
                training_batches, option_check_batches, option_check_answers,
                ai_conversations, ai_requests, ai_messages, ai_rejection_daily 
TO cert_app;
GRANT UPDATE ON users, login_tokens, sessions, ai_conversations, ai_requests, ai_rejection_daily 
TO cert_app;
GRANT DELETE ON login_tokens, sessions TO cert_app;
GRANT USAGE ON ALL SEQUENCES IN SCHEMA public TO cert_app;

-- Проверить права
SELECT grantee, privilege_type 
FROM information_schema.table_privileges 
WHERE table_name = 'questions' AND grantee = 'cert_app';
EOF
```

#### Шаг 2: Настроить `.env`

```bash
DB_HOST=127.0.0.1
DB_PORT=5432
DB_NAME=pg16_cert_db
DB_USER=cert_app
DB_PASS=your_local_password_here
```

#### Шаг 3: Убедиться, что `pg_hba.conf` разрешает TCP-подключения

```bash
# Проверить, есть ли правило для localhost
psql -h "$HOME/Library/Caches/PostgreSQL/socket" -p 5432 -d pg16_cert_db -c "SHOW hba_file;"
# Открыть файл и убедиться, что есть строка:
# host    all    all    127.0.0.1/32    scram-sha-256
```

Если строки нет, добавить и перезапустить PostgreSQL:
```bash
launchctl kickstart -k gui/$(id -u)/com.novozhilovsergey.pg-project-cluster
```

---

## Применение миграций

После создания БД нужно применить миграции.

### Автоматический способ (все миграции кроме 001 и 146)

```bash
cd /path/to/pg16-cert-prep
set -a && . ./.env && set +a

# Через psql с Unix-сокетом (peer-auth)
for f in migrations/*.sql; do
  case "$f" in 
    migrations/001_create_tasks.sql) 
      echo "Применяем $f (служебная таблица tasks)"
      psql -X -h "$HOME/Library/Caches/PostgreSQL/socket" -p 5432 \
           -d pg16_cert_db -v ON_ERROR_STOP=1 -f "$f"
      ;;
    migrations/146_runtime_roles.sql) 
      echo "Пропускаем $f (только для production с pg16_owner)"
      ;;
    *) 
      echo "Применяем $f"
      psql -X -h "$HOME/Library/Caches/PostgreSQL/socket" -p 5432 \
           -d pg16_cert_db -v ON_ERROR_STOP=1 \
           -v owner_email=your@email.com -f "$f"
      ;;
  esac
done
```

**Важно:**
- Миграция 017 требует переменную `owner_email` — укажите свой email, он станет первым админом
- Миграция 146 (`runtime_roles`) не применяется локально — она только для production с разделением ролей

### Проверка применения миграций

```bash
psql -h "$HOME/Library/Caches/PostgreSQL/socket" -p 5432 -d pg16_cert_db << 'EOF'
-- Проверить количество таблиц
SELECT COUNT(*) as tables FROM information_schema.tables 
WHERE table_schema = 'public' AND table_type = 'BASE TABLE';

-- Проверить количество вопросов
SELECT COUNT(*) as questions FROM questions;

-- Проверить количество категорий
SELECT COUNT(*) as categories FROM categories;
EOF
```

Ожидаемый результат:
- **23 таблицы** (или 22 без `tasks`)
- **880+ вопросов**
- **22 категории**

---

## Запуск приложения

### Разработка с автоперезапуском

```bash
npm run dev
```

Открыть http://localhost:3000

### Обычный запуск

```bash
npm start
```

---

## Запуск тестов

### Быстрые тесты (без браузера)

```bash
npm test
```

**Примечание:** Полный набор тестов занимает ~1 минуту. Для быстрой проверки можно запустить отдельные файлы:

```bash
# Только новые тесты офлайн-режима
node --test tests/offline-resume-pointer.test.js

# Только тесты безопасности
node --test tests/security.test.js
```

### Браузерные тесты (требуют Playwright)

```bash
npm run test:browser
```

**Требования:**
- Playwright установлен: `npx playwright install`
- Сервер запущен на порту 3000

---

## Таблица tasks для учёта работы

Служебная таблица `tasks` используется для учёта выполненных задач (см. CLAUDE.md, раздел "Порядок работы над задачей").

```bash
# Посмотреть последние задачи
psql -h "$HOME/Library/Caches/PostgreSQL/socket" -p 5432 -d pg16_cert_db \
  -c "SELECT id, status, started_at, finished_at, substring(title, 1, 80) 
      FROM tasks ORDER BY id DESC LIMIT 5;"
```

Эта таблица существует **только локально**, на production-сервере её нет.

---

## Различия локальной и production-среды

| Параметр | Локально | Production (appuse) |
|----------|----------|---------------------|
| PostgreSQL | 17.11 (общий кластер) | 16.14 |
| Node.js | 22.22.2 | 20.20.2 |
| Аутентификация БД | peer через Unix-сокет или TCP с cert_app | TCP с runtime-ролью |
| Роли БД | Одна роль-владелец или cert_app | pg16_owner (NOLOGIN) + runtime (миграция 146) |
| Таблица tasks | Есть | Нет |
| NODE_ENV | development | production |

**Важно:** Миграция 146 (разделение ролей) применяется **только на production** через административный runner `scripts/db-role-separation.js`. Локально она не нужна и пропускается.

---

## Troubleshooting

### База данных недоступна

```bash
# Проверить статус LaunchAgent
launchctl list | grep pg-project-cluster

# Посмотреть логи
tail -f ~/Library/Logs/PostgreSQL/postgresql.log

# Перезапустить
launchctl kickstart -k gui/$(id -u)/com.novozhilovsergey.pg-project-cluster
```

### Приложение не подключается к БД

```bash
# Проверить, что БД доступна
pg_isready -h "$HOME/Library/Caches/PostgreSQL/socket" -p 5432 -d pg16_cert_db

# Проверить подключение с реквизитами из .env
psql -h 127.0.0.1 -p 5432 -U cert_app -d pg16_cert_db -c "SELECT 1;"

# Проверить права роли
psql -h "$HOME/Library/Caches/PostgreSQL/socket" -p 5432 -d pg16_cert_db \
  -c "SELECT grantee, privilege_type FROM information_schema.table_privileges 
      WHERE table_name = 'questions' AND grantee = 'cert_app';"
```

### Тесты падают с "permission denied"

Это значит, что роль в `.env` не имеет прав на таблицы. Выполните SQL из раздела "Вариант 2: Шаг 1" для выдачи прав.

---

## См. также

- [README.md](../README.md) — основная документация
- [CLAUDE.md](../CLAUDE.md) — правила работы с проектом для агентов
- [AGENTS.md](../AGENTS.md) — правила деплоя на сервер
- [docs/DB-ROLE-SEPARATION.md](DB-ROLE-SEPARATION.md) — разделение ролей на production
