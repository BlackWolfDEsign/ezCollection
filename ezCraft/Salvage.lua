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
    Sal.Info(item, bound) → Angaben oder nil, Grund (ezCores Gründe: "type", "quality", "level", "loading", "missing",
      "nodisenchant" – laut Client nicht entzauberbar, Sal.NoDisenchantLines …)
      item = itemID oder Link (ein Link zählt mit dem Itemlevel seiner Variante)
      bound = true: dieses Stück ist gebunden (Taschenplatz: Sal.Bound; Tooltip: Sal.TooltipBound) – es lässt sich nicht
        versteigern, darum bleibt auction leer und bound = true steht in den Angaben. Verglichen wird dann nur mit dem
        Händler (wie ezBag bei „Platz schaffen“). Ohne Angabe (Chat-Link, Auktionshaus) wie bisher.
      { itemID, kind, spell (Zerlege-Zauber), label („Entzaubern“), known (der Charakter kann es), unverified,
        materials = { { id, name, chance (0–1), min, max, expected, price, value } … häufigstes zuerst },
        value = erwarteter Wert in Kupfer oder nil (kein Material hat einen Preis), complete (jedes Material hat einen),
        vendor = Händlerpreis oder nil, auction = Auktionspreis je Stück oder nil (mit Link: der Preis dieser
        Abwandlung, wenn ezCore ihn kennt – Core.Prices.Get), bound = true (gebunden, ohne auction) oder nil }
]]
function Sal.Info(item, bound)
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
    -- mit dem Link gefragt: der Preis dieser Abwandlung („des Bären“), nicht der gemischte Satz der Art – wie der
    -- Händlerpreis und der Entzauber-Wert oben, die schon mit item rechnen
    if bound == true then
        info.bound = true
        return info
    end
    local price = Data.Price(type(item) == "string" and item or info.itemID)
    info.auction = price and price.each or nil
    return info
end

-- Ist das Stück an diesem Taschenplatz gebunden (Blizzards ContainerItemInfo.isBound)? Ein gesperrter oder fehlender
-- Wert heißt „nein“ – dann gilt der Vergleich wie bisher.
function Sal.Bound(bag, slot)
    local get = C_Container and C_Container.GetContainerItemInfo
    if type(get) ~= "function" or not (bag and slot) then return false end
    local info = Call(get, bag, slot)
    return Core.Bool(Core.Peek(info, "isBound"), false) == true
end

-- Zeigt der Item-Tooltip ein gebundenes Stück? ezCores Auskunft aus Blizzards eigenen Zeilen („Seelengebunden“ …,
-- Core.Prices.TooltipBound – dieselbe, die ezCores Zeile „Im Auktionshaus mehr wert“ fragt).
function Sal.TooltipBound(data)
    local P = Core.Prices
    return type(P) == "table" and type(P.TooltipBound) == "function" and Call(P.TooltipBound, data) == true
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
    -- nur Auskunft (wer zeigt den Preis?), kein Weichen von ezCraft (P3-ezCore-43): zählt nicht
    local other = ns.OtherInfo("auctionTooltip")
    return type(other) == "string" and other or nil
end

-- Der Entzauber-Wert im Vergleich mit dem Händler (F2-5b): wer die Materialien versteigert, bekommt nur den Erlös nach
-- dem Anteil des Hauses – wie ezBag bei „Platz schaffen“ (dieselbe Rechnung: ezCores Prices.Proceeds). Solange keine
-- eigene Verkaufsabrechnung die Gebühr gemessen hat, zählt der volle Wert (ezCore rät nie). Die Anzeige „≈ Wert“ und
-- der Vergleich mit der Auktion des Teils (brutto gegen brutto, der Anteil kürzt sich heraus) bleiben beim vollen Wert.
-- → Wert in Kupfer oder nil (kein Wert)
function Sal.VendorCompareValue(info)
    local value = type(info) == "table" and Num(info.value) or nil
    if not value then return nil end
    local P = Core.Prices
    if type(P) ~= "table" or type(P.Proceeds) ~= "function" then return value end
    local net = Num(Plain(Call(P.Proceeds, value, 1)))
    return net or value
end

local function Joined(parts)
    if #parts <= 1 then return parts[1] end
    return table.concat(parts, ", ", 1, #parts - 1) .. L.SALVAGE_AND .. parts[#parts]
end

-- Die Aussage, die im Item-Tooltip fehlt, wenn die Preise schon dastehen: bringt Entzaubern mehr oder weniger als
-- Händler bzw. Auktion? → Text, mehr (true) | weniger (false) – nil ohne Wert oder ohne Vergleich.
-- Fehlt einem Material der Preis, ist der Wert eine Untergrenze: „mehr“ gilt trotzdem, „weniger“ sagt es dazu.
-- brief = true: kurz für die eine Zeile ohne Umschalt („weniger als der Händler“, Sal.BriefLines).
-- Nimmt der Händler-Vergleich den Wert nach der gemessenen Auktionsgebühr (F2-5b), sagt die Aussage es dort dazu
-- („weniger als der Händler nach Auktionsgebühr“): darüber stehen der volle Wert „≈ …“ und Blizzards Verkaufspreis,
-- ohne den Zusatz sähe 100 gegen 97 mit „weniger“ wie ein Fehler aus (Leitlinie 11, Review craft-R1-1).
function Sal.Verdict(info, brief)
    if not (info and info.value) then return nil end
    local lessText, moreText = L.SALVAGE_LESS, L.SALVAGE_MORE
    if brief then lessText, moreText = L.SALVAGE_LESS_BRIEF, L.SALVAGE_MORE_BRIEF end
    local more, less = {}, {}
    if info.vendor then
        local net = Sal.VendorCompareValue(info)
        local list = net >= info.vendor and more or less
        local vsVendor = L.SALVAGE_VS_VENDOR
        if net < info.value then
            vsVendor = vsVendor .. " " .. (brief and L.SALVAGE_AFTER_FEE_BRIEF or L.SALVAGE_AFTER_FEE)
        end
        list[#list + 1] = vsVendor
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
      opts.bound = true: das gezeigte Stück ist gebunden (Sal.Info) – kein Vergleich mit der Auktion; die Vergleichszeile
        im Reiter sagt statt des Auktionspreises „gebunden – nicht versteigerbar“.
]]
function Sal.Lines(item, opts)
    local out = {}
    local info = Sal.Info(item, type(opts) == "table" and opts.bound == true)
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
        if info.bound then compare[#compare + 1] = L.SALVAGE_BOUND end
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
    EINE Zeile „Entzaubern: 1× Kleiner gleißender Splitter · weniger als der Händler (ungeprüft)“ mit dem Wert. Kurz
    steht der Wert rechts (Doppelzeile); ist die Zeile länger als Core.TIP_LINE_CHARS, zeichnet ns.TipLines sie als EINE
    umbrochene Zeile mit dem Wert am Ende („… (ungeprüft) · ≈ 1 g 20 s“; Core.Tooltip.Pair, Spielbefund des Nutzers vom
    03.12.2026 „ausrüstungen ist zu breit, rohstoffe nicht“, Entscheidung „Alles, aber umbrochen“). Höchstens
    Sal.BRIEF_MATERIALS Materialien (die wahrscheinlichsten), dann „…“. Wahrscheinlichkeiten, Preise je
    Material, eigene Beobachtungen, die Erklärung der Marke und der ganze Satz zur Quelle stehen mit Umschalt da
    (Sal.Lines); das Kennzeichen „ungeprüft“ bleibt in der kurzen Form (Pflicht laut SalvageData.lua bis zum Abgleich).
    → Zeilen wie Sal.Lines, info. bound = true: gebundenes Stück (Sal.Info) – die Aussage vergleicht nur mit dem Händler.
]]
Sal.BRIEF_MATERIALS = 2
function Sal.BriefLines(item, bound)
    local out = {}
    local info = Sal.Info(item, bound == true)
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
    -- rechts (lange Zeile: am Ende) wie in der langen Form: Wert, bei fehlendem Materialpreis mit „unvollständig“; ohne
    -- Wert „kein Preis“ (Review: die Untergrenze sah sonst wie ein vollständiger Wert aus)
    local right, rightColor = L.SALVAGE_NO_PRICE, "hint"
    if info.value then
        right = L.SALVAGE_VALUE:format(Core.Money(info.value)) .. (info.complete and "" or " " .. L.SALVAGE_PARTIAL)
        rightColor = "highlight"
    end
    out[1] = { left = left, right = right, color = "highlight", rightColor = rightColor }
    return out, info
