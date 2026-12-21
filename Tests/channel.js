const assert=require('node:assert/strict'),vm=require('node:vm'),fs=require('node:fs')
const js=fs.readFileSync('App/MozillaChannel.js','utf8')
function channel(origin,frame=false){
 const replies=[],codes=[]
 const win={webkit:{messageHandlers:{folioOAuth:{postMessage:p=>codes.push(JSON.stringify(p))}}},
  addEventListener:(k,cb)=>win.receive=cb,dispatchEvent:e=>replies.push(JSON.parse(e.detail))}
 win.top=frame?{}:win
 vm.runInNewContext(js,{window:win,location:{origin},CustomEvent:class {constructor(k,v){this.detail=v.detail}}})
 return {win,replies,codes}
}
const host='https://accounts.firefox.com'
assert.equal(channel(host+'.example.org').win.receive,undefined)
assert.equal(channel(host,true).win.receive,undefined)
const {win,replies,codes}=channel(host)
function send(cmd,data={},id='account_updates'){
 win.receive({detail:JSON.stringify({id,message:{messageId:'3',command:'fxaccounts:'+cmd,data}})})
}
send('fxa_status')
send('can_link_account')
assert.deepEqual(replies[0].message.data.capabilities.engines,['tabs'])
assert.equal(replies[1].message.data.ok,true)
send('login',{sessionToken:'unused'})
send('oauth_login',{code:'test'})
send('oauth_login',{code:'test',state:'sample'},'wrong')
assert.equal(codes.length,0)
send('oauth_login',{code:'test',state:'sample',sessionToken:'unused'})
assert.deepEqual(codes,['{"code":"test","state":"sample"}'])
console.log('Origin, frame, message filtering and WebChannel fixtures passed')
