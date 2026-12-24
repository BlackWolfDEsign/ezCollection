local _, ns = ...
local Core = ezCore

--[[
    Stärke der Jäger-Begleiter je Familie, selbst gemessen: Core.PetStrength (21.12.2026; Spielbefund des Nutzers nach
    #1090, wörtlich: „mir gings eher darum zu wissen ob ein tier stärker ist bzw (schwacher / stärker (wie die pfeile
    grün-orange))“, Wortlaut im ROADMAP-Index).

    Familienwerte (Nachtrag 21.12.2026; Nutzer: „familienübergreifend gibt es keine bewertung?“ und „Nachschlagewert mit
    Quelle (Empfohlen)“): Die Modifikatoren je Familie stehen doch im Client – nicht in CreatureFamily, sondern im passiven
    Zauber „Tamed Pet Passive (DND)“ der Begleiter-Linie jeder Familie (SpellEffect-Auren 79 Schaden, 142 Rüstung,
    133 Leben, in Prozent; etwa Eber 7000: −10, +9, +4). tools/wago.lua liest sie aus den Client-Tabellen dieses Builds
    (begleiter.lua mods), ausgeliefert in Wissen/Client/PetBooks.lua, Feld mods (PS.Mods). Sie sind der letzte Rückfall:
    eigene Messungen, Beiträge und fremde Begleiter gehen vor; Ausrüstung, Treue und Talente kennen sie nicht.
    Erfunden oder aus fremden Addons bzw. Seiten übernommen wird nichts (Leitlinien 10 bis 12). Belegbar ist außerdem:
      * die Stufe – ExpectedStat des Clients nennt Leben, Schaden je Sekunde und Rüstung eines Gegners je Stufe
        (Core.ClientData.Expected: creatureHealth, creatureDps, creatureArmor); bei gleicher Familie entscheidet sie;
      * was du selbst misst (Leitlinie 11, „bei dir gemessen“): dein gerufener Begleiter – größtes Leben
        (UnitHealthMax), Schaden je Sekunde (UnitDamage, UnitAttackSpeed) und Rüstung (UnitArmor) – und das größte Leben
        der Begleiter anderer Jäger (UnitHealthMax ist bei spielergesteuerten Einheiten offen lesbar; datenkatalog-client).
    Jede Messung wird durch den Erwartungswert ihrer Stufe geteilt; das ergibt einen Faktor je Familie (×1000 gespeichert),
    gemittelt über alle Messungen. Eigene und fremde Messungen stehen getrennt (Review vom 21.12.2026): Ausrüstung und
    Talente anderer Jäger stecken in deren Werten, verglichen wird darum nur Gleiches mit Gleichem.
    Vergleich (PetStrength.Compare): gleiche Familie wie dein Begleiter → nur die Stufe (Erwartungswert der Stufe des
    Tiers durch den deines Begleiters, je Leben, Schaden, Rüstung). Andere Familie → je Wert das Verhältnis der Faktoren
    beider Familien aus derselben Quelle (zuerst eigene Messungen beider Familien: Leben, Schaden, Rüstung; sonst die
    fremden Begleiter beider Familien: Leben, je mindestens PS.FOREIGN_MIN Messungen; zuletzt die Familienwerte des
    Clients, PS.Mods), mal das Stufenverhältnis. Ohne vergleichbaren Bestand kein Ergebnis („noch keine Messung“).

    Gemessen wird nur außerhalb des Kampfes und mit lebendem Begleiter, je Begleiter und Stufe einmal je Sitzung;
    jede Zahl zuerst über Core.IsSecret. Speicher: Entdecker-Datenbank, Tabelle petStat (life seen, Schlüssel Familie):
    hpF/hpN, dpsF/dpsN, armF/armN (eigener Begleiter: Summe der Faktoren ×1000 und Zahl der Messungen), ohF/ohN (Leben
    fremder Begleiter). Gemessen werden nur echte Begleiter (GUID „Pet-…“), keine übernommenen Tiere oder Wächter.

    PetStrength.Read(einheit)       → { family, level, hp, dps, armor } | nil (Werte, die gesperrt sind, fehlen)
    PetStrength.Note(einheit, own)  → true, wenn gemessen
    PetStrength.Factor(familie)     → { hp, dps, arm, other, n = { hp, dps, arm, other }, source = "own" | "ship" } | nil
    PetStrength.Mods(familie)       → { dmg, arm, hp } in Prozent laut Client | nil
    PetStrength.Role(familie)       → "tank" | "damage" | "mixed", mods | nil (Eignung, abgeleitet aus Mods)
    PetStrength.Estimate(familie, stufe) → { level, hp, dps, arm, src, n } | nil (Werte eines Tiers geschätzt)
    PetStrength.Compare(familie, stufe) → { ratio, hp, dps, arm, pet = { family, level }, same, basis = "level" | "own"
                                      | "other" | "client", n, missing, noExpected } | nil (kein Begleiter gerufen oder seine Stufe gesperrt):
                                      ratio = Mittel der verglichenen Werte (1 = gleich stark); missing = true ohne
                                      vergleichbaren Bestand
]]

