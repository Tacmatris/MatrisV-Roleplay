Config = {}

--[[
    WICHTIG: Discord-Webhooks gehören NICHT in diese Datei. config.lua wird an jeden
    Client ausgeliefert, ein Webhook hier wäre öffentlich. Dafür gibt es server/webhook.lua.
]]

Config.Command    = 'photomode'
Config.DefaultKey = 'F9'          -- Spieler können die Taste in den GTA-Einstellungen ändern
Config.ServerName = 'MatrisV Roleplay'

-- Wer darf Staff-Funktionen nutzen (Freeze-Filter, Contest, Cooldown-Override)?
-- Alternativ per ACE: add_ace group.admin photomode.staff allow
Config.StaffGroups = { admin = true, superadmin = true, mod = true }

---------------------------------------------------------------------------
-- Zeitstopp
---------------------------------------------------------------------------
Config.Freeze = {
    TimeScale    = 0.0,    -- 0.0 = Minimum. Die Engine läuft auch dann minimal weiter, daher HoldEntities.
    HoldEntities = true,   -- Peds/Fahrzeuge zusätzlich auf ihrer Position festhalten
    HoldRadius   = 150.0,  -- Meter um den Spieler
    StepMs       = 80,     -- Länge eines Einzelschritts ("Zeit +")
    AllowLive    = false,  -- true | false | 'staff': Zeit im Fotomodus weiterlaufen lassen
}

---------------------------------------------------------------------------
-- Schutz und Anti-Combat-Log
---------------------------------------------------------------------------
Config.Protection = {
    -- 'passive'   = unverwundbar und ohne Kollision, solange der Modus läuft
    -- 'exitOnHit' = verwundbar, der erste Treffer beendet den Fotomodus sofort
    Mode             = 'passive',
    AllowInVehicle   = true,
    AllowAsPassenger = false,  -- der Fahrer fährt sonst mit einem unverwundbaren Beifahrer weiter
    AllowPassengers  = false,  -- Fahrer mit Insassen? Deren Fahrzeug stünde dann still
    MaxDuration      = 900,    -- Sekunden, 0 = unbegrenzt
}

Config.Combat = {
    Cooldown        = 15,      -- Sekunden nach Schuss, Schaden oder Explosion
    ShotRadius      = 100.0,   -- Schüsse ohne Treffer zählen nur, wenn ein anderer Spieler so nah ist (0 = nie)
    ExplosionRadius = 30.0,    -- Spieler in diesem Umkreis einer Explosion gelten als "im Kampf"
    StaffBypass     = true,
}

---------------------------------------------------------------------------
-- Darstellung für andere Spieler
---------------------------------------------------------------------------
Config.Remote = {
    TextDistance = 15.0,
    PoseDistance = 60.0,
    Text         = 'Im Fotomodus',
    Pose         = 'tpose',    -- Schlüssel aus Config.Poses oder false (keine Pose)
}

Config.Poses = {
    tpose    = { dict = 'mp_sleep',                        name = 'bind_pose_180' },
    tposeAlt = { dict = 'missfam5_yoga',                   name = 'a2_pose' },
    idle     = { dict = 'anim@heists@heist_corona@team_idles@male_a', name = 'idle' },
    arms     = { dict = 'amb@world_human_hang_out_street@female_arms_crossed@idle_a', name = 'idle_a' },
}

---------------------------------------------------------------------------
-- Kamera
---------------------------------------------------------------------------
Config.Camera = {
    Radius          = 18.0,    -- maximaler Abstand zum Spieler
    MinFov          = 8.0,
    MaxFov          = 100.0,
    Speed           = 2.5,     -- Meter pro Sekunde
    FastFactor      = 3.5,
    MouseSpeed      = 7.0,
    WallDistance    = 0.25,    -- Mindestabstand zu Wänden
    CollisionFlags  = 1 + 16,  -- 1 = Welt, 16 = Objekte (2 = Fahrzeuge, 4/8 = Peds)
    BlockInteriors  = true,    -- fremde Interiors sperren
    TargetRange     = 60.0,    -- Reichweite der Zielerfassung
}

