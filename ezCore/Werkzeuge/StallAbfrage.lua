local Core = ezCore

--[[
    Prüfschritt „stall“ (22.12.2026, Lexikon „Vergleichen“): Liefert Forever die Begleiter im Stall auch fern vom
    Stallmeister? /ez debug pruefe stall – einmal irgendwo in der Welt, einmal beim Stallmeister mit offenem Stall.
    Meldet: ob C_StableInfo da ist, IsAtStableMaster, GetNumActivePets/GetNumStablePets, was Core.PetStable.Read()
    liest (Zahl, die ersten Einträge mit Name, Stufe, Familie, creatureID, displayID) und die Messung deines gerufenen
    Begleiters (Core.PetStrength.Read). Nur deutsch (Diagnose, Leitlinie 7).
]]

local Debug = Core.Debug
if not (Debug and Debug.AddCheck) then return end

local function Call(api, name)
    local fn = api and api[name]
    if type(fn) ~= "function" then return "fehlt" end
    local ok, v = pcall(fn)
    if not ok then return "Fehler: " .. tostring(v) end
    if Core.IsSecret(v) then return "gesperrt" end
    return tostring(v)
end

Debug.AddCheck("stall", {
    title = "Stall des Jägers: liefert C_StableInfo die Begleiter auch fern vom Stallmeister?",
    combat = true,
    run = function(out)
        local api = rawget(_G, "C_StableInfo")
        out("C_StableInfo", type(api) == "table" and "da" or "fehlt")
        out("IsAtStableMaster", Call(api, "IsAtStableMaster"))
        out("GetNumActivePets", Call(api, "GetNumActivePets"))
        out("GetNumStablePets", Call(api, "GetNumStablePets"))
        local St = Core.PetStable
        local list, why = St and St.Read()
        out("PetStable.Read", list and (#list .. " Begleiter") or ("nichts (" .. tostring(why) .. ")"))
        for i = 1, math.min(5, list and #list or 0) do
            local p = list[i]
            out("  " .. i, ("%s, Stufe %s, %s (Familie %s), creatureID %s, displayID %s, %s"):format(p.name,
                tostring(p.level), tostring(p.familyName), tostring(p.family), tostring(p.creature), tostring(p.display),
                p.active and "aktiv" or "im Stall"))
        end
        local PS = Core.PetStrength
        local m = PS and PS.Read and PS.Read("pet")
        out("Gerufener Begleiter", m and ("Familie %s, Stufe %s, Leben %s, Schaden/s %s, Rüstung %s"):format(
            tostring(m.family), tostring(m.level), tostring(m.hp), m.dps and ("%.1f"):format(m.dps) or "?",
            tostring(m.armor)) or "keiner gerufen bzw. gesperrt")
    end,
})
