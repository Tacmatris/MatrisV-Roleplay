"""Eigene Prop-Modelle. Ursprung = Bodenmitte, Vorderseite zeigt nach -y. Alle Masse in Metern (reale Groessen)."""
import math
from core import Mesh, rotz
P = {}          # name -> (fn, lod, interior?)
def prop(lod=80, inside=True, **kw):
    def d(fn): P[fn.__name__] = (fn, lod, inside); return fn
    return d
def legs(m, mt, w, d, h, t=.04, z=0):
    for x in (-w / 2, w / 2 - t):
        for y in (-d / 2, d / 2 - t): m.box(mt, x, y, z, x + t, y + t, h)

# ------------------------------------------------------------ Buero / allgemein
@prop()
def desk(m):
    m.box('laminate', -.8, -.4, .70, .8, .4, .74); m.box('metal_grey', -.78, -.36, 0, -.74, .36, .7); m.box('metal_grey', .74, -.36, 0, .78, .36, .7); m.box('laminate', -.74, .30, .25, .74, .33, .7)
    m.box('plastic_white', .3, -.36, .1, .74, .28, .68); [m.box('metal_grey', .44, -.375, .2 + .2 * i, .6, -.36, .22 + .2 * i) for i in range(3)]; monitor(m, -.15, .14, .74); m.box('plastic_black', -.36, -.24, .74, .06, -.1, .76); m.box('plastic_black', .14, -.2, .74, .2, -.11, .765); m.box('sheet_white', .36, -.2, .74, .57, .1, .765); m.cbox(-.8, -.4, 0, .8, .4, .75, 96)
def monitor(m, x, y, z, w=.52, h=.32, scr='scr_pc'):
    m.box('plastic_black', x - .1, y - .07, z, x + .1, y + .07, z + .015); m.box('plastic_black', x - .02, y, z, x + .02, y + .03, z + .16); m.box('plastic_black', x - w / 2 - .01, y - .02, z + .12, x + w / 2 + .01, y + .015, z + .14 + h); m.sign(scr, (x, y - .021, z + .13 + h / 2), w, h)
@prop()
def exec_desk(m):
    m.box('wood_dark', -1, -.5, .74, 1, .5, .79); [m.box('wood_dark', a, -.42, 0, b, .44, .74) for a, b in ((-.96, -.5), (.5, .96))]; m.box('wood_dark', -.5, .38, .12, .5, .42, .74); [m.box('brass', s * .73 - .06, -.435, .18 + .2 * i, s * .73 + .06, -.42, .2 + .2 * i) for s in (-1, 1) for i in range(3)]
    m.box('leather_brown', -.4, -.42, .79, .4, .1, .793); monitor(m, .45, .15, .79); m.cyl('brass', -.7, .2, .79, .81, .09); m.cyl('brass', -.7, .2, .81, 1.1, .012, n=6); m.cyl('metal_green', -.7, .2, 1.08, 1.2, .14, .07); m.cbox(-1, -.5, 0, 1, .5, .79, 70)
@prop()
def office_chair(m, c='fabric_grey'):
    for i in range(5): a = i * 2 * math.pi / 5; m.beam('plastic_black', (0, 0, .09), (.3 * math.cos(a), .3 * math.sin(a), .06), .05, .03); m.cyl('plastic_black', .3 * math.cos(a), .3 * math.sin(a), 0, .05, .025, n=6)
    m.cyl('metal_grey', 0, 0, .09, .44, .025, n=6); m.box(c, -.24, -.24, .44, .24, .22, .52); m.box(c, -.22, .2, .56, .22, .27, 1.05); m.box('plastic_black', -.03, .24, .44, .03, .29, .6)
    for s in (-1, 1): m.box('plastic_black', s * .27 - .02, -.12, .66, s * .27 + .02, .16, .69); m.box('plastic_black', s * .27 - .015, .06, .46, s * .27 + .015, .1, .66)
    m.cbox(-.26, -.24, 0, .26, .28, .52, 100); m.cbox(-.22, .2, .5, .22, .28, 1.05, 100)
@prop()
def visitor_chair(m):
    legs(m, 'metal_grey', .5, .48, .44, .025); m.box('fabric_blue', -.25, -.25, .43, .25, .22, .48); m.box('fabric_blue', -.25, .21, .52, .25, .25, .88); [m.box('metal_grey', s * .23 - .012, .22, .44, s * .23 + .012, .245, .88) for s in (-1, 1)]; m.cbox(-.25, -.25, 0, .25, .25, .48, 100); m.cbox(-.25, .2, .48, .25, .26, .88, 100)
@prop()
def seat_row(m):    # 4er-Wartebank
    m.box('steel', -1.1, -.03, .34, 1.1, .03, .4); [m.box('steel', x - .03, -.28, 0, x + .03, .28, .04) or m.box('steel', x - .03, -.03, .04, x + .03, .03, .36) for x in (-.8, .8)]
    for i in range(4): x = -.84 + i * .56; m.box('fabric_blue', x - .25, -.24, .4, x + .25, .22, .46); m.box('fabric_blue', x - .25, .2, .5, x + .25, .26, .9); m.box('steel', x - .02, .2, .4, x + .02, .23, .55)
    [m.box('plastic_black', x - .02, -.2, .6, x + .02, .2, .63) for x in (-1.11, 0, 1.11)]; m.cbox(-1.12, -.26, 0, 1.12, .24, .46, 100); m.cbox(-1.12, .18, .46, 1.12, .27, .9, 100)
@prop()
def file_cabinet(m):
    m.box('metal_grey', -.23, -.3, 0, .23, .3, 1.32, col=True)
    for i in range(4): m.box('plastic_grey', -.21, -.312, .04 + i * .32, .21, -.3, .33 + i * .32); m.box('steel', -.07, -.33, .2 + i * .32, .07, -.312, .22 + i * .32)
@prop()
def bookshelf(m):
    m.box('wood_dark', -.6, -.16, 0, .6, .16, 2.1, skip='s', col=True); m.sign('books', (0, -.12, 1.05), 1.16, 2.0); [m.box('wood_dark', a, -.17, 0, b, -.12, 2.1) for a, b in ((-.6, -.57), (.57, .6))]; m.box('wood_dark', -.6, -.17, 0, .6, -.12, .06); m.box('wood_dark', -.6, -.17, 2.04, .6, -.12, 2.1)
@prop()
def shelf_boxes(m):  # Regal mit Kartons (Asservaten/Lager)
    for x in (-.9, .86): [m.box('metal_grey', x, y, 0, x + .04, y + .04, 2) for y in (-.25, .21)]
    for i in range(4):
        z = .12 + i * .52; m.box('metal_grey', -.9, -.25, z, .9, .25, z + .03)
        for j in range(4): h = .26 + .05 * ((i * 3 + j) % 3); m.box('wood_plank' if (i + j) % 3 else 'plastic_white', -.84 + j * .43, -.2, z + .03, -.48 + j * .43, .18, z + .03 + h)
    m.cbox(-.9, -.25, 0, .9, .25, 2, 56)
