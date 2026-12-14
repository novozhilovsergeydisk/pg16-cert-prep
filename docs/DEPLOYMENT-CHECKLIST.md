# Deployment Checklist — Чеклист выпуска на сервер

Этот чеклист обобщает правила из [AGENTS.md](../AGENTS.md) и [CLAUDE.md](../CLAUDE.md) в единый пошаговый список для безопасного деплоя.

**Важно:** Выпуск на сервер выполняется **только через git** (commit → push → fetch → pull). Никакие другие способы доставки (`scp`, `rsync`, `tar`, правка файлов на сервере) не допускаются.

---

## Перед началом работы

- [ ] Локальная БД `pg16_cert_db` доступна:
  ```bash
  pg_isready -h "$HOME/Library/Caches/PostgreSQL/socket" -p 5432 -d pg16_cert_db
  ```
  Если недоступна, перезапустить LaunchAgent:
  ```bash
  launchctl kickstart -k gui/$(id -u)/com.novozhilovsergey.pg-project-cluster
  ```

---

## Локальная разработка и проверка

### Во время работы

- [ ] Следовать правилам безопасности из CLAUDE.md:
  - Не выводить пароли и токены
  - Не читать `.env` через Read или `cat`
  - Секреты передавать через переменные окружения
  - В диагностике БД не выводить `err.message` (может содержать хост и пользователя)

- [ ] Соблюдать требования к коду:
  - Ограничения по времени на всех уровнях (соединение 3с, запрос 5с, HTTP 15с)
  - Ошибки не глотать молча: `noteError(res, err)` или `logError('место', err)`
  - Пользователю — понятное сообщение (не "Ошибка запроса")

### После реализации

- [ ] Прогнать релевантные тесты:
  ```bash
  # Быстрая проверка
  node --test tests/offline-resume-pointer.test.js tests/api.test.js
  
  # Или полный набор (если время позволяет)
  npm test
  ```
  
  **Результат:** Тесты проходят без ошибок

- [ ] Проверить безопасность зависимостей:
  ```bash
  npm audit --omit=dev
  ```
  
  **Ожидаемый результат:** `0 vulnerabilities`

### Анализ изменений

- [ ] Выполнить `git status && git diff`
- [ ] Проанализировать результат:
  - Могут ли изменения нарушить существующий код?
  - Нет ли в диффе чувствительных данных?
  - Соответствует ли код требованиям безопасности?
  - Нет ли случайных отладочных `console.log()`?

- [ ] Подготовить описание для коммита по Conventional Commits:
  - `feat(scope): description` — новая функция
  - `fix(scope): description` — исправление
  - `docs(scope): description` — документация
  - `refactor(scope): description` — рефакторинг
  - `test(scope): description` — тесты
  - `chore(scope): description` — рутинные задачи

---

## Миграции БД (если есть)

### Локальная проверка

- [ ] Создать резервную копию локальной БД:
  ```bash
  pg_dump -h "$HOME/Library/Caches/PostgreSQL/socket" -p 5432 \
    -d pg16_cert_db -Fc -f ~/backups/pg16_cert_db_$(date +%Y%m%d_%H%M%S).dump
  ```

- [ ] Применить миграцию локально:
  ```bash
  psql -X -h "$HOME/Library/Caches/PostgreSQL/socket" -p 5432 \
    -d pg16_cert_db -v ON_ERROR_STOP=1 -f migrations/NNN_description.sql
  ```

- [ ] Проверить успешность:
  ```bash
  psql -h "$HOME/Library/Caches/PostgreSQL/socket" -p 5432 -d pg16_cert_db \
    -c "SELECT COUNT(*) FROM new_table;" # или другая проверка
  ```

- [ ] Прогнать тесты с новой схемой:
  ```bash
  npm test
  ```

### Команда для сервера (подготовить, НЕ выполнять)

- [ ] Подготовить команду для применения на сервере:
  ```bash
  # Это будет выполняться на appuse после деплоя
  set -a && . /var/www/pg16-cert-prep/.env && set +a
  sudo -u postgres pg_dump -h localhost -p 5432 -U postgres \
    -d pg16_cert_db -Fc -f /root/backups/pg16_cert_db_$(date +%Y%m%d_%H%M%S).dump
  PGPASSWORD="$DB_PASS" psql -h "$DB_HOST" -p "$DB_PORT" -U "$DB_USER" \
    -d "$DB_NAME" -v ON_ERROR_STOP=1 -f /var/www/pg16-cert-prep/migrations/NNN_description.sql
  ```

