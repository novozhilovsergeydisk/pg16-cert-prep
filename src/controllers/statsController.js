const pool = require('../config/db');
const { noteError } = require('../middleware/requestLog');

const HISTORY_LIMIT = 50;
const HARD_LIMIT = 20;
const HARD_MIN_ANSWERS = 3;

// Практика по темам: сколько вопросов решено хотя бы раз, доля верных ответов,
// сколько вопросов сейчас в ошибках (последний ответ неверный).
async function topicStats(userId) {
    const result = await pool.query(
        `SELECT c.id, c.name,
                count(q.id)::int AS question_count,
                count(s.question_id)::int AS answered,
                CASE WHEN sum(s.total) > 0 THEN round(100.0 * sum(s.correct) / sum(s.total))::int END AS correct_percent,
                count(*) FILTER (WHERE s.mistake)::int AS mistakes
         FROM categories c
         LEFT JOIN questions q ON q.category_id = c.id
         LEFT JOIN (
             SELECT question_id,
                    count(*) AS total,
                    count(*) FILTER (WHERE correct) AS correct,
                    NOT (array_agg(correct ORDER BY answered_at DESC, id DESC))[1] AS mistake
             FROM answer_log
             WHERE user_id = $1
             GROUP BY question_id
         ) s ON s.question_id = q.id
         GROUP BY c.id
         ORDER BY c.name`,
        [userId]
    );
    return result.rows;
}

// Сводка по экзаменационным темам: доля верных по всем попыткам и средний процент
// по темам с ответами (каждая тема весит одинаково). Темы собеседования не учитываются.
function summaryQuery(perSectionCte) {
    return `WITH ${perSectionCte}
         SELECT coalesce(sum(total), 0)::int AS answers,
                coalesce(sum(correct), 0)::int AS correct,
                CASE WHEN sum(total) > 0 THEN round(100.0 * sum(correct) / sum(total))::int END AS correct_percent,
                count(*)::int AS sections,
                CASE WHEN count(*) > 0 THEN round(avg(100.0 * correct / total))::int END AS sections_average
         FROM per_section`;
}

const TRAINING_SECTIONS = `per_section AS (
             SELECT q.category_id,
                    count(*) AS total,
                    count(*) FILTER (WHERE l.correct) AS correct
             FROM answer_log l
             JOIN questions q ON q.id = l.question_id
             JOIN categories c ON c.id = q.category_id
             WHERE l.user_id = $1 AND c.in_exam AND c.exam_allowed
             GROUP BY q.category_id
         )`;

// Средний процент по попыткам: попытка засчитывается, только если отвечены все
// вопросы набора. Сначала усредняем попытки внутри раздела, затем — по разделам,
// где есть завершённые попытки. Незавершённые попытки не искажают картину.
const COMPLETED_PASSES = `passes AS (
             SELECT b.id, b.category_id,
                    jsonb_array_length(b.questions) AS total,
                    count(l.id) AS answered,
                    count(*) FILTER (WHERE l.correct) AS correct
             FROM training_batches b
             JOIN categories c ON c.id = b.category_id
             LEFT JOIN answer_log l ON l.training_batch_id = b.id AND l.user_id = $1
             WHERE b.user_id = $1 AND c.in_exam AND c.exam_allowed
             GROUP BY b.id
         ), completed AS (
             SELECT category_id, 100.0 * correct / total AS percent
             FROM passes
             WHERE total > 0 AND answered = total
         ), per_section AS (
             SELECT category_id, avg(percent) AS section_percent, count(*) AS passes
             FROM completed
             GROUP BY category_id
         )`;

const OPTION_SECTIONS = `per_question AS (
             SELECT question_id,
                    count(*) AS total,
                    count(*) FILTER (WHERE is_right) AS correct
             FROM option_check_answers
             WHERE user_id = $1
             GROUP BY question_id
         ), per_section AS (
             SELECT q.category_id, sum(p.total) AS total, sum(p.correct) AS correct
             FROM per_question p
             JOIN questions q ON q.id = p.question_id
             JOIN categories c ON c.id = q.category_id
             WHERE c.in_exam AND c.exam_allowed
             GROUP BY q.category_id
         )`;

async function trainingSummary(userId) {
    const result = await pool.query(summaryQuery(TRAINING_SECTIONS), [userId]);
    return result.rows[0];
}

async function trainingPassSummary(userId) {
    const result = await pool.query(
        `WITH ${COMPLETED_PASSES}
         SELECT coalesce(sum(passes), 0)::int AS passes,
                count(*)::int AS sections,
                CASE WHEN count(*) > 0 THEN round(avg(section_percent))::int END AS percent
         FROM per_section`,
        [userId]
    );
    return result.rows[0];
}

async function optionSummary(userId) {
    const result = await pool.query(summaryQuery(OPTION_SECTIONS), [userId]);
    return result.rows[0];
}

async function examHistory(userId) {
    const result = await pool.query(
        `SELECT id, finished_at, total, correct, percent, passed, duration_seconds, snapshot IS NOT NULL AS has_review
         FROM exam_history
         WHERE user_id = $1
         ORDER BY finished_at DESC, id DESC
         LIMIT $2`,
        [userId, HISTORY_LIMIT]
    );
    return result.rows;
}

