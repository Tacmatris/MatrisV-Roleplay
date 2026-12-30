import xml.etree.ElementTree as ET, numpy as np
def load(p): return ET.parse(p)
def shaders(root):
    out=[]
    for it in root.findall('.//Drawable/ShaderGroup/Shaders')[0].findall('Item'):
        tex={}
        par={}
        for q in it.find('Parameters'):
            if q.get('type')=='Texture':
                n=q.find('Name'); tex[q.get('name')]=n.text if n is not None else None
            else: par[q.get('name')]=(q.get('x'),q.get('y'),q.get('z'),q.get('w'))
        out.append(dict(name=it.findtext('Name'),file=it.findtext('FileName'),bucket=it.find('RenderBucket').get('value'),tex=tex,par=par,el=it))
    return out
def geo(g):
    vb=g.find('VertexBuffer');lay=[c.tag for c in vb.find('Layout')]
    d=vb.find('Data'); d=d if d is not None and d.text else vb.find('Data2')
    n={'Position':3,'Normal':3,'Tangent':4,'BlendWeights':4,'BlendIndices':4,'Colour0':4,'Colour1':4}
    a=np.array(d.text.split(),dtype=np.float64)
    w=[n.get(l,2) for l in lay]; a=a.reshape(-1,sum(w)); o={};i=0
    for l,k in zip(lay,w): o[l]=a[:,i:i+k];i+=k
    idx=np.array(g.find('IndexBuffer/Data').text.split(),dtype=np.int64).reshape(-1,3)
    return o,idx
