-- Stichwörter für die Vermutung der Familie aus dem Namen (Lexikon, 22.12.2026): eine Stelle für Core.Tame.GuessFamily
-- (Wissen/Tame.lua) und das Prüfwerkzeug tools/familien_abgleich.lua (Leitlinie 2). Eigene Wörter, Deutsch und Englisch,
-- je Familien-ID des Clients (CreatureFamily, laut wago.tools Produkt wowf Build 1.60.1.71427, tools/daten/wago/begleiter.lua)
-- – keine Liste eines fremden Addons (Leitlinie 10). Geprüft mit tools/familien_abgleich.lua gegen CMaNGOS classic-db
-- (GPL-3.0, Freigabe des Nutzers vom 22.12.2026, ROADMAP-Index). Quelle der Auswahl (Leitlinie 10): ein Teil der
-- Artnamen (etwa goretusk/geiferzahn, bonepaw/skelettpfote, lashtail/schmetterschwanz, thunderhawk) stammt aus der
-- Lücken-Liste dieses Abgleichs – Namensteile von Blizzard-Kreaturen laut CMaNGOS classic-db, englisch und deutsch
-- (locales/German), Stand 1.12. Die deutschen Formen sind noch nicht gegen die Namen des Forever-Builds geprüft
-- (Leitlinie 12; prüfbar zur Laufzeit über Questies Namen bzw. Core.NpcInfo). „aasfresser“ ist gestrichen: so heißen
-- Wölfe („Teufelspfotenaasfresser“) wie Aasvögel („Salzwüstenaasfresser“).
--   Deutsche Adjektive auf „-tiger“ („Mächtiger“, „Bösartiger“, „Tollwütiger“) sind keine Katze: ein Wort, das auf
--   „tiger“ endet und vor einem weiteren Wort steht (außer „der“, „des“, „von“, „of“), wird ausgeblendet (W.Adjectives).
--   W.NOT           Wörter, die ein Stichwort nur zufällig enthalten (werden vor dem Abgleich ausgeblendet)
--   W.NOT_TAMEABLE  Namen, die nie ein zähmbares Tier sind (Gestalt-NPCs der Druiden …) → keine Familie
--   W.FAMILY        [Familie] = { Stichwort … }
--   W.Match(name, wörter) → Familie | nil – name schon klein geschrieben (Fold), wörter = { { Familie, Wort } … };
--                   es gewinnt das Grundwort (der Treffer, der am weitesten hinten endet)
local W = {}

W.NOT = { "stallion", "keule", "battle", "combat", "acrobat", "bowl", "catacomb", "dandelion", "scatter", "bathe",
    "vindicator", "educator", "advocate", "catapult", "bearer", "bearded", "beard", "bärtig", "geber", "rebellion",
    "battalion", "medallion", "pavilion", "worgen", "spinner", "yowl", "heulend", "klageheul", "schweinehirt",
    "feuerweber", "dunkelweber", "netherweber", "gruftkriecher", "knochenkriecher" }
-- Reittier- und Begleiter-NPCs, Gestalten der Druiden (Abgleich vom 22.12.2026: „Riding Wolf“, „Frostsaber Companion“)
W.NOT_TAMEABLE = { "gestalt", " form", "riding", "reitwolf", "reittier", "companion", "swift ", "schnelle", "war wolf",
    "war raptor", "war saber", "kriegswolf", "kriegsraptor", "kriegssäbler", "tamed ", "gezähmt", "spirit", "polymorph",
    "stabled", "captured", "owlbeast", "eulenbestie", "quilboar", "stacheleber", "syndicate", "murloc",
    "gefährt", "reitfledermaus", "reitweitschreiter", "geisterwolf", "geistheuler", "ebergeist",
    -- Reittier-NPCs der Kopie „laut Server-Abgleich“ (23.12.2026: „Reitpferd (Rappe)“, „…saurierreittier“): keine Familie
    "reitpferd", "riding horse" }

