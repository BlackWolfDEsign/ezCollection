local _, ns = ...
local Core = ezCore

--[[
    Spielprüfungen der Ausrüstungsziele (Entwicklerwerkzeuge, nur mit „/ez debug entwickler an“; Ausgabe nur deutsch wie
    alle Diagnosen):
      /ez debug pruefe ausruestungsziele   Kandidaten je Quelle, Stand, Zeilen, Zeit und Speicher für den gewählten Platz
      /ez debug pruefe nachladen           Ladetest OHNE Drossel über Gegenstände ohne ItemSparse-Zeile: Rate am Anfang
                                           und am Ende, Fehlschläge, Zeitüberschreitungen – die Grundlage, ob ein Knopf
                                           „Alles nachladen“ ohne Drossel kommen darf (Antwort des Spielers vom
                                           15.12.2026: erst nach diesem Prüfschritt)
      /ez debug pruefe zufallswurf         geschätzter Wurf (Client-Tabellen) gegen die echten Werte gesehener
                                           Gegenstände mit Zufallssuffix in Taschen und Ausrüstung
]]

local Check = {}
ns.GoalsCheck = Check

Check.LOAD_TEST = 500       -- so viele Gegenstände lädt „nachladen“ höchstens
Check.LOAD_TIMEOUT = 10

local function Text(v) return v == nil and "–" or tostring(v) end

