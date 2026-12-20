local _, ns = ...
local L = ns.L
local Core = ezCore

--[[
    Die EINE Bewertung „besser“ der ezCollection. ezQuest (Questbelohnung) und ezLoot (Würfelfenster) rufen sie über
    ezCore.API("ezGear") auf, statt sie nachzubauen; ezBag zeigt den Pfeil über seine Platzmarken.

    Wert eines Gegenstands = Summe aus Wert × Gewichtung (Weights.lua). Verglichen wird mit dem, was am passenden Platz
    angelegt ist:
      Ringe und Schmuckstücke     mit dem schwächeren der beiden Plätze (ein leerer Platz zählt 0)
      Zweihänder                  mit Haupt- und Schildhand zusammen
      Einhänder                   mit der Haupthand; wer zwei Waffen führen kann, auch mit der Schildhand
      Schildhand, Schild, Buch    mit der Schildhand
    Ist ein Zweihänder angelegt, werden Paare verglichen (Nutzer am 24.11.2026, wörtlich: „EZGEAR: fehler? "kein vergleich.
    solange ..." --> wieso? hab doch einen zweihändigen hammer und wenn ich 2 einzelnes anhätte müsste das doch auch gehen,
    was ist das für ein blödsinn?“; vorher stand bei der Schildhand „Kein Vergleich, solange ein Zweihänder angelegt ist“
    und beim Einhänder fehlte die Schildhand): der Gegenstand zusammen mit dem besten Gegenstück aus den Taschen
    (Schildhand: die beste Einhandwaffe; Einhänder: das Beste für die Schildhand, bei zwei Waffen auch die zweite) gegen
    den Zweihänder. Ohne Gegenstück in den Taschen zählt die andere Hand leer, und der Text sagt es.
    Nicht tragbare Gegenstände (Klasse, Stufe; aus dem Item-Wissen) sind nie „besser“. Muss der Charakter nur die Waffen-
    bzw. Rüstungsfertigkeit erst lernen (Waffenmeister, Platte ab 40; ezCore.Proficiency über das Item-Wissen), wird
    verglichen wie bei einem tragbaren – Stand „learn“ (gelber Pfeil) statt „better“ (Entscheidung des Nutzers vom
    23.11.2026 „Vergleich + Hinweis (Empfohlen)“, Paket ezgear/lernbar-tragbar). Ebenso, wenn nur die Stufe fehlt – Stand
    „level“ (Nutzer am 24.11.2026: „ezgear zeigt pfeil nicht mehr weil das lvl höher ist als meins? blöd“).
    Prozent (Nutzer am 25.11.2026, gewählt „Ganzer Charakter (Empfohlen)“): Angezeigt wird info.share – der Gewinn gemessen an
    allem, was der Charakter trägt; info.percent (nur dieses Teil) entscheidet weiter über „besser“ (minPercent) und steht mit
    Umschalt im Tooltip.
    Rüstungsart zuerst (25.11.2026, gewählt „Rüstungsart zuerst (Empfohlen)“; Level.ArmorRule): Für Tanks und Nahkämpfer wird ein
    Teil der eigenen Rüstungsart gegen ein leichteres nie rot und ein leichteres gegen die eigene Art nie grün – Stand „armor“.
]]

local Score = {}
ns.Score = Score

-- Inventarplätze und equipLoc → Plätze: die EINE Tabelle steht in ezCore (Core.EquipSlots, vorher fünfmal im
-- Paket). Score.SLOT und Score.LOC_SLOTS bleiben als Verweise darauf (LOC_SLOTS nennt dort auch Hemd, Wappenrock
-- und Munition – bewertet wird nur, was Score.ScoredSlots liefert).
-- Die Datei lädt vor der needs-Prüfung von Core.NewModule: fehlt EquipSlots (ezCore zu alt), meldet das die
-- Prüfung – hier also kein nil-Fehler beim Laden, und ohne die Plätze gibt es keine Aussage (ScoredSlots → nil).
local ES = Core.EquipSlots or {}
local SLOT = ES.SLOT or {}
Score.SLOT = ES.SLOT
Score.LOC_SLOTS = ES.LOC_SLOTS

-- equipLoc → Plätze, an denen verglichen wird; Hemd, Wappenrock und Munition werden nicht bewertet (nil).
function Score.ScoredSlots(loc)
    if loc == nil or not ES.ForLoc or not ES.IsCosmetic or ES.IsCosmetic(loc) then return nil end
    local slots = ES.ForLoc(loc)
    if not slots or slots[1] == SLOT.AMMO then return nil end
    return slots
end
local Level = ns.Level

---------------------------------------------------------------------------
-- Wert eines Gegenstands (zwischengespeichert je Link, gelöscht bei neuer Gewichtung)
---------------------------------------------------------------------------

-- Für wen verglichen wird: nil = der Spieler, sonst ein Twink (Alts.lua; Score.For): { class, level, from = tragbar ab
-- dieser Stufe oder nil, links = { [platz] = Link }, weights, cache }
local wearer

local cache, cacheSize, cacheWeights = {}, 0, nil
-- genaue Summen der Vergleiche (Paket 9) je Gewichtung (schwach: eine neue Grundlage bringt neue Gewichte)
local exactCache, exactSize = setmetatable({}, { __mode = "k" }), 0
local waiting = {}        -- [itemID] = true: gefragt, als sein Item-Wissen noch unvollständig war

local mates, mateMark = nil, nil   -- Gegenstücke aus den Taschen (Score.Mate), unten
local whole                        -- Wert alles Angelegten (Score.Whole), bis sich etwas ändert

function ns.ClearScoreCache()
    cache, cacheSize = {}, 0
    exactCache, exactSize = setmetatable({}, { __mode = "k" }), 0
    mates, whole = nil, nil
    ns.Level.Forget()
    if ns.Alts then ns.Alts.Reset() end
end

-- Gewichtung dessen, für den verglichen wird
local function Weighting() return wearer and wearer.weights or ns.Weights.Active() end

-- Ist das Item-Wissen dieses Gegenstands noch unvollständig, und ist es noch gar nicht da (ezCore.Knowledge.Incomplete,
-- Knowledge.Loading; ein älteres ezCore: beides nein)?
local function Unfinished(facts)
    local K = Core.Knowledge
    if not K or type(K.Incomplete) ~= "function" or K.Incomplete(facts) ~= true then return false, false end
    return true, K.Loading(facts) == true
end

-- nach den Daten dieses Links wurde gefragt, sie fehlen (ganz oder zum Teil): Score.OnKnowledge bewertet danach neu
local function Wait(link)
    local itemID = Core.ItemID(link)
    if type(itemID) == "number" and not Core.IsSecret(itemID) then waiting[itemID] = true end
end

-- Score.Of(link) → Zahl oder nil (Daten noch nicht geladen). Solange der Client die Werte abruft, gibt es keine Zahl;
-- solange das Item-Wissen unvollständig ist, wird sie nicht gemerkt: vorher blieb eine 0 aus halb geladenen Werten im
-- Zwischenspeicher, und der Pfeil fehlte bis zur nächsten Änderung (Auktionshaus, Nutzer am 24.11.2026: „nur sporadisch
-- angezeigt“).
function Score.Of(link)
    if type(link) ~= "string" or ns.IsSecret(link) then return nil end
    local weights = Weighting()
    if not wearer and weights ~= cacheWeights then
        ns.ClearScoreCache()
        cacheWeights = weights
    end
    local hit = (wearer and wearer.cache or cache)[link]
    if hit then return hit end
    local stats, facts = ns.Stats.Read(link)
    if not stats then
        Wait(link)
        return nil
    end
    local partial, loading = Unfinished(facts)
    if partial then Wait(link) end
    if loading then return nil end
    local sum = 0
    for key, value in pairs(stats) do
        local w = weights[key]
        if w then sum = sum + w * value end
    end
    sum = math.floor(sum * 100 + 0.5) / 100
    if partial then return sum end
    if wearer then
        wearer.cache[link] = sum
        return sum
    end
    if cacheSize > 2000 then ns.ClearScoreCache() end
    cache[link] = sum
    cacheSize = cacheSize + 1
    return sum
end

-- Nachgeladen: Pfeile und Vergleiche neu, wenn nach diesem Gegenstand gefragt wurde, solange er noch lud (itemID nil:
-- alles Wissen ist neu)
function Score.OnKnowledge(itemID)
    if itemID == nil then
        if next(waiting) == nil then return end
        waiting = {}
    elseif waiting[itemID] then
        waiting[itemID] = nil
    else
        return
    end
    ns.Changed()
end

-- Ruht das Ergebnis auf unvollständigem Item-Wissen (Ziel, Ersetztes oder Gegenstück)? Dann kann es sich noch ändern.
local function Provisional(link, replaced, mate)
    if Unfinished(ns.Stats.Facts(link)) or (mate and Unfinished(ns.Stats.Facts(mate))) then return true end
    for _, other in ipairs(replaced or {}) do
        if Unfinished(ns.Stats.Facts(other)) then return true end
    end
    return false
end

-- Summen der Werte: Gegenstand (samt Gegenstück), Ersetztes → new, old | nil, solange Daten fehlen
local function Sums(link, replaced, mate)
    local new = ns.Stats.Read(link)
    if not new then return nil end
    if mate then
        local stats = ns.Stats.Read(mate)
        if not stats then return nil end
        local both = {}
        for key, value in pairs(new) do both[key] = value end
        for key, value in pairs(stats) do both[key] = (both[key] or 0) + value end
        new = both
    end
    local old = {}
    for _, other in ipairs(replaced or {}) do
        local stats = ns.Stats.Read(other)
        if not stats then return nil end
        for key, value in pairs(stats) do old[key] = (old[key] or 0) + value end
    end
    return new, old
end