local PS = {}
Core.PetStrength = PS

local Num, IsSecret = Core.Num, Core.IsSecret
local function G(name) return rawget(_G, name) end
local function Plain(v) return Core.Plain(v) end
local function DB() return Core.DB end

PS.SCALE = 1000
PS.SEEN_MAX = 300
PS.FOREIGN_MIN = 3                -- fremde Messungen je Familie, ab denen der Vergleich über fremde Begleiter gilt

-- Tabelle petStat: angemeldet in Datenbank/Discovery.lua (dort liest tools/merge.lua alle Tabellen; zweites Review)

local function Expected(level)
    local CD = Core.ClientData
    return CD and CD.Expected and Num(level) and CD.Expected(level) or nil
end

local function Positive(v)
    if IsSecret(v) then return nil end
    v = Num(Plain(v))
    return v and v > 0 and v or nil
end

function PS.Read(unit)
    if IsSecret(unit) or type(unit) ~= "string" then return nil end
    local P = Core.PetSpells
    local family = P and P.Family and P.Family(unit)
    local level = Positive(Core.Call(G("UnitLevel"), unit))
    if not (family and level) then return nil end
    local out = { family = family, level = level }
    out.hp = Positive(Core.Call(G("UnitHealthMax"), unit))
    local okD, lo, hi = pcall(function() return Core.Call(G("UnitDamage"), unit) end)
    local okS, speed = pcall(function() return Core.Call(G("UnitAttackSpeed"), unit) end)
    lo, hi, speed = okD and Positive(lo), okD and Positive(hi), okS and Positive(speed)
    if lo and hi and speed then out.dps = (lo + hi) / 2 / speed end
    local okA, base, effective = pcall(function() return Core.Call(G("UnitArmor"), unit) end)
    out.armor = okA and (Positive(effective) or Positive(base)) or nil
    return out
end

-- Faktoren einer Messung: Wert durch den Erwartungswert seiner Stufe
local function Factors(m)
    local e = Expected(m.level)
    if not e then return nil end
    local f = {}
    if m.hp and Num(e.creatureHealth) then f.hp = m.hp / e.creatureHealth end
    if m.dps and Num(e.creatureDps) then f.dps = m.dps / e.creatureDps end
    if m.armor and Num(e.creatureArmor) then f.arm = m.armor / e.creatureArmor end
    return f
end
PS.Factors = Factors

local seen, seenN = {}, 0
function PS.ForgetSession() seen, seenN = {}, 0 end

function PS.Note(unit, own)
    local Db = DB()
    if not (Db and Db.Collecting and Db.Collecting()) then return false end
    if Core.InCombat and Core.InCombat() then return false end
    if Core.Bool(Core.Call(G("UnitIsDead"), unit), false) == true then return false end
    local T = Core.Tame
    local m = PS.Read(unit)
    if not (m and T and T.HunterFamily(m.family)) then return false end
    local guid = Plain(Core.Call(G("UnitGUID"), unit))
    -- nur echte Begleiter (GUID „Pet-…“): übernommene Tiere und Wächter tragen Creature-GUIDs (Review vom 21.12.2026)
    if type(guid) ~= "string" or not guid:match("^Pet%-") then return false end
    local key = guid .. ":" .. m.level
    if seen[key] then return false end
    local f = Factors(m)
    if not (f and f.hp) then return false end
    if seenN >= PS.SEEN_MAX then seen, seenN = {}, 0 end
    seen[key], seenN = true, seenN + 1
    local S = PS.SCALE
    local row
    if own then
        row = { hpF = math.floor(f.hp * S + 0.5), hpN = 1 }
        if f.dps then row.dpsF, row.dpsN = math.floor(f.dps * S + 0.5), 1 end
        if f.arm then row.armF, row.armN = math.floor(f.arm * S + 0.5), 1 end
    else
        row = { ohF = math.floor(f.hp * S + 0.5), ohN = 1 }
    end
    Db.Observe("petStat", m.family, row)
    -- eigene Nachricht: am Nachschlagewerk (Tame.Known) ändert eine Messung nichts, nur an den Pfeilen
    Core.Fire("PET_STRENGTH_CHANGED", m.family)
    return true
