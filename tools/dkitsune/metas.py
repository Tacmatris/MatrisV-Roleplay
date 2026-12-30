"""Erzeugt die Metadateien aus den Original-Metas.  metas.py ORIG_DATA LIGHTS_VORLAGE ZIEL"""
import re,sys
src,lights,dst=sys.argv[1:4];M='dkitsune';KIT=873;LIGHT=214
rd=lambda p:open(p,encoding='utf-8-sig').read()
COL=[('white','WEISS'),('cyan','CYAN'),('yellow','GELB'),('pink','PINK'),('purple','LILA'),('blue','BLAU')]
# vehicles.meta
v=rd(src+'/levels/gta5/vehicles.meta')
for a,b in(('<modelName>brzrbv3','<modelName>'+M),('<txdName>brzrbv3','<txdName>'+M),('<handlingId>BRZV3','<handlingId>DKITSUNE'),('<gameName>brzrbv3','<gameName>DKITSUNE'),
           ('<vehicleMakeName>Subaru','<vehicleMakeName>DINKA'),('AIRTUG_COVER_OFFSET_INFO','BANSHEE_COVER_OFFSET_INFO'),('<child>brzrbv3','<child>'+M)):
    assert v.count(a)==1,a;v=v.replace(a,b)
open(dst+'/vehicles.meta','w').write(v)
h=rd(src+'/handling.meta');assert h.count('BRZV3')==1;open(dst+'/handling.meta','w').write(h.replace('BRZV3','DKITSUNE'))
c=rd(src+'/carvariations.meta').replace('brzrbv3',M).replace('0_default_modkit',f'{KIT}_{M}_modkit').replace('<lightSettings value="0" />',f'<lightSettings value="{LIGHT}" />')
m=re.search(r'<colors>\s*(<Item>.*?</Item>)\s*</colors>',c,re.S);one=m[1] # nur ein Farbeintrag im Original -> mehrere Serienfarben
ind=lambda p,s,l:re.sub(r'(<indices content="char_array">)[\d\s]*',r'\g<1>'+' '.join(map(str,(p,s,l,0,0))),one)
c=c.replace(one,'\n        '.join(ind(*x) for x in((112,0,0),(0,0,4),(4,0,5),(27,0,0),(64,0,0),(88,0,0))))
open(dst+'/carvariations.meta','w').write(c)
# carcols.meta: eigenes Kit statt 0_default_modkit (das wuerde den Standard-Kit aller Fahrzeuge ueberschreiben)
o=rd(src+'/carcols.meta');stats=re.search(r'<statMods>.*?</statMods>',o,re.S)[0]
mods=''.join(f'''
        <Item>
          <modelName>{M}_tl_{c}</modelName>
          <modShopLabel>DKITSUNE_TL_{l}</modShopLabel>
          <linkedModels />
          <turnOffBones>
            <Item>misc_a</Item>
          </turnOffBones>
          <type>VMT_BUMPER_R</type>
          <bone>chassis</bone>
          <collisionBone>chassis</collisionBone>
          <cameraPos>VMCP_DEFAULT</cameraPos>
          <audioApply value="1.000000" />
          <weight value="0" />
          <turnOffExtra value="false" />
          <disableBonnetCamera value="false" />
          <allowBonnetSlide value="true" />
        </Item>''' for c,l in COL)
L=re.search(r'<Lights>.*?</Lights>',rd(lights),re.S)[0];L=re.sub(r'(<Lights>\s*<Item>\s*<id value=")\d+',r'\g<1>%d'%LIGHT,L)
def zero(tag,keys):
    global L
    m=re.search(rf'<{tag}>.*?</{tag}>',L,re.S);b=m[0]
    for k in keys:b=re.sub(rf'<{k} value="[^"]*"',f'<{k} value="0.000000"',b)
    L=L.replace(m[0],b)
# rotes Standard-Bodenlicht und rote Lichtpunkte aus: das farbige Licht zeichnet client/taillights.lua
zero('tailLight',['intensity']);zero('tailLightCorona',['size','size_far','intensity','intensity_far']);zero('tailLightMiddleCorona',['size','size_far','intensity','intensity_far'])
open(dst+'/carcols.meta','w').write(f'''<?xml version="1.0" encoding="UTF-8"?>
<CVehicleModelInfoVarGlobal>
  <Kits>
    <Item>
      <kitName>{KIT}_{M}_modkit</kitName>
      <id value="{KIT}" />
      <kitType>MKT_SPECIAL</kitType>
      <visibleMods>{mods}
      </visibleMods>
      <linkMods />
      {stats}
      <slotNames>
        <Item>
          <slot>VMT_BUMPER_R</slot>
          <name>DKITSUNE_SLOT_TL</name>
        </Item>
      </slotNames>
      <liveryNames>
        <Item>DKITSUNE_LIV1</Item>
        <Item>DKITSUNE_LIV2</Item>
      </liveryNames>
    </Item>
  </Kits>
  {L}
</CVehicleModelInfoVarGlobal>
''')