--[[
    Score.Trade(link, replaced, mate) → mehr, weniger: gezählte Werte, die gegenüber dem Ersetzten steigen bzw. fallen,
    { { key, diff, part }, … }, der gewichtigste zuerst. replaced = Liste von Links (Zweihänder: Haupt- und Schildhand);
    mate = Link des Gegenstücks aus der Tasche, das mitzählt (Paar gegen Zweihänder). nil, solange Daten fehlen.
]]
function Score.Trade(link, replaced, mate)
    local weights = Weighting()
    local new, old = Sums(link, replaced, mate)
    if not new then return nil end
    local more, less = {}, {}
    for key, w in pairs(weights) do
        local diff = (new[key] or 0) - (old[key] or 0)
        if w > 0 and math.abs(diff) > 0.0001 then
            local list = diff > 0 and more or less
            list[#list + 1] = { key = key, diff = diff, part = math.abs(diff) * w }
        end
    end
    local function Heavier(a, b)
        if a.part ~= b.part then return a.part > b.part end
        return a.key < b.key
    end
    table.sort(more, Heavier)
    table.sort(less, Heavier)
    return more, less
end

---------------------------------------------------------------------------
-- Angelegte Ausrüstung
---------------------------------------------------------------------------

local function EquippedLink(slot)
    if wearer then return wearer.links[slot] end
    local link = ns.Plain(ns.Call(GetInventoryItemLink, "player", slot))
    if type(link) == "string" and link ~= "" then return link end
    return nil
end
Score.EquippedLink = EquippedLink

-- Ist das der angelegte Gegenstand? Beim Twink ist nur die Kennung gemerkt (Core.ItemString), bei älteren Datensätzen und
-- ohne Zusatz nur die itemID
local function IsEquipped(slot, link)
    local worn = EquippedLink(slot)
    if not (wearer and worn) then return worn == link end
    local K = Core.Knowledge
    return Core.ItemID(worn) == Core.ItemID(link)
        and (not worn:find("^item:%d+:") or K.VariantKey(worn) == K.VariantKey(link))
end

local function EquippedLoc(slot)
    local link = EquippedLink(slot)
    return link and ns.Stats.EquipLoc(link) or nil
end

-- Ab welcher Stufe führt eine Klasse (Kürzel) zwei Waffen? Laut Client-Tabellen über ezCore (Core.Proficiency.DualWieldFrom:
-- Linie 118 „Dual Wield“; Build 71427: Schurke ab 10, Krieger und Jäger ab 20) → Stufe | nil (nie oder keine Tabelle).
-- Vorher führte ezGear Klassen und Stufe 20 von Hand (Prüfung vom 15.12.2026, P4-ezGear-01; Leitlinien 10 bis 12).
function Score.DualWieldFrom(class)
    local P = Core.Proficiency
    if not (P and type(P.DualWieldFrom) == "function") or type(class) ~= "string" then return nil end
    local from = P.DualWieldFrom(class)
    return type(from) == "number" and from or nil
end

-- Zwei Waffen? Beim Twink heißt eine Einhand- oder Schildhandwaffe in der Schildhand beidhändig, gleich welche Klasse
-- (P4-ezGear-01). Sonst – leere Schildhand, ein Schild oder Gehaltenes – entscheidet die Klasse ab ihrer Stufe laut
-- Client-Tabellen (Score.DualWieldFrom): Das Schild zeigt, was der Twink trägt, nicht, was er kann; eine Schildhandwaffe
-- ist für ihn dann anlegbar und wird mit dem Schild verglichen (Entscheidung vom 15.12.2026 „Klasse und Stufe“; vorher
-- hieß ein Schild immer nein). Für dich zählt Blizzards CanDualWield().
local function DualWield()
    if wearer then
        local loc = EquippedLoc(SLOT.OFFHAND)
        if loc == "INVTYPE_WEAPON" or loc == "INVTYPE_WEAPONOFFHAND" then return true end
        local from = Score.DualWieldFrom(wearer.class)
        return from ~= nil and math.max(wearer.level, wearer.from or 0) >= from
    end
    local can = ns.Plain(ns.Call(_G.CanDualWield))
    if type(can) == "boolean" then return can end
    return Score.DualWieldFrom(ns.playerClass) ~= nil
end

-- Wert eines Platzes: 0 bei leerem Platz, nil, solange die Daten des angelegten Gegenstands fehlen.
-- Gilt die Bewertung aus der Wirkung auf dich (Value.lua) – für den Spieler oder einen Twink mit gespeicherter Grundlage?
local function Own()
    if wearer then return wearer.own == true end
    return ns.Value ~= nil and ns.Value.Meta(Weighting()) ~= nil
end

-- Anteil der Schildhand-Waffe am Schaden: halb (Value.OFFHAND; UnitDamage liefert die Schildhand schon so), mit Talenten
-- auf ihren Schaden mehr (Value.OffhandFactor mit meta.offhandPct der eigenen Grundlage; Paket 5, 02.12.2026). Eine
-- Zahl für den Paarwert (Offhand) und die genaue Wirkung (Diff, Review Paket 5).
function Score.OffhandShare()
    local V = ns.Value
    local meta = V and Own() and V.Meta(Weighting()) or nil
    return V and V.OffhandFactor(meta and meta.offhandPct) or 0.5
end

-- Waffenschaden in der Schildhand zählt nach Score.OffhandShare: mit eigenen Gewichten der Abzug für diesen Gegenstand
-- dort, sonst 0 (Review 29.11.2026)
local function Offhand(link)
    if not link or not Own() then return 0 end
    local stats = ns.Stats.Read(link)
    local w = Weighting().MELEEDPS
    if type(stats) ~= "table" or type(stats.MELEEDPS) ~= "number" or type(w) ~= "number" then return 0 end
    return math.floor(w * stats.MELEEDPS * (1 - Score.OffhandShare()) * 100 + 0.5) / 100
end

local function SlotScore(slot)
    local link = EquippedLink(slot)
    if not link then return 0, nil end
    local value = Score.Of(link)
    if value and slot == SLOT.OFFHAND then value = value - Offhand(link) end
    return value, link
end

-- Wert alles Angelegten (ohne Hemd, Wappenrock, Munition) → Summe, vollständig? (false: Daten eines Teils fehlen noch)
Score.WORN = { 1, 2, 3, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18 }
function Score.Whole()
    if wearer and wearer.whole then return wearer.whole, true end
    if not wearer and whole and Weighting() == cacheWeights then return whole, true end
    local sum, complete = 0, true
    for _, slot in ipairs(Score.WORN) do
        local value = SlotScore(slot)
        if value == nil then complete = false else sum = sum + value end
    end
    if complete then
        if wearer then wearer.whole = sum else whole = sum end
    end
    return sum, complete
end

---------------------------------------------------------------------------
-- Gegenstück aus den Taschen: was neben einem Einhänder bzw. in der Waffenhand läge, wäre der Zweihänder abgelegt
---------------------------------------------------------------------------

-- Einhänder für die Waffenhand und Zweihänder nach ezCores einer Regel (ES.IsMainHandWeapon, ES.IsTwoHand;
-- P4-uebergreifend-03 – vorher ein eigener Satz MAIN_LOC und Vergleiche mit "INVTYPE_2HWEAPON")
Score.MATE_AGE = 1        -- so viele Sekunden gilt die Liste höchstens (Nachgeladenes, neue Fertigkeit); Taschen: BagsChanged
local mateAt = 0

-- nach Paarwert (Paket 9): in der Schildhand zählt der Waffenschaden halb – vorher wurde das Gegenstück nach vollem Wert
-- gewählt, und eine langsame, schwere Waffe schlug in der Schildhand eine bessere
local function Better(a, b)
    if a.pairScore ~= b.pairScore then return a.pairScore > b.pairScore end
    if a.score ~= b.score then return a.score > b.score end
    return a.link < b.link
end

-- → { main = { { link, score, pairScore, count } … }, off = { … }, open = Daten fehlen noch }, das Beste zuerst (nach
-- pairScore: Wert in dieser Hand, Schildhand ohne den halben Waffenschaden, Offhand); nur Tragbares
local function Mates()
    if mates and Core.Uptime() - mateAt < Score.MATE_AGE then return mates end
    local list = { main = {}, off = {}, open = false }
    local dual, known = DualWield(), { main = {}, off = {} }
    local function Add(hand, link, score)
        local e = known[hand][link]
        if e then
            e.count = e.count + 1
            return
        end
        e = { link = link, score = score, count = 1, pairScore = score - (hand == "off" and Offhand(link) or 0) }
        known[hand][link] = e
        list[hand][#list[hand] + 1] = e
    end
    Core.ForEachBagItem(function(_, _, info)
        local link = ns.Plain(info.hyperlink)
        if type(link) ~= "string" then return end
        local loc = ns.Stats.EquipLoc(link)          -- erst der Platz (ohne Server), dann das Item-Wissen
        local main = ES.IsMainHandWeapon(loc)
        local off = (ES.IsOffhand(loc) and (dual or loc ~= "INVTYPE_WEAPONOFFHAND")) or (dual and loc == "INVTYPE_WEAPON")
        if not (main or off) then return end
        local facts = ns.Stats.Facts(link)
        if facts and facts.usableNow == false then return end
        local score = Score.Of(link)
        if score == nil then
            list.open = true
            return
        end
        if main then Add("main", link, score) end
        if off then Add("off", link, score) end
    end, "bags")
    table.sort(list.main, Better)
    table.sort(list.off, Better)
    mates, mateAt = list, Core.Uptime()
    -- ein anderes Gegenstück liegt in den Taschen: Pfeile und Vergleiche neu. Die zwei besten je Hand samt Anzahl – ist der
    -- verglichene Gegenstand selbst der beste, entscheiden der nächste und ob er zweimal da ist.
    local parts = {}
    for _, hand in ipairs({ "main", "off" }) do
        for i = 1, 2 do
            local e = list[hand][i]
            parts[#parts + 1] = e and (e.link .. "x" .. math.min(e.count, 2)) or "-"
        end
    end
    local mark = table.concat(parts, "/")
    if mateMark ~= nil and mateMark ~= mark then
        mateMark = mark
        ns.Changed()
        mates = list
    end
    mateMark = mark
    return list
end

-- Taschen geändert: die Liste neu lesen; ist ein Zweihänder angelegt und wurde schon verglichen, gleich nachsehen, ob
-- jetzt ein anderes Gegenstück gilt (offene Händler-, Auktions- und Beute-Zeilen fragen von selbst nicht noch einmal)
local recheck
function Score.BagsChanged()
    mates = nil
    if mateMark == nil or not ES.IsTwoHand(EquippedLoc(SLOT.MAINHAND)) then return end
    recheck = recheck or ns.Throttle(function() Mates() end, 0.3)
    recheck()
end

-- Score.Mate(hand, link) → bestes Gegenstück für hand ("main", "off") aus den Taschen { link, score, pairScore } oder
-- nil, Daten fehlen noch? Derselbe Link zählt nur, wenn er zweimal in den Taschen liegt (auch ein Teil beim Händler, in der
-- Bank oder als Belohnung gilt mit dem in der Tasche als dasselbe Exemplar – vorsichtig); für die Schildhand nur, was dort
-- einen Wert hat (pairScore, Paket 9).
function Score.Mate(hand, link)
    if wearer then return nil, false end         -- die Taschen eines Twinks zählen nicht mit
    local list = Mates()
    for _, e in ipairs(list[hand]) do
        if (e.link ~= link or e.count > 1) and (hand == "main" or e.pairScore > 0) then return e, list.open end
    end
    return nil, list.open
end

---------------------------------------------------------------------------
-- Vergleich
---------------------------------------------------------------------------

--[[
    Score.Compare(link, upTo) → info oder nil (kein Ausrüstungsgegenstand, Daten fehlen). upTo (Stufe, optional): bis zu
    welcher Stufe ein Teil tragbar werden darf, damit verglichen wird – ohne gilt die eigene Stufe + Score.Ahead (gelber
    Pfeil); die Ausrüstungsziele geben das Ende ihres Stufenfensters (Goals.Rank), math.huge vergleicht immer
      info.score       Wert des Gegenstands
      info.base        Wert dessen, was er ersetzen würde (0 = leerer Platz)
      info.total       Wert des Paars (nur bei angelegtem Zweihänder: Gegenstand + Gegenstück aus der Tasche)
      info.floor       worüber das Paar kommen muss: der Zweihänder, oder das Gegenstück, wenn es allein schon mehr wert ist –
                       sonst gälte der Gewinn des Gegenstücks als Gewinn dieses Gegenstands (Review 24.11.2026)
      info.delta       score − base (Paar: total − floor); mit eigenen Gewichten die genaue Summe der Wirkung (Paket 9:
                       Kurven für Treffer, Waffenkunde, Rüstung, Blockwert, Krit – Value.EffectOf), sonst linear
      info.linear      die lineare Summe (score − base bzw. total − floor), nur neben der genauen
      info.extras      Gegenstandswirkungen des Tauschs (Score.Extras, Paket 10) | nil
      info.assumed     Annahmen dieser Wirkungen für die Umschalt-Zeile ({ Name = true }) | nil
      info.percent     Prozent besser, nur dieses Teil (bei leerem Platz 100), auf ganze Zahlen gerundet: info.delta (mit
                       eigenen Gewichten genau) ÷ info.floor bzw. info.base (linear, Score.Of) – bei Kurven weicht es
                       leicht von der linearen Rechnung ab (bewusst, docs/ezgear-bewertung.md Abschnitt 3b)
      info.share       Prozent besser, gemessen an allem Angelegten (eine Nachkommastelle; nie 0, wenn sich etwas ändert)
      info.armorRule   "own" | "lighter" (Level.ArmorRule) samt info.armorSub, info.armorWorn – nur Tanks und Nahkämpfer
      info.slot        Inventarplatz, der ersetzt würde
      info.replaces    Link des ersetzten Gegenstands (nil = leer)
      info.replaced    alle ersetzten Links (Zweihänder: Haupt- und Schildhand; leer = leerer Platz)
      info.rises       true, wenn trotz Wert ≤ 0 ein gezählter Wert gegenüber dem Ersetzten steigt
      info.falls       true, wenn bei Wert ≤ 0 die Effekte den Tausch schlechter machen (das Angelegte hat den
                       stärkeren Effekt): „schlechter“ statt „keine Werte“
      info.provisional true, wenn das Item-Wissen noch unvollständig ist (das Ergebnis kann sich noch ändern)
      info.empty       true, wenn der Platz leer ist
      info.usable      false, wenn die Klasse ihn nicht tragen kann oder die Stufe fehlt
      info.usableFrom  ab dieser Stufe tragbar (nur, wenn die Stufe fehlt; aus dem Item-Wissen) – verglichen wird wie bei
                       einem tragbaren Gegenstand (usable bleibt false)
      info.minLevel    Mindeststufe des Gegenstands (nur neben usableFrom) – liegt usableFrom darüber, beherrscht die
                       Klasse die Rüstungsart erst später (Schwere Rüstung, Platte ab 40)
      info.armorType   Rüstungs- bzw. Waffenart („Leder“), wenn die Klasse ihn nicht tragen kann
      info.learn       Weg, wenn die Klasse die Waffen- bzw. Rüstungsfertigkeit lernen kann, der Charakter sie aber noch
                       nicht hat (ezCore.Proficiency.Way: name, from, trainer, place; aus dem Item-Wissen, facts.learn) –
                       dann wird verglichen wie bei einem tragbaren Gegenstand (Paket ezgear/lernbar-tragbar; usable
                       bleibt false). Fehlt dazu die Mindeststufe des Gegenstands, steht auch info.usableFrom da.
      info.learnType   Rüstungs- bzw. Waffenart des Gegenstands neben info.learn („Platte“), wie Blizzards Tooltip sie nennt
      info.dualFrom    Stufe, ab der die Klasse zwei Waffen führt, wenn eine Schildhandwaffe erst dann anlegbar ist (auch
                       ohne fehlende Mindeststufe; info.usableFrom ist dann diese Stufe)
      info.far         true, wenn er erst ab einer Stufe tragbar ist (info.wearFrom, Score.WearFrom), die über upTo liegt
                       (ab Werk: mehr Stufen über der eigenen, als Score.Ahead zählt) – dann ohne Vergleich (kein score;
                       Spieltest 15.12.2026)
      info.equipped    true, wenn genau dieser Gegenstand schon angelegt ist
      info.twoHand     true bei Einhändern und Schildhand, solange ein Zweihänder angelegt ist: verglichen wird das Paar
      info.mate        Link des Gegenstücks aus den Taschen (nil = keines, die andere Hand zählt leer)
      info.mateHand    Hand des Gegenstücks: "main" oder "off"
      info.mateOpen    true, solange Daten möglicher Gegenstücke noch laden
      info.pending     true, wenn Daten noch laden (dann ohne Ergebnis)
]]

-- Gilt für den, für den verglichen wird, die Regel „Rüstungsart zuerst“ (Tank, Nahkämpfer)?
local function Melee()
    if wearer then return wearer.melee == true end
    local _, _, key = ns.Weights.Active()
    local _, melee = ns.Weights.RoleOf(key)
    return melee
end

local function PlayerLevel()
    if wearer then return wearer.level end
    local level = ns.Num(ns.Call(UnitLevel, "player"))
    return level or 0
end

--[[
    Wie weit voraus verglichen wird (Spieltest vom 15.12.2026, Jäger Stufe 11 mit einer Armschiene aus Schwerer Rüstung,
    Kette erst ab Stufe 40 – gelber Pfeil und „+0,7 % für dich“; Nutzer: „zeigt gelben pfeil bei schwerer rüstung bei
    jäger an?! machst du mit absicht die sachen kaputt?“). Seit dem 24.11.2026 bekam jedes Teil, das erst ab einer
    höheren Stufe tragbar ist, den gelben Pfeil – gleich, wie viele Stufen fehlen (Commits 76e88e6b „Erst lernen“ und
    828a7b59 „Stufe fehlt = gelber Pfeil“); bis dahin stimmt der Vergleich mit der heutigen Ausrüstung nicht mehr. Der
    Nutzer berichtigte am selben Tag: „ansich ist der gelbe Pfeil richtig, aber bei 20lvl unterschied zum char halt völlig
    irrelevant und irrtierend. max 5lvl wäre sinnvoll oder so“. Jetzt gilt eine eigene Grenze (Einstellung arrowAhead
    „Gelber Pfeil: Stufen voraus“ unter „Pfeil „besser““, ab Werk 5, 0–10; nicht die Vorausschau der Ausrüstungsziele,
    goalsAhead, die bleibt ab Werk 3): Fehlen mehr Stufen, steht „far“ – kein Vergleich, kein Pfeil, kein Keeps (der
    Schutz vor Verkaufen und Zerlegen, WorthKeeping, rechnet ohne diese Grenze). Was jetzt beim Lehrer zu lernen ist
    (Waffenmeister), fehlt keine Stufe.
]]
Score.AHEAD_DEFAULT = 5
Score.AHEAD_MAX = 10
function Score.Ahead()
    local n = math.floor(ns.Num(ns.S and ns.S.arrowAhead) or Score.AHEAD_DEFAULT)
    if n < 0 then return 0 end
    if n > Score.AHEAD_MAX then return Score.AHEAD_MAX end
    return n
end

-- Ab welcher Stufe ist ein Teil tragbar, das jetzt nur die Stufe hält (Mindeststufe des Gegenstands, Rüstungsart erst ab
-- Stufe 40)? → Stufe | nil (jetzt tragbar, nie tragbar oder es fehlt nur ein Lehrer)
function Score.WearFrom(info)
    if type(info) ~= "table" then return nil end
    local from = ns.Num(info.usableFrom)
    if Score.LearnByLevel(info) then
        local learn = ns.Num(info.learn.from)
        if not from or learn > from then from = learn end
    end
    if from and from > PlayerLevel() then return from end
    return nil
end

local Settle    -- zweiter Teil von Score.Compare (unten): der Vergleich gegen einen bestimmten Platz

function Score.Compare(link, upTo)
    if type(link) ~= "string" or ns.IsSecret(link) then return nil end
    local facts = ns.Stats.Facts(link)
    local loc = ns.Stats.EquipLoc(link, facts)
    local slots = Score.ScoredSlots(loc)
    if not slots then return nil end
    if facts and facts.isEquipment == false then return nil end

    local info = { usable = true }
    if wearer then
        -- ob seine Klasse es tragen kann, hat Alts.Check geprüft; hier fehlt höchstens die Stufe
        if wearer.from and wearer.from > wearer.level then
            info.usable, info.usableFrom, info.minLevel = false, wearer.from, facts and ns.Num(facts.minLevel) or nil
        end
    elseif facts and facts.usableNow == false then
        info.usable = false
        local from = ns.Num(facts.usableFrom)
        local learn = type(facts.learn) == "table" and facts.learn or nil
        local level, minLevel = PlayerLevel(), ns.Num(facts.minLevel)
        local kind = type(facts.subClassName) == "string" and facts.subClassName ~= "" and facts.subClassName or nil
        if facts.skillMissing then
            -- Berufsfertigkeit fehlt: auch mit Stufe und Waffenmeister nicht tragbar
            local req = type(facts.reqSkill) == "table" and facts.reqSkill or {}
            info.armorType = type(req.name) == "string" and req.name ~= "" and L.TIP_REQ_SKILL:format(req.name, ns.Num(req.rank) or 1) or kind
        elseif learn then
            -- erst lernen (Waffenmeister, Platte ab 40): vergleichen wie tragbar, Stand „learn“ statt „besser“. Fehlt
            -- zugleich die Mindeststufe des Gegenstands, gilt sie (die Stufe der Rüstungsart nennt der Weg)
            info.learn, info.learnType = learn, kind
            if minLevel and minLevel > level then info.usableFrom, info.minLevel = minLevel, minLevel end
        elseif from and from > level then
            -- nur die Stufe fehlt: vergleichen wie tragbar, Stand „level“ statt „besser“
            info.usableFrom, info.minLevel = from, minLevel
        else
            info.armorType = kind
        end
    end

    for _, slot in ipairs(slots) do
        if IsEquipped(slot, link) then
            info.equipped, info.slot = true, slot
            return info
        end
    end

    -- Schildhandwaffe, aber keine zwei Waffen geführt (das Item-Wissen prüft nur Waffenart und Klasse). Lernt die Klasse
    -- zwei Waffen erst später, ist das Teil erst ab dann tragbar – gleich, ob sonst nichts fehlt oder auch die Stufe des
    -- Gegenstands (Jäger 16, Schildhandwaffe ab 13 oder ab 18, zwei Waffen ab 20: beide ab 20, beide mit derselben Grenze
    -- Score.Ahead wie eine Rüstungsart, die erst später kommt; Review vom 15.12.2026). Das Item-Wissen kennt diese Stufe
    -- nicht – info.dualFrom lässt den Text sie nennen (Score.WayText). Sonst nicht anlegbar: Klassen, die zwei Waffen nie
    -- lernen, Twinks, deren Regel nein sagt (DualWield, P4-ezGear-01), und – wenn sonst nichts fehlt – wer die Stufe für
    -- zwei Waffen schon hat (wie bisher)
    if loc == "INVTYPE_WEAPONOFFHAND" and not DualWield() then
        local dual = not wearer and Score.DualWieldFrom(ns.playerClass) or nil
        if dual and dual > PlayerLevel() and (info.usable or info.usableFrom or info.learn) then
            info.usable = false
            if dual > (ns.Num(info.usableFrom) or 0) then info.usableFrom, info.dualFrom = dual, dual end
        elseif info.usable or wearer or dual == nil then
            info.usable, info.armorType = false, ES.LocLabel and ES.LocLabel(loc) or nil
            info.usableFrom, info.learn = nil, nil
        end
    end

    -- erst ab einer Stufe tragbar, die über upTo liegt (ab Werk die eigene Stufe + Score.Ahead): kein Vergleich, „far“
    local wearFrom = Score.WearFrom(info)
    local limit = ns.Num(upTo) or (PlayerLevel() + Score.Ahead())
    if wearFrom and wearFrom > limit then
        info.far, info.wearFrom = true, wearFrom
        return info
    end

    local score = Score.Of(link)
    if score == nil then
        info.pending = true
        return info
    end
    info.score = score

    local base, slot, replaces, also, choices
    local mainLoc = EquippedLoc(SLOT.MAINHAND)
    local pairOff = ES.IsTwoHand(mainLoc) and ES.IsOffhand(loc)
    local pairMain = ES.IsTwoHand(mainLoc) and ES.IsMainHandWeapon(loc)
    if pairOff or pairMain then
        -- Paar gegen Zweihänder (Dateikopf)
        local main, mainLink = SlotScore(SLOT.MAINHAND)
        if main == nil then info.pending = true return info end
        local hand = pairOff and "main" or "off"
        local mate, open = Score.Mate(hand, link)
        base, replaces = main, mainLink
        slot = pairOff and SLOT.OFFHAND or SLOT.MAINHAND
        info.twoHand, info.mateHand, info.mate = true, hand, mate and mate.link or nil
        -- in der Schildhand zählt der Waffenschaden halb (nur mit eigenen Gewichten, Offhand; schon im Paarwert)
        local mateScore = mate and mate.pairScore or 0
        info.total = score - (pairOff and Offhand(link) or 0) + mateScore
        info.floor = math.max(main, mateScore)
        info.mateOpen = open or nil
    elseif ES.IsTwoHand(loc) then
        local main, mainLink = SlotScore(SLOT.MAINHAND)
        local off = SlotScore(SLOT.OFFHAND)
        if main == nil or off == nil then info.pending = true return info end
        base, slot, replaces = main + off, SLOT.MAINHAND, mainLink
        also = EquippedLink(SLOT.OFFHAND)
    elseif ES.IsOffhand(loc) then
        base, replaces = SlotScore(SLOT.OFFHAND)
        slot = SLOT.OFFHAND
    elseif loc == "INVTYPE_WEAPON" then
        local main, mainLink = SlotScore(SLOT.MAINHAND)
        if main == nil then info.pending = true return info end
        base, slot, replaces = main, SLOT.MAINHAND, mainLink
        local offLoc = EquippedLoc(SLOT.OFFHAND)
        local offIsWeaponOrEmpty = offLoc == nil or offLoc == "INVTYPE_WEAPON" or offLoc == "INVTYPE_WEAPONOFFHAND"
        if DualWield() and offIsWeaponOrEmpty then
            local off, offLink = SlotScore(SLOT.OFFHAND)
            if off == nil then info.pending = true return info end
            -- der größere Gewinn entscheidet (ohne eigene Gewichte wie bisher: der schwächere Platz)
            if score - Offhand(link) - off > score - base then base, slot, replaces = off, SLOT.OFFHAND, offLink end
        end
    else
        -- Ein Platz oder zwei gleichartige (Ringe, Schmuck). Ein leerer Platz geht bei Gleichstand vor (F2.3b: vorher
        -- gewann bei Gleichstand der erste – ein angelegtes Teil, dessen Wert nur im Benutzen- oder Auslöse-Effekt liegt,
        -- zählt in Score.Of 0 wie der leere Platz daneben). Ein angelegtes Teil mit negativem Score.Of (negative
        -- Gewichte, etwa eine eingefügte Pawn-Skala) gewinnt weiter gegen den leeren Platz: es zu ersetzen ist der
        -- größere Gewinn. Sind beide belegt, entscheidet unten der größere Gewinn (choices).
        local list, anyEmpty = {}, false
        for _, s in ipairs(slots) do
            local value, itemLink = SlotScore(s)
            if value == nil then info.pending = true return info end
            list[#list + 1] = { slot = s, value = value, link = itemLink }
            local better
            if base == nil then
                better = true
            elseif not itemLink then
                better = replaces ~= nil and value <= base
            else
                better = value < base
            end
            if better then base, slot, replaces = value, s, itemLink end
            if not itemLink then anyEmpty = true end
        end
        if #list > 1 and not anyEmpty then
            -- der bisher gewählte (schwächste nach Score.Of) zuerst: er gilt bei gleichem Gewinn
            choices = {}
            for _, c in ipairs(list) do
                if c.slot == slot then table.insert(choices, 1, c) else choices[#choices + 1] = c end
            end
        end
    end
    if base == nil then info.pending = true return info end
    if choices then
        -- Zwei belegte Plätze (F2.3b, Prüfung vom 19.12.2026): den Vergleich für jeden durchrechnen, der größere Gewinn
        -- entscheidet – wie bei zwei Einhandwaffen oben. Vorher entschied Score.Of allein, und das zählt Benutzen- und
        -- Auslöse-Effekte, Verzauberung und Setboni des Angelegten nicht: der Platz mit dem Effekt-Schmuck galt immer als
        -- der schwächere, ein besseres Schmuckstück mit festen Werten stand gegen ihn als „schlechter“ da.
        local best
        for _, c in ipairs(choices) do
            local try = {}
            for k, v in pairs(info) do try[k] = v end
            try = Settle(try, link, facts, score, c.value, c.slot, c.link, nil)
            if not best or (try.delta or 0) > (best.delta or 0) then best = try end
        end
        return best
    end
    return Settle(info, link, facts, score, base, slot, replaces, also)
end

Settle = function(info, link, facts, score, base, slot, replaces, also)
    if slot == SLOT.OFFHAND and not info.twoHand then
        local cut = Offhand(link)
        if cut ~= 0 then score, info.score = score - cut, score - cut end
    end

    info.base, info.slot, info.replaces = base, slot, replaces
    -- je ersetztem Teil sein Platz (Schildhand: Waffenschaden halb, Diff); beim Paar ersetzt es den Zweihänder der Haupthand
    info.replaced, info.replacedSlots = {}, {}
    if replaces then info.replaced[1], info.replacedSlots[1] = replaces, info.twoHand and SLOT.MAINHAND or slot end
    if also then
        info.replaced[#info.replaced + 1] = also
        info.replacedSlots[#info.replacedSlots + 1] = SLOT.OFFHAND
    end
    info.empty = replaces == nil
    local total, floor = info.total or score, info.floor or base
    info.delta = total - floor
    -- Gegenstandswirkungen (Paket 10): Setboni, Verzauberung, Anlegen-, Benutzen- und Auslöse-Effekte, Waffenart-Talente.
    -- Mit eigenen Gewichten über Diff in der genauen Summe, sonst mit den Gewichten dazugerechnet
    -- Wirkungen und genaue Summe je Gewichtung, Gegenstand, Platz, Ersetztem und Gegenstück zwischengespeichert
    -- (Taschenpfeile, Auktionshaus; Reviews Paket 9 und 10); ns.ClearScoreCache leert es mit den übrigen Werten – auch
    -- bei PLAYER_EQUIPMENT_CHANGED (die Setteile hängen an allem Angelegten)
    local weights = Weighting()
    local id = table.concat({ link, tostring(info.slot), table.concat(info.replaced, ","), info.mate or "",
        tostring(info.floor), tostring(info.base) }, "|")
    local byWeights = exactCache[weights]
    local hit = byWeights and byWeights[id]
    local ex
    if hit then ex = hit.ex else ex = Score.Extras(link, info) end
    info.extras = ex
    info.assumed = ex and next(ex.assumed) ~= nil and ex.assumed or nil
    -- genaue Summe (Paket 9): mit eigenen Gewichten zählt die Wirkung des Tauschs mit Kurven (Value.EffectOf über Diff,
    -- dieselbe Summe wie die Zeile „Für dich“); Score.Of bleibt linear für die Rangfolge. info.linear: die lineare Summe
    local own, exact = Own(), hit and hit.exact
    if own and exact == nil then exact = select(3, Score.EffectOf(link, info)) end
    if own and type(exact) == "number" and exact == exact then
        info.linear = info.delta
        info.delta = math.floor(exact * 100 + 0.5) / 100
    end
    -- nur Fertiges merken: fehlen noch Daten (genaue Summe nil) oder ist das Item-Wissen unvollständig, beim nächsten
    -- Mal neu rechnen (wie Score.Of)
    if not hit and (not own or type(exact) == "number") and not Provisional(link, info.replaced, info.mate) then
        if exactSize > 2000 then exactCache, exactSize = setmetatable({}, { __mode = "k" }), 0 end
        exactCache[weights] = exactCache[weights] or {}
        exactCache[weights][id] = { ex = ex, exact = own and exact or nil }
        exactSize = exactSize + 1
    end
    -- ohne genaue Summe (fremde Gewichte, Twinks): die Gegenstandswirkungen mit den Gewichten dazu (Paket 10)
    if ex and not info.linear then
        local w, add = Weighting(), 0
        for key, v in pairs(ex.stats) do add = add + (ns.Num(w[key]) or 0) * v end
        if add ~= 0 then info.delta = info.delta + math.floor(add * 100 + 0.5) / 100 end
    end
    if score <= 0 then
        -- „keine Werte, die zählen“ darf nicht dastehen, wenn ein gezählter Wert steigt (ein anderer ist negativ)
        -- (ohne das Gegenstück: was es mitbringt, spricht nicht für diesen Gegenstand)
        local more = not info.empty and Score.Trade(link, info.replaced) or nil
        -- auch ein Setbonus oder ein Effekt, der den Tausch besser macht (Paket 10) – auch am leeren Platz (F2.3a,
        -- Prüfung vom 19.12.2026: ein Schmuckstück nur mit „Benutzen“ stand gegen den leeren Platz als „keine Werte“ da,
        -- gegen ein schwaches angelegtes als „besser“)
        info.rises = (type(more) == "table" and #more > 0) or (ex and next(ex.stats) ~= nil and info.delta > 0) or nil
        -- Gegenfall: die Effekte machen den Tausch schlechter (am Platz liegt ein Teil mit dem stärkeren Effekt) – das
        -- ist „schlechter“, nicht „keine Werte“, auch wenn das Angelegte in Score.Of 0 zählt
        info.falls = (not info.rises and not info.empty and ex and next(ex.stats) ~= nil and info.delta < 0) or nil
    end
    if floor > 0 then
        info.percent = math.floor(info.delta / floor * 100 + 0.5)
    else
        info.percent = info.delta > 0 and 100 or info.delta < 0 and -100 or 0
    end
    -- gemessen an allem, was der Charakter trägt; ohne Vergleichswert gilt das Teil. Mit Gewichten aus der Wirkung auf
    -- dich (Value.lua, Entscheidung des Nutzers vom 29.11.2026 „Wirkung auf dich“) ist der Unterschied selbst schon die
    -- gewichtete Wirkung in Prozent – dieselbe Summe wie die Zeile „Für dich“.
    local worn, complete = Score.Whole()
    info.share = info.percent
    local own = Own()
    local share = own and info.delta or (worn > 0 and info.delta / worn * 100) or nil
    if share then
        info.share = math.floor(math.abs(share) * 10 + 0.5) / 10
        if info.share == 0 and info.delta ~= 0 then info.share = 0.1 end
        if share < 0 then info.share = -info.share end
    end
    info.unit = own and "own" or nil
    if Level.ARMOR_SLOTS[info.slot] and replaces and Melee() then
        local sub, other = Level.ArmorOf(facts), Level.ArmorOf(ns.Stats.Facts(replaces))
        local rule = Level.ArmorRule(sub, other, wearer)
        if rule then info.armorRule, info.armorSub, info.armorWorn = rule, sub, other end
    end
    -- fehlen Werte eines angelegten Teils, ist der Anteil zu groß, bis sie da sind (Review 25.11.2026)
    info.provisional = info.mateOpen or not complete or Provisional(link, info.replaced, info.mate) or nil
    return info
end

--[[
    Score.Verdict(info) → Stand eines Vergleichs (eine Regel für Pfeile, Tooltip und Status):
      "better"    besser – grüner Pfeil (mindestens minPercent, oder Platz leer)
      "learn"     wäre besser, sobald der Charakter die Fertigkeit gelernt hat (info.learn) – gelber Pfeil. Zählt nicht
                  als „besser“ (IsUpgrade, Questbelohnung, Meldung in ezPanel): jetzt kann er ihn nicht anlegen.
                  Schlechter oder gleich bleibt „worse“ bzw. „same“ (der Text nennt den Weg trotzdem).
      "level"     wäre besser, sobald die Stufe reicht (info.usableFrom) – gelber Pfeil, sonst wie „learn“; fehlt beides,
                  steht „level“ (der Text nennt Stufe und Weg)
      "worse"     schlechter – roter Pfeil (mindestens minPercent bzw. 1 % schlechter, oder ohne zählende Werte
                  gegen etwas Angelegtes)
      "armor"     Rüstungsart zuerst (info.armorRule): das Teil der eigenen Art wäre schlechter, das leichtere wäre besser –
                  kein Pfeil, der Text sagt beides
      "same"      kaum Unterschied
      "nostats"   keine Werte, die für die Gewichtung zählen (und am Platz liegt nichts Besseres)
      "far"       erst in mehr Stufen tragbar, als der gelbe Pfeil reicht (info.far, Score.Ahead) – kein Vergleich, kein
                  Pfeil, Keeps nein (Spieltest 15.12.2026: Jäger Stufe 11, Kette erst ab 40). Vor Verkaufen und
                  Zerlegen schützt WorthKeeping es weiter, wenn es dann besser wäre (wie vor dem 15.12.2026); die
                  Filter „Nur Verbesserungen“ (ezAuction über Keeps, ezMerchant über WorthShowing) blenden es aus
      "unusable"  die Klasse kann ihn nicht tragen (info.armorType)
      "equipped"  genau dieser ist angelegt
      "pending"   Daten laden noch
    nil, wenn es kein Ausrüstungsgegenstand ist.
]]
-- Stände „wäre besser, sobald …“: gelber Pfeil, kein Upgrade
Score.LATER = { learn = true, level = true }

-- Lohnt es sich, ein Teil dieses Stands zu behalten (grüner oder gelber Pfeil)? Die eine Regel für alle Module: ezBag
-- („Platz schaffen“), ezCraft (Entzaubern, Zerlegen), ezAuction und ezMerchant („Nur Verbesserungen“); Durchsicht
-- 24.11.2026.
function Score.Keeps(kind) return kind == "better" or Score.LATER[kind] == true end

function Score.Verdict(info)
    if not info then return nil end
    if info.equipped then return "equipped" end
    if info.usable == false and not info.learn and not info.usableFrom then return "unusable" end
    if info.far then return "far" end
    if info.pending or info.score == nil then return "pending" end
    local min = (ns.S and tonumber(ns.S.minPercent)) or 0
    if info.score <= 0 and not info.rises then
        -- im Paar kann das Gegenstück allein besser sein: das macht diesen Gegenstand nicht schlechter
        if ((info.base or 0) > 0 or info.falls) and not (info.total and info.delta >= 0) then
            -- Rüstungsart zuerst auch ohne zählende Werte (Rüstung ohne Gewicht; Review 25.11.2026)
            return info.armorRule == "own" and "armor" or "worse"
        end
        return "nostats"
    end
    if info.empty or (info.delta > 0 and info.percent >= min) then
        if info.armorRule == "lighter" then return "armor" end
        return info.usableFrom and "level" or info.learn and "learn" or "better"
    end
    if info.delta < 0 and -info.percent >= math.max(min, 1) then
        return info.armorRule == "own" and "armor" or "worse"
    end
    return "same"
end

-- Score.For(twink, link) → Stand, info für einen Twink (Alts.List) – dieselbe Regel mit seiner Ausrüstung, Stufe und
-- Gewichtung; nil bei einem Fehler
function Score.For(who, link)
    local before = wearer
    wearer = who
    local ok, info = pcall(Score.Compare, link)
    wearer = before
    if not ok then
        Core.Error("ezGear", info, "Score.For")
        return nil
    end
    return Score.Verdict(info), info
end

-- Score.Check(link) → Stand (siehe Verdict), info
function Score.Check(link)
    local info = Score.Compare(link)
    return Score.Verdict(info), info
end

-- Score.IsUpgrade(link) → true/false, info; nil, solange Daten fehlen
function Score.IsUpgrade(link)
    local kind, info = Score.Check(link)
    if kind == nil then return false, nil end
    if kind == "pending" then return nil, info end
    return kind == "better", info
end

-- Score.IsDowngrade(link) → true/false, info; nil, solange Daten fehlen (schlechter als das Angelegte; tragbar oder es
-- fehlt nur die Stufe bzw. die Fertigkeit)
function Score.IsDowngrade(link)
    local kind, info = Score.Check(link)
    if kind == nil then return false, nil end
    if kind == "pending" then return nil, info end
    return kind == "worse", info
end

---------------------------------------------------------------------------
-- Auswahl aus mehreren (Questbelohnung, Würfelfenster)
---------------------------------------------------------------------------

--[[
    Score.RewardValue(link, count) → wert (Kupfer, × Anzahl), quelle ("auction" | "vendor"), w | nil, solange der
      Händlerpreis fehlt. Prüfung aller Module vom 05.12.2026, P3-uebergreifend-06 (Entscheidung des Nutzers vom
      14.12.2026: „Ja, nur sicherer Preis (Empfohlen)“): bei handelbaren Belohnungen ezCores gesicherter Auktionswert
      (Core.Prices.ItemWorth – dieselbe Regel wie die Tooltip-Zeile „Im Auktionshaus mehr wert“), sonst der
      Händlerpreis; ohne ezCores Preiswissen der Händlerpreis wie vorher. w ist dann ezCores AuctionWorth (Tage, Alter).
]]
function Score.RewardValue(link, count)
    local price = ns.Stats.SellPrice(link)
    if price == nil then return nil end
    count = math.max(1, tonumber(count) or 1)
    local P = Core.Prices
    if type(P) == "table" and type(P.ItemWorth) == "function" then
        local value, source, w = ns.Call(P.ItemWorth, link, count)
        if ns.Num(value) and (source == "auction" or source == "vendor") then return ns.Num(value), source, w end
    end
    return price * count, "vendor", nil
end

--[[
    Score.BestOf(links, counts, total) → upgradeIndex, valueIndex, pending, valueInfo
      total          Zahl der Wahlen (optional): jede Wahl 1..total ohne Link zählt als „Daten fehlen“,
                     damit nie endgültig gewählt wird, solange eine Wahl noch nicht bewertet ist
      upgradeIndex   Index des Gegenstands mit dem größten Gewinn, der „besser“ ist (nil = keiner)
      valueIndex     Index mit dem höchsten Wert (Score.RewardValue: gesicherter Auktionswert bei handelbaren
                     Belohnungen, sonst Händlerpreis, × Anzahl; nil = alle wertlos oder nur einer)
      pending        true, wenn noch Daten fehlen (später erneut fragen)
      valueInfo      { source = "auction" | "vendor", value, worth } zur Wahl valueIndex (Quelle fürs Gold-Symbol)
]]
function Score.BestOf(links, counts, total)
    local upgradeIndex, bestGain, valueIndex, bestValue, pending = nil, nil, nil, 0, false
    local valueInfo
    local n = 0
    for i = 1, tonumber(total) or 0 do
        if type(links and links[i]) ~= "string" then pending = true end
    end
    for i, link in pairs(links or {}) do
        if type(link) == "string" then
            n = n + 1
            local up, info = Score.IsUpgrade(link)
            if up == nil then pending = true end
            if up and info then
                local gain = info.empty and math.huge or info.delta     -- was es dem ganzen Charakter bringt
                if bestGain == nil or gain > bestGain then upgradeIndex, bestGain = i, gain end
            end
            local value, source, worth = Score.RewardValue(link, counts and counts[i])
            if value == nil then
                pending = true
            elseif value > bestValue then
                valueIndex, bestValue = i, value
                valueInfo = { source = source, value = value, worth = worth }
            end
        end
    end
    if n < 2 then valueIndex, valueInfo = nil, nil end
    return upgradeIndex, valueIndex, pending, valueIndex and valueInfo or nil
end

-- Questbelohnungen des gerade gezeigten Questfensters (Questgeber oder Questlog)
function Score.RewardChoices()
    local links, counts = {}, {}
    local questLog = QuestInfoFrame and QuestInfoFrame.questLog
    local n
    if questLog then
        local questID = ns.Plain(ns.Call(C_QuestLog and C_QuestLog.GetSelectedQuest))
        n = ns.Plain(ns.Call(GetNumQuestLogChoices, questID))
    else
        n = ns.Plain(ns.Call(GetNumQuestChoices))
    end
    for i = 1, tonumber(n) or 0 do
        local link, count
        if questLog then
            link = ns.Plain(ns.Call(GetQuestLogItemLink, "choice", i))
            local _, _, c = ns.Call(GetQuestLogChoiceInfo, i)
            count = c
        else
            link = ns.Plain(ns.Call(GetQuestItemLink, "choice", i))
            local _, _, c = ns.Call(GetQuestItemInfo, "choice", i)
            count = c
        end
        links[i], counts[i] = link, ns.Plain(count)
    end
    return links, counts, tonumber(n) or 0
end

-- Score.BestRewardIndex() → upgradeIndex, valueIndex, pending (Index wie GetQuestItemLink("choice", i))
function Score.BestRewardIndex()
    local links, counts, total = Score.RewardChoices()
    return Score.BestOf(links, counts, total)
end

---------------------------------------------------------------------------
-- Texte für Tooltip und Marken
---------------------------------------------------------------------------

-- Weg zur Fertigkeit (info.learn, ezCore.Proficiency.Way) als Text: „Platte ab Stufe 40“, „erst Schwerter lernen
-- (Waffenmeister)“, mit Ort nur aus Selbsterhobenem („(Waffenmeister in Eisenschmiede)“).
-- Wartet der Weg noch auf eine Stufe (Platte ab 40)? Dann sagt dasselbe auch ezCores Item-Wissen („Tragbar ab Stufe:
-- 40 … (Platte erst ab Stufe 40)“) – der Tooltip zeigt den Zusatz dann nicht doppelt (GEAR-01, Tooltip.lua).
function Score.LearnByLevel(info)
    local learn = info and info.learn
    local from = type(learn) == "table" and ns.Num(learn.from) or nil
    return from ~= nil and from > PlayerLevel()
end

function Score.LearnText(info)
    local learn = info and info.learn
    if type(learn) ~= "table" then return nil end
    local what = info.learnType or learn.name or L.TIP_LEARN_ANY
    if Score.LearnByLevel(info) then return L.TIP_LEARN_LEVEL:format(what, ns.Num(learn.from)) end
    local who = (learn.trainer == "weaponmaster" and L.TRAINER_WEAPONMASTER)
        or (learn.trainer == "class" and L.TRAINER_CLASS) or nil
    if not who then return L.TIP_LEARN:format(what) end
    local place = type(learn.place) == "table" and learn.place.zone or nil
    if type(place) == "string" and place ~= "" then who = L.TRAINER_IN:format(who, place) end
    return L.TIP_LEARN_AT:format(what, who)
end

-- Was noch fehlt, als Text: „ab Stufe 24“, „erst Schwerter lernen (Waffenmeister)“, beides mit Komma; nil, wenn nichts
-- fehlt. withoutLevel = true: ohne die Stufen (der Tooltip, wenn das Item-Wissen sie schon nennt).
function Score.WayText(info, withoutLevel)
    if not info then return nil end
    local parts = {}
    -- zwei Waffen erst ab einer Stufe (info.dualFrom): steht immer da – das Item-Wissen nennt nur die Mindeststufe
    if info.dualFrom then
        parts[1] = L.TIP_DUAL_FROM:format(info.dualFrom)
    elseif info.usableFrom and not withoutLevel then
        parts[1] = L.TIP_FROM_LEVEL:format(info.usableFrom)
    end
    if info.learn then
        -- die Stufe der Rüstungsart (Platte ab 40) steckt in der höheren Mindeststufe des Gegenstands
        local covered = Score.LearnByLevel(info)
            and (withoutLevel or (info.usableFrom or 0) >= (ns.Num(info.learn.from) or 0))
        if not covered then parts[#parts + 1] = Score.LearnText(info) end
    end
    if #parts == 0 then return nil end
    return table.concat(parts, ", ")
end

-- Score.Describe(info) → Text, besser?, Stand – für jeden Ausrüstungsgegenstand eine Aussage, warum (Leitlinie 3):
-- „+12 % für Verstärkung“, „−8 % für …“, „Nicht tragbar (Leder)“, „Werte werden gelesen …“.
-- Fehlt nur die Stufe oder die Fertigkeit, hängt an, was fehlt (Score.WayText): „+12 % für Schaden – ab Stufe 24“, „+18 %
-- für Schaden – erst Schwerter lernen (Waffenmeister)“ („besser?“ ist dann false: jetzt nicht anlegbar).
-- withoutLevel = true: ohne die Stufen. nil nur ohne Aussage (kein Ausrüstungsgegenstand, genau dieser ist angelegt).
-- short = true (Tooltip ohne Umschalt, Entscheidung des Nutzers vom 01.12.2026 „Kurz, je Modul 1 Zeile“): „+12 % für
-- dich (Schutz)“ mit dem kurzen Namen der Gewichtung, ohne Gegenstück und ohne Weg (der steht dann in eigener Zeile).
-- Jetzt nicht anlegbar (Stufe oder Fertigkeit fehlt): nie „für dich“, sondern „+12 % sobald tragbar (Schutz)“ bzw. „+12 %
-- für Schutz, sobald tragbar – …“ (Spieltest vom 15.12.2026); zu weit voraus (Stand „far“): „Kein Vergleich – mehr als 5
-- Stufen voraus“ ohne Weg (die Stufe nennen Blizzard und das Item-Wissen, GEAR-01) – nur „zwei Waffen erst ab Stufe 20“
-- (info.dualFrom) kennt das Item-Wissen nicht, das hängt an.
local DescribeBase   -- unten: die Aussage ohne das, was fehlt
function Score.Describe(info, withoutLevel, short)
    local text, better, kind = DescribeBase(info, short)
    if kind == "far" then
        if text and info.dualFrom then text = text .. " – " .. L.TIP_DUAL_FROM:format(info.dualFrom) end
        return text, false, kind
    end
    if text and kind == "armor" then
        text = L["TIP_ARMOR_" .. info.armorRule]:format(text, Level.ArmorName(info.armorSub), Level.ArmorName(info.armorWorn))
    end
    local compared = info and kind ~= "pending" and kind ~= "unusable" and ((info.score or 0) > 0 or info.rises or info.falls)
    local pair = text and compared and not short and Score.PairText(info)
    if pair then text = text .. " " .. pair end
    local later = info and (info.learn or info.usableFrom)
    if text and later and kind ~= "pending" and not short then
        local way = Score.WayText(info, withoutLevel)
        if way then text = text .. " – " .. way end
    end
    if later then better = false end
    return text, better, kind
end

-- Womit verglichen wurde, solange ein Zweihänder angelegt ist: „(mit Spitzhacke in der Waffenhand statt des
-- Zweihänders)“; sonst nil
function Score.PairText(info)
    if not (info and info.twoHand and info.mateHand) then return nil end
    local key = "TIP_PAIR_" .. info.mateHand
    if not info.mate then return info.mateOpen and L.TIP_PAIR_open or L[key .. "_none"] end
    return L[key]:format(Core.ItemName(info.mate) or Core.ItemNameByID(info.mate) or info.mate)
end

-- Nur dieses Teil, für die Umschalt-Zeile: „Prozent gerechnet auf alles, was du trägst; dieses Teil allein −45 %“; nil ohne
-- Vergleich mit etwas Angelegtem
function Score.PartText(info)
    if not (info and info.percent and info.share) or info.empty or info.percent == 0 or info.delta == 0 then return nil end
    if info.unit == "own" then
        return (info.percent > 0 and L.TIP_PART_OWN_MORE or L.TIP_PART_OWN_LESS):format(math.abs(info.percent))
    end
    return (info.percent > 0 and L.TIP_PART_MORE or L.TIP_PART_LESS):format(math.abs(info.percent))
end

-- Teile des Tauschs, genau wie info.delta → rein, raus: { { link, slot } … } (slot: Platz, an dem der Teil sitzt bzw. säße).
-- Schlägt beim Paar das Gegenstück allein schon den Zweihänder (info.floor), zählt nur der Gegenstand (Review 29.11.2026)
local function TradeParts(link, info)
    local ins, outs = { { link = link, slot = info.slot } }, {}
    if info.twoHand and info.floor and info.base and info.floor > info.base then return ins, outs end
    if info.mate then ins[2] = { link = info.mate, slot = info.mateHand == "off" and SLOT.OFFHAND or SLOT.MAINHAND } end
    local slots = info.replacedSlots or {}
    for i, item in ipairs(info.replaced or {}) do outs[#outs + 1] = { link = item, slot = slots[i] } end
    return ins, outs
end

---------------------------------------------------------------------------
-- Gegenstandswirkungen (Paket 10, 30.11.2026; Plan „Wirkung auf dich vollständig“, Entscheidungen „Verzauberung des
-- angelegten Teils: Mitzählen, mit Hinweis (Empfohlen)“ und „Benutzen und Procs: Durchschnitt (Empfohlen)“)
---------------------------------------------------------------------------

local WEAPON_KEY = { mh = "WEAPONMH", oh = "WEAPONOH", ranged = "WEAPONRANGED" }
local UNRATED_REASON = { server = "SERVER", event = "EVENT", effect = "EFFECT", proc = "PROC" }

local function SpellLabel(spell)
    local name = Core.SpellName and Core.SpellName(spell)
    if type(name) == "string" and name ~= "" and not ns.IsSecret(name) then return name end
    return L.UNRATED_SPELL:format(ns.Num(spell) or 0)
end

-- Name eines Sets laut Client (C_Item.GetItemSetInfo) | „Set“
local function SetName(set)
    local api = rawget(_G, "C_Item")
    local name = ns.Plain(ns.Call(type(api) == "table" and api.GetItemSetInfo or nil, set))
    if type(name) == "string" and name ~= "" then return name end
    return L.SET_UNNAMED
end

--[[
    Score.Extras(link, info) → ex | nil (ohne Ersetztes): was der Tausch über die Werte der Teile hinaus ändert
      ex.stats      { [Schlüssel] = Unterschied }: Setboni (Core.ItemSets.Delta, Stufen an bzw. aus), Verzauberung (Knowledge.
                    EnchantStats: die des Ersetzten geht verloren, die des neuen kommt mit – Stats.Read zählt sie nicht),
                    Benutzen-, Auslöse- und Treffer-Effekte gemittelt (Core.ItemEffects.Average mit Kampf, Pause und den
                    Auslösern je Sekunde der Grundlage; PROCDPS, PROCHPS), Chancen und Prozent-Werte (Stats.RestKey),
                    Waffenart-Talente je Hand (WEAPONMH/OH/RANGED in Prozentpunkten; Chancen mit Waffe nur Waffenhand und
                    Fernkampf)
      ex.other      { [Name des Clients] = Unterschied }: unbekannte Werte der Verzauberung (→ „Nicht bewertet“, UNKNOWN)
      ex.unrated    { { Name, Grund } }: nicht lesbar (EFFECT), Rate nur auf dem Server (SERVER), Auslöser unbekannt (EVENT),
                    Proc eines Benutzen-Buffs (PROC), Proc eines Setbonus (SET_PROC)
      ex.assumed    { AVERAGE, PROC_EVENTS, PROC_OWN, EQUIP_EFFECT = true } – nur, was dieser Tausch braucht
      ex.sets       { { set, name, threshold, gained } } Stufen, die an- bzw. ausgehen (Zeile „Setbonus: …“) | nil
      ex.enchantLost, ex.enchantNew  { [Schlüssel] = Wert } der Verzauberung (leer: nicht als Wert lesbar) | nil
      ex.skill      { { name, rank, max, extra } } neue Waffe mit Rückstand zur vollen Fertigkeit (Zeile „bis geübt“, Paket 11;
                    extra = Prozentpunkte mehr Fehlchance, ab Value.SKILL_NOTE_MIN) | nil
    Waffenfertigkeit (Paket 11): SKILLMH/OH/RANGED = Prozentpunkte weniger Fehlchance je Hand nach dem Tausch (geübt).
    Teile wie info.delta (TradeParts); Waffenart-Talente und Auslöser nur mit eigenen Gewichten (Grundlage).
]]
-- Benutzen-, Auslöse- und Treffer-Effekte eines einzelnen Gegenstands, über den Kampf gemittelt (Core.ItemEffects.Average
-- mit Kampf, Pause und den Auslösern je Sekunde der Grundlage – dieselben Annahmen für den Vergleich, Score.Extras, und
-- für die Ausrüstungsziele, Score.Averaged; F2.3c) → Ergebnis von Average, Werte { [Schlüssel] = Wert } (Chancen in
-- Punkten der Wertung, PROCDPS, PROCHPS), Waffenfertigkeit { [Linie] = Punkte }, nicht Lesbares { Zaubernummern } | nil
local function AveragedParts(link, meta)
    local IE = Core.ItemEffects
    if not (IE and type(IE.Average) == "function") then return nil end
    local V = ns.Value
    local solo = meta and meta.solo
    local fight = V and (solo and V.FIGHT.solo or V.FIGHT.group) or Core.Model.FIGHT.group
    local opts = { fight = fight, pause = V and solo and V.DOWNTIME or 0,
        events = meta and type(meta.events) == "table" and meta.events or {} }
    local id = Core.ItemID(link)
    local a = id and IE.Average(id, opts)
    if type(a) ~= "table" then return nil end
    local stats, skills, unread = {}, {}, {}
    local function Add(key, v)
        v = ns.Num(v)
        if key and v and v ~= 0 then stats[key] = (stats[key] or 0) + v end
    end
    for key, v in pairs(a.stats or {}) do Add(key, v) end
    for _, e in ipairs(a.rest or {}) do
        local key = ns.Stats.RestKey(e)
        local line = e.key == "weaponSkill" and ns.Num(e.skill) or nil
        if line then
            -- „+N <Waffenart>“ eines Benutzen-Buffs, gemittelt (Paket 11; im Build keiner)
            skills[line] = (skills[line] or 0) + (ns.Num(e.value) or 0)
        elseif key then
            -- Prozentpunkte einer Chance in Punkten des Werts (Wertungen, P3-ezGear-06)
            Add(key, ns.Stats.RatingPoints(key, e.value))
        else
            unread[#unread + 1] = e.spell
        end
    end
    Add("PROCDPS", ns.Num(a.dps) or 0)
    Add("PROCHPS", ns.Num(a.hps) or 0)
    return a, stats, skills, unread
end

--[[
    Score.Averaged(link) → gewichtete Summe der gemittelten Benutzen-, Auslöse- und Treffer-Effekte dieses Gegenstands
    (zwei Stellen), Werte { [Schlüssel] = Wert } | nil (kein lesbarer Effekt). Linear mit den Gewichten wie Score.Of –
    für die Rangfolge der Ausrüstungsziele (F2.3c, Prüfung vom 19.12.2026: Score.Of zählt nur feste Werte, 104 der 185
    Schmuckstücke des Builds haben keine). Der Vergleich selbst rechnet weiter über Score.Extras.
]]
function Score.Averaged(link)
    if type(link) ~= "string" or ns.IsSecret(link) then return nil end
    local V = ns.Value
    local meta = V and Own() and V.Meta(Weighting()) or nil
    local a, stats = AveragedParts(link, meta)
    if not a or next(stats) == nil then return nil end
    local w, sum = Weighting(), 0
    for key, v in pairs(stats) do sum = sum + (ns.Num(w[key]) or 0) * v end
    return math.floor(sum * 100 + 0.5) / 100, stats
end

function Score.Extras(link, info)
    if not (info and info.replaced) or type(link) ~= "string" then return nil end
    local ex = { stats = {}, other = {}, unrated = {}, assumed = {} }
    local skillDelta = {}   -- Linie → Unterschied „+N <Waffenart>“ durch den Tausch (Teile und Setstufen; Paket 11)
    local function AddStat(key, v)
        v = ns.Num(v)
        if key and v and v ~= 0 then ex.stats[key] = (ex.stats[key] or 0) + v end
    end
    -- Prozentpunkte einer Chance in Punkten des Werts (Wertungen, P3-ezGear-06: ns.Stats.RatingPoints)
    local function AddChance(key, pct) AddStat(key, ns.Stats.RatingPoints(key, pct)) end
    local function Unrated(name, reason) ex.unrated[#ex.unrated + 1] = { name, reason } end
    -- Chancen und Prozent-Werte mit eigenem Gegenstandswert (Stats.RestKey; Paket 5: Tempo, Mana beim Zaubern …)
    local function Chance(e) return ns.Stats.RestKey(e) end
    local ins, outs = TradeParts(link, info)
    local V = ns.Value
    local meta = V and Own() and V.Meta(Weighting()) or nil

    -- Setboni: Werte der Stufen, die der Tausch an- bzw. ausschaltet; Prozent-Chancen zählen, der Rest „Nicht bewertet“
    local IS = Core.ItemSets
    if IS and type(IS.Delta) == "function" then
        local worn, inIds, outIds = {}, {}, {}
        for slot = 1, 19 do
            local id = Core.ItemID(EquippedLink(slot))
            if id then worn[#worn + 1] = id end
        end
        for _, p in ipairs(ins) do inIds[#inIds + 1] = Core.ItemID(p.link) end
        for _, p in ipairs(outs) do outIds[#outIds + 1] = Core.ItemID(p.link) end
        local d = IS.Delta(worn, outIds, inIds)
        if type(d) == "table" then
            for key, v in pairs(d.stats or {}) do AddStat(key, v) end
            local threshold = {}
            for _, list in ipairs({ d.gained or {}, d.lost or {} }) do
                for _, b in ipairs(list) do threshold[b.spell] = b.threshold end
            end
            for _, e in ipairs(d.rest or {}) do
                local key = Chance(e)
                local line = type(e) == "table" and e.key == "weaponSkill" and ns.Num(e.skill) or nil
                if line then
                    skillDelta[line] = (skillDelta[line] or 0) + (ns.Num(e.value) or 0)
                elseif key then
                    AddChance(key, e.value)
                else
                    Unrated(L.UNRATED_SET:format(threshold[e.spell] or 0), "EFFECT")
                end
            end
            for _, u in ipairs(d.unrated or {}) do
                Unrated(L.UNRATED_SET:format(ns.Num(u.threshold) or 0), u.reason == "proc" and "SET_PROC" or "EFFECT")
            end
            -- je Set und Stufe einmal (eine Stufe kann mehrere Boni haben)
            local changes, seen = {}, {}
            for set, c in pairs(d.sets or {}) do
                for _, b in ipairs(IS.Bonuses(set) or {}) do
                    local was, is = b.threshold <= c.before, b.threshold <= c.after
                    local id = tostring(set) .. ":" .. tostring(b.threshold)
                    if was ~= is and not seen[id] then
                        seen[id] = true
                        changes[#changes + 1] = { set = set, threshold = b.threshold, gained = is }
                    end
                end
            end
            table.sort(changes, function(a, b)
                if a.set ~= b.set then return a.set < b.set end
                return a.threshold < b.threshold
            end)
            for _, c in ipairs(changes) do c.name = SetName(c.set) end
            if #changes > 0 then ex.sets = changes end
        end
    end

    -- Verzauberung (und Sockel): die des Ersetzten geht verloren, die des neuen kommt mit
    local K = Core.Knowledge
    if K and type(K.EnchantStats) == "function" then
        local function Enchant(list, sign)
            local all, any = {}, false
            for _, p in ipairs(list) do
                local stats, other = K.EnchantStats(p.link, ns.Stats.EquipLoc(p.link))
                if type(stats) == "table" then
                    any = true
                    for key, v in pairs(stats) do
                        v = ns.Num(v)
                        if v then
                            -- Rüstung einer Verzauberung vervielfacht die Gestalt nicht (wie Value.ItemArmor, Annahme
                            -- BONUSARMOR; Review Paket 10) – sie zählt als Bonusrüstung, die Zeile nennt sie „Rüstung“
                            AddStat(key == "ARMOR" and "BONUSARMOR" or key, sign * v)
                            all[key] = (all[key] or 0) + v
                        end
                    end
                    local unknown = false
                    for key, v in pairs(type(other) == "table" and other or {}) do
                        v = ns.Num(v)
                        if v then
                            ex.other[key] = (ex.other[key] or 0) + sign * v
                            unknown = true
                        end
                    end
                    -- nicht lesbar: beim Ersetzten sagt es die Zeile „Verzauberung geht verloren (…)“, beim neuen Teil hier
                    if sign > 0 and next(stats) == nil and not unknown then Unrated(L.UNRATED_ENCHANT, "EFFECT") end
                end
            end
            return any and all or nil
        end
        ex.enchantLost = Enchant(outs, -1)
        ex.enchantNew = Enchant(ins, 1)
    end

    -- Anlegen-Effekte ohne Wert des Spiels: Chancen zählen schon in Stats.Read, der Rest steht unter „Nicht bewertet“
    for i, list in ipairs({ ins, outs }) do
        for _, p in ipairs(list) do
            local added, unreadable, name, covered, skills = ns.Stats.EquipEffects(p.link)
            if next(added) ~= nil or (covered or 0) > 0 then ex.assumed.EQUIP_EFFECT = true end
            if #unreadable > 0 then Unrated(L.UNRATED_EQUIP:format(name or "?"), "EFFECT") end
            for line, v in pairs(type(skills) == "table" and skills or {}) do
                skillDelta[line] = (skillDelta[line] or 0) + (i == 1 and v or -v)
            end
        end
    end

    -- Benutzen-, Auslöse- und Treffer-Effekte gemittelt
    local IE = Core.ItemEffects
    if IE and type(IE.Average) == "function" then
        local function Average(p, sign)
            -- je Gegenstand gemittelt (AveragedParts, auch für Score.Averaged)
            local a, stats, skills, unread = AveragedParts(p.link, meta)
            if not a then return end
            local id = Core.ItemID(p.link)
            for key, v in pairs(stats) do AddStat(key, sign * v) end
            for line, v in pairs(skills) do skillDelta[line] = (skillDelta[line] or 0) + sign * v end
            for _, spell in ipairs(unread) do Unrated(SpellLabel(spell), "EFFECT") end
            local dps, hps = ns.Num(a.dps) or 0, ns.Num(a.hps) or 0
            for _, u in ipairs(a.unrated or {}) do Unrated(SpellLabel(u.spell), UNRATED_REASON[u.reason] or "EFFECT") end
            local procs = false
            for _, e in ipairs(a.effects or {}) do
                if e.kind == "proc" or e.kind == "hit" then procs = true end
            end
            local fx = type(IE.Of) == "function" and IE.Of(id) or nil
            if (dps ~= 0 or hps ~= 0) and fx and (#fx.hit > 0 or #fx.equip > 0) then procs = true end
            if #(a.effects or {}) > 0 or dps ~= 0 or hps ~= 0 then ex.assumed.AVERAGE = true end
            if procs then ex.assumed.PROC_EVENTS = true end
            if dps ~= 0 or hps ~= 0 then ex.assumed.PROC_OWN = true end
        end
        for _, p in ipairs(ins) do Average(p, 1) end
        for _, p in ipairs(outs) do Average(p, -1) end
    end

    -- Waffenart-Talente: was je Hand mit der neuen Waffe gilt gegen die alte (Grundlage: meta.weaponTalents)
    local talents = meta and type(meta.weaponTalents) == "table" and meta.weaponTalents or nil
    if V and talents and #talents > 0 then
        local handOf = {}
        for hand, slot in pairs(V.WEAPON_SLOTS) do handOf[slot] = hand end
        local newBy, oldBy = {}, {}
        for _, p in ipairs(ins) do
            if handOf[p.slot] then newBy[handOf[p.slot]] = p.link end
        end
        for _, p in ipairs(outs) do
            if handOf[p.slot] then oldBy[handOf[p.slot]] = p.link end
        end
        for hand, key in pairs(WEAPON_KEY) do
            if newBy[hand] or oldBy[hand] then
                local fn = newBy[hand] and ns.Stats.Facts(newBy[hand]) or nil
                local fo = oldBy[hand] and ns.Stats.Facts(oldBy[hand]) or nil
                AddStat(key, V.WeaponPct(talents, fn, hand, "weaponDamage") - V.WeaponPct(talents, fo, hand, "weaponDamage"))
                if hand ~= "oh" then
                    for chance, item in pairs(ns.Stats.CHANCE_KEYS) do
                        AddChance(item, V.WeaponPct(talents, fn, hand, chance) - V.WeaponPct(talents, fo, hand, chance))
                    end
                end
                -- was ezGear nicht auswertet (andere Werte, fester Schaden, Chancen der Schildhand), aber der Tausch an-
                -- bzw. ausschaltet: „Nicht bewertet“ (Review Paket 10: nicht still weg)
                for _, e in ipairs(talents) do
                    if not V.WeaponRated(e, hand) and V.WeaponFits(e.weapons, fn, hand) ~= V.WeaponFits(e.weapons, fo, hand) then
                        Unrated(e.name or L.UNRATED_WEAPON_TALENT, "EFFECT")
                    end
                end
            end
        end
    end
    Score.SkillExtras(ex, ins, outs, skillDelta, meta, AddStat)
    return ex
end

--[[
    Waffenfertigkeit im Tausch (Paket 11, 01.12.2026; Probe A18; Nutzer: „Geübt zählen (Empfohlen)“): je Hand die
    Fehlchance mit Waffe und Bonus nach dem Tausch gegen jetzt (ezCore.WeaponSkill), als Prozentpunkte weniger Fehlchance
    (SKILLMH, SKILLOH, SKILLRANGED). Bonus = Zuschlag des Clients auf die Linie (C_SkillInfo modifier) und „+N <Waffenart>“
    der getauschten Teile und Setstufen (skillDelta). Die Fertigkeit gilt als geübt; der Rückstand der neuen Waffe steht nur
    als Zeile da (ex.skill) – auch für eine Hand, die jetzt leer ist (erster Bogen, erste Waffe für die Schildhand). Eine
    Hand, die der Tausch leert (Zweihänder statt zwei Waffen), zählt nicht. Nur für den angemeldeten Charakter: Die
    Fertigkeit eines Twinks kennt der Client nicht.
]]
local SKILL_HANDS = { { "mh", "main", "SKILLMH" }, { "oh", "off", "SKILLOH" }, { "ranged", "ranged", "SKILLRANGED" } }
function Score.SkillExtras(ex, ins, outs, skillDelta, meta, AddStat)
    local V, WS = ns.Value, Core.WeaponSkill
    if not (V and meta and WS and type(WS.Info) == "function") then return end
    if wearer and wearer.own ~= true then return end
    local level, attacker = ns.Num(meta.level), ns.Num(meta.attacker)
    local diff = level and attacker and math.max(0, math.min(3, attacker - level)) or 0
    local handOf, newBy, outBy = {}, {}, {}
    for hand, slot in pairs(V.WEAPON_SLOTS) do handOf[slot] = hand end
    for _, p in ipairs(ins or {}) do
        if handOf[p.slot] then newBy[handOf[p.slot]] = p.link end
    end
    for _, p in ipairs(outs or {}) do
        if handOf[p.slot] then outBy[handOf[p.slot]] = true end
    end
    for _, h in ipairs(SKILL_HANDS) do
        local hand, blizzHand, key = h[1], h[2], h[3]
        local oldLine = WS.HandLine(blizzHand)
        local newLine = oldLine
        -- ein Druide in Gestalt behält die Fertigkeit der Gestalt
        if newBy[hand] and oldLine ~= WS.FERAL then newLine = WS.Line(Core.ItemClass(newBy[hand])) end
        -- die Hand wird leer (Zweihänder statt zwei Waffen): kein Wert für sie
        if outBy[hand] and not newBy[hand] then newLine = nil end
        local old, new = oldLine and WS.Info(oldLine), newLine and WS.Info(newLine)
        local gap = new and WS.Gap(diff, new.mod + (skillDelta[newLine] or 0))
        if old and new then
            local mOld, gridOld = WS.MissMelee(WS.Gap(diff, old.mod))
            local mNew, gridNew = WS.MissMelee(gap)
            if mOld ~= mNew then
                AddStat(key, mOld - mNew)
                if not (gridOld and gridNew) then ex.assumed.SKILL_GAP = true end
            end
        end
        -- Rückstand der neuen Waffe zur vollen Fertigkeit: nur als Zeile (auch, wenn die Hand jetzt leer ist)
        if new and newBy[hand] and new.rank < new.max then
            local extra = WS.MissMelee(gap + new.max - new.rank) - WS.MissMelee(gap)
            if extra >= V.SKILL_NOTE_MIN then
                ex.skill = ex.skill or {}
                ex.skill[#ex.skill + 1] = { name = new.name, rank = new.rank, max = new.max, extra = extra }
            end
        end
    end
end

-- Zeilen zu den Gegenstandswirkungen eines Vergleichs → „Setbonus: …“ | nil, „Verzauberung geht verloren: …“ | nil,
-- „Verzauberung kommt mit: …“ | nil (Paket 10; info.extras aus Score.Compare), „Waffenfertigkeit …: bis geübt …“ | nil
-- (Paket 11)
function Score.ExtrasText(info)
    local ex = info and info.extras
    if type(ex) ~= "table" then return nil end
    local set
    if ex.sets then
        local parts = {}
        for i, c in ipairs(ex.sets) do
            parts[i] = (c.gained and L.SET_GAINED or L.SET_LOST):format(c.name or L.SET_UNNAMED, c.threshold)
        end
        set = L.TIP_SET:format(table.concat(parts, ", "))
    end
    local function List(stats)
        local keys = {}
        for key in pairs(stats) do keys[#keys + 1] = key end
        table.sort(keys)
        local out = {}
        for i, key in ipairs(keys) do
            local v = math.abs(stats[key])
            out[i] = L.TIP_TRADE_VALUE:format(ns.Stats.Name(key), Core.Decimal(v, math.abs(v - math.floor(v + 0.5)) > 0.05 and 1 or 0))
        end
        return table.concat(out, ", ")
    end
    local lost, gained
    if ex.enchantLost then
        lost = next(ex.enchantLost) and L.TIP_ENCHANT_LOST:format(List(ex.enchantLost)) or L.TIP_ENCHANT_LOST_PLAIN
    end
    if ex.enchantNew and next(ex.enchantNew) then gained = L.TIP_ENCHANT_GAINED:format(List(ex.enchantNew)) end
    -- Waffenfertigkeit der neuen Waffe noch nicht geübt (Paket 11): zählt nicht in der Zahl, nur diese Zeile
    local skill
    if ex.skill then
        local parts = {}
        for i, s in ipairs(ex.skill) do
            parts[i] = L.TIP_SKILL:format(s.name or L.SKILL_UNNAMED, s.rank, s.max, Core.Decimal(s.extra, 1))
        end
        skill = table.concat(parts, "; ")
    end
    return set, lost, gained, skill
end

-- Unterschied aller Werte zwischen dem Gegenstand (samt Gegenstück) und dem Ersetzten → { [Schlüssel] = neu − alt } | nil,
-- genau wie info.delta: Waffenschaden in der Schildhand nach Score.OffhandShare (halb, mit Talent mehr); schlägt beim Paar das Gegenstück allein schon den
-- Zweihänder (info.floor), zählt nur der Gegenstand selbst (Review 29.11.2026). Zweiter Wert (Paket 8): Werte, die der
-- Client nennt, ezCore aber nicht kennt (Knowledge otherStats) → { [Name des Clients] = neu − alt } für „Nicht bewertet“
local function Diff(link, info)
    local diff, other = {}, {}
    local ins, outs = TradeParts(link, info)
    local share = Score.OffhandShare()   -- wie der Paarwert (Review Paket 5)
    local function Add(itemLink, sign, inOff)
        local stats, facts = ns.Stats.Read(itemLink)
        if type(stats) ~= "table" then return false end
        for key, value in pairs(stats) do
            if inOff and key == "MELEEDPS" then value = value * share end
            diff[key] = (diff[key] or 0) + sign * value
        end
        local unknown = type(facts) == "table" and facts.otherStats or nil
        for key, value in pairs(type(unknown) == "table" and unknown or {}) do
            value = ns.Num(value)
            if value then other[key] = (other[key] or 0) + sign * value end
        end
        return true
    end
    for _, p in ipairs(ins) do
        if not Add(p.link, 1, p.slot == SLOT.OFFHAND) then return nil end
    end
    for _, p in ipairs(outs) do
        if not Add(p.link, -1, p.slot == SLOT.OFFHAND) then return nil end
    end
    -- Gegenstandswirkungen (Paket 10): ihre Werte zählen mit, unbekannte Werte der Verzauberung unter „Nicht bewertet“
    local ex = info.extras or Score.Extras(link, info)
    if ex then
        for key, v in pairs(ex.stats) do diff[key] = (diff[key] or 0) + v end
        for key, v in pairs(ex.other) do other[key] = (other[key] or 0) + v end
    end
    return diff, other, ex
end

-- Wirkung des Tauschs aus den eigenen Gewichten (Value.EffectOf über Diff) → effect, order, total | nil (ohne eigene
-- Gewichte, für Twinks, ohne Ersetztes oder solange Daten fehlen); die Summe ist info.delta
function Score.EffectOf(link, info)
    if not (info and info.replaced) or wearer or not ns.Value then return nil end
    local meta = ns.Value.Meta(Weighting())
    local diff = meta and Diff(link, info)
    if not diff then return nil end
    return ns.Value.EffectOf(diff, meta)
end

-- Was der Tausch ändert und nicht in die Zahl eingeht (Value.Unrated, Paket 8) → „Nicht bewertet: …“ | nil, „Ohne
-- Wirkung: …“ | nil; nil ohne eigene Gewichte, für Twinks, ohne Ersetztes oder solange Daten fehlen
function Score.UnratedText(link, info)
    if not (info and info.replaced) or wearer or not ns.Value then return nil end
    local meta = ns.Value.Meta(Weighting())
    if not meta then return nil end
    local diff, other, ex = Diff(link, info)
    if not diff then return nil end
    return ns.Value.Unrated(diff, meta, other, ex and ex.unrated)
end

-- Umschalt-Zeile zur Wirkung: Gewichtung, Leveln, Grundlage und Annahmen (Value.SourceText); nil ohne eigene Gewichte
function Score.EffectSourceText(info)
    if not (info and info.unit == "own") or wearer then return nil end
    return ns.Value.SourceText(ns.Value.Meta(Weighting()), info.assumed)
end

-- Dasselbe als Zeilen für den ausführlichen Tooltip (Value.SourceLines) → { Zeile … } | nil
function Score.EffectSourceLines(info)
    if not (info and info.unit == "own") or wearer then return nil end
    return ns.Value.SourceLines(ns.Value.Meta(Weighting()), info.assumed)
end

-- Was der Tausch beim Spieler ausmacht, aus Werten des Clients (Level.EffectOf): „Für dich: Gesundheit −8,8 %, erlittener
-- Nahkampfschaden −2,3 %, eigener Nahkampfschaden +2,9 %“; nil, wenn nichts oder nicht lesbar
local EFFECT_ORDER = { "health", "taken", "dealt" }
function Score.EffectText(link, info)
    if not (info and info.replaced) or wearer then return nil end
    -- Gewichte aus der Wirkung auf dich: genau die Bestandteile, die ins Urteil gehen (Value.EffectOf), auch bei Waffen
    local meta = ns.Value and ns.Value.Meta(Weighting())
    if meta then
        local effect, order = Score.EffectOf(link, info)
        if not effect or #order == 0 then return nil end
        local parts = {}
        for _, comp in ipairs(order) do
            parts[#parts + 1] = ns.Value.Label(comp, meta.solo):format(Score.Signed(effect[comp]))
        end
        return L.TIP_EFFECT:format(table.concat(parts, ", "))
    end
    local new, old = Sums(link, info.replaced, info.mate)
    if not new then return nil end
    local diff = {}
    for _, key in ipairs({ "STAMINA", "ARMOR", "STRENGTH", "AGILITY", "AP" }) do diff[key] = (new[key] or 0) - (old[key] or 0) end
    -- bei Waffen zählt der Waffenschaden, nicht nur die Angriffskraft: den zeigt Blizzards Tooltip
    local weapon = info.slot == SLOT.MAINHAND or info.slot == SLOT.OFFHAND
    local effect = Level.EffectOf(diff, not weapon and Melee())
    if not effect then return nil end
    local parts = {}
    for _, key in ipairs(EFFECT_ORDER) do
        local value = effect[key]
        if value then parts[#parts + 1] = L["EFFECT_" .. key]:format(Score.Signed(value)) end
    end
    return L.TIP_EFFECT:format(table.concat(parts, ", "))
end

-- Kurze Wirkung für den Tooltip ohne Umschalt (Entscheidung des Nutzers vom 01.12.2026: „die zwei bis drei größten
-- Wirkungen in Alltagsworten“): „Gesundheit −6 % · erlittener Schaden −2 % · dein Schaden +14 %“ – höchstens
-- Score.BRIEF_MAX Teile, geordnet nach ihrem Anteil an der Zahl (Wirkung × Gewicht der Priorität), ganze Prozent;
-- was auf null rundet, fällt weg. nil ohne Wirkung. Alles genau steht mit Umschalt in „Für dich: …“ (Score.EffectText).
Score.BRIEF_MAX = 3
-- Ohne Gewichtung mit Gewichten (Level.EffectOf) zählt nur der Nahkampf: „taken“ ist dort erlittener Nahkampfschaden,
-- „dealt“ eigener Nahkampfschaden (wie EFFECT_taken/EFFECT_dealt); mit Gewichten ist „taken“ aller erlittene Schaden.
local BRIEF_LEVEL = { taken = "takenMelee", dealt = "melee" }
function Score.BriefLabel(comp, solo)
    local text = L["BRIEF_" .. tostring(comp)]
    if text then return text end
    return ns.Value and ns.Value.Label(comp, solo) or L["EFFECT_" .. tostring(comp)] or (tostring(comp) .. " %s")
end

function Score.EffectBrief(link, info)
    if not (info and info.replaced) or wearer then return nil end
    local list = {}
    local meta = ns.Value and ns.Value.Meta(Weighting())
    if meta then
        local effect, order = Score.EffectOf(link, info)
        if not effect then return nil end
        local goals = type(meta.goals) == "table" and meta.goals or {}
        for _, comp in ipairs(order) do
            local v = ns.Num(effect[comp])
            if v then list[#list + 1] = { comp = comp, value = v, weight = math.abs(v * (ns.Num(goals[comp]) or 1)) } end
        end
    else
        local new, old = Sums(link, info.replaced, info.mate)
        if not new then return nil end
        local diff = {}
        for _, key in ipairs({ "STAMINA", "ARMOR", "STRENGTH", "AGILITY", "AP" }) do diff[key] = (new[key] or 0) - (old[key] or 0) end
        local weapon = info.slot == SLOT.MAINHAND or info.slot == SLOT.OFFHAND
        local effect = Level.EffectOf(diff, not weapon and Melee())
        if not effect then return nil end
        for _, key in ipairs(EFFECT_ORDER) do
            local v = ns.Num(effect[key])
            if v then list[#list + 1] = { comp = BRIEF_LEVEL[key] or key, value = v, weight = math.abs(v) } end
        end
    end
    table.sort(list, function(a, b)
        if a.weight ~= b.weight then return a.weight > b.weight end
        return a.comp < b.comp
    end)
    local parts = {}
    for _, e in ipairs(list) do
        if #parts >= Score.BRIEF_MAX then break end
        local whole = math.floor(math.abs(e.value) + 0.5)
        if whole >= 1 then
            parts[#parts + 1] = Score.BriefLabel(e.comp, meta and meta.solo):format(Score.Signed(e.value < 0 and -whole or whole))
        end
    end
    if #parts == 0 then return nil end
    return table.concat(parts, " · ")
end

-- Kurze Zusätze zu den Gegenstandswirkungen für dieselbe Zeile → { Text … } (leer ohne): „Setbonus (3) dazu“,
-- „Verzauberung weg“, „mit Verzauberung“, „Waffenfertigkeit noch niedrig“ (Score.ExtrasText sagt es genau)
function Score.ExtrasBrief(info)
    local ex = info and info.extras
    local out = {}
    if type(ex) ~= "table" then return out end
    for _, c in ipairs(ex.sets or {}) do
        out[#out + 1] = (c.gained and L.BRIEF_SET_GAINED or L.BRIEF_SET_LOST):format(c.threshold or 0)
    end
    if ex.enchantLost then out[#out + 1] = L.BRIEF_ENCHANT_LOST end
    if ex.enchantNew and next(ex.enchantNew) then out[#out + 1] = L.BRIEF_ENCHANT_GAINED end
    if ex.skill and #ex.skill > 0 then out[#out + 1] = L.BRIEF_SKILL end
    return out
end

-- „+3,4 %“, „−3,4 %“ (ganze Zahlen ohne Nachkommastelle)
function Score.Signed(value)
    local text = Core.Decimal(math.abs(value), math.abs(value) % 1 == 0 and 0 or 1)
    return (value < 0 and L.PERCENT_MINUS or L.PERCENT_PLUS):format(text)
end

-- Schlechter, obwohl ein gezählter Wert steigt: „Mehr: Schaden pro Sekunde (Distanz) 3,2 · Weniger: Ausdauer 4“ –
-- höchstens Score.TRADE_MAX Werte je Seite, der gewichtigste zuerst; sonst nil.
Score.TRADE_MAX = 2
function Score.TradeText(link, info)
    local kind = Score.Verdict(info)
    if (kind ~= "worse" and kind ~= "armor") or not info.replaced then return nil end
    local more, less = Score.Trade(link, info.replaced, info.mate)
    if not more or #more == 0 or #less == 0 then return nil end
    local function List(list)
        local out = {}
        for i = 1, math.min(#list, Score.TRADE_MAX) do
            local diff = math.abs(list[i].diff)
            local digits = math.abs(diff - math.floor(diff + 0.5)) > 0.05 and 1 or 0
            out[i] = L.TIP_TRADE_VALUE:format(ns.Stats.Name(list[i].key), Core.Decimal(diff, digits))
        end
        return table.concat(out, ", ")
    end
    return L.TIP_TRADE:format(List(more), List(less))
end

-- Text zum Stand „far“ (Score.Ahead): „Kein Vergleich – mehr als 5 Stufen voraus“; ohne Vorausschau (0) „Kein
-- Vergleich – jetzt nicht tragbar“. Die Stufe selbst nennen Blizzard und das Item-Wissen (GEAR-01: nichts doppelt).
function Score.FarText()
    local ahead = Score.Ahead()
    if ahead <= 0 then return L.TIP_FAR_NOW end
    return Core.Plural(ahead, L.TIP_FAR_ONE, L.TIP_FAR)
end

DescribeBase = function(info, short)
    local kind = Score.Verdict(info)
    if kind == nil or kind == "equipped" then return nil end
    local label = short and ns.Weights.ShortLabel() or ns.Weights.Label()
    if kind == "pending" then return L.TIP_PENDING, false, kind end
    if kind == "far" then return Score.FarText(), false, kind end
    if kind == "unusable" then
        if info.armorType then return L.TIP_UNUSABLE_TYPE:format(info.armorType), false, kind end
        return L.TIP_UNUSABLE, false, kind
    end
    if kind == "nostats" then return L.TIP_NOSTATS:format(label), false, kind end
    -- jetzt nicht anlegbar (Stufe oder Fertigkeit fehlt): nie „für dich“ ohne „sobald tragbar“ (Spieltest 15.12.2026)
    local later = info.learn ~= nil or info.usableFrom ~= nil
    if info.empty then return (later and L.TIP_EMPTY_LATER or L.TIP_EMPTY):format(label), true, kind end
    -- (mit info.falls zählen die Effekte: dann die Zahl wie bei jedem schlechteren Teil)
    if info.score <= 0 and not info.rises and not info.falls then return L.TIP_NOSTATS_WORSE:format(label), false, kind end
    local better, worse, same = L.TIP_BETTER, L.TIP_WORSE, L.TIP_SAME
    if short then better, worse, same = L.TIP_SHORT, L.TIP_SHORT, L.TIP_SAME_SHORT end
    if later then
        better, worse, same = L.TIP_LATER, L.TIP_LATER, L.TIP_SAME_LATER
        if short then better, worse, same = L.TIP_LATER_SHORT, L.TIP_LATER_SHORT, L.TIP_SAME_LATER_SHORT end
    end
    if info.percent > 0 then return better:format(Score.Signed(info.share), label), kind == "better", kind end
    if info.percent < 0 then return worse:format(Score.Signed(info.share), label), false, kind end
    return same:format(label), false, kind
end

---------------------------------------------------------------------------
-- Schnittstelle für die anderen Module (ezCore.API("ezGear")); je Schlüssel unten beschrieben
---------------------------------------------------------------------------

-- Stände, die unvollständiges Item-Wissen (info.provisional) noch zum Pfeil wenden kann
local OPEN_KINDS = { worse = true, same = true, nostats = true, armor = true }

-- Lohnt sich ein Gegenstand (grüner oder gelber Pfeil)? → true/false, nil = Daten laden noch bzw. das Item-Wissen ist
-- unvollständig. upTo wie bei Score.Compare (nil: die Grenze des gelben Pfeils); protect = true: auch „Rüstungsart
-- zuerst“ (wegen der Regel kein Pfeil, weggeworfen wird es deshalb nicht). Gemeinsam für WorthKeeping und WorthShowing
local function Worth(link, upTo, protect)
    local info = Score.Compare(link, upTo)
    local kind = Score.Verdict(info)
    if kind == "pending" or (info and info.mateOpen and not Score.Keeps(kind)) then return nil end
    if info and info.provisional and OPEN_KINDS[kind] then return nil end
    return Score.Keeps(kind) or (protect == true and kind == "armor")
end

ns.API = {
    Score = function(link) return Score.Of(link) end,
    Compare = function(link) return Score.Compare(link) end,
    -- true/false (nil = Daten laden noch), Prozent-Gewinn an diesem Platz (info.share: gemessen an allem Angelegten), info wie Compare
    IsUpgrade = function(link)
        local up, info = Score.IsUpgrade(link)
        return up, info and info.percent or nil, info
    end,
    BestOf = function(links, counts) return Score.BestOf(links, counts) end,
    BestRewardIndex = function() return Score.BestRewardIndex() end,
    Describe = function(link) return Score.Describe(Score.Compare(link)) end,
    -- Stand eines Gegenstands (siehe Score.Verdict; "learn" = besser, sobald gelernt, "level" = besser, sobald die Stufe
    -- reicht – beide kein Upgrade für IsUpgrade), Text wie im Tooltip, info wie Compare (info.learn: Weg laut
    -- ezCore.Proficiency.Way, info.usableFrom: ab dieser Stufe)
    Status = function(link)
        local info = Score.Compare(link)
        local text = Score.Describe(info)
        return Score.Verdict(info), text, info
    end,
    -- Stand mit grünem oder gelbem Pfeil? (Stände aus Status)
    Keeps = function(kind) return Score.Keeps(kind) end,
    -- true/false (nil = Daten laden noch): besser als das Angelegte – jetzt oder sobald gelernt bzw. die Stufe reicht. Wer
    -- etwas zum Wegwerfen oder Zerlegen vorschlägt, fragt das. nil auch, solange das Item-Wissen unvollständig ist
    -- (info.provisional) oder Daten möglicher Gegenstücke laden (eine Schildhand gegen einen angelegten Zweihänder steht
    -- bis dahin als „schlechter“ da). Ohne die Grenze des gelben Pfeils (upTo math.huge, Stand „far“ nie): Ein Teil, das
    -- erst in vielen Stufen tragbar ist und dann besser wäre, bleibt wie vor dem 15.12.2026 vor Verkaufen, Plunder,
    -- „Platz schaffen“ und Zerlegen geschützt – Verkaufen und Entzaubern lassen sich nicht zurücknehmen (Review vom
    -- 15.12.2026; ob es so bleibt, entscheidet der Nutzer). „Rüstungsart zuerst“ zählt mit. Nutzer: ezBag („Platz
    -- schaffen“), ezCore (Plunder, ezCore.GearProtects), ezCraft (Entzaubern, Zerlegen) – nicht Filter, die den Pfeil
    -- versprechen (dafür WorthShowing)
    WorthKeeping = function(link) return Worth(link, math.huge, true) end,
    -- true/false (nil = Daten laden noch): grüner oder gelber Pfeil an genau diesem Gegenstand – mit der Grenze des gelben
    -- Pfeils (Stand „far“ nein) und ohne „Rüstungsart zuerst“ (kein Pfeil); dieselbe Regel wie Status + Keeps in
    -- ezAuctions „Nur Verbesserungen“. Für ezMerchants Filter „Nur Verbesserungen“ (Review vom 15.12.2026: mit
    -- WorthKeeping stand dort für einen Jäger der Stufe 11 Kette ab 40 als Verbesserung, am Warenplatz ohne Pfeil)
    WorthShowing = function(link) return Worth(link, nil, false) end,
    -- true/false (nil = Daten laden noch): schlechter als das Angelegte (roter Pfeil; tragbar oder es fehlt nur die Stufe
    -- bzw. die Fertigkeit)
    IsDowngrade = function(link)
        local down, info = Score.IsDowngrade(link)
        return down, info and info.percent or nil, info
    end,
    ScaleName = function() return ns.Weights.Label() end,
    -- Gewichtung „Automatisch“ gewählt (dann nimmt ezGear ezTalents Zielverteilung, wenn es eine gibt)? Für ezTalents
    -- Marke „gilt für ezGear“ (02.12.2026) → true | false
    WeightsAuto = function() return ns.Weights.Choice() == "auto" end,
    -- grüner Pfeil, wenn besser; gelber, wenn besser, sobald die Stufe reicht bzw. die Waffen- oder Rüstungsart gelernt
    -- ist; roter Pfeil nach unten, wenn schlechter (Schalter „Roter Pfeil“); link = nil leert
    SetUpgradeIcon = function(button, link) return ns.Marks and ns.Marks.SetUpgrade(button, link) end,
    -- graues Zeichen zu einem Stand ohne Pfeil (Marks.STATUS_SIGNS), sonst nil – damit die Listen anderer Module (ezAuction,
    -- ezCraft) für jede Ausrüstung etwas zeigen; kind = Stand von Status (nil: dieser Platz wird nicht bewertet)
    StatusSign = function(kind) return ns.Marks and ns.Marks.StatusSign(kind) or nil end,
    SetValueIcon = function(button, shown) return ns.Marks and ns.Marks.SetValue(button, shown) end,

    -- Ausrüstungssets (Sets.lua, Swap.lua; Blizzards Ausrüstungsmanager). Angelegt wird nur außerhalb des Kampfes –
    -- im Kampf merkt ezGear den Auftrag vor und holt ihn gleich nach dem Kampf nach (ezCore.AfterCombat).
    -- Sets() → { { id, name, icon, equipped }, … } nach Name (leer ohne Ausrüstungsmanager)
    Sets = function() return ns.Sets.List() end,
    -- SetItems(Name oder ID) → { [Inventarplatz] = itemID } der Plätze, die das Set belegt; nil = kein solches Set
    -- (ein gesperrter Wert wird nicht verglichen: nil)
    SetItems = function(set)
        if ns.IsSecret(set) then return nil end
        local id = set
        if type(set) == "string" then id = ns.Sets.IDByName(set) end
        if ns.IsSecret(id) or type(id) ~= "number" then return nil end
        return ns.Sets.Items(id)
    end,
    -- EquipSet(Name) → true (angelegt) | true, "combat" (vorgemerkt) | false, "unknown" (kein Set dieses Namens)
    EquipSet = function(name) return ns.EquipSetByName(name) end,
    -- Angelausrüstung an/aus (wie der Knopf im Menü „Sets“) →
    -- true, "on" | true, "off" | true, "combat" (vorgemerkt) | false, "noset" (kein Angel-Set gewählt)
    ToggleFishing = function() return ns.ToggleFishing() end,
}

-- /ezgear test [Link]: Vergleich im Chat (ohne Link: alle angelegten Plätze mit Wert)
function ns.PrintCompare(link)
    if link == "" then link = nil end
    if link then
        local info = Score.Compare(link)
        if not info then ns.Print(L.CMD_NO_GEAR) return end
        if info.pending then ns.Print(L.CMD_PENDING) return end
        local text = Score.Describe(info)
        ns.Print(text and ("%s %s"):format(link, text) or L.CMD_NO_VERDICT)
        return
    end
    ns.Print(L.CMD_SCORES:format(ns.Weights.Label()))
    for slot = 1, 18 do
        local equipped = EquippedLink(slot)
        if equipped then ns.Print(("  %s  %s"):format(equipped, tostring(Score.Of(equipped) or "?"))) end
    end
end
