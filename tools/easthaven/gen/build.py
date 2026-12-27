"""Hauptprogramm: erzeugt alle CodeWalker-XMLs und Skriptdaten.  python3 build.py <texdir> <xmldir> <Shaders.xml>"""
import sys, os, json, math, time, shutil
import numpy as np
import core, world, props, buildings, plans, mlo, city, metro, airport, vanilla
from core import *
from world import World, ORIGIN, G0, SW
def main(tex, out, shaders):
    t0 = time.time(); core.TEX.update(json.load(open(tex + '/info.json'))); core.load_shaders(shaders); shutil.rmtree(out, ignore_errors=True); os.makedirs(out)
    W = World(); W.rnd = buildings.R('easthaven-world'); W.dock = (-860., -750., -704., -140.); W.err = []
    L = buildings.build_library(); PL = {}; CP = {}
    for fn in plans.ALL: p = fn(); PL[p.name] = p; CP[p.name] = c = mlo.compile_plan(p); W.err += mlo.check(p, c); airport.annex(p, c['ext'])
    S = metro.stations(); H = [h for s in S for h in s['holes']]; G = city.build(W, L, PL, S); airport.small_props(W); metro.build(W, G); airport.build(W, G, H)
    # die Kueste beginnt 12 m ausserhalb der Ringstrasse
    x0, y0, x1, y1 = -704., -770., 740., 770.; core_ = (city.ax(0) - 12, city.sy(0) - 10, city.ax(8) + 8, city.sy(15) + 10)
    m = G.setdefault('rim', Mesh()); world.paint(m, None, [(x0, y0, core_[2], core_[1], 'grass'), (x0, core_[3], core_[2], y1, 'grass'), (x0, core_[1], core_[0], city.sy(3) - 7, 'grass'), (x0, city.sy(3) + 7, core_[0], core_[3], 'grass')], G0)
    city.shore(W, G, (x0, y0, x1, y1)); city.docks(W, G, x0, None)
    # ---- Archetypen
    furn = vanilla.yards(W, G0, 3., W.dock); TL = vanilla.apply(W); used = {e['n'] for e in W.ents} | {e[0] for c in CP.values() for e in c['entities']} | set(vanilla.SLOT)
    for n in props.P:
        if 'eh_p_' + n in used: W.add_arch('eh_p_' + n, props.make(n), 'prop', props.P[n][1])
    for n, v in L.items():
        if n in used: W.add_arch(n, v['mesh'], 'pub' if v['kind'] in ('tower', 'air') else 'bld', 260 if v['kind'] == 'tower' else 200, False); W.add_arch(n + '_lod', v['lod'], 'lod', 3000 if v['kind'] in ('tower', 'air') else 1600, False)
    for k, g in G.items():
        if not g.p: continue
        lo, hi = g.bounds(); c = np.array([(lo[0] + hi[0]) / 2, (lo[1] + hi[1]) / 2, G0]); q = Mesh(); q.p = {mt: [(P - c, N, U, C) for P, N, U, C in Ls] for mt, Ls in g.p.items()}; n = 'eh_gr_' + '_'.join(str(int(v)) if not isinstance(v, str) else v for v in (k if isinstance(k, tuple) else (k,))).replace('-', 'm'); W.add_arch(n, q, 'ground', 2500, False); W.ent(n, c, 0, 'ground'); W.solid(g.c)
    for n, p in PL.items():
        c = CP[n]
        for k, sh in c['shells'].items(): W.add_arch(f'eh_{n}_{k}', sh, 'int', 100, False, dry=True)
        W.add_arch(f'eh_x_{n}', c['ext'], 'pub', 260, False); W.add_arch(f'eh_x_{n}_lod', c['lod'], 'lod', 1800, False)
    for k, (a, b, c) in mlo.LEAF.items(): W.add_arch(k, mlo.leaf_mesh(a, b, c), 'int', 60, True, dry=True)
    for nm, x, y, z in W.mlos: W.ent(f'eh_x_{nm}', (x, y, z), 0., 'bld', pair=f'eh_x_{nm}_lod'); W.solid(CP[nm]['ext'], (x, y, z))
    # ---- Pruefungen
    for e in W.ents:
        if e['n'].startswith('eh_') and e['n'] not in W.arch: W.err.append('Archetyp fehlt: ' + e['n'])
    miss = {'eh_' + mt for a in W.arch.values() for mt in a.mesh.p if 'eh_' + mt not in core.TEX}; W.err += ['Textur fehlt: ' + t for t in sorted(miss)]
    # ---- Schreiben
    w = lambda n, t: open(f'{out}/{n}.xml', 'w').write(t); [w(n + '.ydr', drawable_xml(n, a.mesh, 9998, a.embed, a.dry)) for n, a in W.arch.items()]
    txd = {}
    for a in W.arch.values():
        for mt in a.mesh.p:
            t = 'eh_' + mt; txd.setdefault(a.txd, set()).add(t); fn = shader_of(mt)
            if 'normal' in fn: txd[a.txd].add(t + '_n' if t + '_n' in core.TEX else 'eh_flat_n')
            if 'spec' in fn and t + '_s' in core.TEX: txd[a.txd].add(t + '_s')
    for n, T in txd.items():
        o = ['<?xml version="1.0" encoding="UTF-8"?><TextureDictionary>']
        for t in sorted(T): W_, H_, mp, fmt = core.TEX[t]; o.append(f'<Item><Name>{t}</Name><Unk32 value="128" /><Usage>{"NORMAL" if t.endswith("_n") else "SPECULAR" if t.endswith("_s") else "DEFAULT"}</Usage><UsageFlags>NOT_HALF, UNK24</UsageFlags><ExtraFlags value="0" /><Width value="{W_}" /><Height value="{H_}" /><MipLevels value="{mp}" /><Format>{fmt if fmt.startswith("D3D") else "D3DFMT_" + fmt}</Format><FileName>{t}.dds</FileName></Item>')
        w(n + '.ytd', ''.join(o) + '</TextureDictionary>')
    base = [a for a in W.arch.values() if a.txd != 'eh_int']; inn = [a for a in W.arch.values() if a.txd == 'eh_int']; w('eh_world.ytyp', ytyp_xml('eh_world', base)); w('eh_interiors.ytyp', ytyp_xml('eh_interiors', inn, [mlo.mlo_xml(PL[n], CP[n]) for n in PL]))
    for n in PL: w(f'eh_{n}.ybn', '<BoundsFile>' + bounds_xml([p for s in CP[n]['shells'].values() for p in s.c]) + '</BoundsFile>')
    CH = {}
    for P_, cm, r, fl in W.col: c = P_.mean(0); CH.setdefault((int((c[0] + 1000) // 240), int((c[1] + 1000) // 200)), []).append((P_ + ORIGIN, cm, 0, fl))
    for (i, j), c in CH.items(): w(f'eh_col_{i:02d}_{j:02d}.ybn', '<BoundsFile>' + bounds_xml(c) + '</BoundsFile>')
    maps = []
    def ext_of(E, ld):
        A = np.array([e['p'] for e in E]) + ORIGIN; r = np.array([(np.linalg.norm(np.maximum(abs(W.arch[e['n']].lo), abs(W.arch[e['n']].hi))) if e['n'] in W.arch else 12.) for e in E])[:, None]; d = np.array([ld(e) for e in E])[:, None]; return (A - r).min(0), (A + r).max(0), (A - r - d).min(0), (A + r + d).max(0)
    lodd = lambda e: e['lod'] or (W.arch[e['n']].lod if e['n'] in W.arch else 400.)      # 400 = Streaming-Reserve fuer GTA-Props
    def ymap(n, E, ents, ld=lodd, **k): lo, hi, sl, sh = ext_of(E, ld); w(n + '.ymap', ymap_xml(n, ents, lo, hi, sl, sh, **k)); maps.append(n)
    reg = lambda e, s=(240, 200): f'{int((e["p"][0] + 1000) // s[0]):02d}_{int((e["p"][1] + 1000) // s[1]):02d}'
    B = {}; [B.setdefault((e['layer'], reg(e) if e['layer'] != 'ground' else 'all'), []).append(e) for e in W.ents]; carg = {}
    for c in W.cargens: carg.setdefault(reg(dict(p=c[0])), []).append((np.array(c[0]) + ORIGIN, c[1], c[2]))
    for (ly, rg), E in sorted(B.items()):
        n = f'eh_{ly}_{rg}'
        if ly == 'bld':
            ymap(n + '_lod', E, [ent_xml(e['pair'], e['p'] + ORIGIN, e['y'], W.arch[e['pair']].lod, level='LODTYPES_DEPTH_LOD', nchild=1, childlod=W.arch[e['n']].lod) for e in E], lambda e: W.arch[e['pair']].lod, flags=2, content=2)
            ymap(n, E, [ent_xml(e['n'], e['p'] + ORIGIN, e['y'], W.arch[e['n']].lod, parent=i, level='LODTYPES_DEPTH_HD') for i, e in enumerate(E)], parent=n + '_lod')
        else: ymap(n, E, [ent_xml(e['n'], e['p'] + ORIGIN, e['y'], vanilla.LOD if vanilla.is_v(e['n']) else lodd(e), scale=e['scale']) for e in E], cargens=carg.pop(rg, ()) if ly == 'prop' else (), tcm=[(a, np.array(b) + ORIGIN, np.array(c) + ORIGIN, *q) for a, b, c, *q in W.tcm] if ly == 'ground' else ())
    assert not carg, carg.keys(); mil = []
    for nm, x, y, z in W.mlos:
        p = np.array([x, y, z]) + ORIGIN; n = f'eh_milo_{nm[4:]}'; P = PL[nm]; lo = p + (P.fp[0], P.fp[1], -1); hi = p + (P.fp[2], P.fp[3], 9); w(n + '.ymap', ymap_xml(n, [ent_xml('eh_' + nm, p, 0., 150., mlo=sum(q['to'] == 0 for q in CP[nm]['portals']))], lo, hi, lo - 200, hi + 200, content=9)); mil.append((n, nm))
    man = '<?xml version="1.0" encoding="UTF-8"?><CPackFileMetaData><MapDataGroups itemType="CMapDataGroup" /><HDTxdBindingArray itemType="CHDTxdAssetBinding" /><imapDependencies itemType="CImapDependency" /><imapDependencies_2 itemType="CImapDependencies">' + ''.join(f'<Item><imapName>{n}</imapName><manifestFlags>{"INTERIOR_DATA" if mi else ""}</manifestFlags><itypDepArray>{"".join(f"<Item>{q}</Item>" for q in d)}</itypDepArray></Item>' for n, mi, d in [(n, 0, ['eh_world']) for n in maps] + [(n, 1, ['eh_interiors', 'eh_world']) for n, _ in mil]) + '</imapDependencies_2><itypDependencies_2 itemType="CItypDependencies"><Item><itypName>eh_interiors</itypName><manifestFlags>INTERIOR_DATA</manifestFlags><itypDepArray><Item>eh_world</Item></itypDepArray></Item></itypDependencies_2><Interiors itemType="CInteriorBoundsFiles">' + ''.join(f'<Item><Name>eh_{nm}</Name><Bounds><Item>eh_{nm}</Item></Bounds></Item>' for _, nm in mil) + '</Interiors></CPackFileMetaData>'
    w('_manifest.ymf', man)
    doors = []
    for nm, x, y, z in W.mlos:
        o = np.array([x, y, z]) + ORIGIN
        for d in CP[nm]['doors']: doors.append(dict(id=d['id'], x=d['x'] + o[0], y=d['y'] + o[1], z=d['z'] + o[2], auto=d['auto'], job=d['job'], leaves=[dict(m=l['m'], x=l['x'] + o[0], y=l['y'] + o[1], z=l['z'] + o[2], h=l['h'], dx=l['dx'], dy=l['dy']) for l in d['leaves']]))
    A = lambda n: next(((x, y, z) for q, x, y, z in W.mlos if q == n)); PLC = []
    for k, n, lab, dx, dy, h in (('hq', 'int_pdhq', 'Police Headquarters', 0, -7, 0), ('precinct', 'int_pd12', '12th Precinct', 0, -7, 0), ('hospital', 'int_hosp1', 'Easthaven General Hospital', 0, -8, 0), ('brigid', 'int_hosp2', 'St. Brigid Medical Center', 0, -8, 0), ('court', 'int_court', 'Supreme Court / Department of Justice', 0, -14, 0), ('airport', 'int_term', 'Easthaven International Airport', -3, 0, -90)): x, y, z = A(n); PLC.append((k, lab, x + dx, y + dy, G0 + SW, h))
    for s in S: q = rotz([(metro.ST1 + 5, 0, 0)], s['a'])[0] + (*s['c'], 0); PLC.append(('metro_' + s['id'], 'Metro: ' + s['name'], q[0], q[1], G0 + SW, math.degrees(s['a']) + 90))
    PLC += [('docks', 'Containerhafen', -834., city.sy(3), 3., 90.), ('runway', 'Landebahn 36', airport.RWX, -700., G0, 0.), ('park', 'Linden Park', -200., 62., G0 + SW, 0.)]
    W.data['places'] = [dict(id=k, label=l, x=x + ORIGIN[0], y=y + ORIGIN[1], z=z, h=h) for k, l, x, y, z, h in PLC]
    for nm, x, y, z in W.mlos: furn += [dict(s, p=s['p'] + (x, y, z)) for s in CP[nm]['furn']]
    W.data['furn'] = [[s['m'], s['f'] or False, *[round(float(v), 3) for v in s['p'] + ORIGIN], round(s['h'], 1), *s['s'], s['i']] for s in furn]; W.data['lights'] = [[round(float(t['x'] + ORIGIN[0]), 2), round(float(t['y'] + ORIGIN[1]), 2), round(float(t['z']), 2), bool(t['ew'])] for t in TL]
    W.data['vanilla'] = sorted({e['n'] for e in W.ents if vanilla.is_v(e['n'])} | {e[0] for c in CP.values() for e in c['entities'] if vanilla.is_v(e[0])} | {s['m'] for s in furn})
    W.data.update(origin=ORIGIN.tolist(), doors=doors, mlos=[(n, *(np.array([x, y, z]) + ORIGIN).tolist()) for n, x, y, z in W.mlos], maps=len(maps))
    F = lambda o: float(o) if isinstance(o, np.floating) else int(o) if isinstance(o, np.integer) else str(o)
    json.dump(W.data, open(out + '/../data.json', 'w'), default=F); json.dump([dict(n=e.get('o', (e['n'],))[0], v=e['n'], p=(np.array(e['o'][1] if 'o' in e else e['p']) + ORIGIN).tolist(), y=e['o'][2] if 'o' in e else e['y'], l=e['layer'], s=e['scale'], pair=e['pair'], vp=(e['p'] + ORIGIN).tolist(), vy=e['y']) for e in W.ents], open(out + '/../ents.json', 'w'), default=F)
    json.dump({n: dict(e=c['own'], v=c['entities'], o=[(x, y, z) for q, x, y, z in W.mlos if q == n][0], rooms=[(r.id, r.x0, r.y0, r.x1, r.y1, r.z, r.h, r.warm) for r in PL[n].rooms.values()]) for n, c in CP.items()}, open(out + '/../mlos.json', 'w'), default=F)
    print(f'{len(W.arch)} Archetypen, {len(W.ents)} Entities, {len(W.col)} Kollisionsflaechen, {len(maps) + len(mil)} YMAPs, {len(CH)} YBN-Regionen, {len(W.cargens)} Parkplaetze, {len(doors)} Tueren, {time.time() - t0:.0f}s')
    for e in W.err: print('  !!', e)
    return len(W.err)
if __name__ == '__main__': sys.exit(main(*sys.argv[1:4]) > 0)
