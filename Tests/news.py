"""Run with Python Playwright and a local Chromium browser."""
from playwright.sync_api import sync_playwright
import json
assert "news.js" in json.loads(open("Safari/Web/manifest.json").read())["content_scripts"][0]["js"]
import shutil
with sync_playwright() as p:
    browser=p.chromium.launch(executable_path=shutil.which('google-chrome') or shutil.which('chromium'),args=['--no-sandbox'])
    def test(name,content,expected,private=False,auto=True,path='story?utm_source=social'):
        page=browser.new_page()
        page.route('**/*',lambda route:route.fulfill(content_type='text/html',body=content))
        page.goto('https://news.example/'+path)
        page.evaluate('''([privateMode,auto])=>{
          window.browser={extension:{inIncognitoContext:privateMode},runtime:{sendMessage:async()=>!privateMode,onMessage:{addListener:f=>window.read=f}},storage:{local:{get:async()=>({autoNews:auto})}}}
          window.setTimeout=(f,ms)=>{if(ms===1200)window.scan=f}
        }''',[private,auto])
        for namejs in ['core','paper','news']:page.add_script_tag(path='Safari/Web/'+namejs+'.js')
        page.evaluate('window.scan?.()')
        page.wait_for_timeout(200)
        if expected=='archive':assert page.url=='https://archive.ph/https://news.example/story',page.url
        elif expected=='local':
            assert page.locator('.paywall').is_hidden()
            assert page.locator('article p').first.is_visible()
        elif expected=='reader':assert page.locator('dialog[open]').count()==1
        else:assert page.url=='https://news.example/'+path,page.url
        print(name,expected)
        page.close()
    intro='<article><h1>News headline</h1>'
    gate='<div class="paywall">Subscribe to continue reading</div></article>'
    test('partial',intro+gate,'archive')
    test('private',intro+gate,'stay',private=True)
    test('disabled',intro+gate,'stay',auto=False)
    test('token',intro+gate,'stay',path='story?token=sensitive')
    test('ordinary',intro+'<p>Subscribe to our newsletter</p></article>','stay')
    test('full',intro+'<div style="display:none">'+('<p>'+'word '*70+'</p>')*6+'</div>'+gate,'local')
    test('schema',intro+gate+'<script type="application/ld+json">{"@type":"NewsArticle","articleBody":"'+'body '*350+'"}</script>','reader')
    browser.close()
