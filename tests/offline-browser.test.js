const {test,before,after}=require('node:test');
const assert=require('node:assert/strict');const crypto=require('node:crypto');
const {chromium}=require('playwright');
process.env.NODE_ENV='test';process.env.DOTENV_CONFIG_QUIET='true';
const app=require('../server'),pool=require('../src/config/db');
let server,base,browser,nextIp=30;
async function query(sql,args){try{return await pool.query(sql,args);}catch(e){throw Object.assign(new Error('PWA test database operation failed'),{code:e.code});}}
before(async()=>{server=app.listen(0,'127.0.0.1');await new Promise(r=>server.once('listening',r));base='http://127.0.0.1:'+server.address().port;
    browser=await chromium.launch({executablePath:process.env.BROWSER_EXECUTABLE_PATH||undefined});});
after(async()=>{await browser?.close();await new Promise(r=>server.close(r));await pool.end();});
async function fixture(t){
    const uid=(await query('INSERT INTO users(email) VALUES($1) RETURNING id',['offline-browser-'+crypto.randomUUID()+'@example.test'])).rows[0].id;
    const token=crypto.randomBytes(32).toString('base64url');await query("INSERT INTO sessions(token_hash,user_id,expires_at) VALUES($1,$2,now()+interval '1 hour')",[crypto.createHash('sha256').update(token).digest(),uid]);
    const contexts=[];t.after(async()=>{for(const c of contexts)await c.close();await query('DELETE FROM users WHERE id=$1',[uid]);});
    async function device(){
        const context=await browser.newContext({viewport:{width:390,height:844},extraHTTPHeaders:{'X-Forwarded-For':'198.51.100.'+(++nextIp)}});contexts.push(context);
        await context.addCookies([{name:'sid',value:token,url:base,httpOnly:true,sameSite:'Lax'}]);
        const page=await context.newPage();page.setDefaultTimeout(15000);
        const errors=[];page.on('pageerror',()=>errors.push(true));t.after(()=>assert.equal(errors.length,0,'No unhandled browser errors'));
        await page.goto(base);await page.waitForFunction(()=>PGOffline.inspect().ready,null,{timeout:60000});
        await page.locator('#categories .card').first().waitFor();
        await page.evaluate(async()=>{await navigator.serviceWorker.ready;if(!navigator.serviceWorker.controller)await new Promise(r=>navigator.serviceWorker.addEventListener('controllerchange',r,{once:true}));});
        return {context,page};
    }
    return {uid,token,device};
}
async function synced(page){
    const since=Date.now();
    await page.evaluate(()=>PGOffline.sync());
    try {await page.waitForFunction(since=>{const s=PGOffline.inspect();return s.pending===0&&!s.busy&&s.syncedAt>=since;},since,{timeout:30000});}
    catch {assert.fail(JSON.stringify(await page.evaluate(()=>({state:PGOffline.inspect(),message:document.getElementById('sync-status').textContent}))));}
}
async function create(page,kind){
    return page.evaluate(async kind=>{
        const c=(await PGOffline.request('/api/categories')).value.find(c=>c.in_exam&&c.exam_allowed);
        const route=kind==='check'?'/api/option-checks/batches':'/api/training/batches';
        return (await PGOffline.request(route,{method:'POST',body:JSON.stringify({category_id:c.id,limit:2})})).value;
    },kind);
}
async function answer(page,batch,kind='training'){
    const body=kind==='check'?{batch_id:batch.id,question_id:batch.cards[0].question_id,fits:true}:
        {training_batch_id:batch.id,question_id:batch.questions[0].id,answer:Object.keys(batch.questions[0].options)[0]};
    return page.evaluate(async({body,kind})=>(await PGOffline.request(kind==='check'?'/api/option-checks':'/api/answers',{method:'POST',body:JSON.stringify(body)})).value,{body,kind});
}
test('Allowed phone account hides AI offline and restores it after server confirmation', async t => {
    const f = await fixture(t);
    const saved = [process.env.AI_ENABLED, process.env.AI_OWNER_USER_ID];
    process.env.AI_ENABLED = '1';
    process.env.AI_OWNER_USER_ID = '2147483647,' + f.uid;
    t.after(() => {
        for (const [i, key] of ['AI_ENABLED', 'AI_OWNER_USER_ID'].entries()) {
            if (saved[i] === undefined) delete process.env[key];
            else process.env[key] = saved[i];
        }
    });
    const { context, page } = await f.device();
    await page.locator('#nav-ai').click();
    await page.locator('#ai-home textarea').waitFor();
    await page.route('**/api/me', route => route.request().method() === 'HEAD' ? route.abort() : route.continue());
    await page.evaluate(() => window.dispatchEvent(new Event('pageshow')));
    await page.locator('#connection-status').waitFor();
    assert.equal(await page.evaluate(() => navigator.onLine), true);
    await page.locator('#ai-home textarea').waitFor({ state: 'hidden' });
    await page.unroute('**/api/me');
    await page.evaluate(() => window.dispatchEvent(new Event('pageshow')));
    await page.locator('#nav-ai').click();
    await page.locator('#ai-home textarea').waitFor();
    await context.setOffline(true);
    await page.locator('#nav-ai').waitFor({ state: 'hidden' });
    await page.locator('#ai-home textarea').waitFor({ state: 'hidden' });
    await page.goto(base + '/#/ai');
    await page.reload();
    await page.locator('#categories .card').first().waitFor();
    assert.equal(await page.locator('#nav-ai').isVisible(), false);
    assert.equal(await page.locator('#ai-home textarea').isVisible(), false);
    await context.setOffline(false);
    await page.locator('#nav-ai').click();
    await page.locator('#ai-home textarea').waitFor();
});

