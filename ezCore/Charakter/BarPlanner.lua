local _, ns = ...
local Core = ezCore

--[[
    Planer für Aktionsleisten – Core.BarPlanner (19.12.2026, Leisten-Layouts T3; Entscheidung des Nutzers vom 15.12.2026,
    Sammelfrage nach Runde 3, Punkt f: der Planer von ezBars und der von ezCombat in einem Paket nach ezCore, jede
    Funktion bleibt). Eine Stelle für alle Module (Leitlinie 2): ezBars' Leisten-Layout („Seiten leeren, neu belegen“)
    und ezCombats „Aktionsleisten 1–2“ („Ablegen“ der fehlenden, „Ordnen“) rechnen hier, was auf welchen Platz kommt.

    Der Planer liest nur (Core.ActionSlots, Core.BarProfiles.Movable); abgelegt wird mit seinem Ergebnis über
    Core.BarProfiles.Rearrange (plan.slots, plan.want) – nur außerhalb des Kampfes, das prüft Rearrange selbst
    (Leitlinie 5). Er kennt kein Modul: Zielseiten, gewünschte Fähigkeiten, belegte Plätze eigener Leisten und die Art
    kommen als Argument.

    Auftrag (spec):
      mode      "replace"  Zielseiten leeren und neu belegen (was schon dort liegt, wandert nur)
                "fill"     nur Fehlendes auf freie Plätze, nichts Vorhandenes wird angefasst
                "arrange"  nach der gewünschten Reihenfolge ordnen: Vorhandenes tauscht seinen Platz, Übriges rückt auf
                           freie Plätze, erst was dann keinen hat, geht von der Leiste
      pages     { { page = Seite | slots = { Platz … }, items = { Fähigkeit … } }, … } – Zielseiten in Reihenfolge, je
                Seite die gewünschten Fähigkeiten in Reihenfolge; Fähigkeit = { id (Zauber, dieser Rang), name, home
                (Seite, auf die sie ohne geteilte Leiste gehört; nur "replace") … }; "replace" braucht je Seite page
      shared    { page = Seite | slots = { … } | keines von beiden (Leiste ausgeblendet), items = { … } } – die Leiste,
                die alle Seiten teilen (Blizzards Aktionsleiste 2). Fehlt sie, kommen ihre Fähigkeiten auf die Seite
                (home bzw. die erste)
      tail      { items = { … }, max = Zahl } – fester Endplatz (Volksplatz): die letzten Plätze der geteilten Leiste,
                ohne sie die letzten jeder Seite (nur "replace")
      extra     { { key = Kennung, page = Seite | nil (Leiste ausgeblendet), items = { … } }, … } – weitere Zielleisten
                hinter pages, shared und tail (nur "replace"; seit dem 19.12.2026 für die Leisten 3–5 des
                Leisten-Layouts): geleert und neu belegt wie eine Seite. Ohne page (ausgeblendet) oder von einer eigenen
                Leiste belegt (used) bleibt die Leiste unberührt, ihre Fähigkeiten laufen über (overflow). Eine Fähigkeit
                mit prefer = "shared" nimmt zuerst einen Platz, den die geteilte Leiste nach ihrem eigenen Teil noch
                frei hat. Eine Fähigkeit ist hier ein Zauber ({ id }) oder ein Makro ({ macro = Name }; es muss beim
                Ablegen vorhanden sein – anlegen ist Sache des Moduls, nach seiner Rückfrage)
      overflow  { pages = { Seite … } } – Überlauf-Leisten in Reihenfolge (nur mit extra): Was auf seiner Leiste keinen
                Platz hat, kommt auf ihre freien Plätze – zuerst, was auf pages, shared und tail keinen Platz hat (sonst
                noRoom), dann der Rest aus extra. Frei ist dort nur ein leerer Platz oder einer, auf dem eine Fähigkeit
                liegt, die der Plan selbst ablegt (irgendwo, auch auf pages und shared; Vergleich über Kennung bzw.
                Makroname oder den Namen des Zaubers, also auch ein anderer Rang) und die sich genau zurücklegen ließe
                (BP.Movable); sie wandert oder geht. Alles andere auf diesen Leisten bleibt liegen. Zeigt eine eigene
                Leiste des Moduls Plätze einer Überlauf-Leiste, bleibt sie unberührt (skipped)
      used      { [Platz] = Leiste } – Plätze, die eine eigene Leiste des Moduls zeigt: ihre Seite bleibt unberührt
      keep      { [Platz] = true } – diese Plätze bleiben, wie sie sind
      state     gelesener Stand der Plätze (Planner.Read; nur "fill" und "arrange"; fehlt er, liest der Planer selbst)
      located   Ergebnis von Planner.Locate (nur "fill" und "arrange"; fehlt es, sucht der Planer selbst)

    Plan (alle Arten): mode, pages = { Seite … } (Zielseiten; nur wo page genannt ist), slots = { Platz … }, want =
      { [Platz] = { from = Platz } | { spell = id } | { macro = Name } } (für BarProfiles.Rearrange; Platz ohne Eintrag
      wird leer), new,
      moved, dropped = { Platz … } (geht von der Leiste), noRoom = { Fähigkeit … }, skipped = { { page, bar } }, same
      (nichts zu tun: „passt schon“).
    Dazu bei "replace": placed = { [Platz] = Fähigkeit }, count, kept (liegt schon richtig), tail = { Platz … }, fixed =
      { Platz … } (bleibt liegen: käme beim Wiederherstellen nicht genau zurück, BarProfiles.Movable), held = { Platz … }
      (keep), locked = Zahl gesperrter Plätze (Inhalt nicht lesbar, Leitlinie 6: bleiben, wie sie sind), sharedPage.
    Dazu bei "replace" mit extra: bars = { { key, page | nil, hidden (ohne page), skipped (Leiste des Moduls, die sie
      belegt) | nil, count } … } in der Reihenfolge von extra, overflow = { Platz … } (auf einer Überlauf-Leiste belegt),
      overflowPages = { Seite … } (die Überlauf-Leisten des Plans), stay = { Platz … } (bleibt auf einer Überlauf-Leiste
      liegen), homeless = { { item, key, why = "full" | "hidden" | "used" | "pages" } … } (auch im Überlauf kein Platz;
      "pages": hatte auf pages, shared oder tail keinen Platz, key = nil). Mit extra bleibt noRoom leer – was dort keinen
      Platz hat, geht in den Überlauf bzw. nach homeless. Ohne extra fehlen diese Felder, und der Plan ist derselbe wie
      vor dem 19.12.2026.
    Bei "fill" und "arrange" merkt der Planer das Ziel an der Fähigkeit: item.fillSlot ("fill") bzw. item.slot
      ("arrange"); Planner.Locate setzt item.now (Platz auf diesen Leisten) und item.elsewhere (anderswo zu sehen).

      Planner.Plan(spec) → Plan | nil (unbekannte Art)
      Planner.Replace(spec), Planner.Fill(spec), Planner.Arrange(spec) → Plan
      Planner.Read(plätze, nameOf?) → state = { has, fixed, shown (Name des gezeigten Zaubers), isMacro, id, visible }
      Planner.Locate(listen, plätze, state) → { entries, byName, have }
      Planner.Distribute(listen, frei, place) → Fähigkeiten ohne Platz
]]

