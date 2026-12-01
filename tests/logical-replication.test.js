const { test, after } = require('node:test');
const assert = require('node:assert/strict');
const crypto = require('node:crypto');

process.env.NODE_ENV = 'test';
process.env.DOTENV_CONFIG_QUIET = 'true';
const app = require('../server');
const pool = require('../src/config/db');
const { questions } = require('../scripts/questions/156_logical_replication_practice');

after(() => pool.end());

async function query(sql, params) {
    try { return await pool.query(sql, params); }
    catch { throw new Error('Logical replication fixture query failed'); }
}

test('Вопросы логической репликации, ключи и пояснения совпадают с исходником', async () => {
    const { rows } = await query(
        `SELECT q.question_text, q.options, q.correct_answer, q.explanation, q.option_notes,
                left(c.name, 2) AS topic, c.in_exam, c.exam_allowed
         FROM questions q JOIN categories c ON c.id = q.category_id
         WHERE q.question_text = ANY($1::text[])`, [questions.map((q) => q.q)]
    );
    assert.equal(rows.length, 9);
    for (const item of questions) {
        const row = rows.find((q) => q.question_text === item.q);
        assert.ok(row, item.q);
        assert.equal(row.topic, item.t);
        assert.equal(row.in_exam, item.t === '16');
        assert.equal(row.exam_allowed, item.t === '16');
        assert.equal(row.explanation, item.e);
        assert.equal(Object.keys(row.options).length, item.opts.length);
        assert.deepEqual(Object.keys(row.option_notes).sort(), Object.keys(row.options).sort());
        const correct = [];
        for (const [text, ok, note] of item.opts) {
            const key = Object.keys(row.options).find((k) => row.options[k] === text);
            assert.ok(key, text);
            assert.equal(row.option_notes[key], note);
            if (ok) correct.push(key);
        }
        assert.equal(row.correct_answer, correct.sort().join(''));
    }
});

test('Практикум доступен в тренировке и исключён из экзамена', async (t) => {
    const { rows: topics } = await query(
        "SELECT id, name FROM categories WHERE left(name, 3) IN ('16.', '22.') ORDER BY name"
    );
    assert.equal(topics.length, 2);
    const [exam, practice] = topics;
    const { rows: [user] } = await query(
        'INSERT INTO users(email, role) VALUES ($1, $2) RETURNING id',
        ['logical-test-' + crypto.randomUUID() + '@example.test', 'user']
    );
    t.after(() => query('DELETE FROM users WHERE id = $1', [user.id]));

    const sid = crypto.randomBytes(32).toString('base64url');
    await query("INSERT INTO sessions(token_hash, user_id, expires_at) VALUES ($1, $2, now() + interval '1 hour')",
        [crypto.createHash('sha256').update(sid).digest(), user.id]);
    const server = await new Promise((resolve) => {
        const listener = app.listen(0, '127.0.0.1', () => resolve(listener));
    });
    t.after(() => new Promise((resolve) => server.close(resolve)));

    const request = async (path, body) => {
        const response = await fetch('http://127.0.0.1:' + server.address().port + path, {
            method: body ? 'POST' : 'GET',
            headers: { Cookie: 'sid=' + sid, 'Content-Type': 'application/json' },
            body: body && JSON.stringify(body),
            signal: AbortSignal.timeout(5000),
        });
        return { status: response.status, body: await response.json() };
    };

    const batch = await request('/api/training/batches', { category_id: practice.id });
    assert.equal(batch.status, 201);
    assert.equal(batch.body.questions.length, 3);
    assert.ok(batch.body.questions.every((q) => !Object.hasOwn(q, 'correct_answer')));

    const automatic = await request('/api/exam?count=200');
    assert.equal(automatic.status, 200);
    assert.ok(automatic.body.length > 0);
    assert.ok(automatic.body.every((q) => q.category_id !== practice.id));

    const manual = await request('/api/exam?count=200&categories=' + practice.id);
    assert.equal(manual.status, 200);
    assert.deepEqual(manual.body, []);
    const mixed = await request('/api/exam?count=200&categories=' + exam.id + ',' + practice.id);
    assert.equal(mixed.status, 200);
    assert.ok(mixed.body.every((q) => q.category_id === exam.id));
    const examTexts = new Set(mixed.body.map((q) => q.question_text));
    assert.ok(questions.filter((q) => q.t === '16').every((q) => examTexts.has(q.q)));

    const [item] = batch.body.questions;
    const rejected = await request('/api/exam/check', {
        answers: [{ question_id: item.id, answer: Object.keys(item.options)[0] }],
    });
    assert.equal(rejected.status, 404);
    for (const sql of ['SELECT 1 FROM exam_history WHERE user_id = $1', 'SELECT 1 FROM answer_log WHERE user_id = $1']) {
        assert.equal((await query(sql, [user.id])).rowCount, 0);
    }
});
