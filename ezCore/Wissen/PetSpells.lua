local _, ns = ...
local Core = ezCore

--[[
    Was der Begleiter noch lernen kann, ohne Besuch beim Ausbilder: Core.PetSpells (24.11.2026; Nutzer zum leeren Abschnitt
    „Begleiter“ in „Was kommt wann“, wörtlich: „"was kommt wann" - keine daten, wenn nicht anders möglich ok --> alle
    möglichkeiten von offiziellen daten abgefragt?“).

    Quellen (Leitlinien 11 und 12), alle aus dem Client:
      * Hexenmeister: Grimoires – Gegenstände, die dem Dämon eine Fähigkeit beibringen, mit nötiger Stufe und Händlerpreis
        (Client-Tabellen dieses Builds, Wissen/Client/PetBooks.lua, Schlüssel petBooks). Der Dämonenausbilder verkauft sie
        (kein Lehrerfenster; Core.Npcs, demonVendor), ein Besuch „beim Lehrer“ brächte also nie Daten.
      * Jäger: Lernzauber des Begleiters mit Lernstufe und dem, was sie lehren (Client-Tabelle classSpells, Art 1; id =
        der gelehrte Zauber). Kosten führt der Client nicht;
        ob der Tierausbilder sie lehrt oder das Zähmen, sagt er auch nicht – das sagt erst das Lehrerfenster (dann gelten
        dessen Daten, Core.Spells.Trainer). Welches Tier was lernen kann, sagen die Client-Tabellen über die Linien
        „Pet - <Familie>“ (CreatureFamily.SkillLine_0/_1, SkillLineAbility; ausgeliefert in PetBooks.lua, Feld families –
        15.12.2026, Prüfung aller Module vom 05.12.2026, P3-ezCore-57; vorher stand hier, der Client sage es nicht): Ist
        ein Tier gerufen und seine Familie offen lesbar (UnitCreatureFamily, zuerst über Core.IsSecret), zeigt die Liste
        nur, was diese Familie lernen kann; Zauber, die in keiner Familie stehen (Kobrareflexe 25076), bleiben drin. Ohne
        Tier, mit gesperrtem Wert oder ohne die Tabelle bleibt alles wie vorher.
      * Was er schon kann: Begleiter-Zauberbuch (Core.Spells.PetBook). Es nennt nur den gerufenen Begleiter; je Dämon merkt
        ezCore im Datensatz des Charakters, was er je konnte (petSpells = { [Linie] = { [Zauber] = Rang } }; vereint, nicht
        ersetzt: ein Dämon verlernt nichts, aber ein halb geladenes Zauberbuch nennt zu wenig). Nie gerufen (seit ezCore
        läuft): unbekannt, dann zählt nichts als „jetzt“. Ein versklavter Dämon (UnitIsCharmed) gilt nicht als eigener.

      PetSpells.List(stufe) → { kind = "book" | "trainer", now = { eintrag … }, open = { eintrag … }, later = { eintrag … },
                  unknown = { { line, owner, count } … }, source, family, familyID } | nil (Klasse ohne Begleiter, ohne
                  Daten). eintrag = { id, item, name, rank, level, cost, icon, line, owner, book | tables }: now = Stufe
                  erreicht, der Dämon kann es nicht; open = Stufe erreicht, aber ob er es kann oder lernen kann, weiß ezCore
                  nicht (dieser Dämon war noch nie gerufen, je Dämon gezählt in unknown; beim Jäger alles Erreichte, je
                  Fähigkeit nur der höchste Rang – ob das Tier es schon kann, sagt erst sein Zauberbuch); later = ab einer
                  höheren Stufe. Nach Stufe, Name, Rang. family, familyID: nur beim Jäger, wenn die Liste auf die Familie
                  des gerufenen Tiers beschränkt ist (Name laut Client, Kennung laut CreatureFamily).
      PetSpells.Family(einheit?) → Kennung, Name der Familie des gerufenen Begleiters (UnitCreatureFamily; ohne einheit
                                 deiner, sonst etwa „partypet1“) | nil (kein Tier, gesperrt, unbekannt)
      PetSpells.FamilySpells(kennung) → { [Zauber] = true }, was diese Familie lernen kann | nil (keine Tabelle, Familie
                                 ohne Daten)
      PetSpells.Waiting(stufe) → Anzahl, Kosten, Liste (now), Art ("book" | "trainer" | nil ohne Daten)
      PetSpells.Owner(linie)   → Name des Dämons (Wichtel …) | nil
      PetSpells.Remember()     → das Zauberbuch des gerufenen Dämons merken; → Linie, Zahl neu gemerkter Zauber | nil
]]