end

--[[
    Laut Client nicht entzauberbar (Prüfung vom 05.12.2026, P3-ezCraft-02): ezCore antwortet „nodisenchant“
    (ItemSparse.Flags_0, Bit 0x8000 – PvP-Rang- und Rufbelohnungen, Zauberstäbe der Verzauberer …). Wert, Liste im Reiter,
    Marke am Taschenplatz und Nachfrage fallen damit über Sal.Info weg – ohne eigene Prüfung im Modul (SSOT). Im Tooltip
    steht statt gar nichts eine Zeile mit Blizzards eigenem Text und der Quelle („laut Client“, Leitlinie 11); zeigt
    Blizzards Tooltip die Zeile schon selbst, keine zweite (Core.Tooltip.HasLine).
    Sal.NoDisenchantLines(item, tooltip) → Zeilen wie Sal.Lines (eine) oder leer
]]
function Sal.NoDisenchantLines(item, tooltip)
    local S = Lib()
    local out = {}
    if not S or Core.IsSecret(item) or item == nil or type(S.For) ~= "function" then return out end
    local _, reason = Call(S.For, item)
    if Plain(reason) ~= "nodisenchant" then return out end
    local text = type(S.NoDisenchantText) == "function" and Plain(Call(S.NoDisenchantText)) or nil
    if type(text) ~= "string" or text == "" then return out end
    local T = Core.Tooltip
    if tooltip and T and type(T.HasLine) == "function" and Call(T.HasLine, tooltip, text) == true then return out end
    local label = type(S.Label) == "function" and Plain(Call(S.Label, "disenchant")) or nil
    if type(label) ~= "string" or label == "" then label = L.SALVAGE_TITLE end
    out[1] = { left = Core.Gold(label .. ":") .. " " .. text .. " " .. Core.Grey("(" .. Core.L.SOURCE_CLIENT .. ")"),
        color = "highlight", rightColor = "highlight" }
    return out
end

-- Zeile „nicht entzauberbar“ in den Tooltip (mit dem einen Trenner). → Anzahl der Zeilen
local function DrawNoDisenchant(tooltip, item)
    local lines = Sal.NoDisenchantLines(item, tooltip)
    if #lines == 0 then return 0 end
    Core.Tooltip.Gap(tooltip)
    ns.TipLines(tooltip, lines)
    return #lines
end