---

## Коммит и push

**Только после явного разрешения пользователя.**

- [ ] Добавить файлы в индекс:
  ```bash
  git add <измененные файлы>
  ```

- [ ] Проверить, что добавлено:
  ```bash
  git status
  git diff --cached
  ```

- [ ] Убедиться, что `.env` и другие секреты НЕ попали в коммит

- [ ] Создать коммит:
  ```bash
  git commit -m "type(scope): description
  
  - Change 1
  - Change 2
  - Change 3"
  ```

- [ ] Push в main:
  ```bash
  git push
  ```
  
  **Результат:** `To github.com:..., XXX..YYY main -> main`

---

## Деплой на сервер appuse

**Только после явного разрешения пользователя.**

### Перед применением изменений

- [ ] Проверить состояние сервера и соседних сайтов:
  ```bash
  ssh appuse "systemctl status pg16-cert-prep --no-pager -l | head -20"
  ssh appuse "curl -s -o /dev/null -w '%{http_code}' http://localhost:3010" # pg16-cert-prep
  ssh appuse "curl -s -o /dev/null -w '%{http_code}' http://localhost:3020" # youdo
  ```
  
  **Ожидаемый результат:** Службы работают (200 OK), соседние сайты доступны

- [ ] Получить новые коммиты:
  ```bash
  ssh appuse "cd /var/www/pg16-cert-prep && git fetch"
  ```

- [ ] Посмотреть, что будет применено:
  ```bash
  ssh appuse "cd /var/www/pg16-cert-prep && git log HEAD..origin/main --oneline"
  ```
  
  **Проверить:** Коммиты соответствуют ожидаемым

- [ ] Проверить чистоту рабочей копии:
  ```bash
  ssh appuse "cd /var/www/pg16-cert-prep && git status"
  ```
  
  **Ожидаемый результат:** `nothing to commit, working tree clean`
  
  **⚠️ Если есть изменения или untracked файлы — ОСТАНОВИТЬСЯ и сообщить пользователю!**
  
  Не чистить и не "чинить" самостоятельно. Это может означать, что была ручная правка или незакоммиченные изменения.

### Резервная копия (для миграций БД или критичных изменений)

- [ ] Создать резервную копию БД на сервере:
  ```bash
  ssh appuse "sudo -u postgres pg_dump -h localhost -p 5432 -U postgres \
    -d <DB_NAME> -Fc -f /root/backups/pg16_cert_db_$(date +%Y%m%d_%H%M%S).dump"
  ```

- [ ] Проверить успешность копии:
  ```bash
  ssh appuse "ls -lh /root/backups/pg16_cert_db_*.dump | tail -1"
  ```

### Применение изменений

- [ ] Применить git pull:
  ```bash
  ssh appuse "cd /var/www/pg16-cert-prep && git pull --ff-only"
  ```
  
  **Ожидаемый результат:** `Fast-forward`, список измененных файлов

- [ ] Если менялись зависимости (package.json), установить:
  ```bash
  ssh appuse "cd /var/www/pg16-cert-prep && npm ci --omit=dev"
  ```

### Миграции БД (если есть)

**⚠️ Только после резервной копии!**

- [ ] Применить миграцию на сервере:
  ```bash
  ssh appuse "cd /var/www/pg16-cert-prep && \
    set -a && . ./.env && set +a && \
    PGPASSWORD=\"\$DB_PASS\" psql -h \"\$DB_HOST\" -p \"\$DB_PORT\" \
      -U \"\$DB_USER\" -d \"\$DB_NAME\" -v ON_ERROR_STOP=1 \
      -f migrations/NNN_description.sql"
  ```

- [ ] Проверить успешность миграции:
  ```bash
  ssh appuse "cd /var/www/pg16-cert-prep && \
    set -a && . ./.env && set +a && \
    PGPASSWORD=\"\$DB_PASS\" psql -h \"\$DB_HOST\" -p \"\$DB_PORT\" \
      -U \"\$DB_USER\" -d \"\$DB_NAME\" \
      -c 'SELECT COUNT(*) FROM new_table;'"
  ```

### Перезапуск службы (только если менялся серверный код)

- [ ] Определить, нужен ли перезапуск:
  - **Да:** если менялись `server.js`, `src/**/*.js`, `package.json`
  - **Нет:** если только `public/**/*.js`, `docs/**`, `tests/**`

