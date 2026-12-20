local _, ns = ...
local Core = ezCore

--[[
    Schlüssel der Entdecker-Datenbank an EINER Stelle (Entwurf docs/archiv/entwurf-entdecker-datenbank.md, Abschnitt 2).
    Kein anderer Teil von ezCore und kein Modul setzt Schlüssel der Datenbank zusammen oder zerlegt sie.
    Abweichung vom Entwurf: Der Entwurf nennt den Dienst `Core.Keys`; diesen Namen trägt seit Welle 7 der
    Tasten-Dienst (Keys.lua). Die Schlüsselbildner stehen deshalb unter `Core.DB.Keys`.

    Jede Funktion prüft zuerst Core.IsSecret und gibt bei gesperrtem Wert nil zurück (nie verglichen, nie gerechnet).

      Keys.KINDS                     Arten von drops und spot: { [art] = { space, levels, drops, spot, explorer } }
      Keys.Build()                   Build-Nummer des Clients als Zahl (0 = unbekannt)
      Keys.Locale()                  Sprache des Clients („deDE“)
      Keys.Guid(guid)                → Art, ID; Creature, Vehicle, GameObject (Feld 6), Item (über den Client);
                                       Player und Pet: nur die Art, nie eine ID
      Keys.Npc(einheit | guid)       → npcID; nichts für spielergesteuerte Einheiten (Spieler, Begleiter, Diener)
      Keys.Object(guid, name, karte, zauber) → objectID oder Notschlüssel
      Keys.Source(guid, ctx)         → Beute-Art, ID; ctx = { fishing, corpse = "skin"|"pick"|"herbCorpse"|"mineCorpse",
                                       name, map, spell }; ohne auflösbare Quelle "unknown"; Spieler: nil
      Keys.Fallback(raum, …)         → "~deDE~raum~…~Text" – der einzige Notschlüssel; Keys.IsFallback(k)
      Keys.GatherFallback(art, itemID) → Notschlüssel eines Sammel-Objekts ohne lesbare GUID: Art (herb, mine) plus
                                       Hauptertrag ("~deDE~obj~gather~herb~765"); Keys.GatherOf(k) → art, itemID
      Keys.Area(karte)               → Gebiet bei „fishing“ und „unknown“: die Gebiets-ID, wenn sie an der Lage eindeutig
                                       ist (Keys.AreaIDAt(karte, text)), sonst der Notschlüssel der Unterzone, ohne
                                       Unterzone 0
      Keys.AreaText(k)               → Name zu einem Gebiet: Notschlüssel von Keys.Area → die gemerkte Unterzone (auch
                                       in einer anderen Sprache), Gebiets-ID 1…Keys.AREA_ID_MAX → C_Map.GetAreaInfo;
                                       0, gesperrt, Bruch, zu groß, Text ohne „area“ → nil (nie an den Client)
      Keys.MapOf(mapID)              → Speicherkarte: die Dungeon-Ebene oder die nächste Elternkarte vom Typ Zone
      Keys.PlayerSpot()              → Speicherkarte, xy (xi*10000 + yi, je 0–9999) – ohne Karte -instanceID bzw. 0
                                       und xy nil
      Keys.Pack(x, y), Keys.Unpack(xy) Position 0–1 ⇄ gepackte Zahl
      Keys.Cell(xy, art)             → Rasterzelle (Objekte 1 %, sonst 2 % der Karte) zum Einrechnen
      Keys.Offer(art, wer, spellID, name, rang) → Lehrer-Art ("c:MAGE", "pet:HUNTER", "p:<Linie>", "o"), Schlüssel
      Keys.OfferKind(art)            → "class" | "pet" | "profession" | "other", Klasse bzw. Linie (zerlegt die Lehrer-Art)
      Keys.ParseFallback(k)          → Sprache, Raum, { Teile … } eines Notschlüssels (der freie Text ist der letzte Teil)
      Keys.OfferName(k)              → Sprache, Name, Rang eines Notschlüssels aus Keys.Offer
      Keys.Instance(instanceID, name) → instanceID oder Notschlüssel
      Keys.Recipe(id | "L:Beruf:Name", beruf, name) → recipeID oder Notschlüssel (Altschlüssel werden umgeschrieben)
      Keys.Taxi(nodeID, name)        → nodeID oder Notschlüssel (Altbestand ezMapDB.flights)
      Keys.Realm()                   → Laufnummer des Realms in ezCoreDB.realms (Namen nur dort); ohne Kennung und Namen
                                       der feste Eintrag „ohne Kennung“ (anon, 4. Spieltest vom 21.11.2026)
      Keys.RealmName()               → Realmname wie GetNormalizedRealmName, sonst aus GetRealmName, sonst Core.realm (nur vom Client)
      Keys.MarketWhy()               → Text: was der Client für Realm und Seite liefert (Komplett-Scan, Grund "realm")
      Keys.Side()                    → Seite des eigenen Charakters ("A", "H", "N")
      Keys.Market(ablage)            → Laufnummer des Preis-Bereichs (Realm + Seite) im Träger der Preise, Realm-
                                       Laufnummer dort; die Zuordnung steht in ablage.meta.realms/areas (nur Zahlen).
                                       Seite: bei offenem neutralem Auktionshaus "N" (Keys.AuctionSide), sonst Keys.Side()
      Keys.AuctionSide()             → "N", solange ein neutrales Auktionshaus offen ist und der Schalter „Neutrales
                                       Auktionshaus getrennt führen“ an ist, sonst nil (P3-ezCore-23, 15.12.2026)
      Keys.NeutralHouseOpen()        → true, solange ein Auktionshaus offen ist, das ezCore als neutral erkannt hat
                                       (Keys.DetectNeutralHouse bei AUCTION_HOUSE_SHOW), unabhängig vom Schalter
      Keys.MarketArea(ablage, realm, seite) → dasselbe für eine Realm-Laufnummer aus ezCoreDB.realms (Umzug, Trägerwechsel)
      Keys.Variant(link | ItemKey)   → Schlüssel der Abwandlung oder nil, Bestandteile { sfx, il, bon, linkLvl }:
                                       "s<Suffix>", sonst "x<Bonus-IDs>" (eine Form für Link und Auktions-ItemKey)
      Keys.VariantFromOld(alt)       → Schlüssel und Bestandteile aus dem alten Preis-Schlüssel ("1200", "b1,2")
      Keys.Instance8()               → instanceID, Art, difficultyID der Instanz, in der der Spieler steht (draußen nil)
      Keys.Difficulty()              → difficultyID der Instanz, 0 in der offenen Welt
]]

