"""Schreibt die Metadateien der FiveM-Resource.  python metas.py resource_ordner"""
import os
import sys
import mods
from export import MODEL

UP = MODEL.upper()
KIT = 5152
LABEL = {"exh": "EXH", "seat": "SEAT"}

LIVERIES = [("Simson Türkis (Original)", "Simson Teal (Original)"), ("Rallye-Streifen", "Rally Stripes"), ("Startnummer 51", "Race Number 51"), ("Retro-Streifen", "Retro Stripes"),
            ("Werkssport", "Works Team"), ("StreetKing", "StreetKing"), ("Simson Schwarz", "Simson Black"), ("Ohne Dekor", "No Decals")]
# Slot -> Beschriftung im Tuningmenue
SLOTS = {"VMT_ROOF": ("Sitzbank", "Seat"), "VMT_BUMPER_F": ("Schutzbleche", "Fenders"), "VMT_BUMPER_R": ("Heck", "Rear"), "VMT_WING_R": ("Lenker", "Handlebar"), "VMT_GRILL": ("Scheinwerfer", "Headlight"),
         "VMT_WING_L": ("Spiegel", "Mirrors"), "VMT_BONNET": ("Zylinder", "Cylinder"), "VMT_SPOILER": ("Luftfilter", "Air Filter"), "VMT_SKIRT": ("Seitendeckel", "Side Covers"), "VMT_CHASSIS": ("Sturzbügel", "Crash Bars")}
SLOTKEY = lambda s: f"{UP}_SLOT_{s[4:]}"
# Primaer (Tank), Sekundaer (Schutzbleche, Seitendeckel), Perlglanz, Felgen, Sitzbank, Rahmen; der erste Satz entspricht den Fotos
COLORS = [(28, 0, 28, 156, 0, 0), (0, 0, 0, 156, 0, 0), (111, 0, 111, 156, 0, 0), (70, 0, 70, 156, 0, 0), (53, 0, 53, 156, 0, 0), (88, 0, 88, 156, 0, 0), (38, 0, 38, 156, 0, 0), (28, 28, 28, 156, 0, 0)]

