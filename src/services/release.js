// Номер релиза: дата и короткий номер последнего коммита git-копии, на которой работает сервер.
const path = require('path');
const { execFile } = require('child_process');
const { promisify } = require('util');
const { logError } = require('../middleware/requestLog');

const ROOT = path.join(__dirname, '..', '..');
const exec = promisify(execFile);
const CACHE_MS = 5000;
let cachedRelease = null;
let refreshAfter = 0;
let pending;

async function readRelease() {
    try {
        // safe.directory только для этого вызова: на сервере каталог принадлежит root, а служба работает от pgcert.
        const { stdout } = await exec('git', ['-c', 'safe.directory=' + ROOT, '-C', ROOT, 'log', '-1', '--format=%h %cs'], {
            timeout: 2000,
            maxBuffer: 4096,
            encoding: 'utf8',
        });
        const match = /^([0-9a-f]{7,40}) (\d{4})-(\d{2})-(\d{2})$/.exec(stdout.trim());
        return match ? { commit: match[1], date: `${match[4]}.${match[3]}.${match[2]}` } : null;
    } catch (err) {
        logError('release', err);
        return null;
    }
}

function getRelease() {
    if (Date.now() < refreshAfter) return Promise.resolve(cachedRelease);
    if (!pending) {
        pending = readRelease().then(release => {
            cachedRelease = release;
            refreshAfter = Date.now() + CACHE_MS;
            return release;
        }).finally(() => {
            pending = undefined;
        });
    }
    return pending;
}

module.exports = { getRelease };
