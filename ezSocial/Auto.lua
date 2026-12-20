local _, ns = ...
local L = ns.L
local Core = ezCore

--[[
    Kleine Helfer, je ein sichtbarer Schalter auf der Einstellungsseite (der Bereitschafts-Timer ist eine reine Anzeige
    und immer an; Prüfung der Einstellungen vom 19.11.2026, Nr. 28). Eigener Code auf Blizzards Aufrufen und ezCores
    Diensten:
      - Bereitschafts-Timer: Restzeit unter Blizzards Bereitschaftscheck und unter dem PvP-Beitrittsfenster
      - Beschwörung annehmen: nach 10 Sekunden, außer du lehnst vorher ab; nur, wenn Blizzards Knopf „Annehmen“ es
        auch dürfte (nicht im Kampf – dann danach –, nicht ohne Teleport, etwa auf dem Flugweg – dann sobald es geht);
        Blizzards Dialog geht erst zu, wenn die Beschwörung erledigt ist; aus dem Startgebiet nie selbst
      - Wiederbelebung annehmen: außer der Helfer steckt selbst im Kampf
      - Duelle (auch auf Leben und Tod) und Gruppeneinladungen von Fremden ablehnen (Freunde, Battle.net-Freunde und
        Gilde dürfen; Einladungen dazu von Spielern, die du in den letzten 15 Minuten angeschrieben hast, und von allen,
        solange du in „Gruppe suchen“ eingetragen bist)
    Ist derselbe Schalter in Leatrix Plus an, hält sich ezSocial zurück (ns.Active, Erkennung über Core.WhoHandles).
    Blizzards Dialoge schließt ezSocial danach mit Blizzards eigenem StaticPopup_Hide (ns.HidePopup).
]]

local Auto = {}
ns.Auto = Auto

Auto.SUMMON_DELAY = 10

---------------------------------------------------------------------------
-- Bereitschafts-Timer
---------------------------------------------------------------------------

-- Leiste mit Restzeit unter einem Blizzard-Fenster: ezCores Zeitbalken (Core.NewTimerBar – dieselbe Optik wie die
-- Flugleiste und die Schlachtfeld-Timer, Gesamtreview T9-8), an das Fenster gehängt; Restzeit als Text im Balken.
function Auto.NewTimerBar(owner)
    local bar = Core.NewTimerBar(owner, { role = "normal" })
    bar:ClearAllPoints()
    bar:SetPoint("TOPLEFT", owner, "BOTTOMLEFT", 6, -4)
    bar:SetPoint("TOPRIGHT", owner, "BOTTOMRIGHT", -6, -4)
    -- Tooltip: was die Leiste zeigt und wer sie zeigt (Entscheidung „Tooltips an jedem Teil“; ohne eigenen Schalter
    -- seit der Prüfung der Einstellungen vom 19.11.2026)
    bar:EnableMouse(true)
    -- mit gesperrter Restzeit darunter der Grund (P4-ezSocial-01)
    bar:SetScript("OnEnter", function(self)
        Core.ShowTip(self, L.READY_TIMER, self.locked and (L.TIMER_TIP .. "\n\n" .. L.READY_TIMER_LOCKED_TIP) or L.TIMER_TIP)
    end)
    bar:SetScript("OnLeave", GameTooltip_Hide)
    bar:Hide()
    bar:SetScript("OnUpdate", function(self)
        if self.locked then return end      -- gesperrte Restzeit: nichts zu zählen (ShowLocked)
        local left = (self.endsAt or 0) - Core.Uptime()
        if left <= 0 then
            self:Hide()
            return
        end
        self:SetTime(left, self.total)
    end)
    function bar:Start(seconds)
        seconds = Core.Num(seconds)
        if not seconds or seconds <= 0 then self:Hide() return false end
        if self.locked then
            self.locked = nil
            self:SetRole("normal")
        end
        self.endsAt = Core.Uptime() + seconds
        self.total = seconds
        self:SetTime(seconds, seconds)
        self:Show()
        return true
    end
    -- Restzeit nicht lesbar (P4-ezSocial-01): die Leiste bleibt sichtbar – voll, grau, mit dem Grund als Text im Balken
    -- und im Tooltip – statt still zu fehlen. Sie verschwindet mit Blizzards Fenster (Eltern) bzw. bei
    -- READY_CHECK_FINISHED; ein neuer Start mit lesbarer Zeit macht sie wieder zur Restzeit-Leiste.
    function bar:ShowLocked(text)
        self.locked, self.endsAt, self.total = true, nil, nil
        self:SetRole("gray")
        self:SetMinMaxValues(0, 1)
        self:SetValue(1)
        self.Text:SetText(text)
        self:Show()
        return true
    end
    return bar
end

local pvpBar, readyBar

local function PvPShown(_, index)
    if not ns.Active("readyTimer") or not _G.PVPReadyDialog then return end
    pvpBar = pvpBar or Auto.NewTimerBar(_G.PVPReadyDialog)
    local left = type(GetBattlefieldPortExpiration) == "function" and Core.Num(GetBattlefieldPortExpiration(index))
    pvpBar:Start(left)
end

local function ReadyCheckOwner()
    local listener = _G.ReadyCheckListenerFrame
    if listener and listener:IsShown() then return listener end
    return _G.ReadyCheckFrame
end

