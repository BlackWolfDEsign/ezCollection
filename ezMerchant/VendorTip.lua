local ADDON, ns = ...
local L = ns.L
local Core = ezCore

--[[
    Händler-Sortiment im Tooltip des Händlers (Vorschlag V3 aus docs/archiv/eroerterung-datenbank.md, vom Nutzer am
    16.11.2026 nach Empfehlung freigegeben). Fährt die Maus über einen Händler, den ein eigener Charakter schon
    besucht hat, steht unter Blizzards Zeilen, was dort für den gespielten Charakter wartet:
      - Rezepte für einen eigenen Beruf, die er noch nicht kann (Item-Wissen von ezCore: recipe.known, playerSkill),
      - Waren, die seiner Sammlung fehlen (Core.Collections.Missing; nicht, was nur eine andere Klasse sammelt) –
        dieselbe Regel wie der Stern im Händlerfenster,
      - Waren mit begrenztem Vorrat (Feld lim der Entdecker-Datenbank),
      - Rezepte und Sammelstücke, die er erst mit mehr Ruf kaufen darf, grau in einer eigenen Zeile mit der Fraktion
        statt unter „neu“ (P3-ezMerchant-04; Bedingung und Stand laut Client, Core.Knowledge.Requirement: Tabelle,
        Blizzards rote Zeile „Benötigt …“ und dein Stand – P4-ezMerchant-01); ist der Stand nicht lesbar, steht die Ware in einer
        grauen Zeile „Ruf nötig, Stand unbekannt“, weder als neu noch stillschweigend weggelassen,
      - sonst „Nichts Neues für dich (n Waren)“ – dann spart man sich den Weg.
    Liegt eine Ware noch nicht im Item-Cache des Clients (kurz nach dem Login), weiß niemand, ob sie neu ist: sie zählt
    als „wird noch geladen“, statt die Zeile „Nichts Neues“ zu verfälschen; ohne Namen erscheint sie nicht als „#ID“.
    Eine solche Zusammenfassung gilt nur V.CACHE_PENDING Sekunden, und Knowledge.OnReady verwirft sie sofort.
    Quelle (Leitlinie 11): das Sortiment aus ezCores Datenbank (Core.Vendors.Of, Art vendor – „bei dir gesehen vor …“),
    die Zeile darunter nennt sie. Nur gelesen, nichts gespeichert. Waren, die beim letzten vollständigen Blick fehlten
    (gone), zählen nicht; was sich seither geändert hat, sieht ezCore erst beim nächsten Besuch.
    Grenzen: nie im Kampf (die GUID kann dann gesperrt sein; Core.DB.Keys.Npc liefert sie ohnehin nur ungesperrt),
    nur NPCs (keine Spieler, keine Begleiter), nur GameTooltip über ezCores Einheiten-Pipeline
    (Core.Tooltip.AddUnitSection). Rücksicht (Leitlinie 9): kein bekanntes Addon zeigt das Sortiment im Tooltip des
    Händlers; Questie ergänzt dort nur Quests – kein Konflikt. Schalter vendorTip (ab Werk an).
]]

local V = {}
ns.VendorTip = V

V.ORDER = 55            -- Einheiten-Tooltip: nach ezCores eingebauten Zeilen, vor ezLoots möglicher Beute (60)
V.MAX_NAMES = 3         -- so viele Waren mit begrenztem Vorrat beim Namen, danach „und n weitere“ (Core.More)
V.CACHE_SECONDS = 5     -- Blizzard frischt den Tooltip einer Einheit laufend auf; so lange gilt die Zusammenfassung
V.CACHE_PENDING = 1     -- so kurz gilt eine Zusammenfassung, in der noch Waren geladen werden

-- NPC-ID einer Einheit (nil bei Spielern, Begleitern, gesperrten Werten) – über ezCores Schlüssel der Datenbank.
function V.UnitNpc(unit)
    if ns.IsSecret(unit) or type(unit) ~= "string" then return nil end
    local keys = Core.DB and Core.DB.Keys
    if not (type(keys) == "table" and type(keys.Npc) == "function") then return nil end
    local ok, npc = pcall(keys.Npc, unit)
    return ok and ns.Num(npc) or nil
