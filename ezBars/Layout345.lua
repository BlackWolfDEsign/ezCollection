local ADDON, ns = ...
local L = ns.L
local Core = ezCore

--[[
    Leisten-Layout, Schicht 4: Blizzards Aktionsleisten 3, 4 und 5 (19.12.2026; Auftrag des Nutzers vom 17.12.2026,
    Antworten vom 19.12.2026 – wörtlich: Einteilung „3 Reaktion · 4 Buffs · 5 Güter (Empfohlen)“, Überlauf „Auf Leisten
    6–8 weiter (Empfohlen)“, Vorhandenes „Wie bei 1–2: neu belegen (Empfohlen)“, Gebrauchsgüter „Essen und Trinken,
    Heiltrank und Verband, Ruhestein und Reittier, Klassen-Güter“). Ziel: Jede gelernte aktive Klassenfähigkeit mit Platz
    liegt nach dem Ablegen auf einer Leiste oder steht mit Namen und Grund unter „Ohne Platz“.

    Diese Datei erweitert ns.Layout (Layout.lua) – dieselbe Vorschau, dieselbe Rückfrage, ein gesicherter Stand für die
    Leisten 1–5 zusammen. Schalter „Auch Leisten 3–5 belegen“ (layoutBars345, ab Werk an); aus = wie vor dem 19.12.2026.

    Was wohin:
      Leiste 3 (Seite 5, Plätze 49–60), 4 (Seite 3, 25–36), 5 (Seite 4, 37–48) – die Seite je Leiste aus
          Core.ActionSlots.BLIZZARD_PAGES. Welche Art auf welche Leiste gehört und in welcher Reihenfolge, sagt allein
          Core.BarKinds (KindsOfBar, ForClass; Leitlinie 2: keine zweite Zuordnung hier). Je Art die Grund-IDs der
          eigenen Klasse, davon nur Gelerntes im höchsten Rang (Core.BarProfiles.BestKnownSpell). Was das Layout schon
          auf Leiste 1–2, eine Gestaltseite oder den Volksplatz legt, kommt nicht noch einmal (Vergleich über den Namen,
          wie in Layout.Build); unter den Leisten 3–5 selbst zählt die Kennung – verschiedene Zauber gleichen Namens
          (Magier: dreimal „Polymorph“) bekommen je einen Platz. Art none: nie.
      PREFER_SHARED: Angriff außerhalb der Rotation nimmt zuerst einen freien Platz der Leiste 2, dann seinen Platz
          hinter den Arten der Leiste 3.
      Leiste 5 beginnt mit den Gebrauchsgütern: Ein-Klick-Makros von ezMacro (ezCore.API("ezMacro").BarMacros – Liste
          und Zustand; EnsureBarMacro legt an). Angelegt wird erst in Layout.Run nach der Rückfrage, nie in der Vorschau
          und nie im Kampf. Ohne ezMacro sagt die Vorschau, dass die Güter ezMacro brauchen. Dahinter die aktiven Zauber
          der Berufe (Layout.Trades über Core.Professions.BarSpells, wie Blizzards Berufebuch; Entscheidung des Nutzers
          vom 19.12.2026: „Leiste 5, Rest 6–8“), dann die Arten der Leiste 5 (Reise, Sonstiges).
      Überlauf: Was auf seiner Leiste keinen Platz hat, geht auf Blizzards Leisten 6–8, soweit eingeblendet (ezBars
          schaltet keine Leiste ein) – zuerst, was auf Leiste 1–2 keinen Platz hat, dann der Rest der Leisten 3–5. Dort
          nur auf freie Plätze – was der Spieler dort liegen hat, bleibt; frei ist ein Platz auch, wenn dort ein Zauber
          liegt, den der Plan selbst ablegt (auch ein anderer Rang). Ist Leiste 3, 4 oder 5 selbst ausgeblendet, bleibt
          sie unberührt, und ihr Inhalt läuft über.
      Ohne Platz: mit Namen und Grund in der Vorschau.
    Geplant wird über ezCores Planer (Core.BarPlanner, Art "replace" mit extra und overflow) – dieselben Regeln wie bei
    Leiste 1–2: gesperrte Plätze, Plätze eigener ezBars-Leisten und was sich nicht genau zurücklegen ließe, bleiben.

    Ohne ezCombats Rotation gibt es weiter kein Layout, auch nicht für die Leisten 3–5: Was „schon auf Leiste 1–2 liegt“
    und was „Angriff außerhalb der Rotation“ ist, weiß das Layout nur aus der Rotation (Entscheidungsfrage in der
    Roadmap).

    Taint (Leitlinie 5): Diese Datei liest nur; abgelegt wird in Layout.Run über Core.BarProfiles.Rearrange, Makros legt
    ezMacro an (CreateMacro) – beides nur außerhalb des Kampfes, nach der Rückfrage.
]]

