local _, ns = ...
local L = ns.L

--[[
    Uhr (Titan Clock): Server- und/oder Ortszeit, Zeitverschiebung, Datum,
    Tages- und Wochenreset, Stoppuhr/Wecker und Kalender per Klick.
    Verbesserungen: Zeit springt pünktlich um (Prüfung jede Sekunde statt alle
    30 Sekunden), halbe Stunden Verschiebung gehen auch ins Plus, Minimap-Uhr
    und Kalenderknopf bleiben dauerhaft ausgeblendet (Hook statt einmaligem Hide).
    Erster Start wie Blizzards Uhr (P3-ezPanel-07; Entscheidung des Nutzers vom 14.12.2026, „Ja (Empfohlen)“): Ortszeit
    oder Serverzeit und das 24-Stunden-Format kommen dann aus Blizzards Uhr-Einstellungen – den zwei Schaltern im
    Stoppuhr-Fenster, CVars timeMgrUseLocalTime und timeMgrUseMilitaryTime (wow-ui-source, Zweig forever, 71309:
    Blizzard_TimeManager/Mainline/Blizzard_TimeManager.lua:46-47, Kästchen in Blizzard_TimeManager.xml:139 und :154;
    Blizzard_FrameXMLUtil/GameTimeUtil.lua:10 und :88). Nur gelesen, nie gesetzt (Leitlinie 5). „Server- und Ortszeit“
    (beides) und die Zeitverschiebung kennt Blizzard nicht – sie bleiben ezPanels Zusatz. Gespeicherte Einstellungen
    bleiben, wie sie sind; nennt der Client die Werte nicht, gilt ezPanels Standard (Serverzeit, 24 Stunden).
]]

-- Blizzards Uhr-Einstellungen (nur lesen): → Ortszeit?, 24 Stunden? – je nil, wenn der Client den Wert nicht nennt.
local function BlizzardClock()
    local function Bool(name)
        local value = ezCore.CVar(name)
        if ezCore.IsSecret(value) or value == nil then return nil end
        if type(value) == "boolean" then return value end
        value = tostring(value)
        if value == "1" then return true end
        if value == "0" then return false end
        return nil
    end
    return Bool("timeMgrUseLocalTime"), Bool("timeMgrUseMilitaryTime")
end
ns.BlizzardClock = BlizzardClock   -- für die Prüfungen und den Prüfschritt „uhr“

-- Werte für den ersten Start (ns.FillFirstDefaults): nur, was Blizzard nennt; sonst die festen defaults.
local function FirstDefaults()
    local localTime, h24 = BlizzardClock()
    local first = {}
    if localTime ~= nil then first.mode = localTime and "local" or "server" end
    if h24 ~= nil then first.h24 = h24 end
    return first
end

local block = ns.RegisterBlock({
    id = "clock",
    command = "uhr",
    name = L.CLOCK_NAME,
    icon = "Interface\\Icons\\INV_Misc_PocketWatch_01",
    interval = 1,
    defaults = {
        enabled = true, zone = "right", order = 970, icon = false,   -- ganz rechts (Spieltest 20.11.2026, s. Location.lua)
        mode = "server",      -- server | local | both
        h24 = true,
        seconds = false,
        date = false,
        offset = 0,           -- Stunden, auch halbe (nur Serverzeit)
        hideMinimapClock = false,
        hideCalendarButton = false,
    },
    firstDefaults = FirstDefaults,   -- Ortszeit und 24 Stunden beim ersten Start wie Blizzards Uhr (P3-ezPanel-07)
    hints = { L.CLOCK_HINT_LEFT, ezCore.ClickText("left", "SHIFT", L.CLOCK_HINT_SHIFT) },   -- Klick-Hinweis über ezCore (T18-9)
})

---------------------------------------------------------------------------
-- Zeit
---------------------------------------------------------------------------