Core.DB = Core.DB or {}
local DB = Core.DB
local Keys = {}
DB.Keys = Keys

local IsSecret, Num, Plain = Core.IsSecret, Core.Num, Core.Plain

local function G(name) return rawget(_G, name) end

-- Arten der Beute-Zählung (drops) und der Fundorte (spot): Schlüsselraum der ID, Zahl der Schlüssel-Ebenen,
-- Entdecker-Wissen (nur mit OPT_explorer gezeigt). Eine neue Art ist ein Eintrag hier, kein Umzug.
Keys.KINDS = {
    loot = { space = "npc", levels = 1, drops = true },
    skin = { space = "npc", levels = 1, drops = true },
    pick = { space = "npc", levels = 1, drops = true },
    herbCorpse = { space = "npc", levels = 1, drops = true },
    mineCorpse = { space = "npc", levels = 1, drops = true },
    object = { space = "obj", levels = 1, drops = true, spot = true },
    container = { space = "item", levels = 1, drops = true },
    fishing = { space = "area", levels = 2, drops = true, spot = true },   -- Fang-Positionen seit Welle 12 (SAM-05)
    unknown = { space = "area", levels = 2, drops = true },
    npc = { space = "npc", levels = 1, spot = true },
    vignette = { space = "vig", levels = 1, spot = true, explorer = true },
    entrance = { space = "instance", levels = 1, spot = true },
    book = { space = "item", levels = 1, spot = true, explorer = true },
}

function Keys.Build()
    local fn = G("GetBuildInfo")
    if type(fn) ~= "function" then return 0 end
    local ok, _, build = pcall(fn)
    if not ok or IsSecret(build) then return 0 end
    return tonumber(build) or 0
end

function Keys.Locale()
    local fn = G("GetLocale")
    local loc = type(fn) == "function" and Plain(fn()) or nil
    return type(loc) == "string" and loc ~= "" and loc or "enUS"
end

-- Kennung einer GUID: Art und, wo die GUID sie trägt, die ID (Feld 6).
function Keys.Guid(guid)
    if IsSecret(guid) or type(guid) ~= "string" or guid == "" then return nil end
    local kind = guid:match("^(%a+)%-")
    if not kind then return nil end
    if kind == "Player" or kind == "Pet" then return kind, nil end
    if kind == "Creature" or kind == "Vehicle" or kind == "GameObject" then
        local id = guid:match("^%a+%-%d+%-%d+%-%d+%-%d+%-(%d+)%-")
        return kind, tonumber(id)
    end
    if kind == "Item" then
        local api = G("C_Item")
        local fn = type(api) == "table" and api.GetItemIDByGUID
        if type(fn) == "function" then
            local ok, id = pcall(fn, guid)
            if ok then return kind, Num(id) end
        end
        return kind, nil
    end
    return kind, nil
end

local function Yes(fn, ...)
    if type(fn) ~= "function" then return false end
    local ok, v = pcall(fn, ...)
    return ok and Core.Bool(v, false) == true
end

