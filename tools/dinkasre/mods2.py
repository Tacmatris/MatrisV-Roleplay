"""Tuningteile -> yft-XML.  mods2.py k n   (Teilmenge k von n)"""
from gb import *
import parts,pickle,json,traceback
B0=pickle.load(open(ROOT+'/out/base.pkl','rb'));T=open(ROOT+'/../scripts/mod_template.xml').read();Q=dict(steeringwheel=(-.1599582,0,0,.9871279))
def rotm(q):
    x,y,z,w=q;return A((1-2*(y*y+z*z),2*(x*y-z*w),2*(x*z+y*w)),(2*(x*y+z*w),1-2*(x*x+z*z),2*(y*z-x*w)),(2*(x*z-y*w),2*(y*z+x*w),1-2*(x*x+y*y)))
def write(n,G,SH):
    used=sorted({g.sh for g in G});mp={s:i for i,s in enumerate(used)}
    for g in G:g.sh=mp[g.sh]
    sh=''.join(e if isinstance(e,str) else ET.tostring(e,encoding='unicode') for e in(SH[s][1] for s in used));full=ntri(G);r0=1 if full<=48000 else 30000/full;L=[[g if r0==1 else renorm(best(g,r0*.8,.0007,0),42,7 if SH[used[g.sh]][0]=='paint' and '_ho_' in n else 0) for g in G]]
    for g in L[0]:assert len(g.v['Position'])<65000,(n,len(g.i),len(g.v['Position']))
    for r,e,c,w in((.42,.002,.02,'uv'),(.16,.006,.06,'uv')):L.append([x for x in(best(g,r*r0,e,c,'TexCoord1' if 'TexCoord1' in g.lay and 'Tangent' not in g.lay else 'TexCoord0',r<.2) for g in G) if x is not None] or L[-1])
    big=lambda g:SH[used[g.sh]][0] in('paint','paint2','carbon','gloss') or 'TexCoord1' in g.lay and 'Tangent' not in g.lay
    if not '_tl_' in n:L[1:]=[[renorm(g,a,2) if big(g) else g for g in X] for a,X in zip((42,48),L[1:])]
    P=np.concatenate([g.v['Position'] for g in G]);lo,h=P.min(0),P.max(0);cc=(lo+h)/2;ra=np.linalg.norm(P-cc,axis=1).max()
    t=T.replace('@SHADERS@',sh).replace('@NAME@',n).replace('@MODELS@',''.join(models(TAGS[i],m,1) for i,m in enumerate(L)));vec=lambda tag,v:f'<{tag} x="{v[0]:.7g}" y="{v[1]:.7g}" z="{v[2]:.7g}" />'
    t=re.sub(r'<BoundingSphereCenter [^>]*>',vec('BoundingSphereCenter',cc),t);t=re.sub(r'<BoundingSphereRadius [^>]*>',f'<BoundingSphereRadius value="{ra:.7g}" />',t);a=t.index('<BoundingBoxMin');b=t.index('<LodDistHigh');t=t[:a]+vec('BoundingBoxMin',lo)+vec('BoundingBoxMax',h)+t[b:]
    open(f'{ROOT}/out/xml/{n}.yft.xml','w').write(t);return dict(name=n,full=full,lod=[ntri(x) for x in L],pts=sum(len(g.v['Position']) for g in L[0]),lo=lo.round(3).tolist(),hi=h.round(3).tolist(),mats=[SH[s][0] for s in used])
def empty(): # "ohne Teil": ein winziges, unsichtbares Dreieck
    M=Mesh();M.add('black',A((0,0,.3),(.0002,0,.3),(0,.0002,.3)),A((0,1,2)).astype(int));return M
if __name__=='__main__':
    k,n=map(int,sys.argv[1:3]);names=[x for x in parts.PARTS if x[0]!='_'];R=[]
    jobs=[('p',x) for x in names]+[('tl',c) for c in('white','cyan','yellow','pink','purple','blue')];only=sys.argv[3:]
    for kind,x in jobs[k::n]:
        if only and x not in only:continue
        try:
            if kind=='tl':
                SH=[(a,b) for a,b in B0['SH']];G=[]
                for g in B0['TL']:
                    g=copy.copy(g);g.v={a:b.copy() for a,b in g.v.items()};g.v['BlendIndices'][:]=0
                    if SH[g.sh][0]=='light_sre_tl_red':
                        SH.append(('tl_'+x,SH[g.sh][1].replace('sre_tl_red','sre_tl_'+x)));g.sh=len(SH)-1
                    G.append(g)
                R.append(write(f'{MODEL}_tl_{x}',G,SH)|dict(part='tl_'+x));continue
            p=parts.PARTS[x];M=parts.build(x);M.p=[q for q in M.p if len(q['F'])];leer=not M.p;M=empty() if leer else M;b=p['bone'];tg=[(b,M,'')]
            if p.get('split'):
                a=Mesh();c=Mesh()
                for q in M.p:
                    cx=q['P'][q['F']].mean(1)[:,0];uv=q['uv']
                    for o,m in((a,cx<0),(c,cx>=0)):
                        if m.any():
                            U=uv if uv is None or len(uv)==len(q['P']) else uv.reshape(-1,3,2)[m].reshape(-1,2);o.add(q['mat'],q['P'],q['F'][m],U,q['ang'])
                tg=[(b,a,''),(p['split'],c,'_r')]
            for bone,m,s in tg:
                SH=[];rot=rotm(Q[bone]) if bone in Q else None;G=mesh_geos(m,SH,0,B.bone(bone),rot);R.append(write(f'{MODEL}_{x}{s}',G,SH)|dict(part=x,bone=bone,leer=leer))
        except Exception as e:print('FEHLER',x,repr(e));traceback.print_exc()
    json.dump(R,open(f'{ROOT}/out/mods_{k}.json','w'))
