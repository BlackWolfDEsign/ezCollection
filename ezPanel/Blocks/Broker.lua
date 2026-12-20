local _, ns = ...
local L = ns.L

--[[
    Andere Addons (LibDataBroker): Wie Titan zeigt ezPanel die LDB-Anzeigen
    und -Starter anderer Addons (Details, Atlas, DBM, Questie …) als Bausteine.
    ezPanel bringt LDB nicht selbst mit, sondern nutzt die Bibliothek, wenn ein
    anderes Addon sie geladen hat. Alle LDB-Bausteine sind zunächst aus und
    lassen sich per Rechtsklick auf die Leiste → Bausteine → Andere Addons
    einschalten. Rechtsklick geht an das Addon selbst, die ezPanel-Optionen
    öffnet Shift+Rechtsklick.
]]

local ldb

-- Felder der Tabelle eines fremden Addons (P4-ezPanel-01, Leitlinie 6): jedes zuerst über ezCores Core.Peek lesen und
-- vor jedem Vergleich durch ns.Plain führen – ein gesperrter Wert (etwa Leben aus UnitHealth) zählt als nicht gesetzt.
-- Den Text gesperrt durchzureichen ginge nicht: Refresh (Blocks.lua) färbt und vergleicht ihn.
local function Field(obj, key)
    return ns.Plain(ezCore.Peek(obj, key))
end

-- Text der Anzeige: text, sonst value mit suffix; gesperrt oder kein Text → "" (dann zeigt die Leiste Symbol bzw. Namen).
local function Text(obj)
    local text = Field(obj, "text")
    if text == nil then
        local value = Field(obj, "value")
        if type(value) == "string" or type(value) == "number" then
            text = tostring(value)
            local suffix = Field(obj, "suffix")
            if type(suffix) == "string" and suffix ~= "" then text = text .. " " .. suffix end
        end
    end
    if type(text) ~= "string" then text = "" end
    return text
end

local function MakeBlock(name, obj)
    if type(name) ~= "string" or type(obj) ~= "table" then return end
    local id = "ldb:" .. name
    if ns.blocks[id] then return end
    local isLauncher = Field(obj, "type") == "launcher"
    local label = ns.LDBLabel(obj)     -- offener, nicht leerer Text oder nil (Blocks.lua, wie bei den Minikarten-Knöpfen)
    local def = {
        id = id,
        name = label or name,
        broker = true,
        obj = obj,
        noTitle = type(obj.OnTooltipShow) == "function",
        label = isLauncher and (label or name) or label,
        defaults = { enabled = false, bar = "top", zone = "right", order = 900, label = isLauncher },
        ownRightClick = type(obj.OnClick) == "function",
    }

    -- Symbol nur als Text oder Zahl, nie gesperrt (ns.LDBIcon, Blocks.lua) – Refresh prüft es auf „atlas:“ und
    -- „Interface\Icons\“ (P4-ezPanel-01)
    function def:GetText()
        return Text(self.obj), ns.LDBIcon(self.obj)
    end

    -- Ausschnitt (iconCoords) und Farbe (iconR/G/B) des Symbols wie bei den Minikarten-Knöpfen (P4-ezPanel-04;
    -- ns.LDBIconStyle, Blocks.lua); neu gezeichnet wird bei LibDataBroker_AttributeChanged (OnChanged unten)
    function def:IconStyle()
        return ns.LDBIconStyle(self.obj)
    end

    if type(obj.OnTooltipShow) == "function" then
        function def:OnTooltip(tooltip)
            self.obj.OnTooltipShow(tooltip)
        end
    elseif type(obj.OnEnter) == "function" then
        function def:OnEnterCustom(frame)
            self.obj.OnEnter(frame)
        end
        function def:OnLeaveCustom(frame)
            if type(self.obj.OnLeave) == "function" then self.obj.OnLeave(frame) end
        end
    end

    if def.ownRightClick then
        function def:OnClick(button, frame)
            self.obj.OnClick(frame, button)
        end
    end

    ns.RegisterBlock(def)
end

local function OnCreated(_, name, obj)
    MakeBlock(name, obj)
end

local function OnChanged(_, name)
    local def = ns.blocks["ldb:" .. tostring(name)]
    if def then ns.QueueUpdate(def) end
end

local function Library()
    return LibStub and LibStub.GetLibrary and LibStub:GetLibrary("LibDataBroker-1.1", true)
end

-- Hat ein Addon eine LDB-Anzeige dieses Namens gemeldet? Ja, wenn ezPanel ihren Baustein schon führt oder
-- LibDataBroker sie kennt (GetDataObjectByName). Die Titan-Übernahme beim ersten Start läuft im OnReady von Blocks.lua,
-- also bevor das OnReady unten die Bausteine anmeldet – ns.blocks allein hielte dann jede Anzeige für noch nicht
-- gemeldet (Nachbesserung zu P4-ezPanel-05). Ohne LibDataBroker: nein.
function ns.BrokerKnown(name)
    if type(name) ~= "string" then return false end
    if ns.blocks["ldb:" .. name] then return true end
    local lib = ldb or Library()
    if not lib or type(lib.GetDataObjectByName) ~= "function" then return false end
    return type(lib:GetDataObjectByName(name)) == "table"
end

ns.OnReady(function()
    ldb = Library()
    if not ldb then return end
    for name, obj in ldb:DataObjectIterator() do MakeBlock(name, obj) end
    ldb.RegisterCallback(ns, "LibDataBroker_DataObjectCreated", OnCreated)
    ldb.RegisterCallback(ns, "LibDataBroker_AttributeChanged", OnChanged)
end)
