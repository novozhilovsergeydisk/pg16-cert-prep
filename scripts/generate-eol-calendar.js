#!/usr/bin/env node
/**
 * Генератор календарных событий (.ics) для напоминаний об EOL датах.
 * 
 * Запуск:
 *   node scripts/generate-eol-calendar.js > eol-reminders.ics
 * 
 * Импорт в календарь:
 *   - Google Calendar: Settings → Import & Export → Import
 *   - Apple Calendar: File → Import → выбрать файл
 */

const EOL_DATES = {
    'Node.js 20': '2026-04-30',
    'Node.js 22': '2027-04-30',
    'Node.js 24': '2028-04-30',
    'PostgreSQL 14': '2028-11-12',
    'PostgreSQL 15': '2029-11-11',
    'PostgreSQL 16': '2028-11-09',
    'PostgreSQL 17': '2029-11-08',
    'Debian 11': '2026-06-30',
};

function formatDate(date) {
    return date.toISOString().replace(/[-:]/g, '').split('.')[0] + 'Z';
}

function addDays(dateString, days) {
    const date = new Date(dateString);
    date.setDate(date.getDate() + days);
    return date;
}

function generateEvent(summary, description, date, uid) {
    const dtstart = formatDate(date);
    const dtstamp = formatDate(new Date());
    
    return [
        'BEGIN:VEVENT',
        `UID:${uid}@pg16-cert-prep`,
        `DTSTAMP:${dtstamp}`,
        `DTSTART;VALUE=DATE:${dtstart.slice(0, 8)}`,
        `SUMMARY:${summary}`,
        `DESCRIPTION:${description.replace(/\n/g, '\\n')}`,
        'STATUS:CONFIRMED',
        'TRANSP:TRANSPARENT',
        'BEGIN:VALARM',
        'TRIGGER:-PT1H',
        'ACTION:DISPLAY',
        `DESCRIPTION:${summary}`,
        'END:VALARM',
        'END:VEVENT'
    ].join('\r\n');
}

function generateCalendar() {
    const events = [];
    let uidCounter = 1;
    
    for (const [product, eolDate] of Object.entries(EOL_DATES)) {
        const eol = new Date(eolDate);
        const now = new Date();
        
        // Пропустить прошедшие EOL
        if (eol < now) {
            continue;
        }
        
        // Событие за 180 дней (INFO)
        const info180 = addDays(eolDate, -180);
        if (info180 > now) {
            events.push(generateEvent(
                `[EOL] ${product} — 180 дней до окончания поддержки`,
                `${product} EOL: ${eolDate}\n\nСтатус: INFO (180 дней)\nДействие: Начать изучение новой версии\n\nСм. docs/EOL-MONITORING.md`,
                info180,
                `eol-${uidCounter++}`
            ));
        }
        
        // Событие за 90 дней (WARNING)
        const warn90 = addDays(eolDate, -90);
        if (warn90 > now) {
            events.push(generateEvent(
                `[EOL WARNING] ${product} — 90 дней до окончания поддержки`,
                `${product} EOL: ${eolDate}\n\nСтатус: WARNING (90 дней)\nДействие: Начать активную подготовку обновления\n\nСм. docs/EOL-MONITORING.md`,
                warn90,
                `eol-${uidCounter++}`
            ));
        }
        
        // Событие за 30 дней (CRITICAL)
        const crit30 = addDays(eolDate, -30);
        if (crit30 > now) {
            events.push(generateEvent(
                `[EOL CRITICAL] ${product} — 30 дней до окончания поддержки!`,
                `${product} EOL: ${eolDate}\n\nСтатус: CRITICAL (30 дней)\nДействие: ОБЯЗАТЕЛЬНО обновить до EOL!\n\nСм. docs/EOL-MONITORING.md\nПлан: docs/EOL-MONITORING.md → "План обновления ${product}"`,
                crit30,
                `eol-${uidCounter++}`
            ));
        }
        
        // Само событие EOL
        if (eol > now) {
            events.push(generateEvent(
                `[EOL] ${product} — END OF LIFE`,
                `${product} больше не поддерживается.\n\nЕсли не обновили — СРОЧНО обновить!\n\nСм. docs/EOL-MONITORING.md`,
                eol,
                `eol-${uidCounter++}`
            ));
        }
    }
    
    const calendar = [
        'BEGIN:VCALENDAR',
        'VERSION:2.0',
        'PRODID:-//pg16-cert-prep//EOL Monitoring//EN',
        'CALSCALE:GREGORIAN',
        'METHOD:PUBLISH',
        'X-WR-CALNAME:pg16-cert-prep EOL Monitoring',
        'X-WR-TIMEZONE:UTC',
        'X-WR-CALDESC:Напоминания об окончании поддержки runtime-версий',
        ...events,
        'END:VCALENDAR'
    ].join('\r\n');
    
    return calendar;
}

function main() {
    const calendar = generateCalendar();
    console.log(calendar);
    
    if (process.stderr.isTTY) {
        console.error('\n✓ Calendar generated successfully');
        console.error('Save to file: node scripts/generate-eol-calendar.js > eol-reminders.ics');
        console.error('Then import to your calendar app\n');
    }
}

if (require.main === module) {
    main();
}

module.exports = { generateCalendar, generateEvent };
