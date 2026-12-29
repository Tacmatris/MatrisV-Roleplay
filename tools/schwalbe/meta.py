"""Schreibt die Metadateien (carcols aus der Teileliste in mods.py). Aufruf: python meta.py <resource-ordner>"""
import sys, os
import mods
KIT = 5157
E = mods.MODS


def carcols():
    x = ['<?xml version="1.0" encoding="UTF-8"?>', '<CVehicleModelInfoVarGlobal>', '  <Kits>', '    <Item>', f'      <kitName>{KIT}_schwalbe_modkit</kitName>', f'      <id value="{KIT}" />', '      <kitType>MKT_STANDARD</kitType>', '      <visibleMods>']
    for nm, lab, vmt, bone, off, _ in E:
        x += ['        <Item>', f'          <modelName>{nm}</modelName>', f'          <modShopLabel>{nm.upper()}</modShopLabel>', '          <linkedModels />']
        x += ['          <turnOffBones>'] + [f'            <Item>{b}</Item>' for b in off] + ['          </turnOffBones>'] if off else ['          <turnOffBones />']
        x += [f'          <type>VMT_{vmt}</type>', f'          <bone>{bone}</bone>', '          <collisionBone>chassis</collisionBone>', '          <cameraPos>VMCP_DEFAULT</cameraPos>', '          <audioApply value="1.000000" />', '          <weight value="2" />', '          <turnOffExtra value="false" />',
              '          <disableBonnetCamera value="false" />', '          <allowBonnetSlide value="true" />', '        </Item>']
    x += ['      </visibleMods>', '      <linkMods />', '      <statMods>']
    for t, vals in (('ENGINE', (25, 50, 75, 100)), ('BRAKES', (25, 50, 100)), ('GEARBOX', (25, 50, 100)), ('SUSPENSION', (5, 10, 15)), ('ARMOUR', (20, 40, 60, 80, 100))):
        for v in vals:
            x += ['        <Item>', '          <identifier />', f'          <modifier value="{v}" />', '          <audioApply value="1.000000" />', '          <weight value="5" />', f'          <type>VMT_{t}</type>', '        </Item>']
    for h, v in (('HORN_TRUCK', 1766676233), ('HORN_COP', 2904189469), ('HORN_CLOWN', 2543206147)):
        x += ['        <Item>', f'          <identifier>{h}</identifier>', f'          <modifier value="{v}" />', '          <audioApply value="1.000000" />', '          <weight value="0" />', '          <type>VMT_HORN</type>', '        </Item>']
    x += ['      </statMods>', '      <slotNames>']
    for s, l in SLOTS:
        x += ['        <Item>', f'          <slot>VMT_{s}</slot>', f'          <name>{l}</name>', '        </Item>']
    x += ['      </slotNames>', '      <liveryNames />', '    </Item>', '  </Kits>', '</CVehicleModelInfoVarGlobal>']
    return '\n'.join(x) + '\n'


SLOTS = [('BONNET', 'SCHW_SL_SEAT'), ('SPOILER', 'SCHW_SL_RACK'), ('BUMPER_F', 'SCHW_SL_FEND'), ('BUMPER_R', 'SCHW_SL_FLAP'), ('SKIRT', 'SCHW_SL_BAR'), ('CHASSIS', 'SCHW_SL_BAG'), ('GRILL', 'SCHW_SL_RING'), ('WING_L', 'SCHW_SL_MIR'), ('ROOF', 'SCHW_SL_WIND')]
SLOTN = ['Sitzbank', 'Gepaecktraeger', 'Kotfluegel vorn', 'Spritzlappen', 'Sturzbuegel', 'Packtaschen', 'Lampenring', 'Spiegel', 'Windschild']


def labels():
    u = lambda s: s.replace('aeck', 'äck').replace('fluegel', 'flügel').replace('buegel', 'bügel').replace('Hoecker', 'Höcker').replace('getoent', 'getönt').replace('weiss', 'weiß')
    x = ["-- erzeugt von tools/schwalbe/meta.py: Namen der Tuningteile", "AddTextEntry('SCHWALBE', 'Schwalbe KR51/1')", "AddTextEntry('SIMSON', 'Simson')"]
    x += [f"AddTextEntry('{n.upper()}', '{u(l)}')" for n, l, *_ in E]
    x += [f"AddTextEntry('{l}', '{u(n)}')" for (_, l), n in zip(SLOTS, SLOTN)]
    return '\n'.join(x) + '\n'


if __name__ == '__main__':
    R = sys.argv[1]
    os.makedirs(R + '/data', exist_ok=True); os.makedirs(R + '/client', exist_ok=True)
    open(R + '/data/carcols.meta', 'w').write(carcols())
    open(R + '/client/labels.lua', 'w', encoding='utf-8').write(labels())