local function ServerTime()
    local h, m = GetGameTime()
    local offset = block.cfg.offset or 0
    if offset ~= 0 then
        local total = (h * 60 + m + math.floor(offset * 60 + 0.5)) % 1440
        h, m = math.floor(total / 60), total % 60
    end
    return h, m
end

local function Format(h, m, s)
    local text
    if block.cfg.h24 then
        text = ("%02d:%02d"):format(h, m)
        if s then text = text .. (":%02d"):format(s) end
    else
        local suffix = h < 12 and (TIMEMANAGER_AM or "AM") or (TIMEMANAGER_PM or "PM")
        local h12 = h % 12
        if h12 == 0 then h12 = 12 end
        text = ("%d:%02d"):format(h12, m)
        if s then text = text .. (":%02d"):format(s) end
        text = text .. " " .. suffix
    end
    return text
end

local function LocalText()
    local t = date("*t")
    return Format(t.hour, t.min, block.cfg.seconds and t.sec or nil)
end

local function ServerText()
    local h, m = ServerTime()
    return Format(h, m, block.cfg.seconds and tonumber(date("%S")) or nil)
end

---------------------------------------------------------------------------
-- Blizzard-Uhr an der Minikarte (optional ausblenden)
---------------------------------------------------------------------------

local hooked = {}
-- Nur wieder zeigen, was ezPanel selbst verborgen hat (Gesamtreview 18.11.2026, T2-6; Muster wie hiddenByUs in
-- ezCore/Bausteine/Comfort.lua): Hat Blizzard oder ein anderes Minikarten-Addon den Rahmen verborgen, bleibt er so.
local hiddenByUs = {}
ns.ClockHiddenByUs = hiddenByUs   -- für die Prüfungen

-- Verbirgt danach jemand anderes den Rahmen (Hide oder SetShown(false) von Blizzard oder einem Minikarten-Addon),
-- gilt er als von ihm verborgen: der Merker fällt, ezPanel zeigt ihn beim Abschalten nicht wieder (Gegenprüfung P19b).
-- Das eigene Verbergen setzt hidingOwn, damit der Haken an Hide es nicht als fremd zählt.
local hidingOwn = false
local function HideOwn(frame)
    hiddenByUs[frame] = true
    hidingOwn = true
    frame:Hide()
    hidingOwn = false
end

-- Ausblenden nur, solange der Baustein an ist: Wer die Uhr-Anzeige abschaltet, bekommt Blizzards Uhr zurück
-- (der Schalter liegt im Menü des Bausteins und wäre sonst nicht mehr erreichbar).
local function Wanted(key)
    local cfg = block.cfg
    return cfg ~= nil and cfg.enabled == true and cfg[key] == true
end

local function KeepHidden(frame, key)
    if not frame then return end
    if not hooked[frame] then
        hooked[frame] = true
        hooksecurefunc(frame, "Show", function(self)
            if Wanted(key) then HideOwn(self) else hiddenByUs[self] = nil end
        end)
        hooksecurefunc(frame, "SetShown", function(self, shown)
            if shown and Wanted(key) then
                HideOwn(self)
            elseif not shown and not hidingOwn then
                hiddenByUs[self] = nil
            end
        end)
        hooksecurefunc(frame, "Hide", function(self)
            if not hidingOwn then hiddenByUs[self] = nil end
        end)
    end
    if Wanted(key) then
        -- schon verborgen (von ezPanel oder von anderen): nichts tun, der Merker bleibt, wie er ist
        if frame:IsShown() then HideOwn(frame) end
    elseif hiddenByUs[frame] then
        hiddenByUs[frame] = nil
        frame:Show()
    end
end

local function ApplyMinimap()
    if not (block.cfg.hideMinimapClock or block.cfg.hideCalendarButton or next(hooked)) then return end
    KeepHidden(_G.TimeManagerClockButton, "hideMinimapClock")
    KeepHidden(_G.GameTimeFrame, "hideCalendarButton")
end

ns.OnReady(function() C_Timer.After(1, ApplyMinimap) end)

