local _, ns = ...
local Core = ezCore

--[[
    Zähm-Empfehlung für Jäger: Core.Tame (21.12.2026; Wunsch des Nutzers, Freigabe „ja setze voll um --> gerne mit
    einfachen pfeil für das leichte erkennen des wertes eines wildtiers (natürlich nur für jäger)“, Wortlaut im
    ROADMAP-Index). Plan: docs/roadmap/ezMerchant.md, „Zähm-Empfehlung für Jäger“.

    Was der Client sagt und was nicht (Erhebung vom 21.12.2026, Leitlinien 11 und 12):
      * Ein Zähmbar-Kennzeichen gibt es weder in der API (C_PetInfo, C_StableInfo) noch in Blizzards Tooltip (Spieltest:
        Winterwolf, NPC 1131, ohne Zeile „Zähmbar“), und der Tierbestand der Welt liegt nicht in den Client-Tabellen
        (Creature und CreatureDifficulty führen in Forever nur 189 bzw. 190 Kreaturen, keine mit Familie).
      * Familie einer Einheit: UnitCreatureFamily (über Core.PetSpells.Family, zuerst Core.IsSecret).
      * Welche Familie ein Jäger zähmen kann: Familien mit Futter-Maske über 0 (CreatureFamily.PetFoodMask – nur Tiere
        fressen, die Dämonen der Hexenmeister haben 0), ausgeliefert in Wissen/Client/PetBooks.lua, Feld tame.
      * Was eine Familie lernen kann: Core.PetSpells.FamilySpells (dieselbe Tabelle, Feld families).
      * Stärke je Familie (Schaden, Rüstung, Leben): laut Client im passiven Zauber der Familie (Core.PetStrength.Mods,
        Nachtrag vom 21.12.2026), selbst Gemessenes geht vor; erfunden wird nichts.
    Ein Wildtier mit Jäger-Familie gilt darum als „zähmbar laut Familie“; der eigene Zähmversuch bestätigt oder
    widerlegt es (Fehlertexte PETTAME_* des Clients), das Ergebnis steht in der Entdecker-Datenbank (Tabelle npc).

    Gemerkt (Entdecker-Datenbank, Tabelle npc, life seen; neue Felder in DB.FIELDS, keine neue Form – die Tabelle
    bleibt in Version 1, ältere Sätze haben die Felder einfach nicht):
      pf     Tierfamilie laut UnitCreatureFamily – beim Überfahren, Anvisieren oder an der Plakette eines Wildtiers mit
             Jäger-Familie (jede Klasse sammelt: ein Twink-Jäger nutzt, was dein Krieger gesehen hat; gezeigt wird nur
             einem Jäger), dazu wie bei jedem Gegner die Stufe (Discovery) und hier der Ort (Art npc, Messart 4 =
             gesehen) und der Name.
      pet    1: das Tier war Begleiter eines anderen Jägers (wann, steht in t des Satzes) – dessen NPC-ID steht in der
             GUID des Begleiters (Core.NpcID; ob Forever sie so führt: „/ez debug pruefe zaehmen“). Kein Ort und keine
             Stufe (ein Begleiter steht nicht dort, wo das Tier lebt), kein Name (den hat der Jäger vergeben).
      tame   Ergebnis des letzten eigenen Zähmversuchs: "ok" (gezähmt), "no" (nicht zähmbar), "high" (Stufe zu hoch),
             "exotic" (exotisch); tameLv deine Stufe dabei.
    In Instanzen sind GUID und Name gesperrt: dann fehlt der Schlüssel, nichts wird angelegt (DB-Tor).

    Tame.HunterFamily(familie) → Futter-Maske | nil (keine Familie der Jäger-Begleiter)
    Tame.Unit(einheit)         → { npc, family, familyName, level, pet = true (Begleiter eines anderen), own = true
                                 (dein Begleiter) } | nil (keine Jäger-Familie, Spieler, gesperrt)
    Tame.Row(npc)              → Satz der Tabelle npc (Kopie) und info | nil
    Tame.Verdict(info)         → { kind = "green" | "down" | "yellow" | nil, reasons = { { text, rolle, detail } … },
                                 new = { Name … }, role, fits, capped, petRole, parts, sourceShort } | nil (kein Jäger):
                                 Pfeil und Gründe für ein Tier (info wie Tame.Unit oder ein Eintrag aus Tame.Known);
                                 Reihenfolge: Familie/Versuch, Urteil, Unterschiede, Eignung, Lernt zusätzlich,
                                 Hinweise, kurze Quelle; detail = true nur ausführlich
    Tame.Lines(urteil, ausführlich) → Zeilen für eine Anzeige (ohne detail, außer ausführlich)
    Tame.COLORS, Tame.Paint(text, schlüssel) → Farben des Urteils (Rollen aus Core.Style), Text in dieser Farbe
    Tame.Known()               → { familie = { eintrag … } … }, Familien in Reihenfolge; eintrag = { npc, family, name,
                                 lo, hi, tame, pet, places = { { map, x, y, cnt } … }, source = "own" | "ship",
                                 questie = { lo, hi, map, x, y, zone } | nil }
    Tame.Families()            → { familie … } (aufsteigend) – alle Familien der Jäger-Begleiter laut Client
    Tame.FamilyName(familie), Tame.FamilyIcon(familie)
    Nachricht TAME_CHANGED(npcID) nach jedem neu gemerkten Tier bzw. Zähmversuch.
]]

local Tame = {}
Core.Tame = Tame

local Num, IsSecret = Core.Num, Core.IsSecret
local function G(name) return rawget(_G, name) end
local function Plain(v) return Core.Plain(v) end

Tame.STRONGER_PCT = 5            -- ab so viel Prozent Unterschied stärker bzw. schwächer (darunter „etwa gleich“)
Tame.SPELL = 1515                 -- Wildtier zähmen (Tame Beast) laut Client-Tabellen dieses Builds
Tame.ATTEMPT_SECONDS = 30         -- so lange nach dem Zauber zählt ein Fehler bzw. ein neuer Begleiter als dessen Ergebnis
Tame.SEEN_MAX = 500               -- Einheiten je Sitzung, die nicht erneut gelesen werden
Tame.ICON = "Interface\\Icons\\Ability_Hunter_BeastTaming"

-- Fehlertexte des Clients » Ergebnis. Nur die, die etwas über das Tier sagen; „schon ein Begleiter gerufen“, „zu viele
-- Begleiter“, „tot“ u. Ä. sagen etwas über dich und bleiben ungemerkt.
Tame.ERRORS = { PETTAME_NOTTAMEABLE = "no", PETTAME_INVALIDCREATURE = "no", PETTAME_TOOHIGHLEVEL = "high",
    PETTAME_ELITE_TOOHIGHLEVEL = "high", PETTAME_CANTCONTROLEXOTIC = "exotic" }

