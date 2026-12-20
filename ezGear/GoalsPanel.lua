local ADDON, ns = ...
local L = ns.L
local Core = ezCore

--[[
    Seitenteil „Ausrüstungsziele“ am Charakterfenster mit dem Reiter „Jagd“ und den Platzmarken (15.12.2026; Antworten
    des Spielers „Seitenteil + Platzmarke“ und „Reiter „Jagd“ im Seitenteil“). Gerechnet wird in Goals.lua und Hunt.lua.

    Leitlinie 1: Blizzard hat auf Forever kein Beutejournal (Blizzard_EncounterJournal lädt dort nicht), und ein fünfter
    Reiter in Blizzards rechtem Teil des Charakterfensters ginge nur über Blizzards Tabelle PAPERDOLL_SIDEBARS
    (Leitlinie 5). Darum ezCores Seitenteil (Core.NewSidePanel, Blizzards ButtonFrameTemplate über Core.PanelLook) als
    Kind von PaperDollFrame – es erscheint, verschwindet und wandert mit dem Charakterfenster – und zwei Symbol-Reiter im
    Seitenreiter-Stapel (Core.CreateSideTab) wie bei ezCraft: „Ausrüstungsziele“ und „Jagd“. Der Pfeil des Seitenteils
    bleibt verborgen; Blizzards X schließt.

    Leitlinie 3: Platzknöpfe, „Stufen voraus“ mit − und +, Filter als Haken, „Empfohlen“, „AtlasLoot-Beute“ (lädt
    AtlasLoots Modul auf Klick, nur solange es nicht geladen ist), je Zeile „Merken“, „Karte“ und
    (bei offenem Auktionshaus und handelbaren Teilen) „Suchen“. Zusätzlich wählt das Überfahren eines Blizzard-Platzes
    bei offenem Seitenteil diesen Platz (HookScript, kein Klick).
    Platzmarke: ein eigenes Kind am Blizzard-Platz unten links (oben rechts Itemlevel, unten Haltbarkeit, oben links
    „Verzauberung fehlt“) – grüner Pfeil, wenn ein jetzt tragbares besseres Teil bekannt ist; Klick öffnet die Liste
    auf diesem Platz. Blizzards Klicks auf den Platz bleiben unberührt.
    Leitlinie 5: nur HookScript, eigene Rahmen, gebaut außerhalb des Kampfes; Laden und Durchgang pausieren im Kampf.
    Leitlinie 9: Läuft ein Addon mit derselben Liste (gearGoals), zeigt das Seitenteil nur den Hinweis.
]]

local Panel = {}
ns.GoalsPanel = Panel

Panel.WIDTH = 320
Panel.GAP = 36                -- Platz für die Seitenreiter rechts am Charakterfenster
Panel.ROW_H = 20
Panel.SLOT_SIZE = 24
Panel.SLOTS_PER_ROW = 9
Panel.LIST_TOP = 198          -- Liste der Ziele unter Platzknöpfen, Vorausschau, Filtern, Quellen-Zeile und Stand
Panel.HUNT_TOP = 62           -- Liste der Jagd unter Stand und Knopf
Panel.NOTE_H = 40
Panel.MARK_SIZE = 14
Panel.TAB_ICONS = { goals = "Interface\\Icons\\INV_Chest_Chain_05", hunt = "Interface\\Icons\\INV_Misc_Map_01" }
Panel.VIEWS = { "goals", "hunt" }
Panel.FILTERS = { "now", "tradeable", "placed" }

local panel, scroll, content
local rows, slotButtons, tabs, marks, filterBoxes = {}, {}, {}, {}, {}
local hooked = {}

local function UI() return ns.db and ns.db.ui or {} end
function Panel.Frame() return panel end
function Panel.Tabs() return tabs end
function Panel.Marks() return marks end
function Panel.Rows() return rows end
function Panel.SlotButtons() return slotButtons end

function Panel.View()
    local v = UI().goalsView
    return (v == "hunt") and "hunt" or "goals"
end
function Panel.Slot()
    local slot = ns.Num(UI().goalsSlot)
    return slot or 1
end

local function Font(parent, role, layer)
    return parent:CreateFontString(nil, layer or "OVERLAY", Core.Style.FONT[role] or Core.Style.FONT.text)
end
local function Color(fs, role) Core.Style.SetTextColor(fs, role) end

local function SmallButton(parent, text, width)
    local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    b:SetSize(width or 60, 18)
    b:SetText(text)
    b:SetScript("OnLeave", GameTooltip_Hide)
    return b
end

local function IconButton(parent, size, file)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(size, size)
    b.Icon = b:CreateTexture(nil, "ARTWORK")
    b.Icon:SetAllPoints()
    if file then b.Icon:SetTexture(file) end
    b:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
    b:SetScript("OnLeave", GameTooltip_Hide)
    return b
end

---------------------------------------------------------------------------
-- Zeilen
---------------------------------------------------------------------------

local function SlotLabel(slot)
    local ES = Core.EquipSlots
    return ES and ES.Label and ES.Label(slot) or tostring(slot)
end
Panel.SlotLabel = SlotLabel