local function StatsText(stats)
    if type(stats) ~= "table" then return "–" end
    local keys = {}
    for k, v in pairs(stats) do if v ~= 0 then keys[#keys + 1] = k end end
    table.sort(keys)
    local parts = {}
    for _, k in ipairs(keys) do parts[#parts + 1] = k .. "=" .. tostring(stats[k]) end
    return #parts > 0 and table.concat(parts, " ") or "–"
end
Check.StatsText = StatsText

function Check.Goals(out)
    local CD, Goals = Core.ClientData, ns.Goals
    out("Kandidaten-Index (Client-Tabellen)", CD and CD.GearCount and CD.GearCount() or "fehlt")
    out("Gegenstände mit Zufallssuffix laut Client", #(CD and CD.SuffixItems and CD.SuffixItems() or {}))
    out("Ausrüstung ohne ItemSparse (nur Nummern)", #(CD and CD.GearOthers and CD.GearOthers() or {}))
    local Q = Core.Sources and Core.Sources.Questie
    out("Questie-Ausrüstung (Stand)", Q and Q.Gear and Q.Gear() or "fehlt")
    local A = Core.Sources and Core.Sources.AtlasLoot
    out("AtlasLoot-Bossbeute (Stand, Gegenstände)", A and (A.State() .. ", " .. A.Count()) or "fehlt")
    out("Rücksicht gearGoals (übernimmt)", Goals.HeldBack() or "niemand")
    local slot = ns.GoalsPanel and ns.GoalsPanel.Slot() or 5
    local mem0, t0 = collectgarbage("count"), Core.Uptime()
    local r = Goals.Build(slot, { force = true })
    local ms = math.floor((Core.Uptime() - t0) * 1000 + 0.5)
    out(("Platz %d (%s), Stufen %s–%s"):format(slot, ns.GoalsPanel and ns.GoalsPanel.SlotLabel(slot) or "?", Text(r.from),
        Text(r.to)), ("Client %d, Questie %d, AtlasLoot %d, Suffix %d"):format(r.count.client, r.count.questie,
        r.count.atlas, r.count.suffix))
    out("Stand", r.state .. (r.loading and (" " .. r.loading.done .. "/" .. r.loading.total) or ""))
    out("Zeilen", #r.rows)
    local weights = ns.Weights.Active()
    -- geschätzter Wurf einer Zeile: Liste, Werte samt Anlegen-Effekten (Goals.RollText) und gewichtete Summe mit dem
    -- Anteil der Effekte (Goals.RollSum) – daran ist abzulesen, ob ein Effekt wie „+1 % Ausweichen“ im Wert steckt
    local function Roll(row)
        local total, effects = Goals.RollSum(row.roll, weights)
        out(("     Wurf %s"):format(Text(row.roll.list)), ("%s; Summe %s, davon Anlegen-Effekte %s"):format(
            Text(Goals.RollText(row.roll)), Text(math.floor(total * 100 + 0.5) / 100),
            Text(math.floor(effects * 100 + 0.5) / 100)))
    end
    for i = 1, math.min(5, #r.rows) do
        local row = r.rows[i]
        out(("  %d. %s (Stufe %s%s)"):format(i, Text(row.name), row.levelGuessed and "~" or "", Text(row.level)),
            ("Wert %s, Gewinn %s, Stand %s%s"):format(Text(row.score), Text(row.gain), Text(row.verdict),
                row.estimated and ", bester Wurf geschätzt" or ""))
        if type(row.roll) == "table" then Roll(row) end
    end
    -- geschätzte Würfe mit Anlegen-Effekt unterhalb der ersten fünf Zeilen (höchstens fünf), damit sie nicht fehlen
    local shown = 0
    for i = 6, #r.rows do
        local row = r.rows[i]
        if shown < 5 and type(row.roll) == "table" and next(Goals.RollEffects(row.roll)) then
            shown = shown + 1
            out(("  %d. %s (Stufe %s%s)"):format(i, Text(row.name), row.levelGuessed and "~" or "", Text(row.level)),
                ("Wert %s, Gewinn %s, Stand %s, bester Wurf geschätzt"):format(Text(row.score), Text(row.gain),
                    Text(row.verdict)))
            Roll(row)
        end
    end
    out("Zeit (ms)", ms)
    out("Speicher (KB, Zuwachs)", math.floor(collectgarbage("count") - mem0 + 0.5))
end

function Check.Load(out)
    local CD = Core.ClientData
    local others = CD and CD.GearOthers and CD.GearOthers() or {}
    local ids = {}
    for i = 1, math.min(#others, Check.LOAD_TEST) do ids[i] = others[i] end
    if #ids == 0 then out("Gegenstände ohne ItemSparse", "keine") return end
    local mem0 = collectgarbage("count")
    out("Lädt ohne Drossel", #ids .. " Gegenstände, Zeitgrenze " .. Core.Seconds(Check.LOAD_TIMEOUT))
    Core.ItemLoad(ids, { perFrame = #ids, open = #ids, timeout = Check.LOAD_TIMEOUT, owner = "ezGear",
        onDone = function(st)
            out("Fertig nach (s)", ("%.1f"):format(st.elapsed or 0))
            out("schon da / geladen / ohne Erfolg / Zeit über", ("%d / %d / %d / %d"):format(st.cached, st.loaded, st.failed,
                st.timeouts))
            out("Rate gesamt (je s)", ("%.0f"):format(st.rate or 0))
            out("Rate erste / zweite Hälfte (je s)", ("%.0f / %.0f"):format(st.firstRate or 0, st.lastRate or 0))
            out("langsamste Antwort (s)", ("%.2f"):format(st.slowest or 0))
            out("Speicher (KB, Zuwachs)", math.floor(collectgarbage("count") - mem0 + 0.5))
            out("Drossel nötig?", (st.timeouts > 0 or (st.lastRate or 0) < (st.firstRate or 0) / 2) and "ja" or "nein")
        end })
end

-- Werte des Suffix eines gesehenen Links: alle Werte minus die des Grundgegenstands
function Check.SuffixPart(link)
    local all = ns.Stats.Read(link)
    local id = Core.ItemID(link)
    local base = id and ns.Stats.Read("item:" .. id)
    if type(all) ~= "table" or type(base) ~= "table" then return nil end
    local part = {}
    for k, v in pairs(all) do
        local d = v - (base[k] or 0)
        if d ~= 0 then part[k] = d end
    end
    return part
end

-- Der Wurf, dessen Wertarten am besten passen → Wurf | nil
function Check.Match(rolls, part)
    local best, bestHits
    for _, roll in ipairs(rolls or {}) do
        local hits, miss = 0, 0
        for k in pairs(roll.stats) do if part[k] then hits = hits + 1 else miss = miss + 1 end end
        for k in pairs(part) do if not roll.stats[k] then miss = miss + 1 end end
        local score = hits * 10 - miss
        if not bestHits or score > bestHits then best, bestHits = roll, score end
    end
    return best
end

function Check.Rolls(out)
    local CD = Core.ClientData
    local seen, n = {}, 0
    local function Try(link)
        link = ns.Plain(link)
        if type(link) ~= "string" or seen[link] then return end
        seen[link] = true
        local id = Core.ItemID(link)
        if not (id and CD.SuffixLists(id)) then return end
        local info = ns.Goals.Info(id)
        local equipLoc = info and info.equipLoc
        local inv = equipLoc and Core.EquipSlots.InvType(equipLoc)
        local rolls = info and CD.SuffixRolls(id, info.itemLevel, info.quality, inv)
        local part = Check.SuffixPart(link)
        if not part then out(Core.ItemName(link) or ("#" .. id), "Werte laden noch") return end
        n = n + 1
        local roll = Check.Match(rolls, part)
        out(("%s (Itemlevel %s, Qualität %s, Platzart %s)"):format(Core.ItemName(link) or ("#" .. id), Text(info.itemLevel),
            Text(info.quality), Text(inv)), StatsText(part), roll and StatsText(roll.stats) or "kein Wurf geschätzt")
    end
    for _, e in ipairs(Core.EquipSlots.LIST) do Try(ns.Call(GetInventoryItemLink, "player", e.slot)) end
    Core.ForEachBagItem(function(_, _, info) Try(info and info.hyperlink) end, "bags")
    if n == 0 then out("Gegenstände mit Zufallssuffix in Taschen oder Ausrüstung", "keine") end
end

if Core.Debug and Core.Debug.AddCheck then
    Core.Debug.AddCheck("ausruestungsziele", {
        owner = "ezGear",
        title = "Ausrüstungsziele: Kandidaten je Quelle, Stand, Zeilen, Zeit und Speicher für den gewählten Platz",
        run = function(out) Check.Goals(out) end,
    })
    Core.Debug.AddCheck("nachladen", {
        owner = "ezGear",
        title = "Ladetest ohne Drossel: bis zu 500 Gegenstände ohne ItemSparse-Zeile, Raten und Fehlschläge",
        ask = "Lädt bis zu 500 Gegenstände auf einmal – das Spiel kann kurz stocken. Fortfahren?",
        run = function(out) Check.Load(out) end,
    })
    Core.Debug.AddCheck("zufallswurf", {
        owner = "ezGear",
        title = "Zufallssuffix: echte Werte (links) gegen den geschätzten Wurf aus den Client-Tabellen",
        combat = true,
        run = function(out) Check.Rolls(out) end,
    })
end
