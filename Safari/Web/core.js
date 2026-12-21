function web(raw) {
  try {
    const u = new URL(raw)
    if (/^https?:$/.test(u.protocol) && !u.username && !u.password) return u
  } catch {}
}
function article(raw) {
  const u = web(raw)
  if (!u || !u.hostname.includes('.') || /(?:\.local|\.internal|\.localhost|\.lan|\.home|\.arpa|\.\d+)\.?$/i.test(u.hostname)) return
  u.hash = ''
  for (const key of [...u.searchParams.keys()]) {
    if (/^(utm_.*|fbclid|gclid|mc_eid|msclkid|igshid)$/i.test(key)) u.searchParams.delete(key)
    else if (/token|password|signature|auth|secret|session|^key$|^code$/i.test(key)) return
  }
  return u.href
}
function snapshot(tabs) {
  return tabs.filter(t => t.incognito === false && web(t.url) && t.url.length <= 8192)
    .map(t => ({url:t.url,title:(t.title || t.url).slice(0,300)}))
}
if (typeof module !== 'undefined') module.exports = {article, web, snapshot}