@prop()
def counter(m):      # Empfangstresen-Modul 2 m
    m.box('wood_oak', -1, -.32, 0, 1, -.24, 1.1); m.box('marble_white', -1, -.42, 1.1, 1, -.1, 1.15); m.box('laminate', -1, -.24, .72, 1, .4, .76); [m.box('wood_oak', x, -.24, 0, x + .04, .4, .72) for x in (-1, .96)]; m.box('metal_black', -1, -.325, 0, 1, -.3, .1); m.cbox(-1, -.42, 0, 1, .4, 1.12, 70)
@prop()
def counter_pc(m): P['counter'][0](m); monitor(m, .3, .1, .76); m.box('plastic_black', .1, -.12 + .3, .76, .5, .32, .78); m.box('plastic_black', -.6, .05, .76, -.42, .25, .82)
@prop()
def sofa(m):
    c = 'leather_brown'; m.box(c, -1, -.4, .1, 1, .4, .42); m.box(c, -1, .22, .42, 1, .42, .84); [m.box(c, a, -.42, .1, b, .42, .62) for a, b in ((-1.02, -.84), (.84, 1.02))]; m.box(c, -.83, -.42, .42, -.01, .22, .5); m.box(c, .01, -.42, .42, .83, .22, .5); legs(m, 'wood_dark', 1.9, .7, .1, .06); m.cbox(-1.02, -.42, 0, 1.02, .3, .5, 109); m.cbox(-1.02, .2, .5, 1.02, .42, .84, 109)
@prop()
def coffee_table(m): m.box('wood_oak', -.55, -.3, .38, .55, .3, .42); legs(m, 'metal_black', 1.04, .54, .38); m.box('sheet_white', -.3, -.12, .42, -.08, .16, .426); m.cbox(-.55, -.3, 0, .55, .3, .42, 70)
@prop()
def conf_table(m):
    m.box('wood_oak', -1.8, -.65, .7, 1.8, .65, .75); [m.box('metal_black', x - .3, -.4, 0, x + .3, .4, .04) or m.box('metal_black', x - .06, -.06, .04, x + .06, .06, .7) for x in (-1.1, 1.1)]; [m.box('sheet_white', x - .1, y - .14, .75, x + .1, y + .14, .753) for x in (-1.2, 0, 1.2) for y in (-.42, .42)]; m.cbox(-1.8, -.65, 0, 1.8, .65, .75, 70)
@prop()
def table_small(m): m.box('laminate', -.6, -.4, .7, .6, .4, .74); legs(m, 'metal_grey', 1.1, .7, .7); m.cbox(-.6, -.4, 0, .6, .4, .74, 96)
@prop()
def plant(m):
    m.cyl('conc_dark', 0, 0, 0, .45, .17, .24, n=8); m.cyl('dirt', 0, 0, .4, .43, .22, n=8); m.cbox(-.2, -.2, 0, .2, .2, .9, 86)
    for i in range(16):
        a = i * 2.4; r = .22 + .16 * ((i * 7) % 5) / 5; z = .75 + .045 * i; q = (r * math.cos(a), r * math.sin(a)); s = (-.055 * math.sin(a), .055 * math.cos(a)); o = (q[0] * .1, q[1] * .1, .42); t = (q[0], q[1], z); k = (q[0] * .6, q[1] * .6)
        for fl in (False, True): m.quad('grass', o, (k[0] + s[0], k[1] + s[1], z * .85), t, (k[0] - s[0], k[1] - s[1], z * .85), uv=[(0, 0), (.1, 0), (.1, .1), (0, .1)], flip=fl)
@prop()
def bin_office(m): m.cyl('metal_black', 0, 0, 0, .34, .12, .15, n=10, caps='', col=True); m.cyl('plastic_black', 0, 0, .02, .05, .12, n=10)
@prop()
def whiteboard_wall(m): m.box('metal_grey', -.95, -.03, .9, .95, 0, 2.05); m.sign('whiteboard', (0, -.031, 1.475), 1.84, 1.09); m.box('metal_grey', -.9, -.1, .88, .9, -.03, .9)
@prop()
def noticeboard_wall(m): m.box('wood_oak', -.72, -.03, 1, .72, 0, 1.95); m.sign('noticeboard', (0, -.031, 1.475), 1.36, .87)
@prop()
def tv_wall(m): m.box('plastic_black', -.72, -.07, 1.5, .72, 0, 2.34); m.sign('scr_map', (0, -.071, 1.92), 1.38, .78)
@prop()
def water_cooler(m): m.box('plastic_white', -.16, -.16, 0, .16, .16, 1, col=True); m.cyl('glass', 0, 0, 1, 1.36, .13, n=10); m.box('plastic_grey', -.09, -.2, .78, .09, -.16, .8); m.box('metal_blue', -.06, -.18, .88, -.02, -.16, .92); m.box('metal_red', .02, -.18, .88, .06, -.16, .92)
@prop()
def vending_machine(m): m.box('metal_red', -.46, -.4, 0, .46, .4, 1.9, col=True); m.sign('vending', (0, -.401, 1), .88, 1.76)
@prop()
def flag_stand(m): m.cyl('brass', 0, 0, 0, .05, .18); m.cyl('brass', 0, 0, .05, 2.4, .018, n=6); m.cyl('brass', 0, 0, 2.4, 2.52, .04, 0, n=6, caps=''); [m.quad('flag_city', (.02, 0, 1.1), (.42, .1, 1.0), (.62, .02, 2.2), (.02, 0, 2.3), uv=[(0, 1), (1, 1), (1, 0), (0, 0)], flip=k) for k in (False, True)]
@prop()
def ceiling_panel(m): m.box('metal_white', -.6, -.15, -.03, .6, .15, 0, skip='b'); m.quad('em_white', (-.57, -.12, -.031), (-.57, .12, -.031), (.57, .12, -.031), (.57, -.12, -.031))
@prop()
def pendant(m): m.cyl('brass', 0, 0, -.9, 0, .012, n=6); m.cyl('em_warm', 0, 0, -1.25, -.95, .2, .26, n=10, caps='tb'); m.cyl('brass', 0, 0, -.95, -.9, .27, .1, n=10); m.cyl('brass', 0, 0, -1.28, -1.24, .1, .21, n=10, caps='b')
@prop()
def column_marble(m): m.box('marble_white', -.4, -.4, 0, .4, .4, .3); m.cyl('marble_white', 0, 0, .3, 5.4, .29, .25, n=16, caps=''); m.box('marble_white', -.38, -.38, 5.4, .38, .38, 5.7); m.cyl('marble_white', 0, 0, .3, .42, .36, .3, n=16); m.cyl('marble_white', 0, 0, 5.28, 5.4, .26, .36, n=16); m.cbox(-.33, -.33, 0, .33, .33, 5.7, 14)

