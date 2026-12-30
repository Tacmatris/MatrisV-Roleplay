import sys,pickle;sys.path.insert(0,sys.argv[1]);from yftlib import *
r=load(sys.argv[2]).getroot();S=shaders(r)
G=[]
for g in r.findall('./Drawable/DrawableModels'+(sys.argv[4] if len(sys.argv)>4 else 'High')+'/Item/Geometries/Item'):
    o,i=geo(g);b=g.findtext('BoneIDs')
    G.append(dict(v=o,i=i,s=int(g.find('ShaderIndex').get('value')),bones=[int(x) for x in b.replace(',',' ').split()] if b else None))
for s in S:s.pop('el')
pickle.dump((G,S,[b.findtext('Name') for b in r.findall('./Drawable/Skeleton/Bones/Item')],[[float(b.find('Translation').get(k)) for k in 'xyz'] for b in r.findall('./Drawable/Skeleton/Bones/Item')],[int(b.find('ParentIndex').get('value')) for b in r.findall('./Drawable/Skeleton/Bones/Item')]),open(sys.argv[3],'wb'))