end

-- Item-Wissen von ezCore: Tabelle; false, solange der Client die Ware noch nicht geladen hat (K.Get nil);
-- nil ohne Item-Wissen überhaupt.
local function Facts(itemID)
    local K = Core.Knowledge
    if not (K and type(K.Get) == "function") then return nil end
    local ok, f = pcall(K.Get, itemID)
    if ok and type(f) == "table" then return f end
    return false
end

-- Rezept für einen Beruf dieses Charakters, das er noch nicht kann? (Ohne Beruf oder ohne Daten: nein.)
function V.NewRecipe(itemID)
    local f = Facts(itemID)
    local r = f and f.recipe
    return type(r) == "table" and r.known ~= true and ns.Num(r.playerSkill) ~= nil or false
end

-- Fehlt die Ware der Sammlung dieses Charakters? Antwort von ezCore (wie der Stern im Händlerfenster).
function V.Missing(itemID)
    local C = Core.Collections
    if not (C and type(C.Missing) == "function") then return false end
    local ok, missing, otherClass = pcall(C.Missing, itemID)
    return ok and missing == true and otherClass ~= true or false
end

-- Ruf-Bedingung der Ware für diesen Charakter laut Client: nil ohne Ruf-Bedingung, sonst { faction, standing, met,
-- pvpRank, pvpMet } – met false: der Ruf fehlt noch, nil: Stand unbekannt. Eine Quelle mit ezCraft (Prüfung vom
-- 15.12.2026, P4-ezMerchant-01): ezCores Knowledge.Requirement führt Client-Tabelle (ItemSparse MinFactionID,
-- MinReputation), Blizzards Tooltip-Zeile und deinen eigenen Stand (Core.Factions.Info) zusammen – ist die Farbe der
-- Zeile nicht lesbar oder der Gegenstand noch nicht geladen, entscheidet der eigene Stand statt „Stand unbekannt“.
-- Der PvP-Rang (pvpRank, pvpMet) kommt mit, zählt hier aber erst nach dem Spieltest „pvpware“ (ob er in Forever den Kauf
-- sperrt); eine Bedingung allein aus dem Rang ist darum keine Ruf-Bedingung. Älteres ezCore ohne Requirement: nur die
-- Tooltip-Zeile (Knowledge.RepRequirement) wie bisher.
function V.RepRequirement(itemID)
    local K = Core.Knowledge
    if not K then return nil end
    if type(K.Requirement) ~= "function" then
        if type(K.RepRequirement) ~= "function" then return nil end
        local ok, req = pcall(K.RepRequirement, itemID)
        return ok and type(req) == "table" and req or nil
    end
    local ok, req = pcall(K.Requirement, itemID)
    if not (ok and type(req) == "table") then return nil end
    if not (req.faction or req.noFaction or req.source == "tooltip") then return nil end
    return { faction = req.factionName, standing = req.standingName, met = req.repMet, pvpRank = req.pvpRank,
        pvpMet = req.pvpMet }
end

