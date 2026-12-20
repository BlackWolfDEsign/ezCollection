local _, ns = ...
local Spells = ezCore.Spells

-- Zauber-Wissen kommt aus ezCore (ezCore.Spells, Daten in ezCore/SpellData.lua): Ersatznamen, welche Fähigkeit
-- jeder Klasse wofür zählt (reactive, interrupt, finisher, nextSwing), Hinrichten-Zauber, Zauberzeit, Nutzbarkeit,
-- Abklingzeit. Verglichen wird nach Namen, damit jeder Rang zählt. Hier stehen nur die Kurzformen, die ezCombat
-- überall nutzt, und der Vermerk gesperrter Abklingzeiten für /ezk status – keine eigenen Daten.

-- Name eines Zaubers im Client, sonst der Ersatzname in der Sprache des Clients (nur der Name).
function ns.SpellName(id)
    return (Spells.Name(id))
end

-- Namen der Fähigkeiten einer Art für die eigene Klasse: { [Name] = spellID }.
function ns.ClassSpellNames(kind)
    return Spells.ClassSpellNames(kind, ns.playerClass)
end

-- Zauberzeit in Sekunden (für „rechtzeitig neu setzen“), 0 wenn unbekannt oder sofort.
ns.CastTime = Spells.CastTime

-- Nutzbar? Zweiter Wert: nur die Kraft (Wut, Energie, Mana) fehlt – die Gelegenheit ist aber da.
ns.SpellUsable = Spells.Usable

-- Längste globale Abklingzeit: Was nicht länger dauert, ist keine „echte“ Abklingzeit (ezCore.Spells.GCD_MAX).
ns.GCD_MAX = Spells.GCD_MAX

-- Art einer Abklingzeit: "none" (keine), "gcd" (nur die globale), "real" (echte Abklingzeit) oder nil (unbekannt).
-- Zuerst Start und Dauer, sonst die nie gesperrten Felder isActive und isOnGCD. Weiterleitung an
-- ezCore.Spells.CooldownKind (seit ezCore 1.8.0; die Regel stand vorher hier).
function ns.CooldownKind(info, start, duration)
    return Spells.CooldownKind(info, start, duration)
end

-- Läuft eine echte Abklingzeit (länger als die globale)? nil, wenn das Spiel es gerade nicht verrät.
-- Sind Start und Dauer gesperrt, entscheidet ezCore über isActive und isOnGCD (nie gesperrt); ezCombat vermerkt
-- die Sperre für /ezk status.
function ns.OnCooldown(spell)
    local onCooldown, why = Spells.OnCooldown(spell)
    if why == "secret" then ns.NoteSecret("cooldown") end
    return onCooldown
end

-- Start und Dauer der Abklingzeit, wenn das Spiel sie offen nennt (sonst nil, nil) – nur gelesen, nie verglichen,
-- solange gesperrt (Leitlinie 6).
function ns.CooldownTimes(spell)
    if ns.IsSecret(spell) or spell == nil then return nil, nil end   -- IsSecret zuerst (T3-6)
    -- gelesen über ezCores Spells.ReadCooldown (SSOT, Paket ezcombat/rotation-recherche vom 20.11.2026)
    local _, start, duration = Spells.ReadCooldown(spell)
    return start, duration
end

-- Geteilte Abklingzeiten (Welle 26, Folge-Paket F10 aus docs/wago-tools.md; Paket modul/ezcombat-kategorien): Zauber
-- derselben Kategorie laut Client-Tabellen (ezCore.Spells.SharedCooldown, z. B. die Schocks des Schamanen, die Fallen
-- des Jägers, Eislanze und Feuerschlag auf Forever). Ränge desselben Zaubers zählen nicht – deren Abklingzeit meldet das
-- Spiel schon über den Namen; ohne all nur Zauber, die der Spieler kennt (eine Kategorie mischt Klassen, etwa
-- Feuerschlag, Exorzismus und Gedankenschlag mit den Schocks). Dazu Kopplungen aus Hotfixes, die die Tabellen noch
-- nicht führen (ns.SHARED_COOLDOWN_HOTFIXES unten). spell: Zauber-ID oder Name eines gelernten Zaubers.
-- → { { id, name, hotfix } … } nach ID, je Name einmal (leer, wenn keiner); hotfix = Eintrag, wenn laut Hotfix gekoppelt
local function SpellIDOf(spell)
    if type(spell) == "number" then return spell end
    if type(spell) ~= "string" or ns.IsSecret(spell) then return nil end
    local known = Spells.Known(spell)
    if known and known.maxID then return known.maxID end
    local info = C_Spell and C_Spell.GetSpellInfo and C_Spell.GetSpellInfo(spell)
    local id = type(info) == "table" and ns.Num(info.spellID) or nil
    return id