--[[
    Restzeit des Bereitschaftschecks (P4-ezSocial-01). Laut Blizzards Forever-Doku (PartyInfoDocumentation.lua, Build
    1.60.1.71427) ist READY_CHECK „SecretInChatMessagingLockdown“: initiatorName und readyCheckTimeLeft sind während der
    Chat-Sperre für Addons gesperrt – laut SecretPredicatesDocumentation.lua bei Bosskampf, Mythisch+ und PvP-Match sowie
    in Dungeon und Schlachtzug, also gerade dort, wo Bereitschaftschecks laufen. Bis zum 15.12.2026 fehlte die Leiste
    dann still. Jetzt: zuerst die Zeit aus dem Ereignis (zuerst auf gesperrt geprüft, Leitlinie 6), sonst ersatzweise
    Blizzards GetReadyCheckTimeLeft (im Client vorhanden laut tools/daten/blizzard/namen.lua, nicht dokumentiert; Blizzards
    CompactUnitFrame.lua fragt es); ob es während der Sperre lesbar ist, zeigt erst das Spiel (Prüfschritt „bereitschaft“).
    Ist beides gesperrt, zeigt die Leiste den Grund (bar:ShowLocked).
      Auto.ReadyTimeLeft(timeLeft) → Sekunden | nil, info = { at, eventSecret, fallback (Abfrage vorhanden),
        fallbackSecret, fallbackError, source = "event" | "fallback" | nil }
      Auto.lastReady → info des letzten Bereitschaftschecks samt shown = "time" | "locked" | "none" | "other" | "nowindow"
]]
function Auto.ReadyTimeLeft(timeLeft)
    local info = { at = Core.Uptime(), eventSecret = Core.IsSecret(timeLeft) }
    local left = Core.Num(timeLeft)
    if left and left > 0 then
        info.source = "event"
        return left, info
    end
    local fn = rawget(_G, "GetReadyCheckTimeLeft")
    info.fallback = type(fn) == "function"
    if info.fallback then
        local ok, value = pcall(fn)
        info.fallbackError = not ok
        info.fallbackSecret = ok and Core.IsSecret(value) or false
        local n = ok and Core.Num(value) or nil
        if n and n > 0 then
            info.source = "fallback"
            return n, info
        end
    end
    return nil, info
end

function Auto.ReadyCheck(timeLeft)
    if not ns.Active("readyTimer") then
        Auto.lastReady = { at = Core.Uptime(), eventSecret = Core.IsSecret(timeLeft), shown = "other" }
        return false
    end
    local owner = ReadyCheckOwner()
    if not (owner and owner:IsShown()) then
        Auto.lastReady = { at = Core.Uptime(), eventSecret = Core.IsSecret(timeLeft), shown = "nowindow" }
        return false
    end
    readyBar = readyBar or Auto.NewTimerBar(owner)
    if readyBar:GetParent() ~= owner then
        readyBar:SetParent(owner)
        readyBar:ClearAllPoints()
        readyBar:SetPoint("TOPLEFT", owner, "BOTTOMLEFT", 6, -4)
        readyBar:SetPoint("TOPRIGHT", owner, "BOTTOMRIGHT", -6, -4)
    end
    local left, info = Auto.ReadyTimeLeft(timeLeft)
    Auto.lastReady = info
    if left then
        info.shown = "time"
        return readyBar:Start(left)
    end
    if info.eventSecret or info.fallbackSecret then
        ns.NoteSecret("readycheck")
        info.shown = "locked"
        return readyBar:ShowLocked(L.READY_TIMER_LOCKED)
    end
    info.shown = "none"
    readyBar:Hide()
    return false
end

Auto.READY_SHOWN = { time = "die Restzeit", locked = "„Restzeit gesperrt“ (Chat-Sperre)", none = "nichts (keine Zeit gemeldet)",
    other = "nichts – ein anderes Addon zeigt den Timer", nowindow = "nichts – Blizzards Fenster war nicht offen" }

-- Prüfschritt „bereitschaft“ (/ez debug pruefe bereitschaft, nur lesen, auch im Kampf): Für den Spieltest
-- „Bereitschaftscheck im Dungeon“ – gilt die Chat-Sperre, war die Zeit im Ereignis gesperrt, trägt der Ersatz?
function Auto.ReportReady(out)
    out("Chat-Sperre laut ezCore (Core.ChatBlocked)", type(Core.ChatBlocked) == "function" and Core.ChatBlocked() or "fehlt")
    local fn = rawget(_G, "GetReadyCheckTimeLeft")
    out("GetReadyCheckTimeLeft vorhanden", type(fn) == "function")
    if type(fn) == "function" then
        local ok, value = pcall(fn)
        out("GetReadyCheckTimeLeft jetzt", not ok and "Fehler" or (Core.IsSecret(value) and "gesperrt" or tostring(value)))
    end
    local e = Auto.lastReady
    if not e then
        return out("Bereitschaftscheck", "noch keiner seit dem Laden – als Gruppenleiter /readycheck eingeben oder einen abwarten")
    end
    out("Letzter Bereitschaftscheck", Core.L.AGO:format(Core.Seconds(math.floor(Core.Uptime() - (e.at or Core.Uptime())))))
    out("Restzeit im Ereignis gesperrt", e.eventSecret == true)
    if e.fallback == nil then
        out("Ersatz GetReadyCheckTimeLeft", "nicht gebraucht")
    else
        out("Ersatz GetReadyCheckTimeLeft", not e.fallback and "fehlt im Client" or (e.fallbackError and "Fehler")
            or (e.fallbackSecret and "gesperrt") or (e.source == "fallback" and "lesbar, genommen") or "keine Zeit")
    end
    out("Leiste zeigt", Auto.READY_SHOWN[e.shown] or tostring(e.shown))
