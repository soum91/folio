const field=id=>document.getElementById(id)
async function initReader(){
  const [tab]=await browser.tabs.query({active:true,currentWindow:true})
  const saved=await browser.storage.local.get(['email','automatic'])
  field('email').value=saved.email||''
  field('automatic').checked=!!saved.automatic
  let doi=findDOI(document,tab?.url)
  try {doi=(await browser.tabs.sendMessage(tab.id,{op:'doi'}))?.doi||doi} catch {}
  field('doi').value=doi||''
  field('reader').open=!!doi
}
async function savePrefs(){
  const email=field('email').value.trim()
  if(!email||!field('email').checkValidity())throw Error('Enter a valid contact email.')
  await browser.storage.local.set({email,automatic:field('automatic').checked})
}
field('forget').onclick=()=>run(async()=>{
  await browser.storage.local.remove(['email','automatic'])
  field('email').value=''
  field('automatic').checked=false
  return 'Email removed and automatic checks disabled.'
})
field('save').onclick=()=>run(async()=>{await savePrefs();return 'Unpaywall preferences saved.'})
field('find').onclick=()=>run(async()=>{
  await savePrefs()
  const doi=normalizeDOI(field('doi').value)
  if(!doi)throw Error('Enter the paper’s DOI.')
  const r=await browser.runtime.sendMessage({op:'paper',doi})
  if(!r?.url)throw Error(r?.error||'No copy found.')
  await browser.tabs.create({url:r.url})
})
initReader().catch(e=>statusText(e.message))
browser.storage.local.get('autoNews').then(s=>field('autoNews').checked=s.autoNews!==false)
field('autoNews').onchange=()=>run(async()=>{
  await browser.storage.local.set({autoNews:field('autoNews').checked})
  return field('autoNews').checked?'Auto-read on':'Auto-read off'
})
field('readNow').onclick=()=>run(async()=>{
  const [tab]=await browser.tabs.query({active:true,currentWindow:true})
  let response
  try { response=await browser.tabs.sendMessage(tab.id,{op:'readArticle'}) } catch {}
  return response?.message || 'Allow Folio access to this site and reload the article.'
})