test('PWA cold launch offline, all learning modes, materials and recovery without duplicate results',async t=>{
    const f=await fixture(t),{context,page}=await f.device();
    const manifest=await page.evaluate(async()=>await (await fetch('/manifest.webmanifest')).json());assert.equal(manifest.display,'standalone');
    const statusSelector = '#connection-status';
    const connectionStatus = page.locator(statusSelector);
    assert.equal(await connectionStatus.isVisible(), false);
    await context.setOffline(true);
    await connectionStatus.waitFor({state:'visible'});
    assert.equal(await connectionStatus.textContent(), 'Нет связи с сервером');
    await page.close();const offline=await context.newPage();offline.setDefaultTimeout(15000);
    await offline.goto(base);await offline.locator('#categories .card').first().waitFor();
    const offlineStatus = offline.locator(statusSelector);
    await offlineStatus.waitFor({state:'visible'});
    assert.equal(await offlineStatus.evaluate(el => getComputedStyle(el).backgroundColor), 'rgb(255, 215, 138)');
    assert.equal(await offline.evaluate(()=>PGOffline.inspect().ready),true);
    await offline.locator('#categories .card').first().click();
    await offline.locator('#options input').first().check({force:true});await offline.locator('#submit').click();
    await offline.locator('#result').waitFor({state:'visible'});assert.match(await offline.locator('#sync-status').textContent(),/устройстве|связи/);
    const cards=await create(offline,'check');await answer(offline,cards,'check');
    const summary=await offline.evaluate(async()=>{
        const categories=(await PGOffline.request('/api/categories')).value.filter(c=>c.exam_allowed&&c.in_exam);
        const qs=(await PGOffline.request('/api/exam?count=2&categories='+categories[0].id)).value;
        const result=(await PGOffline.request('/api/exam/check',{method:'POST',body:JSON.stringify({submission_id:crypto.randomUUID(),answers:qs.map(q=>({question_id:q.id,answer:Object.keys(q.options)[0],order:Object.keys(q.options)})),duration_seconds:10})})).value;
        return {result,material:PGOffline.document('/api/practice/01'),stats:(await PGOffline.request('/api/stats')).value,history:(await PGOffline.request('/api/exam/history')).value};
    });assert.equal(summary.result.total,2);assert.ok(summary.material.length>100);assert.equal(summary.history.length,1);
    assert.ok(summary.stats.topics.some(c=>c.answered>0));
    assert.ok(summary.stats.summary.answers>0);
    assert.ok(summary.stats.summary.sections>0);
    assert.equal(summary.stats.summary.correct_percent, Math.round(summary.stats.summary.correct*100/summary.stats.summary.answers));
    assert.ok(summary.stats.option_summary.answers>0);
    await context.setOffline(false);
    await offlineStatus.waitFor({state:'hidden'});
    await synced(offline);
    const first=(await query('SELECT count(*)::int n FROM answer_log WHERE user_id=$1',[f.uid])).rows[0].n;
    assert.equal(first,3);assert.equal((await query('SELECT count(*)::int n FROM option_check_answers WHERE user_id=$1',[f.uid])).rows[0].n,1);
    await synced(offline);assert.equal((await query('SELECT count(*)::int n FROM answer_log WHERE user_id=$1',[f.uid])).rows[0].n,first);
    await offline.locator('#nav-results').click();await offline.locator('#open-stats').click();
    await offline.locator('#stats-content').waitFor({state:'visible'});
    assert.match(await offline.locator('#stats-summary').textContent(),/Средний процент по темам.*\d+%/s);
});
test('Offline statistics average only completed training passes', async t => {
    const f = await fixture(t), { page } = await f.device();
    const batch = await create(page, 'training');
    const pass = await page.evaluate(async batch => {
        let correct = 0;
        for (const q of batch.questions) {
            const result = (await PGOffline.request('/api/answers', { method: 'POST', body: JSON.stringify({
                training_batch_id: batch.id, question_id: q.id, answer: Object.keys(q.options)[0]
            }) })).value;
            if (result.correct) correct += 1;
        }
        return { correct, total: batch.questions.length, summary: (await PGOffline.request('/api/stats')).value.pass_summary };
    }, batch);
    assert.equal(pass.summary.passes, 1);
    assert.equal(pass.summary.sections, 1);
    assert.equal(pass.summary.percent, Math.round(pass.correct * 100 / pass.total));
    // Брошенная попытка не участвует в среднем проценте.
    const partial = await create(page, 'training');
    await answer(page, partial);
    const after = await page.evaluate(async () => (await PGOffline.request('/api/stats')).value.pass_summary);
    assert.deepEqual([after.passes, after.sections, after.percent], [1, 1, pass.summary.percent]);
});
test('Offline training history includes only completed category batches and shows real scores', async t => {
    const f = await fixture(t), { context, page } = await f.device();
    await context.setOffline(true);
    const batch = await create(page, 'training');
    let correct = 0;
    for (const [index, question] of batch.questions.entries()) {
        const answerRow = (await query('SELECT correct_answer FROM questions WHERE id=$1', [question.id])).rows[0];
        const value = index === 0
            ? answerRow.correct_answer
            : Object.keys(question.options).find(key => key !== answerRow.correct_answer);
        const result = await page.evaluate(async payload => (await PGOffline.request('/api/answers', {
            method: 'POST', body: JSON.stringify(payload)
        })).value, { training_batch_id: batch.id, question_id: question.id, answer: value });
        if (result.correct) correct += 1;
    }
    const mistakes = await page.evaluate(async () => (await PGOffline.request('/api/training/batches', {
        method: 'POST', body: JSON.stringify({ mode: 'mistakes' })
    })).value);
    assert.ok(mistakes.questions.length > 0);
    for (const question of mistakes.questions) {
        const value = (await query('SELECT correct_answer FROM questions WHERE id=$1', [question.id])).rows[0].correct_answer;
        await page.evaluate(async payload => PGOffline.request('/api/answers', {
            method: 'POST', body: JSON.stringify(payload)
        }), { training_batch_id: mistakes.id, question_id: question.id, answer: value });
    }
    const partial = await create(page, 'training');
    await answer(page, partial);
    const history = await page.evaluate(async () => (await PGOffline.request('/api/training/batches')).value);
    assert.equal(history.batches.length, 1);
    assert.equal(history.batches[0].id, batch.id);
    assert.deepEqual([history.batches[0].correct, history.batches[0].answered, history.batches[0].question_count],
        [correct, batch.questions.length, batch.questions.length]);
    await page.locator('#nav-results').click();
    await page.locator('#open-training-history').click();
    await page.locator('.training-history-item').first().waitFor();
    assert.equal(await page.locator('.training-history-item').count(), 1);
    assert.match(await page.locator('.training-history-item').first().locator('span').textContent(),
        new RegExp(`Верно ${correct} из ${batch.questions.length} \\(${Math.round(correct * 100 / batch.questions.length)} %\\)`));
});
test('Only new questions works offline and the profile preference synchronizes', async t => {
    const f = await fixture(t);
    const { context, page } = await f.device();
    await context.setOffline(true);
    const category = await page.evaluate(async () => (await PGOffline.request('/api/categories')).value[0]);
    const createBatch = () => page.evaluate(async categoryId => {
        const options = { method: 'POST', body: JSON.stringify({ category_id: categoryId, limit: 200 }) };
        return (await PGOffline.request('/api/training/batches', options)).value;
    }, category.id);
    const ordinary = await createBatch();
    await answer(page, ordinary);
    await page.locator('#user-bar summary').click();
    const setting = page.getByRole('checkbox', { name: 'Только новые вопросы' });
    assert.equal(await setting.isChecked(), false);
    await setting.check();
    await page.waitForFunction(() => PGOffline.profile()?.only_new_questions === true);
    const fresh = await createBatch();
    assert.equal(fresh.questions.length, ordinary.questions.length - 1);
    assert.ok(fresh.questions.every(q => q.id !== ordinary.questions[0].id));

    await page.reload();
    await page.locator('#user-bar summary').click();
    assert.equal(await setting.isChecked(), true);
    await context.setOffline(false);
    await synced(page);
    assert.equal((await query('SELECT only_new_questions FROM users WHERE id=$1', [f.uid])).rows[0].only_new_questions, true);
    if (await page.locator('#user-bar').getAttribute('open') === null) {
        await page.locator('#user-bar summary').click();
    }
    await setting.uncheck();
    await page.waitForFunction(() => PGOffline.profile()?.only_new_questions === false);
    assert.equal((await createBatch()).questions.length, ordinary.questions.length);
    await synced(page);
    assert.equal((await query('SELECT only_new_questions FROM users WHERE id=$1', [f.uid])).rows[0].only_new_questions, false);
});