# ------------------------------------------------------------ Polizei
@prop()
def bunk(m):
    m.box('steel', -1, -.4, .4, 1, .4, .46); m.box('fabric_blue', -.96, -.36, .46, .96, .36, .56); m.box('sheet_white', -.94, -.28, .56, -.6, .28, .63); [m.box('steel', x, -.4, 0, x + .05, .4, .4) for x in (-1, .95)]
    m.box('steel', -1, -.4, 1.4, 1, .4, 1.46); m.box('fabric_blue', -.96, -.36, 1.46, .96, .36, 1.56); m.box('sheet_white', -.94, -.28, 1.56, -.6, .28, 1.63); [m.box('steel', x, y, 0, x + .05, y + .05, 1.75) for x in (-1, .95) for y in (-.4, .35)]; m.cbox(-1, -.4, 0, 1, .4, .56, 100); m.cbox(-1, -.4, 1.4, 1, .4, 1.56, 100)
@prop()
def cell_toilet(m): m.box('steel', -.28, .05, 0, .28, .35, .95); m.box('steel', -.2, -.05, .8, .2, .06, .92); m.cyl('steel', 0, -.2, 0, .4, .15, .2, n=12); m.cyl('plastic_black', 0, -.2, .4, .41, .13, n=12); m.box('steel', -.03, .02, .95, .03, .08, 1.05); m.cbox(-.28, -.4, 0, .28, .35, .9, 56)
@prop()
def lockers(m):
    m.box('metal_blue', -.9, -.25, 0, .9, .25, 1.9, col=True)
    for i in range(6):
        x = -.9 + i * .3; m.box('metal_grey', x + .015, -.265, .06, x + .285, -.25, 1.86); [m.box('plastic_black', x + .08, -.268, z, x + .22, -.265, z + .015) for z in (1.6, 1.65, 1.7)]; m.box('steel', x + .23, -.285, .95, x + .255, -.265, 1.05)
@prop()
def bench_locker(m): m.box('wood_oak', -.8, -.18, .42, .8, .18, .47); [m.box('metal_black', x, -.14, 0, x + .05, .14, .42) for x in (-.65, .6)]; m.cbox(-.8, -.18, 0, .8, .18, .47, 70)
@prop()
def armory_cage(m):
    m.box('metal_black', -.9, -.3, 0, .9, .3, .08); m.box('metal_black', -.9, .27, 0, .9, .3, 2.1); m.box('metal_black', -.9, -.3, 2.05, .9, .3, 2.1); [m.box('metal_black', x, -.3, 0, x + .03, .3, 2.1) for x in (-.9, .87)]; [m.box('metal_grey', -.87, -.26, .55 + i * .55, .87, .27, .58 + i * .55) for i in range(3)]
    [m.box('metal_green' if (i + j) % 2 else 'plastic_black', -.8 + j * .42, -.18, z + .03, -.46 + j * .42, .2, z + .25) for i, z in enumerate((.08, .55, 1.1, 1.65)) for j in range(4)]; [m.box('metal_black', -.88 + i * .11, -.3, .05, -.87 + i * .11, -.29, 2.08) for i in range(17)]; m.cbox(-.9, -.3, 0, .9, .3, 2.1, 56)
@prop()
def interview_table(m): m.box('steel', -.7, -.4, .7, .7, .4, .75); [m.box('steel', x, -.3, 0, x + .06, .3, .7) for x in (-.6, .54)]; m.cyl('steel', 0, 0, .75, .8, .02, n=6); m.box('plastic_black', .4, -.1, .75, .56, .1, .79); m.cbox(-.7, -.4, 0, .7, .4, .75, 56)
@prop()
def dispatch_desk(m): m.box('laminate', -1.2, -.45, .7, 1.2, .45, .75); [m.box('metal_grey', x, -.4, 0, x + .05, .4, .7) for x in (-1.15, 1.1)]; [monitor(m, x, .2, .75, scr=s) for x, s in ((-.7, 'scr_map'), (0, 'scr_pc'), (.7, 'scr_map'))]; m.box('plastic_black', -.25, -.25, .75, .25, -.08, .77); m.cbox(-1.2, -.45, 0, 1.2, .45, .75, 96)
@prop()
def podium(m): m.box('wood_oak', -.3, -.22, 0, .3, .22, 1.05, col=True); m.quad('wood_dark', (-.34, -.28, 1.17), (-.34, .26, 1.05), (.34, .26, 1.05), (.34, -.28, 1.17), flip=True); m.box('wood_dark', -.34, -.28, 1.03, .34, .26, 1.05); m.sign('sg_seal', (0, -.221, .65), .36, .36)

# ------------------------------------------------------------ Krankenhaus
@prop()
def hospital_bed(m):
    m.box('metal_white', -.45, -1, .35, .45, 1, .42); m.box('sheet_white', -.43, -.95, .42, .43, .95, .58); m.box('fabric_green', -.44, -.96, .5, .44, .3, .6); m.box('sheet_white', -.3, .55, .58, .3, .9, .68); [m.box('plastic_white', -.46, y, .3, .46, y + .04, z) for y, z in ((-1.04, .85), (1, 1.05))]
    for s in (-1, 1): m.box('steel', s * .47 - .012, -.3, .78, s * .47 + .012, .5, .8); [m.box('steel', s * .47 - .01, y, .4, s * .47 + .01, y + .02, .78) for y in (-.3, 0, .48)]; [m.cyl('rubber', s * .36, y, 0, .14, .05, n=8) or m.box('metal_white', s * .36 - .02, y - .02, .14, s * .36 + .02, y + .02, .36) for y in (-.85, .85)]
    m.cbox(-.47, -1.04, 0, .47, 1.04, .62, 100)
@prop()
def iv_stand(m): [m.beam('steel', (0, 0, .08), (.25 * math.cos(a), .25 * math.sin(a), .04), .025) for a in (0, 1.257, 2.513, 3.77, 5.027)]; m.cyl('steel', 0, 0, .06, 1.95, .013, n=6); m.box('steel', -.14, -.008, 1.93, .14, .008, 1.95); m.box('glass_frost', .08, -.03, 1.6, .19, .03, 1.88); m.box('plastic_white', -.09, -.08, 1.1, .09, .02, 1.32); m.sign('em_green', (0, -.081, 1.26), .1, .05)
@prop()
def patient_monitor(m): [m.beam('metal_grey', (0, 0, .07), (.25 * math.cos(a), .25 * math.sin(a), .04), .03) for a in (0, 1.257, 2.513, 3.77, 5.027)]; m.cyl('metal_grey', 0, 0, .06, 1.15, .02, n=6); m.box('plastic_white', -.22, -.1, 1.15, .22, .08, 1.52); m.sign('scr_ekg', (0, -.101, 1.345), .38, .27); m.box('steel', -.16, -.12, .8, .16, .1, .82)
@prop()
def curtain_rail(m):
    m.box('steel', -1.1, -.01, 2.2, 1.1, .01, 2.225)
    for i in range(20):
        x = -1.1 + i * .055; y0, y1 = (.05, -.05) if i % 2 else (-.05, .05)
        for k in (False, True): m.quad('fabric_green', (x, y0, .35), (x + .055, y1, .35), (x + .055, y1, 2.2), (x, y0, 2.2), flip=k)