Core.Tooltip.AddItemSection("ezCraft.salvage", ORDER, function(tooltip, itemID, data)
    if not ns.Enabled("tooltipSalvage") or Sal.Other() then return end
    -- der Link nennt die Variante (Itemlevel); ohne Link der Grundgegenstand
    local link = Core.Tooltip.ItemLink and Call(Core.Tooltip.ItemLink, tooltip, data) or nil
    local item = type(link) == "string" and link or itemID
    -- gebundenes Stück (Blizzards Zeile „Seelengebunden“ im selben Tooltip): kein Vergleich mit der Auktion – dieselbe
    -- Regel wie Marke und Nachfrage am Taschenplatz
    local bound = Sal.TooltipBound(data)
    local T = Core.Tooltip
    if type(T.Detail) == "function" then
        local brief = Sal.BriefLines(item, bound)
        if #brief == 0 then
            DrawNoDisenchant(tooltip, item)
            return
        end
        if not T.Detail(tooltip) then
            T.More(tooltip)
            T.Gap(tooltip)
            ns.TipLines(tooltip, brief)
            return
        end
    end
    if Sal.Draw(tooltip, item, { tooltip = true, bound = bound }) == 0 then DrawNoDisenchant(tooltip, item) end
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
        local info = Sal.Info(type(link) == "string" and link or itemID, Core.Bool(item.isBound, false) == true)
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
-- sie bekannt sind (gegen den Händler nach der gemessenen Gebühr, Sal.VendorCompareValue); ohne Wert nie (ein Material ohne Preis macht den Wert zur Untergrenze, das reicht). Ein gebundenes
-- Stück hat keinen Auktionspreis (Sal.Info mit bound): für es zählt nur der Händler.
function Sal.Worth(info)
    if not (type(info) == "table" and info.value and info.value > 0) then return false end
    if info.vendor and Sal.VendorCompareValue(info) <= info.vendor then return false end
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
    if not Sal.Worth(Sal.Info(type(link) == "string" and link or itemID, Sal.Bound(bag, slot))) then return nil end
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
-- Kampfes über das sichtbare Symbol einer Zeile gelegt wird, sobald die Maus darauf zeigt (Sal.Arm). Er trägt den
-- Zauber „Entzaubern“ mit genau diesem Gegenstand als Ziel (Sal.ActionFor; seit dem Spieltest vom 06.12.2026 statt des
-- Makros „/cast Entzaubern“ + „/use Tasche Platz“):
--   ein Klick = ein Gegenstand, nie automatisch; vor dem Klick prüft PreClick, dass derselbe Gegenstand noch
--   ungesperrt auf dem Platz liegt (sonst leert er die Aktion und sagt es); nach dem Klick ist der Knopf entschärft.
--   Beim Kampfbeginn (PLAYER_REGEN_DISABLED – da ist es noch erlaubt) wird er gelöst und versteckt; im Kampf ist das
--   Symbol der Zeile ausgegraut und sagt im Tooltip, warum.
--
-- Spieltest vom 06.12.2026 („autom. entzaubern nach aufheben hat nicht geklappt“, Chatzeile „Der Knopf war nicht
-- bereit“; „Berufe > Verzauberkunst > Entzaubern die Button in der Liste anscheinend ohne Funktion“). Belegt im Code:
--   - Die Chatzeile kommt nur aus Ask.OnAccept, also aus Blizzards Knopf 1 der Nachfrage: der Klick traf nicht den
--     sicheren Knopf. Ein Klick auf das sichtbare Symbol einer Zeile tat ebenso nur Sal.Arm – ohne jede Meldung.
--   - Sal.Arm meldete Erfolg, ohne die Antworten von ezCores SetAction, Cover und Show anzusehen; Ask.OnShow merkte
--     darum nie einen Grund (entry.armFail), und die Nachfrage schloss nach dem ersten Fehlklick – der Gegenstand war
--     aus der Reihe.
--   - Nach jedem Klick ist der Knopf absichtlich entschärft (ein Klick, ein Gegenstand); der nächste Klick auf dieselbe
--     Stelle traf das Symbol darunter – wieder ohne Meldung.
--   - Das Makro hängt am Zaubernamen in der Spielsprache, und schlägt „/cast“ fehl, legt „/use“ den Gegenstand an.
-- Jetzt: Blizzards Zauber-Aktion mit vorgegebenem Ziel (kein Makro), Sal.Arm prüft jede Antwort von ezCore und nennt
-- den Grund, ein Klick daneben legt den Knopf darüber und sagt es (die Nachfrage bleibt dafür einmal offen), und der
-- Prüfschritt „/ez debug pruefe entzaubern“ zeigt Attribute, Ziel, Lage und „bereit“ bzw. den Grund (Sal.ButtonState),
-- dazu die letzten Klicks (Sal.Log).
--
-- Spieltest vom 15.12.2026 („entzaubern über den autom. dialog geht immernoch nicht“; Chat nach dem ersten Klick „Der
-- Knopf lag nicht über „Entzaubern“ (der Klick ging an ihm vorbei) … Jetzt liegt er dort: bitte noch einmal klicken.“,
-- nach dem zweiten „Der Knopf war nicht bereit (der Klick ging an ihm vorbei)“). Belegt im Code:
--   - Beide Zeilen kommen aus Ask.OnAccept, also aus Blizzards Knopf 1. Der Grund „der Klick ging an ihm vorbei“ heißt:
--     Sal.ButtonState fand nichts – belegt, sichtbar, deckungsgleich, dieselbe Schicht, Rahmenstufe 10 über Knopf 1
--     (ezCores Cover übernahm die Schicht des Ziels). Trotzdem gab das Spiel den Klick an Blizzards Knopf. Es ordnet also
--     nicht nur nach Schicht und Rahmenstufe, wie Lua sie liest – vermutlich (nicht im Quelltext belegt), weil Blizzards
--     Rückfrage-Fenster „toplevel“ ist und beim Zeigen angehoben wird
--     (GameDialog.xml StaticPopupBaseTemplate toplevel="true"; StaticPopup.lua StaticPopup_OnShow: dialog:Raise(); dazu
--     Blizzards Hinweis in Blizzard_SharedTalentFrame.lua „clickable frames will be raised when clicked and adjust frame
--     levels automatically“). Dasselbe gilt für das Berufefenster (ProfessionsFrameBase toplevel="true"), unter dem die
--     Zeilen des Seitenteils liegen (Spieltest vom 06.12.2026: „die Button in der Liste anscheinend ohne Funktion“).
--   - Der zweite Klick ging aus demselben Grund daneben: die Wiederholung legte den Knopf genau so wie beim ersten Mal
--     (dieselbe Schicht, dieselbe Stufe) und meldete „Jetzt liegt er dort“, weil Sal.Arm gelang – geprüft war damit nur
--     Lua, nicht das Spiel. „nicht bereit“ war nur der feste Anfang der zweiten Meldung, der Grund blieb „vorbei“.
-- Jetzt: Der Knopf liegt eine Schicht über seinem Ziel (Cover mit strata = "above", Sal.COVER_STRATA) – eine höhere
-- Schicht liegt im Spiel immer darüber, also trifft schon der erste Klick; nach einem Klick daneben ganz oben
-- (Sal.TOP_STRATA). Sal.ButtonState fragt zusätzlich das Spiel selbst (ezCores SecureButtons.MouseFocus: der oberste
-- Rahmen unter der Maus) und nennt, wer den Klick bekäme; die Meldungen sagen, was wirklich geschah.
-- Nachbesserung (Review): So liegt der Knopf auch über einem Fenster, das sich später zwischen ihn und sein Ziel schiebt.
-- Ein Klick tut darum nichts, wenn das Spiel direkt unter dem Knopf ein fremdes Fenster nennt (Sal.Beneath); nennt es
-- nichts darunter, entzaubert er (Entscheidung des Nutzers vom 16.12.2026: „Nur bei fremdem Fenster (Empfohlen)“ – entzaubert wird nur der Gegenstand,
-- nach dem die Rückfrage fragt). Dafür gibt der Knopf die Mausbewegung weiter (SetPropagateMouseMotion beim Anlegen) – nach dem, was über
-- Blizzards GetMouseFoci bekannt ist, nennt das Spiel nur dann den Rahmen darunter (Annahme, Kopf von ezCores
-- SecureButton; der Prüfschritt „entzaubern“ zeigt die ganze Liste).
---------------------------------------------------------------------------

Sal.BUTTON_NAME = "ezCraftDisenchantButton"
local secure      -- Griff von Core.SecureButton
local armed       -- { entry, anchor } solange der Knopf über einer Zeile liegt
Sal.TARGET_KEYS = { "target-bag", "target-slot" }   -- Blizzards Ziel-Attribute (SecureTemplates.lua, OnActionButtonClick)
Sal.COVER_STRATA = "above"    -- Schicht des Knopfs: eine über der seines Ziels (ezCores Cover, Spieltest 15.12.2026)
Sal.TOP_STRATA = "TOOLTIP"    -- nach einem Klick daneben: ganz oben
-- Leuchten beim Zeigen, wie an Blizzards Knopf darunter: über der Nachfrage Blizzards Leuchten der Dialogknöpfe
-- (GameDialog.xml, StaticPopupButtonTemplate HighlightTexture mit TexCoords), über einem Symbol das quadratische
Sal.LOOKS = {
    row = { texture = "Interface\\Buttons\\ButtonHilight-Square", coords = { 0, 1, 0, 1 } },
    dialog = { texture = "Interface\\Buttons\\UI-DialogBox-Button-Highlight", coords = { 0, 1, 0, 0.71875 } },
}

-- Makro für einen Eintrag aus Sal.Candidates: „/cast Entzaubern\n/use 0 5“ (Zaubername in der Spielsprache, ezCore).
-- Seit dem 14.12.2026 nur noch Rückfall, wenn ezCore die Zauber-ID nicht nennt (Sal.ActionFor), und Zeile im Prüfschritt.
function Sal.MacroText(entry)
    local spell = entry and entry.info and entry.info.label or L.SALVAGE_TITLE
    return ("/cast %s\n/use %d %d"):format(spell, entry.bag, entry.slot)
end

--[[
    Sal.ActionFor(entry) → aktion (für knopf:SetAction), ziel ({ ["target-bag"], ["target-slot"] }) | nil
    Blizzards Zauber-Aktion des SecureActionButtonTemplate: type "spell" wirkt den Zauber über seine ID
    (SECURE_ACTIONS.spell, CastSpellByID); wartet er danach auf einen Gegenstand (SpellCanTargetItem), nimmt Blizzard den
    Platz aus "target-bag" und "target-slot" (OnActionButtonClick: C_Container.UseContainerItem) – Gethe/wow-ui-source,
    Zweig forever, Build 1.60.1.71309, Blizzard_FrameXML/SecureTemplates.lua. Kein Zaubername in der Spielsprache, kein
    Makro; schlägt der Zauber fehl (globale Abklingzeit), geschieht mit dem Gegenstand nichts – das Makro legte ihn mit
    „/use“ an. Ohne Zauber-ID (ezCore kennt die Art nicht) das Makro wie bis zum 14.12.2026.
]]
function Sal.ActionFor(entry)
    local spell = type(entry) == "table" and type(entry.info) == "table" and Num(entry.info.spell) or nil
    if spell then
        return { type = "spell", spell = spell }, { ["target-bag"] = entry.bag, ["target-slot"] = entry.slot }
    end
    return { type = "macro", macrotext = Sal.MacroText(entry) }, nil
end

-- Aktion und Ziel auf den Griff legen (ohne Ziel: die Ziel-Attribute leeren). → true | false, Grund (ezCore)
local function ApplyAction(handle, entry)
    local action, target = Sal.ActionFor(entry)
    local ok, why = handle:SetAction(action)
    for _, key in ipairs(Sal.TARGET_KEYS) do
        if ok then ok, why = handle:Set(key, target and target[key] or nil) end
    end
    return ok, why
end

-- Gegenstück zu ApplyAction: Aktion und Ziel-Attribute leeren. Die Aktion allein (handle:SetAction(nil), wie ezCores
-- ClearAction) genügt nicht: Blizzards OnActionButtonClick liest "target-bag"/"target-slot" auch ohne Aktion, sobald
-- ein Zauber auf einen Gegenstand wartet (SpellCanTargetItem → C_Container.UseContainerItem; SecureTemplates.lua,
-- Build 1.60.1.71309, unverändert bis 71427) – ein Wetzstein, Öl oder eine Verzauberung träfe sonst diesen Platz,
-- obwohl der Chat „nichts getan“ sagt. Außerhalb des Kampfes wirkt beides sofort.
local function ClearTarget(handle)
    for _, key in ipairs(Sal.TARGET_KEYS) do handle:Set(key, nil) end
end
local function ClearClick(handle)
    handle:SetAction(nil)
    ClearTarget(handle)
end

---------------------------------------------------------------------------
-- Protokoll der letzten Versuche (Prüfschritt „entzaubern“): Arm, Klick, Klick daneben – je mit Zustand
---------------------------------------------------------------------------

Sal.LOG_MAX = 6
local log = {}
function Sal.Note(what, detail)
    table.insert(log, 1, { at = Core.Uptime(), what = what, detail = detail })
    while #log > Sal.LOG_MAX do table.remove(log) end
end
function Sal.Log() return log end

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

-- Seit dem 15.12.2026 liegt der Knopf eine Schicht über seinem Ziel, nach einem Klick daneben ganz oben – also auch
-- über einem Fenster, das sich später zwischen ihn und das Ziel schiebt (etwa Blizzards Shop über der Nachfrage).
-- Darum tut ein Klick nichts und sagt es, wenn das Spiel direkt unter dem Knopf ein fremdes Fenster nennt
-- (Sal.Beneath = "covered"). Nennt es nichts Bestimmtes ("unclear"), entzaubert er (Entscheidung des Nutzers vom 16.12.2026: „Nur bei fremdem Fenster (Empfohlen)“). Das Protokoll (Sal.Log) hält fest, was das Spiel beim Klick unter der Maus nannte.
local function PreClick()
    local entry = armed and armed.entry
    local ok, why = false, "gone"
    if entry then ok, why = Sal.SlotHolds(entry) end
    if ok and Sal.PlayerBusy() then ok, why = false, "casting" end
    local detail, unclear
    if ok then
        local result, what = Sal.Beneath(secure and secure:Frame(), armed.anchor)
        -- "invalid" (kein Knopf, kein Ziel) ist ein innerer Widerspruch, keine fehlende Angabe des Spiels: sperrt weiter
        -- (heute nicht erreichbar – Sal.Arm setzt armed erst mit anchor; Review vom 16.12.2026)
        if result == "covered" or (result == "unclear" and what == "invalid") then ok, why, detail = false, result, what
        elseif result == "unclear" then unclear = what end
    end
    if armed then armed.refused = not ok and why or nil end
    local note = ok and ("secure" .. (unclear and (" (unclear: " .. tostring(unclear) .. ")") or ""))
        or why == "covered" and ("covered: " .. Sal.FrameName(detail)) or tostring(why)
    Sal.Note("click", note .. "; unter der Maus: " .. Sal.FociLine())
    if not ok and secure then
        ClearClick(secure)      -- dieser Klick tut nichts, weder Zauber noch Ziel (Blizzards OnClick läuft danach)
        if why == "covered" then
            ns.Print(L.SALVAGE_CLICK_COVERED:format(Sal.FrameName(detail)))
        else
            ns.Print(why == "casting" and L.SALVAGE_CLICK_CASTING or why == "busy" and L.SALVAGE_CLICK_BUSY
                or L.SALVAGE_CLICK_GONE)
        end
    end
end

-- Abgelehnte Klicks, nach denen der Knopf über der Nachfrage liegen bleibt und neu belegt wird
local RETRY = { casting = true, busy = true, covered = true }

local function PostClick()
    local was = armed
    -- Über der Nachfrage (sticky): hat der Klick nichts getan, weil gerade ein Zauber läuft, der Platz gesperrt ist,
    -- oder ein anderes Fenster darunter liegt, bleibt der Knopf liegen und
    -- wird neu belegt – der nächste Klick versucht es wieder.
    if was and was.sticky and RETRY[was.refused or ""] and not Core.InCombat() then
        was.refused = nil
        if secure then ApplyAction(secure, was.entry) end
        return
    end
    Sal.Disarm(true)            -- ein Klick, ein Gegenstand: für den nächsten neu auf das Symbol zeigen
    if was and type(was.onDone) == "function" then Core.Try(ADDON, "Entzaubern onDone", was.onDone, was.refused or "clicked") end
    if ns.Panel and ns.Panel.RefreshSoon then ns.Panel.RefreshSoon() end
end

-- Leuchten des sicheren Knopfs (Sal.LOOKS) – nur, wenn es sich ändert
local lookNow
local function ApplyLook(frame, kind)
    local look = Sal.LOOKS[kind] or Sal.LOOKS.row
    if lookNow == look then return end
    if frame.SetHighlightTexture then frame:SetHighlightTexture(look.texture, "ADD") end
    local texture = frame.GetHighlightTexture and frame:GetHighlightTexture()
    if type(texture) == "table" and texture.SetTexCoord then texture:SetTexCoord(unpack(look.coords)) end
    lookNow = look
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
            -- Mausklicks ausdrücklich an (ein Knopf nimmt sie ab Werk an; der Prüfschritt zeigt IsMouseEnabled)
            if frame.EnableMouse then frame:EnableMouse(true) end
            lookNow = nil
            ApplyLook(frame, "row")
            -- Mausbewegung an den Rahmen darunter weitergeben (Blizzards SetPropagateMouseMotion, geschützt – onCreate
            -- läuft außerhalb des Kampfes): nur dann nennt das Spiel in GetMouseFoci, was direkt unter dem Knopf liegt
            -- (Sal.Beneath; Annahme, Kopf von ezCores SecureButton). Klicks gibt er nicht weiter (kein
            -- SetPropagateMouseClicks): den Klick bekommt weiter nur er.
            if frame.SetPropagateMouseMotion then
                local ok, err = pcall(frame.SetPropagateMouseMotion, frame, true)
                Sal.motionError = not ok and tostring(err) or nil
            end
        end,
    })
    secure = handle
    return secure