test('Connection indicator detects request failure on mobile and desktop while the browser reports online', async t => {
    const f = await fixture(t), {page} = await f.device();
    const status = page.locator('#connection-status');
    await synced(page);
    assert.match(await page.locator('#sync-status').textContent(), /^Синхронизировано: /);
    for (const width of [390, 1280]) {
        await page.setViewportSize({ width, height: 844 });
        await page.route('**/api/me', route => route.request().method() === 'HEAD' ? route.abort('internetdisconnected') : route.continue());
        await page.evaluate(() => window.dispatchEvent(new Event('pageshow')));
        await status.waitFor({state:'visible'});
        assert.equal(await page.evaluate(() => navigator.onLine), true);
        assert.equal(await status.textContent(), 'Нет связи с сервером');
        assert.equal(await status.evaluate(el => getComputedStyle(el).backgroundColor), 'rgb(255, 215, 138)');
        await page.unroute('**/api/me');
        await page.evaluate(() => window.dispatchEvent(new Event('pageshow')));
        await status.waitFor({state:'hidden'});
    }
});
test('PWA opens training online when IndexedDB does not respond and preserves the offline queue', async t => {
    const f = await fixture(t), {context, page} = await f.device();
    await context.setOffline(true);
    await answer(page, await create(page, 'training'));
    assert.ok(await page.evaluate(() => PGOffline.inspect().pending > 0));
    await page.close();
    const stalled = await context.newPage();
    await stalled.addInitScript(() => {
        indexedDB.open = () => new EventTarget();
    });
    await stalled.goto(base);
    await stalled.locator('#startup-retry').waitFor({timeout: 6000});
    assert.match(await stalled.locator('#startup-message').textContent(), /Нет связи/);

    const profile = stalled.waitForRequest(request =>
        request.method() === 'GET' && request.url().endsWith('/api/me'));
    const report = stalled.waitForRequest(request =>
        request.url().endsWith('/api/client-errors') && request.postDataJSON()?.operation === 'offline-storage');
    await context.setOffline(false);
    await stalled.locator('#startup-retry').click();
    await profile;
    await stalled.locator('#categories .card').first().waitFor({timeout: 6000});
    assert.equal((await report).postDataJSON().kind, 'local');
    await stalled.locator('#categories .card').first().click();
    await stalled.locator('#question-view').waitFor();
    await stalled.close();

    const recovered = await context.newPage();
    await recovered.goto(base);
    await recovered.waitForFunction(() => PGOffline.inspect().ready);
    await synced(recovered);
    assert.equal((await query('SELECT count(*)::int n FROM answer_log WHERE user_id=$1',[f.uid])).rows[0].n, 1);
    await synced(recovered);
    assert.equal((await query('SELECT count(*)::int n FROM answer_log WHERE user_id=$1',[f.uid])).rows[0].n, 1);

    await context.setOffline(true);
    assert.equal(await recovered.evaluate(() => PGOffline.logout()), true);
    await recovered.close();
    await context.setOffline(false);
    const signedOut = await context.newPage();
    await signedOut.addInitScript(() => {
        indexedDB.open = () => new EventTarget();
    });
    await signedOut.goto(base);
    await signedOut.locator('#login-view').waitFor({timeout: 6000});
    assert.equal(await signedOut.locator('#categories-view').isVisible(), false);
});
test('An answer in mistake review survives a closed connection and a slow IndexedDB transaction', async t => {
    const f = await fixture(t);
    const question = (await query('SELECT id FROM questions ORDER BY id LIMIT 1')).rows[0];
    await query('INSERT INTO answer_log(user_id,question_id,correct) VALUES($1,$2,false)', [f.uid,question.id]);
    const {page} = await f.device();
    await synced(page);
    await page.evaluate(() => PGOffline.setSyncMode('manual'));
    await page.locator('#open-mistakes').click();
    await page.locator('#options input').first().check({force:true});
    await page.evaluate(async () => {
        // Hold a competing write transaction beyond the old two-second timeout.
        const db = await new Promise(resolve => {
            const open = indexedDB.open('pg16-offline', 1);
            open.onsuccess = () => resolve(open.result);
        });
        const tx = db.transaction('records', 'readwrite');
        const store = tx.objectStore('records');
        const until = performance.now() + 3500;
        function hold() {
            store.get('lease').onsuccess = () => { if (performance.now() < until) hold(); };
        }
        hold();
        tx.oncomplete = () => db.close();
        const transaction = IDBDatabase.prototype.transaction;
        IDBDatabase.prototype.transaction = function (...args) {
            IDBDatabase.prototype.transaction = transaction;
            this.close();
            return transaction.apply(this, args);
        };
    });
    await page.locator('#submit').click();
    await page.locator('#result').waitFor({state:'visible'});
    assert.equal(await page.locator('#error').isVisible(), false);
    await page.evaluate(() => PGOffline.sync({manual:true}));
    const saved = await query('SELECT count(*)::int n FROM answer_log WHERE user_id=$1 AND training_batch_id IS NOT NULL',[f.uid]);
    assert.equal(saved.rows[0].n, 1);
});
test('Blocked IndexedDB read reports its phase and permits retry after reconnecting', async t => {
    const f = await fixture(t), {page, context} = await f.device();
    await page.locator('#categories .card').first().click();
    await page.locator('#options input').first().check({force:true});
    await synced(page);
    await context.setOffline(true);
    await page.evaluate(async () => {
        const db = await new Promise(resolve => {
            const open = indexedDB.open('pg16-offline', 1);
            open.onsuccess = () => resolve(open.result);
        });
        const tx = db.transaction('records', 'readwrite');
        const store = tx.objectStore('records');
        const deadline = performance.now() + 22000;
        let held = true;
        window.releaseTestTransaction = () => { held = false; };
        function hold() {
            store.get('lease').onsuccess = () => { if (held && performance.now() < deadline) hold(); };
        }
        hold();
        tx.oncomplete = () => db.close();
    });
    await page.locator('#submit').click();
    await page.locator('#error').waitFor({timeout:25000});
    const delivered = page.waitForResponse(response => response.url().endsWith('/api/client-errors')
        && response.request().postDataJSON()?.path === '/api/answers' && response.status() === 204);
    await page.evaluate(() => window.releaseTestTransaction());
    await context.setOffline(false);
    const { idb } = (await delivered).request().postDataJSON();
    assert.equal(idb.phase, 'read');
    assert.ok(idb.timings.read >= 14900);
    assert.equal(idb.timings.write, undefined);
    await page.locator('#submit').click();
    await page.locator('#result').waitFor();
    await synced(page);
    const saved = await query('SELECT count(*)::int n FROM answer_log WHERE user_id=$1', [f.uid]);
    assert.equal(saved.rows[0].n, 1);
});