local L = Core.NewLocale({
    TAME_FAMILY = "Laut Familie zähmbar: %s",
    TAME_OK = "Bei dir gezähmt",
    TAME_NO = "Bei dir: nicht zähmbar (Zähmversuch)",
    TAME_HIGH_NOW = "Bei dir war die Stufe zu hoch – jetzt passt sie",
    TAME_EXOTIC = "Bei dir: exotisch – nicht zähmbar (Zähmversuch)",
    TAME_LEVEL = "Erst ab deiner Stufe %d zähmbar",
    TAME_SKULL = "Stufe weit über deiner (Totenkopf) – noch nicht zähmbar",
    TAME_HIGH = "Bei dir war die Stufe zu hoch (Zähmversuch)",
    TAME_PET_LOCKED = "Die Familie deines Begleiters ist gerade nicht lesbar – kein Vergleich",
    TAME_NO_PET = "Ohne Begleiter kein Stärkevergleich",
    TAME_STRONGER = "Stärker als dein Begleiter: +%s",
    TAME_WEAKER = "Schwächer als dein Begleiter: −%s",
    TAME_EQUAL = "Etwa so stark wie dein Begleiter",
    TAME_PART_HP = "Leben %s", TAME_PART_DPS = "Schaden %s", TAME_PART_ARM = "Rüstung %s",
    TAME_BY_LEVEL = "Gleiche Familie wie dein Begleiter: es zählt die Stufe (Erwartungswerte laut Client-Tabellen)",
    TAME_ROLE = "Eignung: %s",
    TAME_ROLE_FROM = "Eignung abgeleitet aus den Familienwerten laut Client: Schaden %s, Rüstung %s, Leben %s",
    TAME_TRAITS = "Merkmale der Familie: %s", TAME_TRAITS_SPELLS = "Besondere Fähigkeiten: %s",
    TAME_TRAITS_FROM = "Merkmale laut Client: Zauber, die höchstens ein Viertel der Jäger-Familien lernt, und ihre Wirkungen (SpellEffect)",
    TAME_TRAIT_dot = "Schaden über Zeit", TAME_TRAIT_slow = "Verlangsamen", TAME_TRAIT_root = "Festhalten",
    TAME_TRAIT_stun = "Betäuben", TAME_TRAIT_aoe = "Flächenschaden", TAME_TRAIT_weaken = "Schwächen",
    TAME_TRAIT_group = "Gruppe stärken", TAME_TRAIT_move = "Fortbewegung", TAME_TRAIT_stealth = "Schleichen",
    TAME_TRAIT_defense = "Verteidigung", TAME_TRAIT_ranged = "Fernkampf",
    TAME_HEAD_GOOD = "Zähmen lohnt sich – stärker",
    TAME_HEAD_DOWN = "Zähmen eher nicht – schwächer",
    TAME_HEAD_LATER = "Zähmen: später",
    TAME_HEAD_NO = "Zähmen",
    TAME_FOODS = "Frisst: %s",
    TAME_FOODS_FROM = "Futter laut Client: Futter-Maske der Familie (CreatureFamily) und Namen der Sorten (ItemPetFood)",
    TAME_SRC_SHORT = "Quelle: Familie und Stufe laut Client",
    TAME_SRC_LEVEL = "Quelle: gleiche Familie – Stufe laut Client",
    TAME_SRC_CLIENT = "Quelle: Familienwerte laut Client, ohne Ausrüstung/Treue/Talente",
    TAME_SRC_OTHER = "Quelle: Leben fremder Begleiter (je mind. %d×)",
    TAME_SRC_TRY = "Quelle: dein Zähmversuch",
    TAME_SRC_LV_QUESTIE = "Quelle: Familie laut Client, Stufe laut Questie",
    TAME_SRC_LV_SEEN = "Quelle: Familie laut Client, Stufe bei dir gesehen",
    TAME_SRC_GUESS = "Quelle: Familie vermutet laut Name, Stufe unbekannt",
    TAME_SRC_GUESS_LV_CLIENT = "Quelle: Familie vermutet laut Name, Stufe laut Client",
    TAME_SRC_GUESS_MARK = "vermutet laut Name",
    TAME_SRC_GUESS_ADD = " – Familie vermutet laut Name",
    TAME_SOURCE_GUESS = "Die Familie dieses Tiers ist nur aus seinem Namen vermutet; die Werte gelten für diese Familie.",
    TAME_SRC_GUESS_LV_QUESTIE = "Quelle: Familie vermutet laut Name, Stufe laut Questie",
    TAME_SRC_GUESS_LV_SEEN = "Quelle: Familie vermutet laut Name, Stufe bei dir gesehen",
    TAME_SRC_SHIP = "Quelle: Beiträge anderer Spieler",
    TAME_SRC_OWN = "Quelle: deine Messungen (%s: %d×)",
    TAME_ROLE_tank = "Tank", TAME_ROLE_damage = "Schaden", TAME_ROLE_mixed = "Ausgewogen (Leveln)",
    TAME_ROLE_FITS = "Eignung: %s – passt zu deiner Spielweise",
    TAME_ROLE_NOFIT = "Eignung: %s – passt nicht zu deiner Spielweise (%s)",
    TAME_WEIGHTED = "Pfeil nach deiner Spielweise „%s“: es zählt %s",
    TAME_PARTNAME_hp = "Leben", TAME_PARTNAME_arm = "Rüstung", TAME_PARTNAME_dps = "Schaden", TAME_AND = " und ",
    TAME_ROLE_CAPPED = "Darum kein grüner Pfeil, obwohl stärker",
    TAME_WEIGHTED_NONE = "Für deine Spielweise (%s) fehlt der passende Wert – es zählen alle",
    TAME_PETROLE_any = "Egal (alle Werte)",
    OPT_tamePetRole = "Begleiter für",
    OPT_tamePetRole_TIP = "Das bringt dir: Der Zähm-Pfeil bewertet nach deiner Spielweise. „Tank“: es zählen Leben und Rüstung, „Schaden“: es zählt der Schaden, „Egal“: alle Werte wie bisher. Dazu sagt der Tooltip, ob die Familie zu deiner Spielweise passt (Eignung aus den Familienwerten laut Client). Gilt für Tooltip, Namensplakette, Nachschlagewerk und Karte.",
    TAME_BY_CLIENT = "Verglichen über die Familienwerte laut Client (Schaden, Rüstung, Leben je Familie) – ohne Ausrüstung, Treue und Talente; eigene Messungen gehen vor",
    TAME_MEASURED = "Verglichen mit Werten, die du an deinen eigenen Begleitern gemessen hast (%s: %d×), umgerechnet über die Erwartungswerte des Clients",
    TAME_MEASURED_OTHER = "Verglichen über das Leben der Begleiter anderer Jäger beider Familien (je mindestens %d×) – deren Ausrüstung steckt mit drin",
    TAME_FROM_SHIP = " (aus Beiträgen anderer Spieler)",
    TAME_NO_EXPECTED = "Der Client nennt für diese Stufen keine Erwartungswerte – kein Vergleich",
    TAME_LEVEL_UNKNOWN = "Stufe des Tiers unbekannt – kein Vergleich",
    TAME_AT_YOUR_LEVEL = "Ein Tier dieser Familie auf Stufe %d",
    TAME_PET_STATS_LOCKED = "Die Stufe deines Begleiters ist gerade nicht lesbar – kein Vergleich",
    TAME_MEASURED_SHIP = "Verglichen mit Werten aus Beiträgen anderer Spieler (%s)",
    TAME_NO_MEASURE = "Noch keine Messung für %s – ruf ein solches Tier einmal oder fahr mit der Maus über den Begleiter eines anderen Jägers",
    TAME_ALSO_LEARNS = "Lernt zusätzlich: %s",
    TAME_ALSO_LEARNS_COMMON = "Dazu, wie fast jede Familie: %s",
    TAME_OWN = "Dein Begleiter",
    TAME_SOURCE = "Quelle: Familie, Fähigkeiten und Erwartungswerte je Stufe laut Client-Tabellen; Familienwerte (Schaden, Rüstung, Leben) laut dem passiven Zauber der Familie im Client; selbst gemessene Werte gehen vor (sie hängen auch an Ausrüstung und Talenten)",
}, {
    TAME_FAMILY = "Tameable by family: %s",
    TAME_OK = "Tamed by you",
    TAME_NO = "By you: not tameable (taming attempt)",
    TAME_HIGH_NOW = "Level was too high for you – now it fits",
    TAME_EXOTIC = "By you: exotic – not tameable (taming attempt)",
    TAME_LEVEL = "Tameable from your level %d",
    TAME_SKULL = "Level far above yours (skull) – not tameable yet",
    TAME_HIGH = "Level was too high for you (taming attempt)",
    TAME_PET_LOCKED = "Your pet's family can't be read right now – no comparison",
    TAME_NO_PET = "No pet out, no strength comparison",
    TAME_STRONGER = "Stronger than your pet: +%s",
    TAME_WEAKER = "Weaker than your pet: −%s",
    TAME_EQUAL = "About as strong as your pet",
    TAME_PART_HP = "health %s", TAME_PART_DPS = "damage %s", TAME_PART_ARM = "armor %s",
    TAME_BY_LEVEL = "Same family as your pet: level decides (expected values from client tables)",
    TAME_ROLE = "Suited for: %s",
    TAME_ROLE_FROM = "Suitability derived from the client's family values: damage %s, armor %s, health %s",
    TAME_TRAITS = "Family traits: %s", TAME_TRAITS_SPELLS = "Special abilities: %s",
    TAME_TRAITS_FROM = "Traits according to the client: spells at most a quarter of the hunter families learn, and their effects (SpellEffect)",
    TAME_TRAIT_dot = "Damage over time", TAME_TRAIT_slow = "Slow", TAME_TRAIT_root = "Root",
    TAME_TRAIT_stun = "Stun", TAME_TRAIT_aoe = "Area damage", TAME_TRAIT_weaken = "Weaken",
    TAME_TRAIT_group = "Group buff", TAME_TRAIT_move = "Mobility", TAME_TRAIT_stealth = "Stealth",
    TAME_TRAIT_defense = "Defense", TAME_TRAIT_ranged = "Ranged",
    TAME_HEAD_GOOD = "Worth taming – stronger",
    TAME_HEAD_DOWN = "Rather not – weaker",
    TAME_HEAD_LATER = "Taming: later",
    TAME_HEAD_NO = "Taming",
    TAME_FOODS = "Eats: %s",
    TAME_FOODS_FROM = "Food according to the client: the family's food mask (CreatureFamily) and the names of the kinds (ItemPetFood)",
    TAME_SRC_SHORT = "Source: family and level from the client",
    TAME_SRC_LEVEL = "Source: same family – level from the client",
    TAME_SRC_CLIENT = "Source: client family values, without gear/loyalty/talents",
    TAME_SRC_OTHER = "Source: health of other hunters' pets (at least %d× each)",
    TAME_SRC_TRY = "Source: your taming attempt",
    TAME_SRC_LV_QUESTIE = "Source: family from the client, level according to Questie",
    TAME_SRC_LV_SEEN = "Source: family from the client, level seen by you",
    TAME_SRC_GUESS = "Source: family guessed from the name, level unknown",
    TAME_SRC_GUESS_LV_CLIENT = "Source: family guessed from the name, level from the client",
    TAME_SRC_GUESS_MARK = "guessed from the name",
    TAME_SRC_GUESS_ADD = " – family guessed from the name",
    TAME_SOURCE_GUESS = "This beast's family is only guessed from its name; the values apply to that family.",
    TAME_SRC_GUESS_LV_QUESTIE = "Source: family guessed from the name, level according to Questie",
    TAME_SRC_GUESS_LV_SEEN = "Source: family guessed from the name, level seen by you",
    TAME_SRC_SHIP = "Source: other players' contributions",
    TAME_SRC_OWN = "Source: your measurements (%s: %d×)",
    TAME_ROLE_tank = "Tank", TAME_ROLE_damage = "Damage", TAME_ROLE_mixed = "Balanced (leveling)",
    TAME_ROLE_FITS = "Suited for: %s – fits your play style",
    TAME_ROLE_NOFIT = "Suited for: %s – doesn't fit your play style (%s)",
    TAME_WEIGHTED = "Arrow by your play style \"%s\": counts %s",
    TAME_PARTNAME_hp = "health", TAME_PARTNAME_arm = "armor", TAME_PARTNAME_dps = "damage", TAME_AND = " and ",
    TAME_ROLE_CAPPED = "So no green arrow, although stronger",
    TAME_WEIGHTED_NONE = "The value for your play style (%s) is missing – all values count",
    TAME_PETROLE_any = "Any (all values)",
    OPT_tamePetRole = "Pet for",
    OPT_tamePetRole_TIP = "What you get: the taming arrow rates by your play style. \"Tank\": health and armor count, \"Damage\": damage counts, \"Any\": all values as before. The tooltip also says whether the family suits your play style (suitability from the client's family values). Applies to the tooltip, nameplate, reference list and map.",
    TAME_BY_CLIENT = "Compared via the family values from the client (damage, armor, health per family) – without gear, loyalty and talents; your own measurements come first",
    TAME_MEASURED = "Compared with values you measured on your own pets (%s: %d×), scaled by the client's expected values",
    TAME_MEASURED_OTHER = "Compared via the health of other hunters' pets of both families (at least %d× each) – their gear is part of it",
    TAME_FROM_SHIP = " (from other players' contributions)",
    TAME_NO_EXPECTED = "The client has no expected values for these levels – no comparison",
    TAME_LEVEL_UNKNOWN = "Level of the beast unknown – no comparison",
    TAME_AT_YOUR_LEVEL = "A beast of this family at level %d",
    TAME_PET_STATS_LOCKED = "Your pet's level can't be read right now – no comparison",
    TAME_MEASURED_SHIP = "Compared with values from other players' contributions (%s)",
    TAME_NO_MEASURE = "No measurement for %s yet – summon such a beast once or mouse over another hunter's pet",
    TAME_ALSO_LEARNS = "Also learns: %s",
    TAME_ALSO_LEARNS_COMMON = "Plus, like almost every family: %s",
    TAME_OWN = "Your pet",
    TAME_SOURCE = "Source: family, abilities and expected values per level from client tables; family values (damage, armor, health) from the family's passive spell in the client; values you measured come first (they also depend on gear and talents)",
})
Tame.L = L