@prop()
def med_cabinet(m): m.box('metal_white', -.5, -.22, 0, .5, .22, 1.9, skip='s', col=True); m.box('metal_white', -.5, -.22, 0, .5, -.2, .9); m.box('metal_white', -.47, -.17, .92, .47, -.16, 1.86); [m.box('glass_frost', -.47, -.16, z, .47, -.15 + .3, z + .012) for z in (1.2, 1.5)]; [m.box(c, -.42 + i * .12, -.19, z + .012, -.34 + i * .12, -.14, z + .16) for z in (1.2, 1.5, .9) for i, c in enumerate(('plastic_white', 'metal_red', 'plastic_white', 'metal_blue', 'plastic_white', 'metal_green', 'plastic_white'))]; m.box('glass', -.48, -.215, .92, .48, -.205, 1.86); m.box('steel', -.02, -.24, .3, .02, -.22, .55)
@prop()
def op_table(m): m.box('metal_grey', -.25, -.4, 0, .25, .4, .1); m.box('steel', -.12, -.2, .1, .12, .2, .8); m.box('metal_white', -.3, -1, .8, .3, 1, .86); m.box('plastic_black', -.28, -.98, .86, .28, .98, .93); m.box('sheet_white', -.27, -.6, .93, .27, .5, .95); m.cbox(-.3, -1, 0, .3, 1, .95, 109)
@prop()
def op_lamp(m):     # Deckenmontage, Ursprung an der Decke
    m.cyl('metal_white', 0, 0, -.1, 0, .14); m.cyl('metal_white', 0, 0, -.5, -.1, .03, n=8); m.beam('metal_white', (0, 0, -.5), (.6, 0, -.55), .05); m.beam('metal_white', (.6, 0, -.55), (.6, 0, -.85), .04); m.cyl('metal_white', .6, 0, -.95, -.85, .34, .22, n=14); m.cyl('em_white', .6, 0, -.96, -.95, .3, n=14, caps='b')
@prop()
def sink_counter(m): m.box('metal_white', -1, -.3, 0, 1, .3, .85); m.box('steel', -1.02, -.33, .85, 1.02, .3, .9); m.box('plastic_black', -.3, -.2, .9, .3, .12, .902); m.beam('steel', (0, .2, .9), (0, .2, 1.18), .025); m.beam('steel', (0, .2, 1.17), (0, 0, 1.17), .025); [m.box('steel', x - .1, -.315, .6, x + .1, -.3, .62) for x in (-.75, -.25, .25, .75)]; m.box('metal_white', -1, .0, 1.5, 1, .3, 2.1); [m.box('steel', x - .012, -.015, 1.55, x + .012, 0, 1.7) for x in (-.55, -.45, .45, .55)]; m.cbox(-1, -.33, 0, 1, .3, .9, 56); m.cbox(-1, 0, 1.5, 1, .3, 2.1, 56)
@prop()
def wheelchair(m):
    m.box('fabric_blue', -.23, -.22, .48, .23, .22, .52); m.box('fabric_blue', -.23, .2, .55, .23, .24, .95)
    for s in (-1, 1): [m.beam('rubber', (s * .29, .1 + .3 * math.cos(i * .5236), .3 + .3 * math.sin(i * .5236)), (s * .29, .1 + .3 * math.cos(i * .5236 + .5236), .3 + .3 * math.sin(i * .5236 + .5236)), .03) for i in range(12)]; m.beam('steel', (s * .24, -.22, .5), (s * .24, .22, .5), .025); m.beam('steel', (s * .24, .22, .3), (s * .24, .24, .95), .025); m.beam('steel', (s * .24, -.22, .5), (s * .2, -.4, .12), .025); m.box('plastic_black', s * .15 - .08, -.48, .1, s * .15 + .08, -.34, .12); m.beam('steel', (s * .24, .1, .3), (s * .3, .1, .3), .02); m.box('plastic_black', s * .26 - .025, -.15, .72, s * .26 + .025, .2, .75); m.beam('steel', (s * .26, -.12, .5), (s * .26, -.12, .72), .02)
    m.cbox(-.3, -.35, 0, .3, .35, .52, 100)
@prop()
def mri_scanner(m):
    N = 20; R, r, y0, y1 = 1.05, .36, -.3, 1.3; c = (0, 1.1); pt = lambda q, a: (q * math.cos(a), c[1] + max(-1.1, q * math.sin(a)))
    for i in range(N):
        a, b = i * 2 * math.pi / N, (i + 1) * 2 * math.pi / N; A, B, C, D = pt(R, a), pt(R, b), pt(r, a), pt(r, b)
        m.quad('plastic_white', (A[0], y0, A[1]), (B[0], y0, B[1]), (B[0], y1, B[1]), (A[0], y1, A[1]), flip=True); m.quad('plastic_grey', (C[0], y0, C[1]), (D[0], y0, D[1]), (D[0], y1, D[1]), (C[0], y1, C[1])); m.quad('plastic_white', (C[0], y0, C[1]), (A[0], y0, A[1]), (B[0], y0, B[1]), (D[0], y0, D[1]), flip=True) if False else m.quad('plastic_white', (C[0], y0, C[1]), (D[0], y0, D[1]), (B[0], y0, B[1]), (A[0], y0, A[1]), flip=True); m.quad('plastic_white', (C[0], y1, C[1]), (D[0], y1, D[1]), (B[0], y1, B[1]), (A[0], y1, A[1]))
    m.box('plastic_white', -.3, -2.3, .1, .3, -.3, .75); m.box('sheet_white', -.24, -2.2, .75, .24, .9, .82); m.box('metal_blue', -.5, -.31, 1.75, .5, -.3, 1.8); m.cbox(-1.05, -.3, 0, 1.05, 1.3, 2.1, 86); m.cbox(-.3, -2.3, 0, .3, -.3, .82, 86)
@prop()
def morgue_drawers(m):
    m.box('steel', -1.2, -.3, 0, 1.2, .3, 2.1, col=True)
    for i in range(3): [(m.box('metal_grey', -1.15 + i * .79, -.33, .1 + j * .66, -.41 + i * .79, -.3, .7 + j * .66), m.box('plastic_black', -.9 + i * .79, -.36, .4 + j * .66, -.66 + i * .79, -.33, .43 + j * .66)) for j in range(3)]
@prop()
def lab_bench(m): m.box('metal_white', -1.2, -.35, 0, 1.2, .35, .88); m.box('plastic_black', -1.22, -.38, .88, 1.22, .35, .92); monitor(m, -.8, .1, .92, scr='scr_pc'); m.box('plastic_white', -.3, -.15, .92, .1, .25, 1.25); m.sign('em_blue', (-.1, -.151, 1.14), .2, .08); m.cyl('metal_white', .5, 0, .92, .98, .1, n=8); m.beam('metal_white', (.5, .06, .98), (.5, .02, 1.3), .05); m.cyl('plastic_black', .5, -.04, 1.05, 1.32, .025, n=8); [m.cyl('glass', .8 + i * .09, .1, .92, 1.08, .025, n=6) for i in range(4)]; m.cbox(-1.2, -.38, 0, 1.2, .35, .92, 56)
@prop()
def lightbox_wall(m): m.box('metal_white', -.5, -.06, 1.3, .5, 0, 1.95); m.sign('scr_xray', (0, -.061, 1.625), .94, .59)