test('Mobile PWA resumes training and saves an answer while startup sync is waiting', async t => {
    const f = await fixture(t), {page} = await f.device();
    await page.locator('#categories .card').first().click();
    await page.locator('#question-view').waitFor();
    await synced(page);
    let intercept, release;
    const intercepted = new Promise(resolve => { intercept = resolve; });
    const gate = new Promise(resolve => { release = resolve; });
    await page.route('**/api/sync/changes?*', async route => {
        intercept();
        await gate;
        await route.continue().catch(() => {});
    });
    try {
        await page.reload();
        await Promise.race([intercepted, page.waitForRequest('**/api/sync/changes?*', {timeout:10000})]);
        await page.locator('#practice-resume-button').click({timeout:5000});
        await page.locator('#options input').first().check({force:true});
        await page.locator('#submit').click();
        await page.locator('#result').waitFor({state:'visible',timeout:5000});
        assert.equal(await page.evaluate(() => PGOffline.inspect().busy), true);
    } finally { release(); }
    await synced(page);
});
test('A local answer error and an interrupted operation reach the server after offline reload', async t => {
    const f = await fixture(t), {context,page} = await f.device();
    await page.locator('#categories .card').first().click();
    await page.locator('#question-view').waitFor();
    await context.setOffline(true);
    await page.evaluate(() => {
        const request = PGOffline.request;
        PGOffline.request = (url, options) => url === '/api/answers' ? Promise.reject(new Error('Simulated local storage failure')) : request(url, options);
    });
    await page.locator('#options input').first().check({force:true});
    await page.locator('#submit').click();
    await page.locator('#error').waitFor({state:'visible'});
    await page.evaluate(() => localStorage.setItem('pg16-operation:submit-answer', JSON.stringify({
        operation:'submit-answer', screen:'question', started:Date.now() - 20000,
    })));
    await page.reload();
    await page.waitForFunction(() => {
        const reports = Object.keys(localStorage).filter(key => key.startsWith('pg16-report:'))
            .map(key => JSON.parse(localStorage.getItem(key)));
        return reports.some(report => report.kind === 'local' && report.path === '/api/answers')
            && reports.some(report => report.kind === 'operation-interrupted' && report.operation === 'submit-answer');
    });
    const delivered = ['local', 'operation-interrupted'].map(kind => page.waitForResponse(response =>
        response.url().endsWith('/api/client-errors') && response.status() === 204 && response.request().postDataJSON()?.kind === kind));
    await context.setOffline(false);
    const [local, interrupted] = (await Promise.all(delivered)).map(response => response.request().postDataJSON());
    assert.equal(local.path, '/api/answers');
    assert.equal(interrupted.operation, 'submit-answer');
    await page.waitForFunction(() => !Object.keys(localStorage).some(key => key.startsWith('pg16-report:')));
    await synced(page);
});
test('Two devices exchange independent exercises, profile and results in both directions',async t=>{
    const f=await fixture(t),a=await f.device(),b=await f.device();
    await a.context.setOffline(true);await b.context.setOffline(true);
    const x=await create(a.page,'training'),y=await create(b.page,'training');
    for(const [page,batch] of [[a.page,x],[b.page,y]])for(const question of batch.questions){
        const key=(await query('SELECT correct_answer FROM questions WHERE id=$1',[question.id])).rows[0].correct_answer;
        await page.evaluate(async payload=>PGOffline.request('/api/answers',{method:'POST',body:JSON.stringify(payload)}),
            {training_batch_id:batch.id,question_id:question.id,answer:key});
    }
    await a.page.evaluate(()=>PGOffline.request('/api/me/theme',{method:'POST',body:JSON.stringify({theme:'dark'})}));
    await a.context.setOffline(false);await synced(a.page);await b.context.setOffline(false);await synced(b.page);await synced(a.page);
    for(const page of [a.page,b.page]){
        const history=await page.evaluate(async()=>(await PGOffline.request('/api/training/batches')).value.batches);
        assert.equal(history.length,2);
        assert.equal(history.every(row=>row.answered===row.question_count),true);
        assert.equal(history.reduce((n,row)=>n+row.answered,0),x.questions.length+y.questions.length);
    }
    assert.equal(await b.page.evaluate(()=>PGOffline.profile().theme),'dark');
});
test('Interrupted receipt retries safely; expired session preserves queue for the same account',async t=>{
    const f=await fixture(t),{context,page}=await f.device();
    await context.setOffline(true);const batch=await create(page,'training');await answer(page,batch);
    await query('UPDATE sessions SET expires_at=now()-interval \'1 second\' WHERE user_id=$1',[f.uid]);
    await context.setOffline(false);await page.evaluate(()=>PGOffline.sync());
    await page.waitForFunction(()=>document.getElementById('sync-status').textContent.includes('войдите снова'),null,{timeout:30000});
    assert.ok(await page.evaluate(()=>PGOffline.inspect().pending>0));
    await query('UPDATE sessions SET expires_at=now()+interval \'1 hour\' WHERE user_id=$1',[f.uid]);
    await synced(page);assert.equal((await query('SELECT count(*)::int n FROM answer_log WHERE user_id=$1',[f.uid])).rows[0].n,1);
});
test('Exam draft survives offline reload and finishes with the original deadline',async t=>{
    const f=await fixture(t),{context,page}=await f.device();await context.setOffline(true);
    await page.locator('a[href="#/exam"]').click();await page.locator('#exam-start').click();
    await page.locator('#exam-options input').first().check({force:true});
    await page.waitForFunction(()=>PGOffline.inspect().pending>0);
    const draft=await page.evaluate(()=>JSON.parse(localStorage.getItem(Object.keys(localStorage).find(k=>k.startsWith('pg16-exam:')))));
    await page.reload();await page.locator('#exam-view').waitFor({state:'visible'});
    await page.locator('#exam-timer').waitFor({state:'visible'});
    const restored=await page.evaluate(()=>JSON.parse(localStorage.getItem(Object.keys(localStorage).find(k=>k.startsWith('pg16-exam:')))));
    assert.equal(restored.deadline,draft.deadline);assert.deepEqual(restored.answers,draft.answers);
    await context.setOffline(false);await synced(page);
});
test('Manual sync mode keeps results local until the user asks to sync',async t=>{
    const f=await fixture(t),{page}=await f.device();
    assert.equal(await page.locator('#sync-mode-select').inputValue(),'auto');
    await page.evaluate(()=>PGOffline.setSyncMode('manual'));
    assert.equal(await page.locator('#sync-mode-select').inputValue(),'manual');
    const batch=await create(page,'training');await answer(page,batch);
    await page.waitForFunction(()=>PGOffline.inspect().pending>=2,null,{timeout:30000});
    await page.waitForTimeout(300);
    assert.equal((await query('SELECT count(*)::int n FROM answer_log WHERE user_id=$1',[f.uid])).rows[0].n,0);
    assert.match(await page.locator('#sync-status').textContent(),/вручную/);
    await page.locator('#sync-retry').click();
    await page.waitForFunction(()=>{const s=PGOffline.inspect();return s.pending===0&&!s.busy;},null,{timeout:30000});
    assert.equal((await query('SELECT count(*)::int n FROM answer_log WHERE user_id=$1',[f.uid])).rows[0].n,1);
    await page.evaluate(()=>PGOffline.setSyncMode('auto'));
});
