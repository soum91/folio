import gzip,json,re,shutil
from pathlib import Path
src=Path('Filters')
dst=Path('Safari/Web')
def read(name):
    return gzip.decompress((src/f'easylist_{name}.txt.gz').read_bytes()).decode().splitlines()
domains={r['condition']['urlFilter'][2:-1] for r in json.loads((src/'base.json').read_text())}
domains.update(m[1] for line in read('adservers') if (m:=re.fullmatch(r'\|\|([a-z0-9.-]+\.[a-z]{2,})\^',line)))
selectors=sorted({line[2:] for line in read('general_hide') if re.fullmatch(r'##[.#][a-zA-Z_][-a-zA-Z0-9_]*',line)})
assert len(domains)>40000 and len(selectors)>1000
rules=[dict(id=i,priority=1,action=dict(type='block'),condition=dict(urlFilter='||'+h+'^',excludedResourceTypes=['main_frame'])) for i,h in enumerate(sorted(domains),1)]
(dst/'ads.json').write_text(json.dumps(rules,separators=(',',':')))
css='\n'.join(','.join(selectors[i:i+100])+'{display:none!important}' for i in range(0,len(selectors),100))
(dst/'cosmetic.js').write_text('const folioCSS='+json.dumps(css)+'\n')
shutil.copyfile(src/'NOTICE.txt',dst/'NOTICE.txt')
print(len(domains),'network rules and',len(selectors),'cosmetic selectors')
