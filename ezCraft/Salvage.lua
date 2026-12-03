local ADDON, ns = ...
local L = ns.L
local Core = ezCore
local Data = ns.Data

--[[
    Entzaubern: Wert im Tooltip und Liste der Kandidaten in der Tasche (Wunsch des Nutzers,
    13.11.2026: „enchantrix ist aber mehr als das oder, es fragt ob etwas entzaubert oder zerkleinert werden soll“).

    Daten und Rechnung kommen aus ezCore (Core.Salvage, Tabelle „Zerlegen“ je Art; Preise aus Core.Prices). ezCraft
    zeigt nur an und merkt, was der Spieler nicht vorgeschlagen haben will (ezCraftDB.salvageIgnore[itemID] = true).
    Solange ezCores Tabelle als ungeprüft gilt (unverified), steht ezCores Text „ungeprüft – im Spiel abgleichen“ dabei.

      Tooltip     „Entzaubern: ≈ 3s 20k“, je Material Anteil, Menge und Wert, dazu die Aussage „Entzaubern bringt mehr
                  als der Händler und die Auktion“ (die Preise selbst stehen schon im Tooltip; den Auktionspreis nennt
                  ezCraft nur, wenn ihn kein anderer zeigt – CRAFT-15). Abschnitt „ezCraft.salvage“, Schalter
                  tooltipSalvage. Im Reiter „Entzaubern“ bleibt die Vergleichszeile „Händler … · Auktion …“
      Kandidaten  Sal.Candidates() → Ausrüstung in der Tasche, die sich entzaubern lässt – ohne Ignoriertes und ohne
                  das, was ezGear als besser bewertet. Ansicht „Entzaubern“ am Berufefenster (Panel.lua, Schalter
                  salvageTab; nur, wenn der Charakter entzaubern kann)

      Klick       je Zeile ein Symbol „Entzaubern“: ein Klick entzaubert genau diesen Gegenstand über ezCores sicheren
                  Knopf (Core.SecureButton, Abschnitt „Entzaubern per Klick“ unten; nur außerhalb des Kampfes, CRAFT-09)
      Marke       „lohnt sich zu entzaubern“ am Taschenplatz über ezCores Platzmarken (Schalter salvageMark, CRAFT-10)
      Nachfrage   kommt ein lohnender Gegenstand neu in die Tasche: Blizzards Rückfrage „Entzaubern / Nein / Niemals“
                  (Sal.Ask, Abschnitt „Nachfrage beim Erhalt“ unten; Schalter salvageAsk, Entscheidung vom 21.11.2026)
      bei dir     zweite Stufe (EC-52): was beim Entzaubern bei dir wirklich herauskam (Sal.Own, ezCores Entdecker-
                  Datenbank Core.Drops.Salvage) – je Material „· bei dir 3×“, dazu „bei dir 5× entzaubert“; NEBEN der
                  Tabelle, die bis zum Abgleich „ungeprüft“ bleibt. Der erwartete Wert rechnet weiter mit der Tabelle

    Sondieren und Mahlen: erst, wenn der Client die Zauber hat (ezCore hält sie unsichtbar).
]]

local Sal = {}
ns.Salvage = Sal

local Plain, Num, Call = Core.Plain, Core.Num, Core.Call
local EMPTY = {}
Sal.MARK_TEXTURE = "Interface\\Icons\\INV_Enchant_Disenchant"   -- Marke am Taschenplatz und Knopf je Zeile

local function Lib()
    local S = Core.Salvage
    return type(S) == "table" and type(S.For) == "function" and S or nil
end

function Sal.Available() return Lib() ~= nil end

-- Kann der gespielte Charakter entzaubern (Zauber gelernt)?
function Sal.CanDisenchant()
    local S = Lib()
    return S ~= nil and type(S.Known) == "function" and Call(S.Known, "disenchant") == true
end

-- Rücksicht (Leitlinie 9): Name eines Addons, das den Entzauber-Wert schon zeigt (ezCores Erkennung), sonst nil.
function Sal.Other()
    local label = ns.OtherFor("salvageValue")     -- Gerüst: Core.WhoHandles, innen gesichert
    return type(label) == "string" and label or nil
end

--[[
    Sal.Info(item) → Angaben oder nil, Grund (ezCores Gründe: "type", "quality", "level", "loading", "missing" …)
      item = itemID oder Link (ein Link zählt mit dem Itemlevel seiner Variante)
      { itemID, kind, spell (Zerlege-Zauber), label („Entzaubern“), known (der Charakter kann es), unverified,
        materials = { { id, name, chance (0–1), min, max, expected, price, value } … häufigstes zuerst },
        value = erwarteter Wert in Kupfer oder nil (kein Material hat einen Preis), complete (jedes Material hat einen),
        vendor = Händlerpreis oder nil, auction = Auktionspreis je Stück oder nil }
]]
function Sal.Info(item)
    local S = Lib()
    if not S or Core.IsSecret(item) or item == nil then return nil, "missing" end
    local result, reason = Call(S.For, item)
    result = Plain(result)
    if type(result) ~= "table" or type(result.materials) ~= "table" then return nil, Plain(reason) end
    local value, detail, detailNoPrice
    if type(S.Value) == "function" then value, detail, detailNoPrice = Call(S.Value, item, 1) end
    value = Num(Plain(value))
    if type(detail) ~= "table" then detail = type(detailNoPrice) == "table" and detailNoPrice or EMPTY end
    local byID = {}
    for _, part in ipairs(type(detail.parts) == "table" and detail.parts or EMPTY) do
        if type(part) == "table" and part.id then byID[part.id] = part end
    end
    local info = { itemID = Num(result.itemID) or Core.ItemID(item), kind = result.kind, spell = Num(result.spell),
        known = result.known == true, unverified = result.unverified == true, materials = {}, value = value, complete = value ~= nil and detail.complete == true }
    info.label = type(S.Label) == "function" and Plain(Call(S.Label, result.kind)) or nil
    if type(info.label) ~= "string" or info.label == "" then info.label = L.SALVAGE_TITLE end
    for _, m in ipairs(result.materials) do
        local id = type(m) == "table" and Num(m.id)
        if id then
            local part = byID[id] or EMPTY
            info.materials[#info.materials + 1] = { id = id, name = Data.ItemName(id), chance = Num(m.chance) or 0,
                min = Num(m.min) or 1, max = Num(m.max) or Num(m.min) or 1, expected = Num(m.expected) or 0,
                price = Num(part.price), value = Num(part.value) }
        end
    end
    if #info.materials == 0 then return nil, "type" end
    info.vendor = type(Core.VendorPrice) == "function" and Num(Plain(Call(Core.VendorPrice, item))) or nil
    if info.vendor and info.vendor <= 0 then info.vendor = nil end
    local price = info.itemID and Data.Price(info.itemID)
    info.auction = price and price.each or nil
    return info