end
if Core.Debug and Core.Debug.AddCheck then
    Core.Debug.AddCheck("bereitschaft", {
        owner = "ezSocial", combat = true,
        title = "Bereitschafts-Timer: Chat-Sperre, Restzeit aus dem Ereignis und aus GetReadyCheckTimeLeft, was die Leiste zeigt",
        run = function(out) Auto.ReportReady(out) end,
    })
end

ns.On("READY_CHECK", function(_, _, timeLeft)
    -- Blizzard zeigt sein Fenster im selben Ereignis; danach anhängen.
    C_Timer.After(0, function() ns.Try("ReadyTimer", Auto.ReadyCheck, timeLeft) end)
end)
ns.On("READY_CHECK_FINISHED", function() if readyBar then readyBar:Hide() end end)

---------------------------------------------------------------------------
-- Beschwörung annehmen
---------------------------------------------------------------------------

local function SummonPending()
    local api = C_SummonInfo
    local left = api and api.GetSummonConfirmTimeLeft and Core.Num(api.GetSummonConfirmTimeLeft())
    return left ~= nil and left > 0
end

local function Summoner()
    local api = C_SummonInfo
    local name = api and api.GetSummonConfirmSummoner and Core.Plain(api.GetSummonConfirmSummoner())
    local area = api and api.GetSummonConfirmAreaName and Core.Plain(api.GetSummonConfirmAreaName())
    return name, area
end

local summonWaiting = nil     -- Beschwörer, auf dessen Annahme gewartet wird (Kampf)
local summonRetry = 0         -- Nummer des laufenden Wiederholens (ein neues ersetzt das alte)
local summonNoticed = nil     -- Beschwörer, dem der Hinweis „wartet“ schon galt

-- Blizzards drei Beschwörungs-Dialoge (Forever-Quelle Blizzard_StaticPopup_Game/GameDialogDefs.lua,
-- HideSummonConfirmationDialogs)
Auto.SUMMON_POPUPS = { "CONFIRM_SUMMON", "CONFIRM_SUMMON_SCENARIO", "CONFIRM_SUMMON_STARTING_AREA" }
Auto.SUMMON_RETRY = 1         -- Sekunden bis zum nächsten Versuch, solange Blizzard das Annehmen sperrt
Auto.SUMMON_CHECK = 0.5       -- nach dem Annehmen: so oft fragen, ob die Beschwörung erledigt ist …
Auto.SUMMON_CHECKS = 10       -- … und so viele Male (5 Sek.), dann bleibt Blizzards Dialog dem Spieler

-- Sperrt Blizzard gerade das Annehmen? Dieselbe Bedingung wie Blizzards Knopf „Annehmen“ in allen drei Dialogen
-- (OnUpdate: UnitAffectingCombat("player") or not PlayerCanTeleport() – etwa auf dem Flugweg; Prüfung vom 05.12.2026,
-- P3-ezSocial-01: vorher nahm ezSocial trotzdem an und schloss den Dialog). Gesperrte oder fehlerhafte Antworten gelten
-- als gesperrt; fehlt eine Abfrage im Client, zählt sie nicht. → "combat" (Kampfsperre), "fighting" (im Kampf ohne
-- Kampfsperre), "teleport" oder nil (annehmen geht)
function Auto.SummonBlocked()
    if Core.InCombat() then return "combat" end
    local affecting = rawget(_G, "UnitAffectingCombat")
    if type(affecting) == "function" then
        local ok, value = pcall(affecting, "player")
        if not ok or Core.Bool(value, true) then return "fighting" end
    end
    local can = rawget(_G, "PlayerCanTeleport")
    if type(can) == "function" then
        local ok, value = pcall(can)
        if not ok or Core.Bool(value, false) ~= true then return "teleport" end
    end
    return nil
end

-- Beschwörung aus dem Startgebiet (Blizzards Dialog CONFIRM_SUMMON_STARTING_AREA: „You will be unable to return to this
-- starting zone“)? fromEvent ist der zweite Wert von CONFIRM_SUMMON (skippingStartExperience). Gesperrt heißt ja (im
-- Zweifel nicht selbst annehmen), eine fehlende Abfrage nein.
function Auto.SkipsStartArea(fromEvent)
    if Core.Flag(fromEvent, true) == true then return true end
    local api = C_SummonInfo
    if not (api and type(api.IsSummonSkippingStartExperience) == "function") then return false end
    local ok, value = pcall(api.IsSummonSkippingStartExperience)
    if not ok then return false end
    return Core.Flag(value, true) == true
end

function Auto.HideSummonPopups()
    for _, which in ipairs(Auto.SUMMON_POPUPS) do ns.HidePopup(which) end
end

