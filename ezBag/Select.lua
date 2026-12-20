local ADDON, ns = ...
local L = ns.L

--[[
    Mehrfachauswahl und Massenaktionen:
    - Knopf „Auswählen“ in der Werkzeugleiste von Tasche, Bank und ezBag-Fenster schaltet die
      Auswahl ein: Ein Klick auf einen Platz markiert ihn (Häkchen), statt ihn zu benutzen.
    - Klick auf den Knopf, solange die Auswahl läuft (oder Rechtsklick): Menü mit „Alles markieren“, „Auswahl
      beenden“ und den Aktionen für alle markierten Gegenstände – einer Gruppe zuweisen, beim Händler verkaufen
      (nur mit Händlerwert und nie, was das Schloss „nie verkaufen“ trägt – die Rückfrage nennt, was liegen bleibt),
      an den offenen Brief anhängen (ezCores Versand-Warteschlange), an der Bank einlagern bzw. herausnehmen.
    - Gildenbank: „In die Tasche legen (n)“ entnimmt die markierten Plätze (Transfer.WithdrawSlots, Entnahme-Limit).
    - Die Markierung liegt in eigenen Knöpfen über den Plätzen (eigene Rahmen, darum taint-sicher:
      Blizzards Platz-Knöpfe bekommen keinen Klick und keine Werte).
    Zusammengefasste Stapel (Render.Compact) zählen mit allen ihren Stapeln.
]]

local Select = {}
ns.Select = Select

local SELL_INTERVAL = 0.2
local CHECK = "Interface\\Buttons\\UI-CheckBox-Check"

local active = setmetatable({}, { __mode = "k" })     -- [view] = { picked = { [key] = true } }
local pools = setmetatable({}, { __mode = "k" })      -- [view] = { Knopf, … }

-- Schlüssel eines Eintrags: echter Platz (Tasche/Bank, Fach und Platz der Gildenbank) oder Anzeige (Fenster offline).
function Select.KeyOf(entry)
    if type(entry.bag) == "number" and entry.slot then return entry.bag .. ":" .. entry.slot end
    if type(entry.guildTab) == "number" and entry.slot then return "g:" .. entry.guildTab .. ":" .. entry.slot end
    if entry.itemID then return "i:" .. tostring(entry.link or entry.itemID) end
    return nil
end

function Select.IsActive(view)
    return active[view] ~= nil
end

local function State(view)
    return active[view]
end

-- Ist der Platz markiert? Bei zusammengefassten Stapeln zählt jeder ihrer Stapel: Ändern sich die Anzahlen, kann ein
-- anderer Stapel nach vorne rücken (Render.Compact: der größte liegt vorne) – die Markierung bleibt am Platz.
local function PickedIn(s, entry)
    local key = Select.KeyOf(entry)
    if key and s.picked[key] then return true end
    for _, other in ipairs(entry.merged or {}) do
        local k = Select.KeyOf(other)
        if k and s.picked[k] then return true end
    end
    return false
end

function Select.IsPicked(view, entry)
    local s = State(view)
    return s ~= nil and PickedIn(s, entry)
end

