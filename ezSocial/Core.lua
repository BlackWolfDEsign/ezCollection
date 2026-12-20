local ADDON, ns = ...
local L = ns.L
local Core = ezCore

--[[
    ezSocial – Gruppensuche und Soziales im Originalstil.

    Erweitert Blizzards eigene Fenster, statt eigene zu bauen:
      Locks.lua        gesperrte Instanzen (ezCore.Lockouts) für „Durchsuchen“, das Menü „Aktivität“ und den
                       Reiter „Aus dem Chat“
      GroupFinder.lua  Fenster „Gruppe suchen“ (Blizzard_GroupFinder_VanillaStyle): Klassen und Rollen der
                       Mitglieder, Stufenbereich, grüner Rahmen bei freiem Platz für deine Rolle, Farben nach Stufe
      ChatLFG.lua      LFG/LFM-Nachrichten aus Handel, Suche nach Gruppe und Welt erkennen und sammeln
      ChatTab.lua      Reiter „Aus dem Chat“ im selben Fenster (Seitenreiter wie Blizzards drei)
      Panel.lua        ezPanel: Quelle „Gruppen-Nachrichten“ bei den Meldungen und Baustein auf der Leiste
      WhoList.lua      Wer-Liste mit Klassen- und Stufenfarben
      Friends.lua      Freundes- und Gildenliste: Klassenfarben, Stufenfarben, Notizen, Twinks der Freunde
      Talk.lua         Knopf „Gespräch“ (ezChat) in Freundesliste, Wer-Liste und „Durchsuchen“
      GuildInvite.lua  Eintrag „In Gilde einladen“ im Rechtsklick-Menü der Spieler (Rahmen, Ziel, Chat, Freunde)
      Auto.lua         Bereitschafts-Timer, Beschwörung und Wiederbelebung annehmen, Duelle und Einladungen
                       von Fremden ablehnen (hält sich zurück, wenn Leatrix Plus dasselbe erledigt)
      Tour.lua         Erklärblasen beim ersten Öffnen von „Gruppe suchen“ und der Freundesliste
    Suchen startet nur der Spieler selbst (Midnight-Regel): ezSocial ruft weder C_LFGList.Search noch
    eine Wer-Abfrage auf, es filtert und färbt nur. Taint-sicher: hooksecurefunc/HookScript, eigene Teile
    in eigenen Tabellen, nie Werte in Blizzards Tabellen.
]]

-- Prüfung der Einstellungen vom 19.11.2026 (Entscheidung des Nutzers „Ja, alle umsetzen“): Stufe der Gruppe, gesperrte
-- Instanzen, Twinks der Freunde und den Bereitschafts-Timer zeigt ezSocial immer (reine Anzeigen, Nr. 25–28); die vier
-- Farb-Schalter sind einer (colors, Nr. 65–68). Gespeicherte Werte übernimmt ns.MigrateSettings1911 einmal.
ns.DEFAULTS = {
    -- Namen und Stufen farbig: Zonen und Dungeons in „Gruppe suchen“, Wer-Liste, Freundesliste, Gildenliste
    colors = true,

    -- Gruppe suchen (Blizzards Fenster)
    finderMembers = true,       -- Klassen-Symbole und Rollen der Mitglieder, Leiter zuerst
    finderRoleBorder = true,    -- grün umrandet, wenn deine Rolle noch frei ist

    -- Aus dem Chat
    chatTab = true,             -- Reiter „Aus dem Chat“ und das Mitlesen
    chatTrade = true,
    chatLFG = true,
    chatWorld = true,
    chatGeneral = false,
    chatMaxAge = 15,            -- Minuten
    chatGroup = true,           -- nach Dungeon gruppieren (Dungeon-Tabelle aus ezCore)
    chatReply = true,           -- Klick auf eine Nachricht: Antwortvorschlag im Eingabefeld von ezChat

    -- Freunde
    friendNotes = true,

    -- Gespräche (mit ezChat)
    talkButtons = true,         -- Knopf „Gespräch“ in Freundesliste, Wer-Liste und „Durchsuchen“

    -- Rechtsklick-Menü der Spieler (GuildInvite.lua)
    menuGuildInvite = true,     -- Eintrag „In Gilde einladen“, nur mit Gilde und Recht zum Einladen

    -- Automatik (Rücksicht auf Leatrix Plus: ns.FOREIGN)
    acceptSummon = false,
    acceptResurrect = false,
    blockDuels = false,
    blockInvites = false,
}