-- Gattungswörter und Artnamen, nachgebessert nach dem Abgleich gegen CMaNGOS (tools/familien_abgleich.lua, 22.12.2026;
-- Quelle der Auswahl im Dateikopf); keine Eigennamen einzelner Kreaturen, wohl aber ganze Artnamen, wo das Grundwort
-- allein zu viel träfe (Windnatter: „vale screecher“, nicht „screecher“ – das sind auch Raptoren und Eulen)
W.FAMILY = {
    [1] = { "wolf", "worg", "coyote", "kojote", "howler", "howl", "heuler", "mastiff", "silvermane", "silbermähne",
            "black ravager", "schwarzer verheerer", "felpaw", "teufelspfote", "ghostpaw", "geisterpfote", "longtooth", "langzahn", "prairie stalker", "präriepirscher" },  -- Wolf
    [2] = { "katze", "säbler", "tiger", "panther", "luchs", "puma", "löwe", "jaguar", "leopard",
            "cat", "saber", "lynx", "lion", "prowler", "cougar", "savannah", "savannen", "moonstalker", "mondpirscher",
            "tigress", "ridge stalker", "ridge huntress", "kammpirscher", "kammjägerin", "crag stalker", "klippenpirscher", "twilight runner", "mondlichtläufer", "duskstalker", "dämmerpirscher", "zulian stalker", "zulianischer pirscher", "zulian cub", "zulianisches junges", "flachlandstreuner" },  -- Katze
    [3] = { "spinne", "tarantel", "witwe", "spider", "tarantula", "widow", "recluse", "lurker", "lauerer", "weber",
            "venomspitter", "giftspucker",
            "moss creeper", "mooskrabbler", "plains creeper", "ebenenkrabbler", "cave creeper", "höhlenkrabbler", "darkfang creeper", "dunkelzahnkrabbler", "mist creeper", "nebelkrabbler", "venomfang", "leech stalker", "egelpirscher", "moss stalker", "moospirscher", "cave stalker", "höhlenpirscher", "rock stalker", "forest stalker", "waldpirscher", "wildthorn stalker", "wilddornpirscher", "sand skitterer", "sandhuscher" },                                          -- Spinne
    [4] = { "bär", "grizzly", "bear",
            "shardtooth", "splitterzahn", "ironfur", "eisenfell", "thistle cub", "angerclaw", "wutklaue" },                                               -- Bär
    [5] = { "eber", "keiler", "boar", "goretusk", "geiferzahn", "swine", "schwein" },  -- Eber
    [6] = { "krokilisk", "crocolisk" },                                               -- Krokilisk
    [7] = { "geier", "bussard", "aasvogel", "kondor", "vulture", "buzzard", "condor", "carrion bird", "swoop",
            "sturzflieger" },                                                  -- Aasvogel
    [8] = { "krabbe", "crab", "crawler", "kriecher", "crustacean", "krustentier" },    -- Krebs
    [9] = { "gorilla", "silberrücken", "silverback", "thunderer", "donnerer" },       -- Gorilla
    [11] = { "raptor", "lashtail", "schmetterschwanz", "scytheclaw", "sensenklaue", "razormaw", "scharfzahn" },  -- Raptor
    [12] = { "schreiter", "laufvogel", "strider" },                                   -- Weitschreiter
    [20] = { "skorpid", "skorpion", "scorpid", "scorpion" },                          -- Skorpid
    [21] = { "schildkröte", "schnappkiefer", "turtle", "tortoise", "snapjaw" },       -- Schildkröte
    [24] = { "fledermaus", "bat", "nachtsauger", "bloodseeker", "blutsucher",
            "blood seeker", "blind hunter", "blinder jäger", "dark screecher", "dunkelkreischer" },       -- Fledermaus
    [25] = { "hyäne", "hyena", "bonepaw", "skelettpfote", "blisterpaw", "eiterpfote", "snickerfang", "kicherfang",
            "packhound", "rudelhund", "tracking hound", "fährtenleserhund" },        -- Hyäne
    [26] = { "eule", "uhu", "owl" },                                                  -- Raubvogel
    [27] = { "windnatter", "wind serpent", "thunderhawk", "donnerfalke", "cloud serpent", "wolkenschlange",
            "coiler", "deviatwinder", "deviate stinglash", "deviatdornenpeitscher", "vale screecher", "talkreischer", "venomwing",
            "giftschwinge", "frostwing", "frostflügler", "noxious flayer", "noxious reaver", "noxious shredder",
            "giftiger schinder", "giftiger häscher", "giftiger schredder", "dreadfang", "schreckensfang" },  -- Windnatter
    [312] = { "kernhund", "core hound" },                                             -- Kernhund
    [319] = { "fuchs", "fox" },                                                       -- Fuchs
}

-- ein Wort (ohne Muster) überall durch Leerzeichen ersetzen
function W.Blank(s, word)
    if not s:find(word, 1, true) then return s end
    local out, from = {}, 1
    while true do
        local a, b = s:find(word, from, true)
        if not a then break end
        out[#out + 1] = s:sub(from, a - 1) .. (" "):rep(b - a + 1)
        from = b + 1
    end
    out[#out + 1] = s:sub(from)
    return table.concat(out)
end

-- Das Grundwort steht hinten (Deutsch wie Englisch: „Schnappkieferkrokilisk“, „Tollwütiger Terrorwolf“, „Silvermane
-- Howler“): es gewinnt der Treffer, der am weitesten hinten endet, bei gleichem Ende der längere.
-- Kleinschreibung auch für Ä, Ö, Ü (Prüfwerkzeug; im Spiel nimmt Core.Tame Questies vollständigeres Fold)
local UPPER = { ["\195\132"] = "\195\164", ["\195\150"] = "\195\182", ["\195\156"] = "\195\188" }
function W.Fold(s) return (s:lower():gsub("\195[\132\150\156]", UPPER)) end

-- Adjektive auf „-tiger“ vor einem weiteren Wort ausblenden (siehe Kopf)
local KEEP_AFTER = { der = true, des = true, von = true, of = true, the = true }
function W.Adjectives(low)
    return (low:gsub("(%S*tiger)(%s+)(%S+)", function(word, gap, nextWord)
        if #word > 5 and not KEEP_AFTER[nextWord] then return (" "):rep(#word) .. gap .. nextWord end
        return word .. gap .. nextWord
    end))
end

function W.Match(low, words)
    for _, w in ipairs(W.NOT_TAMEABLE) do if low:find(w, 1, true) then return nil end end
    low = W.Adjectives(low)
    for _, w in ipairs(W.NOT) do low = W.Blank(low, w) end
    local best, bestEnd, bestLen = nil, 0, 0
    for _, w in ipairs(words) do
        local from, last = 1, nil
        while true do
            local _, e = low:find(w[2], from, true)
            if not e then break end
            last, from = e, e + 1
        end
        if last and (last > bestEnd or (last == bestEnd and #w[2] > bestLen)) then best, bestEnd, bestLen = w[1], last, #w[2] end
    end
    return best
end

local Core = rawget(_G, "ezCore")
if type(Core) == "table" then Core.TameWords = W end
return W