end

local function Avg(row, field)
    local sum, n = Num(row[field .. "F"]), Num(row[field .. "N"])
    if sum and n and n > 0 then return sum / n / PS.SCALE, n end
    return nil, 0
end

-- source: "own" (nur eigene Lage), "ship" (nur Beiträge) oder nil (eigene, sonst Beiträge)
function PS.Factor(family, source)
    local Db = DB()
    family = Num(family)
    if not (Db and family) then return nil end
    local row, want = nil, source
    if want ~= "ship" then row, source = Db.Get("petStat", family), "own" end
    if type(row) ~= "table" and want ~= "own" and Db.Shipped then
        row, source = Db.Shipped("petStat", family), "ship"
    end
    if type(row) ~= "table" then return nil end
    local out = { n = {}, source = source }
    out.hp, out.n.hp = Avg(row, "hp")
    out.dps, out.n.dps = Avg(row, "dps")
    out.arm, out.n.arm = Avg(row, "arm")
    out.other, out.n.other = Avg(row, "oh")
    if not (out.hp or out.other) then return nil end
    return out
end

-- Familienwerte laut Client (passiver Zauber der Familie; Wissen/Client/PetBooks.lua, Feld mods) » { dmg, arm, hp } in %
function PS.Mods(family)
    local t = ns.ClientTables and ns.ClientTables.petBooks
    local m = type(t) == "table" and type(t.mods) == "table" and t.mods[Num(family) or 0]
    if type(m) ~= "table" then return nil end
    local dmg, arm, hp = Num(m[1]), Num(m[2]), Num(m[3])
    if not (dmg and arm and hp) then return nil end
    return { dmg = dmg, arm = arm, hp = hp }
end

-- Eignung je Familie (21.12.2026; Nutzer: „ggf. + klassifizierung --> eber gut als, bär == tank, wolf etc...“),
-- abgeleitet aus den Familienwerten des Clients statt aus einer fremden Liste: Rüstung ab PS.ROLE_ARMOR % bei weniger
-- Schaden → "tank"; Schaden ab PS.ROLE_DAMAGE % → "damage"; sonst "mixed" (ausgewogen, zum Leveln).
-- » "tank" | "damage" | "mixed", mods | nil (Familie ohne Werte)
PS.ROLE_ARMOR, PS.ROLE_DAMAGE = 5, 5
function PS.Role(family)
    local m = PS.Mods(family)
    if not m then return nil end
    if m.arm >= PS.ROLE_ARMOR and m.dmg < 0 then return "tank", m end
    if m.dmg >= PS.ROLE_DAMAGE then return "damage", m end
    return "mixed", m
end

-- Stufenverhältnis je Wert: Erwartungswert auf stufe durch den auf petLevel
local function LevelRatio(level, petLevel, key)
    local a, b = Expected(level), Expected(petLevel)
    local x, y = a and Num(a[key]), b and Num(b[key])
    return x and y and y > 0 and x / y or nil
end

local PARTS = { { "hp", "creatureHealth", "hp" }, { "dps", "creatureDps", "dps" }, { "arm", "creatureArmor", "arm" } }