end

-- Legt den sicheren Knopf über anchor (das Symbol der Zeile) und belegt ihn mit dem Zauber für entry (Sal.ActionFor).
-- Er liegt eine Schicht über anchor (Sal.COVER_STRATA, Spieltest vom 15.12.2026: in derselben Schicht bekam Blizzards
-- angehobenes Fenster den Klick trotz höherer Rahmenstufe).
-- opts (frei): sticky = true – beim Verlassen mit der Maus bleibt er liegen (Knopf „Entzaubern“ der Nachfrage);
-- top = true – ganz oben (Sal.TOP_STRATA; nach einem Klick daneben); look = "dialog" | "row" (Leuchten, Sal.LOOKS);
-- onDone(ergebnis) nach dem Klick: "clicked" (entzaubert), "gone" (nicht mehr da), bei sticky sonst nichts.
-- → true | false, Grund ("combat", "unknown" – der Charakter kann nicht entzaubern, "missing" – kein sicherer Knopf,
--   "asking" – er liegt über der Nachfrage, "secure" – ezCore hat Aktion, Lage oder Sichtbarkeit nicht übernommen; der
--   Grund von ezCore steht dann als dritte Rückgabe da und in Sal.Log)
function Sal.Arm(anchor, entry, opts)
    if not (anchor and entry and entry.bag and entry.slot) then return false, "invalid" end
    if Core.InCombat() then return false, "combat" end
    if not Sal.CanDisenchant() then return false, "unknown" end
    -- liegt er über der Nachfrage, bleibt er dort, bis sie beantwortet ist (eine Zeile des Seitenteils wartet)
    if armed and armed.sticky and not (opts and opts.sticky) then return false, "asking" end
    local handle = SecureHandle()
    if not handle then
        Sal.Note("arm", "missing")
        return false, "missing"
    end
    local strata = (opts and opts.top) and Sal.TOP_STRATA or Sal.COVER_STRATA
    armed = { entry = entry, anchor = anchor, sticky = opts and opts.sticky == true or nil, onDone = opts and opts.onDone,
        strata = strata }
    -- Jede Antwort von ezCore zählt (bis zum 14.12.2026 meldete Sal.Arm Erfolg, ohne sie anzusehen)
    local ok, why = ApplyAction(handle, entry)
    -- Deckungsgleich darüber, aber ohne Anker an anchor: Der Client verweigert dem sicheren Knopf den Anker an Knopf 1
    -- der Nachfrage (Blizzards Dialog hängt seine Knöpfe unter den Text – „Cannot anchor protected frames to regions“,
    -- Spieltest vom 03.12.2026). ezCores Cover legt ihn mit Bildschirmkoordinaten darüber und lässt ihn folgen – eine
    -- Schicht über anchor (Spieltest vom 15.12.2026).
    if ok then ok, why = handle:Cover(anchor, { strata = strata }) end
    if ok then
        local look = opts and opts.look or "row"
        ok, why = handle:Do(function(frame) ApplyLook(frame, look) end, "look")
    end
    if ok then ok, why = handle:Show() end
    if not ok then
        Sal.Note("arm", "secure: " .. tostring(why))
        Sal.Disarm(true)
        return false, "secure", why
    end
    Sal.Note("arm", ((opts and opts.sticky) and "sticky" or "row") .. (opts and opts.top and ", ganz oben" or ""))
    return true