-- Die Leertaste kann nur eine Aufgabe haben: 'shutter' (Auslösen, Höhe über Q/E und Strg)
-- oder 'up' (Kamera hoch, Auslösen nur mit Enter).
Config.SpaceAction = 'shutter'

-- Tasten im Fotomodus. Es gilt die Position auf der Tastatur (KeyboardEvent.code):
-- https://developer.mozilla.org/docs/Web/API/UI_Events/Keyboard_event_code_values
-- Alle anderen Tasten sind gesperrt, solange der Fotomodus offen ist.
Config.Controls = {
    forward  = 'KeyW', back = 'KeyS', left = 'KeyA', right = 'KeyD',
    up       = 'KeyE', down = 'KeyQ',
    downAlt  = 'ControlLeft', space = 'Space',
    fast     = 'ShiftLeft',
    shutter  = 'Enter',
    rollL    = 'ArrowLeft', rollR = 'ArrowRight',
    cursor   = 'Tab',
    hide     = 'KeyH',
    focus    = 'KeyF',
    select   = 'KeyG',   -- Freeze-Filter
    keyframe = 'KeyK',
    clip     = 'KeyL',
    exit     = 'Escape',
}

---------------------------------------------------------------------------
-- Smart-Blur
---------------------------------------------------------------------------
Config.SmartBlur = {
    MinSpeed = 60.0,   -- km/h, ab hier wirkt der Smart-Blur, wenn er im Menü eingeschaltet wird
    MaxSpeed = 220.0,  -- km/h für volle Stärke
    Radius   = 60.0,
}

---------------------------------------------------------------------------
-- Zeit, Wetter, Filter
---------------------------------------------------------------------------
Config.World = {
    LerpSeconds = 2.5,
    Weather = {
        { id = 'EXTRASUNNY', label = 'Sonnig' },   { id = 'CLEAR',     label = 'Klar' },
        { id = 'CLOUDS',     label = 'Wolkig' },   { id = 'OVERCAST',  label = 'Bedeckt' },
        { id = 'SMOG',       label = 'Smog' },     { id = 'FOGGY',     label = 'Nebel' },
        { id = 'CLEARING',   label = 'Aufklarend' }, { id = 'RAIN',    label = 'Regen' },
        { id = 'THUNDER',    label = 'Gewitter' }, { id = 'SNOWLIGHT', label = 'Leichter Schnee' },
        { id = 'XMAS',       label = 'Schnee' },   { id = 'HALLOWEEN', label = 'Halloween' },
    },
    -- Namen, die der Spiel-Build nicht kennt, werden automatisch ausgeblendet.
    Timecycles = {
        { id = 'NG_filmic01',       label = 'Filmic 1' },
        { id = 'NG_filmic04',       label = 'Filmic 2' },
        { id = 'NG_filmic09',       label = 'Filmic 3' },
        { id = 'NG_filmic14',       label = 'Filmic 4' },
        { id = 'NG_filmic19',       label = 'Filmic 5' },
        { id = 'NG_filmnoir_BW01',  label = 'Film Noir' },
        { id = 'NG_filmnoir_BW02',  label = 'Film Noir hart' },
        { id = 'cinema',            label = 'Kino' },
        { id = 'BloomMid',          label = 'Bloom' },
        { id = 'phone_cam2',        label = 'Snapmatic 2' },
        { id = 'phone_cam5',        label = 'Snapmatic 5' },
        { id = 'phone_cam9',        label = 'Snapmatic 9' },
        { id = 'spectator5',        label = 'Klar' },
        { id = 'heliGunCam',        label = 'Überwachung' },
        { id = 'WATER_lab',         label = 'Kühl' },
    },
}