local function RowTip(row)
    local data = row.data
    if not data then return end
    GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
    local ok = pcall(GameTooltip.SetItemByID, GameTooltip, data.id)
    if not ok then GameTooltip:SetText(data.name or ("#" .. data.id)) end
    local function Add(text, role)
        local r, g, b = Core.Style.Color(role or "highlight")
        GameTooltip:AddLine(text, r, g, b, true)
    end
    Add(" ")
    if data.level then
        Add(data.levelGuessed and L.GOALS_TIP_LEVEL_GUESSED:format(data.level) or L.GOALS_TIP_LEVEL:format(data.level), "normal")
    end
    if row.view == "goals" then
        if data.info then
            local text = ns.Score.Describe(data.info)
            if type(text) == "string" and text ~= "" then Add(text, data.verdict == "better" and "good" or "normal") end
        end
        if data.estimated then
            Add(L.GOALS_TIP_ROLL:format(ns.Goals.RollText(data.roll) or "?"), "warn")
        elseif data.rollUnknown then
            Add(L.GOALS_TIP_ROLL_UNKNOWN, "warn")
        end
        -- Rang mit gemittelten Benutzen- und Auslöse-Effekten (Leitlinie 11: die Quelle der Zahl steht dabei)
        if data.averaged then Add(L.GOALS_TIP_AVERAGED, "warn") end
        local req = data.reqUnmet and ns.Goals.ReqText(data.req)
        if req then Add(L.GOALS_TIP_REQ:format(req), "bad") end
        if data.pctBest then Add(L.GOALS_TIP_PCT:format(data.pctBest), "normal") end
        if data.have then Add(data.estimated and L.GOALS_TIP_HAVE_ROLL or L.GOALS_TIP_HAVE, "good") end
        Add(L["GOALS_TIP_FROM_" .. tostring(data.from)] or L.GOALS_TIP_FROM_client, "gray")
    else
        Add(L.HUNT_TIP_SLOT:format(SlotLabel(data.slot)), "normal")
        if data.done then Add(L.HUNT_DONE, "good") end
    end
    Add(ns.Goals.SourceText(data.id, true) or L.GOALS_TIP_NO_SOURCE, "gray")
    GameTooltip:Show()
end

local function NewRow(i)
    local row = CreateFrame("Button", nil, content)
    row:SetHeight(Panel.ROW_H)
    row:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -(i - 1) * Panel.ROW_H)
    row:SetPoint("RIGHT", content, "RIGHT", 0, 0)
    row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
    row.Icon = row:CreateTexture(nil, "ARTWORK")
    row.Icon:SetSize(16, 16)
    row.Icon:SetPoint("LEFT", row, "LEFT", 2, 0)
    row.Name = Font(row, "text")
    row.Name:SetPoint("LEFT", row.Icon, "RIGHT", 4, 0)
    row.Name:SetWidth(130)
    row.Name:SetJustifyH("LEFT")
    if row.Name.SetWordWrap then row.Name:SetWordWrap(false) end
    row.Level = Font(row, "text")
    row.Level:SetPoint("LEFT", row.Name, "RIGHT", 2, 0)
    row.Level:SetWidth(36)
    row.Level:SetJustifyH("RIGHT")
    row.Gain = Font(row, "text")
    row.Gain:SetPoint("LEFT", row.Level, "RIGHT", 2, 0)
    row.Gain:SetWidth(44)
    row.Gain:SetJustifyH("RIGHT")
    -- Knöpfe rechts: Merken bzw. Entfernen, Karte, Suchen
    row.Mark = IconButton(row, 16)
    row.Mark:SetPoint("RIGHT", row, "RIGHT", -2, 0)
    row.Map = IconButton(row, 16, "Interface\\Icons\\INV_Misc_Map_01")
    row.Map:SetPoint("RIGHT", row.Mark, "LEFT", -2, 0)
    row.Search = IconButton(row, 16, "Interface\\Icons\\INV_Misc_Coin_01")
    row.Search:SetPoint("RIGHT", row.Map, "LEFT", -2, 0)
    row.Map:SetScript("OnClick", function(self) ns.Try("GoalsMap", Panel.OnMap, self:GetParent()) end)
    row.Map:SetScript("OnEnter", function(self) Core.ShowTip(self, L.GOALS_MAP, L.GOALS_MAP_TIP) end)
    row.Mark:SetScript("OnClick", function(self) ns.Try("GoalsMark", Panel.OnMark, self:GetParent()) end)
    row.Mark:SetScript("OnEnter", function(self)
        local parent = self:GetParent()
        local hunted = parent.data and ns.Hunt.Has(parent.data.id)
        Core.ShowTip(self, hunted and L.GOALS_HUNT_REMOVE or L.GOALS_HUNT_ADD,
            hunted and L.GOALS_HUNT_REMOVE_TIP or L.GOALS_HUNT_ADD_TIP)
    end)
    row.Search:SetScript("OnClick", function(self) ns.Try("GoalsSearch", Panel.OnSearch, self:GetParent()) end)
    row.Search:SetScript("OnEnter", function(self) Core.ShowTip(self, L.GOALS_SEARCH, L.GOALS_SEARCH_TIP) end)
    -- Jagd: „Quest verfolgen“ an der Stelle von „Suchen“ (nur, wenn die Quest der Belohnung in deinem Log steht)
    row.Track = IconButton(row, 16, "Interface\\GossipFrame\\ActiveQuestIcon")
    row.Track:SetPoint("RIGHT", row.Map, "LEFT", -2, 0)
    row.Track:SetScript("OnClick", function(self) ns.Try("HuntTrack", Panel.OnTrack, self:GetParent()) end)
    row.Track:SetScript("OnEnter", function(self) Core.ShowTip(self, L.HUNT_TRACK, L.HUNT_TRACK_TIP:format(self.quest or "?")) end)
    row.Track:Hide()
    row:SetScript("OnEnter", function(self) ns.Try("GoalsTip", RowTip, self) end)
    row:SetScript("OnLeave", GameTooltip_Hide)
    rows[i] = row
    return row
