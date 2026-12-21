const assert=require('node:assert/strict'),fs=require('node:fs'),vm=require('node:vm')
const {normalizeDOI,openCopy,findDOI}=require('../Safari/Web/paper')
const doi='10.1234/abc.29'
assert.equal(normalizeDOI('https://doi.org/'+doi),doi)
assert.equal(normalizeDOI('DOI: '+doi),doi)
assert.equal(normalizeDOI('10.1234/../foo'),undefined)
assert.equal(findDOI({querySelector:()=>null},'https://journal.org/pdf/'+doi+'.pdf'),doi)
assert.equal(findDOI({querySelector:()=>({content:doi})},'https://journal.org/'),doi)
assert.equal(openCopy({best_oa_location:{url:'javascript:alert(1)'}}),undefined)
assert.equal(openCopy({oa_locations:[{url:'https://repo.example/oa'}]}),'https://repo.example/oa')
let handler,automatic=false,calls=0
const ctx={URL,normalizeDOI,openCopy,AbortSignal,browser:{storage:{local:{get:async()=>({email:'reader@example.org',automatic})}},runtime:{onMessage:{addListener:f=>handler=f}}},
fetch:async url=>{calls++;assert.equal(new URL(url).hostname,'api.unpaywall.org');assert.equal(new URL(url).pathname,'/v2/'+doi);return {ok:true,json:async()=>({best_oa_location:{url_for_pdf:'https://repo.example/file.pdf'}})}}}
vm.runInNewContext(fs.readFileSync('Safari/Web/background.js','utf8'),ctx)
;(async()=>{
 const msg={op:'paper',doi}
 await handler(msg,{tab:{incognito:false}})
 automatic=true
 await handler(msg,{tab:{incognito:true}})
 assert.equal(calls,0)
 assert.equal((await handler(msg,{tab:{incognito:false}})).url,'https://repo.example/file.pdf')
 assert.equal(calls,1)
 console.log('Unpaywall matching, opt-in, private browsing and mocked API passed')
})()
