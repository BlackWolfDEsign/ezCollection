local _, ns = ...
local Core = ezCore

--[[
    Berufe und Berufs-Abklingzeiten aller Twinks als eine Quelle (vorher ezPanel `c.profs` und
    Item-Wissen `charProfs` getrennt erfasst; Abklingzeiten gewünscht von ezPanel und ezCraft).

      Professions.Read()          → { { slot, name, icon, rank, max, line, mod, primary } … }  (jetzt, dieser Charakter):
                                    GetProfessions (Professions.ReadSlots), danach die Klassen-Berufe Gifte (Schurke)
                                    und Comprehension (Magier) aus der Fertigkeitenliste (Professions.ReadClass, ohne
                                    slot, mit key, src = "skill", classProf = true, primary = false; P4-ezCore-07).
                                    Professions.Save merkt beide für die Twinks.
      Professions.BarSpells()     → { { id, name, line, slot } … } aktive Zauber der Berufe aus dem Zauberbuch (wie
                                    Blizzards Berufebuch: spellOffset und numSpells aus GetProfessionInfo); für das
                                    Leisten-Layout (ezBars, Leiste 5)
      Professions.HasLine(linie)  → hat dieser Charakter den Beruf der Fertigkeitslinie (164 Schmiedekunst …)? true |
                                    false | nil (keine Auskunft); live, sonst die gemerkten Berufe
      Professions.Of(charKey)     → gemerkte Liste eines Twinks (ezCoreDB.chars[key].profs, gleiche Felder samt mod
                                    und slot; mod ist der Stand vom letzten Einloggen – ein Bonus durch einen Gegenstand
                                    kann inzwischen weg sein; ältere Einträge haben noch kein mod, also mit (p.mod or 0)
                                    rechnen). Einträge aus der Fertigkeitenliste tragen dazu key und src = "skill" –
                                    Entwurf 1.6, sie ersetzen knowledge.charProfs; ohne icon, max, line, mod und slot)
      Professions.Cooldowns(charKey, withReady, merged)  → { { id, name, readyAt, left, group } … } laufende
                                    Abklingzeiten, früheste zuerst
      Professions.AllCooldowns(withReady, merged)  → { { char, id, name, readyAt, left, ready, group } … } über alle
                                    Twinks; withReady = true liefert auch fertige (ready = true, left = 0) – A61 (Welle
                                    23b): eine fertige Abklingzeit bleibt stehen, bis sie wieder läuft (auch beim gespielten
                                    Charakter; vorher strich das nächste Einlesen sie). „Fertig“ heißt: ein Eintrag liegt
                                    vor; „nie benutzt“: kein Eintrag (Wunsch von ezCraft: „Transmutation bei Mira bereit“)
                                    group = Gruppe laut Spells.PROF_COOLDOWNS bzw. PROF_COOLDOWN_ITEMS („transmute“ – die
                                    Transmutationen teilen sich eine Abklingzeit) oder nil. merged = true (A61): je Twink
                                    und Gruppe ein Eintrag mit ids = { … } und count (die früheste Bereitschaft zählt)
      Professions.ScanCooldowns() → liest bekannte Abklingzeit-Zauber und -Gegenstände (außerhalb des Kampfes)
      Nachrichten: PROFESSIONS_CHANGED, PROF_COOLDOWNS_CHANGED

    Abklingzeiten kommen aus zwei Quellen: bekannte Zauber und Gegenstände (Spells.PROF_COOLDOWNS,
    Spells.PROF_COOLDOWN_ITEMS: Transmutationen, Mondstoff, Salzstreuer …) und jedes offene Berufefenster
    (C_TradeSkillUI.GetRecipeCooldown – so kommen neue Forever-Rezepte von selbst dazu).
    Gespeichert je Twink in ezCoreDB.chars[key].profCD = { [id] = { n = Name, r = bereit um (time()) } }.
]]

Core.Professions = Core.Professions or {}
local Professions = Core.Professions
-- Merkmale ohne eigenen Funktionsnamen für Core.Has (Welle 23b): fertige Abklingzeiten bleiben stehen, Zusammenfassen
-- je Gruppe ("Professions.FEATURES.keepReady", "Professions.FEATURES.merged")
Professions.FEATURES = { keepReady = true, merged = true }