- [ ] Если нужен перезапуск:
  ```bash
  ssh appuse "sudo systemctl restart pg16-cert-prep"
  ```

- [ ] Проверить статус после перезапуска:
  ```bash
  ssh appuse "systemctl status pg16-cert-prep --no-pager -l | head -20"
  ```
  
  **Ожидаемый результат:** `Active: active (running)`, нет ошибок в логах

---

## Финальная проверка

### Проверка работоспособности

- [ ] Проверить HTTP-доступность:
  ```bash
  curl -s -o /dev/null -w '%{http_code}\n' https://your-domain.com
  ```
  
  **Ожидаемый результат:** `200`

- [ ] Проверить основные функции (вручную в браузере):
  - [ ] Главная страница открывается
  - [ ] Вход работает (если менялась аутентификация)
  - [ ] Основная функциональность работает

- [ ] Проверить логи на наличие ошибок:
  ```bash
  ssh appuse "journalctl -u pg16-cert-prep -n 50 --no-pager"
  ```
  
  **Проверить:** Нет критических ошибок

### Проверка соседних сайтов

- [ ] Убедиться, что соседние проекты не пострадали:
  ```bash
  ssh appuse "curl -s -o /dev/null -w '%{http_code}' http://localhost:3020" # youdo
  # и другие, если есть
  ```
  
  **Ожидаемый результат:** `200` для каждого

---

## Учёт выполнения

- [ ] Записать выполнение в таблицу `tasks` локальной БД:
  ```bash
  psql -X -h "$HOME/Library/Caches/PostgreSQL/socket" -p 5432 -d pg16_cert_db << 'EOF'
  INSERT INTO tasks (title, status, started_at, finished_at) VALUES (
    'Описание выполненной задачи: что сделано, коммит XXXXXXX, 
     выложено на сервер appuse git pull --ff-only успешно, 
     миграции NNN применены (или "без миграций"), 
     служба перезапущена (или "не требовалось"), проверка OK.',
    'done',
    now() - interval '1 hour',
    now()
  );
  EOF
  ```

- [ ] Проверить запись:
  ```bash
  psql -X -h "$HOME/Library/Caches/PostgreSQL/socket" -p 5432 -d pg16_cert_db \
    -c "SELECT id, status, substring(title, 1, 100) FROM tasks ORDER BY id DESC LIMIT 1;"
  ```

---

## Откат (в случае проблем)

### Откат кода

```bash
# На сервере
ssh appuse "cd /var/www/pg16-cert-prep && git log --oneline -5"
ssh appuse "cd /var/www/pg16-cert-prep && git reset --hard PREV_COMMIT_HASH"
ssh appuse "sudo systemctl restart pg16-cert-prep"
```

### Откат БД

```bash
# Восстановление из резервной копии
ssh appuse "sudo -u postgres pg_restore -h localhost -p 5432 -U postgres \
  -d <DB_NAME> --clean --if-exists /root/backups/pg16_cert_db_TIMESTAMP.dump"
```

**⚠️ Откат БД уничтожит все данные, добавленные после резервной копии!**

---

## Частые проблемы

### "working tree not clean" на сервере

**Причина:** На сервере есть незакоммиченные изменения или untracked файлы.

**Действие:**
1. Остановиться, не делать `git reset` или `git clean`
2. Сообщить пользователю
3. Выяснить причину (возможно, была ручная правка или незавершенный деплой)

### Миграция упала с ошибкой

**Действие:**
1. Не паниковать — транзакция откатилась автоматически (если был BEGIN)
2. Проверить логи ошибки
3. Исправить миграцию локально
4. Создать новый коммит с исправлением
5. Повторить деплой

### Служба не запускается после деплоя

**Действие:**
1. Проверить логи: `journalctl -u pg16-cert-prep -n 100 --no-pager`
2. Проверить синтаксис: `node --check server.js`
3. Проверить зависимости: `npm ci --omit=dev`
4. Если не помогает — откатить код

---

## См. также

- [AGENTS.md](../AGENTS.md) — правила выпуска только через git
- [CLAUDE.md](../CLAUDE.md) — порядок работы над задачей, требования к коду
- [LOCAL-SETUP.md](LOCAL-SETUP.md) — локальная настройка для разработки
- [DB-ROLE-SEPARATION.md](DB-ROLE-SEPARATION.md) — разделение ролей БД на production
