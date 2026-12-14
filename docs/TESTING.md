# Стратегия тестирования

Эта документация описывает типы тестов в проекте, когда какой набор запускать и как добавлять новые тесты.

## Структура тестов

Всего **49 тестовых файлов** в каталоге `tests/`, разделённых на категории:

### 1. Unit-тесты (быстрые, без HTTP)
Тесты бизнес-логики, валидации данных, утилит. Не требуют запущенного сервера.

**Файлы:** 19 файлов
- `offline-resume-pointer.test.js` — функция `latestDrafts()`
- `option-length.test.js` — проверка длины вариантов ответов
- `option-balance.test.js` — баланс верных/неверных вариантов
- `option-checks.test.js` — проверки формулировок вариантов
- `explanation-fixes.test.js` — исправления пояснений
- `configuration-practice.test.js` — практические задания по конфигурации
- `object-basics.test.js` — основы объектов PostgreSQL
- `question-replacements.test.js` — замены вопросов
- `process-memory.test.js` — вопросы о памяти процесса
- `syscalls.test.js` — вопросы о системных вызовах
- `planner.test.js` — вопросы о планировщике
- `query-protocol.test.js` — протокол запросов
- `acid-questions.test.js` — вопросы о ACID
- `ddl-locks.test.js` — блокировки DDL
- `codex-review-fixes.test.js` — исправления по ревью Codex
- `codex-recheck-fixes.test.js` — повторная проверка Codex
- `row-locks.test.js` — блокировки строк
- `networks.test.js` — основы сетей
- `logical-replication.test.js` — логическая репликация

**Команда:**
```bash
npm run test:unit
```

**Время выполнения:** ~5-15 секунд

---

### 2. API-тесты (средние, требуют БД)
Тесты HTTP API, аутентификации, безопасности. Требуют подключения к БД.

**Файлы:** 5 файлов
- `api.test.js` — основные эндпоинты API
- `logging.test.js` — логирование запросов
- `security.test.js` — безопасность (XSS, CSRF, заголовки)
- `mail-tls.test.js` — TLS для почты
- `security-limits.test.js` — лимиты безопасности

**Команда:**
```bash
npm run test:api
```

**Время выполнения:** ~10-20 секунд

---

### 3. Тесты вопросов (медленные, требуют БД)
Проверка согласованности вопросов с лекциями, правильности формулировок.

**Файлы:** 13 файлов (все `*-lecture.test.js`)
- `architecture-lecture.test.js` — Раздел 01: Архитектура
- `configuration-lecture.test.js` — Раздел 02: Конфигурация
- `psql-lecture.test.js` — Раздел 03: psql
- `installation-lecture.test.js` — Раздел 04: Установка
- `isolation-lecture.test.js` — Раздел 05: Изоляция
- `databases-lecture.test.js` — Раздел 06: Базы данных
- `low-level-lecture.test.js` — Раздел 07: Низкоуровневая работа
- `catalog-lecture.test.js` — Раздел 08: Каталог
- `tablespaces-lecture.test.js` — Раздел 10: Табличные пространства
- `vacuum-lecture.test.js` — Раздел 06: VACUUM
- `monitoring-lecture.test.js` — Раздел 11: Мониторинг
- `access-lecture.test.js` — Раздел 12: Права доступа
- `backup-lecture.test.js` — Раздел 13: Резервное копирование

**Команда:**
```bash
npm run test:questions
```

**Время выполнения:** ~20-40 секунд

---

### 4. Браузерные тесты (медленные, требуют Playwright)
End-to-end тесты в реальном браузере.

**Файлы:** 8 файлов
- `browser.test.js` — базовая навигация
- `navigation-browser.test.js` — навигация по сайту
- `practice-resume.test.js` — возобновление практики
- `exam-overview.test.js` — обзор экзамена
- `exam-review.test.js` — разбор экзамена
- `adaptive-stats.test.js` — адаптивная статистика
- `networks-browser.test.js` — раздел "Основы сетей"
- `offline-browser.test.js` — офлайн-режим

**Требования:**
- Playwright установлен: `npx playwright install`
- Сервер запущен на `localhost:3000`

**Команда:**
```bash
npm run test:browser
```

**Время выполнения:** ~30-60 секунд

---

### 5. Офлайн-тесты (медленные, требуют Playwright + БД)
Тесты синхронизации офлайн-данных.

