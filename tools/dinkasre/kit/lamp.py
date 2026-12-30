from core import *;import groups
def region(u,rear):
    """Lampenteil nach UV-Feld (Dreiecksmitte)"""
    x,y=np.mod(u[:,0],1.0001),np.mod(u[:,1],1.0001);r=np.full(len(u),'K',object)
    if rear:
        r[(x<.30)&(y<.30)]='A';r[(x>.05)&(x<.30)&(y>.36)&(y<.77)&~((x<.068))]='B';r[(x>.16)&(x<.33)&(y>.30)&(y<.355)]='C';r[(y>.43)&(x<.066)]='D';r[(y>.77)&(x<.335)&~((x>.155)&(y<.885))]='D';r[(x>.155)&(x<.32)&(y>.735)&(y<.885)]='E';r[(x>.47)&(x<.815)&(y>.52)&(y<.72)]='F';r[(x>.32)&(x<.735)&(y>.72)&(y<.835)]='G';r[(x>.72)&(y>.745)&((x-.72)>(y-.745)*1.0)]='H';r[(x>.44)&(y>.83)&~((x>.72)&((x-.72)>(y-.745)*1.0))]='I';r[(x>.32)&(x<.44)&(y>.845)]='J';r[(x>.65)&(x<.72)&(y>.11)&(y<.16)]='L'
    else:
        r[(x<.30)&(y<.30)]='A';r[(x>.285)&(x<1)&(y<.53)]='R';r[(x>.31)&(x<.66)&(y>.08)&(y<.43)&((x-.4785)**2+(y-.25)**2<.034)]='S';r[(x>.61)&(x<.86)&(y>.09)&(y<.44)&(y+1.6*(x-.61)<.92)&((x-.4785)**2+(y-.25)**2>.034)&(y<.44)&(x<.86-(y-.10)*.62)]='T';r[(x>.28)&(x<.48)&(y>.51)&(y<.71)]='U';r[(x>.81)&(y>.26)&(y<.73)&(y>.55-(x-.81)*1.9)]='V';r[(x>.65)&(x<.72)&(y>.11)&(y<.20)]='L'
        r[(x>.93)&(x<.985)&(y>.68)&(y<.74)]='K';r[(x<.34)&(x>.29)&(y>.075)&(y<.12)]='K'
    return r
if __name__=='__main__':
    from show import *
    C=dict(A=(1,0,0),B=(0,1,0),C=(0,0,1),D=(1,1,0),E=(1,0,1),F=(0,1,1),G=(1,.4,0),H=(.5,0,1),I=(0,.4,0),J=(1,1,1),K=(.05,.05,.05),L=(.3,.15,0),R=(1,1,1),S=(.2,.2,1),T=(1,0,0),U=(0,1,0),V=(1,.5,0))
    scene([],ground=False);
    for o in list(bpy.data.objects):
        if o.type=='MESH' and o.data.materials and o.data.materials[0] and o.data.materials[0].name.startswith(('stock3','s3','3')):print('x',o.name)
    print({o.data.materials[0].name for o in bpy.data.objects if o.type=='MESH' and o.data.materials})
    tot={}
    for g in B.G:
        if g['s']!=2:continue
        v=g['v'];c=v['Position'][g['i']].mean(1);u=v['TexCoord0'][g['i']].mean(1)
        for rear in(0,1):
            m=(c[:,1]<0)==bool(rear);r=region(u,rear)
            for k in sorted(set(r[m])):
                q=m&(r==k);tot[rear,k]=tot.get((rear,k),0)+q.sum();P,F=compact(v['Position'],g['i'][q]);mt=bpy.data.materials.new('z');mt.use_nodes=True;b=mt.node_tree.nodes['Principled BSDF'];b.inputs['Base Color'].default_value=(0,0,0,1);b.inputs['Emission Color'].default_value=C[k]+(1,);b.inputs['Emission Strength'].default_value=.8;N=vnorm(P,F);addmesh(P+N*.0002,F,mt,None,0)
    print(tot)
    for g in B.G:pass
    for o in bpy.data.objects:
        if o.type=='MESH' and o.data.materials and o.data.materials[0].name=='s3':o.hide_render=True
    VIEW['tl']=((-1.75,-3.0,.75),(-.62,-1.85,.52),105);VIEW['tb']=((-.62,-3.6,.56),(-.62,-1.85,.52),130);VIEW['hd']=((-1.35,3.1,.70),(-.62,1.72,.38),95);VIEW['hf']=((-.62,3.6,.5),(-.62,1.72,.38),125)
    for q in('tl','tb','hd','hf'):shoot(f'view/L_{q}.png',q,s=6,threads=4)