local Planner = {}
Core.BarPlanner = Planner

local AS, BP = Core.ActionSlots, Core.BarProfiles

Planner.MODES = { "replace", "fill", "arrange" }

local function List(value) return type(value) == "table" and value or {} end

local function SlotsOf(entry)
    if type(entry) ~= "table" then return nil end
    if type(entry.slots) == "table" then return entry.slots end
    if entry.page ~= nil then return AS.SlotsOfPage(entry.page) end
    return nil
end

-- Zeigt eine eigene Leiste des Moduls einen dieser Plätze? → Leiste | nil
local function UsedBy(slots, used)
    for _, slot in ipairs(slots or {}) do
        if used[slot] then return used[slot] end
    end
    return nil
end

---------------------------------------------------------------------------
-- "replace": Zielseiten leeren und neu belegen
---------------------------------------------------------------------------

-- Was eine Fähigkeit auf einem Platz ist: ein Zauber (seine ID) oder ein Makro ("m:" und sein Name)
local function ItemKey(item)
    if type(item.macro) == "string" then return "m:" .. item.macro end
    return item.id
end

local function SlotKey(slot)
    local info = AS.Info(slot)
    if not info then return nil end
    if info.kind == "spell" and type(info.id) == "number" then return info.id end
    if info.kind == "macro" and type(info.text) == "string" then return "m:" .. info.text end
    return nil
