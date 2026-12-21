const assert=require('node:assert/strict')
const {article,snapshot,web}=require('../Safari/Web/core')
const rules=require('../Safari/Web/ads.json')
assert.equal(new Set(rules.map(r=>r.id)).size,rules.length)
for (const r of rules) {
  assert.match(r.condition.urlFilter,/^\|\|[a-z0-9.-]+\^$/)
  assert.deepEqual(r.condition.excludedResourceTypes,['main_frame'])
  assert.equal(r.action.type,'block')
}
const url='https://example.org/story'
assert.equal(article(url+'?utm_source=news&id=1&fbclid=test#fragment'),url+'?id=1')
for (const bad of ['data:text/plain,hi','file:///book','javascript:alert(1)','https://me:pass@example.org',null]) assert.equal(web(bad),undefined)
for (const bad of ['http://127.0.0.1','http://[::1]','http://localhost','http://home.local','http://router.lan',url+'?token=a']) assert.equal(article(bad),undefined)
assert.deepEqual(snapshot([{url,incognito:true},{url},{url,incognito:false,title:'test'},{url:'file:///x',incognito:false}]),[{title:'test',url}])
console.log(rules.length,'rules and URL/privacy checks passed')