end
-- auch für die Schule eines eigenen Zaubers (RotationState, State.SpellSchool)
ns.SpellIDOf = SpellIDOf

-- Eigene Abklingzeit eines Zaubers für den Rotations-Motor (Welle 27, Paket modul/ezcombat-abklingzeit): die Antwort des
-- Spiels, und wo sie fehlt, die mitgezählte (ns.RotationState.Cooldown – Regeln dort). spell: Zauber-ID (oder Name);
-- name: sein Name (sonst aus der ID). → "ready" | "running" | nil (unbekannt), Restzeit oder nil, Quelle, gezählt (true,
-- wenn die Antwort auf den eigenen Zaubern beruht)
-- Gesamtreview 18.11.2026 (T8-9): reads (optional) ist der Merkzettel einer Bewertung (ctx.cooldownReads in
-- Rotation.lua): Die Antwort des Spiels (ns.OnCooldown, ns.CooldownTimes – je ein C_Spell.GetSpellCooldown) wird dann je
-- Zauber einmal je Bewertung gelesen; vorher las eine Bewertung sie zwei- bis dreimal je Zauber. Die eigene Rechnung
-- (RotationState) läuft weiter bei jedem Aufruf. Ohne reads wird wie bisher frisch gelesen.
local function GameCooldown(name, reads)
    local read = reads and reads[name]
    if read then return read.running, read.start, read.duration end
    local running = ns.OnCooldown(name)
    local start, duration = ns.CooldownTimes(name)
    if reads then reads[name] = { running = running, start = start, duration = duration } end
    return running, start, duration
end

function ns.CooldownState(spell, name, now, reads)
    name = name or (type(spell) == "string" and spell) or (type(spell) == "number" and ns.SpellName(spell)) or nil
    if not name then return nil, nil, "unknown", false end
    if type(reads) ~= "table" then reads = nil end
    local running, start, duration = GameCooldown(name, reads)
    local State = ns.RotationState
    if not (State and State.Cooldown) then
        if running == nil then return nil, nil, "unknown", false end
        return running and "running" or "ready", nil, "game", false
    end
    local state, left, source = State.Cooldown(name, SpellIDOf(spell), running, start,
        duration, now)
    return state, left, source, State.CooldownCounted(source)
end

-- Geteilte Abklingzeiten aus Hotfixes, die die Client-Tabellen des Builds noch nicht führen (Leitlinie 12;
-- Entscheidung des Nutzers vom 05.12.2026: Handrotationen nach dem Hotfix-Text, bis ein Build ihn führt). Quelle:
-- Blizzards Hotfix-Sammelthread https://us.forums.blizzard.com/en/wow/t/2403040. Je Eintrag [Zauber-ID] = { with =
-- Zauber-ID, deren Kategorie der Zauber laut Hotfix teilt (mit allen Zaubern dieser Kategorie), build = Build der
-- Client-Tabellen (ezCore/Wissen/Client/Categories.lua), der die Kopplung noch nicht führt – nur dort gilt der Eintrag,
-- date = Tag des Eintrags im Thread }. Jeder Eintrag ist einzeln streichbar. Tests/rotation_hotfix.lua meldet rot,
-- sobald die Kategorien von einem anderen Build stammen (dann gegen die neuen Tabellen prüfen: führen sie die
-- Kopplung, den Eintrag streichen, sonst build nachziehen) oder die Tabellen die Kopplung selbst führen. Gelesen wird
-- der Eintrag nur hier (ns.SpellCategory, ns.SharedCooldownSpells) – dort, wo ezCombat die geteilten Abklingzeiten
-- liest; Motor, Mitzählen, Tooltip und Daten-Lint fragen diese beiden. Die Rotations-Simulation (tools/rotation_sim.lua)
-- liest die Kategorien selbst und kennt die Einträge nicht; keine berechnete Rotation enthält einen ihrer Zauber.
-- Build-Wechsel 1.60.1.71309 » 1.60.1.71427 (14.12.2026): Strider Kick 1317257 steht seit 71346 in Kategorie 2 wie Aimed
-- Shot und Multi-Shot (Hotfix vom 04.12.2026) – der Eintrag ist gestrichen (docs/build-71427.md).
ns.SHARED_COOLDOWN_HOTFIXES = {}
-- Zauber, die die Spielprüfung „geteilt“ auch ohne Eintrag zeigt (Kopplung jetzt laut Tabellen): Strider Kick – wie lange
-- der Tritt die Schüsse sperrt, sagt nur das Spiel (offene Frage in docs/roadmap/ezTalent.md). Nur für die Spielprüfung.
ns.SHARED_COOLDOWN_WATCH = { 1317257 }