end

local function AuctionOpen()
    local f = rawget(_G, "AuctionHouseFrame")
    return type(f) == "table" and f.IsShown and f:IsShown() == true
end

local function SetMarkIcon(row)
    local hunted = row.data and ns.Hunt.Has(row.data.id)
    if row.view == "hunt" then
        row.Mark.Icon:SetTexture("Interface\\Buttons\\UI-StopButton")
    elseif hunted then
        row.Mark.Icon:SetTexture("Interface\\RaidFrame\\ReadyCheck-Ready")
    else
        row.Mark.Icon:SetTexture("Interface\\PaperDollInfoFrame\\Character-Plus")
    end
end

function Panel.FillRow(row, data, view)
    row.data, row.view = data, view
    row.Icon:SetTexture(data.icon or "Interface\\Icons\\INV_Misc_QuestionMark")
    local name = data.name or ("#" .. data.id)
    if data.estimated or data.averaged then name = name .. " ~" end
    row.Name:SetText(name)
    row.Name:SetTextColor(Core.QualityRGB(data.quality))
    row.Level:SetText(data.level and ((data.levelGuessed and "~" or "") .. data.level) or "")
    local own = ns.Level.Player() or 1
    Color(row.Level, (data.level and data.level > own) and "warn" or "highlight")
    if view == "goals" then
        local share = data.share
        if share then
            row.Gain:SetText(ns.Score.Signed(share))
        else
            row.Gain:SetText(data.pctBest and Core.Percent(data.pctBest) or "")
        end
        -- gelb wie der gelbe Pfeil: jeder Stand „sobald …“ (Score.LATER, auch „erst lernen“) und fehlender Ruf
        local later = ns.Score.LATER[data.verdict or ""] or data.verdict == "req"
        Color(row.Gain, data.verdict == "better" and "good" or later and "warn" or data.verdict == "worse" and "bad"
            or "highlight")
        row.Search:SetShown(AuctionOpen() and data.bind == ns.Goals.BIND_EQUIP)
        row.Track:Hide()
    else
        row.Gain:SetText(data.done and L.HUNT_DONE or ns.Goals.WhenText(data.level))
        Color(row.Gain, data.done and "good" or "highlight")
        row.Search:Hide()
        local quest, name, watched
        if not data.done then quest, name, watched = ns.Hunt.QuestOf(data.id) end
        row.Track.quest = name
        row.Track:SetShown(quest ~= nil and not watched)
    end
    row.Map:SetShown(ns.Goals.Place(data.id) ~= nil)
    SetMarkIcon(row)
    row:SetAlpha(data.done and 0.6 or 1)
    row:Show()
end

function Panel.OnMap(row)
    if not (row and row.data) then return end
    ns.Hunt.ShowPlace(row.data.id)
end

function Panel.OnMark(row)
    if not (row and row.data) then return end
    if row.view == "hunt" then
        ns.Hunt.Remove(row.data.id)
    else
        ns.Hunt.Toggle(row.data.id, Panel.Slot())
    end
    Panel.Refresh()
end

function Panel.OnTrack(row)
    if not (row and row.data) then return end
    ns.Hunt.Track(row.data.id)
    Panel.Refresh()
end

function Panel.OnSearch(row)
    if not (row and row.data) then return end
    Core.AskModule(ns, "ezAuction", "Search", row.data.id)
end

---------------------------------------------------------------------------
-- Kopf der Ziele: Platzknöpfe, Vorausschau, Filter, Stand
---------------------------------------------------------------------------

local function SlotIcon(slot)
    local tex = ns.Call(GetInventoryItemTexture, "player", slot)
    if type(tex) == "number" or type(tex) == "string" then return tex end
    local ES = Core.EquipSlots
    local entry = ES and ES.BY_SLOT and ES.BY_SLOT[slot]
    local _, empty = ns.Call(GetInventorySlotInfo, entry and entry.name or "")
    return empty or "Interface\\PaperDoll\\UI-Backpack-EmptySlot"
end

function Panel.Select(slot)
    slot = ns.Num(slot)
    if not slot then return false end
    local ui = UI()
    if ui.goalsSlot == slot and ui.goalsView ~= "hunt" then return false end
    ui.goalsSlot, ui.goalsView = slot, "goals"
    Panel.Refresh()
    return true
