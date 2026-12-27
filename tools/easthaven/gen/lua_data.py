"""data.json -> shared/data.lua"""
import json, sys
def lua(o):
    if o is None: return 'nil'
    if isinstance(o, bool): return 'true' if o else 'false'
    if isinstance(o, (int, float)): v = ('%.3f' % o).rstrip('0').rstrip('.'); return (v if '.' in v else v + '.0') if isinstance(o, float) else str(o)
    if isinstance(o, str): return "'" + o.replace("\\", "\\\\").replace("'", "\\'") + "'"
    if isinstance(o, (list, tuple)): return '{' + ', '.join(map(lua, o)) + '}'
    return '{ ' + ', '.join(f'{k} = {lua(v)}' for k, v in o.items() if v is not None) + ' }'
D = json.load(open(sys.argv[1])); L = ['-- automatisch erzeugt (tools/easthaven/gen/lua_data.py) - nicht von Hand ändern', 'EH = {}', 'EH.origin = ' + lua([float(v) for v in D['origin']]), 'EH.metro = ' + lua(D['metro']), 'EH.places = {'] + ['    ' + lua({k: (float(v) if isinstance(v, (int, float)) else v) for k, v in p.items()}) + ',' for p in D['places']] + ['}', 'EH.doors = {']
for d in D['doors']: d['cell'] = True if '_cell_' in d['leaves'][0]['m'] else None; L.append('    ' + lua(d) + ',')
open(sys.argv[2], 'w').write('\n'.join(L + ['}', '']))
