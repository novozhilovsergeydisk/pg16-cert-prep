const { forTopic } = require('./references');
const { failure } = require('./transport');

async function loadContext(pool, userId, { mode, batch_id: batchId, question_id: questionId }) {
    let row;
    if (mode === 'training') {
        row = (await pool.query(
            `SELECT q AS question, a.selected_answer, c.name AS category_name
             FROM training_batches b
             JOIN answer_log a ON a.training_batch_id=b.id AND a.user_id=b.user_id AND a.question_id=$3
             CROSS JOIN LATERAL jsonb_array_elements(b.questions) q
             LEFT JOIN categories c ON c.id=(q->>'category_id')::int
             WHERE b.id=$1 AND b.user_id=$2 AND (q->>'id')::int=$3`,
            [batchId, userId, questionId]
        )).rows[0];
    } else {
        row = (await pool.query(
            `SELECT COALESCE(card->'snapshot'->'question', jsonb_build_object('question_text', q.question_text, 'options', q.options,
                    'correct_answer', q.correct_answer, 'explanation', q.explanation,
                    'option_notes', q.option_notes)) AS question,
                    a.option_key, a.fits, b.category_name
             FROM option_check_answers a
             JOIN option_check_batches b ON b.id=a.batch_id AND b.user_id=a.user_id
             CROSS JOIN LATERAL jsonb_array_elements(b.cards) card
             JOIN questions q ON q.id=a.question_id
             WHERE a.batch_id=$1 AND a.user_id=$2 AND a.question_id=$3 AND (card->>'question_id')::int=$3`,
            [batchId, userId, questionId]
        )).rows[0];
    }
    if (!row) return null;
    const q = row.question;
    const order = mode === 'training' && Array.isArray(q.order) ? q.order : Object.keys(q.options);
    const letter = (key) => String.fromCharCode(65 + order.indexOf(key));
    const letters = (answer) => [...(answer || '')].map(letter).sort().join('');
    const context = {
        version: 'PostgreSQL 16', mode, topic: row.category_name,
        question: q.question_text,
        options: Object.fromEntries(order.map((key) => [letter(key), q.options[key]])),
        correct_answer: letters(q.correct_answer), explanation: q.explanation || '',
        option_notes: Object.fromEntries(order.map((key) => [letter(key), (q.option_notes || {})[key] || ''])),
        selected_answer: mode === 'training' ? letters(row.selected_answer)
            : { option_text: q.options[row.option_key], fits: row.fits },
        references: forTopic(row.category_name),
    };
    // Не обрезаем пояснения посередине: это могло бы изменить смысл вопроса.
    if (Buffer.byteLength(JSON.stringify(context)) > 32000) throw failure('AI_INVALID');
    return context;
}

function stripEchoedContext(answer, context) {
    if (!context.question) return answer;
    // Some answers end with a copy of the question payload, either bare or in a Markdown fence.
    const fence = /\n[ \t]*```$/.exec(answer);
    const end = fence ? fence.index : answer.length;
    if (answer.slice(0, end).trimEnd().at(-1) !== '}') return answer;
    for (const start of answer.slice(0, end).matchAll(/\{(?=\s*"(?:version|mode|topic|question)"\s*:)/g)) {
        let echoed;
        try { echoed = JSON.parse(answer.slice(start.index, end)); }
        catch { continue; }
        if (echoed.mode !== context.mode || echoed.question !== context.question
            || typeof echoed.correct_answer !== 'string'
            || !echoed.options || typeof echoed.options !== 'object'
            || !echoed.option_notes || typeof echoed.option_notes !== 'object') continue;
        const prefix = answer.slice(0, start.index).trimEnd();
        return fence ? prefix.replace(/(?:^|\n)[ \t]*```(?:json)?$/i, '').trimEnd() : prefix;
    }
    return answer;
}

module.exports = { loadContext, stripEchoedContext };