-- Nach dem Annehmen: Blizzards Dialoge erst schließen, wenn die Beschwörung erledigt ist (GetSummonConfirmTimeLeft 0).
-- ConfirmSummon gibt nichts zurück; steht sie nach SUMMON_CHECKS Versuchen noch an, bleibt der Dialog dem Spieler.
function Auto.WatchSummon(left)
    left = left or Auto.SUMMON_CHECKS
    C_Timer.After(Auto.SUMMON_CHECK, function()
        if not SummonPending() then
            Auto.HideSummonPopups()
        elseif left > 1 then
            Auto.WatchSummon(left - 1)
        end
    end)
end

-- Solange Blizzard das Annehmen sperrt (ohne Kampfsperre): jede Sekunde neu versuchen. Auto.ConfirmSummon hört von selbst
-- auf, wenn die Beschwörung abgelaufen, abgelehnt oder eine andere ist; ein neues Wiederholen, ein neues CONFIRM_SUMMON
-- und das Annehmen beenden das alte (summonRetry).
function Auto.RetrySummon(expected, why)
    summonRetry = summonRetry + 1
    local mine = summonRetry
    if why == "teleport" and summonNoticed ~= (expected or true) then
        summonNoticed = expected or true
        ns.Print(L.SUMMON_WAIT:format(expected or "?"))
    end
    C_Timer.After(Auto.SUMMON_RETRY, function()
        if mine ~= summonRetry then return end
        ns.Try("Summon", Auto.ConfirmSummon, expected)
    end)
end

function Auto.ConfirmSummon(expected)
    if not ns.Active("acceptSummon") or not SummonPending() then return false end
    local name = Summoner()
    if expected and name ~= expected then return false end
    if Auto.SkipsStartArea() then return false end
    local blocked = Auto.SummonBlocked()
    if blocked == "combat" then
        summonWaiting = name or true
        ns.AfterCombat(Auto.SummonAfterCombat, "summon")   -- ezCores Reihe statt eines eigenen Zuhörers
        return false
    end
    summonWaiting = nil
    if blocked then
        Auto.RetrySummon(name, blocked)
        return false
    end
    summonRetry = summonRetry + 1    -- ein noch laufendes Wiederholen endet
    C_SummonInfo.ConfirmSummon()
    Auto.WatchSummon()
    return true
end

ns.On("CONFIRM_SUMMON", function(_, _, skippingStart)
    if not ns.Active("acceptSummon") or not (C_SummonInfo and C_SummonInfo.ConfirmSummon) then return end
    local name, area = Summoner()
    -- Eine neue Beschwörung beginnt von vorn: Der Zeitgeber einer früheren, ein laufendes Wiederholen und das Warten auf
    -- das Kampfende enden, sonst nähme ezSocial vor den angekündigten 10 Sek. an (Nachprüfung zu P3-ezSocial-01)
    summonRetry = summonRetry + 1
    local mine = summonRetry
    summonNoticed, summonWaiting = nil, nil
    if Auto.SkipsStartArea(skippingStart) then
        -- Aus dem Startgebiet nur mit eigenem Klick, ezSocial gibt nur den Hinweis (P3-ezSocial-01; Entscheidung des
        -- Nutzers vom 14.12.2026: „Nein, nur Hinweis (Empfohlen)“)
        ns.Print(L.SUMMON_START_AREA:format(name or "?", area or "?"))
        return
    end
    ns.Print(L.SUMMON_SOON:format(name or "?", area or "?", Auto.SUMMON_DELAY))
    C_Timer.After(Auto.SUMMON_DELAY, function()
        if mine ~= summonRetry then return end
        ns.Try("Summon", Auto.ConfirmSummon, name)
    end)
end)

-- Nach dem Kampf (Core.AfterCombat): die im Kampf gemerkte Beschwörung annehmen, wenn sie noch ansteht.
function Auto.SummonAfterCombat()
    if not summonWaiting then return false end
    local expected = summonWaiting ~= true and summonWaiting or nil
    return Auto.ConfirmSummon(expected)
end

---------------------------------------------------------------------------
-- Wiederbelebung annehmen
---------------------------------------------------------------------------

-- Steckt der Helfer selbst im Kampf? Unbekannt oder geheim gilt als ja (dann lieber selbst klicken).
local function HelperInCombat(name)
    if type(UnitAffectingCombat) ~= "function" or type(name) ~= "string" then return false end
    local ok, value = pcall(UnitAffectingCombat, name)
    if not ok then return false end
    return Core.Bool(value, true)
end

function Auto.AcceptResurrect(name)
    if not ns.Active("acceptResurrect") or type(AcceptResurrect) ~= "function" then return false end
    if not Core.Usable(name) or HelperInCombat(name) then return false end
    local delay = type(GetCorpseRecoveryDelay) == "function" and Core.Num(GetCorpseRecoveryDelay()) or 0
    if delay > 0 then
        C_Timer.After(delay + 0.2, function() ns.Try("Resurrect", Auto.AcceptResurrect, name) end)
        return false
    end
    AcceptResurrect()
    for _, which in ipairs({ "RESURRECT", "RESURRECT_NO_SICKNESS", "RESURRECT_NO_TIMER" }) do ns.HidePopup(which) end
    return true
end

ns.On("RESURRECT_REQUEST", function(_, name) Auto.AcceptResurrect(name) end)

---------------------------------------------------------------------------
-- Duelle und Einladungen von Fremden ablehnen
---------------------------------------------------------------------------