-- NPC-ID einer Einheit oder GUID. Spielergesteuerte Einheiten liefern nichts: ihr Name (Jägertiere tragen vom
-- Spieler gewählte Namen), Untertitel (Besitzer), Stufe und Ort werden nie gespeichert (Entwurf, Abschnitt 11).
function Keys.Npc(what)
    if IsSecret(what) or type(what) ~= "string" or what == "" then return nil end
    local guid = what
    if not what:find("-", 1, true) then
        local unit = what
        if Yes(G("UnitIsPlayer"), unit) or Yes(G("UnitPlayerControlled"), unit) or Yes(G("UnitIsOtherPlayersPet"), unit) then
            return nil
        end
        local fn = G("UnitGUID")
        if type(fn) ~= "function" then return nil end
        local ok, g = pcall(fn, unit)
        guid = ok and Plain(g) or nil
        if type(guid) ~= "string" then return nil end
    end
    local kind, id = Keys.Guid(guid)
    if (kind == "Creature" or kind == "Vehicle") and id and id > 0 then return id end
    return nil
end

-- Notschlüssel: beginnt immer mit „~“, trägt Sprache und Schlüsselraum, der freie Text steht am Ende. Der
-- senkrechte Strich (Escape-Zeichen des Clients) wird entfernt. Ein gesperrter Teil: kein Schlüssel.
local function FallbackIn(locale, space, ...)
    if type(space) ~= "string" or space == "" or type(locale) ~= "string" or locale == "" then return nil end
    local parts = { "", locale, space }
    for i = 1, select("#", ...) do
        local v = select(i, ...)
        if IsSecret(v) then return nil end
        if v == nil then v = 0 end
        v = tostring(v):gsub("|", "")
        if v == "" then return nil end
        parts[#parts + 1] = v
    end
    if #parts < 4 then return nil end
    return table.concat(parts, "~")
end

function Keys.Fallback(space, ...) return FallbackIn(Keys.Locale(), space, ...) end
-- Notschlüssel in einer bestimmten Sprache (Übernahme von Altdaten, die je Sprache gespeichert waren)
Keys.FallbackIn = FallbackIn

function Keys.IsFallback(key)
    return type(key) == "string" and key:sub(1, 1) == "~"
end

function Keys.Object(guid, name, map, spell)
    local kind, id = Keys.Guid(guid)
    if kind == "GameObject" and id and id > 0 then return id end
    name = Plain(name)
    if type(name) ~= "string" or name == "" then return nil end
    return Keys.Fallback("obj", Num(map) or 0, Num(spell) or 0, name)
end

-- SAM-01: Notschlüssel für einen Sammel-Fund ohne lesbare GameObject-GUID (Art plus itemID des Hauptertrags,
-- gekennzeichnet; beim ersten Fund mit GUID führt Discovery ihn zusammen).
function Keys.GatherFallback(kind, itemID)
    if IsSecret(kind) or IsSecret(itemID) or type(kind) ~= "string" or kind == "" then return nil end
    itemID = Num(itemID)
    if not itemID or itemID <= 0 then return nil end
    return Keys.Fallback("obj", "gather", kind, itemID)
end

function Keys.GatherOf(key)
    if not Keys.IsFallback(key) then return nil end
    local kind, id = key:match("^~[^~]+~obj~gather~([^~]+)~(%d+)$")
    return kind, tonumber(id or "")
end

function Keys.Source(guid, ctx)
    ctx = type(ctx) == "table" and ctx or {}
    if ctx.fishing then return "fishing", nil end
    local kind, id = Keys.Guid(guid)
    if kind == "Player" or kind == "Pet" then return nil end
    if (kind == "Creature" or kind == "Vehicle") and id then
        local corpse = ctx.corpse
        if corpse and Keys.KINDS[corpse] and Keys.KINDS[corpse].space == "npc" then return corpse, id end
        return "loot", id
    elseif kind == "GameObject" then
        local oid = Keys.Object(guid, ctx.name, ctx.map, ctx.spell)
        if oid then return "object", oid end
    elseif kind == "Item" and id then
        return "container", id
    end
    return "unknown", nil
end

-- Spielbefund vom 03.12.2026 (/ez fehler vom 30.11.2026: „bad argument #1 to '?' (outside of expected range
-- -2147483648 to 2147483647 – Usage: local name = C_Map.GetAreaInfo(areaID))“): ezMap gab den Notschlüssel eines
-- Angelplatzes als Gebiets-ID weiter. Gebiete nur noch über Keys.AreaText lesen – eine Stelle für beide Formen.
-- Kennungen der Client-Tabellen sind ganze Zahlen bis Keys.ID_MAX (int32; Größeres lehnt der Client ab).
Keys.ID_MAX = 2147483647
Keys.AREA_ID_MAX = Keys.ID_MAX

