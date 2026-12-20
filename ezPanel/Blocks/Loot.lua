local _, ns = ...
local L = ns.L

-- In einer Gruppe? ezCores eine Stelle (Core.InGroup: über Core.Call, gesperrt heißt nein; Folgepunkt von
-- P4-uebergreifend-01, 16.12.2026 – vorher fragte der Baustein IsInGroup() an sechs Stellen roh ab)
local function InGroup() return ezCore.InGroup() == true end

--[[
    Beute (Titan LootType): Plündermethode und -schwelle der Gruppe, Würfeln,
    Würfelergebnisse der Gruppe, Instanzen zurücksetzen.
    Verbesserungen: Plündermeister wird mit der neuen API richtig erkannt
    (Enum 2, nicht 3), Würfelrunden verschwinden nicht bei jedem
    Ladebildschirm, Würfe außerhalb 1–100 werden markiert statt gezählt.
    Würfelergebnisse stehen im Tooltip – ohne zusätzliches Fenster.
    Den ganzen Beute-Verlauf (Fenster mit Suche) bietet ezLoot an: ezCore.API("ezLoot").ToggleHistory
    bzw. ShowHistory – Menüeintrag und Shift+Linksklick, nur wenn ezLoot es anbietet (abgestimmt 13.11.2026).
]]

-- Beute-Verlauf von ezLoot öffnen/schließen; nil, solange ezLoot ihn nicht anbietet.
local function LootHistoryFn()
    local api = ezCore.API("ezLoot")
    local fn = api and (api.ToggleHistory or api.ShowHistory)
    return type(fn) == "function" and fn or nil
end

local function OpenLootHistory()
    local fn = LootHistoryFn()
    if not fn then return false end
    local ok, err = pcall(fn)
    if not ok then geterrorhandler()(err) end
    return ok
end

