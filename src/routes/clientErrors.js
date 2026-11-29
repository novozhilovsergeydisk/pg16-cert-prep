const express = require('express');
const { sessionUserId } = require('../middleware/auth');

const router = express.Router();

// Отчёты страницы о сбоях запросов и ошибках JavaScript пишутся в журнал службы.
// Свободного текста нет: путь, экран и файл принимаются только из списков ниже, числа — в пределах.
// Частота и размер тела ограничены в server.js до разбора тела. Ответ всегда одинаковый.
const KINDS = new Set(['timeout', 'network', 'gateway', 'server', 'js', 'local', 'operation-slow', 'operation-interrupted']);
const IDB_PHASES = new Set(['open', 'read', 'prepare', 'write', 'commit']);
const OPERATIONS = new Set(['start-pwa', 'offline-storage', 'load-categories', 'submit-answer', 'save-draft']);
const PATHS = new Set([
    '/api/materials/networks',
    '/api/me', '/api/me/accent', '/api/me/theme', '/api/me/only-new-questions', '/api/auth/request', '/api/auth/peek', '/api/auth/verify', '/api/auth/verify-code', '/api/auth/logout',
    '/api/categories', '/api/questions', '/api/training/batches', '/api/training/batches/:id', '/api/answers', '/api/option-checks', '/api/option-checks/batches',
    '/api/exam', '/api/exam/check', '/api/exam/history', '/api/exam/history/:id', '/api/mistakes', '/api/stats', '/api/materials/interview', '/api/materials/memory', '/api/materials/syscalls', '/api/materials/planner', '/api/materials/xact', '/api/materials/acid', '/api/materials/changelog', '/api/practice/01', '/api/practice/02', '/api/practice/03', '/api/practice/04', '/api/practice/05', '/api/practice/06', '/api/practice/07', '/api/practice/08', '/api/practice/09', '/api/practice/10', '/api/practice/11', '/api/practice/12', '/api/practice/13', '/api/practice/14', '/api/practice/15', '/api/practice/16', '/api/practice/17', '/api/practice/18', '/api/practice/19', '/api/practice/20',
    '/api/admin/users', '/api/admin/users/:id', '/api/admin/hard-questions',
]);
const SCREENS = new Set(['login', 'login-sent', 'login-confirm', 'privacy', 'categories', 'question', 'finish',
    'exam-setup', 'exam', 'exam-result', 'history', 'training-history', 'training-batch', 'stats', 'admin',
    'admin-user', 'material', 'option-check']);
const SOURCES = new Set(['app.js', 'offline.js', 'offline-core.js', 'ai.js', 'accent.js']);

const pick = (value, allowed) => (typeof value === 'string' && allowed.has(value) ? value : '-');
const int = (value, max) => (Number.isInteger(value) && value >= 0 && value <= max ? value : 0);
// Номера в пути заменяются на :id, чтобы путь совпал со списком маршрутов.
const apiPath = (value) => pick(typeof value === 'string' ? value.replace(/\/\d+(?=\/|$)/g, '/:id') : null, PATHS);

router.post('/client-errors', async (req, res) => {
    const report = req.body && typeof req.body === 'object' ? req.body : {};
    if (!KINDS.has(report.kind)) return res.status(204).end();
    const user = await sessionUserId(req);
    const operation = pick(report.operation, OPERATIONS);
    const release = typeof report.release === 'string' && /^[a-f0-9]{7,40}$/.test(report.release) ? report.release : null;
    const idb = report.kind === 'local' ? report.idb : null;
    const phase = pick(idb?.phase, IDB_PHASES);
    const timings = [];
    if (phase !== '-') {
        timings.push('idb_phase=' + phase);
        for (const name of IDB_PHASES) {
            const ms = idb.timings?.[name];
            if (Number.isInteger(ms) && ms >= 0 && ms <= 600000) timings.push('idb_' + name + '_ms=' + ms);
        }
    }
    console.warn([
        'client', report.kind,
        'path=' + apiPath(report.path),
        'status=' + int(report.status, 599),
        'ms=' + int(report.ms, 600000),
        'screen=' + pick(report.screen, SCREENS),
        'user=' + user,
        'source=' + pick(report.source, SOURCES) + ':' + int(report.line, 1000000),
        ...(operation === '-' ? [] : ['operation=' + operation]),
        ...(release ? ['release=' + release] : []),
        ...timings,
    ].join(' '));
    res.status(204).end();
});

module.exports = router;
