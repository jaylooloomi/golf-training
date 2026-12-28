"""Bundle the six sample recordings, predictions and UI into a portable HTML."""
import base64
from pathlib import Path
import sys
import json

folder = Path(__file__).resolve().parent
text = (folder/'index.html').read_text()
app = (folder/'strings.js').read_text()+'\n'+(folder/'app.js').read_text()
cases = (folder/'data.js').read_text()
sounds = {k: 'data:audio/mpeg;base64,'+base64.b64encode((folder/'audio'/(k+'.mp3')).read_bytes()).decode('ascii')
          for k in 'ABCDEF'}
cases += 'window.SOUNDS='+json.dumps(sounds)+';'
for path in folder.glob('*.mp4'):
    body = base64.b64encode(path.read_bytes()).decode('ascii')
    cases = cases.replace(f'"{path.name}"', f'"data:video/mp4;base64,{body}"')
text = text.replace('<link rel="stylesheet" href="style.css">',
                    '<style>'+ (folder/'style.css').read_text()+'</style>')
for script in ('data.js', 'strings.js', 'app.js'):
    text = text.replace(f'<script defer src="{script}"></script>', '')
text = text.replace('</body>', f'<script>{cases}</script><script>{app}</script></body>')
Path(sys.argv[1]).write_text(text)