-- Trägt ein Kontakt (Freund, Battle.net-Freund, Gilde) diesen Vornamen? Nur für Namen ohne Nachnamen.
-- Weiterleitung auf ezCores Vornamen-Verzeichnis (SOCIAL-03): Core.Contacts.FirstNameCount zählt einmal je
-- Neubau des Kontakt-Index, statt bei jedem Duell oder jeder Einladung alle Listen neu abzufragen.
function Auto.SharesFirstName(first)
    if Core.IsSecret(first) or type(first) ~= "string" then return false end
    return (Core.Contacts.FirstNameCount(first) or 0) > 0
end

-- Fremd = in keiner Liste (Freunde, Battle.net, Gilde). Forever nennt in Ereignissen mitunter nur den
-- Vornamen; die Kontakte stehen mit vollem Namen im Index (Vollprüfung V-128). Deshalb zuerst ergänzen
-- (Core.CompleteName: genau ein Kontakt mit diesem Vornamen) – und im Zweifel, wenn mehrere Kontakte so
-- heißen, nicht ablehnen. Alle drei Abfragen lesen ezCores Kontakt-Index; der baut nach einer Kontaktänderung
-- frühestens Core.Contacts.INTERVAL nach dem letzten Neubau neu. Ist er nach den Abfragen noch veraltet (ein
-- eben hinzugekommener Freund oder ein neues Gildenmitglied fehlt womöglich), im Zweifel nicht ablehnen.
-- Mit GUID (PARTY_INVITE_REQUEST nennt sie, P3-ezSocial-05) entscheidet zuerst der Client: ezCores
-- Core.ContactSourceByGUID fragt wie Blizzard Battle.net-Freunde, Freunde und Gilde direkt. Ein Treffer heißt nicht fremd;
-- sagen alle drei nein, ist er fremd – auch wenn ein Kontakt denselben Vornamen trägt –, außer der Name aus dem Ereignis
-- ist schon voll und steht so im Kontakt-Index. Ist die GUID gesperrt, fehlt sie oder bleibt eine Abfrage unbeantwortet,
-- gilt der Weg über den Namen wie oben.
function Auto.IsStranger(name, guid)
    if type(name) ~= "string" or Core.IsSecret(name) then return false end
    local byGUID = nil
    if type(Core.ContactSourceByGUID) == "function" then byGUID = Core.ContactSourceByGUID(guid) end
    if byGUID then return false end
    if byGUID == false then
        local given = Core.FullName(name)
        if given and not Core.MissingSurname(given) and ns.ContactSource(given) ~= nil then return false end
        return true
    end
    local full = Core.CompleteName(Core.FullName(name) or name)
    if ns.ContactSource(full) ~= nil then return false end
    if Core.MissingSurname(full) and Auto.SharesFirstName(full) then return false end
    if Core.Contacts.State() == true then return false end
    return true
end