-- Baustein an/aus und Profilwechsel: Uhr und Kalenderknopf der Minikarte folgen sofort.
function block:OnEnable() ApplyMinimap() end
function block:OnDisable() ApplyMinimap() end
function block:OnConfigChanged() ApplyMinimap() end

---------------------------------------------------------------------------
-- Anzeige
---------------------------------------------------------------------------

function block:GetText()
    local cfg = self.cfg
    local text
    if cfg.mode == "local" then
        text = LocalText()
    elseif cfg.mode == "both" then
        text = ServerText() .. ns.Grey(" " .. L.CLOCK_S) .. "  " .. LocalText() .. ns.Grey(" " .. L.CLOCK_L)
    else
        text = ServerText()
    end
    if cfg.date then text = date(L.CLOCK_DATE_FORMAT) .. "  " .. text end
    return text
end

local Reset = ns.ResetIn   -- Sekunden bis zum Tages- oder Wochenreset (Core.lua, eine Fassung mit „Werkzeuge“)

function block:OnTooltip(tooltip)
    local cfg = self.cfg
    local h, m = GetGameTime()
    ns.TipDoubleLine(tooltip, L.CLOCK_SERVER, Format(h, m), "normal", "highlight")
    if (cfg.offset or 0) ~= 0 then
        local ah, am = ServerTime()
        ns.TipDoubleLine(tooltip, L.CLOCK_ADJUSTED:format(cfg.offset > 0 and "+" .. cfg.offset or tostring(cfg.offset)), Format(ah, am), "normal", "highlight")
    end
    local t = date("*t")
    ns.TipDoubleLine(tooltip, L.CLOCK_LOCAL, Format(t.hour, t.min), "normal", "highlight")
    ns.TipDoubleLine(tooltip, L.CLOCK_DATE, date(L.CLOCK_DATE_LONG), "normal", "highlight")

    local daily, weekly = Reset("GetSecondsUntilDailyReset"), Reset("GetSecondsUntilWeeklyReset")
    if daily or weekly then tooltip:AddLine(" ") end
    if daily then ns.TipDoubleLine(tooltip, L.CLOCK_DAILY, ns.Duration(daily, true), "normal", "highlight") end
    if weekly then ns.TipDoubleLine(tooltip, L.CLOCK_WEEKLY, ns.Duration(weekly, true), "normal", "highlight") end

    tooltip:AddLine(" ")
    ns.TipDoubleLine(tooltip, L.SESSION, ns.Duration(time() - ns.SessionStart(), true), "normal", "highlight")
    local played = ns.PlayedNow and ns.PlayedNow(ns.me)
    if played then ns.TipDoubleLine(tooltip, L.PLAYED_TOTAL, ns.Duration(played, true), "normal", "highlight") end

    if C_Calendar and C_Calendar.GetNumPendingInvites then
        local ok, invites = pcall(C_Calendar.GetNumPendingInvites)
        if ok and ns.Num(invites) and invites > 0 then
            tooltip:AddLine(" ")
            ns.TipLine(tooltip, L.CLOCK_INVITES:format(invites), "good")
        end
    end
end

-- ezCore lädt Blizzards Kalender bzw. Zeitmanager selbst nach; im Kampf erscheint sein Hinweis.
local function OpenStopwatch() return ezCore.TogglePanel("clock") end
local function OpenCalendar() return ezCore.TogglePanel("calendar") end

-- Die Klicks auch als Menüeinträge: Der Kalender bleibt erreichbar, wenn sein Minikarten-Knopf ausgeblendet ist.
block.actions = {
    { text = L.CLOCK_OPEN_STOPWATCH, fn = OpenStopwatch },
    { text = L.CLOCK_OPEN_CALENDAR, fn = OpenCalendar },
}

function block:OnClick(button)
    if button ~= "LeftButton" then return end
    if IsShiftKeyDown() then OpenCalendar() else OpenStopwatch() end
end