--[[
    Fertigkeitenliste (EC-85, V-185; vorher je eine Fassung in Knowledge.lua und in ezPanels Blocks/Stats.lua):
      Core.SkillLines(limit) → lines, complete  oder nil, wenn der Client keine Fertigkeitenliste anbietet
        lines    = { { id, name, header, collapsed, rank, mod, max } … } in Blizzards Reihenfolge (höchstens limit,
                   ohne Angabe 500); gesperrte Werte gelten als unbekannt (nil), header/collapsed sind true/false.
        complete = false, wenn die Liste Lücken haben kann: eine eingeklappte Überschrift versteckt die Zeilen
                   darunter vor der Index-Abfrage (docs/datenkatalog-client.md, Abschnitt 7.1), eine Zeile war
                   gesperrt oder warf, oder die Liste war länger als limit.
      Zuerst C_SkillInfo (Blizzards Forever-Fertigkeitenfenster liest nur darüber; GetNumSkillLines fehlt auf
      Forever 1.60.1, Probe 14.11.2026), sonst die alten Globalen GetNumSkillLines/GetSkillLineInfo.
]]
function Core.SkillLines(limit)
    limit = Core.Num(limit) or 500
    local api = rawget(_G, "C_SkillInfo")
    local viaC = type(api) == "table" and type(api.GetNumSkillLines) == "function"
        and type(api.GetSkillLineInfo) == "function"
    local countFn, lineFn
    if viaC then
        countFn, lineFn = api.GetNumSkillLines, api.GetSkillLineInfo
    else
        countFn, lineFn = rawget(_G, "GetNumSkillLines"), rawget(_G, "GetSkillLineInfo")
    end
    if type(countFn) ~= "function" or type(lineFn) ~= "function" then return nil end
    local okN, n = pcall(countFn)
    n = okN and Core.Num(n) or 0
    local lines, complete = {}, okN and n <= limit
    for i = 1, math.min(n, limit) do
        local line
        if viaC then
            local ok, info = pcall(lineFn, i)
            if ok and type(info) == "table" and not Core.IsSecret(info) then
                local header = Core.Bool(info.isHeader, false)
                line = { id = Core.Num(info.skillID), name = Core.Plain(info.name), header = header,
                    collapsed = header and Core.Bool(info.isCollapsed, false) or false, rank = Core.Num(info.rank),
                    mod = Core.Num(info.modifier), max = Core.Num(info.maxRank) }
            end
        else
            local ok, name, isHeader, isExpanded, rank, _, mod, max = pcall(lineFn, i)
            if ok then
                local header = Core.Bool(isHeader, false)
                line = { name = Core.Plain(name), header = header,
                    collapsed = header and Core.Bool(isExpanded, true) == false or false, rank = Core.Num(rank),
                    mod = Core.Num(mod), max = Core.Num(max) }
            end
        end
        if line then
            lines[#lines + 1] = line
            if line.collapsed then complete = false end
        else
            complete = false
        end
    end
    return lines, complete
end

local Now = Core.Now

-- Nur Blizzards GetProfessions (Plätze 1–6), ohne Klassen-Berufe: für die Stellen, an denen „GetProfessions liefert
-- nichts“ den Rückfall auf die gemerkten Berufe auslöst (Professions.Save, HasLine, Knowledge). → Liste wie Read,
-- dazu spells und offset (numSpells, spellOffset aus GetProfessionInfo – nur live, Save merkt sie nicht; Professions.BarSpells)
function Professions.ReadSlots()
    local list = {}
    if not (GetProfessions and GetProfessionInfo) then return list end
    local okAll, a, b, c, d, e, f = pcall(GetProfessions)
    if not okAll then return list end
    local slots = { a, b, c, d, e, f }
    for slot = 1, 6 do
        local index = Core.Num(slots[slot])
        if index then
            local ok, name, icon, rank, maxRank, numSpells, offset, skillLine, modifier = pcall(GetProfessionInfo, index)
            name, rank = ok and Core.Plain(name), ok and Core.Num(rank)
            if name and rank then
                list[#list + 1] = { slot = slot, name = name, icon = Core.Plain(icon), rank = rank,
                    max = Core.Num(maxRank) or rank, line = Core.Num(skillLine), mod = Core.Num(modifier) or 0,
                    primary = slot <= 2, spells = Core.Num(numSpells) or 0, offset = Core.Num(offset) }
            end
        end
    end
    return list
end

-- Zauber der Berufe für die Aktionsleisten (19.12.2026; Entscheidung des Nutzers vom 19.12.2026 zu den Berufen im
-- Leisten-Layout, wörtlich: „Leiste 5, Rest 6–8“). Quelle wie Blizzards Forever-Berufebuch
-- (Blizzard_ProfessionsBook/Camelot/Blizzard_ProfessionsBook.lua:55; Knöpfe ab Zeile 85): GetProfessionInfo liefert
-- numSpells und spellOffset, die Zauber des Berufs liegen im Zauberbuch auf den Plätzen spellOffset + 1 … + numSpells
-- (Bank Player). Nur aktive Zauber (Art Spell, nicht passiv – wie Blizzards Knopf, der passive Einträge nicht wirkt);
-- jede Kennung einmal. Reihenfolge: Plätze von GetProfessions (Hauptberufe, dann Nebenberufe), darin die des Buchs.
-- Je Beruf höchstens MAX_BAR_SPELLS Zauber (Blizzards Buch hat zwei Knöpfe je Beruf und meldet mehr als Fehler).
-- → { { id, name, line, slot } … } (leer, wenn der Client keine Berufe liefert – auf Forever liefert GetProfessions
-- teils nichts; dann gibt es keine Quelle für die Zauber, gemerkte Berufe führen keine)
Professions.MAX_BAR_SPELLS = 10
function Professions.BarSpells()
    local out, seen = {}, {}
    local book = rawget(_G, "C_SpellBook")
    if type(book) ~= "table" or type(book.GetSpellBookItemInfo) ~= "function" then return out end
    local enum = rawget(_G, "Enum")
    local bank = type(enum) == "table" and type(enum.SpellBookSpellBank) == "table" and enum.SpellBookSpellBank.Player or 0
    local spellType = type(enum) == "table" and type(enum.SpellBookItemType) == "table" and enum.SpellBookItemType.Spell or 1
    for _, p in ipairs(Professions.ReadSlots()) do
        for i = 1, p.offset and math.min(p.spells, Professions.MAX_BAR_SPELLS) or 0 do
            local okInfo, info = pcall(book.GetSpellBookItemInfo, p.offset + i, bank)
            if okInfo and type(info) == "table" and not Core.IsSecret(info) then
                -- jedes Feld einzeln geprüft: ein geheimes Feld gilt als unbekannt, der Eintrag fällt weg (Leitlinie 6)
                local id, name = Core.Num(info.spellID), Core.Plain(info.name)
                if id and name and Core.Num(info.itemType) == spellType and not Core.IsSecret(info.isPassive) and info.isPassive ~= true
                    and not seen[id] then
                    seen[id] = true
                    out[#out + 1] = { id = id, name = name, line = p.line, slot = p.slot }
                end
            end
        end
    end
    return out
end

-- Klassen-Berufe des gespielten Charakters (Prüfung vom 15.12.2026, P4-ezCore-07; Entscheidung „Alle nach Empfehlung“:
-- Nebenberufe mit Rang aus der Fertigkeitenliste): Gifte (Schurke, Linie 40) und Comprehension (Magier, Linie 3012)
-- liefert GetProfessions nicht. Welche es gibt, sagt KnowledgeData.PROFESSIONS (Feld class, Core.Knowledge.ClassProfessions);
-- den Rang liest Core.SkillLines (C_SkillInfo: skillID, sonst der Name). Gesperrte Werte gelten als unbekannt.
-- → { { key, name, icon, rank, max, line, mod, primary = false, src = "skill", classProf = true } … }, complete (false,
-- wenn die Fertigkeitenliste Lücken haben kann – dann fehlt ein Beruf vielleicht nur dort)
function Professions.ReadClass(class)
    local out = {}
    local K = Core.Knowledge
    if not (K and K.ClassProfessions) then return out, true end
    class = class or (Core.PlayerClass and Core.PlayerClass())
    if not class then return out, false end
    local defs = K.ClassProfessions(class)
    if type(defs) ~= "table" or #defs == 0 then return out, true end
    local lines, complete = Core.SkillLines(500)
    if type(lines) ~= "table" then return out, false end
    for _, def in ipairs(defs) do
        for _, l in ipairs(lines) do
            local hit = not l.header and l.rank ~= nil and (l.id == def.skillLine
                or (l.id == nil and l.name ~= nil and K.ProfessionOfName and K.ProfessionOfName(l.name) == def.key))
            if hit then
                -- der Name des Clients gilt auch für Tooltips („Benötigt … (175)“)
                if l.name and K.NoteProfessionName then K.NoteProfessionName(def.key, l.name) end
                out[#out + 1] = { key = def.key, name = l.name or (K.ProfessionName and K.ProfessionName(def.key)) or def.key,
                    icon = def.icon, rank = l.rank, max = l.max or l.rank, line = def.skillLine, mod = l.mod or 0,
                    primary = false, src = "skill", classProf = true }
                break
            end
        end
    end
    return out, complete == true
end

-- Berufe des gespielten Charakters: GetProfessions (Plätze), danach die Klassen-Berufe (Professions.ReadClass).
function Professions.Read()
    local list = Professions.ReadSlots()
    local ok, extra = pcall(Professions.ReadClass)
    for _, p in ipairs(ok and type(extra) == "table" and extra or {}) do list[#list + 1] = p end
    return list
end

function Professions.Of(charKey)
    local c = charKey and Core.Char(charKey)
    return c and c.profs or nil
end

-- Hat dieser Charakter den Beruf der Fertigkeitslinie line (Hauptlinie wie GetProfessionInfo: Schmiedekunst 164 …)?
-- Zuerst live (Professions.Read), sonst die gemerkten Berufe samt Rückfall aus der Fertigkeitenliste
-- (Core.Knowledge.CharProfs – auf Forever liefert GetProfessions teils nichts) wie Gathering.OwnRank.
-- → true | false | nil (keine Auskunft: weder Blizzards Antwort noch gemerkte Berufe). Für ezBags Schutz der Werkzeuge
-- der Berufsrezepte (Spells.KeepsReagent, 15.12.2026).
-- Sind Blizzards Antwort und die gemerkten Berufe beide leer, gilt das als keine Auskunft (nil), nicht als „kein Beruf“:
-- SaveProfessions schreibt eine leere Antwort von GetProfessions über einen gemerkten Stand, wenn der nicht nur aus der
-- Fertigkeitenliste stammt (Review vom 15.12.2026). Im Zweifel geschützt – ein Charakter ganz ohne Beruf behält seine
-- Werkzeuge also ebenfalls.
function Professions.HasLine(line)
    line = Core.Num(line)
    if not line then return nil end
    -- Klassen-Berufe (P4-ezCore-07) zählen mit, entscheiden aber nicht, ob GetProfessions geantwortet hat
    local okC, classList = pcall(Professions.ReadClass)
    for _, prof in ipairs(okC and type(classList) == "table" and classList or {}) do
        if prof.line == line then return true end
    end
    local ok, list = pcall(Professions.ReadSlots)
    list = ok and type(list) == "table" and list or {}
    for _, prof in ipairs(list) do
        if prof.line == line then return true end
    end
    if #list > 0 then return false end
    local K = Core.Knowledge
    local map = K and K.CharProfs and Core.charKey and K.CharProfs(Core.charKey)
    if type(map) ~= "table" or next(map) == nil then return nil end
    for key in pairs(map) do
        if K.ProfessionLine and K.ProfessionLine(key) == line then return true end
    end
    return false
end

-- Klassen-Berufe für die gemerkte Liste (P4-ezCore-07): live aus der Fertigkeitenliste; kann die Liste Lücken haben,
-- bleiben gemerkte Einträge stehen, die live fehlen. → Liste
local function ClassEntries(stored)
    local okC, live, complete = pcall(Professions.ReadClass)
    live = okC and type(live) == "table" and live or {}
    local out, have = {}, {}
    for _, p in ipairs(live) do
        out[#out + 1] = { key = p.key, name = p.name, icon = p.icon, rank = p.rank, max = p.max, line = p.line, mod = p.mod,
            primary = false, src = "skill", classProf = true }
        have[p.key] = true
    end
    if not (okC and complete) then
        for _, p in ipairs(type(stored) == "table" and stored or {}) do
            if type(p) == "table" and p.classProf and p.key and not have[p.key] then out[#out + 1] = p end
        end
    end
    return out
end

local function SameList(a, b)
    if type(a) ~= "table" or type(b) ~= "table" or #a ~= #b then return false end
    for i = 1, #a do
        local x, y = a[i], b[i]
        if type(x) ~= "table" or type(y) ~= "table" or x.key ~= y.key or x.rank ~= y.rank or x.name ~= y.name
            or x.max ~= y.max or x.mod ~= y.mod then return false end
    end
    return true
end

local function SaveProfessions()
    local me = Core.me
    if not me then return end
    local list = Professions.ReadSlots()
    if #list == 0 and not GetProfessions then return end
    local classes = ClassEntries(me.profs)
    -- Entwurf 1.6: Berufe aus der Fertigkeitenliste (src = "skill", Knowledge.lua) nicht mit einer leeren Antwort
    -- von GetProfessions überschreiben – auf Forever liefert es teils nichts. Die Klassen-Berufe darin zieht nach.
    if #list == 0 and type(me.profs) == "table" and #me.profs > 0 then
        local onlySkill = true
        for _, p in ipairs(me.profs) do if type(p) ~= "table" or p.src ~= "skill" then onlySkill = false end end
        if onlySkill then
            local kept, old = {}, {}
            for _, p in ipairs(me.profs) do
                if p.classProf then old[#old + 1] = p else kept[#kept + 1] = p end
            end
            if SameList(old, classes) then return end
            for _, p in ipairs(classes) do kept[#kept + 1] = p end
            me.profs = kept
            Core.Fire("PROFESSIONS_CHANGED", kept)
            return
        end
    end
    -- dieselben Felder wie Read() (Prüfung aller Module vom 05.12.2026, P3-ezCore-35: vorher fehlten mod und slot bei
    -- den Twinks); mod ist der Stand vom letzten Einloggen (ein Bonus durch einen Gegenstand kann inzwischen weg sein)
    local out = {}
    for _, p in ipairs(list) do
        out[#out + 1] = { slot = p.slot, name = p.name, icon = p.icon, rank = p.rank, max = p.max, line = p.line,
            mod = p.mod, primary = p.primary }
    end
    -- danach die Klassen-Berufe (Gifte, Comprehension; P4-ezCore-07) – auch für die Twink-Übersicht
    for _, p in ipairs(classes) do out[#out + 1] = p end
    me.profs = out
    Core.Fire("PROFESSIONS_CHANGED", out)
end
Professions.Save = SaveProfessions

---------------------------------------------------------------------------
-- Abklingzeiten
---------------------------------------------------------------------------

local function Store(create)
    local me = Core.me
    if not me then return nil end
    if not me.profCD and create then me.profCD = {} end
    return me.profCD
end

-- Gruppe einer Abklingzeit (A61): Zauber laut Spells.PROF_COOLDOWNS, Gegenstände („i15846“) laut PROF_COOLDOWN_ITEMS
function Professions.CooldownGroup(id)
    local Sp = Core.Spells
    if not Sp then return nil end
    local group
    if type(id) == "number" then
        group = type(Sp.PROF_COOLDOWNS) == "table" and Sp.PROF_COOLDOWNS[id]
    elseif type(id) == "string" then
        local itemID = tonumber(id:match("^i(%d+)$"))
        group = itemID and type(Sp.PROF_COOLDOWN_ITEMS) == "table" and Sp.PROF_COOLDOWN_ITEMS[itemID]
    end
    return type(group) == "string" and group or nil
end

-- withReady: auch fertige Einträge (sie bleiben stehen, bis die Abklingzeit wieder läuft) mit ready = true.
local function List(cd, now, withReady)
    local out = {}
    for id, e in pairs(cd or {}) do
        local r = type(e) == "table" and Core.Num(e.r)
        if r and r > now then
            out[#out + 1] = { id = id, name = e.n, readyAt = r, left = r - now, group = Professions.CooldownGroup(id) }
        elseif r and withReady then
            out[#out + 1] = { id = id, name = e.n, readyAt = r, left = 0, ready = true, group = Professions.CooldownGroup(id) }
        end
    end
    table.sort(out, function(x, y) return x.readyAt < y.readyAt end)
    return out
end

-- A61: je Twink und Gruppe ein Eintrag (Liste nach readyAt sortiert: der erste ist der früheste)
local function Merge(list)
    local out, byKey = {}, {}
    for _, e in ipairs(list) do
        local key = e.group and (tostring(e.char or "") .. "\031" .. e.group)
        local have = key and byKey[key]
        if have then
            have.ids[#have.ids + 1] = e.id
            have.count = have.count + 1
        else
            e.ids, e.count = { e.id }, 1
            if key then byKey[key] = e end
            out[#out + 1] = e
        end
    end
    return out
end

function Professions.Cooldowns(charKey, withReady, merged)
    local c = Core.Char(charKey or Core.charKey)
    local list = List(c and c.profCD, Now(), withReady)
    if merged then return Merge(list) end
    return list
end

function Professions.AllCooldowns(withReady, merged)
    local out, now = {}, Now()
    for key, c in pairs(Core.Chars()) do
        for _, e in ipairs(List(c.profCD, now, withReady)) do
            e.char = key
            out[#out + 1] = e
        end
    end
    table.sort(out, function(x, y) return x.readyAt < y.readyAt end)
    if merged then return Merge(out) end
    return out
end

-- Rest einer Abklingzeit (start, duration in GetTime-Sekunden) als Uhrzeit; nil = keine (oder nur GCD).
local function ReadyAt(start, duration)
    start, duration = Core.Num(start), Core.Num(duration)
    if not (start and duration and start > 0 and duration > 2) then return nil end
    local left = start + duration - (GetTime and GetTime() or 0)
    if left <= 0 then return nil end
    return Now() + math.floor(left + 0.5)
end

-- Ohne laufende Abklingzeit (readyAt = nil) bleibt ein vorhandener Eintrag als „fertig“ stehen (A61, Welle 23b): ein
-- Rest in der Zukunft wird auf jetzt gesetzt (Blizzard meldet sie nicht mehr), ein abgelaufener bleibt, wie er ist.
local function Set(store, id, name, readyAt)
    local old = store[id]
    if readyAt then
        if not (old and old.r == readyAt) then
            store[id] = { n = name or (old and old.n), r = readyAt }
            return true
        end
    elseif type(old) == "table" then
        local now = Now()
        if (Core.Num(old.r) or 0) > now then
            old.r = now
            return true
        end
    elseif old ~= nil then
        store[id] = nil   -- kaputter Eintrag
        return true
    end
    return false
end

local function KnowsSpell(id)
    if Core.KnowsSpell(id) then return true end
    return Core.Spells and Core.Spells.IsKnown and Core.Spells.IsKnown(id) or false
end

local function SpellCooldown(id)
    if C_Spell and C_Spell.GetSpellCooldown then
        local ok, info = pcall(C_Spell.GetSpellCooldown, id)
        if ok and type(info) == "table" then return info.startTime, info.duration end
        return nil
    end
    if GetSpellCooldown then
        local ok, start, duration = pcall(GetSpellCooldown, id)
        if ok then return start, duration end
    end
    return nil
end

local function ItemCooldown(itemID)
    local fn = (C_Container and C_Container.GetItemCooldown) or GetItemCooldown
    if not fn then return nil end
    local ok, start, duration = pcall(fn, itemID)
    if ok then return start, duration end
    return nil
end

local function HasItem(itemID)
    return Core.ItemCount(itemID) > 0   -- C_Item.GetItemCount, sonst das alte Global (V-037)
end


function Professions.ScanCooldowns()
    if Core.InCombat() then return false end
    local store = Store(true)
    if not store then return false end
    local Sp = Core.Spells
    local changed = false
    for id in pairs(Sp and Sp.PROF_COOLDOWNS or {}) do
        if KnowsSpell(id) then
            local name = Sp.Name and Sp.Name(id) or nil
            changed = Set(store, id, name, ReadyAt(SpellCooldown(id))) or changed
        end
    end
    for itemID in pairs(Sp and Sp.PROF_COOLDOWN_ITEMS or {}) do
        if HasItem(itemID) then
            local name = Core.ItemNameByID(itemID)
            changed = Set(store, "i" .. itemID, name, ReadyAt(ItemCooldown(itemID))) or changed
        end
    end
    if changed then Core.Fire("PROF_COOLDOWNS_CHANGED") end
    return changed
end

-- Zeigt das offene Berufefenster einen fremden Beruf (Link im Chat, Gildenmitglied, NPC-Werkbank)?
function Professions.IsForeignTradeSkill()
    local api = C_TradeSkillUI
    if not api then return false end
    for _, name in ipairs({ "IsTradeSkillLinked", "IsTradeSkillGuild", "IsTradeSkillGuildMember", "IsNPCCrafting" }) do
        if type(api[name]) == "function" then
            local ok, value = pcall(api[name])
            if ok and Core.Bool(value, false) then return true end
        end
    end
    return false
end

-- Offenes Berufefenster: jede Abklingzeit eines Rezepts (Forever-Rezepte inbegriffen).
-- Nur das eigene Fenster zählt: Ein verlinktes oder Gilden-Berufefenster nennt die Abklingzeiten nicht (oder die
-- des anderen) und würde die eigenen sonst löschen (V-026).
function Professions.ScanTradeSkill()
    local api = C_TradeSkillUI
    if not (api and api.GetAllRecipeIDs and api.GetRecipeCooldown) then return false end
    if Professions.IsForeignTradeSkill() then return false end
    local store = Store(true)
    if not store then return false end
    local ok, ids = pcall(api.GetAllRecipeIDs)
    if not (ok and type(ids) == "table") then return false end
    local changed = false
    for _, id in ipairs(ids) do
        local okCd, cooldown = pcall(api.GetRecipeCooldown, id)
        cooldown = okCd and Core.Num(cooldown)
        if cooldown and cooldown > 0 then
            local info = api.GetRecipeInfo and select(2, pcall(api.GetRecipeInfo, id))
            local name = type(info) == "table" and Core.Plain(info.name) or nil
            changed = Set(store, id, name, Now() + math.floor(cooldown + 0.5)) or changed
        elseif store[id] then
            changed = Set(store, id, nil, nil) or changed   -- bleibt als „fertig“ stehen (A61)
        end
    end
    if changed then Core.Fire("PROF_COOLDOWNS_CHANGED") end
    return changed
end

local SaveLater = Core.Throttle(SaveProfessions, 0.3, Core.name)
local ScanLater = Core.Throttle(function() Professions.ScanCooldowns() end, 1, Core.name)
local TradeLater = Core.Throttle(function() Professions.ScanTradeSkill() end, 1, Core.name)

Core.Listen("CHARS_READY", function()
    SaveLater()
    C_Timer.After(3, ScanLater)
end)
ns.On("SKILL_LINES_CHANGED", SaveLater)
ns.On("CHAT_MSG_SKILL", SaveLater)
ns.On("TRADE_SKILL_LIST_UPDATE", TradeLater)
ns.On("TRADE_SKILL_SHOW", TradeLater)
ns.On("SPELL_UPDATE_COOLDOWN", ScanLater)
ns.On("BAG_UPDATE_COOLDOWN", ScanLater)
ns.On("PLAYER_REGEN_ENABLED", ScanLater)
