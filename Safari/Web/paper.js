function normalizeDOI(value){
  try {
    const s=decodeURIComponent(String(value||'').trim().replace(/^(?:doi:\s*|https?:\/\/(?:dx\.)?doi\.org\/)/i,''))
    if (s.length<=255 && /^10\.\d{4,9}\/[-._;()/:a-z0-9]+$/i.test(s) && !s.split('/').some(v=>v==='..'||v==='.')) return s
  } catch {}
}
function findDOI(doc,href){
  for(const name of ['citation_doi','dc.identifier','dc.identifier.doi','prism.doi','bepress_citation_doi']){
    const doi=normalizeDOI(doc.querySelector('meta[name="'+name+'" i]')?.content)
    if(doi) return doi
  }
  for(const link of [doc.querySelector('link[rel="canonical"]')?.href,href]){
    if(!link)continue
    try {
      const path=decodeURIComponent(new URL(link).pathname)
      const doi=normalizeDOI(path.match(/(?:^|\/)(10\.\d{4,9}\/.+)$/i)?.[1]?.replace(/\.pdf$/i,''))
      if(doi)return doi
    } catch {}
  }
}
function openCopy(data){
  for(const item of [data.best_oa_location,...(data.oa_locations||[])]){
    for(const raw of [item?.url_for_pdf,item?.url,item?.url_for_landing_page]){
      try {
        const u=new URL(raw)
        if(u.protocol==='https:' && !u.username && !u.password)return u.href
      } catch {}
    }
  }
}
if(typeof module!=='undefined')module.exports={normalizeDOI,findDOI,openCopy}
