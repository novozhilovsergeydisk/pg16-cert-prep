# Автоматизация проверок безопасности

Этот документ описывает автоматические проверки безопасности, добавленные в проект для раннего обнаружения уязвимостей и устаревших версий.

## Доступные команды

### 1. npm run security-check

Проверяет зависимости на известные уязвимости.

```bash
npm run security-check
```

**Что проверяет:**
- Все production-зависимости на CVE из npm advisory database
- Игнорирует devDependencies (не используются на production)

**Результат:**
- ✓ `found 0 vulnerabilities` — всё хорошо
- ✗ Список уязвимостей → нужно обновить пакеты

**Когда запускать:**
- Перед каждым коммитом (автоматически через `precommit`)
- После `npm install` новых зависимостей
- Раз в неделю для проверки новых CVE

---

### 2. npm run check-versions

Проверяет версии Node.js и PostgreSQL на соответствие требованиям и приближение к EOL.

```bash
npm run check-versions
```

**Что проверяет:**

#### Node.js
- Минимальная версия: 20+
- Рекомендуемая версия: 22+
- EOL статус:
  - ✓ OK: >180 дней до EOL
  - ℹ INFO: 90-180 дней до EOL
  - ⚠ WARNING: <90 дней до EOL
  - ✗ CRITICAL: EOL прошёл

#### PostgreSQL
- Минимальная версия: 14+
- Рекомендуемая версия: 17+
- EOL статус (аналогично Node.js)

**Пример вывода:**
```
=== Runtime Versions Check ===

Checking Node.js...
  Current version: v22.22.2
  ✓ Version meets requirements
  ℹ INFO: EOL in 137 days (2027-04-30)

Checking PostgreSQL...
  Current version: 17.4
  ✓ Version meets requirements
  ✓ EOL in 1064 days (2029-11-08)

==============================
✓ All checks passed
```

**Когда запускать:**
- Раз в месяц для мониторинга приближения к EOL
- После обновления Node.js или PostgreSQL
- Перед планированием крупных обновлений

---

### 3. npm run precommit

Комбинированная проверка перед коммитом (выполняется вручную, НЕ автоматически).

```bash
npm run precommit
```

**Что делает:**
1. `npm run security-check` — проверка зависимостей
2. `npm run test:quick` — 3 быстрых теста (~10 сек)

**Результат:**
- Все проверки прошли → можно коммитить
- Что-то упало → исправить перед коммитом

**Примечание:** Эта команда НЕ запускается автоматически при `git commit`. Для автоматизации нужно установить git hooks (см. ниже).

---

## Автоматизация через Git Hooks (опционально)

Git hooks позволяют автоматически запускать проверки при `git commit` и `git push`.

### Установка hooks

```bash
bash scripts/setup-git-hooks.sh
```

**Что устанавливается:**

#### pre-commit hook
Запускается автоматически при `git commit`:
1. `npm audit --omit=dev` — проверка зависимостей
2. `node scripts/check-runtime-versions.js` — проверка версий (warning only)
3. `npm run test:quick` — быстрые тесты

**Время выполнения:** ~10-15 секунд

#### pre-push hook
Запускается автоматически при `git push`:
1. `npm test` — полный набор тестов (unit + api)
2. `npm audit --omit=dev` — проверка зависимостей

**Время выполнения:** ~30 секунд

### Обход hooks (не рекомендуется)

Если нужно временно пропустить проверки:

```bash
# Пропустить pre-commit
git commit --no-verify -m "message"

# Пропустить pre-push
git push --no-verify
```

**Когда допустимо:**
- Коммит WIP (work in progress) для сохранения состояния
- Критический hotfix, когда тесты падают не по вашей вине
- Коммит исправления самих тестов

**Когда НЕ допустимо:**
- Обычный коммит с рабочим кодом
- Push в main перед деплоем

### Удаление hooks

```bash
rm .git/hooks/pre-commit
rm .git/hooks/pre-push
```

---

## Мониторинг EOL дат

### Текущие EOL даты (обновлено 14.12.2026)

| Продукт | Версия | EOL дата | Дней до EOL | Статус |
|---------|--------|----------|-------------|--------|
| Node.js | 20 | 2026-04-30 | ~137 | ⚠ Скоро |
| Node.js | 22 | 2027-04-30 | ~502 | ✓ OK |
| Node.js | 24 | 2028-04-30 | ~867 | ✓ OK |
| PostgreSQL | 14 | 2028-11-12 | ~1064 | ✓ OK |
| PostgreSQL | 15 | 2029-11-11 | ~1429 | ✓ OK |
| PostgreSQL | 16 | 2028-11-09 | ~1061 | ✓ OK |
| PostgreSQL | 17 | 2029-11-08 | ~1426 | ✓ OK |

### Обновление EOL дат в коде

Если вышла новая версия или изменились даты, обновить `scripts/check-runtime-versions.js`:

```javascript
const EOL_DATES = {
    'node-26': '2029-04-30',  // добавить новую версию
    'postgres-18': '2030-11-14',  // добавить новую версию
    // ...
};
```

### Источники EOL информации

- **Node.js:** https://github.com/nodejs/release#release-schedule
- **PostgreSQL:** https://www.postgresql.org/support/versioning/
- **API (опционально):** https://endoflife.date/api/

---

## Реагирование на проблемы

### Найдена уязвимость в зависимости

**1. Оценить серьёзность:**
```bash
npm audit --omit=dev
```

Смотреть:
- **Severity:** critical > high > moderate > low
- **Exploitable:** напрямую ли используется уязвимый код?
- **Production:** используется ли на production или только в dev?