end

-- Name des Zaubers auf einem Platz ("n:" und der Name) | nil – für die Überlauf-Leisten: ein anderer Rang desselben
-- Zaubers gehört auch zum Plan
local function SlotNameKey(slot)
    local info = AS.Info(slot)
    if not (info and info.kind == "spell" and type(info.id) == "number") then return nil end
    local name = Core.Spells.Name(info.id)
    if Core.IsSecret(name) or type(name) ~= "string" or name == "" then return nil end
    return "n:" .. name
end

function Planner.Replace(spec)
    spec = List(spec)
    local keep, used = List(spec.keep), List(spec.used)
    local shared, tail = List(spec.shared), List(spec.tail)
    local sharedItems, tailItems = List(shared.items), List(tail.items)
    local tailMax = tonumber(tail.max) or #tailItems
    local plan = { mode = "replace", pages = {}, slots = {}, want = {}, placed = {}, tail = {}, noRoom = {}, dropped = {},
        fixed = {}, held = {}, skipped = {}, locked = 0, count = 0, new = 0, moved = 0, kept = 0 }
    local function NoRoom(list)
        for _, item in ipairs(list or {}) do plan.noRoom[#plan.noRoom + 1] = item end
    end
    local items = {}
    for _, entry in ipairs(List(spec.pages)) do
        local page = entry.page
        local bar = UsedBy(SlotsOf(entry), used)
        if bar then
            plan.skipped[#plan.skipped + 1] = { page = page, bar = bar }
            NoRoom(entry.items)
        else
            plan.pages[#plan.pages + 1] = page
            items[page] = List(entry.items)
        end
    end
    local sharedPage
    if shared.page ~= nil and (#sharedItems > 0 or #tailItems > 0) then
        local bar = UsedBy(SlotsOf(shared), used)
        if bar then
            plan.skipped[#plan.skipped + 1] = { page = shared.page, bar = bar }
        else
            sharedPage = shared.page
            plan.pages[#plan.pages + 1] = sharedPage
        end
    end
    plan.sharedPage = sharedPage

    -- freie Plätze je Seite. Bleiben, wie sie sind: gesperrte Plätze (Leitlinie 6), was „Wiederherstellen“ nicht genau
    -- zurücklegen könnte (Begleiterzauber, Reittiere, gleichnamige Makros, Sets …; BP.Movable) und keep.
    local free, isTarget = {}, {}
    local macros = BP.MacroNames()
    -- own (nur Überlauf-Leisten): frei ist dort nur ein leerer Platz oder einer mit einer Fähigkeit aus own, die sich
    -- genau zurücklegen ließe
    local function Own(slot, own)
        return (own[SlotKey(slot) or false] or own[SlotNameKey(slot) or false]) and BP.Movable(slot, macros) or false
    end
    local function Open(page, own)
        isTarget[page] = true
        free[page] = {}
        for _, slot in ipairs(AS.SlotsOfPage(page)) do
            plan.slots[#plan.slots + 1] = slot
            local has = AS.Has(slot)
            if has and not AS.Info(slot) then
                plan.want[slot] = { from = slot }
                plan.locked = plan.locked + 1
            elseif has and keep[slot] then
                plan.want[slot] = { from = slot }
                plan.held[#plan.held + 1] = slot
            elseif has and own and not Own(slot, own) then
                plan.want[slot] = { from = slot }
                plan.stay[#plan.stay + 1] = slot
            elseif has and not BP.Movable(slot, macros) then
                plan.want[slot] = { from = slot }
                plan.fixed[#plan.fixed + 1] = slot
            else
                table.insert(free[page], slot)
            end
        end
    end
    for _, page in ipairs(plan.pages) do Open(page) end
    local function Put(item, slot)
        plan.placed[slot] = item
        plan.count = plan.count + 1
    end

    -- fester Endplatz: die letzten Plätze der geteilten Leiste, ohne sie am Ende jeder Seite
    local hosts = sharedPage and { sharedPage } or plan.pages
    for _, host in ipairs(hosts) do
        for index, item in ipairs(tailItems) do
            if index <= tailMax then
                local slot = table.remove(free[host])
                if slot then
                    Put(item, slot)
                    plan.tail[#plan.tail + 1] = slot
                elseif host == hosts[#hosts] then
                    plan.noRoom[#plan.noRoom + 1] = item
                end
            end
        end
    end
    if #hosts == 0 then NoRoom(tailItems) end
    -- Seiten, dann die geteilte Leiste; was nicht passt, auf die andere (Seite → geteilte Leiste → Seite der Fähigkeit)
    for _, page in ipairs(plan.pages) do
        if page ~= sharedPage then
            for _, item in ipairs(items[page] or {}) do
                local slot = table.remove(free[page], 1) or (sharedPage and table.remove(free[sharedPage], 1))
                if slot then Put(item, slot) else plan.noRoom[#plan.noRoom + 1] = item end
            end
        end
    end
    for _, item in ipairs(sharedItems) do
        local slot = sharedPage and table.remove(free[sharedPage], 1)
        if not slot and isTarget[item.home] and item.home ~= sharedPage then slot = table.remove(free[item.home], 1) end
        if slot then Put(item, slot) else plan.noRoom[#plan.noRoom + 1] = item end
    end

    -- weitere Zielleisten (extra) und ihr Überlauf – erst hier, damit Seiten, geteilte Leiste und Endplatz genau so
    -- belegt sind wie ohne sie
    if type(spec.extra) == "table" then
        plan.bars, plan.overflow, plan.overflowPages, plan.stay, plan.homeless = {}, {}, {}, {}, {}
        local own, pending = {}, {}
        local function Mine(list)
            for _, item in ipairs(List(list)) do
                local key = ItemKey(item)
                if key ~= nil then own[key] = true end
                if type(item.macro) ~= "string" and type(item.name) == "string" and not Core.IsSecret(item.name) then
                    own["n:" .. item.name] = true
                end
            end
        end
        for _, entry in ipairs(List(spec.pages)) do Mine(entry.items) end
        Mine(sharedItems)
        Mine(tailItems)
        for _, entry in ipairs(spec.extra) do Mine(entry.items) end
        -- was auf pages, shared und tail keinen Platz hat, läuft zuerst über (vor dem Rest aus extra)
        for _, item in ipairs(plan.noRoom) do pending[#pending + 1] = { item = item, why = "pages" } end
        plan.noRoom = {}
        for _, entry in ipairs(spec.extra) do
            local bar = { key = entry.key, count = 0 }
            plan.bars[#plan.bars + 1] = bar
            local page, why = entry.page, "full"
            if page == nil then
                bar.hidden, why = true, "hidden"
            elseif isTarget[page] then
                page = nil                          -- schon Zielseite (doppelt genannt): nicht noch einmal öffnen
            else
                local usedBy = UsedBy(AS.SlotsOfPage(page), used)
                if usedBy then
                    plan.skipped[#plan.skipped + 1] = { page = page, bar = usedBy }
                    bar.skipped, page, why = usedBy, nil, "used"
                else
                    plan.pages[#plan.pages + 1] = page
                    Open(page)
                    bar.page = page
                end
            end
            for _, item in ipairs(List(entry.items)) do
                local slot
                if item.prefer == "shared" and sharedPage then slot = table.remove(free[sharedPage], 1) end
                if not slot and page then slot = table.remove(free[page], 1) end
                if slot then
                    Put(item, slot)
                    if AS.PageOf(slot) == page then bar.count = bar.count + 1 end
                else
                    pending[#pending + 1] = { item = item, key = entry.key, why = why }
                end
            end
        end
        local over = {}
        for _, page in ipairs(List(List(spec.overflow).pages)) do
            if not isTarget[page] then
                local usedBy = UsedBy(AS.SlotsOfPage(page), used)
                if usedBy then
                    plan.skipped[#plan.skipped + 1] = { page = page, bar = usedBy }
                else
                    plan.pages[#plan.pages + 1] = page
                    plan.overflowPages[#plan.overflowPages + 1] = page
                    over[#over + 1] = page
                    Open(page, own)
                end
            end
        end
        for _, entry in ipairs(pending) do
            local slot
            for _, page in ipairs(over) do
                slot = slot or table.remove(free[page], 1)
            end
            if slot then
                Put(entry.item, slot)
                plan.overflow[#plan.overflow + 1] = slot
            else
                plan.homeless[#plan.homeless + 1] = entry
            end
        end
    end

    -- Woher: liegt derselbe Zauber (dieser Rang) bzw. dasselbe Makro schon auf einer Zielseite, wandert er; sonst neu.
    -- Was liegen bleibt (want schon gesetzt), wandert nicht.
    local spellAt, claimed = {}, {}
    for _, slot in ipairs(plan.slots) do
        local key = not plan.want[slot] and SlotKey(slot)
        if key then
            spellAt[key] = spellAt[key] or {}
            table.insert(spellAt[key], slot)
        end
    end
    local function Claim(slot, item)
        for _, from in ipairs(spellAt[ItemKey(item) or false] or {}) do
            if from == slot and not claimed[from] then
                claimed[from] = true
                return from
            end
        end
        return nil
    end
    for _, slot in ipairs(plan.slots) do       -- erst, was schon richtig liegt
        local item = plan.placed[slot]
        if item and Claim(slot, item) then
            plan.want[slot] = { from = slot }
            plan.kept = plan.kept + 1
        end
    end
    for _, slot in ipairs(plan.slots) do
        local item = plan.placed[slot]
        if item and not plan.want[slot] then
            local from
            for _, other in ipairs(spellAt[ItemKey(item) or false] or {}) do
                if not from and not claimed[other] then from = other end
            end
            if from then
                claimed[from] = true
                plan.want[slot] = { from = from }
                plan.moved = plan.moved + 1
            else
                plan.want[slot] = type(item.macro) == "string" and { macro = item.macro } or { spell = item.id }
                plan.new = plan.new + 1
            end
        end
    end
    for _, slot in ipairs(plan.slots) do
        local want = plan.want[slot]
        if AS.Has(slot) and not claimed[slot] and not (want and want.from == slot) then
            plan.dropped[#plan.dropped + 1] = slot
        end
    end
    plan.same = plan.new == 0 and plan.moved == 0 and #plan.dropped == 0
    return plan
end

---------------------------------------------------------------------------
-- "fill" und "arrange": Leisten mit dem, was schon dort liegt
---------------------------------------------------------------------------

-- Stand der Plätze: has (belegt), fixed (bleibt beim Ordnen, wo es ist – BP.Movable), shown (Name des Zaubers, den der
-- Platz zeigt; nameOf(platz, info) liefert ihn, sonst der Name des Zaubers selbst), isMacro, id (Zauber), visible
-- ({ [Name] = true }: irgendwo anders zu sehen – füllt das Modul).
function Planner.Read(slots, nameOf)
    local state = { has = {}, fixed = {}, shown = {}, isMacro = {}, id = {}, visible = {} }
    local macros = BP.MacroNames()
    for _, slot in ipairs(List(slots)) do
        state.has[slot] = AS.Has(slot)
        if state.has[slot] then
            local info = AS.Info(slot)
            state.fixed[slot] = not BP.Movable(slot, macros)
            state.isMacro[slot] = info ~= nil and info.kind == "macro"
            state.id[slot] = info and info.kind == "spell" and info.id or nil
            local name
            if type(nameOf) == "function" then
                name = nameOf(slot, info)
            elseif state.id[slot] then
                name = Core.Spells.Name(state.id[slot])
            end
            if not Core.IsSecret(name) and type(name) == "string" then state.shown[slot] = name end
        end
    end
    return state
end

-- Wo liegt jede Fähigkeit jetzt? Ein Makro, das sie zeigt, vor genau diesem Zauber, vor einem anderen Rang; sonst
-- anderswo (state.visible). Setzt item.now und item.elsewhere. → { entries (alle, in Reihenfolge der Listen), byName,
-- have (Zahl der Fähigkeiten, die schon irgendwo liegen) }
function Planner.Locate(lists, slots, state)
    local out = { entries = {}, byName = {}, have = 0 }
    local shown, isMacro, ids, visible = List(state.shown), List(state.isMacro), List(state.id), List(state.visible)
    for _, list in ipairs(List(lists)) do
        for _, item in ipairs(list) do
            local best = 0
            item.now = nil
            for _, slot in ipairs(slots) do
                if shown[slot] == item.name then
                    local score = isMacro[slot] and 3 or (ids[slot] == item.id and 2 or 1)
                    if score > best then item.now, best = slot, score end
                end
            end
            item.elsewhere = item.now == nil and visible[item.name] or nil
            if item.now or item.elsewhere then out.have = out.have + 1 end
            out.entries[#out.entries + 1] = item
            out.byName[item.name] = item
        end
    end
    return out
end

-- Verteilt die Fähigkeiten auf freie Plätze: lists[n] gehört auf Leiste n (gibt es sie nicht: auf die erste), free[n] =
-- Liste ihrer freien Plätze in Reihenfolge (wird verbraucht). Erst jede Liste auf ihre Leiste, dann der Rest auf die
-- anderen. place(item, platz) merkt die Wahl. → ohne Platz
function Planner.Distribute(lists, free, place)
    local count = #lists
    local function Put(list, bar)
        local left = {}
        for _, item in ipairs(list) do
            local slot = free[bar] and table.remove(free[bar], 1)
            if slot then place(item, slot) else left[#left + 1] = item end
        end
        return left
    end
    local left, home = {}, {}
    for index, list in ipairs(lists) do
        home[index] = free[index] and index or 1
        left[index] = Put(list, home[index])
    end
    local rest = {}
    for index, list in ipairs(left) do
        for bar = 1, count do
            if bar ~= home[index] then list = Put(list, bar) end
        end
        for _, item in ipairs(list) do rest[#rest + 1] = item end
    end
    return rest
end

-- Leisten des Auftrags: bars[n] = Plätze | false (ausgeblendet oder von einer eigenen Leiste belegt), lists[n] =
-- gewünschte Fähigkeiten; die geteilte Leiste zuletzt.
local function Bars(spec)
    spec = List(spec)
    local used = List(spec.used)
    local out = { bars = {}, lists = {}, slots = {}, pages = {}, skipped = {}, barOf = {}, indexOf = {} }
    local entries = {}
    for _, entry in ipairs(List(spec.pages)) do entries[#entries + 1] = entry end
    if type(spec.shared) == "table" then entries[#entries + 1] = spec.shared end
    for index, entry in ipairs(entries) do
        local slots = SlotsOf(entry)
        local bar = slots and UsedBy(slots, used)
        if bar then
            out.skipped[#out.skipped + 1] = { page = entry.page, bar = bar }
            slots = nil
        end
        out.bars[index] = slots or false
        out.lists[index] = List(entry.items)
        if slots then
            if entry.page ~= nil then out.pages[#out.pages + 1] = entry.page end
            for place, slot in ipairs(slots) do
                out.slots[#out.slots + 1] = slot
                out.barOf[slot], out.indexOf[slot] = index, place
            end
        end
    end
    out.state = type(spec.state) == "table" and spec.state or Planner.Read(out.slots)
    out.located = type(spec.located) == "table" and spec.located or Planner.Locate(out.lists, out.slots, out.state)
    return out
end

-- Fehlende auf freie Plätze: nichts Vorhandenes wird angefasst.
function Planner.Fill(spec)
    local b = Bars(spec)
    local has = List(b.state.has)
    local free, want, new = {}, {}, 0
    for bar, list in ipairs(b.bars) do
        if list then
            free[bar] = {}
            for _, slot in ipairs(list) do
                if has[slot] then want[slot] = { from = slot } else table.insert(free[bar], slot) end
            end
        end
    end
    local lists = {}
    for index, list in ipairs(b.lists) do
        lists[index] = {}
        for _, item in ipairs(list) do
            item.fillSlot = nil
            if not (item.now or item.elsewhere) then table.insert(lists[index], item) end
        end
    end
    local rest = Planner.Distribute(lists, free, function(item, slot)
        item.fillSlot = slot
        want[slot] = { spell = item.id }
        new = new + 1
    end)
    return { mode = "fill", pages = b.pages, slots = b.slots, want = want, new = new, moved = 0, dropped = {},
        noRoom = rest, skipped = b.skipped, same = new == 0 }
end

-- Nach der gewünschten Reihenfolge ordnen: Vorhandenes tauscht seinen Platz, Übriges rückt auf freie Plätze.
function Planner.Arrange(spec)
    local b = Bars(spec)
    local state, keep = b.state, List(List(spec).keep)
    local has, fixed, shown, isMacro, ids = List(state.has), List(state.fixed), List(state.shown), List(state.isMacro),
        List(state.id)
    local free, want, used = {}, {}, {}
    local new, moved, dropped = 0, 0, {}
    local function Stays(slot) return fixed[slot] or (has[slot] and keep[slot]) or false end
    for bar, list in ipairs(b.bars) do
        if list then
            free[bar] = {}
            for _, slot in ipairs(list) do
                if Stays(slot) then want[slot] = { from = slot } else table.insert(free[bar], slot) end
            end
        end
    end
    local lists = {}
    for index, list in ipairs(b.lists) do      -- liegt sie auf einem festen Platz, bleibt sie dort
        lists[index] = {}
        for _, item in ipairs(list) do
            item.slot = nil
            if item.now and Stays(item.now) then item.slot = item.now else table.insert(lists[index], item) end
        end
    end
    local rest = Planner.Distribute(lists, free, function(item, slot)
        item.slot = slot
        if item.now then
            want[slot], used[item.now] = { from = item.now }, true
            if item.now ~= slot then moved = moved + 1 end
        else
            want[slot] = { spell = item.id }
            new = new + 1
        end
    end)
    -- Übriges: bleibt, wo es liegt, sonst der nächste freie Platz derselben, dann der anderen Leisten; genau derselbe
    -- Zauber noch einmal zuletzt (andere Ränge sind kein Doppel)
    local homeless, twice = {}, {}
    for _, slot in ipairs(b.slots) do
        if has[slot] and not Stays(slot) and not used[slot] then
            local item = b.located.byName[shown[slot] or ""]
            if want[slot] == nil then
                want[slot] = { from = slot }
            elseif item and not isMacro[slot] and ids[slot] == item.id then
                twice[#twice + 1] = slot
            else
                homeless[#homeless + 1] = slot
            end
        end
    end
    for _, slot in ipairs(twice) do homeless[#homeless + 1] = slot end
    for _, slot in ipairs(homeless) do
        local found
        local order = { b.barOf[slot] }
        for bar = 1, #b.bars do
            if bar ~= b.barOf[slot] then order[#order + 1] = bar end
        end
        for _, bar in ipairs(order) do
            for _, other in ipairs(b.bars[bar] or {}) do
                if not found and want[other] == nil then found = other end
            end
        end
        if found then
            want[found] = { from = slot }
            moved = moved + 1
        else
            dropped[#dropped + 1] = slot
        end
    end
    return { mode = "arrange", pages = b.pages, slots = b.slots, want = want, new = new, moved = moved,
        dropped = dropped, noRoom = rest, skipped = b.skipped, same = new == 0 and moved == 0 and #dropped == 0 }
end

function Planner.Plan(spec)
    local mode = type(spec) == "table" and spec.mode or nil
    if mode == "replace" then return Planner.Replace(spec) end
    if mode == "fill" then return Planner.Fill(spec) end
    if mode == "arrange" then return Planner.Arrange(spec) end
    return nil
end
