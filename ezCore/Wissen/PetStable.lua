local _, ns = ...
local Core = ezCore

--[[
    Begleiter im Stall des Jägers: Core.PetStable (22.12.2026, Lexikon; Nutzer an den Orchestrator, wörtlich: „tiere mit
    meinen tieren vergleichen wäre cool“). Quelle ist Blizzards C_StableInfo laut Schnittstellen-Doku dieses Builds
    (tools/daten/blizzard/api.lua: GetActivePetList, GetStabledPetList → PetInfo mit name, level, familyName,
    creatureID, displayID, slotID, specialization). Ob Forever die Listen auch fern vom Stallmeister füllt, klärt der
    Prüfschritt „stall“ (Werkzeuge/StallAbfrage.lua); bis dahin gilt: was beim Stallmeister gelesen wurde, bleibt für
    die Sitzung (nur im Arbeitsspeicher). Jeder Wert zuerst über Core.IsSecret.

      PetStable.Read()  → liste | nil, grund ("api": keine Schnittstelle, "empty": keine Antwort)
                          liste = { { name, level, family (ID laut Client), familyName, creature, display, slot,
                          icon, spec, active (true: aktiv, false: im Stall) } … }
      PetStable.List()  → liste, "now" | "session" | nil, grund (Read, sonst das zuletzt Gelesene)
]]

local St = {}
Core.PetStable = St

local function G(name) return rawget(_G, name) end
local known

-- Familien-ID zum Namen, den der Client nennt (CreatureFamily über Core.Tame.FamilyName)
function St.FamilyId(name)
    if Core.IsSecret(name) or type(name) ~= "string" or name == "" then return nil end
    local T = Core.Tame
    for _, f in ipairs(T and T.Families and T.Families() or {}) do
        if T.FamilyName(f) == name then return f end
    end
    return nil
end

local function Pet(info, active)
    if Core.IsSecret(info) or type(info) ~= "table" then return nil end
    local function V(key)
        local v = info[key]
        if Core.IsSecret(v) then return nil end
        return v
    end
    local name = V("name")
    if type(name) ~= "string" or name == "" then return nil end
    local familyName = V("familyName")
    familyName = type(familyName) == "string" and familyName ~= "" and familyName or nil
    return { name = name, level = Core.Num(V("level")), familyName = familyName, family = St.FamilyId(familyName),
        creature = Core.Num(V("creatureID")), display = Core.Num(V("displayID")), slot = Core.Num(V("slotID")),
        icon = V("icon"), spec = type(V("specialization")) == "string" and V("specialization") or nil, active = active }
end

function St.Read()
    local api = G("C_StableInfo")
    if Core.IsSecret(api) or type(api) ~= "table" then return nil, "api" end
    local out, any = {}, false
    for _, part in ipairs({ { "GetActivePetList", true }, { "GetStabledPetList", false } }) do
        local fn = api[part[1]]
        if type(fn) == "function" then
            any = true
            local ok, list = pcall(fn)
            if ok and not Core.IsSecret(list) and type(list) == "table" then
                for _, info in ipairs(list) do
                    local p = Pet(info, part[2])
                    if p then out[#out + 1] = p end
                end
            end
        end
    end
    if not any then return nil, "api" end
    if #out == 0 then return nil, "empty" end
    return out
end

-- Eine Liste nur mit aktiven Begleitern (etwa fern vom Stallmeister) ersetzt das Gelesene nicht, sondern frischt dessen
-- aktive Einträge auf (zweites Review: sonst verschwänden die eingestellten)
local function AtStable()
    local api = G("C_StableInfo")
    local fn = type(api) == "table" and api.IsAtStableMaster
    if type(fn) ~= "function" then return false end
    local ok, yes = pcall(fn)
    return ok and not Core.IsSecret(yes) and yes == true
end
function St.List()
    local list, why = St.Read()
    if list then
        local stabled = false
        for _, p in ipairs(list) do if not p.active then stabled = true end end
        if stabled or not known or AtStable() then
            known = list
        else
            local merged = {}
            for _, p in ipairs(list) do merged[#merged + 1] = p end
            local activeKey = {}
            for _, p in ipairs(list) do activeKey[tostring(p.slot) .. ":" .. p.name] = true activeKey[p.name .. ":" .. tostring(p.family)] = true end
            for _, p in ipairs(known) do
                -- vom Stall in die aktiven gewechselt: nicht doppelt
                if not p.active and not activeKey[tostring(p.slot) .. ":" .. p.name] and not activeKey[p.name .. ":" .. tostring(p.family)] then
                    merged[#merged + 1] = p
                end
            end
            known = merged
        end
        return known, "now"
    end
    if known then return known, "session" end
    return nil, why
end

function St.Forget() known = nil end

-- beim Stallmeister: einmal lesen (dann gilt die Liste für die Sitzung)
ns.On("PET_STABLE_SHOW", function() St.List() end)
ns.On("PET_STABLE_UPDATE", function() St.List() end)