local Layout = ns.Layout
if not Layout then return end

local AS = Core.ActionSlots

Layout.EXTRA_BARS = { 3, 4, 5 }             -- Blizzards Zählung (Optionen » Aktionsleisten)
Layout.OVERFLOW_BARS = { 6, 7, 8 }
Layout.GOODS_BAR = 5                        -- Gebrauchsgüter zuerst auf dieser Leiste
Layout.PREFER_SHARED = { attack = true }    -- diese Arten zuerst auf freie Plätze der Leiste 2

function Layout.ExtraOn()
    return ns.Enabled("layoutBars345") == true and Core.BarKinds ~= nil
end

-- Seite einer Blizzard-Leiste (Core.ActionSlots.BLIZZARD_PAGES) | nil
function Layout.BarPage(bar)
    for page, info in pairs(AS.BLIZZARD_PAGES) do
        if info.bar == bar then return page end
    end
    return nil
end

-- Blizzards Leiste einer Seite | nil
function Layout.PageBar(page)
    local info = AS.BLIZZARD_PAGES[page]
    return info and info.bar or nil
end

-- „Aktionsleiste 3 (Reaktion)“ bzw. „Blizzards Aktionsleiste 6“
function Layout.BarLabel(bar)
    local role = L["LAYOUT_BAR" .. tostring(bar)]
    if type(role) == "string" and role ~= "LAYOUT_BAR" .. tostring(bar) then return L.LAYOUT_BAR_NAME:format(bar, role) end
    return L.PAGE_BLIZZARD:format(bar)
end

local function Key(item) return item.name or ("#" .. tostring(item.id)) end