end

-- Entschärfen: Aktion und Ziel leeren, verstecken, vom Symbol lösen (Release beendet auch das Folgen von Cover).
-- Außerhalb des Kampfes sofort; im Kampf ist er schon gelöst.
-- Über der Nachfrage (sticky) nur mit force – das Seitenteil ruft Disarm bei jedem Auffrischen.
function Sal.Disarm(force)
    if armed and armed.sticky and not force then return end
    local was = armed
    armed = nil
    if not secure or Core.InCombat() then return end
    if not was and not secure:Shown() then return end   -- nichts zu lösen (Panel.Refresh ruft das oft)
    ClearTarget(secure)
    secure:Release()
    secure:Do(function(frame) frame:ClearAllPoints() end, "detach")
end

function Sal.Armed() return armed end
function Sal.SecureButton() return secure end

---------------------------------------------------------------------------
-- Zustand des sicheren Knopfs (Prüfschritt „entzaubern“, Meldungen bei einem Klick daneben)
---------------------------------------------------------------------------

Sal.PLACE_TOLERANCE = 1   -- Bildschirmpunkte, um die Knopf und Ziel voneinander abweichen dürfen

local function Get(frame, method, ...)
    local fn = type(frame) == "table" and frame[method]
    if type(fn) ~= "function" then return nil end
    local ok, a = pcall(fn, frame, ...)
    if not ok then return nil end
    return Plain(a)
end

-- Deckt der Knopf das Ziel auf dem Bildschirm? → true | false | nil (Lage unbekannt oder gesperrt)
local function SamePlace(frame, target)
    local SB = Core.SecureButtons
    local rect = SB and SB.ScreenRect
    if type(rect) ~= "function" then return nil end
    local l1, b1, w1, h1 = rect(frame)
    local l2, b2, w2, h2 = rect(target)
    if not (l1 and l2) then return nil end
    local tol = Sal.PLACE_TOLERANCE
    return math.abs(l1 - l2) <= tol and math.abs(b1 - b2) <= tol and math.abs(w1 - w2) <= tol and math.abs(h1 - h2) <= tol
end

-- Rang einer Schicht (ezCore: 1 = BACKGROUND … 8 = TOOLTIP) oder nil
local function StrataRank(strata)
    local SB = Core.SecureButtons
    return SB and type(SB.StrataRank) == "function" and SB.StrataRank(strata) or nil
end

-- Name eines Rahmens für Meldungen und Protokoll (GetName, sonst Blizzards GetDebugName) oder "?"
local function FrameName(frame)
    if type(frame) ~= "table" then return "?" end
    local name = Get(frame, "GetName")
    if type(name) ~= "string" or name == "" then name = Get(frame, "GetDebugName") end
    if type(name) ~= "string" or name == "" then return "?" end
    return name
end
Sal.FrameName = FrameName

