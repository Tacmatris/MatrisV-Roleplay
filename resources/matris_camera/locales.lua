Locales = {
    de = {
        title = 'Kamera', close = 'Schließen', reset = 'Zurücksetzen', locked = 'Vom Server festgelegt',
        enabled = 'Immersive Kamera', onFoot = 'Schulterkamera', shoulderAim = 'Über die Schulter zielen',
        firstPerson = 'Eigene Egoperspektive', vehicle = 'Fahrkamera', effects = 'Fahreffekte',
        off = 'Aus', soft = 'Sanft', normal = 'Normal', strong = 'Stark',
        distance = 'Abstand', fov = 'Sichtfeld', sensitivity = 'Umsehen im Fahrzeug', headBob = 'Kopfbewegung',
        invertY = 'Maus im Fahrzeug invertieren',
        key_shoulder = 'Kamera: Schulter wechseln', key_freelook = 'Kamera: frei umsehen (Ego)',
        key_leanLeft = 'Kamera: nach links lehnen (Ego)', key_leanRight = 'Kamera: nach rechts lehnen (Ego)',
        command = 'Kameraeinstellungen öffnen',
    },
    en = {
        title = 'Camera', close = 'Close', reset = 'Reset', locked = 'Set by the server',
        enabled = 'Immersive camera', onFoot = 'Shoulder camera', shoulderAim = 'Aim over the shoulder',
        firstPerson = 'Custom first person', vehicle = 'Driving camera', effects = 'Driving effects',
        off = 'Off', soft = 'Soft', normal = 'Normal', strong = 'Strong',
        distance = 'Distance', fov = 'Field of view', sensitivity = 'Look speed in vehicles', headBob = 'Head movement',
        invertY = 'Invert mouse in vehicles',
        key_shoulder = 'Camera: swap shoulder', key_freelook = 'Camera: free look (first person)',
        key_leanLeft = 'Camera: lean left (first person)', key_leanRight = 'Camera: lean right (first person)',
        command = 'Open camera settings',
    },
}

function L(key)
    local t = Locales[Config.Locale] or Locales.de
    return t[key] or key
end