// Оценки отдельных вариантов: охват — по вопросам, последние ошибки — по парам вопрос/вариант.
async function optionTopicStats(userId) {
    const result = await pool.query(
        `WITH answers AS (
             SELECT question_id, option_key, is_right, answered_at, id
             FROM option_check_answers WHERE user_id=$1
         ), totals AS (
             SELECT question_id, count(*) AS total, count(*) FILTER (WHERE is_right) AS correct
             FROM answers GROUP BY question_id
         ), latest AS (
             SELECT DISTINCT ON (question_id,option_key) question_id, option_key, is_right
             FROM answers ORDER BY question_id,option_key,answered_at DESC,id DESC
         ), errors AS (
             SELECT question_id, count(*) FILTER (WHERE NOT is_right) AS mistakes
             FROM latest GROUP BY question_id
         )
         SELECT c.id,c.name,count(q.id)::int AS question_count,count(t.question_id)::int AS answered,
                CASE WHEN sum(t.total)>0 THEN round(100.0*sum(t.correct)/sum(t.total))::int END AS correct_percent,
                coalesce(sum(e.mistakes),0)::int AS mistakes
         FROM categories c LEFT JOIN questions q ON q.category_id=c.id
         LEFT JOIN totals t ON t.question_id=q.id LEFT JOIN errors e ON e.question_id=q.id
         GROUP BY c.id ORDER BY c.name`, [userId]);
    return result.rows;
}

async function getMyStats(req, res) {
    try {
        const [topics, option_topics, summary, option_summary, pass_summary] = await Promise.all([
            topicStats(req.user.id),
            optionTopicStats(req.user.id),
            trainingSummary(req.user.id),
            optionSummary(req.user.id),
            trainingPassSummary(req.user.id),
        ]);
        res.json({ topics, option_topics, summary, option_summary, pass_summary });
    } catch (err) {
        noteError(res, err);
        res.status(500).json({ error: 'Не удалось загрузить статистику. Попробуйте ещё раз.' });
    }
}

async function getAdminUsers(req, res) {
    try {
        const result = await pool.query(
            `SELECT u.id, u.email, u.role, u.created_at, u.last_login_at,
                    coalesce(a.answers, 0)::int AS answers,
                    CASE WHEN a.answers > 0 THEN round(100.0 * a.correct / a.answers)::int END AS correct_percent,
                    coalesce(e.exams, 0)::int AS exams,
                    le.percent AS last_exam_percent,
                    le.passed AS last_exam_passed
             FROM users u
             LEFT JOIN (
                 SELECT user_id, count(*) AS answers, count(*) FILTER (WHERE correct) AS correct
                 FROM answer_log GROUP BY user_id
             ) a ON a.user_id = u.id
             LEFT JOIN (SELECT user_id, count(*) AS exams FROM exam_history GROUP BY user_id) e ON e.user_id = u.id
             LEFT JOIN LATERAL (
                 SELECT h.percent, h.passed FROM exam_history h
                 WHERE h.user_id = u.id
                 ORDER BY h.finished_at DESC, h.id DESC
                 LIMIT 1
             ) le ON true
             ORDER BY u.last_login_at DESC NULLS LAST, u.id`
        );
        res.json(result.rows);
    } catch (err) {
        noteError(res, err);
        res.status(500).json({ error: 'Ошибка запроса к БД' });
    }
}

async function getAdminUser(req, res) {
    const id = Number(req.params.id);
    if (!Number.isSafeInteger(id) || id < 1 || id > 2147483647 || !/^\d+$/.test(req.params.id)) {
        return res.status(400).json({ error: 'Некорректный id' });
    }
    try {
        const user = await pool.query('SELECT id, email, role, created_at, last_login_at FROM users WHERE id = $1', [id]);
        if (user.rowCount === 0) {
            return res.status(404).json({ error: 'Пользователь не найден' });
        }
        res.json({ user: user.rows[0], topics: await topicStats(id), exams: await examHistory(id) });
    } catch (err) {
        noteError(res, err);
        res.status(500).json({ error: 'Ошибка запроса к БД' });
    }
}

// Вопросы с самой высокой долей ошибок среди всех пользователей; учитываются вопросы,
// на которые ответили не меньше HARD_MIN_ANSWERS раз и хотя бы раз ошиблись.
async function getHardQuestions(req, res) {
    try {
        const result = await pool.query(
            `SELECT q.id, c.name AS category_name, q.question_text,
                    count(*)::int AS answers,
                    round(100.0 * count(*) FILTER (WHERE NOT l.correct) / count(*))::int AS error_percent
             FROM answer_log l
             JOIN questions q ON q.id = l.question_id
             JOIN categories c ON c.id = q.category_id
             GROUP BY q.id, c.name
             HAVING count(*) >= $1 AND count(*) FILTER (WHERE NOT l.correct) > 0
             ORDER BY count(*) FILTER (WHERE NOT l.correct)::numeric / count(*) DESC, count(*) DESC, q.id
             LIMIT $2`,
            [HARD_MIN_ANSWERS, HARD_LIMIT]
        );
        res.json(result.rows);
    } catch (err) {
        noteError(res, err);
        res.status(500).json({ error: 'Ошибка запроса к БД' });
    }
}

module.exports = { examHistory, getMyStats, getAdminUsers, getAdminUser, getHardQuestions };