function Keys.AreaText(key)
    if IsSecret(key) then return nil end
    if type(key) == "string" then
        local text = key:match("^~[^~]+~area~(.+)$")
        if type(text) == "string" and text ~= "" then return text end
        return nil
    end
    if type(key) ~= "number" or key < 1 or key > Keys.AREA_ID_MAX or key ~= math.floor(key) then return nil end
    local api = G("C_Map")
    local fn = type(api) == "table" and api.GetAreaInfo or nil
    if type(fn) ~= "function" then return nil end
    local ok, name = pcall(fn, key)
    if not ok or IsSecret(name) or type(name) ~= "string" or name == "" then return nil end
    return name
end

-- Gebiets-ID der Unterzone an der eigenen Lage (P3-ezCore-18): Kandidaten liefert
-- C_MapExplorationInfo.GetExploredAreaIDsAtPosition(karte, Lage) (MapExplorationDocumentation.lua); genommen wird der
-- eine, dessen Name (C_Map.GetAreaInfo, über Keys.AreaText) gleich dem Text der Unterzone ist – nur wenn genau einer passt.
-- Nie über den Namen allein: In AreaTable 71309 kommen 133 Namen mehrfach vor, zwei davon unter derselben Elternzone.
-- → areaID oder nil
function Keys.AreaIDAt(map, text)
    map = Num(map)
    if not map or map <= 0 or IsSecret(text) or type(text) ~= "string" or text == "" then return nil end
    local C, E = G("C_Map"), G("C_MapExplorationInfo")
    if type(C) ~= "table" or type(E) ~= "table" or type(C.GetPlayerMapPosition) ~= "function"
        or type(E.GetExploredAreaIDsAtPosition) ~= "function" then return nil end
    local okPos, pos = pcall(C.GetPlayerMapPosition, map, "player")
    if not okPos or IsSecret(pos) or pos == nil then return nil end
    local ok, list = pcall(E.GetExploredAreaIDsAtPosition, map, pos)
    if not ok or IsSecret(list) or type(list) ~= "table" then return nil end
    local hit
    for _, id in ipairs(list) do
        id = Num(id)
        if id and Keys.AreaText(id) == text then
            if hit and hit ~= id then return nil end
            hit = id
        end
    end
    return hit
end

-- Gebiet eines Fangs bzw. eines Fensters ohne Quelle: die Gebiets-ID, wenn sie sich an der Lage eindeutig bestimmen lässt
-- (Keys.AreaIDAt, mit Karte), sonst der Notschlüssel der Unterzone wie bisher; ohne Unterzone 0. Eine Zahl geht in den
-- anonymen Beitrag, ein Notschlüssel nicht (DBAnon.lua).
function Keys.Area(map)
    local fn = G("GetSubZoneText")
    local text = type(fn) == "function" and Plain(fn()) or nil
    if type(text) ~= "string" or text == "" then return 0 end
    local id = map and Keys.AreaIDAt(map, text) or nil
    if id then return id end
    return Keys.Fallback("area", text) or 0
end

-- Speicherkarte zu einer Karte: die Dungeon-Ebene selbst, sonst die nächste Elternkarte vom Typ Zone.
function Keys.MapOf(mapID)
    mapID = Num(mapID)
    if not mapID or mapID <= 0 then return nil end
    local M = Core.Map
    local info = M and M.Info and M.Info(mapID)
    local mapType = type(info) == "table" and Num(info.mapType) or nil
    if mapType == 4 then return mapID end
    local zone = M and M.Parent and M.Parent(mapID, 3)
    return Num(zone) or mapID
end

function Keys.Pack(x, y)
    x, y = Num(x), Num(y)
    if not (x and y) or (x == 0 and y == 0) then return nil end
    local xi = math.max(0, math.min(9999, math.floor(x * 10000 + 0.5)))
    local yi = math.max(0, math.min(9999, math.floor(y * 10000 + 0.5)))
    return xi * 10000 + yi
end

function Keys.Unpack(xy)
    xy = Num(xy)
    if not xy then return nil end
    local xi = math.floor(xy / 10000)
    return xi / 10000, (xy - xi * 10000) / 10000
end

function Keys.Cell(xy, kind)
    xy = Num(xy)
    if not xy then return nil end
    local step = kind == "object" and 100 or 200
    local xi = math.floor(xy / 10000)
    local yi = xy - xi * 10000
    return math.floor(xi / step) * 1000 + math.floor(yi / step)
end

-- Instanz, in der der Spieler steht: instanceID (Wert 8 von GetInstanceInfo), Art, difficultyID. Draußen: nil.
function Keys.Instance8()
    local fn = G("GetInstanceInfo")
    if type(fn) ~= "function" then return nil end
    local ok, _, instanceType, difficultyID, _, _, _, _, instanceID = pcall(fn)
    instanceType = ok and Plain(instanceType) or nil
    if not instanceType or instanceType == "none" then return nil end
    return Num(instanceID), instanceType, Num(difficultyID) or 0
end

function Keys.Difficulty()
    local _, _, diff = Keys.Instance8()
    return diff or 0
end