-- Fraktion einmal in die Liste (für die graue Zeile)
local function AddFaction(list, name)
    if type(name) ~= "string" or name == "" then return end
    for _, known in ipairs(list) do if known == name then return end end
    list[#list + 1] = name
end

-- Name in der Spielsprache oder nil, solange der Client die Ware nicht kennt (ezCore fordert sie dann an).
local function ItemName(itemID)
    local name = Core.ItemNameByID and Core.ItemNameByID(itemID)
    return type(name) == "string" and name ~= "" and name or nil
end

--[[
    V.Summary(npcID) → nil (Händler nie besucht, ezCore ohne Datenbank) oder
      { goods = n, recipes = n, missing = n, pending = n, limited = { { id, name, lim } … nach Name }, seen = Zeitstempel,
        repLocked = n, repFactions = { Name … }, repUnknown = n, repUnknownFactions = { Name … } }
    pending: Waren, die der Client noch nicht geladen hat (kein Item-Wissen oder, bei begrenztem Vorrat, kein Name).
    repLocked: neue Rezepte und Sammelstücke, für die der Ruf noch fehlt (zählen nicht unter recipes/missing);
    repUnknown: ebensolche mit Ruf-Bedingung, deren Stand der Client nicht lesbar nennt.
]]
function V.Summary(npcID)
    npcID = ns.Num(npcID)
    local vendors = Core.Vendors
    if not (npcID and type(vendors) == "table" and type(vendors.Of) == "function") then return nil end
    local ok, row, info = pcall(vendors.Of, npcID)
    if not ok or type(row) ~= "table" or type(row.w) ~= "table" then return nil end
    local out = { goods = 0, recipes = 0, missing = 0, pending = 0, limited = {}, repLocked = 0, repFactions = {},
        repUnknown = 0, repUnknownFactions = {} }
    for itemID, w in pairs(row.w) do
        itemID = ns.Num(itemID)
        if itemID and type(w) == "table" and not w.gone then
            out.goods = out.goods + 1
            local loading = Facts(itemID) == false
            if not loading then
                local recipe, missing = V.NewRecipe(itemID), V.Missing(itemID)
                -- nur bei etwas Neuem nach der Kauf-Bedingung fragen (ein Tooltip je Ware ist nicht umsonst)
                local req = (recipe or missing) and V.RepRequirement(itemID) or nil
                if req and req.met == false then
                    out.repLocked = out.repLocked + 1
                    AddFaction(out.repFactions, req.faction)
                elseif req and req.met == nil then
                    out.repUnknown = out.repUnknown + 1
                    AddFaction(out.repUnknownFactions, req.faction)
                else
                    if recipe then out.recipes = out.recipes + 1 end
                    if missing then out.missing = out.missing + 1 end
                end
            end
            if ns.Num(w.lim) then
                local name = ItemName(itemID)
                if name then out.limited[#out.limited + 1] = { id = itemID, name = name, lim = w.lim } else loading = true end
            end
            if loading then out.pending = out.pending + 1 end
        end
    end
    if out.goods == 0 then return nil end
    table.sort(out.limited, function(a, b) return a.name < b.name end)
    table.sort(out.repFactions)
    table.sort(out.repUnknownFactions)
    out.seen = type(info) == "table" and ns.Num(info.t) or ns.Num(row.tf)
    return out
end

-- Klammer der Ruf-Zeilen: „Thoriumbruderschaft; laut Client“ (höchstens V.MAX_NAMES Fraktionen, dann „und n weitere“)
function V.FactionText(names)
    names = type(names) == "table" and names or {}
    local shown = {}
    for i = 1, math.min(#names, V.MAX_NAMES) do shown[i] = names[i] end
    local text = table.concat(shown, ", ")
    if #names > V.MAX_NAMES then text = text .. " " .. Core.More(#names - V.MAX_NAMES, true) end
    if text == "" then return L.VENDOR_TIP_CLIENT end
    return text .. "; " .. L.VENDOR_TIP_CLIENT
end

-- Zeilen für den Tooltip: { { text, rolle } … } (Rolle für Core.Style.Color); leer ohne Zusammenfassung.
function V.Lines(sum)
    local lines = {}
    if type(sum) ~= "table" then return lines end
    if sum.recipes > 0 then
        lines[#lines + 1] = { L.VENDOR_TIP_RECIPES:format(Core.Plural(sum.recipes, L.VENDOR_RECIPES_ONE, L.VENDOR_RECIPES_MANY)), "good" }
    end
    if sum.missing > 0 then
        lines[#lines + 1] = { L.VENDOR_TIP_MISSING:format(Core.Plural(sum.missing, L.VENDOR_WARES_ONE, L.VENDOR_WARES_MANY)), "good" }
    end
    local limited = sum.limited
    if #limited > 0 then
        local names = {}
        -- Symbol der Ware vor dem Namen (ezCores Helfer Core.ItemIconText, Wunsch vom 18.11.2026 „mit den item icons“)
        for i = 1, math.min(#limited, V.MAX_NAMES) do
            local e = limited[i]
            names[i] = type(Core.ItemIconText) == "function" and Core.ItemIconText(e.id, e.name) or e.name
        end
        local text = table.concat(names, ", ")
        if #limited > V.MAX_NAMES then text = text .. " " .. Core.More(#limited - V.MAX_NAMES, true) end
        lines[#lines + 1] = { L.VENDOR_TIP_LIMITED:format(text), "normal" }
    end
    -- Ruf fehlt noch bzw. Stand unbekannt: grau, mit Fraktion und Quelle; zählt nicht als „neu“
    if (sum.repLocked or 0) > 0 then
        lines[#lines + 1] = { L.VENDOR_TIP_REP:format(Core.Plural(sum.repLocked, L.VENDOR_WARES_ONE, L.VENDOR_WARES_MANY),
            V.FactionText(sum.repFactions)), "gray" }
    end
    if (sum.repUnknown or 0) > 0 then
        lines[#lines + 1] = { L.VENDOR_TIP_REP_UNKNOWN:format(Core.Plural(sum.repUnknown, L.VENDOR_WARES_ONE, L.VENDOR_WARES_MANY),
            V.FactionText(sum.repUnknownFactions)), "gray" }
    end
    if (sum.pending or 0) > 0 then
        -- unvollständig: nie „Nichts Neues“ behaupten
        lines[#lines + 1] = { L.VENDOR_TIP_LOADING:format(Core.Plural(sum.pending, L.VENDOR_WARES_ONE, L.VENDOR_WARES_MANY)), "gray" }
    elseif #lines == 0 then
        lines[1] = { L.VENDOR_TIP_NOTHING:format(Core.Plural(sum.goods, L.VENDOR_WARES_ONE, L.VENDOR_WARES_MANY)), "gray" }
    end
    -- sum.seen stammt aus der Datenbank (Serveruhr, Core.DB.Stamp; T16-NZ1)
    lines[#lines + 1] = { L.VENDOR_TIP_SOURCE:format(Core.Ago(sum.seen, "server")), "gray" }
    return lines
end

-- Zusammenfassung je Händler für wenige Sekunden merken (der Tooltip einer Einheit wird laufend neu gefüllt).
local cache = {}
function V.Forget() cache = {} end

function V.Cached(npcID)
    local now = type(GetTime) == "function" and GetTime() or 0
    local c = cache[npcID]
    if c and now - c.at < c.ttl then return c.sum end
    local sum = V.Summary(npcID)
    local pending = type(sum) == "table" and sum.pending > 0
    cache[npcID] = { at = now, sum = sum, ttl = pending and V.CACHE_PENDING or V.CACHE_SECONDS, pending = pending }
    return sum
end

-- Eine Ware ist geladen: Zusammenfassungen mit noch ladenden Waren verwerfen (die vollständigen bleiben).
function V.ForgetPending()
    for npcID, c in pairs(cache) do
        if c.pending then cache[npcID] = nil end
    end
end

-- Abschnitt im Einheiten-Tooltip. → Anzahl der Zeilen
function V.AddSection(tooltip, unit)
    if not ns.Enabled("vendorTip") or ns.InCombat() then return 0 end
    local npc = V.UnitNpc(unit)
    if not npc then return 0 end
    local lines = V.Lines(V.Cached(npc))
    -- ezCores einer Trenner (S-1811-Tooltipabstand): Leerzeile vor dem Sortiment; läuft Questie, steht der Abschnitt
    -- hinter dessen Blöcken (ezCore setzt die Abschnitte dann ans Ende) und klebt so nicht an ihnen
    if #lines > 0 and type(Core.Tooltip) == "table" and type(Core.Tooltip.Gap) == "function" then Core.Tooltip.Gap(tooltip) end
    for _, line in ipairs(lines) do
        local r, g, b = Core.Style.Color(line[2])
        tooltip:AddLine(line[1], r, g, b, true)
    end
    return #lines
end

-- Neu gelernt oder neu gesammelt: nicht auf den Ablauf des Merkens warten.
ns.On("NEW_RECIPE_LEARNED", V.Forget)
ns.On("NEW_MOUNT_ADDED", V.Forget)
ns.On("NEW_PET_ADDED", V.Forget)
ns.On("NEW_TOY_ADDED", V.Forget)
ns.On("TRANSMOG_COLLECTION_UPDATED", V.Forget)
ns.On("UPDATE_FACTION", V.Forget)         -- Ruf gestiegen: die Ruf-Zeile gilt nicht mehr
ns.On("MERCHANT_CLOSED", V.Forget)        -- nach dem Besuch gilt das frisch gelesene Sortiment
if type(Core.Knowledge) == "table" and type(Core.Knowledge.OnReady) == "function" then
    Core.Knowledge.OnReady(function() V.ForgetPending() end)
end

if type(Core.Tooltip) == "table" and type(Core.Tooltip.AddUnitSection) == "function" then
    Core.Tooltip.AddUnitSection("ezMerchant.vendor", V.ORDER, function(tooltip, unit) V.AddSection(tooltip, unit) end, ADDON)
end

---------------------------------------------------------------------------
-- Spielprüfung „rufware“ (P3-ezMerchant-04; nur mit „/ez debug entwickler an“, rein lesend): bei offenem Händler je
-- Ware mit Ruf-Bedingung, was ezCore aus Blizzards Tooltip liest (Fraktion, Stufe, erfüllt), verglichen mit Blizzards
-- eigener Antwort am Händler (isPurchasable). Stimmen beide, trägt die Farbe der Tooltip-Zeile die Bedingung richtig.
---------------------------------------------------------------------------
V.CHECK_MAX = 12        -- so viele Waren nennt die Prüfung einzeln

function V.CheckRep(out)
    if not (MerchantFrame and MerchantFrame:IsShown() == true) then
        return out("Hinweis", "Händler mit Ruf-Waren öffnen, dann noch einmal")
    end
    local n = 0
    for index = 1, ns.Num(GetMerchantNumItems()) or 0 do
        local id = GetMerchantItemID and ns.Num(GetMerchantItemID(index))
        local req = id and V.RepRequirement(id)
        if req then
            n = n + 1
            if n <= V.CHECK_MAX then
                local info = C_MerchantFrame.GetItemInfo(index)
                local buyable                                       -- Blizzards Antwort (nil: nicht lesbar)
                if type(info) == "table" then buyable = info.isPurchasable end
                local met = req.met
                if met == nil then met = "unbekannt" end
                out(("%s (%s – %s), erfüllt laut Tooltip"):format(ItemName(id) or ("#" .. id), tostring(req.faction or "?"),
                    tostring(req.standing or "?")), met, buyable)
            end
        end
    end
    out("Waren mit Ruf-Bedingung", n)
end

if Core.Debug and Core.Debug.AddCheck then
    Core.Debug.AddCheck("rufware", {
        owner = ADDON,
        title = "Ruf-Bedingung der Waren laut Tooltip neben Blizzards „kaufbar“ (Händler-Tooltip)",
        run = function(out) V.CheckRep(out) end,
    })
end

---------------------------------------------------------------------------
-- Spielprüfung „pvpware“ (Rest aus P3-ezMerchant-04, nur zur Klärung; nur mit „/ez debug entwickler an“, rein lesend):
-- Sperrt der PvP-Rang (ItemSparse RequiredPVPRank, rund 450 Gegenstände in 71309) in Forever den Kauf? Bei offenem Händler
-- je Ware mit einer Tooltip-Zeile der Art UsageRequirement/PvPRank (Forever-Quelle Blizzard_APIDocumentationGenerated/
-- TooltipInfoSharedDocumentation.lua: Zeilenart 43, Bedingung 8) deren Text, ob Blizzard sie rot zeichnet, und Blizzards
-- eigene Antwort am Händler (isPurchasable). Den Rang liest ezCore schon (Core.Knowledge.Requirement: pvpRank, pvpMet;
-- V.RepRequirement reicht ihn durch); erst nach diesem Spieltest zählt der Händler-Tooltip ihn mit – bis dahin nur diese
-- Prüfung (P4-ezMerchant-01: kein zweiter Leser neben Requirement).
---------------------------------------------------------------------------

local function LineField(line, name)
    local value = line[name]
    if value == nil and type(line.args) == "table" then
        for _, arg in ipairs(line.args) do
            if type(arg) == "table" and arg.field == name then value = arg.colorVal or arg.intVal or arg.stringVal end
        end
    end
    if ns.IsSecret(value) then return nil end
    return value
end

-- Zeile „Benötigt Rang …“ einer Ware laut Blizzards Tooltip-Daten: { text, red = true | false | nil } oder nil.
function V.PvPRankLine(itemID)
    local api, E = rawget(_G, "C_TooltipInfo"), rawget(_G, "Enum")
    local lineType = type(E) == "table" and type(E.TooltipDataLineType) == "table" and E.TooltipDataLineType.UsageRequirement
    local rankType = type(E) == "table" and type(E.TooltipDataUsageRequirementType) == "table"
        and E.TooltipDataUsageRequirementType.PvPRank
    if not (lineType and rankType and type(api) == "table" and type(api.GetItemByID) == "function") then return nil end
    local ok, data = pcall(api.GetItemByID, itemID)
    if not ok or ns.IsSecret(data) or type(data) ~= "table" or type(data.lines) ~= "table" then return nil end
    for _, line in ipairs(data.lines) do
        if type(line) == "table" and not ns.IsSecret(line) and LineField(line, "type") == lineType
            and LineField(line, "requirementType") == rankType then
            local c, red = LineField(line, "leftColor"), nil
            local r, g, b = type(c) == "table" and ns.Num(c.r), type(c) == "table" and ns.Num(c.g), type(c) == "table" and ns.Num(c.b)
            if r and g and b then red = r >= 0.9 and g <= 0.35 and b <= 0.35 end
            local text = LineField(line, "leftText")
            return { text = type(text) == "string" and text or nil, red = red }
        end
    end
    return nil
end

function V.CheckRank(out)
    if not (MerchantFrame and MerchantFrame:IsShown() == true) then
        return out("Hinweis", "Händler mit Waren, die einen PvP-Rang verlangen (Rüstmeister der Ehrenhalle), öffnen, dann noch einmal")
    end
    local n = 0
    for index = 1, ns.Num(GetMerchantNumItems()) or 0 do
        local id = GetMerchantItemID and ns.Num(GetMerchantItemID(index))
        local rank = id and V.PvPRankLine(id)
        if rank then
            n = n + 1
            if n <= V.CHECK_MAX then
                local info = C_MerchantFrame.GetItemInfo(index)
                local buyable                                       -- Blizzards Antwort (nil: nicht lesbar)
                if type(info) == "table" then buyable = info.isPurchasable end
                local red = rank.red
                if red == nil then red = "unbekannt" end
                local name = ItemName(id) or ("#" .. id)
                out(("%s: „%s“, Zeile rot"):format(name, tostring(rank.text or "?")), red)
                out(("%s: kaufbar laut Blizzard"):format(name), buyable)
            end
        end
    end
    out("Waren mit PvP-Rang-Bedingung", n)
    if n > 0 then out("Hinweis", "Rote Zeile und „kaufbar: true“ heißt: der Rang sperrt den Kauf nicht – bitte die Ausgabe schicken") end
end

if Core.Debug and Core.Debug.AddCheck then
    -- „pvpware“, nicht „pvprang“: diesen Namen hat ezPanels Baustein „PvP-Rang“ – eine Anmeldung je Name, sonst ersetzt
    -- die spätere die frühere (P3-uebergreifend-01, 15.12.2026)
    Core.Debug.AddCheck("pvpware", {
        owner = ADDON,
        title = "PvP-Rang als Kauf-Bedingung: Tooltip-Zeile neben Blizzards „kaufbar“ (nur zur Klärung)",
        run = function(out) V.CheckRank(out) end,
    })
end