-- Ist ancestor der Rahmen selbst oder einer seiner Eltern?
local function Within(frame, ancestor)
    local f = frame
    for _ = 1, 50 do
        if type(f) ~= "table" then return false end
        if f == ancestor then return true end
        f = Get(f, "GetParent")
    end
    return false
end

--[[
    Sal.Beneath(frame, target) → "free" | "covered", rahmen | "unclear", grund
    Was liegt laut Spiel direkt unter dem sicheren Knopf (frame)? ezCores SecureButtons.Beneath über Blizzards
    GetMouseFoci. Einen Rahmen darunter nennt das Spiel nach allem, was bekannt ist, nur, weil der Knopf die Mausbewegung
    weitergibt (SetPropagateMouseMotion beim Anlegen) – eine Annahme (Kopf von ezCores SecureButton). Darum heißt nur
    ein genannter Rahmen „frei“ oder „verdeckt“, alles andere „unklar“ (Review vom 15.12.2026: vorher galt ein fehlender
    Eintrag als frei).
      "free"     direkt darunter liegt das Ziel, ein Rahmen darin oder einer, zu dem es gehört (Blizzards Dialog)
      "covered"  ein fremder Rahmen (zweite Rückgabe) – ein Fenster zwischen Knopf und Ziel
      "unclear"  das Spiel sagt es nicht – "nothing" (darunter nennt es nichts), "notover" (der Knopf steht nicht in der
                 Liste), "nofoci" (keine Liste: GetMouseFoci fehlt oder ist gesperrt), "invalid" (kein Knopf, kein Ziel)
    PreClick sperrt nur bei "covered"; bei "unclear" entzaubert er (Entscheidung des Nutzers vom 16.12.2026: „Nur bei fremdem Fenster (Empfohlen)“).
]]
function Sal.Beneath(frame, target)
    if not (frame and target) then return "unclear", "invalid" end
    local SB = Core.SecureButtons
    if not (SB and type(SB.MouseFoci) == "function" and type(SB.Beneath) == "function") or not SB.MouseFoci() then
        return "unclear", "nofoci"
    end
    local below = SB.Beneath(frame)
    if below == nil then return "unclear", "notover" end
    if below == false then return "unclear", "nothing" end
    if Within(below, target) or Within(target, below) then return "free" end
    return "covered", below
end

-- Die Rahmen unter der Maus laut Spiel als Zeile für Protokoll und Prüfschritt: „A > B“, der oberste zuerst
function Sal.FociLine()
    local SB = Core.SecureButtons
    local list = SB and type(SB.MouseFoci) == "function" and SB.MouseFoci() or nil
    if not list then return "keine Liste (GetMouseFoci fehlt oder gesperrt)" end
    if #list == 0 then return "nichts" end
    local names = {}
    for i, frame in ipairs(list) do names[i] = FrameName(frame) end
    return table.concat(names, " > ")
end

-- Liegt der Knopf unter dem Ziel? Eine höhere Schicht liegt immer darüber; in derselben Schicht zählt die Rahmenstufe.
-- Ist eine Schicht unbekannt, gilt nur dieselbe als sicher (wie bis zum 15.12.2026).
local function Below(s, rank, targetRank)
    if rank and targetRank then
        if rank ~= targetRank then return rank < targetRank end
    elseif s.strata and s.targetStrata and s.strata ~= s.targetStrata then
        return true
    end
    return s.level ~= nil and s.targetLevel ~= nil and s.level <= s.targetLevel
end

--[[
    Sal.ButtonState() → { ready, why, whyDetail, entry, sticky, handle, frame, type, spell, macrotext, bag, slot, shown,
      visible, mouse, points, strata, level, covering, targetVisible, targetStrata, targetLevel, placed, mouseOver,
      focus, focusName, onTop, beneath, beneathName }
    why (nil, wenn ein Klick jetzt entzaubert), in der Reihenfolge der Wege dorthin: "combat", "unknown" (kann nicht
    entzaubern), "missing" (kein Griff von ezCore), "noframe" (ezCore hat den Rahmen noch nicht angelegt), "unarmed"
    (über keinem Symbol – gewöhnlich, solange die Maus nicht auf einem zeigt), "noaction" (keine Aktion), "uncovered"
    (folgt keinem Ziel), "hidden" (Knopf oder Ziel unsichtbar), "nomouse" (nimmt keine Mausklicks an), "unplaced" (ohne
    Lage oder nicht deckungsgleich), "below" (niedrigere Schicht, oder dieselbe und nicht höher als das Ziel), dann die
    Antwort des Spiels, solange die Maus über dem Ziel steht (seit dem Spieltest vom 15.12.2026; ezCores
    SecureButtons.MouseFocus): "beneath" (obenauf liegt das Ziel selbst – Blizzards Knopf bekäme den Klick), "blocked"
    (ein anderer Rahmen, whyDetail = sein Name), "covered" (obenauf, aber direkt darunter liegt laut Spiel ein fremdes
    Fenster statt des Ziels – Sal.Beneath, whyDetail = sein Name), "unclear" (obenauf, aber das Spiel nennt nicht, was
    direkt darunter liegt – kein Grund, ein Klick entzaubert; beneathWhy = der Grund aus Sal.Beneath); danach wie Sal.SlotHolds
    ("gone", "busy") und "casting". beneath = Antwort von Sal.Beneath (nur obenauf), beneathName = der Rahmen darunter.
]]
function Sal.ButtonState()
    local s = { entry = armed and armed.entry or nil, sticky = armed and armed.sticky or nil, handle = secure ~= nil }
    local frame = secure and type(secure.Frame) == "function" and secure:Frame() or nil
    s.frame = frame ~= nil
    if frame then
        s.type, s.spell = Get(frame, "GetAttribute", "type"), Get(frame, "GetAttribute", "spell")
        s.macrotext = Get(frame, "GetAttribute", "macrotext")
        s.bag, s.slot = Get(frame, "GetAttribute", "target-bag"), Get(frame, "GetAttribute", "target-slot")
        s.shown, s.visible = Get(frame, "IsShown") == true, Get(frame, "IsVisible") == true
        s.mouse = Get(frame, "IsMouseEnabled")
        if type(s.mouse) ~= "boolean" then s.mouse = nil end
        s.propagate = Get(frame, "CanPropagateMouseMotion")
        if type(s.propagate) ~= "boolean" then s.propagate = nil end
        s.points = Num(Get(frame, "GetNumPoints")) or 0
        s.strata, s.level = Get(frame, "GetFrameStrata"), Num(Get(frame, "GetFrameLevel"))
    end
    local target = secure and type(secure.Covering) == "function" and secure:Covering() or nil
    s.covering = target ~= nil
    local owner
    if target then
        s.targetVisible = Get(target, "IsVisible") == true
        owner = type(target.GetFrameLevel) == "function" and target or Get(target, "GetParent")
        s.targetStrata, s.targetLevel = Get(owner, "GetFrameStrata"), Num(Get(owner, "GetFrameLevel"))
        if frame then s.placed = SamePlace(frame, target) end
        s.mouseOver = Get(target, "IsMouseOver")
        if type(s.mouseOver) ~= "boolean" then s.mouseOver = nil end
    end
    local SB = Core.SecureButtons
    local focus = SB and type(SB.MouseFocus) == "function" and SB.MouseFocus() or nil
    s.focus, s.focusName = focus, focus and FrameName(focus) or nil
    s.onTop = focus ~= nil and frame ~= nil and focus == frame
    local rank, targetRank = StrataRank(s.strata), StrataRank(s.targetStrata)
    local why, detail
    if Core.InCombat() then why = "combat"
    elseif not Sal.CanDisenchant() then why = "unknown"
    elseif not secure then why = "missing"
    elseif not frame then why = "noframe"
    elseif not armed then why = "unarmed"
    elseif s.type == nil then why = "noaction"
    elseif not target or target ~= armed.anchor then why = "uncovered"
    elseif not (s.shown and s.visible and s.targetVisible) then why = "hidden"
    elseif s.mouse == false then why = "nomouse"
    elseif s.points == 0 or s.placed == false then why = "unplaced"
    elseif Below(s, rank, targetRank) then why = "below"
    elseif s.mouseOver == true and focus and not s.onTop then
        -- das Spiel selbst: die Maus steht über dem Ziel, den Klick bekäme aber ein anderer Rahmen
        if focus == target or focus == owner then why = "beneath" else why, detail = "blocked", s.focusName end
    else
        -- obenauf: was liegt laut Spiel direkt darunter? Nur ein fremdes Fenster sperrt einen Klick (PreClick); bei unklarer
        -- Lage entzaubert er (Entscheidung vom 16.12.2026). Steht die Maus nicht auf dem Knopf, sagt das Spiel nichts;
        -- PreClick fragt beim Klick.
        if s.onTop then
            local result, what = Sal.Beneath(frame, target)
            s.beneath = result
            if result == "covered" then
                why, detail = "covered", FrameName(what)
                s.beneathName = detail
            elseif result == "unclear" then
                s.beneathWhy = what
            else
                s.beneathName = FrameName(SB.Beneath(frame))
            end
        end
        if not why then
            local holds, slotWhy = Sal.SlotHolds(armed.entry)
            if not holds then why = slotWhy elseif Sal.PlayerBusy() then why = "casting" end
        end
    end
    s.why, s.whyDetail, s.ready = why, detail, why == nil
    return s