**Файлы:** 1 файл
- `offline-sync.test.js` — синхронизация результатов

**Команда:**
```bash
npm run test:offline
```

**Время выполнения:** ~20-30 секунд

---

### 6. AI-тесты (требуют Python + AI gateway)
Тесты интеграции с AI-моделью.

**Файлы:** 2 файла + Python-тесты
- `ai.test.js` — API для AI
- `ai-browser.test.js` — AI в браузере
- `gateway/test_*.py` — Python-тесты gateway

**Команда:**
```bash
npm run test:ai
```

**Время выполнения:** ~10-20 секунд (без реальных запросов к модели)

---

### 7. Тесты безопасности (медленные, последовательные)
Специализированные тесты безопасности, запускаются последовательно.

**Файлы:** 3 файла
- `security.test.js` — общая безопасность
- `mail-tls.test.js` — TLS для почты
- `security-limits.test.js` — лимиты

**Команда:**
```bash
npm run test:security
```

**Флаги:** `--test-concurrency=1` (последовательный запуск)

**Время выполнения:** ~15-25 секунд

---

### 8. Тесты разделения ролей БД (требуют PostgreSQL 16)
Проверка административного runner для production.

**Файлы:** 1 файл
- `db-role-separation.test.js` — разделение ролей

**Требования:**
- PostgreSQL 16 собран из исходников
- Переменная `PG16_TEST_BIN` указывает на бинарники PG16

**Команда:**
```bash
PG16_TEST_BIN=/path/to/postgresql16/bin npm run test:db-roles
```

**Время выполнения:** ~1-2 минуты

---

## Когда какой набор запускать

### При разработке (после каждого изменения)

**Быстрая проверка:**
```bash
npm run test:quick
```

Запускает 3 ключевых теста:
- `offline-resume-pointer.test.js` — новая функция
- `api.test.js` — основные эндпоинты
- `security.test.js` — базовая безопасность

**Время:** ~5-10 секунд  
**Цель:** Убедиться, что ничего критичного не сломалось

---

### Перед коммитом

**Стандартный набор:**
```bash
npm test
```

Запускает `test:unit` + `test:api` (24 файла):
- Все unit-тесты
- Все API-тесты

**Время:** ~15-30 секунд  
**Цель:** Проверить бизнес-логику и API без браузерных тестов

---

### Перед деплоем

**Полный набор (без AI и db-roles):**
```bash
npm run test:all
npm run test:browser
```

**Время:** ~1-2 минуты  
**Цель:** Максимальная уверенность перед выпуском

---

### После изменений в вопросах

```bash
npm run test:questions
```

**Время:** ~20-40 секунд  
**Цель:** Проверить согласованность с лекциями

---

### После изменений в офлайн-режиме

```bash
npm run test:unit          # offline-resume-pointer
npm run test:offline       # offline-sync
npm run test:browser       # offline-browser
```

**Время:** ~1 минута  
**Цель:** Проверить офлайн-функциональность end-to-end

---

### После изменений в безопасности

```bash
npm run test:security
npm audit --omit=dev
```

**Время:** ~20 секунд  
**Цель:** Проверить защиты и зависимости

---

## Как добавить новый тест

### 1. Создать файл

```bash
# В каталоге tests/
touch tests/my-feature.test.js
```

### 2. Структура теста

```javascript
const {test} = require('node:test');
const assert = require('node:assert/strict');

// Для API-тестов
const request = require('http'); // или используй существующие helpers

// Для тестов с БД
const db = require('../src/config/db');

test('описание теста', async () => {
    // Arrange
    const input = ...;
    
    // Act
    const result = await myFunction(input);
    
    // Assert
    assert.equal(result, expected);
});

test('еще один тест', async (t) => {
    // Используй t.skip(), t.todo(), t.diagnostic()
    const fixture = await setupFixture();
    
    try {
        const result = await action(fixture);
        assert.ok(result);
    } finally {
        await cleanupFixture(fixture);
    }
});
```

### 3. Добавить в соответствующий скрипт

**Unit-тест:**
```json
"test:unit": "node --test tests/my-feature.test.js tests/..."
```

**API-тест:**
```json
"test:api": "node --test tests/api.test.js tests/my-api-feature.test.js tests/..."
```

**Браузерный тест:**
```json
"test:browser": "node --test tests/browser.test.js tests/my-browser-feature.test.js tests/..."
```

### 4. Запустить тест