**2. Обновить зависимость:**
```bash
# Автоматическое исправление (если возможно)
npm audit fix --omit=dev

# Проверить, что исправилось
npm audit --omit=dev
```

**3. Если автофикс не помог:**
```bash
# Посмотреть детали
npm audit --omit=dev --json

# Вручную обновить проблемную зависимость
npm update <package-name>

# Или принудительно до конкретной версии
npm install <package-name>@<fixed-version>
```

**4. Проверить совместимость:**
```bash
npm test
npm run test:all
```

**5. Закоммитить исправление:**
```bash
git add package.json package-lock.json
git commit -m "fix(deps): update <package> to fix CVE-YYYY-XXXXX"
```

**6. Задеплоить:**
См. [DEPLOYMENT-CHECKLIST.md](DEPLOYMENT-CHECKLIST.md)

---

### Приближается EOL runtime

**Сценарий:** `npm run check-versions` показывает `⚠ WARNING: EOL in 60 days`

**План действий:**

**1. Оценить масштаб обновления:**
- Minor update (22.1 → 22.2) — низкий риск
- Major update (20 → 22) — средний риск, нужно тестирование

**2. Проверить совместимость:**
- Прочитать release notes новой версии
- Проверить breaking changes
- Локально протестировать на новой версии

**3. Локальное обновление и тестирование:**
```bash
# Установить новую версию (например, через nvm)
nvm install 22
nvm use 22

# Запустить тесты
npm test
npm run test:all
npm run test:browser

# Запустить сервер и проверить вручную
npm start
```

**4. Если всё работает — обновить на сервере:**
См. [deploy/README.md](../deploy/README.md) для адресной установки runtime

**5. Обновить документацию:**
- README.md — требуемая версия
- package.json — engines.node
- docs/SECURITY-AUTOMATION.md — EOL таблица (этот файл)

---

### Critical: EOL прошёл

**Если `check-versions` показывает `✗ CRITICAL: EOL passed`:**

**Немедленные действия:**
1. Запланировать обновление на ближайшую неделю
2. Проверить, есть ли известные уязвимости в текущей версии
3. Оценить риски продолжения использования

**Не паниковать, но не игнорировать:**
- EOL ≠ мгновенная уязвимость
- EOL = больше нет security patches
- Любая новая CVE останется неисправленной

---

## CI/CD интеграция (GitHub Actions)

Пример workflow для автоматических проверок при каждом push:

```yaml
# .github/workflows/security.yml
name: Security Checks

on:
  push:
    branches: [main, develop]
  pull_request:
    branches: [main]
  schedule:
    # Еженедельная проверка новых CVE
    - cron: '0 9 * * 1'  # Каждый понедельник в 9:00 UTC

jobs:
  security-audit:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v3
      
      - name: Setup Node.js
        uses: actions/setup-node@v3
        with:
          node-version: '22'
      
      - name: Install dependencies
        run: npm ci
      
      - name: Security audit
        run: npm run security-check
      
      - name: Check runtime versions
        run: npm run check-versions
  
  tests:
    runs-on: ubuntu-latest
    services:
      postgres:
        image: postgres:17
        env:
          POSTGRES_DB: pg16_cert_db
          POSTGRES_PASSWORD: postgres
        options: >-
          --health-cmd pg_isready
          --health-interval 10s
          --health-timeout 5s
          --health-retries 5
    steps:
      - uses: actions/checkout@v3
      
      - name: Setup Node.js
        uses: actions/setup-node@v3
        with:
          node-version: '22'
      
      - name: Install dependencies
        run: npm ci
      
      - name: Run tests
        run: npm test
```

---

## Troubleshooting

### npm audit показывает уязвимости в devDependencies

**Решение:** Это нормально. `npm run security-check` использует `--omit=dev`, чтобы игнорировать devDependencies, так как они не попадают на production.

---

### check-versions не находит PostgreSQL

**Причина:** `psql` не в PATH (частое на macOS).

**Решение:** Это не критично. Скрипт проверяет несколько путей и выводит `ℹ INFO`, если не нашёл. PostgreSQL может быть установлен в нестандартном месте.

---

### pre-commit hook замедляет коммиты

**Варианты:**
1. Использовать `git commit --no-verify` для WIP-коммитов
2. Убрать `test:quick` из pre-commit, оставить только `security-check`
3. Удалить hook вовсе и запускать `npm run precommit` вручную

---

## Метрики и отчётность

### Как часто запускать проверки

| Проверка | Частота | Команда |
|----------|---------|---------|
| Security audit | Перед каждым коммитом | `npm run security-check` |
| Runtime versions | Раз в месяц | `npm run check-versions` |
| Полный аудит | Раз в квартал | `npm audit` + ручная проверка зависимостей |

### Ведение журнала обновлений

Рекомендуется вести журнал критических обновлений безопасности:

```markdown
# Security Updates Log

## 2026-12-14
- Проверка: npm audit — 0 vulnerabilities
- Node.js v22.22.2: 137 дней до EOL
- PostgreSQL 17.4: 1064 дня до EOL

## 2026-11-20
- Обновлён express 5.0.0 → 5.2.1 (CVE-2024-XXXXX)
- Тесты: 252/252 passed
- Деплой: appuse успешно
```

---

## См. также

- [security-audit-2026-12-14.md](security-audit-2026-12-14.md) — полный аудит безопасности
- [DEPLOYMENT-CHECKLIST.md](DEPLOYMENT-CHECKLIST.md) — чеклист деплоя
- [TESTING.md](TESTING.md) — документация по тестам
- [../deploy/README.md](../deploy/README.md) — установка и обновление runtime на сервере
