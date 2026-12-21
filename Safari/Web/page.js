const adStyle=document.createElement('style')
adStyle.textContent=folioCSS
function filter(on) {
  if(on && !adStyle.isConnected)document.documentElement.append(adStyle)
  if(!on)adStyle.remove()
}
browser.storage.local.get('blocking').then(v=>filter(v.blocking!==false))
browser.storage.onChanged.addListener(ch=>{if(ch.blocking)filter(ch.blocking.newValue!==false)})
browser.runtime.onMessage.addListener(m=>{
  if(m.op==='doi')return Promise.resolve({doi:findDOI(document,location.href)||''})
})
async function checkPaper(){
  const doi=findDOI(document,location.href)
  if(!doi)return
  const r=await browser.runtime.sendMessage({op:'paper',doi})
  if(!r?.url)return
  const badge=document.createElement('a')
  badge.href=r.url
  badge.rel='noopener noreferrer'
  badge.target='_blank'
  badge.textContent='Open access ↗'
  badge.title='Open copy found by Unpaywall'
  badge.style.cssText='position:fixed;right:0;top:46%;z-index:2147483647;padding:12px;color:white;background:#08776b;font:600 14px system-ui;border-radius:12px 0 0 12px;box-shadow:0 2px 10px #0003;text-decoration:none'
  document.documentElement.append(badge)
}
checkPaper().catch(()=>{})
