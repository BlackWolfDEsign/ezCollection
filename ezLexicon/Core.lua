local ADDON, ns = ...
local Core = ezCore
local L = ns.L

--[[
    ezLexicon (22.12.2026): das Lexikon als eigenes Modul (Leitlinie 13; Nutzer: „wenn ein extra modul sinnvoll ist, damit
    jedes modul klar abgegrenzt ist, dann ist das ok“). Andocken laut Entscheidung „Geteilt (Empfohlen)“ (ROADMAP-Index):
    die zähmbaren Tiere rechts am Zauberbuch, Reittiere, Spielzeuge, Haustiere und seltene Gegner rechts an Blizzards
    Sammlungsfenster – je mit eigenem Seitenreiter. Den Rahmen (Seitenteil, Liste, Modell, Infos, Vergleich) baut ezCore
    (Core.Lexicon, Bausteine/Lexicon.lua); hier stehen die Kategorien:
      TameLexicon.lua        Zähmbare Tiere (nur Jäger; Schalter tame, Abgleich mit dem Server tameScan)
      LexiconCollections.lua Reittiere, Spielzeuge, Haustiere, Seltene Gegner (Schalter collections)
    Bis zum Umzug standen beide Dateien in ezMerchant; ezMerchant behält Zähm-Tooltip, Namensplakette und den Abschnitt
    „Zähmbare Tiere“ in „Wo kommt was“ (dessen Knopf öffnet das Lexikon über Core.Lexicon.Open).
    Öffnen: Seitenreiter, „/ez lexikon“, „/ezlexicon“, Addon-Fach, Knopf auf der Einstellungsseite.
]]

ns.DEFAULTS = {
    tame = true,            -- Jäger: Kategorie „Zähmbare Tiere“ am Zauberbuch (TameLexicon.lua)
    tameScan = false,       -- Jäger: einmaliger Abgleich der Tiere, die weder ezCores Kopie „laut Server-Abgleich“ noch
                            -- Questie kennt (Core.NpcInfo; ab Werk aus seit 23.12.2026, Variante B – ROADMAP-Index)
    collections = true,     -- Reittiere, Spielzeuge, Haustiere, Seltene Gegner an den Sammlungen (LexiconCollections.lua)
}
-- Kurzüberblick (INTRO_FEATURES) und Rundgang: ezLexicon hat keinen eigenen Rundgang (der Seitenreiter ist der Weg)
ns.FEATURE_STEPS = { false, false, false }
-- Neu und ab Werk an (Blase „Neu seit dem Update“, ezCore Werkzeuge/ConsentNews.lua; tools/Tests/agree_test.lua)
ns.NEWS = { "tame", "collections" }
-- „Allem zustimmen“: der Abgleich fragt den Server – nur auf eigenen Wunsch (Variante B, 23.12.2026)
ns.AGREE = { tameScan = "risk" }

-- Lexikon öffnen (zuletzt gewählte Kategorie): eine Funktion für Befehl, Addon-Fach und Knopf (Leitlinie 3)
function ns.Open()
    local Lx = Core.Lexicon
    return Lx and Lx.Open and Lx.Open() or false
end

Core.NewModule(ADDON, ns, {
    title = "ezLexicon", core = "1.25.0", needs = { "scaffold", "scaffoldHelpers", "NewSettingsPage", "Lexicon.Add",
        "Lexicon.Open", "Lexicon.Zones", "Ticker", "Tame.Head", "Tame.Foods", "TipLine", "TipTitle", "compartmentMain",
        "Sources.Brief", "Sources.BriefText", "ItemLoad", "PlaySound", "OptInOnce" },
    db = "ezLexiconDB", tables = { "migrated" }, login = true,
    slash = { commands = { "/ezlexicon" }, main = function() ns.Open() end, mainText = L.COMPARTMENT_MAIN, reset = true },
})

-- Schalter „Zähmbare Tiere beim Server abfragen“ einmal aus ezMerchant übernehmen (stand dort bis 22.12.2026). Erst nach
-- dem Login: ezLexicon lädt vor ezMerchant, dessen Speicher ist beim eigenen ADDON_LOADED noch nicht da (Review vom
-- 22.12.2026). Ohne ezMerchants Speicher bleibt die Übernahme offen.
function ns.AdoptMerchant()
    local db = ns.db
    if type(db) ~= "table" or db.migrated.merchant then return false end
    local old = rawget(_G, "ezMerchantDB")
    local s = type(old) == "table" and type(old.settings) == "table" and old.settings or nil
    if not s then return false end
    if s.tameScan == false then ns.SetSetting("tameScan", false) end
    db.migrated.merchant = true
    return true
end
ns.OnReady(function() ns.AdoptMerchant() end)

-- Variante B (Entscheidung des Nutzers vom 23.12.2026: „addons sollen ja nicht ständig den server abfragen --> dann eher
-- lokale kopie?!“): den Abgleich im Hintergrund einmal ausschalten, auch wo er schon lief – er ist jetzt ein einmaliger
-- Lauf auf Wunsch (Schalter „Zähmbare Tiere beim Server abfragen“). Danach entscheidet der Spieler.
-- Über ezCores Einmal-Umstellung (Core.OptInOnce: ältere Sicherungstexte schalten ihn beim Import nicht wieder an,
-- Review vom 23.12.2026) → true, wenn er an war und jetzt aus ist
function ns.ScanOffOnce()
    local db = ns.db
    if type(db) ~= "table" then return false end
    local was = ns.Enabled("tameScan")
    local result = Core.OptInOnce(db, "scanOff", { tameScan = "scanOffWas" }, "migrated")
    return result ~= nil and was and not ns.Enabled("tameScan") or false
end
ns.OnReady(function() ns.ScanOffOnce() end)

-- Addon-Fach an der Minikarte: Linksklick öffnet das Lexikon, Rechtsklick die Einstellungen (Entscheidung 5 vom 18.11.2026)
ezLexicon_OnAddonCompartmentClick, ezLexicon_OnAddonCompartmentEnter, ezLexicon_OnAddonCompartmentLeave =
    Core.CompartmentHandlers({ ns = ns, title = L.TITLE, main = function() ns.Open() end, mainText = L.COMPARTMENT_MAIN,
        owner = ADDON })
