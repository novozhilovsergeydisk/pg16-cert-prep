// Накладывает более поздние исправления (054–056, 060–062, 064–099, 101–103, 105, 109, 110, 112, 114, 116, 118, 120, 121, 123, 124, 126, 128, 131, 134, 159, 161–163) на вопрос из исходника набора: тесты сверяют базу с итоговым текстом,
// а уже выложенные миграции наборов остаются неизменными.
const later = [
    ...require('../scripts/questions/054_sections_review_fixes').fixes,
    ...require('../scripts/questions/055_pgoptions_export').fixes,
    ...require('../scripts/questions/056_pending_restart').fixes,
    ...require('../scripts/questions/060_codex_review_fixes').fixes,
    ...require('../scripts/questions/061_option_length_topic20').fixes,
    ...require('../scripts/questions/062_option_length_topic18').fixes,
    ...require('../scripts/questions/064_codex_recheck_fixes').fixes,
    ...require('../scripts/questions/065_option_length_topic14').fixes,
    ...require('../scripts/questions/066_codex_recheck2_fixes').fixes,
    ...require('../scripts/questions/067_option_length_topic06').fixes,
    ...require('../scripts/questions/068_option_length_topic02').fixes,
    ...require('../scripts/questions/069_option_length_topic07').fixes,
    ...require('../scripts/questions/070_codex_topic02_fixes').fixes,
    ...require('../scripts/questions/071_codex_topic07_fixes').fixes,
    ...require('../scripts/questions/072_option_length_topic16').fixes,
    ...require('../scripts/questions/073_option_length_topic15').fixes,
    ...require('../scripts/questions/074_option_length_topic10').fixes,
    ...require('../scripts/questions/075_option_length_topic04').fixes,
    ...require('../scripts/questions/076_option_length_topic05').fixes,
    ...require('../scripts/questions/077_option_length_topic09').fixes,
    ...require('../scripts/questions/078_codex_topic10_fixes').fixes,
    ...require('../scripts/questions/079_option_length_topic11').fixes,
    ...require('../scripts/questions/080_option_length_topic13').fixes,
    ...require('../scripts/questions/081_option_length_topic08').fixes,
    ...require('../scripts/questions/082_codex_topic11_fixes').fixes,
    ...require('../scripts/questions/083_codex_topic08_fixes').fixes,
    ...require('../scripts/questions/084_option_length_topic12').fixes,
    ...require('../scripts/questions/085_option_length_topic03').fixes,
    ...require('../scripts/questions/086_codex_topic12_fixes').fixes,
    ...require('../scripts/questions/087_option_length_topic01').fixes,
    ...require('../scripts/questions/088_option_length_topic17').fixes,
    ...require('../scripts/questions/089_codex_topic17_fixes').fixes,
    ...require('../scripts/questions/090_option_length_topic19').fixes,
    ...require('../scripts/questions/091_codex_topic19_fixes').fixes,
    ...require('../scripts/questions/092_codex_topic04_fixes').fixes,
    ...require('../scripts/questions/093_codex_topic05_fixes').fixes,
    ...require('../scripts/questions/094_codex_topic06_fixes').fixes,
    ...require('../scripts/questions/095_codex_topic14_fixes').fixes,
    ...require('../scripts/questions/096_codex_topic15_fixes').fixes,
    ...require('../scripts/questions/097_codex_topic03_fixes').fixes,
    ...require('../scripts/questions/098_codex_topic16_fixes').fixes,
    ...require('../scripts/questions/099_codex_topic13_fixes').fixes,
    ...require('../scripts/questions/101_codex_topic01_fixes').fixes,
    ...require('../scripts/questions/102_codex_topic09_fixes').fixes,
    ...require('../scripts/questions/103_codex_row_locks_fixes').fixes,
    ...require('../scripts/questions/105_style_topic05').fixes,
    ...require('../scripts/questions/109_style_topic17').fixes,
    ...require('../scripts/questions/110_topic05_q2241').fixes,
    ...require('../scripts/questions/112_oddities_topics01_04').fixes,
    ...require('../scripts/questions/114_oddities_topics05_08').fixes,
    ...require('../scripts/questions/116_oddities_topics09_13').fixes,
    ...require('../scripts/questions/118_oddities_topics14_16').fixes,
    ...require('../scripts/questions/120_oddities_topics18_20').fixes,
    ...require('../scripts/questions/121_second_round_topics05_16').fixes,
    ...require('../scripts/questions/123_q2241_wording').fixes,
    ...require('../scripts/questions/124_second_round_topics18_20').fixes,
    ...require('../scripts/questions/126_multi_topics06_07_12_16').fixes,
    ...require('../scripts/questions/128_topic08_lecture_notes').fixes,
    ...require('../scripts/questions/131_second_round_topic08').fixes,
    ...require('../scripts/questions/134_codex_topic11_set132').fixes,
    ...require('../scripts/questions/144_backup_conditions').fixes,
    ...require('../scripts/questions/159_multi_wording_01_08').fixes,
    ...require('../scripts/questions/161_multi_wording_09_20').fixes,
    ...require('../scripts/questions/162_q762_wording').fixes,
    ...require('../scripts/questions/163_q704_tx_labels').fixes,
];

module.exports = function withLaterFixes(item) {
    let q = item.q;
    let e = item.e;
    let kind = item.kind;
    const opts = item.opts.map(([text, ok, note]) => [text, ok, note]);
    // Исправления применяются по порядку: каждое видит вопрос под тем именем, какое он имел к этому моменту.
    for (const f of later) {
        if (f.kind === 'question' && f.q === q) { q = f.new; continue; }
        if (f.q !== q) continue;
        if (f.kind === 'explanation' && e === f.old) e = f.new;
        if (f.kind === 'option') {
            const opt = opts.find((o) => o[0] === f.opt);
            if (!opt) continue;
            if (f.newNote && opt[2] === f.oldNote) opt[2] = f.newNote;
            if (f.newOpt) opt[0] = f.newOpt;
        }
        // Новый ключ: верные варианты — по буквам ключа, вопрос с несколькими ответами становится multi.
        if (f.kind === 'key') {
            opts.forEach((o, i) => { o[1] = f.new.includes('ABCDE'[i]); });
            if (kind !== 'code') kind = f.new.length > 1 ? 'multi' : 'single';
        }
    }
    return { ...item, kind, q, e, opts };
};

// Все поздние исправления: тесты прежних миграций учитывают их при проверке итогового текста.
module.exports.later = later;