end

--[[
    Sal.Own(itemID, spell) → eigene Beobachtung oder nil (zweite Stufe der Entzauber-Werte, EC-52; DG-07)
      Was beim Zerlegen dieses Gegenstands bei dir wirklich herauskam – ezCores Entdecker-Datenbank zählt es je
      Zerlege-Zauber und Gegenstand mit (Core.Drops.Salvage; selbst Gesammeltes, Leitlinie 11). Die Zahlen stehen
      NEBEN ezCores Tabelle, sie ersetzen sie nicht: die Tabelle bleibt „ungeprüft – im Spiel abgleichen“, bis der
      Abgleich (ezCore, Punkt 30) erledigt ist.
      { n = so oft zerlegt, label = „bei dir“ (ezCores Wortlaut), items = { [itemID] = { f = so oft dabei, s = Summe,
        lo, hi } } }
    Sal.Shared(itemID, spell) → dasselbe aus Beiträgen anderer Spieler (Core.Drops.SalvageShipped, seit 25.11.2026) oder
      nil; dazu shared = true, label = „aus Beiträgen (n Spieler), Stand Build x“, short = „aus Beiträgen“. Gezeigt wird es
      nur, solange du den Gegenstand selbst noch nie zerlegt hast; in den erwarteten Wert geht es nie ein.
]]
local function Counted(fn, itemID, spell)
    itemID = Num(itemID)
    if type(fn) ~= "function" or not itemID then return nil end
    local row, from = Call(fn, itemID, Num(spell))
    row, from = Plain(row), Plain(from)
    if type(row) ~= "table" then return nil end
    local n = (Num(row.cnt) or 0) + (Num(row.party) or 0)
    if n <= 0 then return nil end
    local items = {}
    for id, it in pairs(type(row.items) == "table" and row.items or EMPTY) do
        id = Num(id)
        local f = type(it) == "table" and Num(it.f) or nil
        if id and f and f > 0 then items[id] = { f = f, s = Num(it.s) or 0, lo = Num(it.lo), hi = Num(it.hi) } end
    end
    local label = type(from) == "table" and Plain(from.label) or nil
    if type(label) ~= "string" or label == "" then label = nil end
    return { n = n, label = label, items = items }
end

function Sal.Own(itemID, spell)
    local D = Core.Drops
    local own = Counted(type(D) == "table" and D.Salvage or nil, itemID, spell)
    if own then own.label = own.label or Core.L.DB_OWN end
    return own
end

function Sal.Shared(itemID, spell)
    local D = Core.Drops
    local shared = Counted(type(D) == "table" and D.SalvageShipped or nil, itemID, spell)
    if not shared then return nil end
    shared.shared, shared.short = true, Core.L.SOURCES_SHIP
    shared.label = shared.label or shared.short
    return shared
end

-- Menge, wie sie bei dir herauskam: „1–3“ bzw. „2“
local function OwnAmount(it)
    if it.lo and it.hi and it.hi > it.lo then return ("%d–%d"):format(it.lo, it.hi) end
    if it.lo then return tostring(it.lo) end
    return tostring(math.floor(it.s / it.f + 0.5))
end

---------------------------------------------------------------------------
-- Tooltip
---------------------------------------------------------------------------

local ORDER = 28            -- nach „Rezept und Zutaten“ (27), vor der Einkaufsliste (30)
-- Farben der Zeilen sind Rollen (Core.Style.COLOR, dazu "hint" = Core.GREY), gezeichnet über ns.TipLines (Welle 23, A2)

local function AmountText(m)
    if m.max > m.min then return ("%d–%d"):format(m.min, m.max) end
    return tostring(m.min)
end

-- „80 % · 1–2× Seltsamer Staub“
-- Das Symbol des Materials steht vor seinem Namen (ezCores Helfer Core.ItemIconText, Wunsch vom 18.11.2026 „mit den
-- item icons“); ohne Symbol nur der Name.
function Sal.MaterialText(m)
    return L.SALVAGE_MATERIAL:format(math.floor(m.chance * 100 + 0.5), AmountText(m), Core.ItemIconText(m.id, m.name))
end

-- Steht der Auktionspreis des Gegenstands schon im selben Item-Tooltip (CRAFT-15)? ezAuction meldet seine Zeile über
-- ezCores Core.Tooltip.ClaimLine("price") an, Auctionator zeigt ihn selbst (ezCores Erkennung „auctionTooltip“).
-- → Name dessen, der ihn zeigt, oder nil. Den Händlerpreis zeigt Blizzard immer selbst.
function Sal.AuctionShown(itemID, link)
    local T = Core.Tooltip
    if type(T) == "table" and type(T.Shows) == "function" and itemID then
        local shown, owner = Call(T.Shows, itemID, "price", link)
        if shown == true then return type(owner) == "string" and owner or "ezAuction" end
    end
    local other = ns.OtherFor("auctionTooltip")
    return type(other) == "string" and other or nil
end