function Keys.PlayerSpot()
    local mapID = Core.PlayerPosition and select(1, Core.PlayerPosition()) or nil
    if not mapID then
        local fn = C_Map and C_Map.GetBestMapForUnit
        if type(fn) == "function" then
            local ok, best = pcall(fn, "player")
            mapID = ok and Num(best) or nil
        end
    end
    local store = Keys.MapOf(mapID)
    if not store then
        local inst = Keys.Instance8()
        return inst and -inst or 0, nil
    end
    local _, x, y = Core.PlayerPosition(store)
    return store, Keys.Pack(x, y)
end

local OFFER_KINDS = { class = "c:", pet = "pet:", profession = "p:" }

function Keys.Offer(kind, who, spellID, name, rank)
    local prefix = OFFER_KINDS[kind]
    local art
    if prefix then
        if IsSecret(who) then return nil end
        art = prefix .. tostring(who or 0)
    else
        art = "o"
    end
    spellID = Num(spellID)
    if spellID and spellID > 0 then return art, spellID end
    name = Plain(name)
    if type(name) ~= "string" or name == "" then return art, nil end
    return art, Keys.Fallback("spell", art, name .. "#" .. tostring(Num(rank) or 0))
end

local OFFER_PREFIX = { c = "class", pet = "pet", p = "profession" }

function Keys.OfferKind(art)
    if IsSecret(art) or type(art) ~= "string" then return nil end
    if art == "o" then return "other" end
    local prefix, who = art:match("^(%a+):(.+)$")
    local kind = prefix and OFFER_PREFIX[prefix]
    if not kind then return nil end
    if kind == "profession" then return kind, tonumber(who) or 0 end
    return kind, who
end