# ------------------------------------------------------------ Gericht
@prop()
def judge_bench(m):  # Richterbank 5 m, auf Podest
    m.box('wood_dark', -3, -1.1, 0, 3, 1.9, .4, col=True, top='carpet_red'); m.box('wood_dark', -2.5, -.9, .4, 2.5, -.75, 1.55); m.box('wood_oak', -2.6, -1, 1.55, 2.6, -.5, 1.62); m.box('wood_oak', -2.5, -.75, 1.12, 2.5, -.1, 1.17); [m.box('wood_oak', -2.3 + i * .94, -.915, .55, -1.55 + i * .94, -.9, 1.4) for i in range(5)]; m.box('wood_dark', -2.5, -.75, .4, -2.42, -.1, 1.55); m.box('wood_dark', 2.42, -.75, .4, 2.5, -.1, 1.55)
    m.sign('sg_seal', (0, -.93, .98), .74, .74); monitor(m, 0.6, -.3, 1.17); m.cyl('wood_dark', -.5, -.35, 1.17, 1.2, .07); m.beam('wood_dark', (-.45, -.42, 1.24), (-.2, -.42, 1.24), .02); m.beam('wood_dark', (-.5, -.42, 1.24), (-.42, -.42, 1.24), .055); m.cbox(-2.6, -1, .4, 2.6, -.1, 1.6, 70); m.box('wood_dark', 3, .6, 0, 3.6, 1.9, .2, col=True)
@prop()
def judge_chair(m): m.cyl('metal_black', 0, 0, 0, .06, .28); m.cyl('metal_grey', 0, 0, .06, .45, .03, n=6); m.box('leather_brown', -.3, -.28, .45, .3, .26, .56); m.box('leather_brown', -.29, .2, .56, .29, .32, 1.4); [m.box('wood_dark', s * .33 - .04, -.2, .7, s * .33 + .04, .22, .75) for s in (-1, 1)]; m.cbox(-.3, -.28, 0, .3, .3, .56, 109); m.cbox(-.29, .2, .56, .29, .32, 1.4, 109)
@prop()
def witness_stand(m): m.box('wood_dark', -.75, -.75, 0, .75, .75, .2, col=True); m.box('wood_oak', -.75, -.75, .2, .75, -.68, 1.15, col=True); m.box('wood_oak', -.75, -.68, .2, -.68, .75, 1.15, col=True); m.box('wood_dark', -.78, -.8, 1.15, .78, -.62, 1.19); m.beam('metal_black', (.2, -.7, 1.19), (.12, -.55, 1.45), .015)
@prop()
def jury_box(m):
    m.box('wood_oak', -2.6, -1.15, 0, 2.6, -1.07, .95, col=True); m.box('wood_dark', -2.65, -1.2, .95, 2.65, -1.02, 1, ); m.box('wood_oak', -2.6, .0, 0, 2.6, 1.15, .25, col=True, top='carpet_red')
    for r, (y, z) in enumerate(((-.45, 0), (.6, .25))):
        for i in range(6): x = -2.1 + i * .84; m.box('leather_brown', x - .24, y - .22, z + .4, x + .24, y + .2, z + .48); m.box('leather_brown', x - .24, y + .18, z + .5, x + .24, y + .26, z + .98); m.cyl('metal_black', x, y, z, z + .4, .04, n=6); m.cbox(x - .24, y - .22, z, x + .24, y + .2, z + .48, 109); m.cbox(x - .24, y + .18, z + .48, x + .24, y + .26, z + .98, 109)
@prop()
def pew(m): m.box('wood_oak', -1.6, -.24, .42, 1.6, .2, .47); m.box('wood_oak', -1.6, .18, .47, 1.6, .23, .95); [m.box('wood_dark', x, -.28, 0, x + .06, .26, .62 if 0 < i < 2 else .98) for i, x in enumerate((-1.62, -.03, 1.56))]; m.cbox(-1.62, -.24, 0, 1.62, .2, .47, 70); m.cbox(-1.62, .16, .47, 1.62, .25, .95, 70)
@prop()
def counsel_table(m): m.box('wood_dark', -1.1, -.45, .72, 1.1, .45, .78); m.box('wood_oak', -1, .32, .1, 1, .36, .72); [m.box('wood_dark', x, -.4, 0, x + .1, .4, .72) for x in (-1.02, .92)]; m.box('sheet_white', -.6, -.25, .78, -.38, .06, .8); m.box('sheet_white', .2, -.2, .78, .42, .1, .795); m.cyl('glass', .75, .1, .78, .92, .04, n=8); m.cbox(-1.1, -.45, 0, 1.1, .45, .78, 70)
@prop()
def court_rail(m): m.box('wood_dark', -1, -.05, .85, 1, .05, .92); m.box('wood_oak', -1, -.03, 0, 1, .03, .1); [m.box('wood_oak', -.98 + i * .19, -.025, .1, -.93 + i * .19, .025, .85) for i in range(11)]; m.cbox(-1, -.05, 0, 1, .05, .92, 70)

# ------------------------------------------------------------ Flughafen
@prop(120)
def checkin_desk(m): m.box('metal_blue', -.8, -.35, 0, .3, -.27, 1.08); m.box('laminate', -.85, -.42, 1.08, .35, -.12, 1.12); m.box('laminate', -.8, -.27, .72, .3, .35, .76); m.box('steel', .35, -.5, 0, 1, 1.4, .3); m.box('rubber', .4, -.48, .3, .95, 1.4, .32); [m.box('steel', x, -.5, .3, x + .04, 1.4, .5) for x in (.35, .96)]; monitor(m, -.3, 0, .76); m.cbox(-.85, -.42, 0, .35, .35, 1.1, 96); m.cbox(.35, -.5, 0, 1, 1.4, .34, 56)
@prop(120)
def scanner_arch(m): [m.box('plastic_grey', a, -.3, 0, b, .3, 2.1, col=True) for a, b in ((-.6, -.42), (.42, .6))]; m.box('plastic_grey', -.6, -.3, 2.1, .6, .3, 2.35, col=True); m.box('em_green', -.05, -.301, 2.2, .05, -.3, 2.26)
@prop(120)
def xray_belt(m): m.box('steel', -.4, -2.4, .55, .4, 2.4, .75); m.box('rubber', -.34, -2.4, .75, .34, 2.4, .77); [m.box('metal_grey', x, y, 0, x + .06, y + .06, .55) for x in (-.38, .32) for y in (-2.3, -.8, .8, 2.24)]; m.box('plastic_white', -.5, -.8, .3, .5, .8, 1.5, skip='sn'); [m.box('plastic_white', -.5, y, 1.3, .5, y + .02, 1.5) or m.box('plastic_black', -.4, y, .78, .4, y + .015, 1.3) for y in (-.8, .78)]; m.cbox(-.5, -2.4, 0, .5, 2.4, .77, 56); m.cbox(-.5, -.8, .77, .5, .8, 1.5, 56)
@prop(120)
def carousel(m):
    m.box('steel', -3, -1.1, 0, 3, 1.1, .4, col=True); m.box('rubber', -2.95, -1.05, .4, 2.95, 1.05, .42); m.box('steel', -2.2, -.35, .42, 2.2, .35, .9, col=True)
    for i, (x, y, c) in enumerate(((-2.3, -.7, 'fabric_red'), (-1.1, -.72, 'plastic_black'), (.6, -.7, 'metal_blue'), (1.7, .72, 'fabric_green'), (-.4, .7, 'leather_brown'))): m.box(c, x - .35, y - .22, .42, x + .35, y + .22, .72); m.box('plastic_black', x - .1, y - .02, .72, x + .1, y + .02, .77)