-- „Allem zustimmen“ (ezCore, Werkzeuge/FirstStart.lua: Intro.Registered; Spieltest 20.11.2026): jeder Schalter oben,
-- der ab Werk aus ist und kein Ablauf ohne Klick (die stehen in Intro.CONSENT). "on": mit der Zustimmung gesetzt;
-- "risk": bleibt aus, riskiert Blizzards Regeln oder Schutz; "choice": Geschmack, Filter, Leitlinie 9 oder 11.
-- tools/Tests/agree_test.lua prüft, dass jeder neue Schalter mit false hier oder in Intro.CONSENT steht.
ns.AGREE = {
    chatGeneral = "choice",
}

-- Gerüst aus ezCore (docs/ezcore.md „Gerüst-Dienste“): Datenbank, Login, Befehle und Status kommen von dort.
--   db/tables  ezSocialDB mit settings (ns.DEFAULTS), chat (gesammelte LFG/LFM-Nachrichten und „zuletzt
--              gesehen“, ChatLFG.lua) und
--              tour (gesehene Erklärblasen, Tour.lua). Twinks der Battle.net-Freunde: früher hier, jetzt in
--              ezCore (Core.BNAlts); der alte Speicher ezSocialDB.alts bleibt liegen und wird nicht beschrieben.
--   slash      /ezsocial; der Kurzbefehl /ezs kommt beim Einloggen, wenn er frei ist. Eigene Wörter in extra.
--   core/needs ist ezCore zu alt, bleibt das Modul still und ezCore meldet es (statt eines nil-Fehlers).
Core.NewModule(ADDON, ns, {
    title = "ezSocial",
    -- Mindestversion 1.14.0 (lockoutExpiry kam nach 1.13.0 ohne eigene Nummer); seit 1.13.0: Core.Style (Style.Color, Style.ICON; Welle 22), Core.Menu.PlayerMenus (GuildInvite.lua,
    -- prüft es selbst; Welle 16) und Core.More (Welle 17) fehlen im ausgelieferten ezCore 1.12.0 (Stand 6305793);
    -- Core.Contacts.FirstNameCount (SOCIAL-03) gab es dort schon. Was ezCore danach ohne neue Nummer bekam, prüft needs.
    -- 1.15.0: Bausteine aus dem Gesamtreview vom 18.11.2026, u. a. Core.NewTimerBar, Core.SlashReset, Core.TipClick, Core.HelpLines
    -- (Liste je Modul in docs/roadmap/uebergreifend.md, P7)
    core = "1.15.0",
    needs = { "Menu.ModifyUnits", "AfterCombat", "OpenPanel", "PanelShown", "CompleteName", "Contacts.FirstNameCount", "Contacts.State",
        "scaffoldHelpers", "Uptime", "Style.Color", "Style.ICON",
        -- Welle 17: Helfer und Texte, die ezCore ohne neue Versionsnummer bekam (tools/texte.lua, Regel 4)
        "More",
        -- Welle 23: ezCore meldet den Ablauf einer Sperre selbst (Locks.lua, eigener Wecker entfallen)
        "lockoutExpiry",
        -- Gesamtreview 18.11.2026 (P13 Teil D2): Addon-Fach, Befehl ohne Wort, Zurücksetzen, Wege, Zeitbalken, Rollen
        "compartmentMain", "slashMain", "SlashCmd", "SettingsPathText", "NewTimerBar", "TipLine", "TipTitle", "TipText",
        "TipClick", "TipDoubleLine",   -- TipDoubleLine: Baustein-Tooltip in Rollen (T9-6, Nachtrag D3)
    -- Gesamtreview 18.11.2026 (P19a, kern/ssot-helfer; ohne neue Nummer): gemeinsame Helfer statt Kopien
    "PlaySound", "ICON_FALLBACK",
    -- Prüfung der Einstellungen vom 19.11.2026: einmalige Umstellung (ns.MigrateSettings1911)
    "MigrateOnce",
    -- Paket ezsocial/levelfarbe (ezCore ohne neue Versionsnummer): Stufenfarbe aus ezCore
    "QuestDifficultyRGB",
    -- 03.12.2026: Duelle und Einladungen von Fremden einmal aus (ns.MigrateStrangersOff)
    "OptInOnce",
    -- Prüfung vom 05.12.2026 (ezCore ohne neue Versionsnummer): Fremde über die GUID (P3-ezSocial-05), wirksame Stufe
    -- (P3-ezSocial-03)
    "ContactSourceByGUID", "EffectivePlayerLevel",
    -- Prüfung vom 15.12.2026 (ohne neue Versionsnummer): Zahl des Bausteins in der Rolle „good“ (Panel.lua, P4-ezSocial-02)
    "Style.ColorText" },
    db = "ezSocialDB",
    -- migrated: Merker der einmaligen Umstellungen (ns.MigrateSettings1911, ns.MigrateStrangersOff)
    tables = { "chat", "tour", "migrated" },
    onLoad = function(db)
        ns.MigrateSettings1911(db)
        ns.strangersSwitched = ns.MigrateStrangersOff(db)
    end,
    login = true,
    -- main: ohne Wort der Reiter „Aus dem Chat“ wie der Linksklick im Addon-Fach (Entscheidung 5); reset:
    -- „/ezsocial zuruecksetzen“ fragt wie der Knopf (Core.SlashReset über page:AskReset; Gesamtreview T18-3, T18-20)
    slash = {
        main = function() ns.API.OpenChatTab() end,
        mainText = L.MAIN_TEXT,
        reset = true,
        alias = "/ezs",
        extra = function(cmd)
            if cmd == "chat" then
                ns.API.OpenChatTab()
                return true
            elseif cmd == "suche" or cmd == "finder" or cmd == "lfg" then
                ns.OpenGroupFinder()
                return true
            end
            return false
        end,
    },
})