local function Joined(parts)
    if #parts <= 1 then return parts[1] end
    return table.concat(parts, ", ", 1, #parts - 1) .. L.SALVAGE_AND .. parts[#parts]
end

-- Die Aussage, die im Item-Tooltip fehlt, wenn die Preise schon dastehen: bringt Entzaubern mehr oder weniger als
-- Händler bzw. Auktion? → Text, mehr (true) | weniger (false) – nil ohne Wert oder ohne Vergleich.
-- Fehlt einem Material der Preis, ist der Wert eine Untergrenze: „mehr“ gilt trotzdem, „weniger“ sagt es dazu.
-- brief = true: kurz für die eine Zeile ohne Umschalt („weniger als der Händler“, Sal.BriefLines).
function Sal.Verdict(info, brief)
    if not (info and info.value) then return nil end
    local lessText, moreText = L.SALVAGE_LESS, L.SALVAGE_MORE
    if brief then lessText, moreText = L.SALVAGE_LESS_BRIEF, L.SALVAGE_MORE_BRIEF end
    local more, less = {}, {}
    if info.vendor then
        local list = info.value >= info.vendor and more or less
        list[#list + 1] = L.SALVAGE_VS_VENDOR
    end
    if info.auction then
        local list = info.value >= info.auction and more or less
        list[#list + 1] = L.SALVAGE_VS_AUCTION
    end
    if #less > 0 then
        -- kurz: „unvollständig“ steht schon rechts am Wert (Sal.BriefLines), nicht zweimal in der Zeile
        return lessText:format(Joined(less)) .. ((info.complete or brief) and "" or " " .. L.SALVAGE_PARTIAL), false
    end
    if #more > 0 then return moreText:format(Joined(more)), true end
    return nil
end

--[[
    Zeilen { left, right, color, rightColor } für einen Gegenstand (auch für die Tests und die Ansicht).
      opts.tooltip = true: im Item-Tooltip (Blizzards Verkaufspreis steht darüber, die Auktion je nach Sal.AuctionShown).
        Statt der Vergleichszeile „Händler … · Auktion …“ steht dann nur die fehlende Aussage (Sal.Verdict); den
        Auktionspreis nennt sie nur, wenn ihn kein anderer im Tooltip zeigt (CRAFT-15). Ohne opts (Reiter „Entzaubern“,
        eigener Tooltip ohne Preise darüber) bleibt die Vergleichszeile.
]]
function Sal.Lines(item, opts)
    local out = {}
    local info = Sal.Info(item)
    if not info then return out, nil end
    local inTooltip = type(opts) == "table" and opts.tooltip == true
    local function Line(left, right, color, rightColor)
        out[#out + 1] = { left = left, right = right, color = color or "highlight", rightColor = rightColor or "highlight" }
    end
    local head = Core.Gold(info.label .. ":")
    if info.value then
        -- „≈“: ein Erwartungswert über viele Gegenstände; unvollständig, wenn einem Material der Preis fehlt
        Line(head, L.SALVAGE_VALUE:format(Core.Money(info.value)) .. (info.complete and "" or " " .. L.SALVAGE_PARTIAL))
    else
        Line(head, L.SALVAGE_NO_PRICE, "highlight", "hint")
    end
    -- Eigene Beobachtung neben der Tabelle (EC-52): je Material „· bei dir 3×“, was nur bei dir herauskam, eigens
    local own = Sal.Own(info.itemID, info.spell) or Sal.Shared(info.itemID, info.spell)
    local who = own and (own.short or own.label)
    local inTable = {}
    for _, m in ipairs(info.materials) do
        inTable[m.id] = true
        local seen = own and own.items[m.id]
        local text = Sal.MaterialText(m) .. (seen and Core.Grey(" · " .. L.SALVAGE_OWN_PART:format(who, seen.f)) or "")
        Line("  " .. text, m.value and Core.Money(m.value) or L.SALVAGE_PRICE_UNKNOWN, "highlight", m.value and "highlight" or "hint")
    end
    if own then
        local extra = {}
        for id in pairs(own.items) do if not inTable[id] then extra[#extra + 1] = id end end
        table.sort(extra)
        for _, id in ipairs(extra) do
            local it = own.items[id]
            Line("  " .. L.SALVAGE_OWN_ONLY:format(OwnAmount(it), Core.ItemIconText(id, Data.ItemName(id)))
                .. Core.Grey(" · " .. L.SALVAGE_OWN_PART:format(who, it.f)), nil, "highlight")
        end
    end
    if inTooltip then
        local verdict, more = Sal.Verdict(info)
        local auctionText = info.auction and not Sal.AuctionShown(info.itemID, type(item) == "string" and item or nil)
            and L.SALVAGE_AUCTION:format(Core.Money(info.auction)) or nil
        if verdict then
            Line("  " .. verdict .. (auctionText and " (" .. auctionText .. ")" or ""), nil, more and "good" or "orange")
        elseif auctionText then
            Line("  " .. auctionText, nil, "highlight")
        end
        -- Erklärung der Marke am Taschenplatz (CRAFT-10): was ohne Taschenplatz prüfbar ist, wie in Sal.MarkFor – an,
        -- lohnt sich, nicht ignoriert, laut ezGear nicht besser. Platz und ezBags Schloss kennt der Tooltip nicht (Bank,
        -- Chat-Link, Auktionshaus); darum behauptet der Satz keinen Platz („in der Tasche mit diesem Zeichen markiert“).
        if Sal.MarkActive() and Sal.Worth(info) and not (info.itemID and Sal.IsIgnored(info.itemID))
            and not Sal.IsUpgrade(type(item) == "string" and item or nil) then
            Line("  " .. L.SALVAGE_MARK_LINE:format(Sal.MARK_TEXTURE), nil, "highlight")
        end
    else
        local compare = {}
        if info.vendor then compare[#compare + 1] = L.SALVAGE_VENDOR:format(Core.Money(info.vendor)) end
        if info.auction then compare[#compare + 1] = L.SALVAGE_AUCTION:format(Core.Money(info.auction)) end
        if #compare > 0 then Line("  " .. table.concat(compare, " · "), nil, "highlight") end
    end
    if own then
        Line("  " .. (own.shared and L.SALVAGE_SHIP_COUNT or L.SALVAGE_OWN_COUNT):format(own.label, own.n), nil, "hint")
    end
    if info.unverified then Line("  " .. Core.L.SALVAGE_UNVERIFIED, nil, "hint") end   -- ezCores Text, Pflicht bis zum Abgleich
    return out, info
end

function Sal.Draw(tooltip, item, opts)
    local lines = Sal.Lines(item, opts)
    if #lines == 0 then return 0 end
    Core.Tooltip.Gap(tooltip)   -- ezCores einer Trenner (S-1811-Tooltipabstand): keine doppelte Leerzeile
    ns.TipLines(tooltip, lines)
    return #lines
end

--[[
    Kurze Form im Item-Tooltip ohne Umschalt (Entscheidung des Nutzers vom 01.12.2026, „Kurz, je Modul 1 Zeile“):
    EINE Zeile „Entzaubern: 1× Kleiner gleißender Splitter · weniger als der Händler (ungeprüft)“, rechts der Wert.
    Höchstens Sal.BRIEF_MATERIALS Materialien (die wahrscheinlichsten), dann „…“. Wahrscheinlichkeiten, Preise je
    Material, eigene Beobachtungen, die Erklärung der Marke und der ganze Satz zur Quelle stehen mit Umschalt da
    (Sal.Lines); das Kennzeichen „ungeprüft“ bleibt in der kurzen Form (Pflicht laut SalvageData.lua bis zum Abgleich).
    → Zeilen wie Sal.Lines, info
]]
Sal.BRIEF_MATERIALS = 2
function Sal.BriefLines(item)
    local out = {}
    local info = Sal.Info(item)
    if not info then return out, nil end
    local list = {}
    for _, m in ipairs(info.materials) do list[#list + 1] = m end
    table.sort(list, function(a, b)
        if a.chance ~= b.chance then return a.chance > b.chance end
        return (a.id or 0) < (b.id or 0)
    end)
    local names = {}
    for i = 1, math.min(#list, Sal.BRIEF_MATERIALS) do
        names[i] = L.SALVAGE_BRIEF_MATERIAL:format(AmountText(list[i]), Core.ItemIconText(list[i].id, list[i].name))
    end
    if #list > Sal.BRIEF_MATERIALS then names[#names + 1] = "…" end
    local left = Core.Gold(info.label .. ":") .. (#names > 0 and (" " .. table.concat(names, ", ")) or "")
    local verdict, more = Sal.Verdict(info, true)
    if verdict then left = left .. " · " .. Core.Style.ColorText(more and "good" or "orange", verdict) end
    if info.unverified then left = left .. " " .. Core.Grey("(" .. Core.L.SALVAGE_UNVERIFIED_SHORT .. ")") end
    -- rechts wie in der langen Form: Wert, bei fehlendem Materialpreis mit „unvollständig“; ohne Wert „kein Preis“
    -- (Review: die Untergrenze sah sonst wie ein vollständiger Wert aus)
    local right, rightColor = L.SALVAGE_NO_PRICE, "hint"
    if info.value then
        right = L.SALVAGE_VALUE:format(Core.Money(info.value)) .. (info.complete and "" or " " .. L.SALVAGE_PARTIAL)
        rightColor = "highlight"
    end
    out[1] = { left = left, right = right, color = "highlight", rightColor = rightColor }
    return out, info
end

Core.Tooltip.AddItemSection("ezCraft.salvage", ORDER, function(tooltip, itemID, data)
    if not ns.Enabled("tooltipSalvage") or Sal.Other() then return end
    -- der Link nennt die Variante (Itemlevel); ohne Link der Grundgegenstand
    local link = Core.Tooltip.ItemLink and Call(Core.Tooltip.ItemLink, tooltip, data) or nil
    local item = type(link) == "string" and link or itemID
    local T = Core.Tooltip
    if type(T.Detail) == "function" then
        local brief = Sal.BriefLines(item)
        if #brief == 0 then return end
        if not T.Detail(tooltip) then
            T.More(tooltip)
            T.Gap(tooltip)
            ns.TipLines(tooltip, brief)
            return
        end
    end
    Sal.Draw(tooltip, item, { tooltip = true })
end, ADDON)

---------------------------------------------------------------------------
-- Kandidaten in der Tasche („Entzaubern?“ – Ja über den Zauber, Nein: nichts tun, Ignorieren: nie wieder vorschlagen)
---------------------------------------------------------------------------

local function Ignored() return ns.db and ns.db.salvageIgnore or EMPTY end

function Sal.IsIgnored(itemID) return Ignored()[itemID] == true end

function Sal.Ignore(itemID, on)
    itemID = Num(itemID)
    if not (itemID and ns.db and type(ns.db.salvageIgnore) == "table") then return false end
    ns.db.salvageIgnore[itemID] = on ~= false and true or nil
    ns.Fire("SALVAGE_CHANGED")
    return true
end

function Sal.IgnoredCount()
    local n = 0
    for _ in pairs(Ignored()) do n = n + 1 end
    return n
end

-- Alle Ignorierten wieder vorschlagen. → Anzahl
function Sal.ClearIgnored()
    local n = Sal.IgnoredCount()
    if n > 0 and ns.db then
        wipe(ns.db.salvageIgnore)
        ns.Fire("SALVAGE_CHANGED")
    end
    return n
end

-- Bewertet ezGear das Teil als besser als das Angelegte – jetzt (grüner Pfeil) oder sobald der Charakter die Waffen- bzw.
-- Rüstungsfertigkeit gelernt hat bzw. die Stufe reicht (gelber Pfeil, Paket ezgear/lernbar-tragbar)? Dann wird es nie
-- vorgeschlagen – man soll nicht zerlegen, was nach dem Waffenmeister oder ein paar Stufen später besser ist. Die Regel
-- gehört ezGear (Core.GearProtects); lädt es noch, gilt das Teil vorsichtshalber als besser (GEAR_SCORES_CHANGED holt es nach).
local function IsUpgrade(link)
    return type(link) == "string" and Core.GearProtects(ns, link, link)
end
Sal.IsUpgrade = IsUpgrade   -- auch für den Item-Tooltip (Sal.Lines steht weiter oben)

-- Trägt der Taschenplatz ezBags Schloss „nie verkaufen“? Die EINE Auskunft dafür ist ezCore.API("ezBag").IsLocked
-- (CRAFT-10, Entscheidung „Auctionator und GatherMate ablösen“ vom 14.11.2026: keine eigene Marke „behalten“).
-- Ohne ezBag (oder mit einer Fassung ohne IsLocked) gibt es kein Schloss.
function Sal.IsLocked(bag, slot)
    local api = Core.API("ezBag")
    local fn = api and api.IsLocked
    if type(fn) ~= "function" then return false end
    return Call(fn, bag, slot) == true
end

-- Nie vorschlagen: ignoriert, mit ezBags Schloss oder laut ezGear besser als das Angelegte (auch erst nach dem Lernen).
local function Excluded(itemID, link, bag, slot)
    return Sal.IsIgnored(itemID) or Sal.IsLocked(bag, slot) or IsUpgrade(link)
end

-- Ausrüstung in der Tasche, die sich entzaubern lässt: { { bag, slot, itemID, link, name, icon, info } … },
-- wertvollstes zuerst (ohne Preis ans Ende, dann nach Name). Zweite Rückgabe: Anzahl übersprungener (ignoriert,
-- mit ezBags Schloss, besser).
function Sal.Candidates()
    local list, skipped = {}, 0
    if not Lib() then return list, skipped end
    Core.ForEachBagItem(function(bag, slot, item)
        local itemID = Num(item.itemID)
        local link = Plain(item.hyperlink)
        if not itemID or item.isLocked then return end
        local info = Sal.Info(type(link) == "string" and link or itemID)
        if not info then return end
        if Excluded(itemID, link, bag, slot) then
            skipped = skipped + 1
            return
        end
        list[#list + 1] = { bag = bag, slot = slot, itemID = itemID, link = link, name = Data.ItemName(itemID),
            icon = Data.ItemIcon(itemID), info = info }
    end, "sell")
    table.sort(list, function(a, b)
        local va, vb = a.info.value or -1, b.info.value or -1
        if va ~= vb then return va > vb end
        if a.name ~= b.name then return a.name < b.name end
        if a.bag ~= b.bag then return a.bag < b.bag end
        return a.slot < b.slot
    end)
    return list, skipped
end

---------------------------------------------------------------------------
-- Marke „lohnt sich zu entzaubern“ am Taschenplatz (CRAFT-10; Entscheidungsfrage 3 vom 13.11.2026: Liste plus
-- Marke an der Tasche; die Nachfrage kam am 21.11.2026 dazu – Abschnitt „Nachfrage beim Erhalt“). Angemeldet bei ezCores Platzmarken (Core.SlotMarks, Frage 18 –
-- Empfehlung umgesetzt, Antwort offen): mit ezBag zeichnet ezBag sie, ohne ezBag ezCore an Blizzards Taschen.
-- Gezeigt wird sie nur, wenn der gespielte Charakter entzaubern kann, nur in den Taschen (nicht in der Bank) und nur
-- für Gegenstände, die auch die Liste vorschlagen würde. Schalter salvageMark.
---------------------------------------------------------------------------

Sal.MARK_KEY = "ezCraft.salvage"
local MARK = { texture = Sal.MARK_TEXTURE }

-- Lohnt sich das Entzaubern? Der erwartete Wert liegt über dem Händlerpreis und über dem Auktionspreis – soweit
-- sie bekannt sind; ohne Wert nie (ein Material ohne Preis macht den Wert zur Untergrenze, das reicht).
function Sal.Worth(info)
    if not (type(info) == "table" and info.value and info.value > 0) then return false end
    if info.vendor and info.value <= info.vendor then return false end
    if info.auction and info.value <= info.auction then return false end
    return true
end

-- Zeigt ezCraft die Marke gerade überhaupt (Schalter an, ezCores Platzmarken da, der Charakter kann entzaubern)?
function Sal.MarkActive()
    return ns.Enabled("salvageMark") and type(Core.SlotMarks) == "table" and Sal.CanDisenchant()
end

local function InBags(bag)
    for _, b in ipairs(Core.BagList("sell") or EMPTY) do
        if b == bag then return true end
    end
    return false
end

-- fn der Platzmarke: fn(itemID, link, bag, slot, quality) → Marke oder nil
function Sal.MarkFor(itemID, link, bag, slot, quality)
    if not Sal.MarkActive() then return nil end
    itemID, link, bag, slot = Num(Plain(itemID)), Plain(link), Num(Plain(bag)), Num(Plain(slot))
    if not (itemID and bag and slot) or not InBags(bag) then return nil end
    quality = Num(Plain(quality))
    if quality and (quality < 2 or quality > 4) then return nil end   -- entzaubern lässt sich Grün bis Violett
    if Excluded(itemID, link, bag, slot) then return nil end
    if not Sal.Worth(Sal.Info(type(link) == "string" and link or itemID)) then return nil end
    return MARK
end

function Sal.RegisterMark()
    local M = Core.SlotMarks
    if not (type(M) == "table" and type(M.Add) == "function") then return false end
    return Call(M.Add, Sal.MARK_KEY, { order = 60, owner = ADDON, fn = Sal.MarkFor }) == true
end

local function RefreshMarks()
    local M = Core.SlotMarks
    if type(M) == "table" and type(M.Refresh) == "function" then Call(M.Refresh) end
end
Sal.RefreshMarks = RefreshMarks

ns.OnReady(function() Sal.RegisterMark() end)
ns.Listen("SALVAGE_CHANGED", RefreshMarks)
Core.Listen("PRICES_CHANGED", RefreshMarks, ADDON)
Core.Listen("PRICES_SCAN_DONE", RefreshMarks, ADDON)
-- ezGear bewertet neu (besser als das Angelegte): Marken und die offene Liste
Core.Listen("GEAR_SCORES_CHANGED", function() ns.Fire("SALVAGE_CHANGED") end, ADDON)
ns.On("SPELLS_CHANGED", RefreshMarks)                     -- Entzaubern gelernt
ns.OnSettingChanged(function(key)
    if key == "salvageMark" or key == nil then RefreshMarks() end
end)

---------------------------------------------------------------------------
-- Entzaubern per Klick in der Liste „Entzaubern“ (CRAFT-09) über ezCores sicheren Knopf (Core.SecureButton)
--
-- Zauber auf einen Taschenplatz wirken ist eine geschützte Aktion. Ein geschützter Knopf als Kind des Seitenteils
-- machte das Seitenteil und das Berufefenster im Kampf selbst geschützt (Blizzard könnte es dann nicht mehr
-- schließen). Deshalb gibt es EINEN sicheren Knopf (Eltern: UIParent, nur Technik – kein Fenster), der außerhalb des
-- Kampfes über das sichtbare Symbol einer Zeile gelegt wird, sobald die Maus darauf zeigt (Sal.Arm). Er trägt das
-- Makro „/cast Entzaubern“ + „/use Tasche Platz“ für genau diesen Gegenstand:
--   ein Klick = ein Gegenstand, nie automatisch; vor dem Klick prüft PreClick, dass derselbe Gegenstand noch
--   ungesperrt auf dem Platz liegt (sonst leert er das Makro und sagt es); nach dem Klick ist der Knopf entschärft.
--   Beim Kampfbeginn (PLAYER_REGEN_DISABLED – da ist es noch erlaubt) wird er gelöst und versteckt; im Kampf ist das
--   Symbol der Zeile ausgegraut und sagt im Tooltip, warum.
---------------------------------------------------------------------------

Sal.BUTTON_NAME = "ezCraftDisenchantButton"
local secure      -- Griff von Core.SecureButton
local armed       -- { entry, anchor } solange der Knopf über einer Zeile liegt

-- Makro für einen Eintrag aus Sal.Candidates: „/cast Entzaubern\n/use 0 5“ (Zaubername in der Spielsprache, ezCore).
function Sal.MacroText(entry)
    local spell = entry and entry.info and entry.info.label or L.SALVAGE_TITLE
    return ("/cast %s\n/use %d %d"):format(spell, entry.bag, entry.slot)
end

-- Liegt noch derselbe Gegenstand ungesperrt auf dem Platz? → true | false, "gone" | "busy"
function Sal.SlotHolds(entry)
    local get = C_Container and C_Container.GetContainerItemInfo
    local info = type(get) == "function" and Plain(Call(get, entry.bag, entry.slot)) or nil
    if type(info) ~= "table" or Num(Plain(info.itemID)) ~= entry.itemID then return false, "gone" end
    if Plain(info.isLocked) == true then return false, "busy" end
    return true
end

-- Zaubert oder kanalisiert der Charakter gerade, oder wartet ein Zauber auf sein Ziel? Dann schlüge „/cast Entzaubern“
-- fehl, und die zweite Makrozeile „/use Tasche Platz“ legte die Ausrüstung an (gebunden: still). Das trifft vor allem
-- den zweiten schnellen Klick, während das erste Entzaubern noch läuft – der nächste Gegenstand ist da schon nachgerückt.
-- Also nichts tun. Ein geheimer Wert gilt als „beschäftigt“ – ein verweigerter Klick lässt sich wiederholen.
local function Busy(value)
    if Core.IsSecret(value) then return true end
    return value ~= nil and value ~= false
end
function Sal.PlayerBusy()
    if Busy((Call(_G.UnitCastingInfo, "player"))) or Busy((Call(_G.UnitChannelInfo, "player"))) then return true end
    return Busy((Call(_G.SpellIsTargeting)))
end

-- Tooltip des Klicks (sichtbares Symbol und darübergelegter Knopf): was passiert, bzw. warum nicht.
function Sal.ClickTip(tooltip, entry)
    if not entry then return end
    tooltip:SetText(L.SALVAGE_TITLE)
    ns.TipLine(tooltip, L.SALVAGE_CLICK_TIP:format(entry.name or "?", entry.bag, entry.slot), "highlight", true)
    if Core.InCombat() then ns.TipLine(tooltip, Sal.CombatText(), "bad", true) end
end

-- Derselbe Satz wie Core.CombatNotice (T18-1) als Tooltip-Zeile: „Entzaubern geht im Kampf nicht – …“
function Sal.CombatText()
    return Core.CombatText(L.SALVAGE_WHAT)
end

local function OnEnterSecure(frame)
    if not armed then return end
    GameTooltip:SetOwner(frame, "ANCHOR_RIGHT")
    Sal.ClickTip(GameTooltip, armed.entry)
    GameTooltip:Show()
end

local function OnLeaveSecure()
    GameTooltip_Hide()
    if armed and armed.sticky then return end   -- über der Nachfrage bleibt er liegen, bis sie zu ist
    Sal.Disarm()
end

local function PreClick()
    local entry = armed and armed.entry
    local ok, why = false, "gone"
    if entry then ok, why = Sal.SlotHolds(entry) end
    if ok and Sal.PlayerBusy() then ok, why = false, "casting" end
    if armed then armed.refused = not ok and why or nil end
    if not ok and secure then
        secure:SetAction(nil)   -- dieser Klick tut nichts (außerhalb des Kampfes wirkt das sofort)
        ns.Print(why == "casting" and L.SALVAGE_CLICK_CASTING or why == "busy" and L.SALVAGE_CLICK_BUSY
            or L.SALVAGE_CLICK_GONE)
    end
end

local function PostClick()
    local was = armed
    -- Über der Nachfrage (sticky): hat der Klick nichts getan, weil gerade ein Zauber läuft oder der Platz gesperrt
    -- ist, bleibt der Knopf liegen und wird neu belegt – der nächste Klick versucht es wieder.
    if was and was.sticky and (was.refused == "casting" or was.refused == "busy") and not Core.InCombat() then
        was.refused = nil
        if secure then secure:SetAction({ type = "macro", macrotext = Sal.MacroText(was.entry) }) end
        return
    end
    Sal.Disarm(true)            -- ein Klick, ein Gegenstand: für den nächsten neu auf das Symbol zeigen
    if was and type(was.onDone) == "function" then Core.Try(ADDON, "Entzaubern onDone", was.onDone, was.refused or "clicked") end
    if ns.Panel and ns.Panel.RefreshSoon then ns.Panel.RefreshSoon() end
end

local function SecureHandle()
    if secure then return secure end
    if type(Core.SecureButton) ~= "function" then return nil end
    local handle = Core.SecureButton(Sal.BUTTON_NAME, {
        owner = ADDON,
        onCreate = function(frame)
            frame:SetScript("PreClick", PreClick)
            frame:SetScript("PostClick", PostClick)
            frame:HookScript("OnEnter", OnEnterSecure)
            frame:HookScript("OnLeave", OnLeaveSecure)
            if frame.SetHighlightTexture then frame:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD") end
        end,
    })
    secure = handle
    return secure
end

-- Legt den sicheren Knopf über anchor (das Symbol der Zeile) und belegt ihn mit dem Makro für entry.
-- opts (frei): sticky = true – beim Verlassen mit der Maus bleibt er liegen (Knopf „Entzaubern“ der Nachfrage);
-- onDone(ergebnis) nach dem Klick: "clicked" (entzaubert), "gone" (nicht mehr da), bei sticky sonst nichts.
-- → true | false, Grund ("combat", "unknown" – der Charakter kann nicht entzaubern, "missing" – kein sicherer Knopf)
function Sal.Arm(anchor, entry, opts)
    if not (anchor and entry and entry.bag and entry.slot) then return false, "invalid" end
    if Core.InCombat() then return false, "combat" end
    if not Sal.CanDisenchant() then return false, "unknown" end
    -- liegt er über der Nachfrage, bleibt er dort, bis sie beantwortet ist (eine Zeile des Seitenteils wartet)
    if armed and armed.sticky and not (opts and opts.sticky) then return false, "asking" end
    local handle = SecureHandle()
    if not handle then return false, "missing" end
    armed = { entry = entry, anchor = anchor, sticky = opts and opts.sticky == true or nil, onDone = opts and opts.onDone }
    handle:SetAction({ type = "macro", macrotext = Sal.MacroText(entry) })
    -- Deckungsgleich darüber, aber ohne Anker an anchor: Der Client verweigert dem sicheren Knopf den Anker an Knopf 1
    -- der Nachfrage (Blizzards Dialog hängt seine Knöpfe unter den Text – „Cannot anchor protected frames to regions“,
    -- Spieltest vom 03.12.2026). ezCores Cover legt ihn mit Bildschirmkoordinaten darüber und lässt ihn folgen.
    handle:Cover(anchor)
    handle:Show()
    return true
end

-- Entschärfen: Makro leeren, verstecken, vom Symbol lösen (Release beendet auch das Folgen von Cover). Außerhalb des
-- Kampfes sofort; im Kampf ist er schon gelöst.
-- Über der Nachfrage (sticky) nur mit force – das Seitenteil ruft Disarm bei jedem Auffrischen.
function Sal.Disarm(force)
    if armed and armed.sticky and not force then return end
    local was = armed
    armed = nil
    if not secure or Core.InCombat() then return end
    if not was and not secure:Shown() then return end   -- nichts zu lösen (Panel.Refresh ruft das oft)
    secure:Release()
    secure:Do(function(frame) frame:ClearAllPoints() end, "detach")
end

function Sal.Armed() return armed end
function Sal.SecureButton() return secure end

-- Kampfbeginn: Die Sperre greift erst nach dem Ereignis – jetzt lösen und ausblenden. Im Kampf kann der Knopf dem
-- Symbol nicht folgen (Cover ruht dann); er läge sonst scharf an einer Stelle, an der vielleicht schon anderes liegt.
ns.On("PLAYER_REGEN_DISABLED", function() Sal.Disarm(true) end)

---------------------------------------------------------------------------
-- Nachfrage beim Erhalt (Entscheidung des Nutzers vom 21.11.2026, hebt Entscheidung 3 vom 13.11.2026 auf: „soll fragen
-- ob es entzaubert werden soll und ich muss mit button zustimmen, ablehnen oder niemals drücken können“; Auswahl „Nur
-- wenn es sich lohnt (Empfohlen)“). Kommt ein Gegenstand neu in die Taschen, bei dem Entzaubern mehr bringt als Händler
-- und Auktion (Sal.Worth – dieselbe Regel wie die Marke am Platz), fragt Blizzards Rückfrage-Fenster (eigener Eintrag
-- in StaticPopupDialogs, Leitlinie 5):
--   „Entzaubern“  darüber liegt der sichere Knopf (Sal.Arm mit sticky): ein Klick entzaubert genau diesen Gegenstand
--   „Nein“        nur diesmal (Esc ebenso)
--   „Niemals“     ignorieren (Sal.Ignore; „Ignorierte zurück“ im Reiter „Entzaubern“ holt ihn wieder)
-- Neu heißt: mehr Stück dieser itemID in den Taschen als beim letzten Lesen (Ask.Scan) – nach itemID, nicht nach Link:
-- der Link ändert sich mit Stufe, Spezialisierung, Verzauberung (Review 21.11.2026). Beim ersten Lesen nach dem Anmelden
-- gilt alles Vorhandene als gesehen; Umräumen ändert die Zahl nicht. Was bei offener Bank, Post, beim Händler, Handel
-- oder Auktionshaus in die Taschen kommt, gilt als gesehen (dort holst du es selbst – keine Frage), ebenso kurz nach dem
-- Schließen, nach einem Ladebildschirm und nach einem Wechsel der Ausrüstung (das abgelegte Teil rutscht in die Tasche).
-- Teile eines Ausrüstungssets fragt ezCraft nie. Im Kampf wartet die Frage (Ask.fighting, PLAYER_REGEN_ENABLED fragt
-- weiter); beginnt ein Kampf, während sie offen ist, schließt ezCraft sie und fragt danach wieder. Schalter salvageAsk.
---------------------------------------------------------------------------

Sal.POPUP = "EZCRAFT_SALVAGE_ASK"
local Ask = { queue = {} }
Sal.Ask = Ask

-- Fenster, bei denen Gegenstände ohne Beute in die Taschen kommen (Enum.PlayerInteractionType, Namen wie im Client)
local QUIET_TYPES = { "TradePartner", "Merchant", "Banker", "GuildBanker", "MailInfo", "Auctioneer", "AccountBanker",
    "VoidStorageBanker", "ItemUpgrade" }
local quiet = {}
Ask.SETTLE = 2   -- Sekunden nach Schließen, Ladebildschirm oder Ausrüstungswechsel, in denen Neues als gesehen gilt

local function Now() return Core.Uptime() end   -- Laufzeit der Sitzung (ezCore)

-- Eine Weile nichts fragen, nur merken (Ausrüstungswechsel, Fenster geschlossen, Ladebildschirm)
function Ask.Settle(seconds) Ask.quietUntil = Now() + (seconds or Ask.SETTLE) end

function Ask.Active()
    return ns.Enabled("salvageAsk") and Sal.Available() and Sal.CanDisenchant()
end

function Ask.Quiet() return next(quiet) ~= nil or Now() < (Ask.quietUntil or 0) end

local function QuietType(kind)
    local enum = Enum and Enum.PlayerInteractionType
    if type(enum) ~= "table" or Core.IsSecret(kind) then return nil end
    for _, name in ipairs(QUIET_TYPES) do
        if enum[name] ~= nil and enum[name] == kind then return name end
    end
    return nil
end
Ask.QuietType = QuietType

function Ask.SetQuiet(name, on) quiet[name] = on and true or nil end

-- Taschen lesen; neue Stück eines entzauberbaren Gegenstands, die sich lohnen, kommen in die Reihe. → Anzahl neu gereiht
function Ask.Scan()
    local counts, slots, where = {}, {}, {}
    Core.ForEachBagItem(function(bag, slot, item)
        local itemID = Num(Plain(item.itemID))
        if not itemID then return end
        local link = Plain(item.hyperlink)
        if type(link) ~= "string" then link = nil end
        local key = itemID
        counts[key] = (counts[key] or 0) + 1
        local list = slots[key]
        if not list then
            list = {}
            slots[key] = list
        end
        list[#list + 1] = { bag = bag, slot = slot, itemID = itemID, link = link }
        where[bag .. ":" .. slot] = itemID
    end, "sell")
    local seen, before = Ask.seen, Ask.where or EMPTY
    Ask.seen, Ask.where = counts, where
    if not seen or Ask.Quiet() or not Ask.Active() then return 0 end   -- erstes Lesen, Bank/Post/… offen, aus
    local added = 0
    for key, n in pairs(counts) do
        local more = n - (seen[key] or 0)
        if more > 0 then
            -- welches Stück neu ist: zuerst die Plätze, auf denen vorher nicht dieser Gegenstand lag
            local fresh, old = {}, {}
            for _, s in ipairs(slots[key]) do
                if before[s.bag .. ":" .. s.slot] == key then old[#old + 1] = s else fresh[#fresh + 1] = s end
            end
            for _, s in ipairs(old) do fresh[#fresh + 1] = s end
            for i = 1, more do
                if Ask.Offer(fresh[i]) then added = added + 1 end
            end
        end
    end
    if added > 0 then Ask.Next() end
    return added
end

-- Einen Platz prüfen und einreihen: entzauberbar, nicht ausgeschlossen (ignoriert, ezBags Schloss, laut ezGear besser),
-- und Entzaubern lohnt sich. → true, wenn eingereiht
function Ask.Offer(s)
    if not (s and s.itemID) then return false end
    if Excluded(s.itemID, s.link, s.bag, s.slot) or Ask.InSet(s.bag, s.slot) then return false end
    local info = Sal.Info(s.link or s.itemID)
    if not (info and Sal.Worth(info)) then return false end
    for _, e in ipairs(Ask.queue) do
        if e.bag == s.bag and e.slot == s.slot then return false end
    end
    Ask.queue[#Ask.queue + 1] = { bag = s.bag, slot = s.slot, itemID = s.itemID, link = s.link,
        name = Data.ItemName(s.itemID), icon = Data.ItemIcon(s.itemID), info = info }
    return true
end

-- Gehört der Gegenstand zu einem Ausrüstungsset (Blizzards C_Container.GetContainerItemEquipmentSetInfo)?
function Ask.InSet(bag, slot)
    local get = C_Container and C_Container.GetContainerItemEquipmentSetInfo
    if type(get) ~= "function" then return false end
    return Plain(Call(get, bag, slot)) == true
end

-- Text der Frage: Symbol und Name, darunter „Entzaubern? ≈ 1s 20k (Händler 40k · Auktion 80k)“
function Ask.Text(entry)
    local info = entry.info or EMPTY
    local name = entry.link or entry.name or ("item:" .. tostring(entry.itemID))
    local head = entry.icon and ("|T%s:20|t %s"):format(tostring(entry.icon), name) or name
    local value = info.value and L.SALVAGE_VALUE:format(Core.Money(info.value)) or L.SALVAGE_PRICE_UNKNOWN
    local beside = {}
    if info.vendor then beside[#beside + 1] = L.SALVAGE_VENDOR:format(Core.Money(info.vendor)) end
    if info.auction then beside[#beside + 1] = L.SALVAGE_AUCTION:format(Core.Money(info.auction)) end
    if #beside > 0 then value = value .. " (" .. table.concat(beside, " · ") .. ")" end
    return L.SALVAGE_ASK:format(head, value)
end

-- Die nächste Frage zeigen (eine zur Zeit; im Kampf nach dem Kampf). → true, wenn sie jetzt offen ist
function Ask.Next()
    if Ask.open then return false end
    if not Ask.Active() then
        wipe(Ask.queue)
        return false
    end
    if Core.InCombat() or Ask.fighting then return false end   -- PLAYER_REGEN_ENABLED fragt weiter
    while #Ask.queue > 0 do
        local entry = table.remove(Ask.queue, 1)
        if not Sal.IsIgnored(entry.itemID) and Sal.SlotHolds(entry) then
            Ask.open = entry
            local dialog = StaticPopup_Show(Sal.POPUP, Ask.Text(entry), nil, entry)
            if dialog then return true end
            -- Blizzard zeigt gerade keinen Dialog (tot, alle Plätze belegt): wieder vorn einreihen, später versuchen
            Ask.open = nil
            table.insert(Ask.queue, 1, entry)
            if C_Timer and C_Timer.After then C_Timer.After(5, Ask.Next) end
            return false
        end
    end
    return false
end

-- Antwort merken: "clicked" (entzaubert), "gone" (lag nicht mehr dort), "no", "never" (ignorieren)
function Ask.Answer(entry, answer)
    if not entry or entry.answered then return end
    entry.answered = answer
    if answer == "never" then
        Sal.Ignore(entry.itemID)
        ns.Print(L.SALVAGE_ASK_NEVER_DONE:format(entry.link or entry.name or "?"))
    end
end

-- Blizzards Knopf 1 des Dialogs (Forever: dialog:GetButton1(); ältere Clients: dialog.button1)
local function Button1(dialog)
    if type(dialog) ~= "table" then return nil end
    if type(dialog.GetButton1) == "function" then return dialog:GetButton1() end
    return dialog.button1
end
Ask.Button1 = Button1

function Ask.OnShow(dialog, entry)
    if not entry then return end
    local ok, why = Sal.Arm(Button1(dialog), entry, { sticky = true, onDone = function(result)
        Ask.Answer(entry, result == "gone" and "gone" or "clicked")
        StaticPopup_Hide(Sal.POPUP, entry)
    end })
    entry.armed = ok
    entry.armFail = not ok and why or nil
end

-- „Entzaubern“ ohne darübergelegten sicheren Knopf (fehlt, Kampf): nichts entzaubert, die Meldung sagt warum
function Ask.OnAccept(entry)
    if not entry then return end
    if Core.InCombat() or entry.armFail == "combat" then
        Core.CombatNotice(ns, L.SALVAGE_WHAT)
    else
        ns.Print(L.SALVAGE_ASK_FAILED)
    end
    Ask.Answer(entry, "no")
end

function Ask.OnHide(entry)
    if Ask.open == entry then Ask.open = nil end
    local armedNow = Sal.Armed()
    if armedNow and armedNow.entry == entry then Sal.Disarm(true) end
    if entry and not entry.answered then
        if entry.requeue then
            entry.requeue = nil
            table.insert(Ask.queue, 1, entry)
        else
            entry.answered = "no"
        end
    end
    if #Ask.queue > 0 and C_Timer and C_Timer.After then C_Timer.After(0.3, Ask.Next) end
end

StaticPopupDialogs[Sal.POPUP] = {
    text = "%s",
    button1 = L.SALVAGE_ASK_YES,
    button2 = NO or CANCEL,   -- Blizzards Wort (Einheit T18-22)
    button3 = L.SALVAGE_ASK_NEVER,
    timeout = 0,
    whileDead = false,
    hideOnEscape = true,
    preferredIndex = 3,
    OnShow = function(dialog, entry) Core.Try(ADDON, "Entzaubern fragen", Ask.OnShow, dialog, entry) end,
    OnAccept = function(_, entry) Ask.OnAccept(entry) end,
    OnCancel = function(_, entry) Ask.Answer(entry, "no") end,
    OnAlt = function(_, entry) Ask.Answer(entry, "never") end,
    OnHide = function(_, entry) Core.Try(ADDON, "Entzaubern fragen", Ask.OnHide, entry) end,
}

-- Kampfbeginn bei offener Frage: schließen und nach dem Kampf wieder fragen (der sichere Knopf ist schon gelöst).
-- Ask.fighting, weil die Kampfsperre beim Ereignis selbst noch nicht gilt (Core.InCombat wäre noch false).
ns.On("PLAYER_REGEN_DISABLED", function()
    Ask.fighting = true
    local entry = Ask.open
    if not entry then return end
    entry.requeue = true
    StaticPopup_Hide(Sal.POPUP, entry)
end)
ns.On("PLAYER_REGEN_ENABLED", function()
    Ask.fighting = nil
    if #Ask.queue > 0 then Ask.Next() end
end)

Ask.ScanSoon = Core.Throttle(function() Ask.Scan() end, 0.5, ADDON)
ns.On("BAG_UPDATE_DELAYED", function() Ask.ScanSoon() end)
ns.OnReady(function() Ask.Scan() end)   -- erstes Lesen: alles Vorhandene gilt als gesehen
ns.On("PLAYER_INTERACTION_MANAGER_FRAME_SHOW", function(_, kind)
    local name = QuietType(kind)
    if name then quiet[name] = true end
end)
ns.On("PLAYER_INTERACTION_MANAGER_FRAME_HIDE", function(_, kind)
    local name = QuietType(kind)
    if not name then return end
    quiet[name] = nil
    Ask.Settle()   -- ein Kauf oder Postanhang kommt manchmal erst nach dem Schließen in die Tasche
    Ask.Scan()     -- das jetzt Vorhandene als gesehen merken
end)
-- Ladebildschirm: ein verpasstes FRAME_HIDE hielte sonst für immer still
ns.On("PLAYER_ENTERING_WORLD", function()
    wipe(quiet)
    Ask.Settle()
end)
-- Ausrüstung gewechselt: das abgelegte Teil rutscht in die Tasche – keine Frage dafür
ns.On("PLAYER_EQUIPMENT_CHANGED", function() Ask.Settle() end)
ns.OnSettingChanged(function(key)
    if (key == "salvageAsk" or key == nil) and not ns.Enabled("salvageAsk") then
        wipe(Ask.queue)
        if Ask.open then StaticPopup_Hide(Sal.POPUP, Ask.open) end
    end
end)

-- Status (/ezcraft status): ob der Entzauber-Wert gezeigt wird, wer ihn sonst zeigt, wie viel ignoriert ist.
ns.AddStatusLine(function()
    if not Sal.Available() then return L.WAIT_SALVAGE end
    local other = Sal.Other()
    if other then return L.STATUS_SALVAGE_OTHER:format(other) end
    return L.STATUS_SALVAGE:format(ns.Enabled("tooltipSalvage") and L.ON or L.OFF, Sal.IgnoredCount())
end)
