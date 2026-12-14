# Мониторинг EOL (End of Life) версий

Этот документ описывает систему отслеживания окончания поддержки используемых runtime-версий и зависимостей для упреждающего планирования обновлений.

## Текущие версии и EOL даты

**Последнее обновление:** 14 декабря 2026

### Production (сервер appuse)

| Компонент | Версия | EOL дата | Дней до EOL* | Статус | Следующая версия |
|-----------|--------|----------|--------------|--------|------------------|
| Node.js | 20.20.2 | 2026-04-30 | **~137** | ⚠️ **Скоро** | 22.x или 24.x |
| PostgreSQL | 16.14 | 2028-11-09 | ~1061 | ✅ OK | 17.x |
| Debian | 11 (bullseye) | 2026-06-30 | ~198 | ⚠️ Скоро | 12 (bookworm) |

\* На дату последнего обновления (14.12.2026)

### Local development (macOS)

| Компонент | Версия | EOL дата | Дней до EOL* | Статус | Следующая версия |
|-----------|--------|----------|--------------|--------|------------------|
| Node.js | 22.22.2 | 2027-04-30 | ~502 | ✅ OK | 24.x (когда выйдет) |
| PostgreSQL | 17.4 | 2029-11-08 | ~1426 | ✅ OK | 18.x (2027+) |

---

## График обновлений (Roadmap)

### Q1 2026 (январь-март)

**Критично:**
- 🔴 **До 30 апреля:** Обновить Node.js 20 → 22 на production (appuse)
  - Осталось ~4 месяца до EOL Node.js 20
  - Риск: после EOL не будет security patches
  - План: см. раздел "План обновления Node.js на production"

### Q2 2026 (апрель-июнь)

- 🟡 **До 30 июня:** Рассмотреть обновление Debian 11 → 12 на appuse
  - Осталось ~6 месяцев до EOL Debian 11
  - Требует согласования с другими проектами на сервере

### Q3-Q4 2026

- 🟢 Мониторинг новых версий, планирование перехода на Node.js 24 LTS (если выйдет)

### 2027+

- 🟢 PostgreSQL 16 → 17 на production (низкий приоритет, до EOL >2 лет)

---

## Автоматические проверки

### Ежемесячная проверка (1-го числа каждого месяца)

```bash
# Локально
npm run check-versions

# На сервере
ssh appuse "cd /var/www/pg16-cert-prep && node scripts/check-runtime-versions.js"
```

**Действия по результатам:**
- ✅ OK (>180 дней) — ничего не делать
- ℹ️ INFO (90-180 дней) — начать планировать обновление
- ⚠️ WARNING (<90 дней) — активно готовить обновление
- 🔴 CRITICAL (EOL прошёл) — обновить в течение недели

### Еженедельная проверка новых CVE (понедельник)

```bash
npm audit --omit=dev
```

Если найдены уязвимости — см. [SECURITY-AUTOMATION.md](SECURITY-AUTOMATION.md)

---

## Календарь критических дат

### 2026

| Дата | Событие | Действие |
|------|---------|----------|
| **2026-01-15** | ⚠️ 105 дней до EOL Node.js 20 | Начать подготовку обновления |
| **2026-02-01** | ⚠️ 90 дней до EOL Node.js 20 | Тестирование Node.js 22 на staging |
| **2026-03-15** | ⚠️ 45 дней до EOL Node.js 20 | Запланировать дату обновления |
| **2026-04-01** | ⚠️ 30 дней до EOL Node.js 20 | Последняя неделя для обновления |
| **2026-04-30** | 🔴 EOL Node.js 20 | Крайний срок обновления |
| **2026-06-30** | 🔴 EOL Debian 11 | Крайний срок обновления ОС |

### 2027

| Дата | Событие | Действие |
|------|---------|----------|
| **2027-04-30** | 🔴 EOL Node.js 22 | Обновить до Node.js 24 (если используем 22) |

### 2028

| Дата | Событие | Действие |
|------|---------|----------|
| **2028-11-09** | 🔴 EOL PostgreSQL 16 | Обновить до PostgreSQL 17 или 18 |
| **2028-11-12** | 🔴 EOL PostgreSQL 14 | (Если используется где-то ещё) |

---

## План обновления Node.js на production

### Подготовка (январь-февраль 2026)

**1. Проверить совместимость (локально):**
```bash
# Установить Node.js 22 через nvm
nvm install 22
nvm use 22

# Проверить зависимости
npm ci
npm audit

# Запустить все тесты
npm run test:all
npm run test:browser

# Запустить сервер
npm start
# Вручную проверить основные функции
```

**2. Изучить breaking changes:**
- Прочитать https://github.com/nodejs/node/blob/main/doc/changelogs/CHANGELOG_V22.md
- Проверить, нет ли deprecations, которые мы используем
- Проверить совместимость всех зависимостей

