"""Metadateien, Anzeigenamen und Teileliste aus der Teile-Registry.  metas2.py ORIG_DATA VORLAGE_CARCOLS VORLAGE_VARIATIONS MODS_JSON_ORDNER ZIEL"""
import re,sys,os,json,glob
R=os.path.dirname(os.path.abspath(__file__));sys.path.insert(0,R+'/kit')
src,tc,tv,mj,dst=sys.argv[1:6];M='dinkasre';KIT=874;LIGHT=215;os.makedirs(dst+'/data',exist_ok=True);os.makedirs(dst+'/client',exist_ok=True)
import parts,liveries
P=parts.PARTS;rd=lambda p:open(p,encoding='utf-8-sig').read()
SLOT=[('SPOILER',0,'SPOILER','Spoiler'),('BUMPER_F',1,'BUMPER_F','Frontstoßstange / Frontlippe'),('BUMPER_R',2,'BUMPER_R','Heckstoßstange / Diffusor'),('SKIRT',3,'SKIRT','Seitenschweller'),('EXHAUST',4,'EXHAUST','Auspuff'),('CHASSIS',5,'CHASSIS','Überrollkäfig'),('GRILL',6,'GRILL','Kühlergrill'),('BONNET',7,'BONNET','Motorhaube'),('WING_L',8,'WING_L','Kotflügel vorn'),('WING_R',9,'WING_R','Kotflügel hinten'),('ROOF',10,'ROOF','Dach'),
('PLTHOLDER',25,'PLTHOLDER','Kennzeichenhalter vorn'),('TRIM_A',27,'INTERIOR1','Innenverkleidung'),('ORNAMENT',28,'INTERIOR2','Deko'),('DASH',29,'INTERIOR3','Zusatzinstrumente'),('DIAL',30,'INTERIOR4','Digitaldisplay'),('DOORSP',31,'INTERIOR5','Türschlaufen'),('SEATS',32,'SEATS','Sitze'),('STEERING',33,'STEERING','Lenkrad'),('KNOB',34,'KNOB','Schaltknauf'),('PLAQUE',35,'PLAQUE','Plakette'),('ICE',36,'ICE','Hutablage / Audio'),('TRUNK',37,'TRUNK','Kofferraum'),
('ENGINEBAY1',39,'ENGINEBAY1','Motor'),('ENGINEBAY2',40,'ENGINEBAY2','Domstrebe'),('ENGINEBAY3',41,'ENGINEBAY3','Kühlerabdeckung'),('FENDER',42,'CHASSIS2','Kotflügel-Details'),('AERIAL',43,'CHASSIS3','Antenne'),('TAIL',44,'CHASSIS4','Rückleuchten'),('HEADLIGHT',45,'CHASSIS5','Scheinwerferfolie'),('DEFLECT',46,'DOOR_L','Windabweiser'),('MIRROR',47,'DOOR_R','Außenspiegel'),('LIV',48,'LIVERY_MOD','Folierung')]
TL=[('white','Weiß'),('cyan','Cyan'),('yellow','Gelb'),('pink','Pink'),('purple','Lila'),('blue','Blau')]
files={r['name']:r for f in glob.glob(mj+'/mods_*.json') for r in json.load(open(f))}
L=dict(DINKASRE='SRE');mods='';link='';rows=[];woff={'WING_L':{},'WING_R':{}};n=0;seen=set()
def item(name,label,typ,bone,hide,lk):
    global mods,n;n+=1;seen.add(name)
    a=''.join(f'\n            <Item>{x}</Item>' for x in lk);b=''.join(f'\n            <Item>{x}</Item>' for x in hide);col=bone if bone in('bonnet','boot','bumper_f','bumper_r','door_dside_f') else 'chassis'
    mods+=f'''
        <Item>
          <modelName>{name}</modelName>
          <modShopLabel>{label}</modShopLabel>
          {'<linkedModels>'+a+chr(10)+'          </linkedModels>' if a else '<linkedModels />'}
          {'<turnOffBones>'+b+chr(10)+'          </turnOffBones>' if b else '<turnOffBones />'}
          <type>VMT_{typ}</type>
          <bone>{bone}</bone>
          <collisionBone>{col}</collisionBone>
          <cameraPos>VMCP_DEFAULT</cameraPos>
          <audioApply value="1.000000" />
          <weight value="0" />
          <turnOffExtra value="false" />
          <disableBonnetCamera value="false" />
          <allowBonnetSlide value="true" />
        </Item>'''