local function CategoryBuild()
    local CD = ezCore.ClientData
    return CD and CD.Build and CD.Build("categories") or nil
end

local function TableCategory(id)
    local CD = ezCore.ClientData
    local cat = CD and CD.Category and CD.Category(id)
    if type(cat) == "number" and cat ~= 0 then return cat end
    return nil
end

-- Eintrag einer Hotfix-Liste für diesen Zauber (dieselbe ID oder derselbe Name – jeder Rang), solange die Tabelle vom
-- Build des Eintrags stammt (build) → Zauber-ID des Eintrags, Eintrag; sonst nil
local function EntryOf(list, build, id)
    if not build or type(list) ~= "table" then return nil end
    local own
    for spell, entry in pairs(list) do
        if type(entry) == "table" and entry.build == build then
            if spell == id then return spell, entry end
            own = own or ns.SpellName(id) or false
            if own and own == ns.SpellName(spell) then return spell, entry end
        end
    end
    return nil
end

-- Eintrag aus ns.SHARED_COOLDOWN_HOTFIXES für diesen Zauber, solange die Kategorien vom Build des Eintrags stammen
local function HotfixOf(id)
    return EntryOf(ns.SHARED_COOLDOWN_HOTFIXES, CategoryBuild(), id)
end

-- Eigene Abklingzeiten aus Hotfixes, die die Client-Tabellen des Builds noch nicht führen (Leitlinie 12; dieselbe
-- Entscheidung und Quelle wie oben). Je Eintrag [Zauber-ID] = { seconds = Dauer laut Hotfix, build = Build der
-- Abklingzeit-Tabelle (ezCore/Wissen/Client/Cooldowns.lua), die sie noch nicht führt – nur dort gilt der Eintrag,
-- date = Tag des Eintrags im Thread }. Jeder Eintrag ist einzeln streichbar. Gelesen nur in ns.CooldownHotfix, und
-- das nur aus State.CooldownSeconds (RotationState.lua), der Dauer, mit der ezCombat eine gesperrte Abklingzeit
-- mitzählt: erst, wenn weder die offen gelesene Dauer noch der Client (GetSpellBaseCooldown, nennt er mehr als 0, gilt
-- er – der Hotfix kann im Zwischenspeicher des Clients stehen) noch die Tabelle eine eigene Abklingzeit nennen. Ohne
-- den Eintrag hieße das „keine eigene Abklingzeit“, und mit „Mitzählen“ käme der Zauber im Kampf in jeder globalen
-- Abklingzeit wieder. Tests/rotation_hotfix.lua meldet rot, sobald die Tabelle von einem anderen Build stammt (dann
-- gegen die neue Tabelle prüfen: führt sie die Dauer, den Eintrag streichen, sonst build nachziehen) oder den Zauber
-- selbst führt; „/ez debug pruefe abklingzeit“ zeigt, ob der Client die Dauer kennt.
-- Build-Wechsel 1.60.1.71309 » 1.60.1.71427 (14.12.2026): Volley 1510 hat seit 71346 30 Sek. Abklingzeit in der Tabelle
-- (Hotfix vom 04.12.2026) – der Eintrag ist gestrichen (docs/build-71427.md).
-- Seit dem 19.12.2026 dazu Einträge mit was = Dauer, die die Tabelle des Builds noch führt (Hotfix vom 15.12.2026,
-- gelesen am 19.12.2026): Der Hotfix verkürzt eine Abklingzeit, die es schon gab. Ein solcher Eintrag gilt, solange
-- Client bzw. Tabelle genau die alte Dauer nennen (der Client kennt den Hotfix dann nicht) oder keine; nennt der Client
-- eine andere Dauer über 0, gilt er. Ohne den Eintrag zählte ezCombat eine gesperrte Abklingzeit mit der alten Dauer
-- mit und schlüge den Zauber 5 bzw. 4 Sek. zu spät vor. Ein Eintrag gilt für jeden Rang gleichen Namens; die Ränge der
-- Springflut stehen einzeln, damit die Prüfung jeden gegen seine Zeile der Tabelle hält (tools/daten/wago/zauber.lua).
--   Spearing Strike 1310222: 15 statt 20 Sek. (Krieger, Waffen; dazu erzeugt er 15 Wut, statt 15 zu kosten –
--     RotationData/WARRIOR.lua)
--   Riptide 408521 (Ränge 1239242, 1239243): 8 statt 12 Sek. (Schamane, Wiederherstellung)
local CB = "1.60.1.71427"
ns.COOLDOWN_HOTFIXES = {
    [1310222] = { seconds = 15, was = 20, build = CB, date = "2026-12-15" },
    [408521] = { seconds = 8, was = 12, build = CB, date = "2026-12-15" },     -- Rang 1 (Talent)
    [1239242] = { seconds = 8, was = 12, build = CB, date = "2026-12-15" },    -- Rang 2 (Stufe 50)
    [1239243] = { seconds = 8, was = 12, build = CB, date = "2026-12-15" },    -- Rang 3 (Stufe 60)
}
-- Zauber, die die Spielprüfung „abklingzeit“ auch ohne Eintrag zeigt (Dauer jetzt laut Tabelle): Volley – ob der Client
-- die 30 Sek. selbst nennt (offene Frage in docs/roadmap/ezCombat.md). Nur für die Spielprüfung.
ns.COOLDOWN_WATCH = { 1510 }