-- Gebrauchsgüter aus ezMacro in die Liste der Leiste (nur lesen). Ohne ezMacro bzw. ohne seine Leisten-Makros:
-- extra.noMacro. Was keinen Platz bekommen kann (kein Gegenstand, Makroplätze voll), kommt mit dem Grund aus ezMacro nach
-- extra.noPlace. Liegt unter dem Namen schon ein eigenes Makro des Spielers (Zustand "taken"), kommt dieses unverändert
-- auf die Leiste (own = true; ezMacro legt nichts an und schreibt es nicht um – Entscheidung des Nutzers vom 19.12.2026,
-- wörtlich: „Ja, unverändert legen“).
function Layout.Goods(extra, items, taken)
    local api = Core.API and Core.API("ezMacro")
    if type(api) ~= "table" or type(api.BarMacros) ~= "function" or type(api.EnsureBarMacro) ~= "function" then
        extra.noMacro = true
        return
    end
    local ok, list = pcall(api.BarMacros)
    extra.goods = ok and type(list) == "table" and list or {}
    for _, entry in ipairs(extra.goods) do
        if type(entry) == "table" and type(entry.name) == "string" and not Core.IsSecret(entry.name) and entry.name ~= "" then
            local name = L.LAYOUT_MACRO:format(entry.name)
            if entry.state == "ready" or entry.state == "create" or entry.state == "taken" then
                if not taken[name] then
                    taken[name] = true
                    local item = { macro = entry.name, name = name, section = "goods", goods = entry.key,
                        create = entry.state == "create" or nil, updates = entry.updates }
                    if entry.state == "taken" then item.own, item.updates = true, false end
                    items[#items + 1] = item
                end
            else
                local why = type(entry.why) == "string" and not Core.IsSecret(entry.why) and entry.why or L.LAYOUT_WHY_UNKNOWN
                extra.noPlace[#extra.noPlace + 1] = { name = name, why = why }
            end
        end
    end
end

-- Zauber der Berufe hinter die Gebrauchsgüter (nur lesen; Entscheidung des Nutzers vom 19.12.2026: „Leiste 5, Rest
-- 6–8“). Quelle: ezCores Core.Professions.BarSpells (Zauberbuch wie Blizzards Berufebuch). Was schon auf einer Leiste
-- des Layouts liegt (Name) oder schon auf den Leisten 3–5 (Kennung), kommt nicht noch einmal.
function Layout.Trades(items, taken, ids)
    local P = Core.Professions
    if not (P and type(P.BarSpells) == "function") then return end
    local ok, list = pcall(P.BarSpells)
    for _, entry in ipairs(ok and type(list) == "table" and list or {}) do
        local item = { id = entry.id, name = entry.name, section = "trade" }
        if not (taken[Key(item)] or ids[entry.id]) then
            ids[entry.id] = true
            taken[Key(item)] = true      -- eine Art der Leiste 5 gleichen Namens kommt nicht noch einmal
            items[#items + 1] = item
        end
    end
end

-- Was auf die Leisten 3–5 gehört (nur lesen). → { bars = { { bar, page, shown, items = { Fähigkeit … } } … } (in der
-- Reihenfolge EXTRA_BARS), overflow = { Seite … } (eingeblendete Leisten 6–8), noPlace = { { name, why } … }, goods =
-- Liste aus ezMacro | nil, noMacro }; Fähigkeit = { id, name, kind, section = "kind", prefer } bzw. für ein Makro
-- { macro, name, goods, create, section = "goods" }, für den Zauber eines Berufs { id, name, section = "trade" }
function Layout.Extras(layout)
    local BK = Core.BarKinds
    local extra = { bars = {}, overflow = {}, noPlace = {}, noMacro = false }
    -- taken: Namen aus Leiste 1–2, Gestaltseiten und Volksplatz (und der Güter); ids: Kennungen der Leisten 3–5
    local taken, ids = {}, {}
    local function Take(list)
        for _, item in ipairs(list or {}) do taken[Key(item)] = true end
    end
    for _, page in ipairs(layout.order) do Take(layout.pages[page]) end
    Take(layout.shared)
    Take(layout.racial)
    local class = Core.PlayerClass()
    local kinds = class and BK.ForClass(class) or {}
    for _, bar in ipairs(Layout.EXTRA_BARS) do
        local items = {}
        if bar == Layout.GOODS_BAR then
            Layout.Goods(extra, items, taken)
            Layout.Trades(items, taken, ids)
        end
        for _, kind in ipairs(BK.KindsOfBar(bar)) do
            for _, base in ipairs(kinds[kind] or {}) do
                local id = Layout.Known(base)
                if id then
                    local item = { id = id, name = Layout.SpellName(id), section = "kind", kind = kind,
                        prefer = Layout.PREFER_SHARED[kind] and "shared" or nil }
                    if not (taken[Key(item)] or ids[id]) then
                        ids[id] = true
                        items[#items + 1] = item
                    end
                end
            end
        end
        local page = Layout.BarPage(bar)
        extra.bars[#extra.bars + 1] = { bar = bar, page = page, shown = page ~= nil and AS.BarShown(page) == true, items = items }
    end
    for _, bar in ipairs(Layout.OVERFLOW_BARS) do
        local page = Layout.BarPage(bar)
        if page and AS.BarShown(page) == true then extra.overflow[#extra.overflow + 1] = page end
    end
    return extra
end

-- Ergänzt den Auftrag an ezCores Planer um die Leisten 3–5 und den Überlauf (Layout.Plan).
function Layout.ExtraSpec(spec, layout)
    local extra = layout.extra
    spec.extra = {}
    for _, entry in ipairs(extra.bars) do
        spec.extra[#spec.extra + 1] = { key = entry.bar, page = entry.shown and entry.page or nil, items = entry.items }
    end
    spec.overflow = { pages = extra.overflow }
    return spec
end

-- Seiten des Plans, die zu den Leisten 3–5 oder zum Überlauf gehören: { [Seite] = true }
function Layout.ExtraPages(plan)
    local pages = {}
    for _, bar in ipairs(plan.bars or {}) do
        if bar.page then pages[bar.page] = true end
    end
    for _, page in ipairs(plan.overflowPages or {}) do pages[page] = true end
    return pages
end

local function Names(list, full)
    if full then return table.concat(list, ", ") end
    return Layout.Join(list)
end

local function PlacedNames(plan, page, only)
    local names = {}
    for _, slot in ipairs(AS.SlotsOfPage(page)) do
        local item = plan.placed[slot]
        if item and (not only or only[slot]) then names[#names + 1] = item.name or L.LAYOUT_SOMETHING end
    end
    return names
end

-- Zeilen je Leiste 3–5 und je Überlauf-Leiste: was kommt, was geht. full: alle Namen (Vorschau im Chat) statt der
-- ersten SHOW_NAMES (Rückfrage).
function Layout.ExtraPageLines(plan, full)
    local lines = {}
    if not (plan.bars and plan.layout.extra) then return lines end
    local gone = {}
    for _, slot in ipairs(plan.dropped) do
        local page = AS.PageOf(slot)
        gone[page] = gone[page] or {}
        table.insert(gone[page], Layout.SlotName(slot))
    end
    local function Gone(label, page)
        if gone[page] then lines[#lines + 1] = L.LAYOUT_LINE_BAR_DROPPED:format(label, #gone[page], Names(gone[page], full)) end
    end
    for _, bar in ipairs(plan.bars) do
        local label = Layout.BarLabel(bar.key)
        if bar.hidden then
            lines[#lines + 1] = L.LAYOUT_LINE_BAR_HIDDEN:format(label, bar.key)
        elseif bar.page then
            local names = PlacedNames(plan, bar.page)
            if #names > 0 then
                lines[#lines + 1] = L.LAYOUT_LINE_PAGE:format(label, #names, Names(names, full))
            else
                lines[#lines + 1] = L.LAYOUT_LINE_BAR_NONE:format(label)
            end
            Gone(label, bar.page)
        end
    end
    local over = {}
    for _, slot in ipairs(plan.overflow) do over[slot] = true end
    for _, page in ipairs(plan.overflowPages) do
        local names = PlacedNames(plan, page, over)
        local label = Layout.BarLabel(Layout.PageBar(page))
        if #names > 0 then lines[#lines + 1] = L.LAYOUT_LINE_OVERFLOW:format(label, #names, Names(names, full)) end
        Gone(label, page)
    end
    return lines
end

-- Zeilen unter den Leisten: „Ohne Platz“ mit Namen und Grund, fehlendes ezMacro, Makros, die beim Ablegen entstehen.
function Layout.ExtraNoteLines(plan, full)
    local lines = {}
    local extra = plan.layout.extra
    if not (plan.bars and extra) then return lines end
    -- ohne Platz, je Grund eine Zeile (Leiste voll, ausgeblendet, von einer ezBars-Leiste belegt)
    local groups, order = {}, {}
    for _, entry in ipairs(plan.homeless) do
        local id = tostring(entry.key) .. ":" .. tostring(entry.why)
        if not groups[id] then
            groups[id] = { key = entry.key, why = entry.why, names = {} }
            order[#order + 1] = id
        end
        table.insert(groups[id].names, entry.item.name or L.LAYOUT_SOMETHING)
    end
    local reasons = { full = L.LAYOUT_WHY_FULL, hidden = L.LAYOUT_WHY_HIDDEN, used = L.LAYOUT_WHY_USED,
        pages = L.LAYOUT_WHY_PAGES }
    for _, id in ipairs(order) do
        local group = groups[id]
        lines[#lines + 1] = L.LAYOUT_LINE_HOMELESS:format(Names(group.names, full),
            (reasons[group.why] or L.LAYOUT_WHY_FULL):format(group.key))
    end
    for _, entry in ipairs(extra.noPlace) do
        lines[#lines + 1] = L.LAYOUT_LINE_HOMELESS:format(entry.name, entry.why)
    end
    -- nur, wenn wirklich keine der Leisten 6–8 eingeblendet ist (eine von einer ezBars-Leiste belegte nennt
    -- LAYOUT_LINE_SKIPPED)
    if #plan.homeless > 0 and #extra.overflow == 0 then lines[#lines + 1] = L.LAYOUT_LINE_NO_OVERFLOW end
    if #plan.stay > 0 then lines[#lines + 1] = L.LAYOUT_LINE_STAY:format(#plan.stay) end
    if extra.noMacro then lines[#lines + 1] = L.LAYOUT_LINE_NO_MACRO end
    local create = {}
    for _, slot in ipairs(plan.slots) do
        local item = plan.placed[slot]
        if item and item.create then create[#create + 1] = item.macro end
    end
    if #create > 0 then lines[#lines + 1] = L.LAYOUT_LINE_GOODS_NEW:format(#create, Names(create, full)) end
    local own = {}
    for _, slot in ipairs(plan.slots) do
        local item = plan.placed[slot]
        if item and item.own then own[#own + 1] = item.macro end
    end
    if #own > 0 then lines[#lines + 1] = L.LAYOUT_LINE_GOODS_OWN:format(#own, Names(own, full)) end
    return lines
end

-- Legt die Makros der Gebrauchsgüter an, die der Plan auf einen Platz legt und die es noch nicht gibt (ezMacro; nur
-- außerhalb des Kampfes – Layout.Run ruft das nach der Rückfrage, vor dem Sichern und Ablegen). → angelegt, gescheitert,
-- { { name, why } … } (je gescheitertes Makro der Name und der Grund aus ezMacro), { Name … } (angelegt, aber von ezMacro
-- nicht aktuell gehalten: updates = false aus BarMacros)
function Layout.MakeGoods(plan)
    local made, failed, failures, static = 0, 0, {}, {}
    if not plan.bars or Core.InCombat() then return made, failed, failures, static end
    local api = Core.API and Core.API("ezMacro")
    local ensure = type(api) == "table" and api.EnsureBarMacro or nil
    for _, slot in ipairs(plan.slots) do
        local item = plan.placed[slot]
        if item and item.create and item.goods then
            local ok, name, reason, text = false, nil, nil, nil
            if type(ensure) == "function" then ok, name, reason, text = pcall(ensure, item.goods) end
            if ok and type(name) == "string" then
                made = made + 1
                if item.updates == false then static[#static + 1] = item.macro end
            else
                failed = failed + 1
                local why = ok and (type(text) == "string" and text ~= "" and not Core.IsSecret(text) and text
                    or type(reason) == "string" and reason) or nil
                failures[#failures + 1] = { name = item.macro, why = why or L.LAYOUT_WHY_UNKNOWN }
            end
        end
    end
    return made, failed, failures, static
end

---------------------------------------------------------------------------
-- Prüfschritt /ez debug pruefe leisten345 (deutsch wie alle Diagnosen): was das Layout für die Leisten 3–5 plant
---------------------------------------------------------------------------

function Layout.BarsCheck(out)
    out("Schalter „Auch Leisten 3–5 belegen“", ns.Enabled("layoutBars345") == true)
    out("Leisten-Arten aus ezCore (Core.BarKinds)", Core.BarKinds and Core.BarKinds.SourceText() or "fehlt")
    out("Klasse", Core.PlayerClass() or "nicht lesbar")
    for _, bar in ipairs(Layout.EXTRA_BARS) do
        local page = Layout.BarPage(bar)
        out(("Leiste %d eingeblendet (Seite %s)"):format(bar, tostring(page)), page ~= nil and AS.BarShown(page) == true)
    end
    local shown = {}
    for _, bar in ipairs(Layout.OVERFLOW_BARS) do
        local page = Layout.BarPage(bar)
        if page and AS.BarShown(page) == true then shown[#shown + 1] = tostring(bar) end
    end
    out("Überlauf-Leisten 6–8 eingeblendet", #shown > 0 and table.concat(shown, ", ") or "keine")
    local layout, why = Layout.Build()
    if not layout then return out("Leisten-Layout", "keines – " .. tostring(why)) end
    out("Rotation", layout.rotation.name)
    if not layout.extra then return out("Leisten 3–5", "nicht geplant (Schalter aus)") end
    local plan = Layout.Plan(layout)
    for _, bar in ipairs(plan.bars) do
        local label = ("Leiste %d"):format(bar.key)
        if bar.hidden then
            out(label, "ausgeblendet – bleibt unberührt, ihr Inhalt läuft über")
        elseif bar.skipped then
            out(label, "von einer ezBars-Leiste belegt – bleibt unberührt, ihr Inhalt läuft über")
        else
            local names = PlacedNames(plan, bar.page)
            out(label .. " bekommt", #names > 0 and (#names .. ": " .. table.concat(names, ", ")) or "nichts")
        end
    end
    local sharedNames = {}
    for _, slot in ipairs(plan.sharedPage and AS.SlotsOfPage(plan.sharedPage) or {}) do
        local item = plan.placed[slot]
        if item and item.section == "kind" then sharedNames[#sharedNames + 1] = item.name or "etwas" end
    end
    out("Angriff außerhalb der Rotation auf Leiste 2", #sharedNames > 0 and table.concat(sharedNames, ", ") or "nichts")
    local over = {}
    for _, slot in ipairs(plan.overflow) do
        over[#over + 1] = ("%s (Platz %d)"):format(plan.placed[slot].name or "etwas", slot)
    end
    out("Überlauf auf 6–8", #over > 0 and table.concat(over, ", ") or "nichts")
    local homeless = {}
    for _, entry in ipairs(plan.homeless) do
        homeless[#homeless + 1] = ("%s (Leiste %s: %s)"):format(entry.item.name or "etwas", entry.key and tostring(entry.key) or "1–2",
            tostring(entry.why))
    end
    for _, entry in ipairs(layout.extra.noPlace) do homeless[#homeless + 1] = ("%s (%s)"):format(entry.name, entry.why) end
    out("Ohne Platz", #homeless > 0 and table.concat(homeless, "; ") or "nichts")
    out("Geht von den Leisten", #plan.dropped)
    out("Bleibt auf 6–8 liegen", #plan.stay)
    if layout.extra.noMacro then
        out("Gebrauchsgüter", "brauchen ezMacro – nicht geladen oder ohne Leisten-Makros")
    else
        for _, entry in ipairs(layout.extra.goods or {}) do
            if type(entry) == "table" then
                out("Makro „" .. tostring(entry.name) .. "“", tostring(entry.state) .. (entry.why and (" – " .. tostring(entry.why)) or "")
                    .. (entry.state == "taken" and " – kommt unverändert auf die Leiste" or ""))
            end
        end
    end
    local trades = {}
    local P = Core.Professions
    local okT, list = false, nil
    if P and type(P.BarSpells) == "function" then okT, list = pcall(P.BarSpells) end
    for _, entry in ipairs(okT and type(list) == "table" and list or {}) do
        trades[#trades + 1] = ("%s (%d)"):format(entry.name, entry.id)
    end
    out("Zauber der Berufe (Zauberbuch)", #trades > 0 and table.concat(trades, ", ") or "keine – GetProfessions liefert nichts oder kein Beruf gelernt")
    out("Hinweis", "nur gelesen – nichts abgelegt, kein Makro angelegt; „Ablegen“ fragt vorher")
end

if Core.Debug and Core.Debug.AddCheck then
    Core.Debug.AddCheck("leisten345", {
        owner = ADDON,
        title = "Leisten-Layout für die Aktionsleisten 3–5: Plan je Leiste, Überlauf, „Ohne Platz“, ausgeblendete Leisten, Güter-Makros",
        combat = true,
        run = function(out) Layout.BarsCheck(out) end,
    })
end