@prop(120)
def fids_board(m): m.box('plastic_black', -1.3, -.08, 0, 1.3, .06, 1.5); [m.sign('scr_fids', (x, s * .081 - (.02 if s > 0 else 0), .75), 1.22, 1.36, yaw=0 if s < 0 else math.pi) for x in (-.64, .64) for s in (-1, 1)]; [m.cyl('metal_black', x, 0, 1.5, 2.2, .025, n=6) for x in (-1, 1)]
@prop(120)
def barrier_belt(m): [m.cyl('metal_black', x, 0, 0, .03, .17) or m.cyl('steel', x, 0, .03, 1, .03, n=8) for x in (-.9, .9)]; m.box('metal_blue', -.9, -.004, .88, .9, .004, .94); m.cbox(-.95, -.05, 0, .95, .05, 1, 56)

# ------------------------------------------------------------ Strasse / aussen
@prop(250, False)
def streetlight(m):
    m.cyl('metal_green', 0, 0, 0, .7, .17, .13, n=10); m.cyl('metal_green', 0, 0, .7, 8.2, .09, .06, n=8); m.beam('metal_green', (0, 0, 8.1), (0, -1.2, 8.75), .07); m.beam('metal_green', (0, -1.2, 8.75), (0, -2.3, 8.85), .07); m.box('metal_green', -.14, -2.95, 8.78, .14, -2.2, 8.94); m.quad('em_warm', (-.1, -2.9, 8.775), (-.1, -2.25, 8.775), (.1, -2.25, 8.775), (.1, -2.9, 8.775)); m.cbox(-.13, -.13, 0, .13, .13, 8, 56)
    m.light((0, -2.6, 8.6), (255, 206, 146), 9, 18, 'Spot', cone=70, corona=.6, t=0xF0003F)
@prop(150, False)
def traffic_light(m):    # Mast am Bordstein, Ausleger nach -y (ueber die Fahrbahn)
    m.cyl('metal_green', 0, 0, 0, .5, .18, .14, n=10); m.cyl('metal_green', 0, 0, .5, 6, .1, .08, n=8); m.beam('metal_green', (0, 0, 5.7), (0, -5, 5.95), .1); m.cbox(-.13, -.13, 0, .13, .13, 6, 56)
    for y, z in ((-4.6, 5.0), (-2.4, 4.9), (0, 3)):
        o = .0 if y else -.3; m.box('metal_yellow', -.17 + 0, y - .17 + o, z - .1, .17, y + .17 + o, z + .95); [m.sign(c, (.171, y + o, z + .75 - i * .3), .2, .2, yaw=math.pi / 2) for i, c in enumerate(('em_red', 'plastic_black', 'plastic_black'))]; [m.box('metal_black', .17, y - .12 + o, z + .84 - i * .3, .3, y + .12 + o, z + .86 - i * .3) for i in range(3)]