local function CooldownBuild()
    local CD = ezCore.ClientData
    return CD and CD.Build and CD.Build("cooldowns") or nil
end

-- Eigene Abklingzeit laut Hotfix (ns.COOLDOWN_HOTFIXES) für diesen Zauber (dieselbe ID oder derselbe Name – jeder
-- Rang), solange die Abklingzeit-Tabelle vom Build des Eintrags stammt. spell: Zauber-ID oder Name eines gelernten
-- Zaubers. → Sekunden, Eintrag; sonst nil
function ns.CooldownHotfix(spell)
    local id = SpellIDOf(spell)
    if not id then return nil end
    local _, entry = EntryOf(ns.COOLDOWN_HOTFIXES, CooldownBuild(), id)
    local seconds = entry and ns.Num(entry.seconds)
    if seconds and seconds > 0 then return seconds, entry end
    return nil
end

-- Gilt die Dauer laut Hotfix vor der Grund-Abklingzeit base (Sekunden laut Client bzw. Tabelle, Spells.BaseCooldown)?
-- Ja, wenn die keine eigene nennt – oder genau die alte Dauer des Eintrags (was): dann kennt die Quelle den Hotfix nicht.
function ns.CooldownHotfixApplies(entry, base)
    if type(entry) ~= "table" then return false end
    base = ns.Num(base)
    if not (base and base > 0) then return true end
    local was = ns.Num(entry.was)
    return was ~= nil and base == was
end

-- Kategorie mit geteilter Abklingzeit, wie ezCombat sie kennt: laut Hotfix (ns.SHARED_COOLDOWN_HOTFIXES) die Kategorie
-- von „with“, sonst laut Client-Tabellen. spell: Zauber-ID oder Name eines gelernten Zaubers. → Kategorie oder nil
-- (keine), dazu der Hotfix-Eintrag, wenn die Kategorie von dort stammt
function ns.SpellCategory(spell)
    local id = SpellIDOf(spell)
    if not id then return nil end
    local _, entry = HotfixOf(id)
    local cat = entry and TableCategory(entry.with)
    if cat then return cat, entry end
    return TableCategory(id)
end

