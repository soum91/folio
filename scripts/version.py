import sys,json
from pathlib import Path
p=Path('Safari/Web/manifest.json')
data=json.loads(p.read_text())
assert sys.argv[1].isdigit()
data['version']='1.0.'+sys.argv[1]
p.write_text(json.dumps(data,indent=2)+'\n')