end

local function BuildSlots(parent)
    for i, slot in ipairs(ns.Goals.SLOTS) do
        local ok, b = pcall(CreateFrame, "CheckButton", nil, parent)
        if not ok then b = CreateFrame("Button", nil, parent) end
        b:SetSize(Panel.SLOT_SIZE, Panel.SLOT_SIZE)
        local col, line = (i - 1) % Panel.SLOTS_PER_ROW, math.floor((i - 1) / Panel.SLOTS_PER_ROW)
        b:SetPoint("TOPLEFT", parent, "TOPLEFT", 12 + col * (Panel.SLOT_SIZE + 3), -(Core.PANEL_TOP + 6) - line * (Panel.SLOT_SIZE + 3))
        b.Icon = b:CreateTexture(nil, "ARTWORK")
        b.Icon:SetAllPoints()
        b:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
        if Core.SetCheckedGlow then Core.SetCheckedGlow(b, b.Icon) end
        b.slot = slot
        b:SetScript("OnClick", function(self) ns.Try("GoalsSlot", Panel.Select, self.slot) end)
        b:SetScript("OnEnter", function(self)
            local best = ns.Goals.ScanResult(self.slot)
            local body = L.GOALS_SLOT_TIP
            if best then body = body .. "\n\n" .. L.GOALS_MARK_BETTER:format(best.name or ("#" .. best.id)) end
            Core.ShowTip(self, SlotLabel(self.slot), body)
        end)
        b:SetScript("OnLeave", GameTooltip_Hide)
        slotButtons[slot] = b
    end
end

local function BuildHead(parent)
    local y = -(Core.PANEL_TOP + 6) - 2 * (Panel.SLOT_SIZE + 3) - 6
    parent.Ahead = Font(parent, "label")
    parent.Ahead:SetPoint("TOPLEFT", parent, "TOPLEFT", 12, y - 3)
    parent.Less = SmallButton(parent, "-", 22)
    parent.Less:SetPoint("LEFT", parent.Ahead, "RIGHT", 6, 0)
    parent.More = SmallButton(parent, "+", 22)
    parent.More:SetPoint("LEFT", parent.Less, "RIGHT", 2, 0)
    for _, b in ipairs({ parent.Less, parent.More }) do
        b:SetScript("OnEnter", Core.TipScript(L.GOALS_AHEAD_TITLE, L.GOALS_AHEAD_TIP))
    end
    parent.Less:SetScript("OnClick", function() ns.Goals.SetAhead(ns.Goals.Ahead() - 1) Panel.Refresh() end)
    parent.More:SetScript("OnClick", function() ns.Goals.SetAhead(ns.Goals.Ahead() + 1) Panel.Refresh() end)
    parent.Recommend = SmallButton(parent, L.GOALS_RECOMMEND, 96)
    parent.Recommend:SetPoint("TOPRIGHT", parent, "TOPRIGHT", -12, y)
    parent.Recommend:SetScript("OnClick", function() ns.Try("GoalsRecommend", Panel.OnRecommend) end)
    parent.Recommend:SetScript("OnEnter", Core.TipScript(L.GOALS_RECOMMEND, L.GOALS_RECOMMEND_TIP))
    -- Filter als Haken (Blizzards UICheckButtonTemplate)
    y = y - 24
    local x = 8
    for _, key in ipairs(Panel.FILTERS) do
        local ok, box = pcall(CreateFrame, "CheckButton", nil, parent, "UICheckButtonTemplate")
        if not ok then box = CreateFrame("CheckButton", nil, parent) end
        box:SetSize(22, 22)
        box:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
        box.Label = Font(box, "text")
        box.Label:SetPoint("LEFT", box, "RIGHT", 0, 1)
        box.Label:SetText(L["GOALS_FILTER_" .. key])
        box.key = key
        box:SetScript("OnClick", function(self)
            ns.Goals.SetFilter(self.key, self:GetChecked() and true or false)
            Panel.Refresh()
        end)
        box:SetScript("OnEnter", Core.TipScript(L["GOALS_FILTER_" .. key], L["GOALS_FILTER_" .. key .. "_TIP"]))
        box:SetScript("OnLeave", GameTooltip_Hide)
        filterBoxes[key] = box
        x = x + 100
    end
    -- Quellen-Zeile: links „Bester Dungeon jetzt“ (nach dem Durchgang über alle Plätze), rechts „AtlasLoot-Beute“ (nur
    -- solange AtlasLoots Modul nicht geladen ist)
    y = y - 24
    parent.Dungeon = CreateFrame("Button", nil, parent)
    parent.Dungeon:SetPoint("TOPLEFT", parent, "TOPLEFT", 12, y - 2)
    parent.Dungeon:SetSize(Panel.WIDTH - 24 - 130, 18)
    parent.Dungeon.Text = Font(parent.Dungeon, "label")
    parent.Dungeon.Text:SetAllPoints()
    parent.Dungeon.Text:SetJustifyH("LEFT")
    if parent.Dungeon.Text.SetWordWrap then parent.Dungeon.Text:SetWordWrap(false) end
    parent.Dungeon:SetScript("OnEnter", function(self) ns.Try("GoalsDungeon", Panel.DungeonTip, self) end)
    parent.Dungeon:SetScript("OnLeave", GameTooltip_Hide)
    parent.Dungeon:SetScript("OnClick", function() ns.Try("GoalsDungeon", Panel.OnDungeon) end)
    parent.Dungeon:Hide()
    parent.Atlas = SmallButton(parent, L.GOALS_ATLAS, 124)
    parent.Atlas:SetPoint("TOPRIGHT", parent, "TOPRIGHT", -12, y - 2)
    parent.Atlas:SetScript("OnClick", function() ns.Try("GoalsAtlas", Panel.OnAtlas) end)
    parent.Atlas:SetScript("OnEnter", Core.TipScript(L.GOALS_ATLAS, L.GOALS_ATLAS_TIP))
    parent.Atlas:Hide()
    parent.Status = Font(parent, "hint")
    parent.Status:SetPoint("TOPLEFT", parent, "TOPLEFT", 12, y - 26)
    parent.Status:SetWidth(Panel.WIDTH - 24)
    parent.Status:SetJustifyH("LEFT")
    parent.Status:SetJustifyV("TOP")
    parent.Status:SetHeight(30)