-- Duell-Anfragen und Blizzards Dialog dazu. Das Duell auf Leben und Tod (Mak'gora) leitet Blizzards Forever-Oberfläche
-- schon weiter (Blizzard_Game/Camelot/EventRouting.lua, Dialog nur mit C_GameRules.IsHardcoreActive(), Ablehnen dort
-- CancelDuel); ezSocial lehnt es von Fremden genauso ab (P3-ezSocial-06; heute ohne Hardcore-Regel nur Vorsorge).
Auto.DUEL_POPUPS = { DUEL_REQUESTED = "DUEL_BLOCKED", DUEL_TO_THE_DEATH_REQUESTED = "DUEL_DEATH_BLOCKED" }

-- popup: Blizzards Dialog bzw. das Ereignis (Standard DUEL_REQUESTED)
function Auto.Duel(name, popup)
    if not ns.Active("blockDuels") or type(CancelDuel) ~= "function" or not Auto.IsStranger(name) then return false end
    popup = Auto.DUEL_POPUPS[popup] and popup or "DUEL_REQUESTED"
    CancelDuel()
    ns.HidePopup(popup)
    ns.Print(L[Auto.DUEL_POPUPS[popup]]:format(name, Core.SettingsPathText(ns.moduleName or "ezSocial", "OPT_HEADER_AUTO", "OPT_blockDuels", L)))
    return true
end

---------------------------------------------------------------------------
-- Einladungen von Fremden, die du suchst (Prüfung vom 05.12.2026, P3-ezSocial-09; Entscheidung des Nutzers vom
-- 14.12.2026: „Angeschriebene + LFG (Empfohlen)“)
---------------------------------------------------------------------------

-- Wer bei einem Fremden mitspielen will, schreibt den Leiter an (Blizzards Knopf „Nachricht“ in „Durchsuchen“, der Reiter
-- „Aus dem Chat“, der Knopf „Gespräch“) und bekommt eine gewöhnliche Einladung (PARTY_INVITE_REQUEST) – eine Bewerbung
-- mit eigenem Einladungsfenster gibt es in Forevers Gruppensuche nicht (Blizzard_LFGVanilla_Browse.lua: „Nachricht“ ruft
-- SendTell, „Einladen“ InviteUnit). Wer sich in „Gruppe suchen“ einträgt, wird von Leitern direkt eingeladen. Vorher
-- lehnte „Einladungen von Fremden ablehnen“ genau diese Einladungen still ab. Jetzt gehen durch:
--   - Spieler, die du in den letzten 15 Minuten angeschrieben hast. Gezählt wird jedes gesendete Flüstern
--     (CHAT_MSG_WHISPER_INFORM, ChatInfoDocumentation.lua: über ezChat, Blizzards Knopf „Nachricht“ oder /w), nicht ein nur
--     geöffnetes Gespräch. Name und GUID stehen nur im Speicher, nie in ezSocialDB, und fallen nach 15 Minuten heraus.
--     (ezChat führt Gespräche nur, wenn es läuft und den Verlauf behält – darum eine eigene kleine Liste.)
--   - alle, solange du in „Gruppe suchen“ eingetragen bist (C_LFGList.HasActiveEntryInfo, LFGListInfoDocumentation.lua;
--     Blizzards Gruppensuche fragt dasselbe).
Auto.WHISPERED_KEEP = 15 * 60    -- Sekunden
Auto.whispered = {}              -- [voller Name, klein] = { name = voller Name, guid = GUID oder nil, at = Core.Uptime() }

local function Readable(value)
    if Core.IsSecret(value) or type(value) ~= "string" or value == "" then return nil end
    return value
end

-- Einträge älter als 15 Minuten entfernen.
function Auto.PruneWhispered(now)
    now = now or Core.Uptime()
    for key, entry in pairs(Auto.whispered) do
        if now - entry.at > Auto.WHISPERED_KEEP then Auto.whispered[key] = nil end
    end
end

-- Ein gesendetes Flüstern merken (Empfänger und seine GUID aus CHAT_MSG_WHISPER_INFORM; gesperrte Werte zählen nicht).
-- → der gemerkte volle Name oder nil
function Auto.NoteWhisper(target, guid)
    local raw = Readable(target)
    local full = raw and Core.FullName(raw)
    if not full then return nil end
    local now = Core.Uptime()
    Auto.PruneWhispered(now)
    Auto.whispered[full:lower()] = { name = full, guid = Readable(guid), at = now }
    return full
end

-- Vorname klein (Forever nennt in Ereignissen mitunter nur ihn; ohne Nachnamen-Regel der ganze Name).
local function FirstLower(full)
    return (Core.FirstName(full) or full):lower()
end

-- Hast du diesen Spieler in den letzten 15 Minuten angeschrieben? Zuerst über die GUID; dann über den vollen Namen. Fehlt
-- auf einer Seite der Nachname, zählt der Vorname (tragen ihn mehrere Angeschriebene, im Zweifel ja – angeschrieben hast
-- du sie alle). Kennen beide Seiten eine GUID und weichen sie ab, ist es ein anderer Spieler. → der gemerkte Name oder nil
function Auto.Whispered(name, guid)
    Auto.PruneWhispered()
    guid = Readable(guid)
    if guid then
        for _, entry in pairs(Auto.whispered) do
            if entry.guid == guid then return entry.name end
        end
    end
    local raw = Readable(name)
    local full = raw and Core.FullName(raw)
    if not full then return nil end
    local function Other(entry) return guid ~= nil and entry.guid ~= nil and entry.guid ~= guid end
    local exact = Auto.whispered[full:lower()]
    if exact and not Other(exact) then return exact.name end
    local first = FirstLower(full)
    for _, entry in pairs(Auto.whispered) do
        if not Other(entry) and (Core.MissingSurname(full) or Core.MissingSurname(entry.name))
            and FirstLower(entry.name) == first then
            return entry.name
        end
    end
    return nil
end

-- Bist du in „Gruppe suchen“ eingetragen? Gesperrte Antwort oder Fehler: ja (im Zweifel nicht ablehnen); fehlt die
-- Abfrage im Client: nein.
function Auto.Listed()
    local api = rawget(_G, "C_LFGList")
    local fn = type(api) == "table" and api.HasActiveEntryInfo or nil
    if type(fn) ~= "function" then return false end
    local ok, value = pcall(fn)
    if not ok then return true end
    return Core.Flag(value, true) == true
end

-- Darf dieser Fremde trotz „Einladungen von Fremden ablehnen“ einladen? → "listed" (du bist eingetragen), "whispered"
-- (angeschrieben) oder nil
function Auto.LetsThrough(name, guid)
    if Auto.Listed() then return "listed" end
    if Auto.Whispered(name, guid) then return "whispered" end
    return nil
end

-- Werte: text, playerName, languageName, channelName, playerName2, specialFlags, zoneChannelID, channelIndex,
-- channelBaseName, languageID, lineID, guid (ChatInfoDocumentation.lua)
ns.On("CHAT_MSG_WHISPER_INFORM", function(_, _, target, _, _, _, _, _, _, _, _, _, guid)
    Auto.NoteWhisper(target, guid)
end)

-- Nach DeclineGroup schließt ezSocial, was Blizzard für die Einladung zeigt (Mainline/EventImplementation.lua,
-- HandlePartyInviteRequest): mit Rollen das Sonderfenster LFGInvitePopup, sonst den Dialog PARTY_INVITE – wie Blizzard
-- bei PARTY_INVITE_CANCEL beides (P3-ezSocial-02; vorher blieb das Rollenfenster stehen, und der Name
-- „PARTY_INVITE_XREALM“ war ein Dialog, den es im Forever-Build nicht gibt).
-- guid: der achte Wert von PARTY_INVITE_REQUEST (inviterGUID, PartyInfoDocumentation.lua; P3-ezSocial-05)
-- Angeschriebene und alle, solange du eingetragen bist, gehen durch (Auto.LetsThrough, P3-ezSocial-09).
-- → true, wenn abgelehnt; dazu das Ergebnis als Kennung aus Auto.INVITE_OUTCOMES (der Prüfschritt „einladung“ zeigt es)
function Auto.Invite(name, guid)
    if not ns.Active("blockInvites") then
        return false, (ns.Enabled("blockInvites") and ns.HandledBy("blockInvites") ~= nil) and "foreign" or "off"
    end
    if type(DeclineGroup) ~= "function" then return false, "noapi" end
    if not Auto.IsStranger(name, guid) then return false, "notstranger" end
    local reason = Auto.LetsThrough(name, guid)
    if reason then return false, reason end
    DeclineGroup()
    ns.HidePopup("PARTY_INVITE")
    ns.HideSpecialPopup("LFGInvitePopup")
    ns.Print(L.INVITE_BLOCKED:format(name, Core.SettingsPathText(ns.moduleName or "ezSocial", "OPT_HEADER_AUTO", "OPT_blockInvites", L)))
    return true, "declined"
end

-- Ergebnis von Auto.Invite für den Prüfschritt „einladung“ (Diagnose, nur deutsch). Festgehalten wird es bei der
-- Einladung selbst (PARTY_INVITE_REQUEST unten, in Auto.last): Wer danach den Eintrag in „Gruppe suchen“ zurückzieht, die
-- Einladung annimmt oder die 15 Minuten verstreichen lässt, sieht trotzdem, warum sie durchging.
Auto.INVITE_OUTCOMES = {
    declined = "abgelehnt – fremd",
    listed = "durchgelassen – eingetragen in „Gruppe suchen“",
    whispered = "durchgelassen – in den letzten 15 Min. angeschrieben",
    notstranger = "durchgelassen – nicht fremd laut ezSocial (Kontakt, gesperrter Name oder Kontakte noch nicht geladen)",
    off = "durchgelassen – Schalter „Einladungen von Fremden ablehnen“ aus",
    foreign = "durchgelassen – ein anderes Addon übernimmt den Schalter",
    noapi = "durchgelassen – DeclineGroup fehlt im Client",
}
function Auto.OutcomeText(outcome)
    local text = outcome and Auto.INVITE_OUTCOMES[outcome]
    if not text then return "nicht festgehalten" end
    return text .. " (" .. outcome .. ")"
end

---------------------------------------------------------------------------
-- Prüfschritt „einladung“ (/ez debug pruefe einladung): was Forever in den Ereignissen nennt
---------------------------------------------------------------------------

-- Zuletzt erhaltene Anfrage je Ereignis, nur im Speicher (nie in ezSocialDB): Name und Zeit, bei PARTY_INVITE_REQUEST
-- dazu GUID und Rollen (setzt Forever sie, zeigt Blizzard das Rollenfenster LFGInvitePopup; P3-ezSocial-02), bei Duellen
-- Blizzards GetDuelerInfo() (nennt es bei einem normalen Duell eine GUID? P3-ezSocial-05). Werte bleiben, wie sie kamen,
-- auch gesperrte; ausgegeben werden sie über ezCores Ausgabe (gesperrt heißt dort „gesperrt“).
Auto.LAST_EVENTS = { "PARTY_INVITE_REQUEST", "DUEL_REQUESTED", "DUEL_TO_THE_DEATH_REQUESTED" }
Auto.last = {}
function Auto.Remember(event, name, extra)
    local entry = type(extra) == "table" and extra or {}
    entry.name, entry.at = name, Core.Uptime()
    Auto.last[event] = entry
    return entry
end

local function DuelerInfo()
    local fn = rawget(_G, "GetDuelerInfo")
    if type(fn) ~= "function" then return {} end
    local ok, guid, level = pcall(fn)
    if not ok then return {} end
    return { duelerGUID = guid, duelerLevel = level }
end

-- Ausgabe des Prüfschritts (Diagnose, nur deutsch). → true, wenn es seit dem Laden ein Ereignis gab
function Auto.ReportLast(out)
    local any = false
    for _, event in ipairs(Auto.LAST_EVENTS) do
        local e = Auto.last[event]
        if e then
            any = true
            local plain = not Core.IsSecret(e.name) and type(e.name) == "string" and e.name or nil
            local full = plain and (Core.FullName(plain) or plain)
            out(event .. ": Name im Ereignis", e.name)
            out("  vor Sekunden", math.floor(Core.Uptime() - e.at + 0.5))
            out("  Bindestrich im Namen", plain and plain:find("-", 1, true) ~= nil)
            out("  voller Name (Core.FullName)", full)
            out("  ohne Nachnamen (Core.MissingSurname)", full and Core.MissingSurname(full))
            out("  ergänzt (Core.CompleteName)", full and (Core.CompleteName(full)))
            out("  Vorname eines Kontakts (Auto.SharesFirstName)", full and Auto.SharesFirstName(full))
            if event == "PARTY_INVITE_REQUEST" then
                out("  GUID", e.guid)
                out("  Kontakt laut GUID (Core.ContactSourceByGUID)", (Core.ContactSourceByGUID(e.guid)))
                out("  Rolle Tank", e.tank)
                out("  Rolle Heiler", e.healer)
                out("  Rolle Schaden", e.damage)
            else
                out("  GUID laut GetDuelerInfo", e.duelerGUID)
                out("  Stufe laut GetDuelerInfo", e.duelerLevel)
            end
            out("  fremd laut ezSocial (Auto.IsStranger)", Auto.IsStranger(e.name, e.guid))
            if event == "PARTY_INVITE_REQUEST" then
                -- P3-ezSocial-09: angeschrieben bzw. eingetragen – dann bleibt die Einladung auch von Fremden stehen. Das
                -- Ergebnis gilt für den Augenblick der Einladung; die beiden Zeilen „jetzt:“ rechnen mit dem Stand von jetzt.
                out("  Ergebnis bei der Einladung (Auto.Invite)", Auto.OutcomeText(e.outcome))
                out("  jetzt: angeschrieben (Auto.Whispered)", Auto.Whispered(e.name, e.guid) or "nein")
                out("  jetzt: durchgelassen (Auto.LetsThrough)", Auto.LetsThrough(e.name, e.guid) or "nein")
            end
        end
    end
    if not any then out("Ereignis", "noch keins seit dem Laden – erst zum Duell fordern oder in eine Gruppe einladen lassen") end
    Auto.PruneWhispered()
    local names = {}
    for _, entry in pairs(Auto.whispered) do names[#names + 1] = entry.name end
    table.sort(names)
    out("angeschrieben in den letzten 15 Min.", #names > 0 and table.concat(names, ", ") or "niemand")
    out("eingetragen in „Gruppe suchen“ (C_LFGList.HasActiveEntryInfo)", Auto.Listed())
    out("Schalter „Duelle von Fremden ablehnen“", ns.Enabled("blockDuels"))
    out("Schalter „Einladungen von Fremden ablehnen“", ns.Enabled("blockInvites"))
    return any
end
if Core.Debug and Core.Debug.AddCheck then
    Core.Debug.AddCheck("einladung", {
        owner = "ezSocial", combat = true,
        title = "Einladung und Duell: was das letzte Ereignis nennt (Name, GUID, Rollen)",
        run = function(out) Auto.ReportLast(out) end,
    })
end

ns.On("DUEL_REQUESTED", function(_, name)
    Auto.Remember("DUEL_REQUESTED", name, DuelerInfo())
    Auto.Duel(name)
end)
ns.On("DUEL_TO_THE_DEATH_REQUESTED", function(_, name)
    Auto.Remember("DUEL_TO_THE_DEATH_REQUESTED", name, DuelerInfo())
    Auto.Duel(name, "DUEL_TO_THE_DEATH_REQUESTED")
end)
-- Werte: name, tank, healer, damage, isXRealm, isXShard, allowMultipleRoles, inviterGUID, isQuestSessionActive
ns.On("PARTY_INVITE_REQUEST", function(_, name, tank, healer, damage, _, _, _, guid)
    local entry = Auto.Remember("PARTY_INVITE_REQUEST", name, { guid = guid, tank = tank, healer = healer, damage = damage })
    local _, outcome = Auto.Invite(name, guid)
    entry.outcome = outcome
end)

---------------------------------------------------------------------------
-- Anmelden
---------------------------------------------------------------------------

local pvpHooked = false
function Auto.HookPvP()
    if pvpHooked or type(PVPReadyDialog_Display) ~= "function" then return pvpHooked end
    pvpHooked = true
    hooksecurefunc("PVPReadyDialog_Display", function(...) ns.Try("PvPTimer", PvPShown, ...) end)
    if _G.PVPReadyDialog then
        _G.PVPReadyDialog:HookScript("OnHide", function() if pvpBar then pvpBar:Hide() end end)
    end
    return true
end

ns.OnReady(function()
    if not Auto.HookPvP() then ns.WhenAddOnLoaded("Blizzard_LFGUtil", Auto.HookPvP) end
end)

-- Hinweis an Blizzards Freundesliste (ezCores Hinweis-Helfer, einmal je Account; Gesamtreview 18.11.2026, T1-3; Entscheidung 2 des Nutzers vom 18.11.2026: Hinweis auch für Abläufe ohne Klick, die nie
-- ab Werk an waren, sofern sie senden oder Blizzards Zustände umstellen; reine Anzeigen ohne Hinweis):
-- Beschwörung und Wiederbelebung annehmen, Duelle und Einladungen von Fremden ablehnen antworten ohne Klick auf eine
-- Anfrage. Der Bereitschafts-Timer ist nur Anzeige und bekommt keinen. Nur, solange kein anderes Addon (heute Leatrix
-- Plus) dieselbe Funktion erledigt. Hat die Umstellung vom 03.12.2026 einen Ablehner ausgeschaltet
-- (ns.MigrateStrangersOff), nennt die Blase das (switchedOff) – nur, wenn sie noch kommt: wer sie gesehen hat, bekommt
-- sie nicht noch einmal, dem sagt es die Chatzeile beim Anmelden (ns.StrangersOffNotice).
Auto.OPTIN = { "acceptSummon", "acceptResurrect", "blockDuels", "blockInvites" }
function Auto.RegisterOptInHints()
    local Hint = Core.OptInHint
    if not (Hint and Hint.RegisterSetting) then return false end
    local all = true
    for _, key in ipairs(Auto.OPTIN) do
        all = Hint.RegisterSetting("ezSocial", ns, key, {
            window = "friends",
            applies = function() return ns.HandledBy(key) == nil end,
            switchedOff = function() return ns.StrangersWasOn(key) end,
        }) and all
    end
    return all
end
Auto.RegisterOptInHints()