end

-- Grund (Sal.Arm, Sal.ButtonState) als kurzer Satzteil für Meldungen, deutsch und englisch: L.SALVAGE_WHY_<grund>,
-- sonst „er lag nicht darüber“; "secure" nennt ezCores Grund, "blocked" und "covered" den fremden Rahmen (detail),
-- "unclear" ist seit dem 16.12.2026 kein Grund mehr (ein Klick entzaubert dann; der Grund aus Sal.Beneath steht nur im
-- Prüfschritt und im Protokoll).
function Sal.WhyText(why, detail)
    if why == "secure" then return L.SALVAGE_WHY_secure:format(tostring(detail or "?")) end
    if why == "blocked" then return L.SALVAGE_WHY_blocked:format(tostring(detail or "?")) end
    if why == "covered" then return L.SALVAGE_WHY_covered:format(tostring(detail or "?")) end
    return L["SALVAGE_WHY_" .. tostring(why)] or L.SALVAGE_WHY_unarmed
end

-- Zustand in einer Zeile (nur Prüfschritt und Protokoll; Diagnosen bleiben deutsch, Leitlinie 7)
local function YesNo(v)
    if v == nil then return "?" end
    return v and "ja" or "nein"
end
function Sal.StateLine(s, why)
    return ("Grund %s; Aktion %s %s; Ziel Tasche %s Platz %s; sichtbar %s; Maus %s; Punkte %d, deckt %s; Schicht %s/%s"
        .. " über %s/%s; Maus über Ziel %s, obenauf %s; unter der Maus %s"):format(tostring(why or s.why or "bereit"),
            tostring(s.type), tostring(s.spell or ""), tostring(s.bag), tostring(s.slot), YesNo(s.shown and s.visible),
            YesNo(s.mouse), s.points or 0, YesNo(s.placed), tostring(s.strata), tostring(s.level),
            tostring(s.targetStrata), tostring(s.targetLevel), YesNo(s.mouseOver),
            s.onTop and "der sichere Knopf" or tostring(s.focusName or "?"), Sal.FociLine())
end

