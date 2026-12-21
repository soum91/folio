const el = id => document.getElementById(id)
const statusText = s => el('status').textContent = s
const active = async () => (await browser.tabs.query({active:true,currentWindow:true}))[0]
let busy = false
async function run(action) {
  if (busy) return
  busy = true
  statusText('Working…')
  try { statusText(await action() || '') }
  catch(e) { statusText(e.message || String(e)) }
  finally { busy = false }
}
async function native(op, data={}) {
  const r = await browser.runtime.sendNativeMessage('app.folio.safari',{op,...data})
  if (!r || r.error) throw Error(r?.error || 'Open Folio and check sign-in.')
  return r
}
function button(parent,title,action) {
  const b=document.createElement('button')
  b.textContent=title
  b.onclick=()=>run(action)
  parent.append(b)
}
function render(id,groups) {
  const container=el(id)
  container.replaceChildren()
  for (const group of groups) {
    const h=document.createElement('h2')
    h.textContent=group.name
    container.append(h)
    for (const item of group.tabs) {
      const url=web(item.url)
      if (url) button(container,(item.title || 'Open')+' · '+url.hostname,async()=>{
        await browser.tabs.create({url:url.href})
      })
    }
  }
}
async function devices() {
  el('devices').replaceChildren()
  el('inbox').replaceChildren()
  const r=await native('devices')
  for (const d of r.devices) button(el('devices'),d.name,async()=>{
    const tab=(snapshot([await active()]))[0]
    if (!tab) throw Error('Select a regular web page first.')
    await native('send',{id:d.id,tab})
    return 'Sent to '+d.name
  })
  render('inbox',r.inbox)
  return r.devices.length ? 'Choose a device to send this page.' : 'No other Send Tab devices found.'
}
el('refresh').onclick=()=>run(devices)
el('sync').onclick=()=>run(async()=>{
  if (!await browser.permissions.request({permissions:['tabs']})) throw Error('Tab access is required for Sync.')
  el('remote').replaceChildren()
  const all=await browser.tabs.query({})
  const tabs=snapshot(all)
  if (!tabs.length && all.some(t=>typeof t.incognito!=='boolean' || (!t.incognito && !t.url))) throw Error('Cannot verify Safari tab access. Check permissions.')
  if (!confirm('Share '+tabs.length+' regular tab URLs and titles with your Firefox account?')) return 'Cancelled'
  const r=await native('sync',{tabs})
  render('remote',r.groups)
  return 'Synced '+tabs.length+' tabs · '+r.groups.length+' remote devices'
})
async function setup() {
  const tab=await active()
  el('host').textContent=web(tab?.url)?.hostname.slice(0,26) || ''
  const url=article(tab?.url)
  if (url) {
    el('archive').disabled=false
    el('archive').onclick=()=>{
      el('url').textContent=url
      el('preview').hidden=!el('preview').hidden
    }
    el('lookup').onclick=()=>run(async()=>{await browser.tabs.create({url:'https://archive.ph/'+url})})
  }
  const dnr=browser.declarativeNetRequest, box=el('ads')
  box.checked=(await dnr.getEnabledRulesets()).includes('ads')
  await browser.storage.local.set({blocking:box.checked})
  box.disabled=false
  box.onchange=async()=>{
    box.disabled=true
    try {
      await dnr.updateEnabledRulesets(box.checked?{enableRulesetIds:['ads']}:{disableRulesetIds:['ads']})
      await browser.storage.local.set({blocking:box.checked})
      statusText('Reload the page to see changes.')
    } catch(e){box.checked=!box.checked;statusText(e.message)}
    finally {box.disabled=false}
  }
}
setup().catch(e=>statusText(e.message))
