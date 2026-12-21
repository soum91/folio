from pathlib import Path
import json,os,sys,tempfile,zipfile,plistlib,shutil
base=Path.cwd()
sys.path.insert(0,str(base/'scripts'))
from feed import publish
with tempfile.TemporaryDirectory() as tmp:
    os.chdir(tmp)
    for name in ['source.json','RELEASE.md']: shutil.copy(base/name,name)
    Path('source.json').write_text(json.dumps(dict(json.loads(Path('source.json').read_text()),apps=[])))
    file=Path('fixture.zip')
    for i in ['1','2']:
        with zipfile.ZipFile(file,'w') as z:
            app='Payload/Folio.app/'
            ext=app+'PlugIns/FolioSafari.appex/'
            for prefix,suffix in [(app,''),(ext,'.extension')]:
                info=dict(FxAClient='5882386c6d801776',SharedGroup='group.app.folio.safari',CFBundleIdentifier='app.folio.safari'+suffix,CFBundleExecutable='Test',CFBundleVersion=i,CFBundleShortVersionString='1.0.'+i,MinimumOSVersion='16.1',NSExtension=dict(NSExtensionPointIdentifier='com.apple.Safari.web-extension'))
                z.writestr(prefix+'Info.plist',plistlib.dumps(info))
                z.writestr(prefix+'Test',bytes.fromhex('cffaedfe'))
            z.write(base/'App/MozillaChannel.js',app+'MozillaChannel.js')
            for p in (base/'Safari/Web').iterdir():
                if p.name=='manifest.json':z.writestr(ext+p.name,json.dumps(dict(json.loads(p.read_text()),version='1.0.'+i)))
                elif p.is_file():z.write(p,ext+p.name)
        publish(file,i)
    versions=json.loads(Path('source.json').read_text())['apps'][0]['versions']
    assert [v['buildVersion'] for v in versions]==['2','1']
    assert versions[0]['size']==file.stat().st_size
    try:publish(file,'2')
    except ValueError:pass
    else:raise AssertionError('duplicate allowed')
    print('Feed fixtures passed')