local function DB() return Core.DB end

---------------------------------------------------------------------------
-- Familien
---------------------------------------------------------------------------

local function TameTable()
    local t = ns.ClientTables and ns.ClientTables.petBooks
    return type(t) == "table" and type(t.tame) == "table" and t.tame or nil
end

function Tame.HunterFamily(id)
    local t = TameTable()
    id = Num(id)
    local mask = t and id and Num(t[id])
    return mask and mask > 0 and mask or nil
end

function Tame.Families()
    local out = {}
    for id in pairs(TameTable() or {}) do
        if Tame.HunterFamily(id) then out[#out + 1] = id end
    end
    table.sort(out)
    return out
end

--[[
    Familie aus dem Namen vermuten (Lexikon, 22.12.2026; Spieltest des Nutzers: „nachsäbler aber keine familie“):
    der Familienname laut Client steckt im Namen, oder eines der Stichwörter je Familie. Die Stichwörter sind eigene
    Wörter (keine Liste eines fremden Addons, Leitlinie 10), je Familien-ID des Clients (CreatureFamily, laut wago.tools
    Produkt wowf Build 1.60.1.71427, tools/daten/wago/begleiter.lua), Deutsch und Englisch; es gewinnt das Grundwort am
    Ende des Namens („Netzweber“ → Spinne, „Silbermähnenheuler“ → Wolf). Daten und Regel: Wissen/TameWords.lua.
    Kein Treffer: nil – das Lexikon sagt dann ehrlich „unbekannt“ und blendet das Tier ab Werk aus.
    Tame.FAMILY_NOT: Wörter, die ein Stichwort nur zufällig enthalten (Review vom 22.12.2026: „Stallion“ → lion,
    „Battle“ → bat); sie werden vor dem Abgleich aus dem Namen genommen.
    Tame.NOT_TAMEABLE: Namen, die nie ein zähmbares Tier sind (Spieltest vom 22.12.2026: „Bärengestalt (Nachtelfdruide)“
    – Gestalt-NPCs der Druiden) → nil.
]]
Tame.FAMILY_NOT = Core.TameWords.NOT                -- Daten: Wissen/TameWords.lua (gemeinsam mit dem Prüfwerkzeug)
Tame.NOT_TAMEABLE = Core.TameWords.NOT_TAMEABLE
Tame.GUESS_RETRY = 10
Tame.FAMILY_WORDS = Core.TameWords.FAMILY

local guessWords
local function Fold(s)
    local Q = Core.Sources and Core.Sources.Questie
    if Q and Q.Fold then return Q.Fold(s) end
    return s:lower()
end
function Tame.GuessFamily(name)
    if Core.IsSecret(name) or type(name) ~= "string" or name == "" then return nil end
    local words = guessWords
    if not words then
        words = {}
        local complete = true
        for _, fam in ipairs(Tame.Families()) do
            local fname = Tame.FamilyName(fam)
            if type(fname) == "string" and fname ~= "" and fname:sub(1, 1) ~= "#" then words[#words + 1] = { fam, Fold(fname) }
            else complete = false end
            for _, w in ipairs(Tame.FAMILY_WORDS[fam] or {}) do words[#words + 1] = { fam, Fold(w) } end
        end
        -- ganz merken, wenn der Client alle Familiennamen nennt; sonst nur Tame.GUESS_RETRY Sekunden (nicht je Aufruf neu)
        if complete then guessWords = words
        else
            guessWords = words
            local timer = rawget(_G, "C_Timer")
            if timer and timer.After then timer.After(Tame.GUESS_RETRY, function() if guessWords == words then guessWords = nil end end) end
        end
    end
    return Core.TameWords.Match(Fold(name), words)
end
function Tame.ForgetGuess() guessWords = nil end

-- Name und Symbol einer Familie laut Client (C_CreatureInfo.GetCreatureFamilyInfo), ohne Antwort „#id“ bzw. Zähmen
local function FamilyInfo(id)
    local api = G("C_CreatureInfo")
    local fn = type(api) == "table" and api.GetCreatureFamilyInfo
    if type(fn) ~= "function" or not Num(id) then return nil end
    local ok, info = pcall(fn, Num(id))
    if not ok or IsSecret(info) or type(info) ~= "table" then return nil end
    return info
end

function Tame.FamilyName(id)
    local info = FamilyInfo(id)
    local name = info and Plain(info.name)
    return type(name) == "string" and name ~= "" and name or ("#" .. tostring(id))
end

function Tame.FamilyIcon(id)
    local info = FamilyInfo(id)
    local icon = info and Plain(info.iconFile)
    return (type(icon) == "string" or type(icon) == "number") and icon or Tame.ICON
end

---------------------------------------------------------------------------
-- Einheiten
---------------------------------------------------------------------------

local function Yes(fn, ...)
    if type(fn) ~= "function" then return false end
    local ok, v = pcall(fn, ...)
    return ok and not IsSecret(v) and v == true
end

function Tame.Unit(unit)
    if IsSecret(unit) or type(unit) ~= "string" or unit == "" then return nil end
    if Yes(G("UnitIsPlayer"), unit) then return nil end
    local PS = Core.PetSpells
    local family, familyName
    if PS and PS.Family then family, familyName = PS.Family(unit) end
    if not Tame.HunterFamily(family) then return nil end
    local info = { family = family, familyName = familyName }
    local level = Num(Core.Call(G("UnitLevel"), unit))
    if level and level > 0 then info.level = level elseif level == -1 then info.skull = true end
    if Yes(G("UnitIsUnit"), unit, "pet") then
        info.own = true
        return info
    end
    if Yes(G("UnitPlayerControlled"), unit) or Yes(G("UnitIsOtherPlayersPet"), unit) then
        -- Begleiter eines anderen Jägers: Spieltest vom 21.12.2026 – die GUID eines Begleiters trägt in Forever die
        -- Vorlage 165189 aller Jäger-Begleiter, nicht das gezähmte Tier (bei wago.tools in keiner Creature-Tabelle).
        -- Darum keine NPC-ID; der Name (ab Werk der des gezähmten Tiers) führt zu gleichnamigen eigenen Sichtungen.
        info.pet = true
        local name = Plain(Core.Call(G("UnitName"), unit))
        info.name = type(name) == "string" and name ~= "" and name or nil
        info.petLevel, info.level, info.skull = info.level, nil, nil   -- die Stufe des Begleiters, nicht des Tiers
        return info
    end
    local K = DB() and DB().Keys
    info.npc = K and K.Npc and K.Npc(unit) or nil
    return info
end

function Tame.Row(npc)
    local D = DB()
    if not (D and Num(npc)) then return nil end
    local row, info = D.Get("npc", Num(npc))
    if type(row) ~= "table" then return nil end
    return row, info
end

---------------------------------------------------------------------------
-- Merken beim Überfahren
---------------------------------------------------------------------------

local seen, seenN = {}, 0

function Tame.ForgetSession() seen, seenN = {}, 0 end

function Tame.Note(unit)
    local D = DB()
    if not (D and D.Collecting and D.Collecting()) then return false end
    local info = Tame.Unit(unit)
    if info and info.pet then
        -- fremder Begleiter: nur sein Leben als Messung seiner Familie (PetStrength), kein Satz unter einer NPC-ID
        local P = Core.PetStrength
        return P and P.Note and P.Note(unit, false) or false
    end
    if not (info and info.npc and not info.own) then return false end
    -- Name der Kreaturart „Wildtier“ für die Server-Abfrage (Core.NpcInfo) an einem echten Tier mit Jäger-Familie
    if Core.NpcInfo and Core.NpcInfo.NoteUnit then Core.NpcInfo.NoteUnit(unit) end
    local guid = Plain(Core.Call(G("UnitGUID"), unit))
    if type(guid) ~= "string" or seen[guid] then return false end
    if seenN >= Tame.SEEN_MAX then seen, seenN = {}, 0 end
    seen[guid], seenN = true, seenN + 1
    local before = Tame.Row(info.npc)
    local changed = not (before and Num(before.pf) == info.family)
    do
        D.Observe("npc", info.npc, { pf = info.family, bst = 1 })   -- bst: Wildtier (Core.NpcInfo)
        D.SetText("npc", info.npc, Core.Call(G("UnitName"), unit))
        -- Seltene Gegner setzt Discovery.OnUnit schon an ihren Ort (Messart 4, Entdecker-Wissen) – nicht doppelt zählen
        local class = Plain(Core.Call(G("UnitClassification"), unit))
        local Dis = Core.Discovery
        local K = D.Keys
        if not (Dis and Dis.RARE and Dis.RARE[class]) and Dis and Dis.Place and K and K.PlayerSpot then
            Dis.Place((K.PlayerSpot()), "npc", info.npc, 4)
        end
    end
    -- Nachricht nur bei neuer Angabe (neues Tier, andere Familie): eine Gegend voller
    -- Plaketten baut sonst die offene Ansicht „Wo kommt was“ ständig neu auf (Review vom 21.12.2026)
    if changed then Core.Fire("TAME_CHANGED", info.npc) end
    return changed
end

-- Aufräumen (21.12.2026): Die erste Fassung (#1090) merkte fremde Begleiter unter der NPC-ID ihrer GUID – laut
-- Spieltest die gemeinsame Vorlage 165189, nicht das Tier. Solche Sätze (Feld pet) verlieren Familie und Merker; was
-- sonst im Satz steht (etwa Stufen), bleibt; hatte ein echtes Wildtier zugleich das Feld pet, kommt seine Familie beim
-- nächsten Überfahren wieder. Einmal je Ablage (Merker meta.marks.tamePetRows); force: trotzdem (Prüfungen).
function Tame.CleanPetRows(force)
    local D = DB()
    if not (D and D.KeysOf and D.Change) then return 0 end
    local meta = D.Meta and D.Meta()
    local marks = type(meta) == "table" and (type(meta.marks) == "table" and meta.marks or {}) or nil
    if marks and marks.tamePetRows and not force then return 0 end
    local n = 0
    for _, npc in ipairs(D.KeysOf("npc")) do
        local row = D.Get("npc", npc)
        if type(row) == "table" and row.pet ~= nil then
            if D.Change("npc", { npc }, function(r) r.pet, r.pf = nil, nil end) then n = n + 1 end
        end
    end
    if marks and not (D.Frozen and D.Frozen()) then
        meta.marks = marks
        marks.tamePetRows = true
    end
    return n
end
Core.Listen("DB_READY", function() Core.Try(nil, "Tame.CleanPetRows", Tame.CleanPetRows) end, "ezCore.Tame")

local function NoteSafe(unit) Core.Try(nil, "Tame.Note", Tame.Note, unit) end
ns.On("UPDATE_MOUSEOVER_UNIT", function() NoteSafe("mouseover") end)
ns.On("PLAYER_TARGET_CHANGED", function() NoteSafe("target") end)
ns.On("NAME_PLATE_UNIT_ADDED", function(_, unit) NoteSafe(unit) end)

---------------------------------------------------------------------------
-- Zähmversuch: Ziel beim Zauber merken, Fehlertext bzw. neuer Begleiter ist das Ergebnis
---------------------------------------------------------------------------

-- Ablauf (Review vom 21.12.2026): Die Fehler PETTAME_* entstehen beim Prüfen des Zaubers – er scheitert dann, ohne zu
-- starten (UNIT_SPELLCAST_SENT, dann UI_ERROR_MESSAGE bzw. UNIT_SPELLCAST_FAILED, kein START). Darum beginnt der Versuch
-- bei SENT (Ziel: dein Ziel, nur wenn Blizzards Zielname dazu passt – ein Makro mit @mouseover zähmt ein anderes Tier),
-- ein Fehlertext zählt nur bis Tame.ERROR_SECONDS danach bzw. nach FAILED, ein Abbruch (INTERRUPTED, FAILED_QUIET)
-- beendet ihn, und ein neuer Begleiter derselben Familie zählt bis Tame.ATTEMPT_SECONDS nach SENT als gezähmt.
-- Welcher Fehlertext zuletzt nach einem Zähmversuch kam, zeigt „/ez debug pruefe zaehmen“ (Tame.lastError).
Tame.ERROR_SECONDS = 3
local attempt                     -- { npc, family, at, failedAt, guid }
local sent                        -- letztes SENT von 1515: { guid, at } (auch ohne Versuch, für den Rückfall über START)

function Tame.Attempt() return attempt end

local function IsTame(unit, spellID)
    return unit == "player" and not IsSecret(spellID) and Num(spellID) == Tame.SPELL
end

local function Guid(v) return not IsSecret(v) and type(v) == "string" and v ~= "" and v or nil end

-- Gehört ein Ereignis mit castGUID zum laufenden Versuch? Sind beide GUIDs lesbar und verschieden: nein (zweiter Druck
-- während des Zauberns, Review vom 21.12.2026); fehlt eine: ja (wie ohne GUID)
local function Same(castGUID)
    local a, b = attempt and attempt.guid, Guid(castGUID)
    return not (a and b and a ~= b)
end

-- Ereignisse rund um den Zähmzauber (für „/ez debug pruefe zaehmen“: Reihenfolge im Spiel ungeprüft)
Tame.LOG_MAX = 10
Tame.log = {}
local lastTameEvent = -math.huge
local function Log(text)
    local log = Tame.log
    log[#log + 1] = ("%.1f %s"):format(Core.Uptime(), text)
    if #log > Tame.LOG_MAX then table.remove(log, 1) end
end

-- Beginn: SENT (mit Zielname) bzw. START/CHANNEL_START als Rückfall, wenn zu diesem Zauber kein SENT kam
function Tame.OnCastSent(unit, targetName, castGUID, spellID)
    if not IsTame(unit, spellID) then return end
    lastTameEvent = Core.Uptime()
    if targetName ~= false then
        sent = { guid = Guid(castGUID), at = Core.Uptime() }
        Log("SENT")
    end
    attempt = nil
    local info = Tame.Unit("target")
    if not (info and info.npc and not info.pet and not info.own) then return end
    local name = Plain(Core.Call(G("UnitName"), "target"))
    if type(targetName) == "string" and not IsSecret(targetName) and targetName ~= "" and type(name) == "string"
        and name ~= targetName then
        return
    end
    attempt = { npc = info.npc, family = info.family, at = Core.Uptime(), guid = Guid(castGUID),
        name = type(name) == "string" and name ~= "" and name or nil }
end

Tame.SENT_SECONDS = 2             -- ein START so kurz nach SENT gehört zu diesem SENT (ohne lesbare castGUID)
function Tame.OnCastStart(unit, castGUID, spellID)
    if not IsTame(unit, spellID) then return end
    Log("START")
    lastTameEvent = Core.Uptime()
    if attempt then return end
    local g = Guid(castGUID)
    if sent and ((g and sent.guid and g == sent.guid) or Core.Uptime() - sent.at <= Tame.SENT_SECONDS) then return end
    Tame.OnCastSent(unit, false, castGUID, spellID)
end

function Tame.OnCastFailed(unit, castGUID, spellID)
    if not IsTame(unit, spellID) then return end
    Log("FAILED")
    lastTameEvent = Core.Uptime()
    if attempt and Same(castGUID) then attempt.failedAt = Core.Uptime() end
end

function Tame.OnCastInterrupted(unit, castGUID, spellID, what)
    if not IsTame(unit, spellID) then return end
    Log(what or "INTERRUPTED")
    lastTameEvent = Core.Uptime()
    if Same(castGUID) then attempt = nil end
end

local function Record(result)
    local a = attempt
    attempt = nil
    if not a then return false end
    local D = DB()
    if not (D and D.Collecting and D.Collecting()) then return false end
    D.Observe("npc", a.npc, { pf = a.family, tame = result, tameLv = Core.PlayerLevel() })
    Core.Fire("TAME_CHANGED", a.npc)
    return true
end

-- Fehlertext des Clients → Ergebnis oder nil (gesperrt oder nichts über das Tier)
function Tame.ErrorResult(message)
    if IsSecret(message) or type(message) ~= "string" then return nil end
    for key, result in pairs(Tame.ERRORS) do
        local text = G(key)
        if type(text) == "string" and not IsSecret(text) and text == message then return result end
    end
    return nil
end

function Tame.OnError(message)
    if Core.Uptime() - lastTameEvent <= Tame.ERROR_SECONDS + 2 then
        Log("FEHLER " .. (not IsSecret(message) and type(message) == "string" and message or "gesperrt"))
        if not IsSecret(message) and type(message) == "string" then Tame.lastError = message end
    end
    if not attempt then return false end
    local now = Core.Uptime()
    local since = math.min(now - attempt.at, attempt.failedAt and (now - attempt.failedAt) or math.huge)
    if since > Tame.ERROR_SECONDS then return false end
    local result = Tame.ErrorResult(message)
    if not result then return false end
    return Record(result)
end

-- Neuer Begleiter kurz nach dem Zauber: gezähmt, wenn er die Familie des Ziels hat (und, wo die GUID es sagt, dasselbe Tier)
function Tame.OnPet()
    if not attempt then return false end
    if attempt.failedAt then return false end      -- ein gescheiterter Zauber bringt keinen Begleiter
    if Core.Uptime() - attempt.at > Tame.ATTEMPT_SECONDS then
        attempt = nil
        return false
    end
    local info = Tame.Unit("pet")
    if not (info and info.own and info.family == attempt.family) then return false end
    -- Die GUID des Begleiters trägt in Forever die Vorlage 165189, nicht das Tier (Spieltest vom 21.12.2026: darum blieb
    -- der gezähmte Eber ungemerkt). Ein frisch gezähmtes Tier trägt aber seinen Namen – der muss passen, wo beide lesbar
    -- sind.
    local name = Plain(Core.Call(G("UnitName"), "pet"))
    if attempt.name and type(name) == "string" and name ~= "" and name ~= attempt.name then return false end
    return Record("ok")
end

ns.OnUnit("UNIT_SPELLCAST_SENT", "player", function(_, unit, target, castGUID, spellID)
    Core.Try(nil, "Tame.Cast", Tame.OnCastSent, unit, target, castGUID, spellID)
end)
ns.OnUnit("UNIT_SPELLCAST_START", "player", function(_, unit, castGUID, spellID)
    Core.Try(nil, "Tame.Cast", Tame.OnCastStart, unit, castGUID, spellID)
end)
ns.OnUnit("UNIT_SPELLCAST_CHANNEL_START", "player", function(_, unit, castGUID, spellID)
    Core.Try(nil, "Tame.Cast", Tame.OnCastStart, unit, castGUID, spellID)
end)
ns.OnUnit("UNIT_SPELLCAST_FAILED", "player", function(_, unit, castGUID, spellID)
    Core.Try(nil, "Tame.Cast", Tame.OnCastFailed, unit, castGUID, spellID)
end)
ns.OnUnit("UNIT_SPELLCAST_INTERRUPTED", "player", function(_, unit, castGUID, spellID)
    Core.Try(nil, "Tame.Cast", Tame.OnCastInterrupted, unit, castGUID, spellID, "INTERRUPTED")
end)
ns.OnUnit("UNIT_SPELLCAST_FAILED_QUIET", "player", function(_, unit, castGUID, spellID)
    Core.Try(nil, "Tame.Cast", Tame.OnCastInterrupted, unit, castGUID, spellID, "FAILED_QUIET")
end)
ns.On("UI_ERROR_MESSAGE", function(_, _, message) Core.Try(nil, "Tame.Error", Tame.OnError, message) end)
ns.OnUnit("UNIT_PET", "player", function() Core.Try(nil, "Tame.Pet", Tame.OnPet) end)

---------------------------------------------------------------------------
-- Bewertung (Pfeil)
---------------------------------------------------------------------------

-- Namen der Fähigkeiten einer Familie (ohne Ränge) » { [Name] = true }
-- Namen der Fähigkeiten einer Familie (Ränge eines Zaubers zusammen) → { [Name] = true }, fehlend (IDs ohne Namen)
local function SpellNames(family)
    local PS = Core.PetSpells
    local set = PS and PS.FamilySpells and PS.FamilySpells(family)
    local out, missing = {}, 0
    for id in pairs(set or {}) do
        local name = Core.SpellName and Core.SpellName(id)
        if type(name) == "string" and name ~= "" then out[name] = true else missing = missing + 1 end
    end
    return out, missing
end

-- Fähigkeiten, die mehr als die Hälfte der Jägerfamilien lernt (Widerstände, Ducken, Knurren …) → { [Name] = true }.
-- „Lernt zusätzlich“ nennt nur, was eine Familie besonders hat – überall, wo das Urteil steht (Lexikon, Tooltip,
-- Namensplakette, Kartenpunkte); der Rest steht mit Umschalt da
-- (Spieltest vom 22.12.2026: „Lernt zusätzlich: Arkanwiderstand, Beißen, Ducken, …“ – das lernen fast alle)
local commonCache
function Tame.CommonSpells()
    if commonCache then return commonCache end      -- hängt nur an den Client-Tabellen (Review: je Urteil zu teuer)
    local count, fams, complete = {}, Tame.Families(), true
    for _, fam in ipairs(fams) do
        -- nur merken, wenn der Client jeden Namen schon kennt (Ränge heißen gleich und zählen nicht als fehlend)
        local names, missing = SpellNames(fam)
        if missing > 0 then complete = false end
        for name in pairs(names) do count[name] = (count[name] or 0) + 1 end
    end
    local out = {}
    for name, n in pairs(count) do if n * 2 > #fams then out[name] = true end end
    if #fams > 0 and complete then commonCache = out end
    return out
end

-- Was die Familie lernt und die deines Begleiters nicht (nach Namen sortiert)
function Tame.NewSpells(family, petFamily)
    local mine = petFamily and SpellNames(petFamily) or {}
    local out = {}
    for name in pairs((SpellNames(family))) do
        if not mine[name] then out[#out + 1] = name end
    end
    table.sort(out)
    return out
end

local function Add(reasons, text, role, detail) reasons[#reasons + 1] = { text, role or "normal", detail = detail or nil } end

-- Farben des Zähm-Urteils an EINER Stelle (22.12.2026; Nutzer: „den grauen text, vereinheitlichen, die wichtigsten
-- merkmale/unterschiede farbig?“): Rollen aus Core.Style.COLOR – dieselben wie die Pfeile (grün stärker, orange wie der
-- Pfeil nach unten schwächer). Tooltip, Namensplakette, Nachschlagewerk und Prüfschritt lesen sie hier.
Tame.COLORS = { better = "good", worse = "orange", equal = "highlight", learn = "blue", fit = "good", nofit = "orange",
    source = "hint", uncounted = "hint", ok = "good", no = "bad", later = "normal", family = "normal" }

-- Text in der Farbe eines Schlüssels aus Tame.COLORS (Farbcode im Text, für einzelne Teile einer Zeile)
function Tame.Paint(text, key)
    local role = Tame.COLORS[key] or key
    if role == "hint" then return Core.Grey(text) end
    local Style = Core.Style
    local painted = type(Style) == "table" and type(Style.ColorText) == "function" and Style.ColorText(role, text) or nil
    return painted or tostring(text)
end

-- Spielweise des Begleiters (22.12.2026; Nutzer auf die Frage nach Spielweise und Eignungsfilter: „Ja bitte“):
-- ezCoreDB.tame.petRole = "any" (ab Werk, der Pfeil wie bisher) | "tank" | "damage". Mit Tank zählen für den Pfeil nur
-- Leben und Rüstung, mit Schaden nur der Schaden (Tame.ROLE_PARTS); die Eignung der Familie sagt, ob sie passt.
Tame.ROLES = { "any", "tank", "damage" }
Tame.ROLE_PARTS = { tank = { "hp", "arm" }, damage = { "dps" } }
Tame.DEFAULTS = Core.OwnDefaults("tame", { petRole = "any" })
if Core.OwnRules then Core.OwnRules("tame", { choices = { petRole = Tame.ROLES } }) end

function Tame.PetRole()
    local t = Core.OwnSettings and Core.OwnSettings("tame")
    local r = t and t.petRole
    return Tame.ROLE_PARTS[r] and r or "any"
end

function Tame.SetPetRole(role)
    local t = Core.OwnSettings and Core.OwnSettings("tame")
    if not t then return false end
    t.petRole = Tame.ROLE_PARTS[role] and role or "any"
    Core.Fire("PET_STRENGTH_CHANGED")                -- Pfeile in Tooltip, Plakette, Liste und Karte neu
    return true
end

-- Verhältnis für den Pfeil nach Spielweise: Mittel der Teile der Spielweise; fehlen sie alle, das ganze Mittel
local function Weighted(cmp, role)
    local keys = Tame.ROLE_PARTS[role]
    if not keys then return cmp.ratio, nil end
    local sum, used = 0, {}
    for _, k in ipairs(keys) do
        if cmp[k] then sum, used[#used + 1] = sum + cmp[k], k end
    end
    if #used == 0 then return cmp.ratio, false end
    return sum / #used, true, used
end

-- Auswahl „Begleiter für“ auf einer Einstellungsseite (ezMerchant, „Feinheiten“ bei den Zähm-Schaltern); Wert in ezCore
function Tame.AddSettings(page)
    if type(page) ~= "table" or type(page.ProxyDropdown) ~= "function" then return nil end
    return page:ProxyDropdown("tamePetRole", function()
        return { { "any", L.TAME_PETROLE_any }, { "tank", L.TAME_ROLE_tank }, { "damage", L.TAME_ROLE_damage } }
    end, function() return Tame.PetRole() end, function(v) Tame.SetPetRole(v) end,
        { default = "any", label = L.OPT_tamePetRole, tooltip = L.OPT_tamePetRole_TIP,
          shown = function() return Core.PlayerClass() == "HUNTER" end })
end

-- Eignung der Familie als Text (abgeleitet aus den Familienwerten des Clients; nur Anzeige, der Pfeil bleibt die Stärke)
function Tame.RoleName(family)
    local St = Core.PetStrength
    local role = St and St.Role and St.Role(family)
    return role and L["TAME_ROLE_" .. role] or nil, role
end

--[[
    Merkmale je Jäger-Familie (22.12.2026, Lexikon; Nutzer: „filter wie tank/schaden --> weiter spezifizieren? sowas wie
    gift und co? überdenke“): aus den Client-Tabellen dieses Builds (Wissen/Client/PetBooks.lua, Feld traits, erzeugt in
    tools/wago_ausliefern.lua A.PetTraits): die besonderen Fähigkeiten der Familie (Zauber, die höchstens vier
    Jäger-Familien lernen) und ihre Wirkungen; „Fernkampf“ heißt eine besondere Fähigkeit mit über 10 m Reichweite gegen den
    Gegner (Nutzer am 22.12.2026: „Ja (Empfohlen)“). Ein Kennzeichen „exotisch“ führt der Build nicht.
    Eine Stelle für Tooltip, Namensplakette, Filter und Vergleich (Leitlinie 2).
      Tame.Traits(familie)  → { spells = { Zauber … }, kinds = { "dot" … }, names = { Name der Fähigkeit … } } | nil
      Tame.TraitName(art)   → Text | nil;  Tame.TRAIT_KINDS: alle Arten in fester Reihenfolge
]]
Tame.TRAIT_KINDS = { "dot", "slow", "root", "stun", "aoe", "weaken", "group", "move", "stealth", "defense", "ranged" }
local KNOWN_KIND = {}
for _, k in ipairs(Tame.TRAIT_KINDS) do KNOWN_KIND[k] = true end
function Tame.TraitName(kind)
    return KNOWN_KIND[kind] and L["TAME_TRAIT_" .. kind] or nil
end
local function TraitTable() local t = ns.ClientTables and ns.ClientTables.petBooks return type(t) == "table" and type(t.traits) == "table" and t.traits or nil end
-- Arten, die eine Familie dieses Builds trägt (Filter: nur sie anbieten; „Betäuben“ hat heute keine)
function Tame.TraitKindsInUse()
    local set, out = {}, {}
    for _, row in pairs(TraitTable() or {}) do
        for kind in tostring(type(row) == "table" and row[2] or ""):gmatch("[^,]+") do set[kind] = true end
    end
    for _, k in ipairs(Tame.TRAIT_KINDS) do if set[k] then out[#out + 1] = k end end
    return out
end
local traitCache = {}
function Tame.Traits(family)
    family = Num(family)
    if not family then return nil end
    local out = traitCache[family]
    if out == false then return nil end
    if not out then
        local row = (TraitTable() or {})[family]
        if type(row) ~= "table" then traitCache[family] = false return nil end
        out = { spells = {}, kinds = {}, names = {} }
        for _, id in ipairs(type(row[1]) == "table" and row[1] or {}) do out.spells[#out.spells + 1] = id end
        for kind in tostring(row[2] or ""):gmatch("[^,]+") do out.kinds[#out.kinds + 1] = kind end
        traitCache[family] = out          -- Arten und Zauber sofort; Namen bei Bedarf nachladen
    end
    if not out.namesDone and #out.spells > 0 then
        local names, seen, all = {}, {}, true
        for _, id in ipairs(out.spells) do
            local name = Core.SpellName and Core.SpellName(id) or nil
            if Core.IsSecret(name) or type(name) ~= "string" or name == "" then all = false
            elseif not seen[name] then seen[name] = true names[#names + 1] = name end
        end
        out.names, out.namesDone = names, all
    end
    return out
end
function Tame.ForgetTraits() traitCache, commonCache = {}, nil end
-- Text der Merkmale: „Schaden über Zeit, Verlangsamen“ | nil
function Tame.TraitText(family)
    local tr = Tame.Traits(family)
    if not tr or #tr.kinds == 0 then return nil end
    local parts = {}
    for _, k in ipairs(tr.kinds) do parts[#parts + 1] = Tame.TraitName(k) or k end
    return table.concat(parts, ", ")
end

--[[
    Futter je Jäger-Familie (22.12.2026, Lexikon; Nutzer: ItemPetFood laden „Ja (Empfohlen)“, danach „Frisst: …“ und ein
    Filter „Futter“): Futter-Maske der Familie (CreatureFamily.PetFoodMask, Feld tame) und Namen der Sorten (ItemPetFood,
    Feld foods, deutsch und englisch) aus Wissen/Client/PetBooks.lua. Bit Sorte − 1 der Maske heißt „frisst diese Sorte“.
      Tame.Foods(familie)   → { Sorte … } (aufsteigend) | nil;  Tame.FoodName(sorte) → Text | nil
      Tame.FoodText(familie) → „Fleisch, Fisch“ | nil;  Tame.FoodsInUse() → { Sorte … }, die eine Jäger-Familie frisst
]]
local function FoodTable() local t = ns.ClientTables and ns.ClientTables.petBooks return type(t) == "table" and type(t.foods) == "table" and t.foods or nil end
function Tame.FoodName(kind)
    local row = (FoodTable() or {})[Num(kind) or 0]
    if type(row) ~= "table" then return nil end
    return (Core.IsGerman() and row[2]) or row[1]
end
function Tame.Foods(family)
    local mask = Tame.HunterFamily(family)
    if not mask or not FoodTable() then return nil end
    local out = {}
    for kind = 1, 31 do
        -- auch ein Bit ohne Namen zählt (FoodText nennt dann die Nummer statt die Sorte zu verschweigen)
        if bit.band(mask, bit.lshift(1, kind - 1)) ~= 0 then out[#out + 1] = kind end
    end
    return #out > 0 and out or nil
end
function Tame.FoodText(family)
    local list = Tame.Foods(family)
    if not list then return nil end
    local parts = {}
    for _, k in ipairs(list) do parts[#parts + 1] = Tame.FoodName(k) or tostring(k) end
    return table.concat(parts, ", ")
end
function Tame.FoodsInUse()
    local set, out = {}, {}
    for _, id in ipairs(Tame.Families()) do
        for _, k in ipairs(Tame.Foods(id) or {}) do set[k] = true end
    end
    for k in pairs(set) do out[#out + 1] = k end
    table.sort(out)
    return out
end

-- Kopfzeile eines Urteils (Tooltip in ezMerchant, Lexikon in ezLexicon; seit dem 22.12.2026 hier, Leitlinie 2):
-- grün = stärker als dein Begleiter, orange nach unten = schwächer, gelb = erst ab deiner Stufe → Text, Rolle
function Tame.Head(verdict)
    local C = Tame.COLORS or {}
    local kind = type(verdict) == "table" and verdict.kind or nil
    if kind == "green" then return Core.ArrowIcon("green") .. " " .. L.TAME_HEAD_GOOD, C.better or "good" end
    if kind == "down" then return Core.ArrowIcon("down") .. " " .. L.TAME_HEAD_DOWN, C.worse or "orange" end
    if kind == "yellow" then return Core.ArrowIcon("yellow") .. " " .. L.TAME_HEAD_LATER, C.later or "normal" end
    return L.TAME_HEAD_NO, "hint"
end

local function Pct(v) return (v >= 0 and "+" or "−") .. Core.Percent(math.abs(v)) end

-- Schluss jedes Urteils, immer in dieser Reihenfolge: Eignung (farbig nach Spielweise), Kappung, „Lernt zusätzlich“
-- (hervorgehoben), Erklärungen zum Vergleich (out.tail), eine kurze Quellzeile; die langen Erklärungen nur ausführlich
-- (detail = true: Tooltip mit Umschalt bzw. „Tooltips ausführlich“, Prüfschritt)
local function Extras(out, family)
    local name, role = Tame.RoleName(family)
    local m = role and Core.PetStrength.Mods(family)
    if name and m then
        out.role = role
        local want = Tame.PetRole()
        if want == "any" then
            Add(out.reasons, L.TAME_ROLE:format(name), Tame.COLORS.equal)
        else
            local fits = role == want
            out.fits = fits
            Add(out.reasons, fits and L.TAME_ROLE_FITS:format(name) or L.TAME_ROLE_NOFIT:format(name, L["TAME_ROLE_" .. want]),
                fits and Tame.COLORS.fit or Tame.COLORS.nofit)
            -- die Eignung bestimmt den Pfeil mit: passt die Familie nicht, nie grün (Review vom 22.12.2026)
            if not fits and out.kind == "green" then
                out.kind, out.capped = nil, true
                Add(out.reasons, L.TAME_ROLE_CAPPED, "hint")
            end
        end
        Add(out.reasons, L.TAME_ROLE_FROM:format(Pct(m.dmg), Pct(m.arm), Pct(m.hp)), "hint", true)
    end
    -- Merkmale der Familie (ausführlich): Wirkungen und besondere Fähigkeiten laut Client
    local traits = Tame.TraitText(family)
    local tr = Tame.Traits(family)
    local first = #out.reasons + 1
    if traits then Add(out.reasons, L.TAME_TRAITS:format(traits), "normal", true) end
    if tr and #tr.names > 0 then Add(out.reasons, L.TAME_TRAITS_SPELLS:format(table.concat(tr.names, ", ")), "normal", true) end
    if traits or (tr and #tr.names > 0) then Add(out.reasons, L.TAME_TRAITS_FROM, "hint", true) end
    -- als Merkmal-Zeilen kennzeichnen (das Lexikon zeigt sie in seinem eigenen Abschnitt, nicht doppelt)
    for i = first, #out.reasons do out.reasons[i].trait = true end
    if #out.new > 0 then
        local common, special, rest = Tame.CommonSpells(), {}, {}
        for _, name in ipairs(out.new) do
            if common[name] then rest[#rest + 1] = name else special[#special + 1] = name end
        end
        if #special > 0 then Add(out.reasons, L.TAME_ALSO_LEARNS:format(table.concat(special, ", ")), Tame.COLORS.learn) end
        if #rest > 0 then Add(out.reasons, L.TAME_ALSO_LEARNS_COMMON:format(table.concat(rest, ", ")), "hint", true) end
    end
    for _, t in ipairs(out.tail or {}) do Add(out.reasons, t[1], t[2], t[3]) end
    out.tail = nil
    Add(out.reasons, Tame.GuessSource(out, out.sourceShort or L.TAME_SRC_SHORT), Tame.COLORS.source)
    Add(out.reasons, L.TAME_SOURCE, "hint", true)
    if out.familyGuess then Add(out.reasons, L.TAME_SOURCE_GUESS, "hint", true) end
    out.sourced = true
end

-- Quellzeile bei nur vermuteter Familie (Lexikon, info.familyGuess; Spieltest vom 23.12.2026): sagt es dazu, auch wenn
-- die Zeile aus dem Vergleich kommt (gleiche Familie, Familienwerte, Messungen) → Text
function Tame.GuessSource(out, text)
    if type(out) ~= "table" or not out.familyGuess or type(text) ~= "string" then return text end
    if text:find(L.TAME_SRC_GUESS_MARK, 1, true) then return text end
    return text .. L.TAME_SRC_GUESS_ADD
end

-- Stufe eines Tiers für den Vergleich: die gelesene, sonst die niedrigste gemerkte bzw. laut Questie (ab ihr gibt es
-- zähmbare Tiere dieser Art; Review vom 21.12.2026)
local function LevelOf(info)
    return Num(info.level) or Num(info.lo) or (type(info.questie) == "table" and Num(info.questie.lo)) or nil
end

local Judge
function Tame.Verdict(info)
    local out = Judge(info)
    if out and not out.sourced and not (type(info) == "table" and info.own) then
        -- frühe Urteile (nicht zähmbar, zu hoch, kein Vergleich): dieselbe kurze Quellzeile am Ende, mit der Herkunft
        -- der Angabe (Zähmversuch, Stufe laut Client, Questie oder eigener Sichtung; Leitlinie 11)
        Add(out.reasons, Tame.GuessSource(out, out.sourceShort or L.TAME_SRC_SHORT), Tame.COLORS.source)
        Add(out.reasons, L.TAME_SOURCE, "hint", true)
        if out.familyGuess then Add(out.reasons, L.TAME_SOURCE_GUESS, "hint", true) end
        out.sourced = true
    end
    return out
end

-- Zeilen eines Urteils für eine Anzeige: ohne die ausführlichen, außer detail (Umschalt, Prüfschritt)
function Tame.Lines(verdict, detail)
    local out = {}
    for _, r in ipairs(type(verdict) == "table" and verdict.reasons or {}) do
        if detail or not r.detail then out[#out + 1] = r end
    end
    return out
end

function Judge(info)
    if Core.PlayerClass() ~= "HUNTER" or type(info) ~= "table" or not Tame.HunterFamily(info.family) then return nil end
    local out = { reasons = {}, new = {}, familyGuess = info.familyGuess and true or nil }
    local reasons = out.reasons
    if info.own then
        Add(reasons, L.TAME_OWN, "hint")
        return out
    end
    local result = info.tame
    if result == nil and Num(info.npc) then
        local row = Tame.Row(info.npc)
        result = row and row.tame or nil
    end
    local name = info.familyName or Tame.FamilyName(info.family)
    if result == "no" then
        out.sourceShort = L.TAME_SRC_TRY
        Add(reasons, L.TAME_NO, Tame.COLORS.no)
        return out
    elseif result == "exotic" then
        out.sourceShort = L.TAME_SRC_TRY
        Add(reasons, L.TAME_EXOTIC, Tame.COLORS.no)
        return out
    elseif result == "ok" then
        Add(reasons, L.TAME_OK, Tame.COLORS.ok)
    else
        Add(reasons, L.TAME_FAMILY:format(name), Tame.COLORS.family)
    end
    -- woher die Stufe kommt: gelesen (Client), sonst gemerkt (bei dir gesehen), sonst Questie
    out.sourceShort = Num(info.level) and L.TAME_SRC_SHORT or (Num(info.lo) or Num(info.hi)) and L.TAME_SRC_LV_SEEN
        or type(info.questie) == "table" and L.TAME_SRC_LV_QUESTIE or L.TAME_SRC_SHORT
    -- Familie nur vermutet (Lexikon: aus dem Namen, info.familyGuess): die Quelle sagt das, statt „laut Client“
    -- (Spieltest vom 23.12.2026: „Familie vermutet“ und darunter „Quelle: Familie laut Client“)
    if info.familyGuess then
        out.sourceShort = Num(info.level) and L.TAME_SRC_GUESS_LV_CLIENT
            or (Num(info.lo) or Num(info.hi)) and L.TAME_SRC_GUESS_LV_SEEN
            or type(info.questie) == "table" and L.TAME_SRC_GUESS_LV_QUESTIE or L.TAME_SRC_GUESS
    end
    if result == "high" then out.sourceShort = L.TAME_SRC_TRY end
    local me = Core.PlayerLevel() or 1
    if info.skull then                          -- Totenkopf (UnitLevel -1): weit über deiner Stufe
        out.kind = "yellow"
        Add(reasons, L.TAME_SKULL, "hint")
        return out
    end
    local level = LevelOf(info)
    if level and level > me then
        out.kind = "yellow"
        Add(reasons, L.TAME_LEVEL:format(level), "hint")
        return out
    end
    if result == "high" then
        -- Stufe unbekannt: zählt, ob du seit dem Versuch aufgestiegen bist
        local row = Num(info.npc) and Tame.Row(info.npc)
        local then_ = Num(info.tameLv) or (row and Num(row.tameLv))
        if not level and not (then_ and me > then_) then
            out.kind = "yellow"
            Add(reasons, L.TAME_HIGH, "hint")
            return out
        end
        Add(reasons, L.TAME_HIGH_NOW, "hint")
    end
    local PS = Core.PetSpells
    local petFamily = PS and PS.Family and PS.Family("pet") or nil
    if not petFamily and Yes(G("UnitExists"), "pet") then
        -- Begleiter da, Familie gesperrt: nicht bewerten
        Add(reasons, L.TAME_PET_LOCKED, "hint")
        return out
    end
    out.new = Tame.NewSpells(info.family, petFamily)
    if not petFamily then
        Add(reasons, L.TAME_NO_PET, "hint")
        Extras(out, info.family)
        return out
    end
    -- Stärke (Spielbefund vom 21.12.2026: „ob ein tier stärker ist“): Faktor der Familie (bei dir gemessen bzw. aus
    -- Beiträgen) × Erwartungswert der Stufe gegen die Werte deines Begleiters jetzt; bei gleicher Familie zählt nur die
    -- Stufe. Verglichen wird auf der höchsten Stufe, die du von diesem Tier zähmen kannst.
    local best = Num(info.level) or Num(info.hi) or (type(info.questie) == "table" and Num(info.questie.hi)) or level
    if not best then
        -- Stufe unbekannt (gesperrt, nie gesehen): nicht still auf deiner Stufe vergleichen (Review vom 21.12.2026)
        Add(reasons, L.TAME_LEVEL_UNKNOWN, "hint")
        Extras(out, info.family)
        return out
    end
    best = math.min(best, me)
    if info.atYourLevel then Add(reasons, L.TAME_AT_YOUR_LEVEL:format(best), "hint") end
    local St = Core.PetStrength
    local cmp = St and St.Compare and St.Compare(info.family, best) or nil
    if not cmp then
        Add(reasons, L.TAME_PET_STATS_LOCKED, "hint")
    elseif cmp.noExpected then
        Add(reasons, L.TAME_NO_EXPECTED, "hint")
    elseif cmp.missing then
        Add(reasons, L.TAME_NO_MEASURE:format(name), "hint")
    else
        local want = Tame.PetRole()
        local ratio, weighted, used = Weighted(cmp, want)
        out.petRole, out.weighted, out.weightedParts = want, weighted, used
        local pct = math.floor((ratio - 1) * 100 + 0.5)
        if pct >= Tame.STRONGER_PCT then
            out.kind = "green"
            Add(reasons, L.TAME_STRONGER:format(Core.Percent(pct)), Tame.COLORS.better)
        elseif pct <= -Tame.STRONGER_PCT then
            out.kind = "down"
            Add(reasons, L.TAME_WEAKER:format(Core.Percent(-pct)), Tame.COLORS.worse)
        else
            Add(reasons, L.TAME_EQUAL, Tame.COLORS.equal)
        end
        -- jeder Unterschied einzeln: grün besser, orange schlechter, grau, was für deine Spielweise nicht zählt
        local counts = {}
        for _, k in ipairs(weighted == true and used or {}) do counts[k] = true end
        local parts = {}
        local function Part(key, text, r)
            if r then
                local d = math.floor((r - 1) * 100 + 0.5)
                local piece = text:format((d >= 0 and "+" or "−") .. Core.Percent(math.abs(d)))
                if #parts == 0 then piece = piece:sub(1, 1):upper() .. piece:sub(2) end   -- erster Teil groß (englisch)
                local color = weighted == true and not counts[key] and "uncounted"
                    or d > 0 and "better" or d < 0 and "worse" or "equal"
                parts[#parts + 1] = Tame.Paint(piece, color)
            end
        end
        Part("hp", L.TAME_PART_HP, cmp.hp)
        Part("dps", L.TAME_PART_DPS, cmp.dps)
        Part("arm", L.TAME_PART_ARM, cmp.arm)
        if #parts > 0 then Add(reasons, table.concat(parts, Tame.Paint(", ", "equal")), Tame.COLORS.equal) end
        out.parts = cmp
        local tail = {}
        if weighted == true then
            local names = {}
            for _, k in ipairs(used) do names[#names + 1] = L["TAME_PARTNAME_" .. k] end
            tail[#tail + 1] = { L.TAME_WEIGHTED:format(L["TAME_ROLE_" .. want], table.concat(names, L.TAME_AND)), "hint" }
        elseif weighted == false then
            tail[#tail + 1] = { L.TAME_WEIGHTED_NONE:format(L["TAME_ROLE_" .. want]), "hint" }
        end
        -- Grundlage: kurz in der Quellzeile, ausführlich nur mit Umschalt (Leitlinie 11: die Herkunft bleibt sichtbar)
        if cmp.basis == "level" then
            out.sourceShort = L.TAME_SRC_LEVEL
            tail[#tail + 1] = { L.TAME_BY_LEVEL, "hint", true }
        elseif cmp.basis == "client" then
            out.sourceShort = L.TAME_SRC_CLIENT
            tail[#tail + 1] = { L.TAME_BY_CLIENT, "hint", true }
        elseif cmp.basis == "other" then
            out.sourceShort = L.TAME_SRC_OTHER:format(cmp.n or 0) .. (cmp.source == "ship" and L.TAME_FROM_SHIP or "")
            tail[#tail + 1] = { L.TAME_MEASURED_OTHER:format(cmp.n or 0) .. (cmp.source == "ship" and L.TAME_FROM_SHIP or ""),
                "hint", true }
        elseif cmp.source == "ship" then
            out.sourceShort = L.TAME_SRC_SHIP
            tail[#tail + 1] = { L.TAME_MEASURED_SHIP:format(name), "hint", true }
        else
            out.sourceShort = L.TAME_SRC_OWN:format(name, cmp.n or 0)
            tail[#tail + 1] = { L.TAME_MEASURED:format(name, cmp.n or 0), "hint", true }
        end
        out.tail = tail
    end
    Extras(out, info.family)
    return out
end

Tame.SOURCE = L.TAME_SOURCE

---------------------------------------------------------------------------
-- Nachschlagewerk: alle bekannten zähmbaren Tiere je Familie
---------------------------------------------------------------------------

local function Questie(npc)
    local S = Core.Sources
    local Q = S and S.Questie
    if not (Q and type(Q.Npc) == "function") then return nil end
    local ok, e = pcall(Q.Npc, npc)
    return ok and type(e) == "table" and e or nil
end

local function Entry(npc, row, source)
    local D = DB()
    -- Zähmversuche gelten nur bei dir (Leitlinie 11): aus Beiträgen anderer Spieler nie „bei dir gezähmt“
    local e = { npc = npc, family = Num(row.pf), tame = source == "own" and row.tame or nil,
        tameLv = source == "own" and Num(row.tameLv) or nil, source = source }
    local lv = type(row.lvls) == "table" and row.lvls or nil
    e.lo, e.hi = lv and Num(lv.lo), lv and Num(lv.hi)
    e.name = D.Text and D.Text("npc", npc) or nil
    e.places = {}
    local P = Core.Places
    if source == "own" and P and P.Of then
        for _, p in ipairs(P.Of("npc", npc)) do
            if Num(p.map) and Num(p.x) and Num(p.y) then e.places[#e.places + 1] = p end
        end
    end
    e.questie = Questie(npc)
    if e.questie then e.name = e.name or e.questie.name end
    if not e.name then
        local Ship = Core.Ship
        e.name = Ship and Ship.Name and Ship.Name("npc", npc) or ("#" .. npc)
    end
    return e
end

-- Zwischenspeicher (Review vom 21.12.2026): Known geht über alle NPC-Sätze und je Tier über alle Karten; die Ansicht
-- zeichnet oft neu. Neu gebaut nach TAME_CHANGED, nach dem Laden der Datenbank bzw. der Beiträge und spätestens nach
-- Tame.CACHE_SECONDS (neue Fundorte schon bekannter Tiere).
Tame.CACHE_SECONDS = 60
local cache, cacheAt, byNpc
function Tame.Forget() cache, byNpc = nil, nil end
Core.Listen("TAME_CHANGED", function() Tame.Forget() end, "ezCore.Tame")
Core.Listen("DB_READY", function() Tame.Forget() end, "ezCore.Tame")
Core.Listen("DB_SHIP_READY", function() Tame.Forget() end, "ezCore.Tame")

-- Ein Eintrag des Nachschlagewerks zu einem NPC (Zwischenspeicher wie Known) oder nil
function Tame.Entry(npc)
    Tame.Known()
    return byNpc and Num(npc) and byNpc[Num(npc)] or nil
end

function Tame.Known()
    if cache and Core.Uptime() - cacheAt <= Tame.CACHE_SECONDS then return cache end
    local D = DB()
    local out = { order = {} }
    byNpc = {}
    if not (D and D.KeysOf) then return out end
    local function Put(e)
        if not Tame.HunterFamily(e.family) then return end
        local list = out[e.family]
        if not list then
            list = {}
            out[e.family] = list
            out.order[#out.order + 1] = e.family
        end
        list[#list + 1] = e
        byNpc[e.npc] = e
    end
    local mine = {}
    for _, npc in ipairs(D.KeysOf("npc")) do
        local row = D.Get("npc", npc)
        if type(row) == "table" and Num(row.pf) then
            mine[npc] = true
            Put(Entry(npc, row, "own"))
        end
    end
    if D.ShippedKeys and D.Shipped then
        for _, npc in ipairs(D.ShippedKeys("npc")) do
            local row = not mine[npc] and D.Shipped("npc", npc) or nil
            if type(row) == "table" and Num(row.pf) then Put(Entry(npc, row, "ship")) end
        end
    end
    table.sort(out.order, function(a, b) return Tame.FamilyName(a) < Tame.FamilyName(b) end)
    for _, family in ipairs(out.order) do
        table.sort(out[family], function(a, b)
            local la, lb = a.lo or (a.questie and a.questie.lo) or 0, b.lo or (b.questie and b.questie.lo) or 0
            if la ~= lb then return la < lb end
            return tostring(a.name) < tostring(b.name)
        end)
    end
    cache, cacheAt = out, Core.Uptime()
    return out
end

---------------------------------------------------------------------------
-- Spielprüfung „/ez debug pruefe zaehmen“ (Entwicklerwerkzeug, Ausgabe deutsch): Familie, GUID-Form und NPC-ID der
-- Maus bzw. des Ziels – für die offene Frage, ob die GUID eines fremden Begleiters die NPC-ID des Tiers führt.
---------------------------------------------------------------------------

ns.On("PLAYER_LOGIN", function()
    local debug = Core.Debug
    if not (debug and debug.AddCheck) then return end
    debug.AddCheck("zaehmen", {
        owner = Core.name, combat = true,
        title = "Zähm-Empfehlung: Ziel bzw. Maus – Familie, GUID und NPC-ID",
        run = function(out)
            local unit = Core.Call(G("UnitExists"), "target") and "target" or "mouseover"
            out("Einheit", unit)
            local PS = Core.PetSpells
            local family, name = PS.Family(unit)
            out("Familie (UnitCreatureFamily)", family and (tostring(name) .. " (" .. family .. ")") or "keine oder gesperrt")
            out("Jäger-Familie laut Client (PetFoodMask)", family and (Tame.HunterFamily(family) or "nein") or "–")
            local guid = Core.Call(G("UnitGUID"), unit)
            if IsSecret(guid) then
                out("GUID", "gesperrt")
            else
                out("GUID-Art", type(guid) == "string" and (guid:match("^(%a+)%-") or "?") or "keine")
                out("NPC-ID aus der GUID", type(guid) == "string" and (Core.NpcID(guid) or "keine") or "–")
            end
            out("Begleiter eines anderen", tostring(Yes(G("UnitPlayerControlled"), unit) and not Yes(G("UnitIsUnit"), unit, "pet")))
            local info = Tame.Unit(unit)
            local row = info and info.npc and Tame.Row(info.npc)
            out("gemerkt", row and ("Familie " .. tostring(row.pf) .. ", Zähmversuch " .. tostring(row.tame or "keiner"))
                or info and info.own and "nein – dein Begleiter wird nie als Wildtier gemerkt (Absicht: seine GUID trägt eine Vorlage), nur gemessen"
                or info and info.pet and "nein – fremder Begleiter: nur sein Leben wird gemessen (Absicht)" or "nein")
            out("im Kampf (Werte deines Begleiters sind dann oft gesperrt; gemessen wird nur außerhalb)", tostring(Core.InCombat()))
            local v = info and Tame.Verdict(info)
            out("Pfeil", v and tostring(v.kind or "keiner") or "kein Jäger oder keine Jäger-Familie")
            -- dieselben Zeilen in derselben Reihenfolge wie im Tooltip, hier mit den ausführlichen (Rolle in Klammern)
            for i, r in ipairs(v and Tame.Lines(v, true) or {}) do
                out(("Urteil %d (%s%s)"):format(i, tostring(r[2]), r.detail and ", ausführlich" or ""), r[1])
            end
            out("Spielweise „Begleiter für“ (Pfeil nach)", Tame.PetRole() .. (Tame.ROLE_PARTS[Tame.PetRole()]
                and (" – zählt: " .. table.concat(Tame.ROLE_PARTS[Tame.PetRole()], ", ")) or " – alle Werte")
                .. (v and v.role and (", Eignung der Familie: " .. v.role) or "")
                .. (v and v.weighted == true and (", gewichtet nach " .. table.concat(v.weightedParts or {}, ", "))
                    or v and v.weighted == false and ", Wert der Spielweise fehlt – alle zählen" or "")
                .. (v and v.capped and ", grün gekappt (passt nicht)" or ""))
            out("letzter Fehlertext nach einem Zähmversuch", Tame.lastError or "keiner")
            local St = Core.PetStrength
            local m = St and St.Read("pet")
            out("dein Begleiter (Familie, Stufe, Leben, Schaden/s, Rüstung)", m and ("%s, %s, %s, %s, %s"):format(tostring(m.family),
                tostring(m.level), tostring(m.hp or "gesperrt"), m.dps and ("%.1f"):format(m.dps) or "gesperrt",
                tostring(m.armor or "gesperrt")) or "keiner gerufen oder gesperrt")
            local fam = info and info.family
            local f = fam and St and St.Factor(fam)
            local function F(v, n) return v and ("%.2f (%d×)"):format(v, n or 0) or "–" end
            out("gemessene Faktoren dieser Familie (Leben, Schaden, Rüstung, fremdes Leben)", f and ("%s, %s, %s, %s"):format(
                F(f.hp, f.n.hp), F(f.dps, f.n.dps), F(f.arm, f.n.arm), F(f.other, f.n.other)) or "keine")
            local mods = fam and St and St.Mods(fam)
            out("Familienwerte laut Client (Schaden, Rüstung, Leben in %)", mods and ("%+d, %+d, %+d"):format(mods.dmg, mods.arm,
                mods.hp) or "keine")
            local unitM = St and St.Read(unit)
            out("Leben der Einheit (UnitHealthMax)", unitM and tostring(unitM.hp or "gesperrt") or "–")
            out("Ereignisse um den Zähmzauber (Sekunden seit Start)", #Tame.log > 0 and table.concat(Tame.log, " | ") or "keine")
            local Q = Core.Sources and Core.Sources.Questie
            local e = info and info.npc and Q and Q.Npc and Q.Npc(info.npc)
            out("laut Questie", e and (("Stufe %s–%s, %s"):format(tostring(e.lo), tostring(e.hi), tostring(e.zone))) or "nichts")
        end,
    })
end)
