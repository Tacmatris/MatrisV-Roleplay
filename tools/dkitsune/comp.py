import pickle,sys,numpy as np
from scipy.sparse import coo_matrix
from scipy.sparse.csgraph import connected_components as cc
def comps(g,weld=5):
    p=np.round(g['v']['Position'],weld);u,inv=np.unique(p,axis=0,return_inverse=True);inv=inv.ravel()
    t=inv[g['i']];n=len(u);e=np.concatenate([t[:,[0,1]],t[:,[1,2]]])
    k,l=cc(coo_matrix((np.ones(len(e)),(e[:,0],e[:,1])),shape=(n,n)),directed=False);return k,l[t[:,0]]
if __name__=='__main__':
    G,S,B,T,P=pickle.load(open(sys.argv[1],'rb'))
    for k in map(int,sys.argv[2].split(',')):
        g=G[k];n,l=comps(g);print('==',k,'comps',n)
        if n>int(sys.argv[3]) : print('many');
        for c in range(min(n,int(sys.argv[3]))):
            t=g['i'][l==c]
            if not len(t):continue
            p=g['v']['Position'][t.ravel()];print(c,len(t),p.min(0).round(3),p.max(0).round(3))