**3. Обновить документацию:**
- README.md — требуемая версия
- package.json — engines.node
- docs/EOL-MONITORING.md — этот файл

### Тестирование (март 2026)

**1. Создать тестовую копию на сервере:**
```bash
# На appuse (от root)
# Установить Node.js 22 в отдельный каталог
bash /var/www/pg16-cert-prep/deploy/scripts/install-node-lts.sh 22

# Создать тестовую службу
cp /etc/systemd/system/pg16-cert-prep.service /etc/systemd/system/pg16-cert-prep-test.service
# Изменить порт, ExecStart path, WorkingDirectory
systemctl daemon-reload
systemctl start pg16-cert-prep-test
```

**2. Прогнать тесты на тестовой службе:**
```bash
# Локально, направить тесты на тестовый порт
PORT=3011 npm run test:all
```

**3. Нагрузочное тестирование (опционально):**
```bash
# Простой smoke test
for i in {1..100}; do curl -s http://localhost:3011/ > /dev/null && echo -n "."; done
```

### Выпуск (апрель 2026, до 15-го числа)

**1. Выбрать время минимальной нагрузки:**
- Выходные или вечер будни
- Предупредить пользователей за сутки (если критичный сервис)

**2. Создать резервную копию:**
```bash
# Резервная копия БД
sudo -u postgres pg_dump ... -f /root/backups/before-node22-upgrade.dump

# Резервная копия кода и зависимостей
cd /var/www/pg16-cert-prep
tar -czf /root/backups/pg16-cert-prep-$(date +%Y%m%d).tar.gz .
```

**3. Применить обновление:**
```bash
# Остановить службу
systemctl stop pg16-cert-prep

# Переключить runtime (см. deploy/README.md)
# Обновить symlink или Environment в service file

# Перезапустить
systemctl start pg16-cert-prep

# Проверить статус
systemctl status pg16-cert-prep
journalctl -u pg16-cert-prep -n 50
```

**4. Проверить работоспособность:**
```bash
# HTTP доступность
curl -I https://your-domain.com

# Основные функции (вручную в браузере)
# - Вход
# - Тренировка
# - Экзамен
# - Статистика
```

**5. Мониторинг после обновления:**
- Следить за логами первые 24 часа
- Проверить memory usage (может измениться)
- Проверить время ответа

### Откат (если что-то пошло не так)

```bash
# Остановить службу
systemctl stop pg16-cert-prep

# Вернуть старую версию Node.js
# (откатить symlink или Environment)

# Перезапустить
systemctl start pg16-cert-prep

# Если нужно — восстановить БД
sudo -u postgres pg_restore ...
```

---

## План обновления PostgreSQL на production

**Статус:** Низкий приоритет, до EOL PostgreSQL 16 осталось >2 лет (до ноября 2028)

### Когда планировать (2027-2028)

- **2027 Q4:** Начать изучение PostgreSQL 17
- **2028 Q1:** Тестирование на копии
- **2028 Q2:** Планирование миграции
- **2028 Q3:** Обновление (до EOL в ноябре)

### Особенности обновления PostgreSQL

- Требует pg_upgrade или dump/restore
- Несовместимые изменения между мажорными версиями
- Требует больше времени на тестирование
- Критичнее резервные копии

**Детальный план будет подготовлен в 2027 году.**

---

## Источники информации EOL

### Официальные источники

| Продукт | URL |
|---------|-----|
| Node.js | https://github.com/nodejs/release#release-schedule |
| PostgreSQL | https://www.postgresql.org/support/versioning/ |
| Debian | https://wiki.debian.org/DebianReleases |
| npm packages | https://github.com/[org]/[package]/security/advisories |

### API для автоматизации

**endoflife.date API:**
```bash
# Получить информацию о Node.js 20
curl https://endoflife.date/api/nodejs/20.json

# Получить все версии PostgreSQL
curl https://endoflife.date/api/postgresql.json
```

**Формат ответа:**
```json
{
  "cycle": "20",
  "releaseDate": "2024-04-24",
  "eol": "2026-04-30",
  "latest": "20.11.0",
  "support": "2025-10-22"
}
```

### Подписки на уведомления

**GitHub Watch:**
- https://github.com/nodejs/node — релизы Node.js
- https://github.com/postgres/postgres — релизы PostgreSQL

**RSS/Atom feeds:**
- https://nodejs.org/en/feed/releases.xml
- https://www.postgresql.org/versions.rss

---

## Автоматизация напоминаний

### Вариант 1: Календарь (рекомендуется для старта)

Добавить события в Google Calendar / Apple Calendar:

```
Заголовок: [EOL] Node.js 20 — 90 дней до окончания поддержки
Дата: 2026-02-01
Повтор: Нет
Описание: Начать тестирование Node.js 22 на staging.
См. docs/EOL-MONITORING.md

Заголовок: [EOL] Node.js 20 — CRITICAL 30 дней
Дата: 2026-04-01
Повтор: Нет
Описание: Последняя неделя для обновления до Node.js 22.
```

### Вариант 2: GitHub Issues

Создать issues с метками:

```markdown
# [EOL Tracking] Node.js 20 → 22 upgrade

**EOL Date:** 2026-04-30
**Severity:** Critical
**Estimated effort:** 8 hours

## Timeline
- [ ] 2026-01-15: Start preparation
- [ ] 2026-02-01: Test Node.js 22 locally
- [ ] 2026-03-15: Schedule production upgrade
- [ ] 2026-04-01: Upgrade before EOL

## Resources
- Release notes: https://github.com/nodejs/node/blob/main/doc/changelogs/CHANGELOG_V22.md
- Plan: docs/EOL-MONITORING.md
```

### Вариант 3: Cron job с проверкой (для опытных)

```bash
# /etc/cron.weekly/check-eol
#!/bin/bash
cd /var/www/pg16-cert-prep
OUTPUT=$(node scripts/check-runtime-versions.js)
if echo "$OUTPUT" | grep -q "WARNING\|CRITICAL"; then
    echo "$OUTPUT" | mail -s "[EOL Alert] pg16-cert-prep runtime versions" admin@example.com
fi
```

---

## Checklist обновления runtime

Для использования при любом обновлении Node.js или PostgreSQL:

### Перед обновлением
- [ ] Изучены release notes новой версии
- [ ] Проверены breaking changes
- [ ] Локально протестировано с новой версией
- [ ] Все тесты проходят (npm run test:all)
- [ ] Создана резервная копия БД
- [ ] Создана резервная копия кода и зависимостей
- [ ] Запланировано время минимальной нагрузки
- [ ] Подготовлен план отката

### Во время обновления
- [ ] Остановлена служба
- [ ] Применено обновление runtime
- [ ] Перезапущена служба
- [ ] Проверены логи на ошибки
- [ ] Проверена HTTP-доступность
- [ ] Проверены основные функции вручную

### После обновления
- [ ] Мониторинг логов первые 24 часа
- [ ] Проверка memory/CPU usage
- [ ] Проверка времени ответа
- [ ] Обновлена документация (README, package.json, этот файл)
- [ ] Запись в tasks о выполненном обновлении

---

## История обновлений

| Дата | Компонент | Старая версия | Новая версия | Статус | Комментарий |
|------|-----------|---------------|--------------|--------|-------------|
| 2026-11-12 | Роли БД | Единая роль | pg16_owner + runtime | ✅ Успешно | Migration 146, SEC-08 закрыт |
| 2026-12-10 | Node.js (local) | 20.x | 22.22.2 | ✅ Успешно | Локальное обновление |
| _2026-04-XX_ | _Node.js (prod)_ | _20.20.2_ | _22.x_ | 📅 Запланировано | До 30 апреля 2026 |

---

## Метрики

### Время обновлений

| Компонент | Последнее обновление | Частота | Следующее |
|-----------|---------------------|---------|-----------|
| Node.js (prod) | Никогда | При EOL | 2026 Q1 |
| PostgreSQL (prod) | Неизвестно | При EOL | 2028 Q3 |
| npm зависимости | По мере необходимости | Еженедельно (security) | Постоянно |

### Метрики безопасности

| Метрика | Значение | Обновлено |
|---------|----------|-----------|
| npm vulnerabilities | 0 | 2026-12-14 |
| Дней до ближайшего EOL | 137 (Node.js 20 на prod) | 2026-12-14 |
| Runtime версии в поддержке | 2/2 (локально 22+17, prod 20+16) | 2026-12-14 |

---

## Контакты и ответственность

**Мониторинг EOL дат:** Еженедельная автоматическая проверка (`npm run check-versions`)  
**Планирование обновлений:** При появлении WARNING (<90 дней)  
**Критические обновления:** В течение 7 дней после обнаружения CRITICAL

**Эскалация:**
- WARNING (<90 дней до EOL) → Начать подготовку
- CRITICAL (EOL прошёл или <30 дней) → Обновить в течение недели

---

## См. также

- [SECURITY-AUTOMATION.md](SECURITY-AUTOMATION.md) — автоматические проверки безопасности
- [DEPLOYMENT-CHECKLIST.md](DEPLOYMENT-CHECKLIST.md) — чеклист выпуска
- [../deploy/README.md](../deploy/README.md) — установка и обновление runtime на сервере
- [security-audit-2026-12-14.md](security-audit-2026-12-14.md) — результаты аудита безопасности
