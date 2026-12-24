local _, ns = ...
local L = ns.L

-- Einstellungen unter Esc » Optionen » AddOns » ezCollection » ezLexicon (Seite von ezCore).
-- Aufbau wie jede Seite (Leitlinie 7): „Allgemein“ (setzt ezCore) » Themen » „Erweitert“.
local page

local function Register()
    if page then return end
    page = ezCore.NewSettingsPage(ns)
    if not page then return end
    page:Button(L.OPT_OPEN, L.OPT_OPEN_BUTTON, function() ns.Open() end, L.OPT_OPEN_TIP)

    page:Header(L.OPT_HEADER_TAME)
    page:Checkbox("tame")
    page:Checkbox("tameScan", nil, { parent = "tame" })

    page:Header(L.OPT_HEADER_COLLECTIONS)
    page:Checkbox("collections")

    page:Advanced()
    page:StatusButton(L.OPT_STATUS_TIP)
    page:ResetButton()
    page:Register()
end

ns.OnReady(function() ns.Try("Settings", Register) end)

function ns.OpenSettings()
    return page ~= nil and page:Open()
end