slots=''
for key,sid,typ,title in SLOT:
    slots+=f'\n        <Item>\n          <slot>VMT_{typ}</slot>\n          <name>DSRE_SLOT_{sid}</name>\n        </Item>';L[f'DSRE_SLOT_{sid}']=title;out=[]
    if key=='TAIL':
        for c,t in TL:item(f'{M}_tl_{c}',f'DSRE_TL_{c.upper()}',typ,'chassis',['misc_c'],[]);L[f'DSRE_TL_{c.upper()}']='Rückleuchten '+t;out.append(t)
    elif key=='LIV':
        for k,(a,t,_) in enumerate(liveries.LIV):item(f'{M}_{a}',f'DSRE_{a.upper()}',typ,'chassis',[],[]);L[f'DSRE_{a.upper()}']=t;out.append(t)
    else:
        for k,p in ((k,p) for k,p in P.items() if p['slot']==key):
            nm=f'{M}_{k}';assert files[nm]['bone']==p['bone'],nm;lk=[]
            if p.get('split'):
                r=files[nm+'_r'];lk=[nm+'_r'];seen.add(nm+'_r');link+=f'\n        <Item>\n          <modelName>{nm}_r</modelName>\n          <bone>{r["bone"]}</bone>\n          <turnOffExtra value="false" />\n        </Item>'
            item(nm,f'DSRE_{k.upper()}',typ,p['bone'],[{'steeringwheel':'misc_p'}.get(h,h) for h in p['hide']],lk);L[f'DSRE_{k.upper()}']=p['label']
            w=p.get('woff');i=0 if key=='WING_L' else 1
            if w and w[i]:woff[key][len(out)]=w[i]
            out.append(p['label'])
    rows.append((sid,title,out))
assert set(files)<=seen,set(files)-seen;assert n<255,n;assert len({k.lower() for k in L})==len(L)
o=rd(tc);stats=re.search(r'<statMods>.*?</statMods>',o,re.S)[0];LI=re.search(r'<Lights>.*?</Lights>',o,re.S)[0];assert '<id value="214" />' in LI;LI=LI.replace('<id value="214" />',f'<id value="{LIGHT}" />')
open(dst+'/data/carcols.meta','w').write(f'''<?xml version="1.0" encoding="UTF-8"?>
<CVehicleModelInfoVarGlobal>
  <Kits>
    <Item>
      <kitName>{KIT}_{M}_modkit</kitName>
      <id value="{KIT}" />
      <kitType>MKT_SPECIAL</kitType>
      <visibleMods>{mods}
      </visibleMods>
      <linkMods>{link}
      </linkMods>
      {stats}
      <slotNames>{slots}
      </slotNames>
      <liveryNames />
    </Item>
  </Kits>
  {LI}
</CVehicleModelInfoVarGlobal>
''')
v=rd(src+'/levels/gta5/vehicles.meta')
for a,b in(('<vehicleMakeName>subarubrz','<vehicleMakeName>DINKA'),('<gameName>subarubrz','<gameName>DINKASRE'),('<handlingId>subarubrz','<handlingId>DINKASRE'),('<modelName>subarubrz','<modelName>'+M),('<txdName>subarubrz','<txdName>'+M),('<child>subarubrz','<child>'+M),
    ('AIRTUG_COVER_OFFSET_INFO','BANSHEE_COVER_OFFSET_INFO'),(' FLAG_EXTRAS_CONVERTIBLE',''),('vehicles_schaf_interior','vehicles_banshee_interior'),('VPT_BACK_PLATES','VPT_FRONT_AND_BACK_PLATES')):
    assert v.count(a)==1,a;v=v.replace(a,b)