VEH = f"""<?xml version="1.0" encoding="UTF-8"?>
<CVehicleModelInfo__InitDataList>
  <residentTxd>vehshare</residentTxd>
  <residentAnims />
  <InitDatas>
    <Item>
      <modelName>{MODEL}</modelName>
      <txdName>{MODEL}</txdName>
      <handlingId>{UP}</handlingId>
      <gameName>{UP}</gameName>
      <vehicleMakeName>SIMSON</vehicleMakeName>
      <expressionDictName>null</expressionDictName>
      <expressionName>null</expressionName>
      <animConvRoofDictName>null</animConvRoofDictName>
      <animConvRoofName>null</animConvRoofName>
      <animConvRoofWindowsAffected />
      <ptfxAssetName>null</ptfxAssetName>
      <audioNameHash>SANCHEZ</audioNameHash>
      <layout>LAYOUT_BIKE_DIRT</layout>
      <coverBoundOffsets>BIKE_COVER_OFFSET_INFO</coverBoundOffsets>
      <POVTuningInfo>SANCHEZ_POV_TUNING</POVTuningInfo>
      <explosionInfo>EXPLOSION_INFO_DEFAULT</explosionInfo>
      <scenarioLayout />
      <cameraName>FOLLOW_UPRIGHT_BIKE_CAMERA</cameraName>
      <aimCameraName>BIKE_AIM_CAMERA</aimCameraName>
      <bonnetCameraName>BIKE_SANCHEZ_POV_CAMERA</bonnetCameraName>
      <povCameraName>BIKE_SANCHEZ_POV_CAMERA</povCameraName>
      <FirstPersonDriveByIKOffset x="0.000000" y="-0.060000" z="0.000000" />
      <FirstPersonDriveByUnarmedIKOffset x="0.000000" y="0.000000" z="0.000000" />
      <FirstPersonProjectileDriveByIKOffset x="0.000000" y="0.000000" z="0.000000" />
      <FirstPersonProjectileDriveByPassengerIKOffset x="0.000000" y="0.000000" z="0.000000" />
      <FirstPersonDriveByLeftPassengerIKOffset x="0.000000" y="0.000000" z="0.000000" />
      <FirstPersonDriveByRightPassengerIKOffset x="0.000000" y="0.000000" z="0.000000" />
      <FirstPersonDriveByLeftPassengerUnarmedIKOffset x="0.000000" y="0.000000" z="0.000000" />
      <FirstPersonDriveByRightPassengerUnarmedIKOffset x="0.000000" y="0.000000" z="0.000000" />
      <FirstPersonMobilePhoneOffset x="0.155000" y="0.315000" z="0.520000" />
      <FirstPersonPassengerMobilePhoneOffset x="0.136000" y="0.223000" z="0.425000" />
      <PovCameraOffset x="0.000000" y="0.000000" z="0.000000" />
      <PovCameraVerticalAdjustmentForRollCage value="0.000000" />
      <PovPassengerCameraOffset x="0.000000" y="0.000000" z="0.000000" />
      <vfxInfoName>VFXVEHICLEINFO_MOTORBIKE_GENERIC</vfxInfoName>
      <shouldUseCinematicViewMode value="true" />
      <shouldCameraTransitionOnClimbUpDown value="false" />
      <shouldCameraIgnoreExiting value="false" />
      <AllowPretendOccupants value="false" />
      <AllowJoyriding value="true" />
      <AllowSundayDriving value="true" />
      <AllowBodyColorMapping value="true" />
      <wheelScale value="0.222300" />
      <wheelScaleRear value="0.222300" />
      <dirtLevelMin value="0.000000" />
      <dirtLevelMax value="0.550000" />
      <envEffScaleMin value="0.000000" />
      <envEffScaleMax value="1.000000" />
      <envEffScaleMin2 value="0.000000" />
      <envEffScaleMax2 value="1.000000" />
      <damageMapScale value="0.300000" />
      <damageOffsetScale value="0.500000" />
      <diffuseTint value="0x00FFFFFF" />
      <steerWheelMult value="0.450000" />
      <HDTextureDist value="5.000000" />
      <lodDistances content="float_array">
        12.000000
        28.000000
        60.000000
        120.000000
        500.000000
        500.000000
      </lodDistances>
      <minSeatHeight value="10" />
      <identicalModelSpawnDistance value="80" />
      <maxNumOfSameColor value="10" />
      <defaultBodyHealth value="1000.000000" />
      <pretendOccupantsScale value="1.000000" />
      <visibleSpawnDistScale value="1.000000" />
      <trackerPathWidth value="2.000000" />
      <weaponForceMult value="1.000000" />
      <frequency value="0" />
      <swankness>SWANKNESS_1</swankness>
      <maxNum value="0" />
      <flags>FLAG_NO_BOOT FLAG_HAS_LIVERY FLAG_IGNORE_ON_SIDE_CHECK FLAG_AVERAGE_CAR FLAG_HEADLIGHTS_USE_ACTUAL_BONE_POS</flags>
      <type>VEHICLE_TYPE_BIKE</type>
      <plateType>VPT_BACK_PLATES</plateType>
      <dashboardType>VDT_ZTYPE</dashboardType>
      <vehicleClass>VC_MOTORCYCLE</vehicleClass>
      <wheelType>VWT_BIKE</wheelType>
      <trailers />
      <additionalTrailers />
      <drivers />
      <extraIncludes />
      <doorsWithCollisionWhenClosed />
      <driveableDoors />
      <bumpersNeedToCollideWithMap value="false" />
      <needsRopeTexture value="false" />
      <requiredExtras>EXTRA_1</requiredExtras>
      <rewards />
      <cinematicPartCamera>
        <Item>WHEEL_REAR_LEFT_CAMERA</Item>
        <Item>WHEEL_REAR_RIGHT_CAMERA</Item>
      </cinematicPartCamera>
      <NmBraceOverrideSet>Bike</NmBraceOverrideSet>
      <buoyancySphereOffset x="0.000000" y="0.000000" z="0.000000" />
      <buoyancySphereSizeScale value="1.000000" />
      <pOverrideRagdollThreshold type="NULL" />
      <firstPersonDrivebyData>
        <Item>BIKE_SANCHEZ_FRONT</Item>
        <Item>BIKE_DAEMON_REAR</Item>
      </firstPersonDrivebyData>
    </Item>
  </InitDatas>
  <txdRelationships />
</CVehicleModelInfo__InitDataList>
"""

