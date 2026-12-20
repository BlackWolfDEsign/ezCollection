local _, ns = ...
local L = ns.L

--[[
    Handel am Briefkasten blockieren: Solange der Briefkasten offen ist, lehnt WoW Handelsanfragen ab
    (Blizzards Einstellung „Handel blockieren“, CVar blockTrades). Danach gilt wieder die Einstellung des Spielers.

    Merker (gespeichert, ezMailDB.tradeBlock): [Schlüssel] = { old = Wert des Spielers, set = von ezMail gesetzter Wert }.
      Schlüssel ist der Charakter (ns.charKey) – oder "*", wenn der Client die CVar für den ganzen Account hält
      (C_CVar.GetCVarInfo: nicht isStoredServerCharacter). ezMailDB gilt für den Account; ein Merker ohne Charakter
      gab sonst beim Einloggen eines anderen Charakters dessen eigene Einstellung als „zurück“ aus.
      Zurückgestellt wird nur, solange die CVar noch auf ezMails Wert steht – hat der Spieler sie inzwischen selbst
      umgestellt, gilt seine Wahl. Vergessen wird der Merker erst, wenn der alte Wert wirklich wieder gilt; ezMail merkt
      nie einen Wert, den es selbst gesetzt hat (bei einem offenen Merker stellt es nicht erneut um).

    Wann zurück:
      - beim Schließen, was zuerst kommt: MAIL_CLOSED, Blizzards Ende der Interaktion
        (PLAYER_INTERACTION_MANAGER_FRAME_HIDE mit MailInfo) oder Blizzards Postfenster geht zu (HookScript OnHide;
        MailFrame ruft dabei CloseMail);
      - beim Verlassen der Welt (Ausloggen, /reload, Ladebildschirm; PLAYER_LEAVING_WORLD): zurückgestellt, der Merker
        bleibt bis zur Kontrolle nach dem nächsten Betreten;
      - nach dem Einloggen erst, wenn Blizzards gespeicherte Einstellungen geladen sind (VARIABLES_LOADED und
        PLAYER_ENTERING_WORLD wie Blizzards SettingsRegistrar, oder SETTINGS_LOADED) – vorher kann der geladene Stand
        den zurückgestellten Wert wieder überschreiben;
      - im Kampf abgelehnt (ezCore.SetCVar meldet false): nach dem Kampf, beim nächsten Schließen, beim nächsten Login.
    Ein Absturz schreibt keine SavedVariables: Dann weiß ezMail nichts von seinem Wert, und er bleibt stehen.
    Alter Merker ohne Charakter (Fassung bis 05.12.2026, ezMailDB.tradeRestore): nur bei einer Account-CVar übernommen,
    sonst verworfen (TB.Migrate).

    Warum der Wert im Spiel stehen blieb (Spielbefund 05.12.2026), ist nicht belegt. Der Prüfschritt „handel“ zeigt dazu
    die angekommenen Signale in ihrer Reihenfolge und ob der Client beim Öffnen am Briefkasten war
    (C_PlayerInteractionManager.IsInteractingWithNpcOfType) – nur zur Auskunft, das Blockieren fragt ihn nicht.
]]

local Core = ezCore
local GetValue, SetValue = Core.CVar, Core.SetCVar
local CVAR, BLOCKED = "blockTrades", "1"

local TB = {
    -- Signale seit dem Laden (für den Prüfschritt „handel“): Briefkasten auf und zu auf allen Wegen; noClient: Öffnen,
    -- während der Client laut IsInteractingWithNpcOfType nicht am Briefkasten war
    seen = { show = 0, interaction = 0, closed = 0, hide = 0, frame = 0, leave = 0, noClient = 0 },
    trail = {},             -- die letzten Signale, das neueste zuletzt (höchstens TRAIL_MAX)
    last = nil,             -- letztes Zurückstellen (Text für den Prüfschritt)
    legacy = nil,           -- was mit dem alten Merker ohne Charakter geschah (Text für den Prüfschritt)
}
ns.TradeBlock = TB
TB.TRAIL_MAX = 10

