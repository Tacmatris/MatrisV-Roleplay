--[[
    rm_archives :: config.lua
    Archive & Chroniken: Tagebuecher (Item document_journal), Memoiren-Druck (document_memoir), Lesesaal,
    amtliche Register (Chronik, Protokoll, Register, versiegelt), Hinterlegung von Dokumenten, beglaubigte Abschriften,
    Echtheitspruefung. Betraege in CENT. Koordinaten sind Richtwerte.
]]
Config = {}

Config.Debug = false
Config.UseTarget = 'auto'
Config.Radius = 2.0
Config.Job = 'state_archive'
Config.AskTimeoutMs = 25000
Config.NearbyRadius = 6.0

Config.Archives = {
    { id = 'saint_denis', label = 'Staatsarchiv Saint Denis', city = 'saint_denis', coords = vector3(2716.8, -1229.3, 50.4), shop = true, blip = true },
    { id = 'valentine',   label = 'Stadtarchiv Valentine',    city = 'valentine',   coords = vector3(-247.6, 768.5, 118.1), shop = true, blip = true },
    { id = 'blackwater',  label = 'Stadtarchiv Blackwater',   city = 'blackwater',  coords = vector3(-798.4, -1199.6, 44.0), shop = false, blip = false },
}

Config.Shop = { { item = 'document_journal', price = 300 } }

Config.Journal = {
    Item = 'document_journal',
    TitleMax = 48,
    PageMax = 1500,
    MaxPages = 40,
    WriteCooldownMs = 1500,
}

Config.Memoir = {
    Item = 'document_memoir',
    PricePerCopy = 1500,      -- an die Archivkasse
    MaxCopies = 10,           -- je Druckauftrag
    MinPages = 3,
    LibraryCopy = true,       -- ein Exemplar kommt in den Lesesaal (fuer alle lesbar)
    PrintCooldownMin = 60,
}

Config.Records = {
    Categories = {
        chronicle = { label = 'Chronik' },
        protocol  = { label = 'Protokoll' },
        record    = { label = 'Register' },
        sealed    = { label = 'Versiegelt', sealed = true },
    },
    WriteCap = 'archive.write_official',
    SealedCap = 'archive.read_sealed',
    TitleMax = 80,
    BodyMax = 4000,
    PageSize = 25,
    GrantMinutes = 30,        -- nach Gegenzeichnung so lange lesbar
}

Config.Deposit = {
    Fee = 200,
    MaxPerCid = 12,
    -- Nur gesiegelte Dokumente (rm_doc) und diese Items duerfen hinterlegt werden
    ExtraItems = { document_journal = true, document_memoir = true },
}

Config.Copy = {
    Cap = 'archive.certify',
    Item = 'document_certified_copy',
    Fee = 400,
}

Config.Verify = { CooldownMs = 4000 }

Config.Blip = { Archive = 'blip_post_office' }   -- bei Bedarf anpassen