-- Alle Zauber derselben Kategorie je Zauber-ID, je Name einmal – die Tabelle des Clients ändert sich nicht, darum
-- einmal gesucht (ezCores Suche läuft über die ganze Tabelle; der Motor fragt im Kampf je Schritt). Gemerkt nur, wenn der
-- Client jeden Namen kannte. Der Merker gilt für einen Build der Kategorien und eine Tabelle der Hotfix-Einträge (wer
-- die Einträge ändert, ersetzt die Tabelle – so die Prüfungen). Laut Hotfix gekoppelte Zauber tragen hotfix = Eintrag.
local sharedAll, sharedFixes, sharedBuild = {}, nil, nil
local function SharedAll(id)
    local build = CategoryBuild()
    if sharedFixes ~= ns.SHARED_COOLDOWN_HOTFIXES or sharedBuild ~= build then
        sharedAll, sharedFixes, sharedBuild = {}, ns.SHARED_COOLDOWN_HOTFIXES, build
    end
    local cached = sharedAll[id]
    if cached then return cached end
    local list, own, seen, complete = {}, ns.SpellName(id), {}, true
    local function Add(other, entry)
        local name = ns.SpellName(other)
        if not name then
            complete = false
        elseif name ~= own and not seen[name] then
            seen[name] = true
            list[#list + 1] = { id = other, name = name, hotfix = entry }
        end
    end
    for _, other in ipairs(Spells.SharedCooldown(id)) do Add(other) end
    -- laut Hotfix: der Zauber des Eintrags teilt die Kategorie von „with“ – mit „with“ und dessen Kategorie …
    local cat, ownEntry = ns.SpellCategory(id)
    if ownEntry then
        Add(ownEntry.with, ownEntry)
        for _, other in ipairs(Spells.SharedCooldown(ownEntry.with)) do Add(other, ownEntry) end
    end
    -- … und jeder Zauber dieser Kategorie mit dem Zauber des Eintrags
    if cat then
        for spell in pairs(ns.SHARED_COOLDOWN_HOTFIXES) do
            local other, entry = HotfixOf(spell)
            if other and entry ~= ownEntry and TableCategory(entry.with) == cat then Add(other, entry) end
        end
    end
    table.sort(list, function(a, b) return a.id < b.id end)
    if complete and own then sharedAll[id] = list end
    return list
end

function ns.SharedCooldownSpells(spell, all)
    local out = {}
    local id = SpellIDOf(spell)
    if not id or type(Spells.SharedCooldown) ~= "function" then return out end
    for _, other in ipairs(SharedAll(id)) do
        if all or Spells.Known(other.name) or Spells.IsKnown(other.id) then
            out[#out + 1] = { id = other.id, name = other.name, hotfix = other.hotfix }
        end
    end
    return out
end

-- Läuft für diesen Zauber eine geteilte Abklingzeit, die das Spiel gerade nicht verrät? Gefragt nur, wenn die eigene
-- Antwort fehlt (ns.OnCooldown → nil, im Kampf auf Forever bei gesperrten Werten): Offene Werte des Spiels enthalten die
-- geteilte Abklingzeit schon, dann gilt das Spiel. → true, Name des anderen Zaubers: Bei einem gelernten Zauber
-- derselben Kategorie läuft eine echte Abklingzeit, oder er wurde eben gewirkt (vor weniger als der längsten globalen
-- Abklingzeit – solange zeigt das Spiel nur die globale); false: keiner; nil: unbekannt (gesperrt). Seit Welle 27
-- (Paket modul/ezcombat-abklingzeit) zählt ezCombat die Abklingzeit des anderen Zaubers mit, wenn das Spiel sie sperrt
-- (ns.CooldownState, Dauer des anderen Zaubers – laut Client-Tabellen dieselbe wie die der Kategorie bei den Schocks);
-- dritter Wert: true, wenn die Antwort gezählt ist; vierter: Restzeit in Sekunden, wenn bekannt (Vorwarnung). Unbekannt
-- bleibt nur, was auch gezählt nicht zu erfahren ist („Mitzählen“ aus, Dauer unbekannt). „Eben gewirkt (vor weniger als
-- der längsten globalen Abklingzeit)“ ist ein Schluss aus dem eigenen Zauber: nur mit „Mitzählen“ (Blizzards Regeln,
-- Prüfung 17.11.2026, Risiko 1).
function ns.SharedOnCooldown(spell, now, reads)   -- reads: Merkzettel der Bewertung (T8-9)
    local others = ns.SharedCooldownSpells(spell)
    if #others == 0 then return false end
    now = now or GetTime()
    local State, unknown, counted = ns.RotationState, false, false
    local estimating = State and State.Estimating and State.Estimating()
    for _, other in ipairs(others) do
        local at = State and State.CastAt and State.CastAt(other.name)
        local state, left, _, isCounted = ns.CooldownState(other.id, other.name, now, reads)
        if state == "running" then return true, other.name, isCounted or nil, left end
        if estimating and type(at) == "number" and now >= at and now - at < Spells.GCD_MAX then
            -- erschlossen aus dem eigenen Zauber, also gezählt (Gesamtreview 18.11.2026, T7-NE5)
            return true, other.name, true, Spells.GCD_MAX - (now - at)
        end
        if state == nil then unknown = true end
        if isCounted then counted = true end
    end
    if unknown then return nil end
    return false, nil, counted or nil
end

-- Zeile für Tooltips (Spickzettel, Seite zum Anpassen): „Teilt die Abklingzeit mit … – laut Client-Tabellen (…).“
-- (Leitlinie 11: die Quelle steht dabei) oder nil, wenn der Zauber mit keinem gelernten Zauber eine Abklingzeit teilt.
-- Laut Hotfix gekoppelte Zauber (ns.SHARED_COOLDOWN_HOTFIXES) nennen den Hotfix als Quelle.
function ns.SharedCooldownText(spell)
    local others = ns.SharedCooldownSpells(spell)
    if #others == 0 then return nil end
    local names, fixed, date = {}, {}, nil
    for _, other in ipairs(others) do
        if other.hotfix then
            fixed[#fixed + 1] = other.name
            date = date or other.hotfix.date
        else
            names[#names + 1] = other.name
        end
    end
    local CD = ezCore.ClientData
    local source = CD and CD.SourceText and CD.SourceText("categories") or nil
    local L = ns.L
    -- der Tag je Sprache (ezCores Kalendertag, wie die Hotfix-Vermerke in ezTalent): deutsch „04.12.2026“
    local day = ezCore.IsoDayText and ezCore.IsoDayText(date) or tostring(date)
    local hotfix = #fixed > 0 and L.ROTATION_SHARED_CD_HOTFIX:format(day) or nil
    if hotfix and #names == 0 then return L.ROTATION_SHARED_CD:format(table.concat(fixed, ", "), hotfix) end
    if hotfix then
        return L.ROTATION_SHARED_CD_BOTH:format(table.concat(names, ", "), source or L.ROTATION_SHARED_CD_TABLES,
            table.concat(fixed, ", "), hotfix)
    end
    if source then return L.ROTATION_SHARED_CD:format(table.concat(names, ", "), source) end
    return L.ROTATION_SHARED_CD_PLAIN:format(table.concat(names, ", "))
end

-- Spielprüfung „/ez debug pruefe geteilt“ (Jäger-Hotfix vom 04.12.2026; nur mit dem Entwicklerschalter, Ausgabe deutsch –
-- Leitlinie 7): je Hotfix-Eintrag, ob er gilt und ob die Tabellen die Kopplung schon führen, mit wem ezCombat die
-- Abklingzeit teilt (Quelle je Zauber) und was das Spiel offen zur Abklingzeit sagt. Direkt nach dem Zauber des
-- Eintrags (Streichertritt) zeigt das, ob der Client die Kopplung selbst kennt. Seit Build 1.60.1.71346 führen die
-- Tabellen die Kopplung des Tritts; er steht darum in ns.SHARED_COOLDOWN_WATCH und erscheint ohne Eintrag mit seiner
-- Kategorie laut Tabellen. Gesperrt heißt „gesperrt“, nichts wird verglichen (Leitlinie 6). Läuft auch im Kampf (nur
-- lesen).
local function GameCooldownText(name)
    local running = ns.OnCooldown(name)
    if running == nil then return "gesperrt" end
    if not running then return "bereit" end
    local start, duration = ns.CooldownTimes(name)
    if type(start) == "number" and type(duration) == "number" and GetTime then
        return "läuft, noch " .. ezCore.Seconds(math.max(0, start + duration - GetTime()), 1) .. " von "
            .. ezCore.Seconds(duration, 1)
    end
    return "läuft"
end

-- je Zauber: mit wem ezCombat koppelt (Quelle je Zauber), gelernt, Antwort des Spiels für ihn und die Gekoppelten
local function SharedCooldownLines(out, spell, name)
    local list = {}
    for _, one in ipairs(ns.SharedCooldownSpells(spell, true)) do
        list[#list + 1] = one.name .. (one.hotfix and " (Hotfix)" or " (Tabellen)")
    end
    out(name .. ": teilt laut ezCombat mit", #list > 0 and table.concat(list, ", ") or "keinem")
    out(name .. ": gelernt", (Spells.Known(name) or Spells.IsKnown(spell)) and "ja" or "nein")
    out(name .. ": Abklingzeit laut Spiel", GameCooldownText(name))
    for _, one in ipairs(ns.SharedCooldownSpells(spell)) do
        out(one.name .. ": Abklingzeit laut Spiel", GameCooldownText(one.name))
    end
end

function ns.SharedCooldownCheck(out)
    local build = CategoryBuild()
    out("Build der Kategorien", build or "keine Tabelle")
    for spell, entry in pairs(ns.SHARED_COOLDOWN_HOTFIXES) do
        local name = ns.SpellName(spell) or ("Zauber " .. tostring(spell))
        local with = ns.SpellName(entry.with) or ("Zauber " .. tostring(entry.with))
        out(name .. ": laut Hotfix vom " .. tostring(entry.date) .. " geteilt wie", with)
        out(name .. ": Eintrag gilt", entry.build == build and "ja" or ("nein (Eintrag für " .. tostring(entry.build) .. ")"), "ja")
        local own, other = TableCategory(spell), TableCategory(entry.with)
        out(name .. ": Tabellen führen die Kopplung", (own ~= nil and own == other) and "ja – Eintrag streichen" or "nein", "nein")
        SharedCooldownLines(out, spell, name)
    end
    -- frühere Hotfix-Kopplungen, die jetzt die Tabellen führen (ns.SHARED_COOLDOWN_WATCH), ohne eigenen Eintrag
    for _, spell in ipairs(ns.SHARED_COOLDOWN_WATCH or {}) do
        if not ns.SHARED_COOLDOWN_HOTFIXES[spell] then
            local name = ns.SpellName(spell) or ("Zauber " .. tostring(spell))
            local cat = TableCategory(spell)
            out(name .. ": Kategorie laut Tabellen", cat and tostring(cat) or "keine")
            SharedCooldownLines(out, spell, name)
        end
    end
end

-- Spielprüfung „/ez debug pruefe abklingzeit“ (Jäger-Hotfix vom 04.12.2026, Salve; Entwicklerschalter, Ausgabe deutsch):
-- je Eintrag aus ns.COOLDOWN_HOTFIXES, ob er gilt, was die Tabelle und der Client (GetSpellBaseCooldown) zur Dauer sagen,
-- mit welcher Dauer ezCombat eine gesperrte Abklingzeit mitzählt (samt Quelle) und was das Spiel offen sagt. Nennt der
-- Client mehr als 0, kennt er den Hotfix schon – dann zählt ezCombat mit seiner Dauer, der Eintrag ist überflüssig.
-- Die Salve (seit 71346 mit 30 Sek. in der Tabelle) steht in ns.COOLDOWN_WATCH und erscheint ohne Eintrag.
-- Gesperrt heißt „gesperrt“, nichts wird verglichen (Leitlinie 6). Läuft auch im Kampf (nur lesen).
local COOLDOWN_SOURCE = { read = "offen gelesen", client = "laut Client", tables = "laut Tabelle", hotfix = "laut Hotfix" }

-- Sekunden als Text, ganze ohne Nachkommastelle („30 Sek.“), sonst mit einer (offen gelesen, mit Talenten)
local function SecondsText(seconds)
    return ezCore.Seconds(seconds, seconds == math.floor(seconds) and 0 or 1)
end

-- Was der Client (GetSpellBaseCooldown) nennt – gelesen über ezCores Spells.BaseCooldown (SSOT, Quelle "client" |
-- "tables"): Der Client gilt dort, wenn er mehr als 0 nennt oder die Tabelle den Zauber nicht führt.
local function ClientBaseCooldownText(id, inTable, was)
    if type(Spells.BaseCooldown) ~= "function" then return "unbekannt (ezCore zu alt)" end
    local seconds, source = Spells.BaseCooldown(id)
    if source == "client" and seconds and was and seconds == was then
        return SecondsText(seconds) .. " – die alte Dauer, der Client kennt den Hotfix nicht; es gilt der Eintrag"
    end
    if source == "client" and seconds and seconds > 0 then
        return SecondsText(seconds) .. " – kennt eine Abklingzeit, ezCombat nimmt sie"
    end
    if source == "client" then return "0 – kennt keine, es gilt der Eintrag" end
    if inTable and was then return "nichts (fehlt oder gesperrt) – die Tabelle führt die alte Dauer, es gilt der Eintrag" end
    if inTable then return "unbekannt (die Tabelle führt die Dauer)" end
    if source == "tables" then return "nichts (fehlt oder gesperrt) – es gilt der Eintrag" end
    return "unbekannt"
end

-- je Zauber: Client, Dauer in ezCombat samt Quelle, gelernt, Antwort des Spiels
local function CooldownLines(out, spell, name, inTable, was)
    out(name .. ": Client (GetSpellBaseCooldown)", ClientBaseCooldownText(spell, inTable, was))
    local State = ns.RotationState
    if State and State.CooldownSeconds then
        local seconds, source = State.CooldownSeconds(name, spell)
        out(name .. ": ezCombat zählt mit", seconds and (SecondsText(seconds) .. " ("
            .. (COOLDOWN_SOURCE[source] or tostring(source)) .. ")") or "unbekannt")
    end
    out(name .. ": gelernt", (Spells.Known(name) or Spells.IsKnown(spell)) and "ja" or "nein")
    out(name .. ": Abklingzeit laut Spiel", GameCooldownText(name))
end

function ns.CooldownHotfixCheck(out)
    local build = CooldownBuild()
    out("Build der Abklingzeit-Tabelle", build or "keine Tabelle")
    local CD = ezCore.ClientData
    local data = CD and CD.Table and CD.Table("cooldowns")
    for spell, entry in pairs(ns.COOLDOWN_HOTFIXES) do
        local name = ns.SpellName(spell) or ("Zauber " .. tostring(spell))
        out(name .. ": Abklingzeit laut Hotfix vom " .. tostring(entry.date), SecondsText(ns.Num(entry.seconds) or 0))
        out(name .. ": Eintrag gilt", entry.build == build and "ja" or ("nein (Eintrag für " .. tostring(entry.build) .. ")"), "ja")
        local own = type(data) == "table" and ns.Num(data[spell]) or nil
        local was = ns.Num(entry.was)
        if own and was and own == was * 1000 then
            -- der Hotfix verkürzt eine vorhandene Abklingzeit: die Tabelle führt noch die alte Dauer
            out(name .. ": Tabelle führt die alte Dauer", SecondsText(was) .. " – der Eintrag ersetzt sie")
        else
            out(name .. ": Tabelle führt die Dauer", own and (SecondsText(own / 1000) .. " – Eintrag streichen") or "nein", "nein")
        end
        CooldownLines(out, spell, name, own ~= nil, was)
    end
    -- frühere Hotfix-Dauern, die jetzt die Tabelle führt (ns.COOLDOWN_WATCH), ohne eigenen Eintrag
    for _, spell in ipairs(ns.COOLDOWN_WATCH or {}) do
        if not ns.COOLDOWN_HOTFIXES[spell] then
            local name = ns.SpellName(spell) or ("Zauber " .. tostring(spell))
            local own = type(data) == "table" and ns.Num(data[spell]) or nil
            out(name .. ": Abklingzeit laut Tabelle", own and SecondsText(own / 1000) or "keine")
            CooldownLines(out, spell, name, own ~= nil)
        end
    end
end

if ezCore.Debug and ezCore.Debug.AddCheck then
    ezCore.Debug.AddCheck("geteilt", {
        owner = "ezCombat", combat = true,
        title = "Geteilte Abklingzeiten: Hotfix-Kopplungen und Antwort des Spiels",
        run = function(out) ns.SharedCooldownCheck(out) end,
    })
    ezCore.Debug.AddCheck("abklingzeit", {
        owner = "ezCombat", combat = true,
        title = "Abklingzeiten aus Hotfixes: Dauer laut Tabelle, Client und ezCombat",
        run = function(out) ns.CooldownHotfixCheck(out) end,
    })
end
