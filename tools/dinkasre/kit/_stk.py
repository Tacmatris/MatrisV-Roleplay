import sys;from show import *
o,v,h=sys.argv[1:4]
VIEW['dash']=((0,-.35,.72),(0,.7,.40),16);VIEW['bay2']=((-.5,2.6,1.6),(0,1.25,.25),50);VIEW['tr2']=((.4,-3.0,1.7),(0,-1.6,.25),45);VIEW['cab']=((0,.55,.80),(0,-1.,.40),16)
scene([x for x in h.split(',') if x],inner=v in('dash','cab'));shoot(o,v,s=8)