@prop(120, False)
def park_bench(m): [m.box('metal_black', x, -.3, 0, x + .05, .28, .42) or m.box('metal_black', x, .2, .42, x + .05, .28, .88) or m.box('metal_black', x, -.3, .62, x + .05, .24, .66) for x in (-.85, 0 - .025, .8)]; [m.box('wood_oak', -.9, -.28 + i * .12, .42, .9, -.18 + i * .12, .46) for i in range(4)]; [m.box('wood_oak', -.9, .19, .54 + i * .13, .9, .22, .63 + i * .13) for i in range(3)]; m.cbox(-.9, -.3, 0, .9, .25, .46, 70); m.cbox(-.9, .17, .46, .9, .27, .9, 70)
@prop(150, False)
def bus_shelter(m): m.box('metal_black', -2, .55, 0, 2, .6, .1); [m.box('metal_black', x, y, 0, x + .08, y + .08, 2.5) for x in (-2, 1.92) for y in (-.6, .52)]; m.box('metal_black', -2.1, -.75, 2.5, 2.1, .7, 2.6); m.box('glass', -1.92, .56, .3, 1.92, .575, 2.3); m.box('glass', 1.95, -.5, .3, 1.965, .5, 2.3); m.box('wood_oak', -1.6, .1, .45, 1, .45, .5); [m.box('metal_black', x, .2, 0, x + .05, .4, .45) for x in (-1.5, .85)]; m.box('metal_black', -2, -.52, .2, -1.95, .52, 2.4); m.sign('scr_map', (-2.01, 0, 1.4), .9, 1.6, yaw=-math.pi / 2); m.cbox(-2, .52, 0, 2, .6, 2.5, 113); m.cbox(-2, -.6, 0, -1.92, .6, 2.5, 113); m.cbox(1.92, -.6, 0, 2, .6, 2.5, 113); m.cbox(-1.6, .1, 0, 1, .45, .5, 70); m.cbox(-2.1, -.75, 2.5, 2.1, .7, 2.6, 56)
@prop(100, False)
def mailbox(m): legs(m, 'metal_blue', .5, .5, .18, .07); m.box('metal_blue', -.27, -.27, .16, .27, .27, 1.05); [m.quad('metal_blue', (-.27, .27 * math.cos(a) * -1, 1.05 + .22 * math.sin(a)), (.27, .27 * math.cos(a) * -1, 1.05 + .22 * math.sin(a)), (.27, .27 * math.cos(a + .5236) * -1, 1.05 + .22 * math.sin(a + .5236)), (-.27, .27 * math.cos(a + .5236) * -1, 1.05 + .22 * math.sin(a + .5236))) for a in [i * .5236 for i in range(6)]]; m.box('metal_black', -.18, -.28, .98, .18, -.27, 1.04); m.cbox(-.27, -.27, 0, .27, .27, 1.25, 56)
@prop(150, False)
def newsstand(m): m.box('metal_green', -1.5, .7, 0, 1.5, .8, 2.4); [m.box('metal_green', x, -.7, 0, x + .1, .8, 2.4) for x in (-1.5, 1.4)]; m.box('metal_green', -1.7, -1.1, 2.4, 1.7, .9, 2.55); m.box('wood_oak', -1.4, -.75, 0, 1.4, -.3, .95); [m.sign('noticeboard', (-1.0 + i, -.2, 1.35 + .35), .92, .8) for i in range(3)]; m.box('metal_black', -1.4, -.2, 1.25, 1.4, -.15, 2.2); [m.box(c, -1.3 + i * .37, -.7, .95, -1.02 + i * .37, -.38, .99) for i, c in enumerate(('sheet_white', 'metal_red', 'sheet_white', 'metal_blue', 'metal_yellow', 'sheet_white', 'metal_green'))]; m.sign('shop_09', (0, -1.11, 2.475), 1.9, .14); m.cbox(-1.5, -.75, 0, 1.5, .8, 2.5, 56)
@prop(120, False)
def food_cart(m): m.box('steel', -.9, -.4, .35, .9, .4, 1.05); [m.beam('rubber', (x, -.45, .22), (x, .45, .22), .4) for x in (-.55,)]; m.box('metal_grey', .6, -.2, 0, .66, .2, .35); m.cyl('metal_grey', 0, 0, 1.05, 2.3, .02, n=6); [m.quad('awning_0' if i % 2 else 'awning_2', (1.1 * math.cos(i * .785), 1.1 * math.sin(i * .785), 2.15), (1.1 * math.cos(i * .785 + .785), 1.1 * math.sin(i * .785 + .785), 2.15), (0, 0, 2.5), (0, 0, 2.5), uv=[(0, 0), (.12, 0), (.06, 1), (.06, 1)], flip=k) for i in range(8) for k in (False, True)]; m.box('metal_red', -.5, -.2, 1.05, -.2, .2, 1.2); m.box('steel', .15, -.3, 1.05, .8, .3, 1.12); m.sign('shop_08', (0, -.401, .72), 1.6, .3); m.cbox(-.9, -.4, 0, .9, .4, 1.1, 56)
@prop(120, False)
def dumpster_eh(m): m.box('metal_green', -.95, -.6, .15, .95, .6, 1.2, col=True); m.quad('plastic_black', (-.98, -.63, 1.2), (.98, -.63, 1.2), (.98, .63, 1.4), (-.98, .63, 1.4)); m.box('metal_green', -.95, .55, 1.2, .95, .6, 1.38); [m.box('metal_black', x, y, 0, x + .1, y + .1, .15) for x in (-.85, .75) for y in (-.5, .4)]; [m.box('metal_green', x, -.64, .3, x + .06, -.6, 1.15) for x in (-.6, 0, .55)]; m.cbox(-.95, -.6, 0, .95, .6, 1.3, 56)
@prop(100, False)
def planter_box(m): m.box('granite', -1, -.4, 0, 1, .4, .5, skip='t', col=True); m.box('granite', -1, -.4, .5, 1, -.3, .52); m.box('granite', -1, .3, .5, 1, .4, .52); m.rect('dirt', (-1, -.4), (1, .4), .48); [[m.quad('grass', (x, y, .46), (x + .22 * math.cos(a + .5), y + .22 * math.sin(a + .5), .46 + h * .75), (x + .3 * math.cos(a), y + .3 * math.sin(a), .46 + h), (x + .22 * math.cos(a - .5), y + .22 * math.sin(a - .5), .46 + h * .75), uv=[(0, 0), (.08, 0), (.08, .08), (0, .08)], flip=fl) for a in [k * .9 + x * 3 for k in range(7)] for fl in (0, 1)] for x, y, h in ((-.7, .02, .5), (-.35, -.05, .62), (0, .04, .5), (.36, -.03, .66), (.7, .03, .52))]
@prop(80, False)
def manhole(m): m.cyl('metal_grey', 0, 0, 0, .012, .38, n=14)
@prop(150, False)
def metro_sign(m): m.cyl('metal_black', 0, 0, 0, 3.2, .06, n=8); m.cyl('metal_black', 0, 0, 0, .3, .12, .1, n=8); m.box('metal_black', -.95, -.09, 3.1, .95, .09, 3.7); m.sign('sg_metro', (0, -.092, 3.4), 1.8, .5, double=False); m.sign('sg_metro', (0, .092, 3.4), 1.8, .5, yaw=math.pi); m.cbox(-.08, -.08, 0, .08, .08, 3.2, 56)
@prop(200, False)
def container(m, c='corr_red'):   # 20-Fuss-Container
    m.box(c, -1.22, -3.03, .12, 1.22, 3.03, 2.55, skip='sn'); m.box(c, -1.22, -3.03, .12, 1.22, 3.03, 2.55, skip='ewtb'); [m.box('metal_grey', x, y, 0, x + .14, y + .14, 2.6) for x in (-1.24, 1.1) for y in (-3.05, 2.91)]; [m.box('steel', x, -3.08, .2, x + .04, -3.03, 2.5) for x in (-.7, -.2, .2, .7)]; m.cbox(-1.24, -3.05, 0, 1.24, 3.05, 2.6, 63)
for _c in ('blue', 'green', 'orange', 'grey'):
    def _f(m, c=_c): P['container'][0](m, 'corr_' + c)
    P['container_' + _c] = (_f, 200, False)
@prop(700, False)
def quay_crane(m):   # Portalkran; Ausleger nach -y (Wasser)
    for x in (-7, 7):
        [m.box('metal_blue', x - .5, y - .5, 0, x + .5, y + .5, 24, col=True) for y in (-8, 8)]; m.beam('metal_blue', (x, -8, 12), (x, 8, 12), .8, 1); m.beam('metal_blue', (x, -8, 12.5), (x, 8, 23.5), .5); [m.box('metal_black', x - .8, y - 1.6, 0, x + .8, y + 1.6, 1, col=True) for y in (-8, 8)]
    [m.beam('metal_blue', (-7, y, z), (7, y, z), .8, 1) for y in (-8, 8) for z in (12, 23.5)]
    for x in (-2, 2): m.beam('metal_blue', (x, -42, 26), (x, 22, 26), .8, 1.4); m.beam('metal_blue', (x, -8, 26), (x * .5, -4, 38), .7); m.beam('metal_blue', (x, 8, 26), (x * .5, -4, 38), .5); m.beam('metal_grey', (x * .5, -4, 38), (x, -40, 26.6), .18); m.beam('metal_grey', (x * .5, -4, 38), (x, -22, 26.6), .18); m.beam('metal_grey', (x * .5, -4, 38), (x, 20, 26.6), .18)
    [m.beam('metal_blue', (-2, y, 26), (2, y, 26), .4) for y in range(-42, 23, 8)]; [m.beam('metal_blue', (-7, y, 24), (7, y, 24), .8, 1) for y in (-8, 8)]; m.box('metal_white', -3.4, 12, 26.8, 3.4, 20, 30.5); m.box('metal_white', -1.2, -21, 22.6, 1.2, -18.6, 25); m.box('glass_dark', -1.21, -21.01, 23.1, 1.21, -18.59, 24.5); m.box('metal_yellow', -1.3, -28, 16, 1.3, -22, 16.5); [m.beam('metal_black', (a, b, 16.5), (a, b, 26), .06) for a in (-1, 1) for b in (-27.5, -22.5)]
