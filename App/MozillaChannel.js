(() => {
  if (location.origin !== 'https://accounts.firefox.com' || window.top !== window) return
  const channel = 'account_updates'
  window.addEventListener('WebChannelMessageToChrome', event => {
    let body = event.detail
    if (typeof body === 'string') {
      try { body = JSON.parse(body) } catch { return }
    }
    if (body?.id !== channel) return
    const m = body.message
    if (!m) return
    if (m.command === 'fxaccounts:oauth_login') {
      const { code, state } = m.data || {}
      if (typeof code === 'string' && code && typeof state === 'string' && state)
        window.webkit.messageHandlers.folioOAuth.postMessage({code, state})
      return
    }
    const messageId = Number(m.messageId)
    if (!Number.isSafeInteger(messageId)) return
    let data
    switch (m.command) {
      case 'fxaccounts:fxa_status':
        data = {capabilities:{choose_what_to_sync:false, engines:['tabs']}}
        break
      case 'fxaccounts:can_link_account': data = {ok:true}; break
      default: return
    }
    const detail = JSON.stringify({id:channel,message:{messageId,command:m.command,data}})
    window.dispatchEvent(new CustomEvent('WebChannelMessageToContent',{detail}))
  })
})()
