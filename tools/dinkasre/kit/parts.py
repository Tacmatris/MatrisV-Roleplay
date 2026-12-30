from core import *
PARTS={};_c={}
SLOT={}
def part(slot,name,label,hide=(),bone='chassis',**k):
    def d(f):
        PARTS[name]=dict(slot=slot,name=name,label=label,hide=list(hide),bone=bone,f=f,**k);return f
    return d
def build(n):
    p=PARTS[n];return p['f']()
import importlib
for m in('p_aero','p_bump','p_body','p_misc','p_int','p_bay'):
    if os.path.exists(os.path.join(HERE,m+'.py')):importlib.import_module(m)
import p_badge
PARTS['_bf']=dict(slot='',name='_bf',label='',hide=['misc_n'],bone='',f=p_badge.front_badge)
PARTS['_br']=dict(slot='',name='_br',label='',hide=['misc_m'],bone='',f=p_badge.rear_badge)
PARTS['_bg']=dict(slot='',name='_bg',label='',hide=['badge'],bone='',f=p_badge.grille_badge)
