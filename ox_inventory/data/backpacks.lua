--[[
    RUCKSÄCKE & BASIS-SLOTS
    ===========================================================================
    * baseSlots  -> so viele Slots hat jeder Spieler OHNE Rucksack.
                    (überschreibt die Convar "inventory:slots" – die darf in der
                    server.cfg also stehen bleiben, sie wird ignoriert)
    * baseWeight -> Tragkraft ohne Rucksack in Gramm. nil = Convar "inventory:weight"
    * items      -> die Rucksack-Items (müssen in data/items.lua existieren!)
                      slots  = zusätzliche Slots
                      weight = zusätzliche Tragkraft in Gramm (5000 = 5 kg)

    Die Rucksäcke sind reine "Benutz-Items": Item benutzen = anlegen, nochmal
    benutzen = ablegen. Am Spieler ist nichts zu sehen. Es kann immer nur EIN
    Rucksack getragen werden.

    Regeln:
      * Ein angelegter Rucksack kann nicht verschoben / weitergegeben werden.
      * Ablegen geht nur, wenn alle Slots hinter den Basis-Slots leer sind und
        der Rest ins normale Gewichtslimit passt.
]]

return {
    baseSlots  = 10,
    baseWeight = nil,

    items = {
        backpack_small  = { slots = 10, weight = 0 },       -- +10 Slots
        backpack_medium = { slots = 25, weight = 5000 },    -- +25 Slots, +5 kg
        backpack_large  = { slots = 50, weight = 10000 },   -- +50 Slots, +10 kg
    },

    -- Texte (ox_lib Benachrichtigungen)
    messages = {
        equipped        = '%s angelegt: +%s Slots%s.',
        unequipped      = '%s abgelegt.',
        extraWeight     = ', +%s kg Tragkraft',
        alreadyWearing  = 'Du trägst bereits einen Rucksack. Lege ihn zuerst ab.',
        notEmpty        = 'Dein Rucksack ist nicht leer. Räume zuerst alle Slots ab Slot %s leer (auch der Rucksack selbst muss in den ersten %s Slots liegen).',
        tooHeavy        = 'Ohne Rucksack kannst du nur %s kg tragen. Du trägst zu viel.',
        cannotMove      = 'Du musst den Rucksack erst ablegen, bevor du ihn weitergeben kannst.',
        descriptionOn   = 'Angelegt: +%s Slots%s',
    },
}