end

-- Kopf der Jagd: Stand, „Erledigte streichen“
local function BuildHuntHead(parent)
    parent.HuntStatus = Font(parent, "hint")
    parent.HuntStatus:SetPoint("TOPLEFT", parent, "TOPLEFT", 12, -(Core.PANEL_TOP + 10))
    parent.HuntStatus:SetWidth(Panel.WIDTH - 140)
    parent.HuntStatus:SetJustifyH("LEFT")
    parent.Clear = SmallButton(parent, L.HUNT_CLEAR, 120)
    parent.Clear:SetPoint("TOPRIGHT", parent, "TOPRIGHT", -12, -(Core.PANEL_TOP + 6))
    parent.Clear:SetScript("OnClick", function() ns.Hunt.ClearDone() Panel.Refresh() end)
    parent.Clear:SetScript("OnEnter", Core.TipScript(L.HUNT_CLEAR, L.HUNT_CLEAR_TIP))
end

---------------------------------------------------------------------------
-- Stand und Liste
---------------------------------------------------------------------------

function Panel.StatusText(result)
    if not result then return "" end
    if result.state == "held" then return L.GOALS_HELD:format(ns.Goals.HeldBack() or "?") end
    if result.state == "off" then return L.GOALS_OFF:format(ns.PathText("OPT_HEADER_GOALS", "OPT_goals")) end
    if result.state == "none" then return L.GOALS_PICK_SLOT end
    -- Zahl je Quelle; Client immer, die anderen nur, wenn sie etwas beitragen
    local c, parts, total = result.count or {}, {}, 0
    for _, key in ipairs(ns.Goals.SOURCES) do
        local n = c[key] or 0
        total = total + n
        if n > 0 or key == "client" then parts[#parts + 1] = L["GOALS_COUNT_" .. key]:format(n) end
    end
    local text = L.GOALS_STATUS:format(result.from or 0, result.to or 0, total, table.concat(parts, ", "))
    if result.state == "loading" and result.loading then
        text = text .. "\n" .. L.GOALS_LOADING:format(result.loading.done, result.loading.total)
    elseif result.questie == "building" then
        text = text .. "\n" .. L.GOALS_QUESTIE_BUILDING
    elseif #result.rows == 0 then
        text = text .. "\n" .. L.GOALS_EMPTY
    end
    return text
end

local function ShowGoalsHead(shown)
    for _, b in pairs(slotButtons) do b:SetShown(shown) end
    for _, box in pairs(filterBoxes) do box:SetShown(shown) end
    for _, f in ipairs({ panel.Ahead, panel.Less, panel.More, panel.Recommend }) do f:SetShown(shown) end
    local dungeon = shown and Panel.DungeonText(ns.Goals.BestDungeon())
    panel.Dungeon.Text:SetText(dungeon or "")
    panel.Dungeon:SetShown(dungeon ~= nil and dungeon ~= false)
    -- „AtlasLoot-Beute“ nur, solange AtlasLoots Modul installiert, aber nicht geladen ist
    local atlas = shown and ns.Goals.AtlasState()
    panel.Atlas:SetShown(atlas == "unloaded" or atlas == "loading")
    panel.Atlas:SetEnabled(atlas == "unloaded")
    panel.Atlas:SetText(atlas == "loading" and L.GOALS_ATLAS_LOADING or L.GOALS_ATLAS)
end

-- „Bester Dungeon jetzt: Name (n Plätze)“ – nach dem Durchgang über alle Plätze (Platzmarken, „Empfohlen“)
function Panel.DungeonText(best)
    if not best then return nil end
    local n = #best.slots
    return L.GOALS_DUNGEON:format(best.name or "?", n == 1 and L.GOALS_DUNGEON_ONE or L.GOALS_DUNGEON_MANY:format(n))
end

function Panel.DungeonTip(self)
    local best = ns.Goals.BestDungeon()
    if not best then return end
    local lines = {}
    for _, e in ipairs(best.slots) do
        local gain = e.row.share and ns.Score.Signed(e.row.share) or ""
        lines[#lines + 1] = ("%s: %s %s"):format(SlotLabel(e.slot), e.row.name or ("#" .. e.row.id), gain)
    end
    local src = best.source and Core.Sources and Core.Sources.Label({ source = best.source, sourceKey = best.sourceKey }, true)
    local body = L.GOALS_DUNGEON_TIP .. "\n\n" .. table.concat(lines, "\n")
    if src then body = body .. "\n\n" .. src end
    Core.ShowTip(self, best.name or "?", body)
end

-- Klick: der erste Platz mit einem Teil aus diesem Dungeon
function Panel.OnDungeon()
    local best = ns.Goals.BestDungeon()
    if not (best and best.slots[1]) then return false end
    return Panel.Select(best.slots[1].slot)
end

-- Klick auf „AtlasLoot-Beute“: AtlasLoots Modul laden (außerhalb des Kampfes, sonst danach), dann neu rechnen.
-- Lädt es nicht (in der Addon-Liste ausgeschaltet), sagt eine Chatzeile warum nichts kam.
function Panel.OnAtlas()
    if ns.InCombat() then Core.CombatNotice(ns, L.GOALS_ATLAS_LATER, "later") end
    local ok = ns.Goals.LoadAtlas(function(state)
        if state ~= "ready" then ns.Print(L.GOALS_ATLAS_FAILED) end
        Panel.Refresh()
        Panel.UpdateMarks()
    end)
    Panel.Refresh()
    return ok
end

local function FillList(list, view)
    for i, data in ipairs(list) do Panel.FillRow(rows[i] or NewRow(i), data, view) end
    for i = #list + 1, #rows do rows[i]:Hide() end
    content:SetHeight(math.max(#list * Panel.ROW_H, 1))
end

function Panel.Refresh()
    if not panel then return end
    local view = Panel.View()
    for key, tab in pairs(tabs) do
        if tab.SetChecked then tab:SetChecked(panel:IsOpen() and view == key) end
        tab:SetShown(ns.Enabled("goals"))
    end
    local overlap = panel.mode == "overlap"
    panel.Note:SetText(overlap and L.GOALS_OVERLAP or "")
    panel.Note:SetShown(overlap)
    if not panel:IsShown() then return end
    Core.PanelTitle(panel, view == "hunt" and L.HUNT_TITLE or L.GOALS_TITLE)
    local isGoals = view == "goals"
    panel.HuntStatus:SetShown(not isGoals)
    panel.Clear:SetShown(not isGoals)
    local held = ns.Goals.HeldBack()
    if isGoals then
        local slot = Panel.Slot()
        for s, b in pairs(slotButtons) do
            b.Icon:SetTexture(SlotIcon(s))
            if b.SetChecked then b:SetChecked(s == slot) end
        end
        panel.Ahead:SetText(L.GOALS_AHEAD:format(ns.Goals.Ahead()))
        local filters = ns.Goals.Filters()
        for key, box in pairs(filterBoxes) do box:SetChecked(filters[key] == true) end
        ShowGoalsHead(not held)
        local result = ns.Goals.For(slot)
        panel.Status:SetText(Panel.StatusText(result))
        if panel.recommendText and not held then
            panel.Status:SetText(panel.Status:GetText() .. "\n" .. panel.recommendText)
        end
        panel.Status:SetShown(true)
        scroll:SetPoint("TOPLEFT", panel, "TOPLEFT", 8, -Panel.LIST_TOP)
        FillList(held and {} or result.rows, "goals")
    else
        ShowGoalsHead(false)
        panel.Status:SetShown(false)
        local list = ns.Hunt.List()
        local open, done = ns.Hunt.Count()
        panel.HuntStatus:SetText(#list == 0 and L.HUNT_EMPTY or L.HUNT_STATUS:format(open, done))
        panel.Clear:SetEnabled(done > 0)
        scroll:SetPoint("TOPLEFT", panel, "TOPLEFT", 8, -Panel.HUNT_TOP)
        FillList(list, "hunt")
    end
    scroll:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -28, overlap and Panel.NOTE_H or 10)
end

-- „Empfohlen“: Durchgang über alle Plätze, danach bis zu drei Plätze mit dem größten Gewinn; der beste wird gewählt
function Panel.OnRecommend()
    local function Show()
        local list = ns.Goals.Recommended()
        if #list == 0 then
            panel.recommendText = L.GOALS_RECOMMEND_NONE
        else
            local names = {}
            for _, e in ipairs(list) do names[#names + 1] = SlotLabel(e.slot) end
            panel.recommendText = L.GOALS_RECOMMEND_LINE:format(table.concat(names, ", "))
            UI().goalsSlot = list[1].slot
        end
        Panel.Refresh()
        Panel.UpdateMarks()
    end
    if ns.Goals.Scanned() then Show() return true end
    panel.recommendText = L.GOALS_RECOMMEND_RUNNING
    Panel.Refresh()
    -- läuft schon ein Durchgang (etwa der beim Öffnen des Charakterfensters), kommt Show an dessen Ende
    if ns.Goals.Scan(Show) then return true end
    panel.recommendText = nil
    Panel.Refresh()
    return false
end

---------------------------------------------------------------------------
-- Öffnen, Schließen, Reiter
---------------------------------------------------------------------------

function Panel.Open(view)
    if not panel then
        Panel.Install()
        if not panel then return false end
    end
    local ui = UI()
    ui.goalsView = (view == "hunt") and "hunt" or (view == "goals" and "goals") or ui.goalsView
    -- Charakterfenster auf (Core.OpenPanel, außerhalb des Kampfes)
    local paper = rawget(_G, "PaperDollFrame")
    if type(paper) == "table" and not paper:IsVisible() then Core.OpenPanel("character") end
    panel:Open()
    Panel.Refresh()
    return true
end

function Panel.ClickTab(view)
    if panel:IsOpen() and Panel.View() == view then
        panel:Close()
    else
        UI().goalsView = view
        panel:Open()
    end
    Panel.Refresh()
end

local function BuildTabs(parent)
    for index, view in ipairs(Panel.VIEWS) do
        local tab = Core.CreateSideTab(parent, { key = "ezGear." .. view, order = index * 10, owner = ADDON })
        if type(tab.Icon) == "table" then Core.SetIcon(tab.Icon, nil, Panel.TAB_ICONS[view]) end
        tab.view = view
        tab:SetScript("OnClick", function(self) ns.Try("GoalsTab", Panel.ClickTab, self.view) end)
        tab:SetScript("OnEnter", function(self)
            local open = panel and panel:IsOpen() and Panel.View() == self.view
            local title = self.view == "hunt" and L.HUNT_TITLE or L.GOALS_TITLE
            local body = self.view == "hunt" and L.HUNT_TAB_TIP or L.GOALS_TAB_TIP
            Core.ShowTip(self, title, body .. "\n\n" .. (open and L.GOALS_TAB_CLOSE or L.GOALS_TAB_OPEN), "ANCHOR_RIGHT")
        end)
        tabs[view] = tab
    end
end

---------------------------------------------------------------------------
-- Blizzards Plätze: Überfahren wählt den Platz, Platzmarke unten links
---------------------------------------------------------------------------

local function SlotButton(slot)
    local ES = Core.EquipSlots
    local name = ES and ES.ButtonName and ES.ButtonName(slot)
    local b = name and rawget(_G, name)
    return type(b) == "table" and b or nil
end

local function MarkTip(self)
    local best = ns.Goals.ScanResult(self.slot)
    if not best then return end
    local gain = best.share and ns.Score.Signed(best.share) or L.GOALS_MARK_GAIN_UNKNOWN
    Core.ShowTip(self, SlotLabel(self.slot), L.GOALS_MARK_TIP:format(best.name or ("#" .. best.id), gain))
end

local function NewMark(slot, button)
    local m = CreateFrame("Button", nil, button)
    m:SetSize(Panel.MARK_SIZE, Panel.MARK_SIZE)
    m:SetPoint("BOTTOMLEFT", button, "BOTTOMLEFT", 1, 1)
    m:SetFrameLevel((button:GetFrameLevel() or 1) + 5)
    m.Icon = m:CreateTexture(nil, "OVERLAY")
    m.Icon:SetAllPoints()
    local atlas = ns.Marks and ns.Marks.ARROW_ATLAS
    if atlas and Core.AtlasExists(atlas) then m.Icon:SetAtlas(atlas) else m.Icon:SetTexture("Interface\\Buttons\\UI-MicroStream-Green") end
    m.slot = slot
    m:SetScript("OnEnter", MarkTip)
    m:SetScript("OnLeave", GameTooltip_Hide)
    m:SetScript("OnClick", function(self)
        UI().goalsSlot = self.slot
        Panel.Open("goals")
    end)
    m:Hide()
    marks[slot] = m
    return m
end

function Panel.UpdateMarks()
    local on = ns.Active("goalsMarks") and ns.Goals.Active()
    for _, slot in ipairs(ns.Goals.SLOTS) do
        local m = marks[slot]
        if not m then
            local button = SlotButton(slot)
            m = button and NewMark(slot, button) or nil
        end
        if m then m:SetShown(on and ns.Goals.ScanResult(slot) ~= nil) end
    end
end

local function HookSlots()
    for _, slot in ipairs(ns.Goals.SLOTS) do
        local button = SlotButton(slot)
        if button and not hooked[button] and button.HookScript then
            hooked[button] = true
            button:HookScript("OnEnter", function()
                if panel and panel:IsShown() and Panel.View() == "goals" and not ns.Goals.HeldBack() then
                    ns.Try("GoalsHover", Panel.Select, slot)
                end
            end)
        end
    end
end

-- Durchgang für Platzmarken und „Bester Dungeon“, solange Blizzards Charakterfenster offen ist: beim Öffnen und nachdem
-- das Ergebnis vergessen wurde (Goals.ForgetAll: Ausrüstung, Stufe, Gewichtung, Quellen) – sonst blieben Marken und
-- „Bester Dungeon“ bis zum nächsten Öffnen weg. Einmal je Stand, gedrosselt (SCAN_DELAY); im Kampf pausiert der
-- Durchgang selbst (Goals.Scan).
Panel.SCAN_DELAY = 0.5
local scanSoon = false
local function WantScan()
    if not (ns.Active("goalsMarks") and ns.Goals.Active()) or ns.Goals.Scanned() or ns.Goals.Scanning() then return false end
    local paper = rawget(_G, "PaperDollFrame")
    return type(paper) == "table" and paper:IsVisible() and true or false
end

-- → true, wenn ein Durchgang vorgemerkt wurde
function Panel.ScanSoon()
    if scanSoon or not WantScan() then return false end
    scanSoon = true
    C_Timer.After(Panel.SCAN_DELAY, function()
        scanSoon = false
        if WantScan() then ns.Try("GoalsScan", ns.Goals.Scan, Panel.UpdateMarks) end
    end)
    return true
end

local function OnPaperShow()
    Panel.UpdateMarks()
    Panel.ScanSoon()
end

-- Stand der Ausrüstungsziele geändert: Ergebnis vergessen (kein Durchgang fertig, keiner läuft) → die Zeile „Empfohlen“
-- gilt nicht mehr; Seitenteil und Marken neu, bei offenem Charakterfenster ein neuer Durchgang
function Panel.OnGoalsChange()
    if panel and not ns.Goals.Scanned() and not ns.Goals.Scanning() then panel.recommendText = nil end
    if panel and panel:IsShown() then Panel.Refresh() end
    Panel.UpdateMarks()
    Panel.ScanSoon()
end

---------------------------------------------------------------------------
-- Bau
---------------------------------------------------------------------------

local function Build(parent)
    local db = ns.db
    panel = Core.NewSidePanel(parent, { name = "ezGearGoals", width = Panel.WIDTH, gap = Panel.GAP, side = "right",
        template = "ButtonFrameTemplate", store = db and db.ui, key = "goalsOpen", open = false, owner = ADDON,
        tip = L.GOALS_TITLE, tipBody = L.GOALS_TAB_TIP,
        onToggle = function() ns.Try("GoalsPanel", Panel.Refresh) end,
        onPlaced = function() ns.Try("GoalsPanel", Panel.Refresh) end })
    if not panel then return nil end
    panel.arrow:Hide()
    Core.PanelLook(panel, L.GOALS_TITLE, { close = true, onClose = function() panel:Close() Panel.Refresh() end })
    BuildSlots(panel)
    BuildHead(panel)
    BuildHuntHead(panel)
    local ok, frame = pcall(CreateFrame, "ScrollFrame", nil, panel, "ScrollFrameTemplate")
    if not (ok and frame) then frame = CreateFrame("ScrollFrame", nil, panel, "UIPanelScrollFrameTemplate") end
    scroll = frame
    scroll:SetPoint("TOPLEFT", panel, "TOPLEFT", 8, -Panel.LIST_TOP)
    scroll:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -28, 10)
    content = CreateFrame("Frame", nil, scroll)
    content:SetSize(Panel.WIDTH - 36, 1)
    scroll:SetScrollChild(content)
    panel.Scroll, panel.Content = scroll, content
    panel.Note = Font(panel, "hint")
    panel.Note:SetPoint("BOTTOMLEFT", panel, "BOTTOMLEFT", 12, 10)
    panel.Note:SetWidth(Panel.WIDTH - 24)
    panel.Note:SetJustifyH("LEFT")
    Color(panel.Note, "warn")
    panel.Note:Hide()
    BuildTabs(parent)
    HookSlots()
    panel:HookScript("OnShow", function() ns.Try("GoalsPanel", Panel.Refresh) end)
    parent:HookScript("OnShow", function() ns.Try("GoalsMarks", OnPaperShow) end)
    ns.Goals.OnChange(function() Panel.OnGoalsChange() end)
    ns.Hunt.OnChange(function() if panel:IsShown() then Panel.Refresh() end end)
    Panel.Refresh()
    Panel.UpdateMarks()
    return panel
end
Panel.Build = Build

-- Erst außerhalb des Kampfes bauen (eigene Rahmen an Blizzards Charakterfenster)
local function Install()
    if panel then return true end
    local parent = rawget(_G, "PaperDollFrame")
    if type(parent) ~= "table" then return false end
    if ns.InCombat() then
        ns.AfterCombat(function() ns.Try("GoalsPanel", Install) end, "goalsPanel")
        return true
    end
    ns.Try("GoalsPanel", Build, parent)
    return panel ~= nil
end
Panel.Install = Install

ns.OnReady(function()
    Install()
    ns.OnSettingChanged(function(key)
        if key == "goals" or key == "goalsMarks" then
            if panel and not ns.Enabled("goals") then panel:Close() end
            ns.Try("GoalsPanel", Panel.Refresh)
            ns.Try("GoalsMarks", Panel.UpdateMarks)
            if panel then ns.Try("GoalsScan", Panel.ScanSoon) end
        end
    end)
end)
