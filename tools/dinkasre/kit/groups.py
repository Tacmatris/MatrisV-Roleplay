"""Serienteile, die eigene Knochen bekommen (damit Tuningteile sie ausblenden koennen)"""
from core import *
from scipy.sparse import coo_matrix
from scipy.sparse.csgraph import connected_components as cc
# Knochen: (Elternknochen, [(Shader, Teile|None=alle, Zusatzbedingung lo,hi)])
R=lambda a,b:list(range(a,b+1))
GROUPS={
 'misc_b':('boot',[(14,None),(7,[34,39,45])]),                     # Heckspoiler
 'misc_c':('bodyshell',[(2,'rear'),(3,'rear'),(1,[6,7,15,16])]),    # Rueckleuchten
 'misc_d':('bodyshell',[(7,[107])]),                                # Antenne
 'misc_e':('chassis',[(7,[37,127])]),                               # Endrohre
 'misc_f':('bumper_f',[(7,[35,49,54,141]+R(55,67)[2:3]+[64,65,84,85,89]+[92,93,94,102,103,115,116,119,120,121]),(12,[3,9])]), # Grill
 'misc_g':('bumper_r',[(7,[6,15,157,21,42,136,66]),(1,[12]),(2,[12])]),# Heckdiffusor
 'misc_h':('door_dside_f',[(7,[0])]),'misc_i':('door_pside_f',[(7,[160])]), # Spiegel
 'misc_j':('chassis',[(4,[75,306,69,289,112,328,59,60,61])]),       # Vordersitze
 'misc_k':('chassis',[(4,[242])]),                                  # Schaltknauf
 'misc_l':('chassis',[(7,[3,4,7,8,9,10,159,161,162,164,165,166])]), # Kotfluegelblenden
 'misc_m':('boot',[(12,[11,15]),(7,[44,48,50,55,58,63,105]+R(129,131)+[133,134,135,140,142])]), # Embleme hinten
 'misc_n':('bumper_f',[(12,[10]),(7,[104])]),                       # Emblem vorn
 'misc_o':('bumper_f',[(7,[5,155]),(13,None)]),                     # Nebelleuchtenblenden
}
def labels(sh):
    n=0;P=[];F=[];K=[]
    for k,g in enumerate(B.G):
        if g['s']!=sh:continue
        P.append(g['v']['Position']);F.append(g['i']+n);K.append(k);n+=len(P[-1])
    P=np.concatenate(P);F2=np.concatenate(F);u,inv=np.unique(np.round(P,3),axis=0,return_inverse=True);t=inv.ravel()[F2]
    k,l=cc(coo_matrix((np.ones(len(t)*2),(np.r_[t[:,0],t[:,1]],np.r_[t[:,1],t[:,2]])),shape=(len(u),)*2),directed=False);l=l[t[:,0]];o={};i=0
    for kk,f in zip(K,F):o[kk]=(l[i:i+len(f)],f);i+=len(f)
    c=np.array([P[F2[l==j].ravel()].mean(0) if (l==j).any() else (0,0,0) for j in range(k)]);return o,c
_L={}
def tags():
    """je Geometrie: Knochenname pro Dreieck ('' = unveraendert)"""
    T=[np.full(len(g['i']),'',object) for g in B.G]
    for bone,(par,L) in GROUPS.items():
        for sh,ids in L:
            if sh not in _L:_L[sh]=labels(sh)
            o,c=_L[sh]
            for k,(l,f) in o.items():
                if ids is None:m=np.ones(len(l),bool)
                elif ids=='rear':
                    p=B.G[k]['v']['Position'][B.G[k]['i']].mean(1);m=(p[:,1]<-1.7)&(p[:,2]>.4);bn=B.G[k];m&=~np.isin(l,[12]) if sh==2 else True
                    if sh==3:
                        v=bn['v'];bi=v['BlendIndices'][np.arange(len(v['Position'])),v['BlendWeights'].argmax(1)].astype(int);m&=bi[bn['i'][:,0]]==B.B.index('bodyshell')
                    if sh==2:
                        v=bn['v'];bi=v['BlendIndices'][np.arange(len(v['Position'])),v['BlendWeights'].argmax(1)].astype(int);m&=bi[bn['i'][:,0]]==B.B.index('bodyshell')
                else:m=np.isin(l,ids)
                T[k][m]=bone
    for k,g in enumerate(B.G):
        c=g['v']['Position'][g['i']].mean(1);a=np.abs(c[:,0]);T[k][(T[k]=='misc_j')&~((a>.07)&(a<.625)&(c[:,1]>-.67)&(c[:,1]<.29))]=''
        m=(c[:,0]>-.43)&(c[:,0]<-.20)&(c[:,1]>1.955)&(c[:,2]>.04)&(c[:,2]<.115)
        if g['s'] in(7,12,9,13):T[k][m]='badge' # Serienschriftzug im Grill (Marke)
        if g['s'] in(12,15):T[k][:]='badge' # alle alten Embleme + Kennzeichen-Attrappe
    return T
