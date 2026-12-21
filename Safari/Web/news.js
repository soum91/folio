// Read only the current document. Never request subscriber endpoints.
(() => {
  const wallText = /(?:subscribe|sign in|log in|register|join|unlock|abonnez-vous|connectez-vous).{0,55}(?:continue reading|read (?:the |this |full |more)|keep reading|access (?:the |this |full )|unlock|lire la suite)|(?:only (?:for |available to )?(?:paid )?subscribers|subscribers?[- ]only|for subscribers only|you.ve reached (?:your|the) (?:free |monthly )?(?:article |reading )?limit|this article is (?:reserved for|exclusive to)|réservé aux abonnés|to continue reading.{0,35}subscribe)/i
  const wallSelectors = '[id*="paywall" i],[class*="paywall" i],[data-testid*="paywall" i],[data-component*="paywall" i],.piano-offer,#gateway-content,#gatewayCreative,.tp-modal,[class*="subscription-wall" i],[class*="subscriber-gate" i],[class*="regwall" i]'
  const clean = s => (s || '').replace(/\s+/g,' ').trim()
  const archived = host => /(^|\.)(archive\.(ph|is|today|fo|li|md|vn|org)|webcache\.googleusercontent\.com)\.?$/i.test(host)
  function visible(n){
    const s=getComputedStyle(n)
    return s.visibility!=='hidden' && s.display!=='none' && n.getClientRects().length>0
  }
  function story(){
    const roots=[...document.querySelectorAll('article,[itemprop="articleBody"],[class*="article-body" i],[data-testid="article-body"],.story-body,.entry-content')]
    const meta=document.querySelector('meta[property="og:type" i][content="article" i]')
    const root=roots.sort((a,b)=>b.textContent.length-a.textContent.length)[0] || (meta && document.querySelector('main')) || document.querySelector('main:has(h1)')
    if(!root && !meta)return
    const area=root || document.body
    const walls=[...document.querySelectorAll(wallSelectors+',dialog,[role="dialog"],[aria-modal="true"],h2,h3,p')].filter(n=>{
      if(n===area || n.contains(area) || !visible(n) || n.closest('nav,footer') || n.querySelectorAll('p').length>6)return false
      const t=clean(n.textContent)
      if(t.length>1600)return false
      const marked=n.matches(wallSelectors)
      if(!marked && !wallText.test(t))return false
      if(!marked && !n.matches('dialog,[role=dialog],[aria-modal=true]') && !area.contains(n) && !n.closest('main'))return false
      return wallText.test(t) || (marked && (/(?:subscribe|subscriber|abonnez|register to read|unlock|sign in to)/i.test(t) || !!n.querySelector('iframe')))
    })
    const paragraphs=[...area.querySelectorAll('p')].filter(p=>!p.closest('aside,nav,footer,figcaption') && !walls.some(w=>w.contains(p)) && clean(p.textContent).length>40)
    return {area,walls,paragraphs,length:paragraphs.reduce((n,p)=>n+clean(p.textContent).length,0)}
  }
  function embeddedBody(){
    for(const node of document.querySelectorAll('script[type="application/ld+json"]')){
      try {
        const data=JSON.parse(node.textContent)
        for(const item of (Array.isArray(data)?data:data['@graph']||[data])){
          if(/Article|Reportage|BlogPosting/i.test(String(item['@type'])) && typeof item.articleBody==='string' && item.articleBody.length>=1200)return item.articleBody
        }
      } catch {}
    }
  }
  function reveal(info){
    if(!info)return false
    const {area,paragraphs,walls,length}=info
    const body=embeddedBody()
    const useBody=body && body.length>length*1.25
    if(!useBody && (length<1200 || paragraphs.length<5))return false
    for(const wall of walls){
      const box=wall.closest('dialog,[role="dialog"],[aria-modal="true"]') || wall
      if(box.contains(area)||paragraphs.some(p=>box.contains(p)))continue
      if(box.open && box.close)box.close()
      box.style.setProperty('display','none','important')
    }
    for(const n of document.querySelectorAll('.tp-backdrop,[class*="paywall-backdrop" i],#gateway-backdrop'))n.style.setProperty('display','none','important')
    for(const n of [document.documentElement,document.body]){
      n.style.setProperty('overflow-y','auto','important')
      if(getComputedStyle(n).position==='fixed')n.style.setProperty('position','static','important')
    }
    if(useBody){
      const reader=document.createElement('dialog')
      reader.style.cssText='max-width:42em;width:90vw;max-height:85vh;overflow:auto;border:none;border-radius:14px;padding:1.3em;box-sizing:border-box;background:Canvas;color:CanvasText;white-space:pre-line;font:19px/1.6 Georgia,serif'
      const close=document.createElement('button')
      close.textContent='Close article'
      close.onclick=()=>reader.close()
      reader.onclose=()=>reader.remove()
      const title=document.createElement('h2')
      title.textContent=document.querySelector('h1')?.textContent||document.title
      reader.append(close,title,document.createTextNode(body))
      document.body.append(reader)
      reader.showModal()
      return true
    }
    for(const p of paragraphs){
      for(let n=p;n && n!==document.body;n=n.parentElement){
        const s=getComputedStyle(n)
        if(s.display==='none')n.style.setProperty('display','block','important')
        if(s.visibility==='hidden')n.style.setProperty('visibility','visible','important')
        if(Number(s.opacity)<1)n.style.setProperty('opacity','1','important')
        if(s.filter!=='none')n.style.setProperty('filter','none','important')
        if(s.maxHeight!=='none'||s.overflowY==='hidden'||s.overflowY==='clip'){
          for(const [key,v] of [['max-height','none'],['height','auto'],['overflow','visible'],['mask-image','none']])n.style.setProperty(key,v,'important')
        }
        if(n===area)break
      }
    }
    return paragraphs.filter(visible).length>=5
  }
  let handled='',running=false
  async function read(manual=false){
    const start=location.href
    if(archived(location.hostname))return {message:'Already viewing the archive.'}
    if(running||(!manual && handled===start))return
    const info=story()
    if(!manual && !info?.walls.length)return
    running=true
    try {
      const settings=await browser.storage.local.get(['autoNews','automatic','email'])
      if(!manual && settings.autoNews===false)return
      if(location.href!==start)return
      handled=start
      if(reveal(info))return {message:'Article opened on this page.'}
      const doi=findDOI(document,start)
      if(doi && settings.email && (manual||settings.automatic)){
        const copy=await browser.runtime.sendMessage({op:'paper',doi,manual}).catch(()=>null)
        if(location.href!==start)return
        if(copy?.url && copy.url.split('#')[0]!==start.split('#')[0]){
          location.assign(copy.url)
          return {message:'Opening an open copy…'}
        }
      }
      const url=article(start)
      if(!url || browser.extension?.inIncognitoContext===true || !await browser.runtime.sendMessage({op:'regularPage'}))return {message:'Use manual Archive.ph lookup for this page.'}
      const u=new URL(url)
      if(u.port || /(?:^|\/)(?:account|login|signin|inbox|profile|private|dashboard|settings|checkout|reset|invite|auth|oauth)(?:\/|$)/i.test(u.pathname) || /@|%40|[a-f0-9]{32,}/i.test(u.pathname))return {message:'Use manual Archive.ph lookup for this page.'}
      u.search=''
      if(u.pathname==='/' || location.href!==start)return {message:'Use manual Archive.ph lookup for this page.'}
      location.assign('https://archive.ph/'+u.href)
      return {message:'Opening Archive.ph…'}
    } finally {running=false}
  }
  browser.runtime.onMessage.addListener(m=>{
    if(m.op==='readArticle')return read(true)
  })
  if(archived(location.hostname) || performance.getEntriesByType('navigation')[0]?.type==='back_forward')return
  let timer
  const schedule=()=>{
    if(timer || handled===location.href || document.visibilityState==='hidden')return
    timer=setTimeout(()=>{timer=null;read().catch(()=>{})},1200)
  }
  const observer=new MutationObserver(schedule)
  document.addEventListener('visibilitychange',schedule)
  observer.observe(document.documentElement,{childList:true,subtree:true})
  schedule()
  setTimeout(()=>observer.disconnect(),30000)
})()