function PS.Compare(family, level)
    family, level = Num(family), Num(level)
    if not (family and level) then return nil end
    local P = Core.PetSpells
    local petFamily = P and P.Family and P.Family("pet")
    local petLevel = Positive(Core.Call(G("UnitLevel"), "pet"))
    if not (petFamily and petLevel) then return nil end
    local out = { pet = { family = petFamily, level = petLevel }, same = petFamily == family, n = 0 }
    local parts, sum = 0, 0
    local function Use(name, r)
        if r then
            out[name] = r
            parts, sum = parts + 1, sum + r
        end
    end
    -- ohne Erwartungswerte beider Stufen kein Vergleich (nie still „gleiche Stufe“ annehmen; zweites Review 21.12.2026)
    local ratio = {}
    for _, part in ipairs(PARTS) do ratio[part[1]] = LevelRatio(level, petLevel, part[2]) end
    if not (ratio.hp or ratio.dps or ratio.arm) then
        out.noExpected = true
        return out
    end
    if out.same then
        -- gleiche Familie: nur die Stufe (Review vom 21.12.2026 – gespeicherte Durchschnitte samt Buffs verzerrten es)
        out.basis = "level"
        for _, part in ipairs(PARTS) do Use(part[1], ratio[part[1]]) end
    else
        -- beide Familien aus derselben Lage, Rangfolge: deine eigenen Begleiter, Beiträge anderer Spieler, dann das
        -- Leben fremder Begleiter (deine Sichtungen, dann Beiträge), je mindestens FOREIGN_MIN Messungen beider Familien
        local function Pair(source) return PS.Factor(petFamily, source), PS.Factor(family, source) end
        for _, source in ipairs({ "own", "ship" }) do
            local mine, theirs = Pair(source)
            if parts == 0 and mine and theirs then
                for _, part in ipairs(PARTS) do
                    local a, b, r = theirs[part[3]], mine[part[3]], ratio[part[1]]
                    if a and b and a > 0 and b > 0 and r then Use(part[1], a / b * r) end
                end
                if parts > 0 then out.basis, out.source, out.n = "own", source, math.min(theirs.n.hp or 0, mine.n.hp or 0) end
            end
        end
        for _, source in ipairs({ "own", "ship" }) do
            local mine, theirs = Pair(source)
            if parts == 0 and ratio.hp and mine and theirs and (mine.other or 0) > 0 and (theirs.other or 0) > 0
                and (mine.n.other or 0) >= PS.FOREIGN_MIN and (theirs.n.other or 0) >= PS.FOREIGN_MIN then
                Use("hp", theirs.other / mine.other * ratio.hp)
                out.basis, out.source, out.n = "other", source, math.min(theirs.n.other, mine.n.other)
            end
        end
        -- zuletzt die Familienwerte des Clients beider Familien (Nachschlagewert; Entscheidung des Nutzers 21.12.2026)
        local mine, theirs = PS.Mods(petFamily), PS.Mods(family)
        if parts == 0 and mine and theirs then
            for _, p in ipairs({ { "hp", "hp" }, { "dps", "dmg" }, { "arm", "arm" } }) do
                local a, b, r = 100 + theirs[p[2]], 100 + mine[p[2]], ratio[p[1]]
                if a > 0 and b > 0 and r then Use(p[1], a / b * r) end
            end
            if parts > 0 then out.basis, out.source = "client", "client" end
        end
    end
    if parts == 0 then
        out.missing = true
        return out
    end
    out.ratio = sum / parts
    return out
end

-- Werte eines Tiers geschätzt (22.12.2026, Lexikon; Nutzer: „tier-stat-anzeige wäre cool“): Erwartungswert eines
-- Gegners der Stufe laut Client (ExpectedStat: creatureHealth, creatureDps, creatureArmor) mal Faktor der Familie –
-- zuerst deine Messungen (bzw. Beiträge) der Familie, sonst die Familienwerte des Clients (PS.Mods, in Prozent).
-- Angriffstempo ist nicht belegbar (kein Wert je Familie im Client) und fehlt darum.
-- → { level, hp, dps, arm, src = { hp, dps, arm } ("own" | "ship" | "client"), n = { … } } | nil
function PS.Estimate(family, level)
    family, level = Num(family), Num(level)
    local e = level and Expected(level)
    if not (family and e) then return nil end
    local out = { level = level, src = {}, n = {} }
    local base = { hp = Num(e.creatureHealth), dps = Num(e.creatureDps), arm = Num(e.creatureArmor) }
    local f = PS.Factor(family)
    if f then
        for _, k in ipairs({ "hp", "dps", "arm" }) do
            if f[k] and base[k] then out[k], out.src[k], out.n[k] = f[k] * base[k], f.source, f.n[k] end
        end
    end
    local m = PS.Mods(family)
    if m then
        for _, p in ipairs({ { "hp", "hp" }, { "dps", "dmg" }, { "arm", "arm" } }) do
            local k = p[1]
            if not out[k] and base[k] then out[k], out.src[k] = base[k] * (100 + m[p[2]]) / 100, "client" end
        end
    end
    if not (out.hp or out.dps or out.arm) then return nil end
    return out
end

---------------------------------------------------------------------------
-- Messen: dein Begleiter (nach dem Rufen, beim Stufenaufstieg, nach dem Kampf)
---------------------------------------------------------------------------

local measureSoon = Core.Throttle(function()
    Core.Try(nil, "PetStrength.Note", PS.Note, "pet", true)
end, 3, "ezCore")
ns.OnUnit("UNIT_PET", "player", function() measureSoon() end)
ns.OnUnit("UNIT_LEVEL", "pet", function() measureSoon() end)
ns.OnUnit("UNIT_MAXHEALTH", "pet", function() measureSoon() end)
ns.On("PLAYER_REGEN_ENABLED", function() measureSoon() end)