@prop(150, False)
def bollard_quay(m): m.cyl('metal_black', 0, 0, 0, .4, .18, .14, n=10); m.cyl('metal_black', 0, 0, .4, .55, .24, .2, n=10); m.cbox(-.2, -.2, 0, .2, .2, .55, 56)
@prop(120, False)
def fence_panel(m):  # 4 m Maschendraht, 2,4 m hoch
    m.quad('chainlink', (-2, 0, .05), (2, 0, .05), (2, 0, 2.4), (-2, 0, 2.4)); m.quad('chainlink', (-2, 0, .05), (2, 0, .05), (2, 0, 2.4), (-2, 0, 2.4), flip=True); m.cyl('steel', -2, 0, 0, 2.5, .035, n=6); m.beam('steel', (-2, 0, 2.4), (2, 0, 2.4), .04); m.beam('steel', (-2, 0, .08), (2, 0, .08), .03); m.cquad([(-2, -.02, 0), (2, -.02, 0), (2, -.02, 2.5), (-2, -.02, 2.5)], 62); m.cquad([(2, .02, 0), (-2, .02, 0), (-2, .02, 2.5), (2, .02, 2.5)], 62)
@prop(120, False)
def rail_iron(m):    # 4 m schwarzes Gelaender
    m.beam('metal_black', (-2, 0, 1.05), (2, 0, 1.05), .05); m.beam('metal_black', (-2, 0, .12), (2, 0, .12), .04); [m.box('metal_black', -2 + i * .16, -.008, .12, -1.984 + i * .16, .008, 1.05) for i in range(25)]; [m.box('metal_black', x - .03, -.03, 0, x + .03, .03, 1.15) for x in (-1.97, 0)]; m.cbox(-2, -.04, 0, 2, .04, 1.1, 65)
@prop(400, False)
def flagpole(m): m.cyl('granite', 0, 0, 0, .3, .5, .4, n=12); m.cyl('metal_white', 0, 0, .3, 11, .07, .04, n=8); m.cyl('brass', 0, 0, 11, 11.15, .09, n=8); [m.quad('flag_city', (.04 + i * .55, .12 * math.sin(i * 1.4), 8.9), (.59 + i * .55, .12 * math.sin(i * 1.4 + 1.4), 8.9), (.59 + i * .55, .12 * math.sin(i * 1.4 + 1.4), 10.8), (.04 + i * .55, .12 * math.sin(i * 1.4), 10.8), uv=[(i / 5, 1), ((i + 1) / 5, 1), ((i + 1) / 5, 0), (i / 5, 0)], flip=k) for i in range(5) for k in (False, True)]; m.cbox(-.3, -.3, 0, .3, .3, 3, 56)
@prop(300, False)
def jet_bridge(m): m.box('metal_white', -1.5, -18, 4, 1.5, 0, 6.8, col=True); [m.box('glass_dark', x, -17, 5, x + .02, -1, 6) for x in (-1.52, 1.5)]; m.box('metal_white', -2, -21, 3.8, 2, -18, 7, col=True); m.box('rubber', -2.2, -21.6, 3.8, 2.2, -21, 7); m.box('metal_grey', -.6, -15, 0, .6, -14, 4, col=True); m.box('rubber', -1.5, -15.1, 0, 1.5, -13.9, .9); m.cyl('metal_grey', 0, -1.5, 0, 4, .5, n=10, col=True)
@prop(150, False)
def fountain(m):
    m.cyl('granite', 0, 0, 0, .55, 5, n=28, caps=''); m.cyl('pond', 0, 0, .3, .4, 4.7, n=28); N = 28
    for i in range(N):
        a, b = 2 * math.pi * i / N, 2 * math.pi * (i + 1) / N; A = lambda r, t, z: (r * math.cos(t), r * math.sin(t), z); m.quad('granite', A(4.6, a, .55), A(5, a, .55), A(5, b, .55), A(4.6, b, .55)); m.quad('granite', A(4.6, b, .3), A(4.6, a, .3), A(4.6, a, .55), A(4.6, b, .55)); m.cquad([A(5, a, 0), A(5, b, 0), A(5, b, .55), A(5, a, .55)], 11); m.cquad([A(4.6, a, .55), A(5, a, .55), A(5, b, .55), A(4.6, b, .55)], 11); m.cquad([A(0, 0, .35), A(4.6, a, .35), A(4.6, b, .35)], 11)
    m.cyl('granite', 0, 0, .4, 1.6, .5, .3, n=12, caps='', col=True); m.cyl('granite', 0, 0, 1.6, 1.9, .4, 1.6, n=18); m.cyl('pond', 0, 0, 1.9, 1.92, 1.5, n=18); m.cyl('granite', 0, 0, 1.9, 2.8, .2, .15, n=10); m.cyl('copper', 0, 0, 2.8, 3.6, .3, .02, n=10)
@prop(150, False)
def scales_statue(m): m.box('granite', -1, -1, 0, 1, 1, 1.6, col=True); m.box('granite', -1.15, -1.15, 0, 1.15, 1.15, .3, col=True); m.cyl('copper', 0, 0, 1.6, 1.8, .5, .35); m.cyl('copper', 0, 0, 1.8, 5, .11, .07, n=10); m.beam('copper', (-1.5, 0, 4.7), (1.5, 0, 4.7), .12); m.cyl('copper', 0, 0, 5, 5.3, .16, .02, n=10); [(m.beam('copper', (s * 1.45, 0, 4.7), (s * 1.45 + d, 0, 3.5), .025), ) for s in (-1, 1) for d in (-.45, .45)]; [m.cyl('copper', s * 1.45, 0, 3.35, 3.5, .15, .5, n=12) for s in (-1, 1)]; m.sign('sg_justice', (0, -1.01, 1), 1.8, .24)

# ------------------------------------------------------------ Metro
@prop(60)
def ticket_machine(m): m.box('steel', -.4, -.3, 0, .4, .3, 1.8, col=True); m.sign('sg_tickets', (0, -.301, 1.62), .7, .2); m.sign('scr_map', (-.1, -.301, 1.25), .42, .36); m.box('plastic_black', .18, -.31, 1.1, .32, -.3, 1.4); m.box('plastic_black', -.25, -.31, .55, .25, -.3, .75)
@prop(60)
def metro_bench(m): m.box('wood_oak', -1, -.22, .42, 1, .22, .48); [m.box('steel', x, -.2, 0, x + .08, .2, .42) for x in (-.8, .72)]; [m.box('steel', x - .015, -.22, .48, x + .015, .22, .62) for x in (-.33, .33)]; m.cbox(-1, -.22, 0, 1, .22, .48, 70)
def make(name):
    fn, lod, inside = P[name]; m = Mesh((40, 255) if inside else (255, 255)); fn(m); return m