ns.FINDER_ADDON = "Blizzard_GroupFinder_VanillaStyle"
-- ns.Enabled, ns.Throttle, ns.WhenAddOnLoaded und die Abkürzungen ns.IsSecret, ns.Plain, ns.OtherFor gibt
-- Core.NewModule jedem Modul (die eigenen Verweise ohne Leser sind in Welle 4 entfallen, SOCIAL-05).

-- Rollen-Symbole wie in Blizzards Gruppensuche (Schlüssel wie assignedRole), für die Liste und den Reiter.
ns.ROLE_ATLAS = {
    TANK = "groupfinder-icon-role-micro-tank",
    HEALER = "groupfinder-icon-role-micro-heal",
    DAMAGER = "groupfinder-icon-role-micro-dps",
}

-- Atlanten aus Blizzards Gruppensuche, die ezSocial setzt (Reiter am Chat, Liste, Anführer). /ez test prüft sie über
-- ezCores Selbsttest (Gesamtreview 18.11.2026, T16-NM1; vorher prüfte sie niemand). Die Klassen-Symbole
-- (groupfinder-icon-class-<klasse>) entstehen aus dem Namen der Klasse und stehen nicht in der Liste.
ns.ATLASES = { "groupfinder-highlightbar", "groupfinder-highlightbar-blue", "groupfinder-Stat-StoneBG",
    "groupfinder-background", "groupfinder-icon-leader", ns.ROLE_ATLAS.TANK, ns.ROLE_ATLAS.HEALER, ns.ROLE_ATLAS.DAMAGER }