open(dst+'/data/vehicles.meta','w').write(v)
h=rd(src+'/handling.meta');assert h.count('subarubrz')==1;open(dst+'/data/handling.meta','w').write(h.replace('subarubrz','DINKASRE').replace(' ="','="'))
c=rd(tv).replace('dkitsune',M);assert f'873_{M}_modkit' in c;c=c.replace(f'873_{M}_modkit',f'{KIT}_{M}_modkit').replace('<lightSettings value="214" />',f'<lightSettings value="{LIGHT}" />')
cols=re.search(r'<colors>\s*(.*?)\s*</colors>',c,re.S)[1];one=re.search(r'<Item>\s*<indices.*?</liveries>\s*</Item>',cols,re.S)[0]
c=c.replace(cols,'\n        '.join(re.sub(r'(char_array">)[^<]*',r'\g<1>'+' '.join(map(str,x)),one) for x in((64,0,0,0,0),(112,0,0,0,0),(0,0,4,0,0),(4,0,5,0,0),(27,0,0,0,0),(38,0,0,0,0),(55,0,0,0,0),(145,0,0,0,0))))
open(dst+'/data/carvariations.meta','w').write(c)
q=lambda s:"'"+s.replace("'","\\'")+"'"
open(dst+'/client/names.lua','w').write('-- Anzeigenamen fuer Fahrzeug, Tuning-Kategorien und Teile (erzeugt von tools/dinkasre/metas2.py)\nlocal labels = {\n'+''.join(f'    {k} = {q(t)},\n' for k,t in L.items())+'''}

CreateThread(function()
    for key, text in pairs(labels) do
        AddTextEntry(key, text)
    end
end)
''')
lt=lambda d:'{ '+', '.join(f'[{k}] = {x}' for k,x in d.items())+' }'
open(dst+'/client/wheels.lua','w').write(f'''-- Schiebt die Raeder passend zu den Kotfluegelverbreiterungen nach aussen (Meter je Seite).
-- Nutzt ihr schon ein Skript fuer Spurbreite, hier auf false stellen.
local ENABLED = true
local MODEL = `{M}`
local FRONT = {lt(woff['WING_L'])}  -- Slot 8
local REAR = {lt(woff['WING_R'])}  -- Slot 9
'''+'''local RANGE = 80.0

local base = {}

local function apply(veh)
    local front = FRONT[GetVehicleMod(veh, 8)] or 0.0
    local rear = REAR[GetVehicleMod(veh, 9)] or 0.0
    local known = base[veh]
    if not known then
        if front == 0.0 and rear == 0.0 then return end
        known = {}
        for wheel = 0, 3 do known[wheel] = GetVehicleWheelXOffset(veh, wheel) end
        base[veh] = known
    end
    for wheel = 0, 3 do
        local x = known[wheel]
        local add = wheel < 2 and front or rear
        local target = x + (x < 0.0 and -add or add)
        if math.abs(GetVehicleWheelXOffset(veh, wheel) - target) > 0.001 then
            SetVehicleWheelXOffset(veh, wheel, target)
        end
    end
end

CreateThread(function()
    while ENABLED do
        local origin = GetFinalRenderedCamCoord()
        for _, veh in ipairs(GetGamePool('CVehicle')) do
            if GetEntityModel(veh) == MODEL and #(GetEntityCoords(veh) - origin) < RANGE then
                apply(veh)
            end
        end
        for veh in pairs(base) do
            if not DoesEntityExist(veh) then base[veh] = nil end
        end
        Wait(500)
    end
end)
''')
json.dump(rows,open(R+'/out/slots.json','w'),ensure_ascii=False);print(n,'Teile,',len(link.split('<Item>'))-1,'verknuepft,',woff)
