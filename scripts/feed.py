import datetime,hashlib,json,plistlib,sys,zipfile
from pathlib import Path

def publish(ipa,build):
    with zipfile.ZipFile(ipa) as z:
        root='Payload/Folio.app/'
        ext=root+'PlugIns/FolioSafari.appex/'
        app,extension=[plistlib.loads(z.read(p+'Info.plist')) for p in (root,ext)]
        version='1.0.'+build
        for p,meta,suffix in [(root,app,''),(ext,extension,'.extension')]:
            assert meta['CFBundleIdentifier']=='app.folio.safari'+suffix
            assert meta['CFBundleVersion']==build and meta['CFBundleShortVersionString']==version
            assert z.read(p+meta['CFBundleExecutable'])[:4] in (bytes.fromhex('cffaedfe'),bytes.fromhex('cafebabe'))
        assert app['FxAClient']=='5882386c6d801776'
        assert app['SharedGroup']==extension['SharedGroup']=='group.app.folio.safari'
        assert b'fxaccounts:oauth_login' in z.read(root+'MozillaChannel.js')
        assert extension['NSExtension']['NSExtensionPointIdentifier']=='com.apple.Safari.web-extension'
        assert json.loads(z.read(ext+'manifest.json'))['version']==version
        assert len(json.loads(z.read(ext+'ads.json')))>40000
        for f in ['popup.js','popup.html','reader.js','news.js','background.js','paper.js','page.js','cosmetic.js','core.js']:
            assert z.read(ext+f)
        assert z.testzip() is None
    path=Path('source.json')
    feed=json.loads(path.read_text())
    feed["description"]="Automatic news reader with Archive.ph fallback, EasyList and Unpaywall for Safari. Sign in through Folio to send and receive Firefox tabs. Safari Sync needs a shared App Group. Mozilla does not support this independent client."
    history=feed['apps'][0]['versions'] if feed['apps'] else []
    if history and int(history[0]['buildVersion'])>=int(build): raise ValueError('Duplicate or older build')
    url=feed['website']+'/releases/download/build-'+build+'/'+ipa.name
    notes=Path('RELEASE.md').read_text().strip()
    item=dict(version=version,buildVersion=build,date=datetime.datetime.now(datetime.timezone.utc).date().isoformat(),
        localizedDescription=notes,downloadURL=url,size=ipa.stat().st_size,minOSVersion=app['MinimumOSVersion'],
        sha256=hashlib.sha256(ipa.read_bytes()).hexdigest())
    feed['apps']=[dict(name='Folio',bundleIdentifier=app['CFBundleIdentifier'],developerName='soum91',subtitle=feed['subtitle'],
        localizedDescription=feed['description'],iconURL=feed['iconURL'],tintColor=feed['tintColor'],category='utilities',
        versions=[item]+history,version=version,versionDate=item['date'],downloadURL=url,size=item['size'],versionDescription=notes)]
    feed['featuredApps']=[app['CFBundleIdentifier']]
    path.write_text(json.dumps(feed,indent=2,ensure_ascii=False)+'\n')
if __name__=='__main__': publish(Path(sys.argv[1]),sys.argv[2])
