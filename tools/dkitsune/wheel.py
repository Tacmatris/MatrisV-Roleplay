import sys,pickle;sys.path.insert(0,sys.argv[1]);from yftlib import *
r=load(sys.argv[2]).getroot();S=shaders(r)
out=[]
for ci,c in enumerate(r.find('Physics/LOD1/Children')):
    d=c.find('Drawable')
    info=[x.tag+':'+str(x.get('value') or '') for x in c if x.tag!='Drawable']
    n=0
    if d is not None:
        for lod in d:
            if lod.tag=='DrawableModels'+(sys.argv[4] if len(sys.argv)>4 else 'High'):
                for g in lod.findall('Item/Geometries/Item'):
                    o,i=geo(g);s=int(g.find('ShaderIndex').get('value'));p=o['Position']
                    print(ci,lod.tag,'s',s,S[s]['tex'].get('DiffuseSampler'),len(p),len(i),p.min(0).round(2),p.max(0).round(2));out.append(dict(v=o,i=i,s=s,ci=ci,bones=None))
    print(ci,info[:4])
pickle.dump(out,open(sys.argv[3],'wb'))