Config.Expressions = {
    { id = 'mood_normal_1',   label = 'Neutral' },   { id = 'mood_happy_1',    label = 'Fröhlich' },
    { id = 'mood_angry_1',    label = 'Wütend' },    { id = 'mood_stressed_1', label = 'Angespannt' },
    { id = 'mood_injured_1',  label = 'Verletzt' },  { id = 'mood_sulk_1',     label = 'Beleidigt' },
    { id = 'mood_aiming_1',   label = 'Fokussiert' },{ id = 'mood_drunk_1',    label = 'Betrunken' },
    { id = 'mood_talking_1',  label = 'Sprechend' },
}

---------------------------------------------------------------------------
-- Aufnahme und Export
---------------------------------------------------------------------------
Config.Capture = {
    ScreenshotResource = 'screenshot-basic',
    SettleFrames       = 6,      -- Frames zwischen Kamerawechsel und Auslösung (Burst)
    StrobeFactor       = 6.0,    -- Helligkeitsfaktor des Blitzes
    Quality            = 0.92,   -- JPEG-Qualität des fertigen Fotos
    MaxWidth           = 2560,   -- größere Bilder werden verkleinert
}

Config.Upload = {
    Cooldown       = 5,                 -- Sekunden zwischen zwei Uploads pro Spieler, weitere Fotos warten
    MaxImageBytes  = 6 * 1024 * 1024,   -- pro Bild
    MaxImages      = 3,
    MaxWidth       = 1920,              -- Breite des Bildes für Discord
    TargetBytes    = 700 * 1024,        -- Zielgröße pro Bild, die Qualität passt sich an
    BytesPerSecond = 100000,            -- mehr erlaubt FiveM nicht, sonst wirft der Server den Spieler raus
}

Config.Privacy = {
    -- 'player' = Spieler wählt selbst | 'name' = immer nur Name | 'full' = immer Zone, Uhrzeit, Koordinaten
    Mode    = 'player',
    Default = 'name',
}

Config.Contest = {
    IdPrefix = 'PM',            -- ergibt z. B. #PM-042
    Announce = true,            -- Start und Ende serverweit ankündigen
    DefaultTag = 'MatrisVFoto',
}

-- Hinweis im Countdown der Kamerafahrt
Config.Clip = {
    Countdown = 3,
    Recorders = {
        { id = 'shadowplay', label = 'ShadowPlay', hotkey = 'Alt+F9' },
        { id = 'obs',        label = 'OBS',        hotkey = 'eigener Hotkey' },
        { id = 'medal',      label = 'Medal',      hotkey = 'F8' },
    },
}

---------------------------------------------------------------------------
-- Startwerte der Regler
---------------------------------------------------------------------------
Config.Defaults = {
    -- Kamera
    dof = false, dofStrength = 0.6, dofDist = 4.0, focusLock = false,
    shake = false, shakeAmt = 0.35, dolly = false, orbit = false, orbitSpeed = 12.0,
    camSpeed = 1.0, burst = false, autoTrigger = false,
    -- Welt
    freeze = 'full', timeOn = false, hour = 12.0, weather = '', timecycle = '', tcStrength = 0.8,
    -- Szene
    hideSelf = false, hideVehicle = false, expression = '', headlights = false, neon = false, plateBlur = false,
    muzzle = 'game', muzzleSize = 1.0, muzzlePos = 0.0, -- Mündungsfeuer: 'game' (wie im Moment), 'on', 'off'
    -- Look (NUI-Shader)
    exposure = 0, brightness = 0, contrast = 0, saturation = 0, aeLock = false,
    splitAmt = 0, splitShadow = '#1d4e6b', splitLight = '#e0a15a',
    -- Linse (NUI-Shader)
    vignette = 0, bokeh = 0, grain = 0, halation = 0, chroma = 0, flare = 0, flareColor = '#7fb4ff',
    tilt = 0, tiltPos = 0.5, tiltWidth = 0.25, tiltAngle = 0,
    smartBlur = false, motion = 0, -- Unschärfe ist beim Start immer aus und wird im Menü eingestellt
    motionMode = 'background',
    -- Vorschau
    guide = 'none', safeZone = false, peaking = false, zebra = false, livePreview = true,
    -- Rahmen
    frame = 'none', watermark = true, stamp = false, sound = true, autoUpload = true, privacy = 'name',
}