H = [("fMass", 125), ("fInitialDragCoeff", 14), ("fPercentSubmerged", 95), ("vecCentreOfMassOffset", (0, .02, -.14)), ("vecInertiaMultiplier", (1, 1.2, 1.4)), ("fDriveBiasFront", 0), ("nInitialDriveGears", "4"),
     ("fInitialDriveForce", .165), ("fDriveInertia", 1), ("fClutchChangeRateScaleUpShift", 1.6), ("fClutchChangeRateScaleDownShift", 1.6), ("fInitialDriveMaxFlatVel", 80), ("fBrakeForce", .5), ("fBrakeBiasFront", .6),
     ("fHandBrakeForce", .9), ("fSteeringLock", 38), ("fTractionCurveMax", 1.85), ("fTractionCurveMin", 1.7), ("fTractionCurveLateral", 21.5), ("fTractionSpringDeltaMax", .06), ("fLowSpeedTractionLossMult", 0),
     ("fCamberStiffnesss", .1), ("fTractionBiasFront", .47), ("fTractionLossMult", .8), ("fSuspensionForce", 5.5), ("fSuspensionCompDamp", 2), ("fSuspensionReboundDamp", 3.8), ("fSuspensionUpperLimit", .09),
     ("fSuspensionLowerLimit", -.09), ("fSuspensionRaise", 0), ("fSuspensionBiasFront", .5), ("fAntiRollBarForce", 0), ("fAntiRollBarBiasFront", 0), ("fRollCentreHeightFront", .2), ("fRollCentreHeightRear", .22),
     ("fCollisionDamageMult", .5), ("fWeaponDamageMult", 1), ("fDeformationDamageMult", .5), ("fEngineDamageMult", 1.3), ("fPetrolTankVolume", 9.5), ("fOilVolume", 2), ("fSeatOffsetDistX", 0), ("fSeatOffsetDistY", 0),
     ("fSeatOffsetDistZ", 0), ("nMonetaryValue", "2500")]
HB = [("fLeanFwdCOMMult", 0), ("fLeanFwdForceMult", 9), ("fLeanBakCOMMult", 0), ("fLeanBakForceMult", 11), ("fMaxBankAngle", 40), ("fFullAnimAngle", 38), ("fDesLeanReturnFrac", .18), ("fStickLeanMult", 1),
      ("fBrakingStabilityMult", -1), ("fInAirSteerMult", -2.5), ("fWheelieBalancePoint", 10), ("fStoppieBalancePoint", -10), ("fWheelieSteerMult", -.5), ("fRearBalanceMult", 65), ("fFrontBalanceMult", 85),
      ("fBikeGroundSideFrictionMult", 1.4), ("fBikeWheelGroundSideFrictionMult", 1.1), ("fBikeOnStandLeanAngle", -10), ("fBikeOnStandSteerAngle", .3), ("fJumpForce", 0)]


def field(n, v, ind):
    if isinstance(v, tuple):
        return f'{ind}<{n} x="{v[0]:.6f}" y="{v[1]:.6f}" z="{v[2]:.6f}" />'
    return f'{ind}<{n} value="{v}" />' if isinstance(v, str) else f'{ind}<{n} value="{v:.6f}" />'


def handling():
    a = "\n".join(field(n, v, " "*6) for n, v in H)
    b = "\n".join(field(n, v, " "*10) for n, v in HB)
    return f"""<?xml version="1.0" encoding="UTF-8"?>
<CHandlingDataMgr>
  <HandlingData>
    <Item type="CHandlingData">
      <handlingName>{UP}</handlingName>
{a}
      <strModelFlags>440010</strModelFlags>
      <strHandlingFlags>1</strHandlingFlags>
      <strDamageFlags>20</strDamageFlags>
      <AIHandling>AVERAGE</AIHandling>
      <SubHandlingData>
        <Item type="CBikeHandlingData">
{b}
        </Item>
        <Item type="NULL" />
        <Item type="NULL" />
      </SubHandlingData>
    </Item>
  </HandlingData>
</CHandlingDataMgr>
"""


def variations():
    c = "\n".join(f"""        <Item>
          <indices content="char_array">
            {a}
            {b}
            {p}
            {w}
            {i}
            {d}
          </indices>
          <liveries>
""" + "\n".join(f'            <Item value="{str(i == 0).lower()}" />' for i in range(8)) + """
          </liveries>
        </Item>""" for a, b, p, w, i, d in COLORS)
    return f"""<?xml version="1.0" encoding="UTF-8"?>
<CVehicleModelInfoVariation>
  <variationData>
    <Item>
      <modelName>{MODEL}</modelName>
      <colors>
{c}
      </colors>
      <kits>
        <Item>{KIT}_{MODEL}_modkit</Item>
      </kits>
      <windowsWithExposedEdges />
      <plateProbabilities>
        <Probabilities>
          <Item>
            <Name>Standard White</Name>
            <Value value="100" />
          </Item>
        </Probabilities>
      </plateProbabilities>
      <lightSettings value="1" />
      <sirenSettings value="0" />
    </Item>
  </variationData>
</CVehicleModelInfoVariation>
"""