function Keys.ParseFallback(key)
    if not Keys.IsFallback(key) then return nil end
    local parts = {}
    for part in key:sub(2):gmatch("[^~]+") do parts[#parts + 1] = part end
    if #parts < 3 then return nil end
    local locale, space = table.remove(parts, 1), table.remove(parts, 1)
    return locale, space, parts
end

function Keys.OfferName(key)
    local locale, space, parts = Keys.ParseFallback(key)
    if space ~= "spell" or not parts then return nil end
    local name, rank = parts[#parts]:match("^(.*)#(%-?%d+)$")
    if not name or name == "" then return nil end
    return locale, name, tonumber(rank) or 0
end

function Keys.Instance(instanceID, name)
    instanceID = Num(instanceID)
    if instanceID and instanceID > 0 then return instanceID end
    return Keys.Fallback("instance", name)
end

-- Realmname in der Form von GetNormalizedRealmName (ohne Leerzeichen und Bindestriche). Liefert der Client sie nicht
-- (Spielbefund vom 21.11.2026: „Realm oder Fraktion sind ezCore noch unbekannt“), dieselbe Form aus GetRealmName.
local function RealmName()
    for _, fname in ipairs({ "GetNormalizedRealmName", "GetRealmName" }) do
        local name = Plain(Core.Call(G(fname)))
        if type(name) == "string" then
            name = Core.NormalizeRealm(name)   -- Names.lua, dieselbe Form wie GetNormalizedRealmName
            if name ~= "" then return name end
        end
    end
    -- Dritter Weg: der Realm, den Core.InitIdentity beim Anmelden vom Client gelesen hat (Names.lua). Einen aus
    -- gespeicherten Sätzen erschlossenen Realm oder einen Platzhalter „#…“ (Core.realmSource ~= "client", Spielbefund vom
    -- 22.11.2026) nimmt der Preis-Bereich nicht: sonst wechselte er vom Eintrag „ohne Kennung“ auf einen anderen.
    local known = Plain(Core.realm)
    if Core.realmSource == "client" and Core.RealmKnown and Core.RealmKnown(known) then return known end
    return nil
end
Keys.RealmName = RealmName

-- Laufnummer des Realms. Namen stehen nur in ezCoreDB.realms; die Welt-Tabellen tragen nur die Nummer.
-- Liefert der Client weder Kennung noch Namen (WoW Forever, Spieltest vom 21.11.2026: GetRealmID 0, kein Name), gilt
-- der Eintrag mit der Rolle „ohne Kennung“ (idless = true, bleibt dauerhaft): ohne Kennung und Namen gibt es für ezCore
-- nur diesen einen Realm. Vorher lieferte Keys.Realm dann nil, und kein Preis-Bereich entstand (bis 15.11.2026 hing der
-- Speicher nur am Namensschlüssel „?-Fraktion“, Core.HouseKey). Die Rolle bekommt beim ersten Mal ein noch nicht
-- erkannter Eintrag (anon), sonst der einzige bekannte Realm (keine Gabelung), sonst ein neuer Eintrag (anon).
-- Meldet der Client später Kennung oder Namen und passt kein Eintrag, übernimmt der anon-Eintrag sie (einmal; nicht,
-- wenn ein anderer Eintrag denselben Namen trägt). Bekannte Grenze: liefert dann ein ANDERER Realm als erster eine
-- Kennung, bekommt er den anon-Eintrag (Befund des Reviews vom 21.11.2026; auf WoW Forever bisher nur ein Realm).
function Keys.Realm()
    local db = Core.db
    if type(db) ~= "table" then return nil end
    local id = Num(Core.Call(G("GetRealmID")))
    if id and id <= 0 then id = nil end
    local native = Num(Core.Call(G("GetNativeRealmID")))
    if native and native <= 0 then native = nil end
    local name = RealmName()
    db.realms = type(db.realms) == "table" and db.realms or {}
    local anon, idless, count, only
    local function HasName(r, wanted)
        for _, known in ipairs(type(r.names) == "table" and r.names or {}) do if known == wanted then return true end end
        return false
    end
    for n, r in ipairs(db.realms) do
        if type(r) == "table" then
            count, only = (count or 0) + 1, n
            if r.anon then anon = anon or n end
            if r.idless then idless = idless or n end
            if id and r.id == id then return n end
            if not id and name and HasName(r, name) then return n end
        end
    end
    if not (id or name) then
        if idless then return idless end
        local pick = anon or (count == 1 and only) or nil
        if not pick then
            db.realms[#db.realms + 1] = { anon = true, native = native, names = {} }
            pick = #db.realms
        end
        db.realms[pick].idless = true
        return pick
    end
    if anon then
        local taken = false
        if name then
            for n, r in ipairs(db.realms) do
                if n ~= anon and type(r) == "table" and HasName(r, name) then taken = true end
            end
        end
        if not taken then
            local r = db.realms[anon]
            r.anon, r.id = nil, id
            if native then r.native = native end
            r.names = type(r.names) == "table" and r.names or {}
            if name then r.names[#r.names + 1] = name end
            return anon
        end
    end
    db.realms[#db.realms + 1] = { id = id, native = native, names = { name } }
    return #db.realms
end

function Keys.Recipe(recipe, prof, name)
    if IsSecret(recipe) or IsSecret(prof) or IsSecret(name) then return nil end
    local id = Num(recipe)
    if id and id > 0 then return id end
    if type(recipe) == "string" then
        if Keys.IsFallback(recipe) then return recipe end
        local p, n = recipe:match("^L:([^:]*):(.+)$")
        if p then prof, name = p, n end
    end
    name = Plain(name)
    if type(name) ~= "string" or name == "" then return nil end
    return Keys.Fallback("recipe", (type(prof) == "string" and prof ~= "") and prof or 0, name)
end

function Keys.Taxi(nodeID, name)
    if IsSecret(nodeID) then return nil end
    nodeID = Num(nodeID)
    if nodeID and nodeID > 0 then return nodeID end
    name = Plain(name)
    if type(name) ~= "string" or name == "" then return nil end
    return Keys.Fallback("taxi", name)
end

local SIDES = { Alliance = "A", Horde = "H" }
function Keys.Side()
    local raw = Core.Call(G("UnitFactionGroup"), "player")
    if IsSecret(raw) or type(raw) ~= "string" or raw == "" then return nil end
    return SIDES[raw] or "N"
end

-- Neutrales Auktionshaus (Prüfung aller Module vom 05.12.2026, P3-ezCore-23; Prüfweg P3-ezCore-17): Beutebucht, Gadgetzan
-- und die Ewige Warte sind laut Drittseiten (wow.gg, abgerufen 05.12.2026) ein gemeinsamer Markt beider Fraktionen mit
-- eigenem Anteil – Blizzards Forever-Quelle sagt nichts dazu (Vermutung bis zum Spieltest). Erkannt beim Öffnen
-- (AUCTION_HOUSE_SHOW): Der Auktionator hat keine Fraktion (Core.Npcs.Faction() == false, nur mit NPC) oder das Teilgebiet
-- heißt wie eines der drei Gebiete laut Client (C_Map.GetAreaInfo, AreaTable 35 Booty Bay, 976 Gadgetzan, 2255 Everlook
-- – Build 1.60.1.71427; so in jeder Spielsprache). Solange es offen ist und der Schalter „Neutrales Auktionshaus getrennt
-- führen“ (ezCoreDB.comfort.neutralHouse, ab Werk an) an ist, gilt für Preise und Regeln des Hauses (etwa die
-- Anzahlung) der Bereich der Seite „N“ (Keys.Market) und für „Zuletzt“, den Einstell-Verlauf und die Schnäppchen der
-- Schlüssel „Realm-Neutral“ (Core.HouseKey). Vorhandene Daten bleiben, wo sie sind: was vorher im neutralen Haus
-- gemessen wurde, steht ununterscheidbar im Bereich der Fraktion. Den Anteil einer Verkaufsabrechnung ordnet ezCore noch
-- nicht dem Haus zu (am Briefkasten ist kein Haus offen) – das wartet auf den Absender laut Spieltest (Rest in der
-- Roadmap). Die Erkennung läuft auch bei der ersten Frage nach dem Öffnen, falls ein Zuhörer von AUCTION_HOUSE_SHOW, der
-- vor diesem lädt (Prices.lua: Regeln des Hauses), schon nach dem Bereich fragt.
Keys.NEUTRAL_TOWNS = { 35, 976, 2255 }
Core.OwnDefaults("comfort", { neutralHouse = true })
local neutralOpen          -- true | false für das offene Haus; nil: zu oder noch nicht geprüft

local function NeutralTown()
    local sub = Plain(Core.Call(G("GetSubZoneText")))
    if type(sub) ~= "string" or sub == "" then return false end
    local api = G("C_Map")
    local info = type(api) == "table" and api.GetAreaInfo or nil
    for _, area in ipairs(Keys.NEUTRAL_TOWNS) do
        local name = Plain(Core.Call(info, area))
        if type(name) == "string" and name ~= "" and name == sub then return true end
    end
    return false
end

-- Beim Öffnen des Auktionshauses: neutral? → true | false (gemerkt bis AUCTION_HOUSE_CLOSED)
function Keys.DetectNeutralHouse()
    local npc = Core.Bool(Core.Call(G("UnitExists"), "npc"), false) == true
    local Npcs = Core.Npcs
    local faction
    if npc and Npcs and Npcs.Faction then faction = Npcs.Faction() end
    neutralOpen = faction == false or NeutralTown()
    return neutralOpen
end

local function HouseOpen()
    local P = Core.Prices
    if P and P.IsOpen and P.IsOpen() then return true end
    return Core.AuctionHouseOpen and Core.AuctionHouseOpen() == true or false
end

function Keys.NeutralHouseOpen()
    if neutralOpen == nil and HouseOpen() then Keys.DetectNeutralHouse() end
    return neutralOpen == true
end

function Keys.AuctionSide()
    if Keys.NeutralHouseOpen() and Core.OwnSetting("comfort", "neutralHouse") ~= false then return "N" end
    return nil
end

-- Schalter „Neutrales Auktionshaus getrennt führen“ (Leitlinie 3 und 7): ezCollection » Erweitert
function Keys.AddNeutralHouseSetting(page)
    if type(page) ~= "table" or type(page.OwnCheckbox) ~= "function" then return nil end
    return page:OwnCheckbox("comfort", "neutralHouse")
end

ns.On("AUCTION_HOUSE_SHOW", function() Keys.DetectNeutralHouse() end)
ns.On("AUCTION_HOUSE_CLOSED", function() neutralOpen = nil end)

-- Preis-Bereich: Realm + Seite als lokale Laufnummer im Träger der Preise (Entwurf 1.5). Der Realm wird über
-- GetRealmID()/GetNativeRealmID() gefunden (Keys.Realm); ohne Kennung über seine Laufnummer in ezCoreDB.realms (dort
-- stehen die Namen, nie in der Ablage der Preise). Eine spätere Erkenntnis (verbundene Realms, gemeinsames Haus)
-- ändert nur diese Zuordnung, nie die Schlüssel der Preise.
-- Daneben gibt es den Namensschlüssel des Hauses „Realm-Fraktion“ (ezAuctions „Zuletzt“, Einstell-Verlauf, Übernahme des
-- Altspeichers): er entsteht an genau einer Stelle, Core.HouseKey (Names.lua). Legt eine Probe verbundene Realms zu
-- einem Haus zusammen (offen: GetRealmID oder GetNativeRealmID, docs/datenkatalog-client.md), werden diese Zuordnung
-- und Core.HouseKey gemeinsam angepasst (Gesamtreview 18.11.2026, T4-NR7).
function Keys.Market(root)
    if type(root) ~= "table" then root = DB.Market and DB.Market.Root and DB.Market.Root() end
    return Keys.MarketArea(root, Keys.Realm(), Keys.AuctionSide() or Keys.Side())
end

-- Warum Keys.Market nichts liefert – für die Meldung des Komplett-Scans (Prices.Scan, Grund "realm"). Nur Kennungen
-- der Client-Funktionen und Zahlen, keine Namen. Jede mögliche Ursache hat ihr eigenes Feld (Befund des Reviews):
-- „db +/–“ (ezCoreDB da), „GetRealmID –|nil|0|n“ (– = Funktion fehlt), „GetNativeRealmID …“, „RealmName +/–“, „UnitFactionGroup
-- Alliance|Horde|Neutral|secret|nil“, „realm #n|–“ (Laufnummer in ezCoreDB.realms), „store carrier|core|memory|–“ und
-- „meta +/–“ (Kopf der Preis-Ablage).
local function ClientValue(fname, ...)
    local fn = G(fname)
    if type(fn) ~= "function" then return "–" end   -- Funktion fehlt im Client (nil-Wert: "nil")
    local value = Core.Call(fn, ...)
    if IsSecret(value) then return "secret" end
    return tostring(value)
end
function Keys.MarketWhy()
    local raw = Core.Call(G("UnitFactionGroup"), "player")
    local side = IsSecret(raw) and "secret" or ((type(raw) == "string" and raw ~= "") and raw) or "nil"
    local realm = Keys.Realm()
    local M = DB.Market
    local root, where
    if M and M.Root then
        local ok, r, w = pcall(M.Root)
        if ok then root, where = r, w end
    end
    return ("db %s · GetRealmID %s · GetNativeRealmID %s · RealmName %s · UnitFactionGroup %s · realm %s · store %s · meta %s"):format(
        type(Core.db) == "table" and "+" or "–", ClientValue("GetRealmID"), ClientValue("GetNativeRealmID"),
        RealmName() and "+" or "–", side, realm and ("#" .. realm) or "–", where or "–",
        (type(root) == "table" and type(root.meta) == "table") and "+" or "–")
end

function Keys.MarketArea(root, core, side)
    if type(root) ~= "table" or type(root.meta) ~= "table" then return nil end
    local info = core and Core.db and type(Core.db.realms) == "table" and Core.db.realms[core]
    if not (core and (side == "A" or side == "H" or side == "N") and type(info) == "table") then return nil end
    local m = root.meta
    m.realms = type(m.realms) == "table" and m.realms or {}
    m.areas = type(m.areas) == "table" and m.areas or {}
    local id = Num(info.id)
    if id and id <= 0 then id = nil end
    local rn, byCore
    for i, r in ipairs(m.realms) do
        if type(r) == "table" and ((id and Num(r.id) == id) or (not id and not Num(r.id) and r.core == core)) then
            rn = i
            break
        end
        if type(r) == "table" and id and not Num(r.id) and r.core == core then byCore = byCore or i end
    end
    -- Der Realm hatte bisher keine Kennung (fester Eintrag ohne Kennung, Keys.Realm) und hat jetzt eine: derselbe Bereich
    -- bekommt sie, statt einen zweiten anzulegen.
    if not rn and byCore then
        rn = byCore
        m.realms[rn].id = id
        if Num(info.native) then m.realms[rn].native = Num(info.native) end
    end
    if not rn then
        m.realms[#m.realms + 1] = { id = id, native = Num(info.native), core = core }
        rn = #m.realms
    end
    for i, a in ipairs(m.areas) do
        if type(a) == "table" and a.realm == rn and a.side == side then return i, rn end
    end
    m.areas[#m.areas + 1] = { realm = rn, side = side, pot = #m.areas + 1 }
    return #m.areas, rn
end

-- Abwandlung (Entwurf 1.5 und 2): Link-Felder nach "item:" – 1 itemID, 7 Suffix, 9 Stufe, 13 Anzahl Bonus-IDs, ab 14
-- die Bonus-IDs; ItemKey – itemSuffix, itemLevel. Ein gesperrter Wert: nichts.
function Keys.Variant(item)
    if IsSecret(item) then return nil end
    if type(item) == "table" then
        local sfx, il = item.itemSuffix, item.itemLevel
        if IsSecret(sfx) or IsSecret(il) then return nil end
        sfx, il = Num(sfx), Num(il)
        local parts = { il = (il and il > 0) and il or nil }
        if sfx and sfx ~= 0 then
            parts.sfx = sfx
            return "s" .. sfx, parts
        end
        return nil, parts
    end
    if type(item) ~= "string" then return nil end
    local body = item:match("item:([%-%d:]+)")
    if not body then return nil end
    local fields = {}
    for field in (body .. ":"):gmatch("([^:]*):") do fields[#fields + 1] = field end
    local parts = { linkLvl = tonumber(fields[9] or "") }
    local ids = {}
    local count = tonumber(fields[13] or "")
    for i = 14, 13 + (count or 0) do
        local b = tonumber(fields[i] or "")
        if b then ids[#ids + 1] = b end
    end
    if #ids > 0 then parts.bon = ids end
    local sfx = tonumber(fields[7] or "")
    if sfx and sfx ~= 0 then
        parts.sfx = sfx
        return "s" .. sfx, parts
    end
    if #ids > 0 then return "x" .. table.concat(ids, ","), parts end
    return nil, parts
end

function Keys.VariantFromOld(old)
    if IsSecret(old) or old == nil then return nil end
    old = tostring(old)
    local sfx = tonumber(old)
    if sfx and sfx ~= 0 then return "s" .. sfx, { sfx = sfx } end
    local list = old:match("^b([%d,]+)$")
    if list then
        local ids = {}
        for id in list:gmatch("%d+") do ids[#ids + 1] = tonumber(id) end
        if #ids > 0 then return "x" .. table.concat(ids, ","), { bon = ids } end
    end
    return nil
end