if Core.AddSelfTest then
    Core.AddSelfTest("ezSocial", function()
        local out = {}
        for _, name in ipairs(ns.ATLASES) do
            out[#out + 1] = { kind = "atlas", name = name, there = Core.AtlasExists(name) == true, optional = true }
        end
        return out
    end, "atlases")
end

-- Teil eines Blizzard-Rahmens (Textur, Schrift, Unterrahmen) nur, wenn es ihn wirklich gibt.
function ns.Region(value)
    return type(value) == "table" and value or nil
end

---------------------------------------------------------------------------
-- Rücksicht auf fremde Addons (Leitlinie 9). Wer was übernimmt, weiß ezCore an einer Stelle
-- (Core.WhoHandles, Liste Core.OTHER_ADDONS in ezCore/OtherAddOns.lua, Begründungen in
-- docs/fremd-addons.md). ezSocial nennt nur seine Funktionen; deren Namen sind die Schlüssel der Einstellungen.
---------------------------------------------------------------------------

-- Funktionen, die es auch in fremden Addons gibt (heute Leatrix Plus). Ist eine dort an, überlässt
-- ezSocial ihm die Arbeit. Name wie bei ezGear (ns.FOREIGN): ns.SHARED gehört dem Gerüst – die Karte gemeinsamer
-- Schalter aus Core.ShareSettings, die ns.Enabled, ns.SetSetting und „Einstellungen zurücksetzen“ lesen (Prüfung vom
-- 05.12.2026, P3-ezSocial-08; vorher hieß diese Liste ns.SHARED).
ns.FOREIGN = { "readyTimer", "acceptSummon", "acceptResurrect", "blockDuels", "blockInvites" }
-- Funktionen ohne eigenen Schalter (immer an, solange kein fremdes Addon sie erledigt) und ihr Name im Status
-- (Prüfung der Einstellungen vom 19.11.2026, Nr. 28: der Bereitschafts-Timer ist eine reine Anzeige)
ns.ALWAYS = { readyTimer = "READY_TIMER" }

-- Name des fremden Addons, das die Funktion gerade übernimmt, sonst nil (ns.OtherFor aus dem Gerüst, W-14).
function ns.HandledBy(key)
    return (ns.OtherFor(key))
end

-- Eingeschaltet (bzw. ohne Schalter) und nicht schon von einem fremden Addon erledigt.
function ns.Active(key)
    return (ns.ALWAYS[key] ~= nil or ns.Enabled(key)) and ns.HandledBy(key) == nil
end

-- Name einer Funktion für Status und Hinweise: Name des Schalters, ohne Schalter der eigene Text.
function ns.FeatureName(key)
    local own = ns.ALWAYS[key]
    return own and L[own] or L["OPT_" .. key]
end

-- Einmalige Umstellung der gespeicherten Werte nach der Prüfung der Einstellungen vom 19.11.2026 (ezCores
-- Core.MigrateOnce, Merker db.migrated.settings1911): Hatte jemand einen der vier alten Farb-Schalter aus, bleibt
-- der gemeinsame Schalter „Namen und Stufen farbig“ aus (eine bewusste Abwahl geht nicht verloren). Die Schalter, die
-- es nicht mehr gibt, verschwinden aus dem Speicher; ihr alter Wert zählt nicht (die Anzeigen sind jetzt immer an).
-- → Liste der entfernten Schlüssel (nil, wenn die Umstellung schon lief).
ns.OLD_COLOR_KEYS = { "finderLevelColor", "whoColors", "friendColors", "guildColors" }
ns.OLD_KEYS_1911 = { "finderLevels", "finderLocked", "friendAlts", "readyTimer" }
function ns.MigrateSettings1911(db)
    if type(db) ~= "table" or type(db.settings) ~= "table" then return nil end
    if type(db.migrated) ~= "table" then db.migrated = {} end
    return Core.MigrateOnce(db.migrated, "settings1911", function() return ns.Adopt1911(db.settings) end)
end

-- Die Zuordnung selbst (auch für ältere Sicherungstexte) → Liste der entfernten Schlüssel
function ns.Adopt1911(S)
    local changed = {}
    for _, key in ipairs(ns.OLD_COLOR_KEYS) do
        if S[key] == false then S.colors = false end
    end
    for _, list in ipairs({ ns.OLD_COLOR_KEYS, ns.OLD_KEYS_1911 }) do
        for _, key in ipairs(list) do
            if S[key] ~= nil then
                S[key] = nil
                changed[#changed + 1] = key
            end
        end
    end
    return changed
end

-- Ältere Sicherungstexte („Alles übernehmen“, ezCores Core.ImportAll; code-reviewer 20.11.2026: sonst ging ein altes
-- whoColors = false verloren und „Namen und Stufen farbig“ blieb an). values ist eine Kopie.
function ns.ImportLegacy(values)
    if type(values) == "table" then ns.Adopt1911(values) end
    return values
end

-- Einmalige Umstellung vom 03.12.2026 (Entscheidungen des Nutzers: „Ja, einmal ausschalten“ für die Einladungen und auf
-- die Nachfrage für die Duelle „Ja, Duelle auch (Empfohlen)“): „Allem zustimmen“ in ezCores Einführung schaltete
-- „Duelle von Fremden ablehnen“ und „Einladungen von Fremden ablehnen“ mit ein; seitdem lässt es beide aus
-- (agree = "risk" in Intro.CONSENT). Ein gespeichertes „an“ wird darum einmal aus – auch ein selbst gewähltes, denn ezCore
-- speichert Standardwerte mit und beides ist nicht zu unterscheiden (über Core.OptInOnce). Der alte Wert steht in
-- db.migrated.<Schlüssel>Off0312Was; der Merker db.migrated.strangersOff0312 verhindert ein zweites Umstellen – wer danach
-- selbst einschaltet, behält es. Gesagt wird es beim Anmelden im Chat (ns.StrangersOffNotice); die Blase an der
-- Freundesliste nennt es nur, wenn sie noch kommt (wer sie gesehen hat, etwa über „Allem zustimmen“, bekommt sie nicht
-- noch einmal). → Liste der umgestellten Schlüssel oder nil
ns.STRANGERS_OFF = { { "blockDuels", "blockDuelsOff0312Was" }, { "blockInvites", "blockInvitesOff0312Was" } }
function ns.MigrateStrangersOff(db)
    return Core.OptInOnce(db, "strangersOff0312", ns.STRANGERS_OFF, "migrated")
end

-- Hat die Umstellung diesen Schalter ausgeschaltet? (Zusatz in der Blase an der Freundesliste, falls sie noch kommt;
-- Auto.RegisterOptInHints) → true/false
function ns.StrangersWasOn(key)
    local store = type(ns.db) == "table" and ns.db.migrated or nil
    if type(store) ~= "table" then return false end
    for _, pair in ipairs(ns.STRANGERS_OFF) do
        if pair[1] == key then return store[pair[2]] == true end
    end
    return false
end

-- Chatzeile beim Anmelden, wenn die Umstellung eben etwas ausgeschaltet hat (ns.strangersSwitched aus onLoad): welche
-- Schalter, dass „Allem zustimmen“ (Name von ezCores Knopf) sie nicht mehr einschaltet, und der Weg zu ihnen. Nur einmal
-- je Sitzung.
-- → die Zeile oder nil
function ns.StrangersOffNotice()
    local keys = ns.strangersSwitched
    ns.strangersSwitched = nil
    if type(keys) ~= "table" or #keys == 0 then return nil end
    local names = {}
    for _, key in ipairs(keys) do names[#names + 1] = Core.L.SETTINGS_PATH_OPTION:format(L["OPT_" .. key] or key) end
    local line = L.STRANGERS_OFF:format(table.concat(names, ", "),
        Core.L.SETTINGS_PATH_OPTION:format(Core.L.INTRO_AGREE_BUTTON),
        Core.SettingsPathText(ns.moduleName or "ezSocial", "OPT_HEADER_AUTO", nil, L))
    ns.Print(line)
    return line
end

-- Spielprüfung „ablehner“ (03.12.2026, Spielbefund „die run befehle sind zu lang“; ersetzt die /run-Zeile in Schritt 1 von
-- „Im Spiel prüfen (03.12.2026, Ablehner nicht bei „Allem zustimmen“)“ in docs/roadmap/ezSocial.md): stellt den Stand vor
-- der Umstellung nach – Merker und alte Werte in db.migrated weg, beide Schalter an (ns.SetSetting), beide Hinweise an der
-- Freundesliste wieder ungesehen (ezCores Core.OptInHint.UnmarkIds, nie selbst in ezCoreDB). Nach /reload läuft
-- ns.MigrateStrangersOff noch einmal. Ändert Gespeichertes: nur nach Rückfrage. Ausgabe deutsch (Leitlinie 7, Diagnose).
ns.STRANGERS_HINTS = { "ezSocial.blockInvites", "ezSocial.blockDuels" }
function ns.StrangersReplay(out)
    local db = ns.db
    if type(db) ~= "table" or type(db.settings) ~= "table" then return out("ezSocialDB", "fehlt") end
    if type(db.migrated) ~= "table" then db.migrated = {} end
    db.migrated.strangersOff0312 = nil
    for _, pair in ipairs(ns.STRANGERS_OFF) do
        db.migrated[pair[2]] = nil
        ns.SetSetting(pair[1], true)
    end
    local Hint = Core.OptInHint
    local unmarked = Hint and Hint.UnmarkIds and Hint.UnmarkIds(ns.STRANGERS_HINTS) or 0
    out("Merker strangersOff0312", db.migrated.strangersOff0312, "nil")
    for _, pair in ipairs(ns.STRANGERS_OFF) do
        out(pair[2], db.migrated[pair[2]], "nil")
        out(pair[1] .. " (" .. tostring(L["OPT_" .. pair[1]]) .. ")", db.settings[pair[1]], true)
    end
    for _, id in ipairs(ns.STRANGERS_HINTS) do
        out("Hinweis " .. id .. " gesehen", Hint and Hint.Seen and Hint.Seen(id), false)
    end
    out("Hinweise wieder ungesehen", unmarked)
    return unmarked
end
if Core.Debug and Core.Debug.AddCheck then
    Core.Debug.AddCheck("ablehner", {
        owner = ADDON, reload = true,
        title = "Ablehner: Stand vor der Umstellung vom 03.12.2026 nachstellen",
        ask = "ezSocial: Stand vor dem 03.12.2026 nachstellen? „Duelle von Fremden ablehnen“ und „Einladungen von "
            .. "Fremden ablehnen“ werden eingeschaltet, die einmalige Umstellung und ihre Hinweise an der Freundesliste "
            .. "vergessen. Danach /reload.",
        run = function(out) ns.StrangersReplay(out) end,
    })
end

-- Addons mit derselben Aufgabe wie die Gruppensuche (ezCore: Funktion „lfgBoard“): ezSocial zeigt einen
-- Hinweis. Eigener Text je Addon, weil jedes etwas anderes doppelt macht; neue bekommen den allgemeinen.
ns.LFG_BOARD = "lfgBoard"
ns.LFG_HINTS = { LFGBulletinBoard = "HINT_BULLETIN_BOARD", LFGForever = "HINT_LFGFOREVER" }

function ns.OtherAddonHints()
    local list = {}
    if not ns.OtherFor(ns.LFG_BOARD) then return list end
    for _, other in ipairs(Core.OtherAddOns()) do
        for _, feature in ipairs(other.features or {}) do
            if feature == ns.LFG_BOARD then
                local text = ns.LFG_HINTS[other.key]
                list[#list + 1] = text and L[text] or L.HINT_LFG_BOARD:format(other.label)
            end
        end
    end
    return list
end

---------------------------------------------------------------------------
-- Farben nach Stufe
---------------------------------------------------------------------------

-- Eigene Stufe für die Farben unten: wie Blizzard die wirksame Stufe (Stufensynchronisierung, Zeitwanderung) –
-- Forever-Quelle Blizzard_FrameXMLUtil/Mainline/DifficultyUtil.lua: GetQuestDifficultyColor rechnet mit
-- UnitEffectiveLevel("player"). Seit der Prüfung vom 05.12.2026 (P3-ezSocial-03) aus ezCore (Core.EffectivePlayerLevel,
-- eine Stelle): dieselbe Stufe nehmen ezCores Dungeons.Label (Reiter „Aus dem Chat“) und Chat.Unseen („neu für deine
-- Stufe“) – vorher die echte. 1, solange der Client keine kennt.
local function PlayerLevel()
    return Core.EffectivePlayerLevel() or 1
end

-- r, g, b für die Stufe eines Spielers aus deiner Sicht: Blizzards Quest-Farben (rot … gelb … grau) über ezCore
-- (Core.QuestDifficultyRGB: zuerst der Client, sonst dieselben Grenzen wie Blizzards Forever-Quelle; Paket
-- ezsocial/levelfarbe – vorher eigene Grenzen, die von Blizzards abwichen). Ohne Stufe weiß.
function ns.LevelRGB(level)
    level = Core.Num(level)
    if not level or level <= 0 then return 1, 1, 1 end
    local r, g, b = Core.QuestDifficultyRGB(level, PlayerLevel())
    if not r then return 1, 1, 1 end
    return r, g, b
end

-- Stufenbereich (Zone, Dungeon): Farbe aus ezCore.Dungeons – weiß passt, rot zu schwer, grau zu leicht.
-- nil, wenn es keinen Bereich gibt.
function ns.RangeRGB(minLevel, maxLevel, level)
    local D = Core.Dungeons
    minLevel, maxLevel = Core.Num(minLevel) or 0, Core.Num(maxLevel) or 0
    if minLevel <= 0 and maxLevel <= 0 then return nil end
    if maxLevel <= 0 then maxLevel = minLevel end
    if minLevel <= 0 then minLevel = maxLevel end
    local key = D.Difficulty(minLevel, maxLevel, level or PlayerLevel())
    if not key then return nil end
    return D.Color(key)
end

function ns.Colored(text, r, g, b)
    if not r then return text end
    return Core.ColorCode(r, g, b) .. tostring(text) .. "|r"
end

-- „St. 24“ bzw. „St. 24–28“ (Blizzards Abkürzung LEVEL_ABBR).
function ns.LevelText(minLevel, maxLevel)
    local abbr = _G.LEVEL_ABBR or L.LEVEL_ABBR
    if not maxLevel or maxLevel == minLevel then return abbr .. " " .. minLevel end
    return abbr .. " " .. minLevel .. "–" .. maxLevel
end

---------------------------------------------------------------------------
-- Bekannte Spieler (Freunde, Battle.net, Gilde): ein Kontaktspeicher in ezCore (Core.ContactSource,
-- Zwischenspeicher und Ereignisse dort)
---------------------------------------------------------------------------

-- Quelle ("friend", "bnet", "guild") für einen Namen, sonst nil.
function ns.ContactSource(name)
    return Core.ContactSource(name)
end

---------------------------------------------------------------------------
-- Blizzards Dialoge schließen, nachdem die Anfrage beantwortet ist (Blizzards StaticPopup_Hide)
---------------------------------------------------------------------------

function ns.HidePopup(which)
    if type(StaticPopup_Hide) == "function" then pcall(StaticPopup_Hide, which) end
end

-- Blizzards Sonderfenster (StaticPopupSpecial_Show), etwa die Gruppeneinladung mit Rollenwahl LFGInvitePopup: nur, wenn
-- es offen ist, über Blizzards eigenes StaticPopupSpecial_Hide – derselbe Aufruf wie Blizzards Ablehnen
-- (Blizzard_LFGUtil/Shared/LFGInvitePopup.lua) und bei PARTY_INVITE_CANCEL (Blizzard_Game/Shared/EventImplementation.lua;
-- Prüfung vom 05.12.2026, P3-ezSocial-02). → true, wenn geschlossen
function ns.HideSpecialPopup(name)
    local frame = rawget(_G, name)
    if type(frame) ~= "table" or type(frame.IsShown) ~= "function" or type(StaticPopupSpecial_Hide) ~= "function" then
        return false
    end
    local ok, shown = pcall(frame.IsShown, frame)
    if not ok or Core.Bool(shown, false) ~= true then return false end
    return (pcall(StaticPopupSpecial_Hide, frame))
end

---------------------------------------------------------------------------
-- Fenster „Gruppe suchen“ öffnen: über ezCores Fenster-Dienst (Core.OpenPanel("groupfinder") – Blizzards eigene
-- Umschaltung wie der Knopf im Mikromenü, lädt das Fenster bei Bedarf). ezSocial wählt dort keinen Reiter selbst.
-- Im Kampf öffnet ezCore nichts und zeigt selbst den Hinweis (eine Meldung für alle Module).
---------------------------------------------------------------------------

function ns.FinderShown()
    return _G.LFGParentFrame ~= nil and _G.LFGParentFrame:IsShown()
end

-- → true, wenn das Fenster offen ist; sonst false und der Grund von ezCore ("combat", "missing", "error").
function ns.OpenGroupFinder()
    if ns.FinderShown() then return true end
    local ok, reason = Core.OpenPanel("groupfinder")
    if not ok then
        if reason == "missing" then ns.Print(L.FINDER_MISSING) end
        return false, reason
    end
    return Core.PanelShown("groupfinder") == true or ns.FinderShown()
end

---------------------------------------------------------------------------
-- Datenbank und Login: Core.NewModule oben (db, tables, login). Hier nur, was ezSocial dazu tut.
---------------------------------------------------------------------------

-- Nach dem Gerüst (das ns.RunReady ruft): Hinweise auf Addons mit derselben Aufgabe, dann die Chatzeile der einmaligen
-- Umstellung (ns.StrangersOffNotice).
ns.On("PLAYER_LOGIN", function()
    for _, hint in ipairs(ns.OtherAddonHints()) do ns.Print(hint) end
    ns.StrangersOffNotice()
end)

---------------------------------------------------------------------------
-- Schnittstelle für andere Module: ezCore.API("ezSocial")
---------------------------------------------------------------------------

ns.API = {
    -- Blizzards Fenster „Gruppe suchen“ öffnen (zuletzt gewählter Reiter); false im Kampf.
    OpenGroupFinder = function() return ns.OpenGroupFinder() end,
    -- Reiter „Aus dem Chat“ öffnen.
    OpenChatTab = function() return ns.OpenChatTab and ns.OpenChatTab() end,
    -- Gesammelte Gruppen-Nachrichten, neueste zuerst (Kopien): { time, sender, class, text, kind, roles, dungeons }.
    LFGEntries = function() return ns.Chat and ns.Chat.Entries() or {} end,
    -- Ist die Zeile eine Gruppen-Nachricht? "lfm", "lfg" oder nil.
    ClassifyLFG = function(text) return ns.Chat and ns.Chat.Classify(text) end,
}

---------------------------------------------------------------------------
-- Status und Slash-Befehle
---------------------------------------------------------------------------

-- ns.PrintStatus (Kopf ns.StatusHeader(), dann diese Zeilen), ns.HandleSlash und ns.PrintHelp (L.CMD_HELP_OWN) stellt
-- das Gerüst; die Wörter „chat“, „suche“, „finder“, „lfg“ stehen oben in slash.extra.
ns.AddStatusLine(function() return L.STATUS_DUNGEONS:format(#Core.Dungeons.All()) end)
ns.AddStatusLine(function()
    local chat = Core.API("ezChat")
    return (chat and chat.OpenConversation) and L.STATUS_EZCHAT_ON or L.STATUS_EZCHAT_OFF
end)
ns.AddStatusLine(function()
    return ns.Chat and L.STATUS_CHAT:format(#ns.Chat.Entries()) or nil
end)
ns.AddStatusLine(function()
    return ns.Panel and (ns.Panel.Connected() and L.STATUS_PANEL_ON or L.STATUS_PANEL_OFF) or nil
end)
ns.AddStatusLine(function()
    local lines = {}
    for _, key in ipairs(ns.FOREIGN) do
        local who = (ns.ALWAYS[key] ~= nil or ns.Enabled(key)) and ns.HandledBy(key)
        if who then lines[#lines + 1] = L.STATUS_HANDLED:format(ns.FeatureName(key), who) end
    end
    for _, hint in ipairs(ns.OtherAddonHints()) do lines[#lines + 1] = hint end
    return lines
end)

---------------------------------------------------------------------------
-- Addon-Knopf an der Minikarte
---------------------------------------------------------------------------

-- Entscheidung 5 (Gesamtreview T18-3, T16-10): Linksklick Reiter „Aus dem Chat“, Rechtsklick Einstellungen; Zeilen
-- und Befehl baut ezCore.
ezSocial_OnAddonCompartmentClick, ezSocial_OnAddonCompartmentEnter, ezSocial_OnAddonCompartmentLeave =
    Core.CompartmentHandlers({ ns = ns, owner = ADDON, title = L.TITLE, main = function() ns.API.OpenChatTab() end,
        mainText = L.MAIN_TEXT })