--[[
    Spielprüfung „/ez debug pruefe entzaubern“ (nur mit Entwicklerschalter): Zustand des sicheren Knopfs jetzt – Griff,
    Rahmen, Attribute (Aktion, Zauber, Ziel-Platz bzw. Makro), Ziel, Lage, Schicht, bereit oder der Grund –, die offene
    Nachfrage und die letzten Versuche (Sal.Log: Arm, Klick auf den sicheren Knopf, Klick daneben samt Zustand).
    Am aussagekräftigsten bei offener Nachfrage (dort bleibt der Knopf liegen) bzw. direkt nach einem Klick daneben.
]]
function Sal.CheckRun(out)
    out("Kann entzaubern (Zauber gelernt)", Sal.CanDisenchant(), true)
    out("Im Kampf", Core.InCombat(), false)
    local s = Sal.ButtonState()
    out("Griff von ezCore (Core.SecureButton)", s.handle)
    out("Rahmen " .. Sal.BUTTON_NAME, s.frame)
    if secure and type(secure.Pending) == "function" then out("Wartet auf das Kampfende", secure:Pending(), false) end
    out("Belegt (über einem Symbol)", s.entry ~= nil)
    if s.entry then
        out("Gegenstand", ("%s (%s), Tasche %s Platz %s%s"):format(tostring(s.entry.name), tostring(s.entry.itemID),
            tostring(s.entry.bag), tostring(s.entry.slot), s.sticky and ", über der Nachfrage" or ""))
    end
    out("Attribut type", s.type)
    out("Attribut spell", s.spell)
    out("Attribut target-bag / target-slot", tostring(s.bag) .. " / " .. tostring(s.slot))
    if s.macrotext then out("Attribut macrotext (Rückfall)", (tostring(s.macrotext):gsub("\n", " | "))) end
    out("Folgt einem Ziel (Cover)", s.covering)
    out("Sichtbar (Knopf / Ziel)", YesNo(s.shown and s.visible) .. " / " .. YesNo(s.targetVisible))
    out("Punkte / deckt das Ziel", tostring(s.points) .. " / " .. YesNo(s.placed))
    out("Nimmt Mausklicks an (IsMouseEnabled)", YesNo(s.mouse))
    out("Schicht Knopf (gewünscht " .. tostring(armed and armed.strata or Sal.COVER_STRATA) .. ")",
        tostring(s.strata) .. " " .. tostring(s.level))
    out("Schicht Ziel", tostring(s.targetStrata) .. " " .. tostring(s.targetLevel))
    -- die Antwort des Spiels: wer den Klick bekäme (nur aussagekräftig, solange die Maus auf dem Ziel steht)
    out("Maus über dem Ziel", YesNo(s.mouseOver))
    out("Obenauf unter der Maus (laut Spiel)", s.onTop and ("der sichere Knopf " .. Sal.BUTTON_NAME)
        or tostring(s.focusName or "nichts bekannt"))
    -- was das Spiel direkt unter dem Knopf nennt: ein fremdes Fenster sperrt einen Klick (Sal.Beneath, PreClick)
    out("Gibt die Mausbewegung weiter (CanPropagateMouseMotion)", YesNo(s.propagate)
        .. (Sal.motionError and (" – Fehler: " .. Sal.motionError) or ""))
    out("Rahmen unter der Maus laut Spiel (GetMouseFoci, der oberste zuerst)", Sal.FociLine())
    out("Direkt unter dem Knopf laut Spiel", not s.onTop and "– (die Maus steht nicht auf dem Knopf)"
        or s.beneath == "unclear" and ("unklar (" .. tostring(s.beneathWhy) .. ") – ein Klick entzaubert trotzdem, nur ein fremdes Fenster sperrt")
        or tostring(s.beneathName or "?") .. (s.beneath == "covered" and " – fremdes Fenster, ein Klick täte nichts"
            or " – das Ziel"))
    out("Bereit", s.ready, true)
    if not s.ready then out("Grund", tostring(s.why) .. " – " .. Sal.WhyText(s.why, s.whyDetail)) end
    local open = Sal.Ask and Sal.Ask.open   -- die Nachfrage steht weiter unten (Sal.Ask)
    out("Nachfrage offen", open ~= nil)
    if open then
        out("Nachfrage: belegt / Grund", tostring(open.armed) .. " / " .. tostring(open.armFail) .. " "
            .. tostring(open.armDetail or ""))
    end
    out("Letzte Versuche", #log)
    local now = Core.Uptime()
    for i, e in ipairs(log) do
        out(("  %d. vor %s: %s"):format(i, Core.Seconds(math.floor((now or 0) - (e.at or 0) + 0.5), 0, true),
            tostring(e.what)), e.detail)
    end
end

if Core.Debug and Core.Debug.AddCheck then
    Core.Debug.AddCheck("entzaubern", {
        owner = ADDON, combat = true,
        title = "ezCraft: sicherer Knopf „Entzaubern“ – Attribute, Ziel, Lage, bereit oder nicht und warum, letzte Klicks",
        run = function(out) Sal.CheckRun(out) end,
    })
end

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
        list[#list + 1] = { bag = bag, slot = slot, itemID = itemID, link = link,
            bound = Core.Bool(item.isBound, false) == true }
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
-- und Entzaubern lohnt sich. → true, wenn eingereiht. s.bound (Ask.Scan liest es mit; sonst der Platz, Sal.Bound):
-- ein gebundenes Stück vergleicht nur mit dem Händler.
function Ask.Offer(s)
    if not (s and s.itemID) then return false end
    if Excluded(s.itemID, s.link, s.bag, s.slot) or Ask.InSet(s.bag, s.slot) then return false end
    local bound = s.bound
    if bound == nil then bound = Sal.Bound(s.bag, s.slot) end
    local info = Sal.Info(s.link or s.itemID, bound == true)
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

-- Text der Frage: Symbol und Name, darunter „Entzaubern? ≈ 1s 20k (Händler 40k · Auktion 80k)“; gebunden statt der
-- Auktion „gebunden – nicht versteigerbar“
function Ask.Text(entry)
    local info = entry.info or EMPTY
    local name = entry.link or entry.name or ("item:" .. tostring(entry.itemID))
    local head = entry.icon and ("|T%s:20|t %s"):format(tostring(entry.icon), name) or name
    local value = info.value and L.SALVAGE_VALUE:format(Core.Money(info.value)) or L.SALVAGE_PRICE_UNKNOWN
    local beside = {}
    if info.vendor then beside[#beside + 1] = L.SALVAGE_VENDOR:format(Core.Money(info.vendor)) end
    if info.auction then beside[#beside + 1] = L.SALVAGE_AUCTION:format(Core.Money(info.auction)) end
    if info.bound then beside[#beside + 1] = L.SALVAGE_BOUND end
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

-- Den sicheren Knopf über Knopf 1 der Nachfrage legen und das Ergebnis am Eintrag merken (armFail, armDetail). Schon
-- beim Zeigen (Ask.OnShow): belegt und eine Schicht über Blizzards Dialog, mit Blizzards Leuchten der Dialogknöpfe –
-- der erste Klick auf „Entzaubern“ trifft ihn. top = true: ganz oben (nach einem Klick daneben).
local function AskArm(dialog, entry, top)
    local ok, why, detail = Sal.Arm(Button1(dialog), entry, { sticky = true, look = "dialog", top = top,
        onDone = function(result)
            Ask.Answer(entry, result == "gone" and "gone" or "clicked")
            StaticPopup_Hide(Sal.POPUP, entry)
        end })
    entry.armed = ok
    entry.armFail = not ok and why or nil
    entry.armDetail = not ok and detail or nil
    return ok, why, detail
end

function Ask.OnShow(dialog, entry)
    if not entry then return end
    AskArm(dialog, entry)
end

--[[
    „Entzaubern“ traf Blizzards Knopf 1, nicht den sicheren Knopf darüber (Spieltest vom 06.12.2026: er fehlte oder lag
    nicht darüber; im Kampf: Kampfsperre; Spieltest vom 15.12.2026: Lua fand ihn bereit, das Spiel gab den Klick trotzdem
    an Blizzards angehobenes Fenster). Nichts ist entzaubert. Beim ersten Mal legt ezCraft ihn neu darüber, ganz oben
    (Sal.TOP_STRATA), sagt den Grund (Sal.WhyText; ohne gefundenen Grund „missed“: Blizzards Knopf bekam den Klick) und
    lässt die Frage offen – → true, dann schließt Blizzard den Dialog nicht (StaticPopup_OnClick: „hide = not
    OnAccept(…)“). Beim zweiten Mal, oder wenn er sich nicht legen lässt: Meldung mit Grund, Frage zu. Das Protokoll
    (Sal.Log) nennt den Rahmen, den das Spiel obenauf sah.
]]
function Ask.OnAccept(entry, dialog)
    if not entry then return end
    if Core.InCombat() or entry.armFail == "combat" then
        Core.CombatNotice(ns, L.SALVAGE_WHAT)
        Ask.Answer(entry, "no")
        return
    end
    local state = Sal.ButtonState()
    local why, detail = entry.armFail or state.why or "missed", entry.armDetail or state.whyDetail
    Sal.Note("missed", "Nachfrage: " .. Sal.StateLine(state, why))
    if not entry.retried and dialog then
        entry.retried = true
        local ok, armWhy, armDetail = AskArm(dialog, entry, true)
        if ok then
            ns.Print(L.SALVAGE_ASK_AGAIN:format(Sal.WhyText(why, detail)))
            return true
        end
        why, detail = armWhy, armDetail
    end
    ns.Print(L.SALVAGE_ASK_FAILED:format(Sal.WhyText(why, detail)))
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
    OnAccept = function(dialog, entry) return Ask.OnAccept(entry, dialog) end,   -- true: Frage bleibt offen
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
