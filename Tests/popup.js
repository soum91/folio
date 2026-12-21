const assert=require('node:assert/strict'), fs=require('node:fs'), vm=require('node:vm')
const nodes={}, calls=[], opened=[]
function node(){return {children:[],append(b){this.children.push(b)},replaceChildren(){this.children=[]}}}
let allow=true
const first={url:'https://news.example/story?utm_source=ad',title:'Headline',incognito:false}
const context={URL,confirm:()=>true,document:{getElementById:id=>nodes[id]??=node(),createElement:node},
 browser:{storage:{local:{set:async()=>{}}},
  tabs:{query:async()=>[first,{url:'https://private.example/',incognito:true}],create:async x=>opened.push(x.url)},
  permissions:{request:async()=>allow},
  declarativeNetRequest:{getEnabledRulesets:async()=>['ads'],updateEnabledRulesets:async x=>calls.push(x)},
  runtime:{sendNativeMessage:async(_,m)=>{
    calls.push(m)
    if(m.op==='devices') return {devices:[{name:'Laptop',id:'a'}],inbox:[]}
    if(m.op==='sync')return {groups:[{name:'Remote',tabs:[{url:'javascript:alert(1)'},{url:'https://example.org/'}]}]}
    return {sent:true}
  }}
 }}
vm.runInNewContext(['core','popup'].map(x=>fs.readFileSync('Safari/Web/'+x+'.js','utf8')).join('\n'),context)
setImmediate(async()=>{
 assert.equal(nodes.ads.checked,true)
 nodes.ads.checked=false
 await nodes.ads.onchange()
 assert.equal(calls[0].disableRulesetIds[0],'ads')
 nodes.archive.onclick()
 assert.equal(opened.length,0)
 await nodes.lookup.onclick()
 assert.equal(opened[0],'https://archive.ph/https://news.example/story')
 await nodes.refresh.onclick()
 await nodes.devices.children[0].onclick()
 assert.equal(calls[2].id,'a')
 assert.equal(calls[2].tab.url,first.url)
 allow=false
 await nodes.sync.onclick()
 assert.equal(calls.length,3)
 allow=true
 await nodes.sync.onclick()
 assert.equal(calls[3].tabs.length,1)
 assert.equal(nodes.remote.children.length,2)
 await nodes.remote.children[1].onclick()
 assert.equal(opened[1],'https://example.org/')
 console.log('Popup flows passed with mocked Safari and native responses')
})