-- Markierte Einträge der Ansicht (nur, was gerade sichtbar ist), samt zusammengefasster Stapel.
function Select.Picked(view)
    local s, list = State(view), {}
    if not s then return list end
    for _, entry in ipairs(ns.Render.Entries(view)) do
        if PickedIn(s, entry) then
            list[#list + 1] = entry
            for _, other in ipairs(entry.merged or {}) do list[#list + 1] = other end
        end
    end
    return list
end

function Select.Count(view)
    local n = 0
    local s = State(view)
    if not s then return 0 end
    for _, entry in ipairs(ns.Render.Entries(view)) do
        if PickedIn(s, entry) then n = n + 1 end
    end
    return n
end

---------------------------------------------------------------------------
-- Markier-Knöpfe über den Plätzen
---------------------------------------------------------------------------

local function Picker(view, i)
    local pool = pools[view]
    if not pool then
        pool = {}
        pools[view] = pool
    end
    local p = pool[i]
    if not p then
        p = CreateFrame("Button", nil, view.parent)
        p:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        p.fill = p:CreateTexture(nil, "OVERLAY")
        p.fill:SetAllPoints()
        p.fill:SetColorTexture(1, 0.82, 0, 0.18)
        p.check = p:CreateTexture(nil, "OVERLAY", nil, 2)
        p.check:SetTexture(CHECK)
        p.check:SetSize(ezCore.Style.BUTTON.check, ezCore.Style.BUTTON.check)   -- Haken wie Blizzards (20, Core.Style)
        p.check:SetPoint("CENTER")
        p:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
        p:SetScript("OnClick", function(self, mouse)
            if mouse == "RightButton" then return Select.OpenMenu(self, self.view) end
            Select.Toggle(self.view, self.entry)
        end)
        p:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            if self.entry and self.entry.link then
                GameTooltip:SetHyperlink(self.entry.link)
            elseif self.entry and self.entry.itemID then
                GameTooltip:SetItemByID(self.entry.itemID)
            end
            ezCore.Tooltip.Line(GameTooltip, L.SELECT_CLICK, "hint")   -- Breite: ezCores Helfer (03.12.2026)
            GameTooltip:Show()
        end)
        p:SetScript("OnLeave", GameTooltip_Hide)
        pool[i] = p
    end
    return p
end

-- Nach jedem Zeichnen (View:Draw) und beim Umschalten. Angehängte Ansichten (Abschnitt Reagenzientasche) bekommen
-- eigene Markier-Knöpfe auf ihrer Fläche, die Auswahl selbst gehört der Ansicht, an der sie hängen.
local function RefreshPickers(view, owner)
    local pool = pools[view] or {}
    local n = 0
    if State(owner) then
        for _, entry in ipairs(view.entries or {}) do
            local button = entry.button or entry.display
            if button and entry.itemID and Select.KeyOf(entry) then
                n = n + 1
                local p = Picker(view, n)
                p.view, p.entry = owner, entry
                p:ClearAllPoints()
                p:SetAllPoints(button)
                p:SetFrameLevel((button:GetFrameLevel() or 1) + 6)
                local picked = Select.IsPicked(owner, entry)
                p.check:SetShown(picked)
                p.fill:SetShown(picked)
                p:Show()
            end
        end
    end
    for i = n + 1, #pool do pool[i]:Hide() end
end

function Select.Refresh(view)
    RefreshPickers(view, view)
    for _, other in ipairs(view.linked or {}) do RefreshPickers(other, view) end
    if view.toolbar and view.toolbar.UpdateSelect then view.toolbar:UpdateSelect() end
end

function Select.SetActive(view, on)
    if not view then return end
    if on then
        active[view] = active[view] or { picked = {} }
    else
        active[view] = nil
    end
    Select.Refresh(view)
end

function Select.ToggleMode(view)
    Select.SetActive(view, not Select.IsActive(view))
end

function Select.Toggle(view, entry)
    local s = State(view)
    local key = s and Select.KeyOf(entry)
    if not key then return end
    if PickedIn(s, entry) then
        -- aufheben: auch die Markierung eines zusammengefassten Stapels, der inzwischen nicht mehr vorne liegt
        s.picked[key] = nil
        for _, other in ipairs(entry.merged or {}) do
            local k = Select.KeyOf(other)
            if k then s.picked[k] = nil end
        end
    else
        s.picked[key] = true
    end
    Select.Refresh(view)
end

function Select.Clear(view)
    local s = State(view)
    if s then wipe(s.picked) end
    Select.Refresh(view)
end

-- Alles in der Ansicht markieren (oder nur eine Gruppe).
function Select.PickAll(view, groupKey)
    local s = State(view)
    if not s then return end
    for _, entry in ipairs(ns.Render.Entries(view)) do
        local key = Select.KeyOf(entry)
        if key and entry.itemID and (not groupKey or entry.groupKey == groupKey or entry.rootKey == groupKey) then
            s.picked[key] = true
        end
    end
    Select.Refresh(view)
end

---------------------------------------------------------------------------
-- Aktionen
---------------------------------------------------------------------------

-- Jeden Gegenstand einmal einer Gruppe zuweisen (wie Alt+Rechtsklick). „Plunder“ bei einem Teil mit Zufallssuffix
-- gilt wie dort nur für dieses Suffix (ns.SetAssign) – darum zählt dann jede Abwandlung einmal; jede andere Gruppe
-- zählt je Gegenstand, hebt aber die Plunder-Markierung jeder gewählten Abwandlung auf.
function Select.Assign(view, groupKey)
    local seen, counted, n = {}, {}, 0
    for _, entry in ipairs(Select.Picked(view)) do
        local vkey = entry.itemID and ns.VariantAssignKey(entry.itemID, entry.link)
        local key = vkey or entry.itemID
        if key and not seen[key] then
            seen[key] = true
            ns.SetAssign(entry.itemID, groupKey, entry.link)
            local countKey = (groupKey == "junk" and key) or entry.itemID
            if not counted[countKey] then
                counted[countKey] = true
                n = n + 1
            end
        end
    end
    if n > 0 then
        local items = ns.CountWord("ITEM", n)
        ns.Print(groupKey == "auto" and L.SELECT_ASSIGNED_AUTO:format(items) or L.SELECT_ASSIGNED:format(items, ns.Groups.Label(groupKey)))
        Select.Clear(view)
        ns.Groups.RefreshAll()
    end
    return n
end

local function LiveSlots(view)
    local list = {}
    for _, entry in ipairs(Select.Picked(view)) do
        if type(entry.bag) == "number" and entry.slot and entry.itemID then
            local info = C_Container.GetContainerItemInfo(entry.bag, entry.slot)
            if info and info.itemID == entry.itemID and not info.isLocked then
                local sellable, why = ns.VendorSellable(info, entry.itemID)
                list[#list + 1] = { bag = entry.bag, slot = entry.slot, itemID = entry.itemID, quality = info.quality,
                    noValue = info.hasNoValue, sellable = sellable, why = why }
            end
        end
    end
    return list
end

-- Was „Verkaufen“ aus der Auswahl wirklich verkauft (Prüfung vom 15.12.2026): dieselbe Regel wie der Rechtsklick auf
-- zusammengefasste Stapel (ns.VendorSellable, Marks.lua) – nie, was das Schloss „nie verkaufen“ trägt (P4-ezBag-02),
-- und die Zahl im Menü und in der Rückfrage kommt aus genau dieser Liste (P4-ezBag-07).
-- → verkaufbare Plätze { bag, slot, itemID … }, Zahl mit Schloss, Zahl ohne Händlerwert
local function SellList(view)
    local list, locked, worthless = {}, 0, 0
    for _, s in ipairs(LiveSlots(view)) do
        if s.sellable then
            list[#list + 1] = s
        elseif s.why == "lock" then
            locked = locked + 1
        else
            worthless = worthless + 1
        end
    end
    return list, locked, worthless
end
Select.SellList = SellList

-- Rückfrage vor dem Verkauf: die Zahl, die verkauft wird, darunter in Grau, was liegen bleibt.
function Select.SellPrompt(n, locked, worthless)
    local prompt = ns.CountText("SELECT_SELL_ASK", n)
    if (locked or 0) > 0 then prompt = prompt .. "\n" .. ezCore.Grey(ns.CountText("SELECT_KEPT_LOCK", locked)) end
    if (worthless or 0) > 0 then prompt = prompt .. "\n" .. ezCore.Grey(ns.CountText("SELECT_KEPT_VALUE", worthless)) end
    return prompt
end

local function AtMerchant() return ns.AtMerchant() end
local function AtMail() return SendMailFrame ~= nil and SendMailFrame:IsVisible() end
local function AtBank() return ns.Inventory.IsBankOpen() end

-- Nacheinander benutzen (verkaufen bzw. umlagern), damit der Server mitkommt. Nie im Kampf (T1-2, Gesamtreview
-- 18.11.2026; Risiko 11 in docs/blizzard-regeln.md): beginnt er unterwegs, hört der Ticker auf und meldet combatText.
-- append = true (Rechtsklick auf zusammengefasste Stapel, Stacks.lua): Läuft schon ein Durchgang, kommen die Plätze
-- hinten dazu (ohne doppelte), statt ihn abzubrechen – schnelle Rechtsklicks nacheinander gehen alle durch.
-- Der nächste Platz kommt erst, wenn der Server den vorigen freigegeben hat (höchstens Select.USE_WAIT Sekunden), und
-- was am Ende noch daliegt, geht in einem weiteren Durchgang noch einmal – solange jeder Durchgang etwas schafft,
-- höchstens Select.USE_ROUNDS (Spieltest vom 23.11.2026: Umlagern aus der Reagenzientasche schaffte nur 20 Stapel).
Select.USE_WAIT = 1.5
Select.USE_ROUNDS = 5
local useTicker, useList

-- Liegt der Platz noch unverändert da (derselbe Gegenstand, dieselbe Anzahl, wenn bekannt)? → info oder nil
local function Unchanged(s)
    local info = C_Container.GetContainerItemInfo(s.bag, s.slot)
    if not (info and info.itemID == s.itemID) then return nil end
    if s.count and info.stackCount and info.stackCount ~= s.count then return nil end
    return info
end

-- Was aus der Liste liegt noch unverändert auf seinem Platz? Plätze, die einmal leer oder anders belegt waren (gone),
-- nie wieder – sonst ginge ein zurückgekaufter oder von Hand zurückgeholter Stapel ein zweites Mal weg.
local function StillThere(list, gone)
    local rest = {}
    for _, s in ipairs(list) do
        if not gone[s] and Unchanged(s) then rest[#rest + 1] = s end
    end
    return rest
end

local function UseAll(slots, stillOk, combatText, append)
    if append and useTicker and useList then
        local seen = {}
        for _, s in ipairs(useList) do seen[s.bag .. ":" .. s.slot] = true end
        for _, s in ipairs(slots) do
            if not seen[s.bag .. ":" .. s.slot] then useList[#useList + 1] = s end
        end
        return
    end
    if useTicker then useTicker:Stop() end
    local list, i, round, usedAt = slots, 0, 1, nil
    local gone = {}
    useList = list
    -- über ezCores Takt (ns.Ticker, P4-uebergreifend-02): ein Fehler steht mit Ort „Select.Use“ in ezBags Fehlerliste
    local griff
    griff = ns.Ticker(SELL_INTERVAL, function()
        local prev = list[i]
        if prev then
            local info = Unchanged(prev)
            if not info then
                gone[prev] = true
            elseif info.isLocked and usedAt and GetTime() - usedAt < Select.USE_WAIT then
                return   -- der Server hat den vorigen Platz noch nicht freigegeben
            end
        end
        i = i + 1
        local s = list[i]
        local leftover = false   -- Kampf zwischen zwei Durchgängen: es liegt noch etwas da
        if not s and round < Select.USE_ROUNDS and stillOk() then
            local rest = StillThere(list, gone)
            if #rest > 0 and #rest < #list then
                if ns.InCombat() then
                    leftover = true
                else
                    if useList == list then useList = rest end
                    list, i, round = rest, 1, round + 1
                    s = list[1]
                end
            end
        end
        local fight = (s ~= nil or leftover) and ns.InCombat()
        if not s or fight or not stillOk() then
            griff:Stop()
            if useList == list then useTicker, useList = nil, nil end
            if fight then ns.Print(combatText) end
            return
        end
        local info = C_Container.GetContainerItemInfo(s.bag, s.slot)
        usedAt = nil
        if info and info.itemID == s.itemID and not info.isLocked then
            C_Container.UseContainerItem(s.bag, s.slot)
            usedAt = GetTime()
        end
    end, nil, "Select.Use")
    useTicker = griff
end
Select.UseAll = UseAll   -- auch für zusammengefasste Stapel per Rechtsklick (Stacks.lua)
function Select.Busy() return useTicker ~= nil end   -- läuft ein Durchgang (Verkaufen, Umlegen)? Für das Nachrücken

function Select.Sell(view)
    if not AtMerchant() then return 0 end
    if ns.InCombat() then
        ezCore.CombatNotice(ns, L.SELL_WHAT)   -- ein Satz zur Kampfsperre (T18-1)
        return 0
    end
    local list, locked = SellList(view)
    -- Liegen gebliebene Stapel mit Schloss nennen (wie der Plunder-Verkauf mit SOLD_PROTECTED), nie still weniger
    if locked > 0 then ns.Print(ns.CountText("SELECT_KEPT_LOCK", locked)) end
    if #list == 0 then
        if locked == 0 then ns.Print(L.SELECT_SELL_NONE) end
        return 0
    end
    ns.Print(L.SELECT_SELLING:format(ns.CountWord("STACK", #list)))
    UseAll(list, AtMerchant, ezCore.CombatText(L.SELL_WHAT))
    Select.Clear(view)
    return #list
end

-- An der Bank: Tasche ↔ Bank (Rechtsklick-Verhalten des Spiels). Wie das Umlagern mit den Pfeilen nie im Kampf.
function Select.Move(view)
    if not AtBank() then return 0 end
    if ns.InCombat() then
        ezCore.CombatNotice(ns, L.TRANSFER_WHAT)
        return 0
    end
    local list = LiveSlots(view)
    if #list == 0 then return 0 end
    UseAll(list, AtBank, ezCore.CombatText(L.TRANSFER_WHAT))
    Select.Clear(view)
    return #list
end

-- An den offenen Brief anhängen (Stacks.Attach: ezMail bzw. ezCores Schlange; hört auf, wenn der Brief voll ist). Läuft
-- dort schon etwas, bleibt die Auswahl stehen.
function Select.Attach(view)
    if not AtMail() then return 0 end
    local entries = {}
    for _, s in ipairs(LiveSlots(view)) do entries[#entries + 1] = { bag = s.bag, slot = s.slot, itemID = s.itemID } end
    if not ns.Stacks.Attach(entries) then return 0 end
    Select.Clear(view)
    return #entries
end

-- Markierte Plätze der offenen Gildenbank: { tab, slot, itemID } je Platz (für Transfer.WithdrawSlots).
local function GuildSlots(view)
    local list = {}
    for _, entry in ipairs(Select.Picked(view)) do
        if type(entry.guildTab) == "number" and entry.slot and entry.itemID then
            list[#list + 1] = { tab = entry.guildTab, slot = entry.slot, itemID = entry.itemID }
        end
    end
    return list
end

-- Gildenbank: markierte Plätze in die Tasche legen – ein Platz je Schritt über den Entnahme-Ablauf (Transfer.lua),
-- der das Entnahme-Limit des Rangs und die volle Tasche beachtet und am Ende meldet, was kam und was blieb.
-- → Zahl der Plätze, deren Entnahme begonnen hat (0 mit Meldung, wenn es nicht geht)
function Select.Withdraw(view)
    local slots = GuildSlots(view)
    if #slots == 0 then return 0 end
    local started, reason = ns.Transfer.WithdrawSlots(slots)
    if not started then
        local text = ns.Transfer.ReasonText(reason)
        if text then ns.Print(text) end
        return 0
    end
    Select.Clear(view)
    return #slots
end

-- → true, wenn das Menü aufging (false: Client ohne Menü-Baukasten)
function Select.OpenMenu(owner, view)
    if not view then return false end
    if not Select.IsActive(view) then Select.SetActive(view, true) end
    local n = Select.Count(view)
    return ezCore.Menu.Open(owner, function(root)
        root:CreateTitle(n > 0 and L.SELECT_TITLE_N:format(n) or L.SELECT_TITLE)
        if n > 0 then
            local assign = root:CreateButton(L.SELECT_ASSIGN)
            assign:CreateButton(L.MENU_AUTO, function() Select.Assign(view, "auto") end)
            assign:CreateDivider()
            for _, key in ipairs(ns.ASSIGNABLE) do
                assign:CreateButton(ns.Groups.Label(key), function() Select.Assign(view, key) end)
            end
            local customs = ns.Groups.CustomKeys()
            if #customs > 0 then
                assign:CreateDivider()
                for _, key in ipairs(customs) do
                    assign:CreateButton(ns.Groups.Label(key), function() Select.Assign(view, key) end)
                end
            end
            local live = #LiveSlots(view)
            if live > 0 and AtMerchant() then
                -- Zahl aus der Liste, die Select.Sell verkauft (P4-ezBag-07); nichts verkaufbar: grau mit Grund
                local sell, locked, worthless = SellList(view)
                local n = #sell
                local entry = root:CreateButton(L.SELECT_SELL:format(n), function()
                    if n == 0 then return end
                    ezCore.Confirm(Select.SellPrompt(n, locked, worthless), function() Select.Sell(view) end)
                end)
                if n == 0 and type(entry) == "table" then
                    if type(entry.SetEnabled) == "function" then entry:SetEnabled(false) end
                    ezCore.Menu.Tip(entry, L.SELECT_SELL:format(0), L.SELECT_SELL_NONE)
                end
            end
            if live > 0 and AtMail() then
                root:CreateButton(L.SELECT_MAIL:format(live), function() Select.Attach(view) end)
            end
            if live > 0 and AtBank() then
                root:CreateButton(L.SELECT_MOVE:format(live), function() Select.Move(view) end)
            end
            -- Gildenbank: markierte Plätze entnehmen (dort gibt es kein „Benutzen“ wie an der Bank)
            local stored = #GuildSlots(view)
            if stored > 0 then
                root:CreateButton(L.SELECT_WITHDRAW:format(stored), function() Select.Withdraw(view) end)
            end
            root:CreateDivider()
            root:CreateButton(L.SELECT_CLEAR, function() Select.Clear(view) end)
        end
        root:CreateButton(L.SELECT_ALL, function() Select.PickAll(view) end)
        root:CreateButton(L.SELECT_END, function() Select.SetActive(view, false) end)
    end)
end

---------------------------------------------------------------------------
-- Knopf in der Werkzeugleiste (Toolbar.lua ruft das auf)
---------------------------------------------------------------------------

-- Linksklick: Auswahl einschalten. Läuft sie schon, öffnet auch der Linksklick das Menü – auch ohne markierten
-- Platz, damit „Alles markieren“ und „Auswahl beenden“ einen sichtbaren Weg haben (Leitlinie 3). Rechtsklick: Menü.
function Select.OnToolbarClick(button, view, mouse)
    if not view then return end
    if mouse == "RightButton" or Select.IsActive(view) then
        local wasActive = Select.IsActive(view)
        -- Ohne Menü-Baukasten bleibt der Linksklick der Schalter (sonst ließe sich die Auswahl nicht beenden).
        if Select.OpenMenu(button, view) == false and mouse ~= "RightButton" and wasActive then Select.ToggleMode(view) end
        return
    end
    Select.ToggleMode(view)
end

function Select.TooltipLines(view)
    local lines = { L.SELECT_TIP }
    if view and Select.IsActive(view) then
        local n = Select.Count(view)
        lines[#lines + 1] = { n > 0 and L.SELECT_ACTIVE_N:format(n) or L.SELECT_ACTIVE, ns.TipRGB("good") }
    end
    lines[#lines + 1] = { L.SELECT_RIGHT, ns.TipRGB("hint") }
    return lines
end