def carcols():
    o = []
    for n, (slot, _, off, bone, *_r) in mods.MODS.items():
        off = list(off) + (["exhaust"] if slot == "VMT_EXHAUST" else [])
        t = "\n            <turnOffBones>\n" + "".join(f"              <Item>{x}</Item>\n" for x in off) + "            </turnOffBones>" if off else "\n            <turnOffBones />"
        o.append(f"""          <Item>
            <modelName>{MODEL}_{n}</modelName>
            <modShopLabel>{UP}_{n.upper()}</modShopLabel>
            <linkedModels />{t}
            <type>{slot}</type>
            <bone>{bone}</bone>
            <collisionBone>chassis</collisionBone>
            <cameraPos>VMCP_DEFAULT</cameraPos>
            <audioApply value="1.000000" />
            <weight value="{2 if slot in ("VMT_CHASSIS", "VMT_BUMPER_R") else 0}" />
            <turnOffExtra value="false" />
            <disableBonnetCamera value="false" />
            <allowBonnetSlide value="true" />
          </Item>""")
    st = []
    for typ, vals, w in (("VMT_ENGINE", (50, 100, 200, 300), 5), ("VMT_BRAKES", (25, 65, 100), 1), ("VMT_GEARBOX", (25, 50, 100), 1), ("VMT_SUSPENSION", (10, 20, 30), 1), ("VMT_ARMOUR", (20, 40, 60, 80, 100), 3)):
        for v in vals:
            st.append(f"""          <Item>
            <identifier />
            <modifier value="{v}" />
            <audioApply value="1.000000" />
            <weight value="{w}" />
            <type>{typ}</type>
          </Item>""")
    sl = "\n".join(f"        <Item>\n          <slot>{s}</slot>\n          <name>{SLOTKEY(s)}</name>\n        </Item>" for s in SLOTS)
    lv = "\n".join(f"        <Item>{UP}_LIV{i+1}</Item>" for i in range(len(LIVERIES)))
    nl = "\n"
    return f"""<?xml version="1.0" encoding="UTF-8"?>
<CVehicleModelInfoVarGlobal>
  <Kits>
    <Item>
      <kitName>{KIT}_{MODEL}_modkit</kitName>
      <id value="{KIT}" />
      <kitType>MKT_STANDARD</kitType>
      <visibleMods>
{nl.join(o).replace("          <", "        <", 0)}
      </visibleMods>
      <linkMods />
      <statMods>
{nl.join(st)}
      </statMods>
      <slotNames>
{sl}
      </slotNames>
      <liveryNames>
{lv}
      </liveryNames>
    </Item>
  </Kits>
  <Lights />
</CVehicleModelInfoVarGlobal>
"""


def labels():
    r = [(UP, "StreetKing", "StreetKing"), ("SIMSON", "Simson", "Simson")]
    r += [(f"{UP}_{n.upper()}", m[4], m[5]) for n, m in mods.MODS.items()]
    r += [(SLOTKEY(s), a, b) for s, (a, b) in SLOTS.items()]
    r += [(f"{UP}_LIV{i+1}", a, b) for i, (a, b) in enumerate(LIVERIES)]
    w = max(len(k) for k, *_ in r)
    body = "\n".join(f"    {{ {(chr(39) + k + chr(39) + ','):<{w+3}} '{a}', '{b}' }}," for k, a, b in r)
    return f"""-- Anzeigenamen fuer Fahrzeug, Tuningteile und Lackierungen (erzeugt von tools/streetking/metas.py)
local LANG = 'de' -- 'de' oder 'en'

local labels = {{
{body}
}}

CreateThread(function()
    for _, l in ipairs(labels) do
        AddTextEntry(l[1], LANG == 'en' and l[3] or l[2])
    end
end)
"""


MANIFEST = f"""fx_version 'cerulean'
game 'gta5'

name '{MODEL}'
description 'StreetKing: Simson S51 als Addon-Motorrad mit Tuningteilen und Helm als Extra'
version '1.0.0'

files {{
    'data/vehicles.meta',
    'data/handling.meta',
    'data/carvariations.meta',
    'data/carcols.meta',
    'html/dials.html',
    'html/dials.png',
}}

data_file 'HANDLING_FILE' 'data/handling.meta'
data_file 'VEHICLE_METADATA_FILE' 'data/vehicles.meta'
data_file 'CARCOLS_FILE' 'data/carcols.meta'
data_file 'VEHICLE_VARIATION_FILE' 'data/carvariations.meta'

client_scripts {{
    'client/names.lua',
    'client/dials.lua',
    'client/paint.lua',
    'client/helm.lua',
}}

server_script 'server/paint.lua'
"""

if __name__ == "__main__":
    R = sys.argv[1]
    for d in ("data", "client", "stream"):
        os.makedirs(f"{R}/{d}", exist_ok=True)
    for f, t in (("data/vehicles.meta", VEH), ("data/handling.meta", handling()), ("data/carvariations.meta", variations()), ("data/carcols.meta", carcols()), ("client/names.lua", labels()), ("fxmanifest.lua", MANIFEST)):
        open(f"{R}/{f}", "w", encoding="utf-8", newline="\n").write(t)