local mailOpen = false      -- zwischen Öffnen und Schließen des Briefkastens
local varsLoaded, inWorld = false, false

-- Anlässe und Signale für den Prüfschritt (Entwicklerwerkzeug, nur deutsch)
local REASONS = {
    show = "MAIL_SHOW", interaction = "Interaktion auf",
    closed = "MAIL_CLOSED", hide = "Interaktion zu", frame = "Postfenster zu", leave = "Welt verlassen",
    loaded = "nach dem Laden", combat = "nach dem Kampf", switch = "Schalter aus",
}

-- Ist der Client gerade am Briefkasten? (C_PlayerInteractionManager.IsInteractingWithNpcOfType mit MailInfo; nur für
-- den Prüfschritt) → true | false | nil (unbekannt, gesperrt oder Fehler)
function TB.ClientMailOpen()
    local api = C_PlayerInteractionManager and C_PlayerInteractionManager.IsInteractingWithNpcOfType
    local types = Enum and Enum.PlayerInteractionType
    if type(api) ~= "function" or not (types and types.MailInfo ~= nil) then return nil end
    local ok, value = pcall(api, types.MailInfo)
    if not ok or Core.IsSecret(value) or value == nil then return nil end
    return value == true
end

local function Track(text)
    local trail = TB.trail
    trail[#trail + 1] = text
    while #trail > TB.TRAIL_MAX do table.remove(trail, 1) end
end

-- Hält der Client die CVar je Charakter? → "char" | "account" | nil (unbekannt)
function TB.Scope()
    local info = C_CVar and C_CVar.GetCVarInfo
    if type(info) ~= "function" then return nil end
    local ok, value, _, _, character = pcall(info, CVAR)
    if not ok or Core.IsSecret(value) or Core.IsSecret(character) or value == nil then return nil end
    return character == true and "char" or "account"
end

-- Schlüssel des Merkers: der Charakter, bei einer Account-CVar "*". Unbekannt gilt als je Charakter – so landet nie der
-- gemerkte Wert eines anderen Charakters in dieser Einstellung. → Schlüssel | nil (vor dem Einloggen)
function TB.Key()
    if TB.Scope() == "account" then return "*" end
    return ns.charKey
end

local function Records(create)
    local db = ns.db
    if type(db) ~= "table" then return nil end
    if type(db.tradeBlock) ~= "table" then
        if not create then return nil end
        db.tradeBlock = {}
    end
    return db.tradeBlock
end

-- Gemerkter Wert des Spielers und ezMails Wert für key (Standard: dieser Charakter). → old, set | nil
function TB.Pending(key)
    key = key or TB.Key()
    local list = Records(false)
    local rec = key and list and list[key]
    if type(rec) ~= "table" then return nil end
    return rec.old, rec.set
end

local function Forget(key)
    local list = Records(false)
    if not list then return end
    list[key] = nil
    if next(list) == nil then ns.db.tradeBlock = nil end
end

local function Note(reason, text)
    TB.last = (REASONS[reason] or tostring(reason)) .. ": " .. text
end

-- Den Wert des Spielers zurückgeben. reason: Anlass (REASONS). keep = true: zurückstellen, den Merker aber bis zur
-- Kontrolle nach dem nächsten Betreten der Welt behalten (beim Verlassen der Welt ist offen, ob der Client die Änderung
-- noch speichert). → true, wenn für diesen Charakter nichts mehr offen ist.
local Restore
function Restore(reason, keep)
    local key = TB.Key()
    local list = Records(false)
    local rec = key and list and list[key]
    if type(rec) ~= "table" then return true end
    local current = GetValue(CVAR)
    if Core.IsSecret(current) or current == nil then
        Note(reason, "CVar nicht lesbar, Merker bleibt")
        return false
    end
    if current ~= rec.set then
        -- Steht nicht mehr auf ezMails Wert: schon zurück oder vom Spieler umgestellt – seine Wahl gilt.
        Forget(key)
        Note(reason, "stand schon auf " .. tostring(current) .. ", Merker gelöscht")
        return true
    end
    if SetValue(CVAR, rec.old) == false then
        if ns.InCombat() and not keep then ns.AfterCombat(function() Restore("combat") end, "tradeRestore") end
        Note(reason, "vom Client abgelehnt, Merker bleibt")
        return false
    end
    if keep then
        Note(reason, "zurückgestellt auf " .. tostring(rec.old) .. ", Kontrolle nach dem Laden")
        return false
    end
    -- Erst vergessen, wenn der alte Wert wirklich gilt
    local now = GetValue(CVAR)
    if Core.IsSecret(now) or now ~= rec.old then
        Note(reason, "gesetzt, aber die CVar zeigt " .. tostring(now) .. ", Merker bleibt")
        return false
    end
    Forget(key)
    Note(reason, "zurückgestellt auf " .. tostring(rec.old))
    return true
end
TB.Restore = Restore

-- Handel blockieren, solange der Briefkasten offen ist (beim Öffnen und beim Einschalten am offenen Briefkasten –
-- „Einschalten“ in ezCores Hinweisblase am Briefkasten wirkt sofort, nicht erst beim nächsten Öffnen).
-- → true, wenn umgestellt wurde.
local function Block()
    if not (mailOpen and ns.S and ns.S.blockTrades) then return false end
    local key = TB.Key()
    if not key then return false end
    -- Ein offener Merker heißt: die CVar steht womöglich noch auf ezMails Wert – den nie als Wert des Spielers merken
    if TB.Pending(key) ~= nil then return false end
    local current = GetValue(CVAR)
    -- unbekannt oder schon blockiert
    if Core.IsSecret(current) or current == nil or current == BLOCKED then return false end
    -- Nur merken, was auch umgestellt wurde: lehnt der Client ab, gibt es nichts zurückzustellen.
    if SetValue(CVAR, BLOCKED) == false then return false end
    Records(true)[key] = { old = current, set = BLOCKED }
    return true
end
TB.Block = Block

-- Briefkasten auf und zu – auf jedem Weg, den Blizzards Quelle kennt (Blizzard_MailFrame/MailFrame.lua: Anmeldung beim
-- PlayerInteractionFrameManager mit MailInfo, MailMixin:OnHide ruft CloseMail). Mehrfaches Schließen schadet nicht.
-- Beim Öffnen wird nur vermerkt, ob der Client am Briefkasten ist (Prüfschritt); geblockt wird auf jedes Öffnungssignal.
local function Opened(source)
    TB.seen[source] = TB.seen[source] + 1
    local client = TB.ClientMailOpen()
    if client == false then TB.seen.noClient = TB.seen.noClient + 1 end
    Track(REASONS[source] .. " (Client: " .. (client == true and "ja" or client == false and "nein" or "?") .. ")")
    mailOpen = true
    Block()
end
local function Closed(source)
    TB.seen[source] = TB.seen[source] + 1
    Track(REASONS[source])
    mailOpen = false
    Restore(source)
end

local function IsMail(kind)
    local types = Enum and Enum.PlayerInteractionType
    if not (types and types.MailInfo ~= nil) or Core.IsSecret(kind) then return false end
    return kind == types.MailInfo
end

ns.On("MAIL_SHOW", function() Opened("show") end)
ns.On("MAIL_CLOSED", function() Closed("closed") end)
ns.On("PLAYER_INTERACTION_MANAGER_FRAME_SHOW", function(_, kind) if IsMail(kind) then Opened("interaction") end end)
ns.On("PLAYER_INTERACTION_MANAGER_FRAME_HIDE", function(_, kind) if IsMail(kind) then Closed("hide") end end)
ns.WhenMailUI("Handel blockieren", function()
    MailFrame:HookScript("OnHide", function() Closed("frame") end)
end)

-- Welt verlassen (Ausloggen, /reload, Ladebildschirm): Der Briefkasten ist danach zu. Zurückstellen, den Merker aber
-- behalten – nach dem nächsten Laden prüft ezMail, ob der alte Wert gilt.
ns.On("PLAYER_LEAVING_WORLD", function()
    TB.seen.leave = TB.seen.leave + 1
    Track(REASONS.leave)
    inWorld, mailOpen = false, false
    Restore("leave", true)
end)

-- Nach dem Laden: erst wenn Blizzards gespeicherte Einstellungen da sind (Blizzard_SettingsRegistrar.lua wartet
-- ebenso auf VARIABLES_LOADED und PLAYER_ENTERING_WORLD; SETTINGS_LOADED kommt danach).
local function Settled() return varsLoaded and inWorld end
TB.Settled = Settled
local function AfterLoad()
    if not Settled() then return end
    TB.Migrate(true)
    Restore("loaded")
end
ns.On("VARIABLES_LOADED", function()
    varsLoaded = true
    AfterLoad()
end)
ns.On("PLAYER_ENTERING_WORLD", function()
    inWorld = true
    AfterLoad()
end)
ns.On("SETTINGS_LOADED", function()
    varsLoaded, inWorld = true, true
    AfterLoad()
end)

-- Fassung bis 05.12.2026: ezMailDB.tradeRestore = alter Wert, ohne Charakter. Übernommen nur, wenn der Client die CVar
-- für den ganzen Account hält – als Merker „*“ (so gab die alte Fassung ihn beim Einloggen zurück); zurückgestellt wird
-- er nach dem Laden nur, solange die CVar noch auf „blockiert“ steht. Hält der Client sie je Charakter, ist offen, wessen
-- Wert es war: Der zuerst eingeloggte Charakter verlöre womöglich seine eigene Wahl „blockiert“, und der wirklich
-- blockierte bekäme trotzdem nichts zurück. Darum verworfen – steht „Handel blockieren“ dann noch von der alten Fassung,
-- schaltet der Spieler es selbst aus. Speicherort unbekannt: warten bis nach dem Laden der Einstellungen (final), dann
-- wie je Charakter (wie TB.Key). → "taken" | "dropped" | nil (nichts zu tun oder wartet)
function TB.Migrate(final)
    local db = ns.db
    if type(db) ~= "table" or db.tradeRestore == nil then return nil end
    local old, scope = db.tradeRestore, TB.Scope()
    if type(old) == "string" and scope == nil and not final then return nil end
    db.tradeRestore = nil
    if type(old) ~= "string" then return "dropped" end
    if scope ~= "account" then
        TB.legacy = ("verworfen (%s), alter Wert %s"):format(
            scope == "char" and "CVar je Charakter" or "Speicherort unbekannt", old)
        return "dropped"
    end
    local list = Records(true)
    if list["*"] == nil then list["*"] = { old = old, set = BLOCKED } end
    TB.legacy = "übernommen als Merker für den Account, alter Wert " .. old
    return "taken"
end
ns.OnReady(function() TB.Migrate() end)

ns.OnSettingChanged(function(key)
    if key ~= "blockTrades" then return end
    if ns.S.blockTrades then Block() else Restore("switch") end
end)

-- Hinweis am Briefkasten (ezCores Hinweis-Helfer, einmal je Account; Gesamtreview 18.11.2026, T1-3; Entscheidung 2 des Nutzers vom 18.11.2026: Hinweis auch für Abläufe ohne Klick, die nie
-- ab Werk an waren, sofern sie senden oder Blizzards Zustände umstellen; reine Anzeigen ohne Hinweis):
-- „Handel am Briefkasten blockieren“ stellt Blizzards Einstellung „Handel blockieren“ ohne Klick um.
function ns.RegisterTradeBlockHint()
    local Hint = ezCore.OptInHint
    if not (Hint and Hint.RegisterSetting) then return false end
    return Hint.RegisterSetting("ezMail", ns, "blockTrades", { window = "mail" })
end
ns.RegisterTradeBlockHint()

ns.OnStatus(function()
    local line = L.STATUS_TRADE:format(ns.S.blockTrades and L.YES or L.NO, tostring(GetValue(CVAR)))
    local old = TB.Pending()
    if old ~= nil then line = line .. " · " .. L.STATUS_TRADE_PENDING:format(tostring(old)) end
    return line
end)

-- Prüfschritt „/ez debug pruefe handel“ (Entwicklerwerkzeug, Ausgabe nur deutsch): CVar jetzt, wo der Client sie
-- speichert, gemerkter Wert, Zustand des Briefkastens (laut ezMail, Blizzards Fenster und Client), welche Signale in
-- welcher Reihenfolge ankamen und was mit einem alten Merker geschah. Ein Öffnungssignal nach dem Schließen zeigt sich als
-- letzter Eintrag „… (Client: nein)“ unter „Letzte Signale“; ein fehlendes Schließsignal als fehlender Eintrag.
-- out(beschriftung, wert, erwartet) wie bei ezCore.Debug.AddCheck
function TB.Check(out)
    local on = ns.S ~= nil and ns.S.blockTrades == true
    out("Schalter „Handel am Briefkasten blockieren“", on)
    out("blockTrades jetzt", GetValue(CVAR), (mailOpen and on) and BLOCKED or nil)
    local scope = TB.Scope()
    out("Gespeichert je", scope == "char" and "Charakter" or scope == "account" and "Account"
        or "unbekannt (gilt als je Charakter)")
    local key = TB.Key()
    local old, set = TB.Pending(key)
    out("Gemerkter Wert des Spielers", old == nil and "keiner"
        or (tostring(old) .. " (von ezMail gesetzt: " .. tostring(set) .. ")"), not mailOpen and "keiner" or nil)
    local others = 0
    for k in pairs(Records(false) or {}) do
        if k ~= key then others = others + 1 end
    end
    out("Merker anderer Charaktere", others)
    out("Briefkasten offen (ezMail)", mailOpen)
    local frame = rawget(_G, "MailFrame")
    local shown = type(frame) == "table" and type(frame.IsShown) == "function" and frame:IsShown()
    out("Blizzards Postfenster sichtbar", shown)
    local client, expect = TB.ClientMailOpen(), nil
    if client ~= nil then expect = mailOpen end
    out("Briefkasten laut Client", client == nil and "unbekannt" or client, expect)
    local s = TB.seen
    out("Signale seit dem Laden", ("MAIL_SHOW %d, Interaktion auf %d, MAIL_CLOSED %d, Interaktion zu %d, "
        .. "Postfenster zu %d, Welt verlassen %d, Öffnen ohne Briefkasten laut Client %d"):format(
        s.show, s.interaction, s.closed, s.hide, s.frame, s.leave, s.noClient))
    out("Letzte Signale (das neueste zuletzt)", #TB.trail > 0 and table.concat(TB.trail, ", ") or "keine")
    out("Gespeicherte Einstellungen geladen", Settled(), true)
    out("Letztes Zurückstellen", TB.last or "noch keins")
    local db = ns.db
    out("Alter Merker ohne Charakter (bis 05.12.2026)", TB.legacy
        or (type(db) == "table" and db.tradeRestore ~= nil and "wartet, bis der Speicherort bekannt ist")
        or "keiner seit dem Laden")
end

if Core.Debug and Core.Debug.AddCheck then
    Core.Debug.AddCheck("handel", {
        owner = "ezMail", combat = true,
        title = "Handel blockieren am Briefkasten: CVar, gemerkter Wert, Briefkasten",
        run = function(out) TB.Check(out) end,
    })
end