---------------------------------------------------------------------------
-- Anbindung an andere Resources (läuft auf dem Client)
---------------------------------------------------------------------------
Config.Hooks = {
    -- false zurückgeben, um den Start zu verhindern (zweiter Wert = Meldung)
    canEnter = function()
        if IsPedCuffed(PlayerPedId()) then return false, 'Gefesselt ist kein Fotomodus möglich.' end
        return true
    end,

    -- HUD, Wetter-Sync usw. pausieren
    onEnter = function()
        -- TriggerEvent('qb-weathersync:client:DisableSync')
        -- TriggerEvent('cd_easytime:PauseSync', true)
        -- exports['dein_hud']:setVisible(false)
    end,

    onExit = function()
        -- TriggerEvent('qb-weathersync:client:EnableSync')
        -- TriggerEvent('cd_easytime:PauseSync', false)
        -- exports['dein_hud']:setVisible(true)
    end,
}

---------------------------------------------------------------------------
-- Meldungen
---------------------------------------------------------------------------
Config.Text = {
    combat      = 'Du warst gerade in einen Kampf verwickelt. Fotomodus in %d s verfügbar.',
    dead        = 'Fotomodus ist gerade nicht möglich.',
    passenger   = 'Als Beifahrer ist der Fotomodus nicht verfügbar.',
    passengers  = 'Mit Insassen im Fahrzeug ist der Fotomodus nicht verfügbar.',
    vehicle     = 'Im Fahrzeug ist der Fotomodus nicht verfügbar.',
    hit         = 'Du wurdest getroffen. Fotomodus beendet.',
    noServer    = 'Der Server hat nicht geantwortet. Fotomodus beendet.',
    noUi        = 'Die Oberfläche hat nicht geantwortet. Fotomodus beendet.',
    tooFast     = 'Bitte einen Moment warten.',
    timeout     = 'Maximale Dauer erreicht. Fotomodus beendet.',
    moved       = 'Deine Figur wurde bewegt. Fotomodus beendet.',
    kicked      = 'Ein Teammitglied hat den Fotomodus beendet.',
    noPerm      = 'Dafür fehlt dir die Berechtigung.',
    uploadWait  = 'Nächster Upload in %d s möglich.',
    uploadOff   = 'Der Galerie-Upload ist auf diesem Server nicht eingerichtet.',
    uploadFail  = 'Upload fehlgeschlagen. Das Foto bleibt in deiner Ablage.',
    uploadBad   = 'Das Bild wurde vom Server abgelehnt.',
    uploadDone  = 'In der Galerie veröffentlicht: %s',
    pathBlocked = 'Zwischen zwei Keyframes liegt eine Wand. Setze einen Zwischenpunkt.',
    pathShort   = 'Für eine Kamerafahrt brauchst du mindestens zwei Keyframes.',
    noTarget    = 'Kein Ziel im Fadenkreuz.',
    noGun       = 'Dafür muss deine Figur eine Schusswaffe in der Hand halten.',
    noControl   = 'Dieses Fahrzeug wird von einem anderen Spieler gesteuert.',
    contestOn   = 'Fotowettbewerb gestartet: #%s. Poste dein Bild über den Fotomodus!',
    contestOff  = 'Der Fotowettbewerb #%s ist beendet.',
    voteOk      = 'Deine Stimme für %s wurde gezählt.',
    voteTwice   = 'Du hast in diesem Wettbewerb bereits für %s gestimmt.',
    voteSelf    = 'Für dein eigenes Foto kannst du nicht stimmen.',
    voteUnknown = 'Dieses Foto nimmt nicht am laufenden Wettbewerb teil.',
    voteNone    = 'Aktuell läuft kein Fotowettbewerb.',
}
