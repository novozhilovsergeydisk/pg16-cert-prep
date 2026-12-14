#!/usr/bin/env node
/**
 * Проверка версий runtime на соответствие требованиям и EOL.
 * 
 * Запуск:
 *   node scripts/check-runtime-versions.js
 *   npm run check-versions
 */

const https = require('https');
const { execSync } = require('child_process');

// Минимальные требуемые версии
const REQUIREMENTS = {
    node: {
        min: 20,
        recommended: 22,
        name: 'Node.js'
    },
    postgres: {
        min: 14,
        recommended: 17,
        name: 'PostgreSQL'
    }
};

// EOL даты (обновлять вручную или получать из endoflife.date API)
const EOL_DATES = {
    'node-20': '2026-04-30',
    'node-22': '2027-04-30',
    'node-24': '2028-04-30',
    'postgres-14': '2028-11-12',
    'postgres-15': '2029-11-11',
    'postgres-16': '2028-11-09',
    'postgres-17': '2029-11-08'
};

function getCurrentVersion(command, regex) {
    try {
        const output = execSync(command, { encoding: 'utf8', stdio: ['pipe', 'pipe', 'pipe'] });
        const match = output.match(regex);
        return match ? match[1] : null;
    } catch (err) {
        return null;
    }
}

function parseVersion(versionString) {
    if (!versionString) return null;
    const match = versionString.match(/^v?(\d+)\.(\d+)\.(\d+)/);
    if (!match) return null;
    return {
        major: parseInt(match[1], 10),
        minor: parseInt(match[2], 10),
        patch: parseInt(match[3], 10),
        full: versionString
    };
}

function daysUntil(dateString) {
    const target = new Date(dateString);
    const now = new Date();
    const diff = target - now;
    return Math.ceil(diff / (1000 * 60 * 60 * 24));
}

function checkEOL(product, majorVersion) {
    const key = `${product}-${majorVersion}`;
    const eolDate = EOL_DATES[key];
    
    if (!eolDate) {
        return { status: 'unknown', message: 'EOL date unknown' };
    }
    
    const days = daysUntil(eolDate);
    
    if (days < 0) {
        return { status: 'expired', message: `EOL passed ${-days} days ago (${eolDate})`, days };
    } else if (days < 90) {
        return { status: 'warning', message: `EOL in ${days} days (${eolDate})`, days };
    } else if (days < 180) {
        return { status: 'info', message: `EOL in ${days} days (${eolDate})`, days };
    } else {
        return { status: 'ok', message: `EOL in ${days} days (${eolDate})`, days };
    }
}

function checkNodeJS() {
    console.log('Checking Node.js...');
    
    const version = parseVersion(process.version);
    if (!version) {
        console.error('  ✗ Could not detect Node.js version');
        return false;
    }
    
    console.log(`  Current version: ${version.full}`);
    
    // Проверка минимальной версии
    if (version.major < REQUIREMENTS.node.min) {
        console.error(`  ✗ FAIL: Node.js ${REQUIREMENTS.node.min}+ required`);
        return false;
    }
    
    // Проверка рекомендуемой версии
    if (version.major < REQUIREMENTS.node.recommended) {
        console.warn(`  ⚠ WARNING: Node.js ${REQUIREMENTS.node.recommended}+ recommended`);
    } else {
        console.log(`  ✓ Version meets requirements`);
    }
    
    // Проверка EOL
    const eol = checkEOL('node', version.major);
    if (eol.status === 'expired') {
        console.error(`  ✗ CRITICAL: ${eol.message}`);
        return false;
    } else if (eol.status === 'warning') {
        console.warn(`  ⚠ WARNING: ${eol.message}`);
    } else if (eol.status === 'info') {
        console.log(`  ℹ INFO: ${eol.message}`);
    } else {
        console.log(`  ✓ ${eol.message}`);
    }
    
    return true;
}

function checkPostgreSQL() {
    console.log('\nChecking PostgreSQL...');
    
    // Попробовать стандартный psql и macOS-путь
    let versionString = getCurrentVersion('psql --version', /psql.*?(\d+\.\d+)/);
    
    if (!versionString && process.platform === 'darwin') {
        // Попробовать Homebrew путь
        versionString = getCurrentVersion('/opt/homebrew/bin/psql --version 2>/dev/null || /usr/local/bin/psql --version', /psql.*?(\d+\.\d+)/);
    }
    
    const version = parseVersion(versionString);
    
    if (!version) {
        console.log('  ℹ INFO: Could not detect PostgreSQL version');
        console.log('  This is not critical - PostgreSQL may be installed elsewhere');
        return true; // Не критично
    }
    
    console.log(`  Current version: ${version.full}`);
    
    // Проверка минимальной версии
    if (version.major < REQUIREMENTS.postgres.min) {
        console.error(`  ✗ FAIL: PostgreSQL ${REQUIREMENTS.postgres.min}+ required`);
        return false;
    }
    
    // Проверка рекомендуемой версии
    if (version.major < REQUIREMENTS.postgres.recommended) {
        console.log(`  ℹ INFO: PostgreSQL ${REQUIREMENTS.postgres.recommended} recommended (you have ${version.major})`);
    } else {
        console.log(`  ✓ Version meets requirements`);
    }
    
    // Проверка EOL
    const eol = checkEOL('postgres', version.major);
    if (eol.status === 'expired') {
        console.error(`  ✗ CRITICAL: ${eol.message}`);
        return false;
    } else if (eol.status === 'warning') {
        console.warn(`  ⚠ WARNING: ${eol.message}`);
    } else if (eol.status === 'info') {
        console.log(`  ℹ INFO: ${eol.message}`);
    } else {
        console.log(`  ✓ ${eol.message}`);
    }
    
    return true;
}

function main() {
    console.log('=== Runtime Versions Check ===\n');
    
    let allPassed = true;
    
    allPassed = checkNodeJS() && allPassed;
    allPassed = checkPostgreSQL() && allPassed;
    
    console.log('\n' + '='.repeat(30));
    
    if (allPassed) {
        console.log('✓ All checks passed\n');
        process.exit(0);
    } else {
        console.error('✗ Some checks failed\n');
        process.exit(1);
    }
}

if (require.main === module) {
    main();
}

module.exports = { checkNodeJS, checkPostgreSQL, checkEOL, daysUntil };