```bash
# Отдельно
node --test tests/my-feature.test.js

# В составе набора
npm run test:unit
```

---

## Fixtures и очистка

### Правила работы с fixtures

1. **Создавать fixtures в `before`/`beforeEach`**
2. **Очищать в `after`/`afterEach`** — даже если тест упал
3. **Не использовать общие mutable данные** между тестами
4. **Изолировать тесты** — один не должен влиять на другой

### Пример с БД

```javascript
test('работа с БД', async (t) => {
    let userId;
    
    // Setup
    t.before(async () => {
        const result = await db.query(
            'INSERT INTO users (email) VALUES ($1) RETURNING id',
            ['test@example.com']
        );
        userId = result.rows[0].id;
    });
    
    // Cleanup
    t.after(async () => {
        if (userId) {
            await db.query('DELETE FROM users WHERE id = $1', [userId]);
        }
    });
    
    await t.test('тест с пользователем', async () => {
        const user = await db.query('SELECT * FROM users WHERE id = $1', [userId]);
        assert.equal(user.rows[0].email, 'test@example.com');
    });
});
```

### Пример с Playwright

```javascript
const {test} = require('node:test');
const {chromium} = require('playwright');

test('браузерный тест', async (t) => {
    let browser, page;
    
    t.before(async () => {
        browser = await chromium.launch();
        page = await browser.newPage();
    });
    
    t.after(async () => {
        if (page) await page.close();
        if (browser) await browser.close();
    });
    
    await t.test('открыть страницу', async () => {
        await page.goto('http://localhost:3000');
        const title = await page.title();
        assert.ok(title.includes('pg16-cert-prep'));
    });
});
```

---

## Troubleshooting

### Тесты падают с "ECONNREFUSED"

**Причина:** Сервер не запущен или БД недоступна.

**Решение:**
```bash
# Проверить БД
pg_isready -h "$HOME/Library/Caches/PostgreSQL/socket" -p 5432 -d pg16_cert_db

# Запустить сервер (для browser tests)
npm start
# В другом терминале:
npm run test:browser
```

---

### Тесты падают с "permission denied for table"

**Причина:** Роль в `.env` не имеет прав на таблицы.

**Решение:** См. [LOCAL-SETUP.md](LOCAL-SETUP.md) → "Вариант 2: TCP-подключение"

---

### Браузерные тесты падают с "browserType.launch: Executable doesn't exist"

**Причина:** Playwright не установлен.

**Решение:**
```bash
npx playwright install
```

---

### Тесты зависают или выполняются очень долго

**Причина:** Возможно, тест не завершился или есть утечка ресурсов.

**Решение:**
1. Проверить, что соединения с БД закрываются
2. Проверить, что браузеры закрываются в `after`
3. Добавить таймауты:
   ```javascript
   test('тест с таймаутом', {timeout: 5000}, async () => {
       // ...
   });
   ```

---

## Метрики тестового покрытия

| Категория | Файлов | Примерное время |
|-----------|--------|----------------|
| Unit      | 19     | ~5-15 сек      |
| API       | 5      | ~10-20 сек     |
| Questions | 13     | ~20-40 сек     |
| Browser   | 8      | ~30-60 сек     |
| Offline   | 1      | ~20-30 сек     |
| AI        | 2+Python | ~10-20 сек   |
| Security  | 3      | ~15-25 сек     |
| DB Roles  | 1      | ~1-2 мин       |
| **Всего** | **49** | **~2-4 мин**   |

**Quick test:** ~5-10 сек  
**npm test (unit + api):** ~15-30 сек  
**Full (без AI/db-roles):** ~1-2 мин

---

## CI/CD рекомендации

Для GitHub Actions или другого CI:

```yaml
name: Tests
on: [push, pull_request]

jobs:
  quick:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v3
      - uses: actions/setup-node@v3
        with:
          node-version: '22'
      - run: npm ci
      - run: npm run test:quick
  
  full:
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
      - uses: actions/setup-node@v3
      - run: npm ci
      - run: npm test
      - run: npm run test:questions
```

---

## См. также

- [package.json](../package.json) — определения всех test-скриптов
- [LOCAL-SETUP.md](LOCAL-SETUP.md) — настройка локальной среды для тестов
- [DEPLOYMENT-CHECKLIST.md](DEPLOYMENT-CHECKLIST.md) — какие тесты запускать перед деплоем
