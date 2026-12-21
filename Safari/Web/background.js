async function lookup(msg,sender) {
  const doi=normalizeDOI(msg.doi)
  if(!doi)return {error:'Enter a valid DOI.'}
  const {email,automatic}=await browser.storage.local.get(['email','automatic'])
  if(sender.tab && ((!automatic && !msg.manual) || sender.tab.incognito!==false || sender.frameId>0))return {}
  if(!email)return {error:'Enter a contact email for Unpaywall.'}
  const url=new URL('https://api.unpaywall.org/v2/'+doi.split('/').map(encodeURIComponent).join('/'))
  url.searchParams.set('email',email)
  try {
    const res=await fetch(url.href,{credentials:'omit',referrerPolicy:'no-referrer',redirect:'error',signal:AbortSignal.timeout(12000)})
    if(res.status===404)return {error:'DOI not found in Unpaywall.'}
    if(!res.ok)return {error:'Unpaywall returned '+res.status+'. Check your email or try again.'}
    const copy=openCopy(await res.json())
    return copy ? {url:copy} : {error:'No open copy found. Try Archive.ph.'}
  } catch {return {error:'Cannot reach Unpaywall. Check Safari website access.'}}
}
browser.runtime.onMessage.addListener((m,sender)=>{
  if(m.op==='regularPage')return Promise.resolve(sender.tab?.incognito===false && !sender.frameId)
  if(m.op==='paper')return lookup(m,sender)
})