local block = ns.RegisterBlock({
    id = "loot",
    command = "beute",
    name = L.LOOT_NAME,
    label = L.LOOT_LABEL,
    icon = "Interface\\Icons\\INV_Misc_Bag_10_Blue",
    events = { "GROUP_ROSTER_UPDATE", "PARTY_LOOT_METHOD_CHANGED", "PARTY_LEADER_CHANGED", "PLAYER_ENTERING_WORLD" },
    colorable = true,
    defaults = {
        history = true,       -- zuletzt geplündert (Daten: ezCore.History)
        enabled = false, zone = "right", order = 40,
        hideSolo = false,
    },
    hints = function()
        local list = { L.LOOT_HINT_LEFT }
        if LootHistoryFn() then list[#list + 1] = ezCore.ClickText("left", "SHIFT", L.LOOT_HINT_SHIFT) end   -- T18-9
        return list
    end,
})

-- Zahl der Enum.LootMethod ↔ Schlüssel: ezCores Liste (Core.LOOT_METHODS, eine Stelle mit Core.LootMethod; Rest
-- P3-ezCore-12 (1), 15.12.2026 – vorher eine eigene Kopie hier), daraus die Gegenrichtung für SetLootMethod und
-- IsLootMethodAvailable.
local BY_NUMBER = ezCore.LOOT_METHODS or {}
local NUMBER_OF = {}
for number, name in pairs(BY_NUMBER) do NUMBER_OF[name] = number end
-- Namen wie in Blizzards Menü am eigenen Porträt (wow-ui-source, Zweig forever, 71309:
-- Blizzard_UnitPopup/Mainline/UnitPopupButtons.lua, GetText der Einträge): Plündermeister heißt dort MASTER_LOOTER,
-- Persönliche Beute DEFAULT („Standard“). Gelesen erst beim Zeigen; fehlt Blizzards Text, gilt ezPanels
-- L.LOOT_<methode> (P3-ezPanel-R1-3).
local METHOD_TEXT = {
    freeforall = "LOOT_FREE_FOR_ALL", roundrobin = "LOOT_ROUND_ROBIN", master = "MASTER_LOOTER",
    group = "LOOT_GROUP_LOOT", needbeforegreed = "LOOT_NEED_BEFORE_GREED", personalloot = "DEFAULT",
}

-- Die Nummern der Plündermeister gibt ezCore ungeprüft weiter: ein gesperrter Wert zählt als unbekannt (Leitlinie 6).
local function MasterNumber(value)
    if ezCore.IsSecret(value) then return nil end
    return ns.Num(value)
end

-- Beuteregel der Gruppe → Schlüssel, Plündermeister der Gruppe, des Schlachtzugs; nil, wenn ezCore sie nicht lesen kann
-- (Abfrage fehlt, gesperrt, Fehler, unbekannte Zahl). Liest ezCore (Core.LootMethod, eine Stelle mit ezLoot; Rest
-- P3-ezCore-12 (1), 15.12.2026). Vorher fragte ezPanel C_PartyInfo.GetLootMethod selbst –
-- mit einem Vergleich des möglicherweise gesperrten Werts mit nil (Leitlinie 6) – und fiel auf das alte globale
-- GetLootMethod zurück, das Forevers Client nicht mehr kennt (ezCore, Kopf von Core.LootMethod).
local function Method()
    if type(ezCore.LootMethod) ~= "function" then return nil end
    local method, _, partyMaster, raidMaster = ezCore.LootMethod()
    if method == nil then return nil end
    return method, MasterNumber(partyMaster), MasterNumber(raidMaster)
end

local function MethodText(method)
    if not method then return "?" end
    local name = METHOD_TEXT[method]
    local text = name and _G[name]
    if type(text) == "string" and text ~= "" then return text end
    return L["LOOT_" .. method] or "?"
end

-- Welche Plündermethoden der Gruppenleiter wählen kann, sagt der Client – wie in Blizzards Menü am eigenen Porträt
-- (wow-ui-source, Zweig forever, 71309: Blizzard_UnitPopup/Mainline/UnitPopupButtons.lua, für camelot geladen laut
-- Blizzard_UnitPopup.toc; UnitPopupLootMethodButtonMixin): Reihenfolge wie dort (GetEntries), je Eintrag
-- C_PartyInfo.IsLootMethodAvailable; die Auswahl selbst aus C_PartyInfo.GetAvailableLootMethods (Zahlen der
-- Enum.LootMethod 0–5, LootConstantsDocumentation.lua). Fehlt GetAvailableLootMethods (alter Client), gilt die frühere
-- feste Liste (ohne Persönliche Beute), weiter je Eintrag mit IsLootMethodAvailable, sofern vorhanden (P3-ezPanel-04).
local MENU_ORDER = { "freeforall", "roundrobin", "master", "group", "needbeforegreed", "personalloot" }
local FALLBACK_METHODS = { freeforall = true, roundrobin = true, master = true, group = true, needbeforegreed = true }

local function AvailableMethods()
    local P = C_PartyInfo
    local offered
    if P and P.GetAvailableLootMethods then
        local ok, methods = pcall(P.GetAvailableLootMethods)
        if ok and type(methods) == "table" and not ns.IsSecret(methods) then
            offered = {}
            for _, n in ipairs(methods) do
                local key = not ns.IsSecret(n) and BY_NUMBER[n]
                if key then offered[key] = true end
            end
        end
    end
    local list = {}
    for _, method in ipairs(MENU_ORDER) do
        local show
        if offered then show = offered[method] == true else show = FALLBACK_METHODS[method] == true end
        if show and P and P.IsLootMethodAvailable then
            local ok, available = pcall(P.IsLootMethodAvailable, NUMBER_OF[method])
            if ok and not ns.IsSecret(available) then show = available == true end
        end
        if show then list[#list + 1] = method end
    end
    return list
end

local function Threshold()
    local q = GetLootThreshold and GetLootThreshold()
    return ns.Num(q)
end

local function QualityText(q)
    if not q then return "?" end
    return ezCore.QualityText(q)   -- Name und Farbe aus ezCore (Gesamtreview 18.11.2026, T16-6)
end

local function IsLeader()
    return UnitIsGroupLeader and UnitIsGroupLeader("player")
end

---------------------------------------------------------------------------
-- Würfeln
---------------------------------------------------------------------------

local rolls = {}          -- { name, roll, low, high, time }
local ROUND_GAP = 60

local rollPattern
local function RollPattern()
    if rollPattern ~= nil then return rollPattern end
    -- Eine Fassung für alle Module: ezCore.FormatToPattern (versteht auch Platznummern wie %1$s).
    rollPattern = ezCore.FormatToPattern(RANDOM_ROLL_RESULT) or false
    return rollPattern
end

--[[
    Würfe während der Chat-Sperre (P4-ezPanel-02): Die Würfe kommen nur als Systemzeile (CHAT_MSG_SYSTEM mit Blizzards
    RANDOM_ROLL_RESULT). Laut Blizzards Forever-Doku ist sie während der Chat-Sperre für Addons geheim
    (tools/daten/blizzard/api.lua, Build 1.60.1.71427: „gesperrt:ChatMessagingLockdown“; SecretPredicatesDocumentation.lua:
    Bosskampf, Mythisch+, PvP-Match, Dungeon und Schlachtzug) – also gerade dort, wo um Beute gewürfelt wird. Bis zum
    15.12.2026 fiel jede gesperrte Zeile still weg, und der Tooltip behauptete „Noch keine Würfe“. Jetzt merkt sich der
    Baustein die letzte gesperrte Zeile (rollLock; ns.NoteSecret("rolls") nennt sie im Status), und der Tooltip sagt
    während der Sperre (ezCores Core.ChatBlocked) bzw. bis ROUND_GAP Sekunden nach einer gesperrten Zeile, warum keine
    Würfe dastehen. Eine lesbare Systemzeile beendet den Merker. Ob eine gesperrte Zeile ein Wurf war, lässt sich nicht
    sagen – darum zählt der Hinweis keine Würfe, sondern nennt nur die Sperre.
]]
local rollLock = { at = nil, count = 0 }   -- at: Uptime der letzten gesperrten Systemzeile seit der letzten lesbaren

-- Sind die Würfe gerade nicht lesbar? → true, Grund ("blocked": Sperre laut ezCore, "seen": gesperrte Zeile in den
-- letzten ROUND_GAP Sekunden) | false
function block.RollsLocked()
    if type(ezCore.ChatBlocked) == "function" and ezCore.ChatBlocked() then return true, "blocked" end
    if rollLock.at and ezCore.Uptime() - rollLock.at <= ROUND_GAP then return true, "seen" end
    return false
end
block.rollLock = rollLock

ns.On("CHAT_MSG_SYSTEM", function(_, msg)
    if ns.IsSecret(msg) then        -- zuerst prüfen: einen gesperrten Wert nie vergleichen (Leitlinie 6)
        rollLock.at, rollLock.count = ezCore.Uptime(), rollLock.count + 1
        ns.NoteSecret("rolls")
        return ns.QueueUpdate(block)
    end
    if type(msg) ~= "string" then return end
    rollLock.at = nil               -- eine lesbare Systemzeile: die Sperre ist vorbei
    local pattern = RollPattern()
    if not pattern then return end
    local name, roll, low, high = msg:match(pattern)
    roll, low, high = tonumber(roll), tonumber(low), tonumber(high)
    if not name or name == "" or not roll then return end
    local now = GetTime()
    local last = rolls[#rolls]
    if last and now - last.time > ROUND_GAP then wipe(rolls) end
    for _, r in ipairs(rolls) do
        if r.name == name then
            r.rerolls = (r.rerolls or 0) + 1     -- nur der erste Wurf zählt
            return ns.QueueUpdate(block)
        end
    end
    table.insert(rolls, { name = name, roll = roll, low = low, high = high, time = now })
    ns.QueueUpdate(block)
end)

local function SortedRolls()
    local list = {}
    for _, r in ipairs(rolls) do list[#list + 1] = r end
    table.sort(list, function(a, b)
        local fa, fb = a.low == 1 and a.high == 100, b.low == 1 and b.high == 100
        if fa ~= fb then return fa end
        if a.roll ~= b.roll then return a.roll > b.roll end
        return a.time < b.time
    end)
    return list
end

---------------------------------------------------------------------------
-- Anzeige
---------------------------------------------------------------------------

function block:GetText()
    if not InGroup() then
        if self.cfg.hideSolo then return nil end
        return ns.Grey(L.LOOT_SOLO)
    end
    local method = Method()
    local q = Threshold()
    local text = MethodText(method)
    if q then text = ezCore.QualityHex(q) .. text .. "|r" end
    return text
end

function block:OnTooltip(tooltip)
    if InGroup() then
        local method, partyMaster, raidMaster = Method()
        ns.TipDoubleLine(tooltip, L.LOOT_METHOD, MethodText(method), "normal", "highlight")
        tooltip:AddDoubleLine(L.LOOT_THRESHOLD, QualityText(Threshold()))
        if method == "master" then
            local unit = raidMaster and ("raid" .. raidMaster) or (partyMaster == 0 and "player") or (partyMaster and "party" .. partyMaster)
            local name = unit and ezCore.Plain((UnitName(unit)))   -- gesperrter Name: keine Zeile (V-184)
            if type(name) == "string" and name ~= "" then ns.TipDoubleLine(tooltip, L.LOOT_MASTER, name, "normal", "highlight") end
        end
    else
        ns.TipLine(tooltip, L.LOOT_SOLO_TIP, "highlight", true)
    end

    if self.cfg.history then self:AddHistory(tooltip) end

    local list = SortedRolls()
    -- Während der Chat-Sperre statt „Noch keine Würfe“ der Grund (P4-ezPanel-02); gemerkte Würfe von vorher bleiben
    -- stehen, der Hinweis folgt darunter.
    local locked = block.RollsLocked()
    if #list == 0 and (InGroup() or locked) then
        tooltip:AddLine(" ")
        ns.TipLine(tooltip, L.LOOT_ROLLS, "normal")
        ns.TipLine(tooltip, locked and L.LOOT_ROLLS_LOCKED or L.LOOT_ROLLS_NONE, "hint", true)
    end
    if #list > 0 then
        tooltip:AddLine(" ")
        ns.TipLine(tooltip, L.LOOT_ROLLS, "normal")
        for i, r in ipairs(list) do
            local fair = r.low == 1 and r.high == 100
            local name = r.name
            if r.rerolls then name = name .. ns.Grey(" [" .. r.rerolls + 1 .. "]") end
            local right = fair and tostring(r.roll) or (ns.RED .. r.roll .. " (" .. r.low .. "-" .. r.high .. ")|r")
            if i == 1 and fair then
                tooltip:AddDoubleLine(ns.GREEN .. name .. "|r", ns.GREEN .. right .. "|r")
            else
                ns.TipDoubleLine(tooltip, name, right, "highlight", "highlight")
            end
        end
        if locked then ns.TipLine(tooltip, L.LOOT_ROLLS_LOCKED_MORE, "hint", true) end
    end
end

-- Prüfschritt „wuerfe“ (/ez debug pruefe wuerfe, nur lesen, auch im Kampf): Sieht ezPanel die Chat-Sperre, kamen
-- gesperrte Systemzeilen an, und was sagt der Tooltip? Für den Spieltest „/roll im Dungeon“ (P4-ezPanel-02).
if ezCore.Debug and ezCore.Debug.AddCheck then
    ezCore.Debug.AddCheck("wuerfe", {
        owner = "ezPanel", combat = true,
        title = "Würfelergebnisse im Baustein „Beute“: Chat-Sperre, gesperrte Systemzeilen, was der Tooltip zeigt",
        run = function(out)
            out("Chat-Sperre laut ezCore (Core.ChatBlocked)", type(ezCore.ChatBlocked) == "function"
                and ezCore.ChatBlocked() or "fehlt")
            out("Blizzards InChatMessagingLockdown (Core.ChatLocked)", ezCore.ChatLocked())
            for _, kind in ipairs(ezCore.CHAT_LOCK_KINDS or {}) do
                local state = ezCore.RestrictionState and ezCore.RestrictionState(kind)
                out("Addon-Sperre „" .. kind .. "“", state or "unbekannt")
            end
            out("Gesperrte Systemzeilen seit dem Laden", rollLock.count)
            out("Letzte gesperrte seit der letzten lesbaren", rollLock.at
                and ezCore.L.AGO:format(ezCore.Seconds(math.floor(ezCore.Uptime() - rollLock.at))) or "keine")
            local locked, why = block.RollsLocked()
            out("Würfe gerade nicht lesbar", locked and ("ja (" .. tostring(why) .. ")") or "nein")
            out("Gemerkte Würfe", #rolls)
            local grouped = InGroup() and true or false
            out("In einer Gruppe", grouped)
            local shows
            if locked then
                shows = #rolls > 0 and "die gemerkten Würfe, darunter den Hinweis auf die Chat-Sperre"
                    or "den Hinweis auf die Chat-Sperre"
            elseif #rolls > 0 then
                shows = "die gemerkten Würfe"
            else
                shows = grouped and "„Noch keine Würfe in der Gruppe“" or "keinen Abschnitt Würfelergebnisse"
            end
            out("Tooltip zeigt", shows)
        end,
    })
end

function block:OnClick(button)
    if button ~= "LeftButton" then return end
    if IsShiftKeyDown() and OpenLootHistory() then return end
    if RandomRoll then
        RandomRoll(1, 100)
    elseif C_RandomRoll and C_RandomRoll.RandomRoll then
        C_RandomRoll.RandomRoll(1, 100)
    end
end

-- success = false (laut PartyInfoDocumentation.lua gibt SetLootMethod das zurück): ein kurzer Hinweis statt eines
-- stummen Klicks (P3-ezPanel-04). Ältere Fassungen ohne Rückgabe (nil) gelten als ausgeführt.
local function SetMethod(method)
    if C_PartyInfo and C_PartyInfo.SetLootMethod then
        local ok, success = pcall(C_PartyInfo.SetLootMethod, NUMBER_OF[method], method == "master" and UnitName("player") or nil)
        if ok then
            if not ns.IsSecret(success) and success == false then ns.Print(L.LOOT_METHOD_FAILED:format(MethodText(method))) end
            return
        end
    end
    if SetLootMethod then SetLootMethod(method, method == "master" and UnitName("player") or nil) end
end

-- Instanzen zurücksetzen nach Rückfrage (Dialog von ezCore, mit Warnsymbol).
local function AskResetInstances()
    ezCore.Confirm(L.LOOT_RESET_CONFIRM, function() ResetInstances() end, { alert = true })
end

local function AnnounceWinner()
    local list = SortedRolls()
    local best = list[1]
    if not best or not (best.low == 1 and best.high == 100) then return end
    -- Gruppenkanal (Schlachtzug, Instanz, Gruppe) und Chat-Sperre prüft ezCore
    ezCore.SendChat(L.LOOT_WINNER:format(best.name, best.roll), "GROUP")
end

-- Zuletzt geplündert und Münzen der letzten 24 Stunden (ezCore erfasst, ezPanel zeigt an).
function block:AddHistory(tooltip)
    local history = ezCore.History
    if not (history and type(history.List) == "function") then return end
    local list = history.List("loot", { char = ns.charKey, limit = 8, match = function(e) return type(e.link) == "string" end })
    local money = history.Sum("loot", "money", { char = ns.charKey, since = history.Since("day") })
    tooltip:AddLine(" ")
    ns.TipLine(tooltip, L.LOOT_HISTORY, "normal")
    if #list == 0 and money <= 0 then
        ns.TipLine(tooltip, L.LOOT_HISTORY_NONE, "hint", true)   -- Leertext mit Erklärung (PANEL-17)
        return
    end
    for _, e in ipairs(list) do
        local n = ns.Num(e.n) or 1
        local left = e.link .. (n > 1 and (" x" .. n) or "")
        -- Symbol des Gegenstands davor (ezCores Helfer, Wunsch vom 18.11.2026 „mit den item icons“)
        if type(ezCore.ItemIconText) == "function" then left = ezCore.ItemIconText(e.link, left) end
        local src = e.roll and L.LOOT_HISTORY_ROLL or (type(e.src) == "table" and type(e.src.name) == "string" and e.src.name) or nil
        ns.TipDoubleLine(tooltip, left, ns.Grey(src or ns.Ago(e.t)), "highlight", "highlight")
    end
    if money > 0 then ns.TipDoubleLine(tooltip, L.LOOT_HISTORY_MONEY, ns.Money(money), "normal", "highlight") end
end

ezCore.Listen("HISTORY_ADDED", function(kind)
    if kind == "loot" then ns.QueueUpdate(block) end
end, "ezPanel")

function block:OnMenu(root)
    local cfg = self.cfg
    if InGroup() and IsLeader() then
        local current = Method()
        -- nur die Methoden, die der Client anbietet; wie bei Blizzard erst ab zwei (AvailableMethods, P3-ezPanel-04)
        local methods = AvailableMethods()
        if #methods > 1 then
            local m = root:CreateButton(L.LOOT_METHOD)
            for _, method in ipairs(methods) do
                m:CreateRadio(MethodText(method), function() return current == method end, function()
                    SetMethod(method)
                    C_Timer.After(0.3, function() ns.QueueUpdate(self) end)
                end, method)
            end
        end
        local t = root:CreateButton(L.LOOT_THRESHOLD)
        local q = Threshold()
        for quality = 2, 5 do
            t:CreateRadio(QualityText(quality), function() return q == quality end, function()
                if SetLootThreshold then SetLootThreshold(quality) end
                C_Timer.After(0.3, function() ns.QueueUpdate(self) end)
            end, quality)
        end
    end
    if #rolls > 0 then
        root:CreateButton(L.LOOT_ANNOUNCE, AnnounceWinner)
        root:CreateButton(L.LOOT_CLEAR, function()
            wipe(rolls)
            ns.QueueUpdate(self)
        end)
    end
    if ResetInstances and (not InGroup() or IsLeader()) then
        -- ezCores Dialog statt Blizzards CONFIRM_RESET_INSTANCES: so bleibt dessen Popup unberührt (kein Taint).
        root:CreateButton(L.LOOT_RESET_INSTANCES, AskResetInstances)
    end
    ns.MenuCheck(root, L.LOOT_HIDE_SOLO, cfg, "hideSolo", self)
    ns.MenuCheck(root, L.LOOT_SHOW_HISTORY, cfg, "history", self)
    if LootHistoryFn() then root:CreateButton(L.LOOT_OPEN_HISTORY, OpenLootHistory) end
end