local PetSpells = {}
Core.PetSpells = PetSpells

local Num = Core.Num

local L = Core.NewLocale({
    PET_OWNER_188 = "Wichtel", PET_OWNER_189 = "Teufelsjäger", PET_OWNER_204 = "Leerwandler", PET_OWNER_205 = "Sukkubus",
}, {
    PET_OWNER_188 = "Imp", PET_OWNER_189 = "Felhunter", PET_OWNER_204 = "Voidwalker", PET_OWNER_205 = "Succubus",
})

PetSpells.LINES = { 188, 204, 205, 189 }      -- Reihenfolge, in der die Dämonen kommen

function PetSpells.Owner(line)
    line = Num(line)
    local key = line and ("PET_OWNER_" .. line)
    local text = key and L[key]
    return text ~= key and text or nil
end

-- Alle Einträge der Klasse (Namen fragt der Client): Liste, Art | nil
local function Entries()
    local CD, S = Core.ClientData, Core.Spells
    local class = Core.PlayerClass()
    if not (CD and class and S and S.PetKind and S.PetKind(class)) then return nil end
    local out = {}
    local books = CD.Table("petBooks")
    local P = Core.Proficiency
    local classID = P and P.ClassID(class)
    for item, e in pairs(classID and type(books) == "table" and books or {}) do
        local spell = Num(e[1])
        if spell and P.HasBit(Num(e[2]) or 0, classID - 1) then
            out[#out + 1] = { id = spell, item = item, name = Core.SpellName(spell) or Core.ItemNameByID(item) or ("#" .. spell),
                rank = Num(e[4]) or 0, level = Num(e[3]) or 0, line = Num(e[5]), cost = Num(e[6]), book = true,
                owner = PetSpells.Owner(e[5]), icon = S.Icon(spell) }
        end
    end
    if #out > 0 then return out, "book" end
    for _, e in ipairs(CD.ClassSpells(class) or {}) do
        local id = e.teaches or e.id
        local name = e.pet and Core.SpellName(id)
        if name then
            out[#out + 1] = { id = id, name = name, rank = e.rank, level = e.level, icon = S.Icon(id), tables = true }
        end
    end
    if #out > 0 then return out, "trainer" end
    return nil
end

-- Tierfamilien (P3-ezCore-57): Familie des gerufenen Begleiters und was sie lernen kann. unit (optional, Prüfung vom
-- 15.12.2026, P4-ezBuff-01): der Begleiter eines Mitspielers („partypet1“, „raidpet3“) – ezBuff fragt, ob ein
-- Hexenmeister seinen Teufelsjäger dabeihat; ohne Angabe dein Begleiter („pet“).
function PetSpells.Family(unit)
    local fn = rawget(_G, "UnitCreatureFamily")
    if type(fn) ~= "function" then return nil end
    if Core.IsSecret(unit) then return nil end
    local ok, name, id = pcall(fn, type(unit) == "string" and unit or "pet")
    if not ok or Core.IsSecret(name) or Core.IsSecret(id) then return nil end
    id = Num(id)
    if not id then return nil end
    return id, type(name) == "string" and name ~= "" and name or nil
end

local function Families()
    local t = ns.ClientTables and ns.ClientTables.petBooks
    return type(t) == "table" and type(t.families) == "table" and t.families or nil
end

function PetSpells.FamilySpells(id)
    local families = Families()
    local list = families and Num(id) and families[Num(id)]
    if type(list) ~= "table" or #list == 0 then return nil end
    local set = {}
    for _, spell in ipairs(list) do set[spell] = true end
    return set
end

-- Alle Zauber irgendeiner Familie (einmal je Sitzung): was in keiner steht, lernt jedes Tier (bleibt in der Liste)
local anyFamily
local function AnyFamily()
    if anyFamily == nil then
        anyFamily = {}
        for _, list in pairs(Families() or {}) do
            for _, spell in ipairs(type(list) == "table" and list or {}) do anyFamily[spell] = true end
        end
    end
    return anyFamily
end

local function Sort(list)
    table.sort(list, function(a, b)
        if a.level ~= b.level then return a.level < b.level end
        if a.name ~= b.name then return a.name < b.name end
        if a.rank ~= b.rank then return a.rank < b.rank end
        return a.id < b.id
    end)
    return list
end

-- Zauberbuch des gerufenen Begleiters: { [Name] = höchster Rang } und, bei Grimoires, seine Linie. Der Rang kommt aus der
-- Tabelle (Zauber-Kennung), sonst aus dem Zusatztext des Clients, sonst 1: Rang 1 bringt der Dämon mit (kein Grimoire).
local function ReadBook(entries)
    if type(UnitIsCharmed) == "function" then
        local ok, charmed = pcall(UnitIsCharmed, "pet")
        if ok and not Core.IsSecret(charmed) and charmed == true then return nil end      -- versklavt, nicht der eigene
    end
    local book = Core.Spells.PetBook()
    if not book then return nil end
    local rankOf, lineOf = {}, {}
    for _, e in ipairs(entries) do
        rankOf[e.id] = e.rank
        if e.line then lineOf[e.name] = e.line end
    end
    local known, votes = {}, {}
    for _, b in ipairs(book) do
        local rank = math.max(rankOf[b.id] or b.rank or 0, 1)        -- ohne Rang (Phasenverschiebung): zählt wie 1
        if (known[b.name] or -1) < rank then known[b.name] = rank end
        local line = lineOf[b.name]
        if line then votes[line] = (votes[line] or 0) + 1 end
    end
    local line, best = nil, 0
    for _, id in ipairs(PetSpells.LINES) do
        if (votes[id] or 0) > best then line, best = id, votes[id] end
    end
    return known, line
end

function PetSpells.Remember()
    local entries, kind = Entries()
    if kind ~= "book" then return nil end
    local known, line = ReadBook(entries)
    local char = Core.Char()
    if not (known and line and char) then return nil end
    char.petSpells = type(char.petSpells) == "table" and char.petSpells or {}
    -- nur was es als Grimoire gibt, unter der Zauber-Kennung des Rangs (der Name hinge an der Sprache); zu dem, was schon
    -- gemerkt ist (ein halb geladenes Zauberbuch darf nichts vergessen lassen)
    local store = type(char.petSpells[line]) == "table" and char.petSpells[line] or {}
    local added = 0
    for _, e in ipairs(entries) do
        if e.line == line and known[e.name] and known[e.name] >= math.max(e.rank, 1) then
            if store[e.id] == nil then added = added + 1 end
            store[e.id] = e.rank
        end
    end
    char.petSpells[line] = store
    return line, added
end

function PetSpells.List(level)
    local entries, kind = Entries()
    if not entries then return nil end
    level = Num(level) or Core.PlayerLevel() or 1
    local known, line = ReadBook(entries)
    local char = Core.Char()
    local store = type(char) == "table" and type(char.petSpells) == "table" and char.petSpells or {}
    local out = { kind = kind, now = {}, open = {}, later = {}, unknown = {},
        source = Core.ClientData.SourceText(kind == "book" and "petBooks" or "classSpells") }
    -- Jäger mit gerufenem Tier: nur, was seine Familie lernen kann (P3-ezCore-57)
    local allowed, any
    if kind == "trainer" then
        local familyID, familyName = PetSpells.Family()
        allowed = familyID and PetSpells.FamilySpells(familyID)
        if allowed then
            any = AnyFamily()
            out.familyID, out.family = familyID, familyName
        end
    end
    local count, top = {}, {}              -- je Dämon die offenen; je Fähigkeit des Jägers der Platz in open
    for _, e in ipairs(Sort(entries)) do
        local knows
        if kind == "book" then
            local seen = type(store[e.line]) == "table" and store[e.line] or nil
            local live = known and line == e.line
            if live or seen then
                knows = (live and known[e.name] ~= nil and known[e.name] >= math.max(e.rank, 1))
                    or (seen ~= nil and seen[e.id] ~= nil)
            end
        elseif known and known[e.name] and known[e.name] >= math.max(e.rank, 1) then
            knows = true
        end
        local never = allowed ~= nil and any[e.id] == true and not allowed[e.id]   -- dieses Tier lernt es nie
        if knows ~= true and not never then
            if e.level > level then
                out.later[#out.later + 1] = e
            elseif knows == false then
                out.now[#out.now + 1] = e
            elseif e.line then
                out.open[#out.open + 1] = e
                count[e.line] = (count[e.line] or 0) + 1
            elseif not top[e.name] then
                out.open[#out.open + 1] = e
                top[e.name] = #out.open
            elseif out.open[top[e.name]].rank < e.rank then
                out.open[top[e.name]] = e
            end
        end
    end
    Sort(out.open)
    for _, id in ipairs(PetSpells.LINES) do
        if count[id] then out.unknown[#out.unknown + 1] = { line = id, owner = PetSpells.Owner(id), count = count[id] } end
    end
    return out
end

function PetSpells.Waiting(level)
    local res = PetSpells.List(level)
    local cost = 0
    for _, e in ipairs(res and res.now or {}) do cost = cost + (e.cost or 0) end
    return res and #res.now or 0, cost, res and res.now or {}, res and res.kind or nil
end

-- Begleiter gerufen, Fähigkeit gelernt: den Stand dieses Dämons merken
-- Kam etwas dazu, sieht das Item-Wissen seine Grimoires neu an (19.12.2026, Paket petbuch; Core.Learnable.Refresh)
local function RememberNow()
    local _, added = PetSpells.Remember()
    local LN = Core.Learnable
    if (added or 0) > 0 and LN and type(LN.Refresh) == "function" then LN.Refresh() end
end
Core.Listen("SPELLS_KNOWN_CHANGED", function() Core.Try("ezCore", "PetSpells.Remember", RememberNow) end, "ezCore.PetSpells")

-- Spielprüfung „/ez debug pruefe tierfamilie“ (P3-ezCore-57; Entwicklerwerkzeug, Ausgabe deutsch): Familie des gerufenen
-- Tiers laut Client (UnitCreatureFamily), ob die Client-Tabellen sie kennen und wie viele Fähigkeiten „Was kommt wann“
-- damit noch zeigt. Nur lesen, auch im Kampf. Angemeldet beim Anmelden (Werkzeuge/Diagnose.lua lädt nach dieser Datei).
ns.On("PLAYER_LOGIN", function()
    local debug = Core.Debug
    if not (debug and debug.AddCheck) then return end
    debug.AddCheck("tierfamilie", {
        owner = Core.name, combat = true,
        title = "Begleiter des Jägers: Tierfamilie und was sie lernen kann",
        run = function(out)
            local id, name = PetSpells.Family()
            out("Tierfamilie (UnitCreatureFamily)", id and (tostring(name or "?") .. " (" .. id .. ")") or "kein Tier gerufen oder gesperrt")
            local families = Families()
            local count = 0
            for _ in pairs(families or {}) do count = count + 1 end
            out("Familien in den Client-Tabellen", count)
            local set = id and PetSpells.FamilySpells(id)
            local n = 0
            for _ in pairs(set or {}) do n = n + 1 end
            out("Fähigkeiten dieser Familie", id and (set and n or "Familie unbekannt – Liste ungefiltert") or "–")
            local res = PetSpells.List()
            if not res then return out("Was kommt wann", "keine Liste (keine Begleiter-Klasse)") end
            out("Art der Liste", tostring(res.kind))
            out("gefiltert nach Familie", res.family and tostring(res.family) or (res.familyID and tostring(res.familyID)) or "nein")
            out("jetzt / offen / später", ("%d / %d / %d"):format(#res.now, #res.open, #res.later))
        end,
    })
end)