local OFFSETS = { -12, -9, -6, -5, -4, -3, -2, -1.5, -1, -0.5, 0, 0.5, 1, 1.5, 2, 3, 4, 5, 6, 9, 12 }

function block:OnMenu(root)
    local cfg = self.cfg
    local mode = root:CreateButton(L.MENU_BAR_SHOWS)
    ns.MenuRadio(mode, L.CLOCK_MODE_SERVER, cfg, "mode", "server", self)
    ns.MenuRadio(mode, L.CLOCK_MODE_LOCAL, cfg, "mode", "local", self)
    ns.MenuRadio(mode, L.CLOCK_MODE_BOTH, cfg, "mode", "both", self)
    mode:CreateDivider()
    ns.MenuCheck(mode, L.CLOCK_24H, cfg, "h24", self)
    ns.MenuCheck(mode, L.CLOCK_SECONDS, cfg, "seconds", self)
    ns.MenuCheck(mode, L.CLOCK_SHOW_DATE, cfg, "date", self)

    local offset = root:CreateButton(L.CLOCK_OFFSET)
    for _, value in ipairs(OFFSETS) do
        local text = value == 0 and L.CLOCK_OFFSET_NONE or ((value > 0 and "+" or "") .. value .. " " .. L.HOURS_SHORT)
        ns.MenuRadio(offset, text, cfg, "offset", value, self)
    end

    local minimap = root:CreateButton(L.CLOCK_MINIMAP)
    ns.MenuCheck(minimap, L.CLOCK_HIDE_CLOCK, cfg, "hideMinimapClock", self, ApplyMinimap)
    ns.MenuCheck(minimap, L.CLOCK_HIDE_CALENDAR, cfg, "hideCalendarButton", self, ApplyMinimap)
end

-- Prüfschritt im Spiel (/ez debug pruefe uhr, nur mit „/ez debug entwickler an“; Ausgabe deutsch wie alle Diagnosen):
-- Blizzards Uhr-Einstellungen neben dem, was der Baustein zeigt (P3-ezPanel-07). Nur lesen.
-- „Erster Start“ nennt, was FirstDefaults setzen würde: Das greift nur, solange keine Uhr-Einstellung gespeichert ist
-- (neue Installation oder ein eingefügter Profil-Text ohne Uhr). ezPanelDB gilt für den ganzen Account, und ein neues
-- Profil ist eine Kopie der Arbeitsdaten – ein neuer Charakter oder ein neues Profil behält die gespeicherte Uhr
-- (Gegenprüfung vom 14.12.2026). So lässt sich die Übernahme auch bei einer bestehenden Installation prüfen.
if ezCore.Debug and ezCore.Debug.AddCheck then
    ezCore.Debug.AddCheck("uhr", {
        owner = "ezPanel", combat = true,
        title = "Uhr: Blizzards Uhr-Einstellungen und die Uhr der Leiste",
        run = function(out)
            local localTime, h24 = BlizzardClock()
            out("Blizzard: Ortszeit (timeMgrUseLocalTime)", localTime == nil and "unbekannt" or localTime)
            out("Blizzard: 24 Stunden (timeMgrUseMilitaryTime)", h24 == nil and "unbekannt" or h24)
            local first, fixed = FirstDefaults(), block.defaults or {}
            out("Erster Start: Anzeige (server, local)",
                first.mode or (tostring(fixed.mode) .. " (ezPanels Standard)"))
            out("Erster Start: 24 Stunden",
                first.h24 == nil and (tostring(fixed.h24) .. " (ezPanels Standard)") or first.h24)
            local cfg = block.cfg or {}
            out("ezPanel: Anzeige (server, local, both)", tostring(cfg.mode))
            out("ezPanel: 24 Stunden", cfg.h24 == true)
            local ok, text = pcall(block.GetText, block)
            out("ezPanel: Leiste", ok and tostring(text) or ("Fehler: " .. tostring(text)))
        end,
    })
end
