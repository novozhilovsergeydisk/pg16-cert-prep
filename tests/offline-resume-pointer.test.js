const {test}=require('node:test');
const assert=require('node:assert/strict');
const {latestDrafts}=require('../public/js/offline-core');

test('latestDrafts chooses the most recently updated unfinished exercise per mode',()=>{
    const attempts=[
        {id:'mistakes-old',kind:'training',category_name:'Работа над ошибками',created_at:'2026-12-13T10:00:00Z',updated_at:'2026-12-13T10:01:00Z',questions:[{},{}],answers:{},draft:{index:0}},
        {id:'check-new',kind:'check',created_at:'2026-12-13T10:02:00Z',updated_at:'2026-12-13T10:04:00Z',questions:[{},{}],answers:{},draft:{index:1}},
        {id:'category-new',kind:'training',category_name:'10. Табличные пространства',created_at:'2026-12-13T10:03:00Z',updated_at:'2026-12-13T10:05:00Z',questions:[{},{}],answers:{},draft:{index:2}},
        {id:'finished-latest',kind:'training',created_at:'2026-12-13T10:06:00Z',updated_at:'2026-12-13T10:07:00Z',questions:[{}],answers:{q1:'A'},draft:{index:0}},
        {id:'no-draft-latest',kind:'training',created_at:'2026-12-13T10:08:00Z',updated_at:'2026-12-13T10:09:00Z',questions:[{},{}],answers:{},draft:null},
        {id:'exam-latest',kind:'exam',created_at:'2026-12-13T10:10:00Z',updated_at:'2026-12-13T10:11:00Z',questions:[{}],answers:{},draft:{index:0}},
    ];

    const latest=latestDrafts(attempts);
    assert.equal(latest.training.id,'category-new');
    assert.equal(latest.check.id,'check-new');
    assert.equal(latest.exam.id,'exam-latest');
});

test('latestDrafts breaks equal timestamps deterministically',()=>{
    const attempts=[
        {id:'a',kind:'training',created_at:'2026-12-13T10:00:00Z',updated_at:'2026-12-13T10:01:00Z',questions:[{}],answers:{},draft:{index:0}},
        {id:'b',kind:'training',created_at:'2026-12-13T10:00:00Z',updated_at:'2026-12-13T10:01:00Z',questions:[{}],answers:{},draft:{index:0}},
    ];

    assert.equal(latestDrafts(attempts).training.id,'b');
});
