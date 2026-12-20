local ADDON, ns = ...
local L = ns.L
local Core = ezCore

--[[
    Leisten-Layouts je Talentbaum, Rotation, Klasse und Volk (Wunsch des Nutzers vom 14.12.2026, wörtlich:
    „verschiedene Leisten-Layouts (aktionsleisten) je talentbaum/rotation/klasse/rasse“; Recherche und Teile T0–T6 im
    Plan der Runde 3). Antworten des Nutzers vom 14./15.12.2026: Wechsel als Hinweis mit Knopf; Belegung „Rotation +
    Klassenzauber“ (zuerst die Rotation samt Gestalt- und Haltungsseiten – die übrigen Klassenzauber nach Art folgen,
    sobald ezCore jede Fähigkeit einordnet); Vorhandenes: Seiten leeren und neu belegen, vorher automatisch gesichert, mit
    Knopf „Wiederherstellen“; fester Volksplatz; nur die Belegung, nie Lage oder Größe von Blizzards Leisten; Zauber, die
    Blizzard von selbst ablegt, erkennen und anbieten; neuen Twinks einmal einen Hinweis.

    Ein Leisten-Layout wird nicht gespeichert, sondern bei Bedarf neu gerechnet (Ränge und Build gelten so immer;
    Leitlinie 12). Schichten:
      1 Klasse     welche Gestalt bzw. Haltung welche Seite hat – aus den Client-Tabellen (Core.ClientData.FormSpell,
                   SpellShapeshiftForm.BonusActionBar; Seite = 6 + Wert, 0 = keine eigene Seite → Hauptleiste)
      2 Rotation   die in ezCombat gewählte Rotation (ezCore.API("ezCombat")), dazu die übrigen Rotationen desselben
                   Talentbaums mit eigener Gestaltseite (Druide: Katze auf Seite 7, Bär auf Seite 9). Je Rotation:
                   Kampf auf die Seite ihrer Gestalt im Kampf (Schritt „form“, sonst Seite 1), Einstieg mit
                   Verstohlenheit auf die Verstohlenheitsseite (Schurke: Seite 7), anderer Einstieg auf die Seite der
                   Gestalt vor dem Kampf (Furor: Kampfhaltung), Abklingzeiten, Fläche, Situatives und Vorbereitung auf
                   Blizzards Aktionsleiste 2 (Seite 6; alle Haltungen teilen sie). Ist Leiste 2 aus, kommt das auf die
                   Seite der Rotation. Nur Gelerntes (höchster Rang), Eingeschaltetes und was zur Stufe passt; die
                   Gestalt-Schritte selbst nicht (dafür hat Blizzard die Haltungsleiste).
      3 Volk       ein fester Volksplatz: die Volksfähigkeiten des Charakters (ezCombats Liste RACIAL, Volk laut
                   Client-Tabelle) auf den letzten Plätzen der geteilten Leiste (ohne Leiste 2: am Ende jeder Seite)
      4 übrige Klassenzauber nach Art und Gebrauchsgüter auf Blizzards Aktionsleisten 3–5, Überlauf auf 6–8 (seit dem
                   19.12.2026, Layout345.lua; Schalter „Auch Leisten 3–5 belegen“ – aus: nur die Schichten 1–3)

    Ablegen („Seiten leeren, neu belegen“): Vor dem Ablegen sichert Core.BarSteps die Zielseiten; was dort lag und im
    Layout keinen Platz hat, geht von der Leiste (die Rückfrage nennt es), „Wiederherstellen“ legt alles genau zurück.
    Was „Wiederherstellen“ nicht genau zurücklegen könnte (Begleiterzauber, nicht gelernte Zauber, gleichnamige Makros,
    Reittiere, Sets, Unbekanntes – Core.BarProfiles.Movable, dieselbe Regel wie in ezCombats Leisten), bleibt liegen; die
    Rückfrage nennt es eigens. Was schon auf diesen Seiten liegt (derselbe Zauber in diesem Rang), wandert nur
    (Core.BarProfiles.Rearrange). Gesperrte Plätze zählen als unbekannt und bleiben, wie sie sind (Leitlinie 6). Seiten,
    die eine ezBars-Leiste zeigt, bleiben unberührt.

    Wechsel (Hinweis mit Knopf, nie von selbst): nach einem Wechsel der Talentgruppe, des Hauptbaums oder der Rotation in
    ezCombat (ezCores Nachricht EZCOMBAT_ROTATION_CHANGED) fragt ezBars, ob es die Leisten wechseln soll – je Talentgruppe wählbar:
    Leisten-Layout, ein Leisten-Profil oder nichts. Derselbe Stand (Rotation und Belegung) wird nur einmal angeboten
    (gemerkt erst, wenn die Rückfrage wirklich kam). Legt Blizzard neu gelernte Zauber ab, bietet ezBars „Einordnen“ nur
    an, wenn einer davon im Layout steht; die übrigen bleiben, wo Blizzard sie hingelegt hat. Dazu die Leer-Erkennung:
    Sind nach dem Einloggen oder einem Wechsel der Talentgruppe fast alle Plätze leer, die vorher belegt waren, bietet
    ezBars den gesicherten Stand an (je Talentgruppe gemerkt, ezBarsDB.chars[…].barSnap); solange diese Rückfrage offen
    ist, warten die übrigen Angebote. Neue Twinks (beim ersten Mal unter Stufe TWINK_LEVEL) bekommen einmal den Hinweis,
    sobald ihr Layout etwas zu legen hat (geprüft beim Einloggen, bei jeder Stufe, bei neu gelernten und von Blizzard
    abgelegten Zaubern).

    Taint (Leitlinie 5): PickupAction, PlaceAction, PickupSpell nur über Core.BarProfiles, nur außerhalb des Kampfes und
    nie mit etwas am Mauszeiger; geprüft vor jeder Rückfrage und nach jedem „Ja“. Im Kampf wartet ein Angebot bis danach
    (ns.AfterCombat), nichts wird still nachgeholt. Rückfragen über Blizzards StaticPopup (Core.Confirm), kein eigenes
    Fenster (Leitlinie 1). Blizzards Bearbeitungsmodus und seine Layouts bleiben unberührt.

    Gespeichert je Charakter (ezBarsDB.chars[charKey]): layoutFor[Gruppe] = "layout" | "off" | "profile:<Name>",
    layoutSeen[Gruppe] = zuletzt angebotener Stand, barSnap[Gruppe] = { time, count, slots }, layoutNew (beim ersten Mal
    unter TWINK_LEVEL), layoutTwinkDone.
]]

local Layout = {}
ns.Layout = Layout

local AS, BP = Core.ActionSlots, Core.BarProfiles

Layout.MAIN_PAGE = 1
Layout.SHARED_PAGE = 6              -- Blizzards Aktionsleiste 2 (ActionSlots.BLIZZARD_PAGES)
Layout.RACE_SLOTS = 3               -- so viele Volksfähigkeiten höchstens auf dem Volksplatz
Layout.SHARED = { cooldown = true, aoe = true, situational = true, prep = true }
Layout.SETTLE = 2                   -- Sekunden nach einem Wechsel, bis Zauber, Talente und Leisten stehen
Layout.SNAP_DELAY = 10              -- Leer-Erkennung: so lange nach der letzten Änderung den Stand merken
Layout.EMPTY_MIN = 12               -- Leer-Erkennung: vorher mindestens so viele Plätze belegt …
Layout.EMPTY_SHARE = 0.25           -- … und jetzt höchstens dieser Anteil davon
Layout.TWINK_LEVEL = 10             -- beim ersten Mal unter dieser Stufe: ein neuer Twink
Layout.TWINK_MIN = 3                -- Hinweis für Twinks erst, wenn das Layout so viele Fähigkeiten legt
Layout.SHOW_NAMES = 8               -- so viele Namen je Zeile in Rückfrage und Vorschau
Layout.MODES = { "layout", "off" }  -- dazu "profile:<Name>"

local function Num(value) return Core.Num(value) end

---------------------------------------------------------------------------
-- Quellen: ezCombat (Rotationen), Client-Tabellen (Gestaltseiten)
---------------------------------------------------------------------------

function Layout.Combat()
    local api = Core.API and Core.API("ezCombat")
    if type(api) ~= "table" then return nil end
    for _, name in ipairs({ "Sections", "SelectedRotation", "Rotations" }) do
        if type(api[name]) ~= "function" then return nil end
    end
    return api
end

local function Call(fn, ...)
    local ok, a, b = pcall(fn, ...)
    if not ok then return nil end
    return a, b
end

-- Seite einer Gestalt laut Client: 7–10, 0 = Gestalt ohne eigene Seite (die Hauptleiste bleibt), nil = keine Gestalt
function Layout.FormPage(id)
    local CD = Core.ClientData
    local info = CD and CD.FormSpell and CD.FormSpell(id)
    if type(info) ~= "table" then return nil end
    local page = Num(info.page)
    if page and page >= 7 and page <= 10 then return page end
    return 0
end

local function Known(id) return BP.BestKnownSpell(id) end

local function SpellName(id)
    local name = Core.Spells.Name(id)
    if Core.IsSecret(name) or type(name) ~= "string" or name == "" then return nil end
    return name
end
Layout.Known, Layout.SpellName = Known, SpellName   -- auch für Layout345.lua

-- Seiten einer Rotation aus ihren Schritten (Abschnitte von ezCombat): combat (Seite im Kampf), pull (Einstieg vor dem
-- Kampf in einer anderen Gestalt, sonst nil), stealth (Verstohlenheitsseite, sonst nil), hasForm (die Rotation gilt in
-- einer Gestalt), usable (eine ihrer Gestalten ist gelernt oder sie braucht keine).
function Layout.RotationPages(sections)
    local prepare, combat, stealth, hasForm = nil, nil, nil, false
    for _, section in ipairs(type(sections) == "table" and sections or {}) do
        for _, step in ipairs(type(section.steps) == "table" and section.steps or {}) do
            local page = type(step.id) == "number" and Layout.FormPage(step.id) or nil
            if step.when == "form" and page then
                hasForm = true
                if Known(step.id) then
                    if step.kind == "prepare" then prepare = prepare or page else combat = combat or page end
                end
            elseif step.when == "stealth" and page and page > 0 and Known(step.id) then
                stealth = stealth or page
            end
        end
    end
    local function Main(page) return (page == nil or page == 0) and Layout.MAIN_PAGE or page end
    local combatPage = Main(combat or prepare)
    local pull = prepare and Main(prepare) or nil
    if pull == combatPage then pull = nil end
    return { combat = combatPage, pull = pull, stealth = stealth, hasForm = hasForm,
        usable = not hasForm or (combat or prepare) ~= nil }
end

---------------------------------------------------------------------------
-- Inhalt (Schichten 1–3)
---------------------------------------------------------------------------

-- Liste mit Namen einmal (Ränge desselben Zaubers zählen einmal).
local function NewList()
    return { items = {}, names = {} }
end

local function AddTo(list, item)
    local key = item.name or ("#" .. tostring(item.id))
    if list.names[key] then return false end
    list.names[key] = true
    list.items[#list.items + 1] = item
    return true
end

-- Abschnitte in der Reihenfolge der Leisten: erst der Kampf, dann der Einstieg (wie ezCombats Leiste 1), dann der Rest
-- in ezCombats Reihenfolge.
Layout.FIRST = { "combat", "opener" }
function Layout.Ordered(sections)
    local out, used = {}, {}
    for _, key in ipairs(Layout.FIRST) do
        for _, section in ipairs(sections) do
            if section.key == key and not used[section] then
                used[section] = true
                out[#out + 1] = section
            end
        end
    end
    for _, section in ipairs(sections) do
        if not used[section] then out[#out + 1] = section end
    end
    return out
end

-- Das Layout zur Rotation key (ohne: die in ezCombat gewählte). → layout | nil, Grund (Text)
-- layout = { rotation = { key, name, tree }, rotations = { { key, name, page } }, order = { Seite … }, pages = { [Seite] =
--   { Fähigkeit … } }, shared = { … }, racial = { … }, sharedShown, unlearned, who }; Fähigkeit = { id, name, section,
--   home (Seite ihrer Rotation) }
function Layout.Build(key)
    local api = Layout.Combat()
    if not api then return nil, L.LAYOUT_NO_COMBAT end
    local all = Call(api.Rotations)
    all = type(all) == "table" and all or {}
    local selected
    if key ~= nil then
        for _, rotation in ipairs(all) do
            if type(rotation) == "table" and rotation.key == key then selected = rotation end
        end
    else
        selected = Call(api.SelectedRotation)
    end
    if type(selected) ~= "table" or selected.key == nil then return nil, L.LAYOUT_NO_ROTATION end

    local layout = { rotation = { key = selected.key, name = selected.name or tostring(selected.key), tree = selected.tree },
        rotations = {}, order = {}, pages = {}, shared = {}, racial = {}, unlearned = 0,
        sharedShown = AS.BarShown(Layout.SHARED_PAGE) == true,
        who = Core.WhoHandlesInfo and Core.WhoHandlesInfo("actionBars") or nil }

    -- die gewählte Rotation, dazu die übrigen desselben Baums mit eigener Gestaltseite
    local list = { selected }
    for _, other in ipairs(all) do
        if type(other) == "table" and other.key ~= selected.key and selected.tree ~= nil and other.tree == selected.tree
            and not other.computed and not other.own
            and (other.leveling == nil or selected.leveling == nil or other.leveling == selected.leveling) then
            list[#list + 1] = other
        end
    end

    local pageLists, shared, racial, missing = {}, NewList(), NewList(), {}
    local function PageList(page)
        if not pageLists[page] then
            pageLists[page] = NewList()
            layout.order[#layout.order + 1] = page
        end
        return pageLists[page]
    end
    local taken = {}
    for index, rotation in ipairs(list) do
        local sections = Call(api.Sections, rotation.key)
        sections = type(sections) == "table" and sections or {}
        local pages = Layout.RotationPages(sections)
        local use = index == 1 or (pages.hasForm and pages.usable and not taken[pages.combat])
        if use then
            taken[pages.combat] = true
            layout.rotations[#layout.rotations + 1] = { key = rotation.key, name = rotation.name, page = pages.combat }
            PageList(pages.combat)
            for _, section in ipairs(Layout.Ordered(sections)) do
                for _, step in ipairs(type(section.steps) == "table" and section.steps or {}) do
                    if type(step.id) == "number" and step.enabled ~= false and step.applies ~= false and step.when ~= "form" then
                        local id = Known(step.id)
                        local name = SpellName(id or step.id) or (type(step.name) == "string" and step.name or nil)
                        if not id then
                            if not step.race and name then missing[name] = true end
                        elseif step.race and not step.raceClass then
                            AddTo(racial, { id = id, name = name, section = "racial", home = pages.combat })
                        else
                            local item = { id = id, name = name, section = section.key, home = pages.combat }
                            if section.key == "combat" then
                                AddTo(PageList(pages.combat), item)
                            elseif section.key == "opener" then
                                local page = (step.stealth and pages.stealth) or pages.pull or pages.combat
                                AddTo(PageList(page), item)
                            else
                                AddTo(shared, item)
                            end
                        end
                    end
                end
            end
        end
    end
    -- auf einer Seite schon: nicht noch einmal auf der geteilten Leiste
    local onPage = {}
    for _, page in ipairs(layout.order) do
        for name in pairs(pageLists[page].names) do onPage[name] = true end
    end
    for _, item in ipairs(shared.items) do
        if not onPage[item.name or ("#" .. tostring(item.id))] then layout.shared[#layout.shared + 1] = item end
    end
    for _, page in ipairs(layout.order) do layout.pages[page] = pageLists[page].items end
    layout.racial = racial.items
    local seen = {}
    for _, page in ipairs(layout.order) do for name in pairs(pageLists[page].names) do seen[name] = true end end
    for _, item in ipairs(layout.shared) do seen[item.name or ""] = true end
    for name in pairs(missing) do
        if not seen[name] then layout.unlearned = layout.unlearned + 1 end
    end
    -- Schicht 4: Leisten 3–5 (Layout345.lua); mit ausgeschaltetem Schalter fehlt das Feld, alles Weitere ist wie vorher
    if Layout.ExtraOn and Layout.ExtraOn() then layout.extra = Layout.Extras(layout) end
    return layout
end

---------------------------------------------------------------------------
-- Plan: was kommt auf welchen Platz (nur lesen)
---------------------------------------------------------------------------

-- Was auf einem Platz liegt, als Text zum Vergleichen; leer "", gesperrt "?".
function Layout.SlotKey(slot)
    local info = AS.Info(slot)
    if info then
        if info.kind == "macro" and info.text then return "macro:" .. info.text end
        return tostring(info.kind) .. ":" .. tostring(info.id)
    end
    return AS.Has(slot) and "?" or ""
end

-- Kurze Prüfsumme eines Texts (für gemerkte Stände; nur zum Vergleichen)
function Layout.Hash(text)
    local h = 5381
    for i = 1, #text do h = (h * 33 + text:byte(i)) % 2147483647 end
    return string.format("%08x", h)
end

function Layout.Stamp(plan)
    local parts = {}
    for _, slot in ipairs(plan.slots) do
        local want = plan.want[slot]
        parts[#parts + 1] = slot .. "=" .. Layout.SlotKey(slot) .. ">"
            .. tostring(want and (want.from or (want.macro and ("m" .. tostring(want.macro))) or ("s" .. tostring(want.spell))))
    end
    return Layout.Hash(table.concat(parts, "|"))
end

-- Name dessen, was auf einem Platz liegt (Rückfrage, Vorschau)
function Layout.SlotName(slot)
    local data = BP.CaptureSlot(slot)
    local name = Core.BarSteps.DataName(data) or AS.Text(slot)
    if data and data.kind == "macro" and name then return L.LAYOUT_MACRO:format(name) end
    return name or L.LAYOUT_SOMETHING
end

-- Der Plan kommt aus ezCores gemeinsamem Planer (Core.BarPlanner, Art "replace": Zielseiten leeren und neu belegen);
-- hier steht nur, was ezBars dazu weiß: Seiten und Fähigkeiten des Layouts, Blizzards Aktionsleiste 2, der Volksplatz und
-- die Plätze der eigenen Leisten.
-- plan = { layout, pages = { Seite … } (Zielseiten), slots = { Platz … }, want = { [Platz] = { from } | { spell } },
--   placed = { [Platz] = Fähigkeit }, race = { Platz … }, noRoom = { Fähigkeit … }, dropped = { Platz … }, fixed = {
--   Platz … } (bleibt liegen: käme beim Wiederherstellen nicht genau zurück, BP.Movable), held = { Platz … } (opts.keep),
--   skipped = { { page, bar } }, locked = Zahl, count, new, moved, kept, same }
-- opts.keep = { [Platz] = true }: diese Plätze bleiben, wie sie sind (von Blizzard abgelegte Zauber außerhalb des Layouts).
function Layout.Plan(layout, opts)
    local pages = {}
    for _, page in ipairs(layout.order) do pages[#pages + 1] = { page = page, items = layout.pages[page] } end
    local spec = {
        mode = "replace",
        pages = pages,
        -- Blizzards Aktionsleiste 2 nur, solange sie eingeblendet ist; sonst kommt ihr Teil auf die Seite der Rotation
        shared = { page = layout.sharedShown and Layout.SHARED_PAGE or nil, items = layout.shared },
        tail = { items = layout.racial, max = Layout.RACE_SLOTS },      -- fester Volksplatz
        used = ns.Slots and ns.Slots.UsedSlots and ns.Slots.UsedSlots() or {},
        keep = type(opts) == "table" and type(opts.keep) == "table" and opts.keep or nil,
    }
    -- Leisten 3–5 und ihr Überlauf auf 6–8 (Layout345.lua) – nur, wenn Layout.Build sie eingeplant hat
    if layout.extra then Layout.ExtraSpec(spec, layout) end
    local plan = Core.BarPlanner.Plan(spec)
    plan.layout = layout
    plan.race = plan.tail
    return plan
end

---------------------------------------------------------------------------
-- Texte: Rückfrage und Vorschau
---------------------------------------------------------------------------

local function Join(names)
    local shown = {}
    for i = 1, math.min(#names, Layout.SHOW_NAMES) do shown[i] = names[i] end
    local text = table.concat(shown, ", ")
    if #names > Layout.SHOW_NAMES then text = text .. " " .. Core.More(#names - Layout.SHOW_NAMES, true) end
    return text
end

local function ItemNames(list)
    local out = {}
    for _, item in ipairs(list) do out[#out + 1] = item.name or L.LAYOUT_SOMETHING end
    return out
end
Layout.Join = Join   -- auch für Layout345.lua

function Layout.PageName(page)
    if page == Layout.MAIN_PAGE then return L.LAYOUT_PAGE_MAIN end
    return ns.Slots.PageLabel(page)
end

-- Zeilen je Zielseite: „Gestalt-/Haltungsleiste 1 (Katzengestalt): 9 – Krallenhieb, …“; mit den Leisten 3–5 danach je
-- Leiste, was kommt und was geht, und der Überlauf (Layout.ExtraPageLines). full: dort alle Namen statt der ersten.
function Layout.PageLines(plan, full)
    local lines = {}
    local extraPages = plan.bars and Layout.ExtraPages(plan) or {}
    for _, page in ipairs(plan.pages) do
        local names = {}
        for _, slot in ipairs(extraPages[page] and {} or AS.SlotsOfPage(page)) do
            local item = plan.placed[slot]
            if item and item.section ~= "racial" then names[#names + 1] = item.name or L.LAYOUT_SOMETHING end
        end
        if #names > 0 then lines[#lines + 1] = L.LAYOUT_LINE_PAGE:format(Layout.PageName(page), #names, Join(names)) end
    end
    if #plan.race > 0 then
        local names = {}
        local seen = {}
        for _, slot in ipairs(plan.race) do
            local name = plan.placed[slot].name or L.LAYOUT_SOMETHING
            if not seen[name] then
                seen[name] = true
                names[#names + 1] = name
            end
        end
        lines[#lines + 1] = L.LAYOUT_LINE_RACE:format(Join(names))
    end
    if plan.bars then
        for _, line in ipairs(Layout.ExtraPageLines(plan, full)) do lines[#lines + 1] = line end
    end
    return lines
end

local function SlotNames(slots)
    local names = {}
    for _, slot in ipairs(slots or {}) do names[#names + 1] = Layout.SlotName(slot) end
    return names
end

function Layout.ExtraLines(plan, full)
    local lines = {}
    -- was von den Leisten 3–5 und vom Überlauf geht, steht bei der Leiste (Layout.ExtraPageLines)
    local dropped = plan.dropped
    if plan.bars then
        local extraPages = Layout.ExtraPages(plan)
        dropped = {}
        for _, slot in ipairs(plan.dropped) do
            if not extraPages[AS.PageOf(slot)] then dropped[#dropped + 1] = slot end
        end
    end
    if #dropped > 0 then
        lines[#lines + 1] = L.LAYOUT_LINE_DROPPED:format(#dropped, Join(SlotNames(dropped)))
    end
    if #plan.fixed > 0 then
        lines[#lines + 1] = L.LAYOUT_LINE_FIXED:format(#plan.fixed, Join(SlotNames(plan.fixed)))
    end
    if #plan.held > 0 then lines[#lines + 1] = L.LAYOUT_LINE_HELD:format(Join(SlotNames(plan.held))) end
    if #plan.noRoom > 0 then lines[#lines + 1] = L.LAYOUT_LINE_NO_ROOM:format(Join(ItemNames(plan.noRoom))) end
    if plan.layout.unlearned > 0 then lines[#lines + 1] = L.LAYOUT_LINE_UNLEARNED:format(plan.layout.unlearned) end
    for _, entry in ipairs(plan.skipped) do
        lines[#lines + 1] = L.LAYOUT_LINE_SKIPPED:format(Layout.PageName(entry.page), ns.BarName(entry.bar))
    end
    if plan.locked > 0 then lines[#lines + 1] = L.LAYOUT_LINE_LOCKED:format(plan.locked) end
    if not plan.layout.sharedShown then lines[#lines + 1] = L.LAYOUT_LINE_NO_BAR2 end
    if plan.layout.who then lines[#lines + 1] = L.LAYOUT_LINE_OTHER:format(plan.layout.who) end
    if plan.bars then
        for _, line in ipairs(Layout.ExtraNoteLines(plan, full)) do lines[#lines + 1] = line end
    end
    return lines
end

function Layout.Title(layout)
    local others = {}
    for index, entry in ipairs(layout.rotations) do
        if index > 1 then others[#others + 1] = entry.name or tostring(entry.key) end
    end
    if #others > 0 then return L.LAYOUT_TITLE_MORE:format(layout.rotation.name, table.concat(others, ", ")) end
    return L.LAYOUT_TITLE:format(layout.rotation.name)
end

-- Vorschau im Chat (Knopf „Zeigen“, /ezbars layout). → true, wenn es ein Layout gibt
function Layout.Show(key)
    local layout, why = Layout.Build(key)
    if not layout then ns.Print(why) return false end
    local plan = Layout.Plan(layout)
    ns.Print(Layout.Title(layout))
    for _, line in ipairs(Layout.PageLines(plan, true)) do ns.Print("  " .. line) end
    for _, line in ipairs(Layout.ExtraLines(plan, true)) do ns.Print("  " .. line) end
    if plan.same then ns.Print("  " .. L.LAYOUT_SAME) end
    return true
end

---------------------------------------------------------------------------
-- Ablegen, Wiederherstellen, als Profil sichern
---------------------------------------------------------------------------

-- Kampf oder etwas am Mauszeiger: Hinweis. → true, wenn es gerade nicht geht
function Layout.Blocked()
    if Core.InCombat() then
        Core.CombatNotice(ns, L.LAYOUT_WHAT)
        return true
    end
    if type(GetCursorInfo) == "function" and GetCursorInfo() ~= nil then
        ns.Print(L.LAYOUT_CURSOR)
        return true
    end
    return false
end

-- Merkt den angebotenen bzw. abgelegten Stand der aktiven Talentgruppe (derselbe Stand wird nicht erneut angeboten).
function Layout.SeenKey(layout, plan)
    return tostring(layout.rotation.key) .. "|" .. Layout.Stamp(plan)
end

local function Char() return ns.Char and ns.Char() or nil end

local function SeenTable()
    local char = Char()
    if not char then return nil end
    char.layoutSeen = type(char.layoutSeen) == "table" and char.layoutSeen or {}
    return char.layoutSeen
end

local function Group() return Core.Talents.SpecGroup() end

-- Legt den Plan ab (ohne Rückfrage, nur außerhalb des Kampfes): sichert vorher, legt dann ab. → true, wenn abgelegt
function Layout.Run(plan)
    if Layout.Blocked() then return false end
    -- Gebrauchsgüter: fehlende Ein-Klick-Makros legt ezMacro erst jetzt an – nach der Rückfrage, außerhalb des Kampfes
    -- und ohne etwas am Mauszeiger (beides prüft Layout.Blocked, wie Rearrange danach)
    local made, failures, static = 0, {}, {}
    if plan.bars then
        local _
        made, _, failures, static = Layout.MakeGoods(plan)
    end
    local Steps = Core.BarSteps
    local step = Steps.Push(plan.slots, { owner = ADDON, name = L.LAYOUT_STEP:format(plan.layout.rotation.name) })
    local moved, placed, removed, missing = BP.Rearrange(plan.slots, plan.want, { owner = ADDON })
    if not moved then
        if step then Steps.Drop(step) end
        ns.Print(L.LAYOUT_CHANGED)
        return false
    end
    if step then
        if moved + placed + removed > 0 then Steps.Done(step) else Steps.Drop(step) end
    end
    ns.Print(L.LAYOUT_DONE:format(placed, moved, removed))
    if made > #static then ns.Print(L.LAYOUT_GOODS_MADE:format(made - #static)) end
    if #static > 0 then ns.Print(L.LAYOUT_GOODS_STATIC:format(#static, Join(static))) end
    for _, failure in ipairs(failures) do ns.Print(L.LAYOUT_GOODS_FAILED:format(failure.name, failure.why)) end
    if missing > 0 then ns.Print(L.LAYOUT_MISSING:format(missing)) end
    local seen = SeenTable()
    if seen then
        local fresh = Layout.Build(plan.layout.rotation.key)
        if fresh then seen[Group()] = Layout.SeenKey(fresh, Layout.Plan(fresh)) end
    end
    if ns.RefreshLayoutControls then ns.RefreshLayoutControls() end
    return true
end

-- Rückfrage mit dem Plan, „Ja“ legt ab. reason: erste Zeile (Anlass); opts.accept: Text des Knopfs, opts.key: Rotation,
-- opts.keep: Plätze, die liegen bleiben (Layout.Plan). → true, wenn gefragt wurde
function Layout.Ask(reason, opts)
    opts = opts or {}
    if Layout.Blocked() then return false end
    local layout, why = Layout.Build(opts.key)
    if not layout then
        ns.Print(why)
        return false
    end
    local plan = Layout.Plan(layout, opts)
    if plan.count == 0 then
        ns.Print(L.LAYOUT_EMPTY)
        return false
    end
    if plan.same then
        ns.Print(L.LAYOUT_SAME)
        return false
    end
    local lines = {}
    if reason then lines[#lines + 1] = reason end
    lines[#lines + 1] = L.LAYOUT_ASK:format(Layout.Title(layout))
    for _, line in ipairs(Layout.PageLines(plan)) do lines[#lines + 1] = line end
    for _, line in ipairs(Layout.ExtraLines(plan)) do lines[#lines + 1] = line end
    lines[#lines + 1] = L.LAYOUT_ASK_BACKUP
    local asked = Layout.Stamp(plan)
    Core.Confirm(table.concat(lines, "\n"), function()
        if Layout.Blocked() then return end
        local now = Layout.Build(opts.key)
        local fresh = now and Layout.Plan(now, opts)
        if not fresh or Layout.Stamp(fresh) ~= asked then
            ns.Print(L.LAYOUT_CHANGED)
            return
        end
        Layout.Run(fresh)
    end, { accept = opts.accept or L.LAYOUT_APPLY_BUTTON, owner = ADDON })
    return true
end

function Layout.Apply(key) return Layout.Ask(nil, { key = key }) end

-- Der zuletzt gesicherte Stand (Core.BarSteps, aktive Talentgruppe) | nil
function Layout.RestoreInfo() return Core.BarSteps.Last() end

-- Wortlaut von ezBars für ezCores gemeinsame Rückfrage (Core.BarSteps.AskRestore, RestoreText)
function Layout.RestoreTexts()
    return { none = L.RESTORE_NONE, step = L.RESTORE_STEP, ask = L.RESTORE_ASK, own = L.RESTORE_ASK_OWN,
        last = L.RESTORE_ASK_LAST, button = L.RESTORE_BUTTON, done = L.RESTORE_DONE, missing = L.RESTORE_MISSING,
        changed = L.LAYOUT_CHANGED, something = L.LAYOUT_SOMETHING }
end

function Layout.StepText(step) return Core.BarSteps.RestoreText(step, Layout.RestoreTexts()) end

-- „Wiederherstellen“: den zuletzt gesicherten Stand zurücklegen, nach einer Rückfrage – ezCores gemeinsame Rückfrage
-- (Core.BarSteps.AskRestore, dieselbe wie in ezMacros Werkzeug „Leisten-Profile“). → true, wenn gefragt wurde
function Layout.Restore()
    return (Core.BarSteps.AskRestore({
        owner = ADDON,
        texts = Layout.RestoreTexts(),
        print = ns.Print,
        blocked = function() return Layout.Blocked() end,
        join = Join,
        onDone = function()
            if ns.RefreshLayoutControls then ns.RefreshLayoutControls() end
        end,
    }))
end

-- Den jetzigen Stand aller Leisten als Leisten-Profil sichern (ezCores Dienst; mit Tasten wie jedes volle Profil).
function Layout.SaveProfile()
    local info = Core.CharInfo and Core.CharInfo(Core.charKey) or nil
    local who = type(info) == "table" and type(info.name) == "string" and info.name or (Core.charKey or "?")
    local default = L.LAYOUT_SAVE_DEFAULT:format(who, Group())
    return Core.AskText(L.LAYOUT_SAVE_ASK, default, function(name)
        if type(name) ~= "string" or Core.Trim(name) == "" then return end
        BP.Save(name, { owner = ADDON })
        if ns.RefreshLayoutControls then ns.RefreshLayoutControls() end
    end) ~= nil
end

---------------------------------------------------------------------------
-- Zuordnung je Talentgruppe: Leisten-Layout, ein Leisten-Profil oder nichts
---------------------------------------------------------------------------

function Layout.Mode(group)
    local char = Char()
    local map = char and type(char.layoutFor) == "table" and char.layoutFor or nil
    local value = map and map[group]
    if type(value) ~= "string" or Core.IsSecret(value) then return "layout" end
    if value == "off" or value == "layout" then return value end
    local name = value:match("^profile:(.+)$")
    if name and BP.Get(name) then return value end
    return "layout"
end

function Layout.SetMode(group, value)
    local char = Char()
    if not char or type(value) ~= "string" then return false end
    char.layoutFor = type(char.layoutFor) == "table" and char.layoutFor or {}
    char.layoutFor[group] = value
    if char.layoutSeen then char.layoutSeen[group] = nil end
    return true
end

function Layout.ModeValues()
    local list = { { "layout", L.LAYOUT_MODE_LAYOUT }, { "off", L.LAYOUT_MODE_OFF } }
    for _, name in ipairs(BP.Names()) do list[#list + 1] = { "profile:" .. name, L.LAYOUT_MODE_PROFILE:format(name) } end
    return list
end

---------------------------------------------------------------------------
-- Angebote: Wechsel, neu abgelegte Zauber, neue Twinks, leere Leisten
---------------------------------------------------------------------------

local queued, scheduled = {}, false
local pushed = {}
local lastMain = {}
Layout.snapHold = true      -- bis zur ersten Leer-Prüfung nach dem Einloggen bzw. dem Wechsel: keinen Stand merken
Layout.emptyWait = false    -- die Leer-Rückfrage ist offen oder kommt wieder (Layout.CheckEmpty)

-- Vormerken; ein Angebot kommt SETTLE Sekunden nach dem letzten Anlass (im Kampf gleich danach).
function Layout.Queue(kind)
    queued[kind] = true
    if scheduled then return end
    scheduled = true
    C_Timer.After(Layout.SETTLE, function()
        scheduled = false
        ns.AfterCombat(Layout.RunQueued, "layoutOffer")
    end)
end

function Layout.Queued() return queued end

local REASONS = { group = "LAYOUT_REASON_GROUP", tree = "LAYOUT_REASON_TREE", rotation = "LAYOUT_REASON_ROTATION" }

-- Zeigt Blizzards Rückfrage gerade eine Frage über Core.Confirm (Dialog EZCORE_CONFIRM)? Nur gelesen über Blizzards
-- StaticPopup_Visible; ohne die Funktion: nein.
function Layout.ConfirmShown()
    local visible = rawget(_G, "StaticPopup_Visible")
    if type(visible) ~= "function" then return false end
    local ok, dialog = pcall(visible, "EZCORE_CONFIRM")
    return ok and dialog ~= nil and dialog ~= false
end

function Layout.RunQueued()
    if Core.InCombat() then
        ns.AfterCombat(Layout.RunQueued, "layoutOffer")
        return
    end
    -- Die Leer-Rückfrage ist offen oder wartet, bis eine andere Rückfrage beantwortet ist: Die Angebote warten mit (sie
    -- würden die Frage ersetzen) und werden alle SETTLE Sekunden neu geprüft. Nach einem Wechsel der Talentgruppe gilt
    -- die Frage nicht mehr (sie betraf die vorige Gruppe): dann geht es gleich weiter.
    if Layout.emptyWait and not queued.group and Layout.ConfirmShown() then
        Layout.Queue("empty")
        return
    end
    local kinds = queued
    queued = {}
    if (kinds.empty or kinds.group or Layout.emptyWait) and Layout.CheckEmpty() then
        pushed = {}
        return
    end
    if kinds.login then Layout.Baseline() end
    for _, kind in ipairs({ "group", "tree", "rotation" }) do
        if kinds[kind] then
            pushed = {}
            if Layout.CheckSwitch(kind) then return end
            break
        end
    end
    if kinds.pushed and Layout.CheckPushed() then return end
    if kinds.twink or kinds.login then Layout.CheckTwink() end
end

-- Nach dem Einloggen: den jetzigen Stand als angeboten merken – ein Angebot kommt erst nach einem Wechsel.
function Layout.Baseline()
    local seen = SeenTable()
    local group = Group()
    if not seen or Layout.Mode(group) ~= "layout" then return end
    local layout = Layout.Build()
    if layout then seen[group] = Layout.SeenKey(layout, Layout.Plan(layout)) end
end

-- Hinweis mit Knopf nach einem Wechsel (kind: "group", "tree", "rotation"). → true, wenn gefragt wurde
function Layout.CheckSwitch(kind)
    if not ns.Enabled("layoutOffer") then return false end
    local group = Group()
    local mode = Layout.Mode(group)
    if mode == "off" then return false end
    local seen = SeenTable()
    if not seen then return false end
    local reason = L[REASONS[kind] or "LAYOUT_REASON_GROUP"]
    local profile = mode:match("^profile:(.+)$")
    if profile then
        local data = BP.Get(profile)
        if not data then return false end
        local view = BP.Plan(data, { macros = false })
        if (view.slotChange or 0) == 0 then return false end
        local key = "profile:" .. profile .. "|" .. Layout.Hash(Layout.AllSlotsText())
        if seen[group] == key then return false end
        ns.Print(reason .. " " .. L.LAYOUT_PROFILE_OFFER:format(profile))
        -- als angeboten gemerkt erst, wenn die Rückfrage kam (nicht im Kampf abgewiesen)
        local asked = BP.Load(profile, { owner = ADDON }) == true
        if asked then seen[group] = key end
        return asked
    end
    local layout = Layout.Build()
    if not layout then return false end
    local plan = Layout.Plan(layout)
    if plan.same or plan.count == 0 then return false end
    local key = Layout.SeenKey(layout, plan)
    if seen[group] == key then return false end
    -- als angeboten gemerkt erst, wenn die Rückfrage kam (etwas am Mauszeiger: beim nächsten Anlass noch einmal)
    local asked = Layout.Ask(reason, { accept = L.LAYOUT_SWITCH })
    if asked then seen[group] = key end
    return asked
end

-- Steht der Zauber im Layout (Seiten, geteilte Leiste, Volksplatz) – dieselbe Kennung, sein höchster gelernter Rang
-- oder derselbe Name?
function Layout.Contains(layout, id)
    local best, name = Known(id), SpellName(id)
    local function Match(list)
        for _, item in ipairs(list or {}) do
            if item.id == id or (best and item.id == best) or (name and item.name == name) then return true end
        end
        return false
    end
    for _, page in ipairs(layout.order) do
        if Match(layout.pages[page]) then return true end
    end
    if Match(layout.shared) or Match(layout.racial) then return true end
    -- Leisten 3–5 (Layout345.lua): auch dort steht der Zauber im Layout – hier über die Kennung, denn dort bekommen
    -- verschiedene Zauber gleichen Namens je einen Platz (Magier: dreimal „Polymorph“)
    for _, entry in ipairs(layout.extra and layout.extra.bars or {}) do
        for _, item in ipairs(entry.items or {}) do
            if item.id ~= nil and (item.id == id or (best and item.id == best)) then return true end
        end
    end
    return false
end

-- Blizzard hat neu gelernte Zauber abgelegt: anbieten, sie ins Layout einzuordnen – nur, wenn mindestens einer im Layout
-- steht. Abgelegte Zauber außerhalb des Layouts bleiben dabei, wo Blizzard sie hingelegt hat (opts.keep), „Einordnen“
-- nimmt sie nie von der Leiste. → true, wenn gefragt wurde
function Layout.CheckPushed()
    local list = pushed
    pushed = {}
    if #list == 0 or not ns.Enabled("layoutNewSpells") then return false end
    local layout = Layout.Build()
    local all, fits, seen, keep = {}, {}, {}, {}
    for _, entry in ipairs(list) do
        local inLayout = layout ~= nil and Layout.Contains(layout, entry.id)
        if not inLayout and entry.slot then keep[entry.slot] = true end
        local name = SpellName(entry.id)
        if name and not seen[name] then
            seen[name] = true
            all[#all + 1] = name
            if inLayout then fits[#fits + 1] = name end
        end
    end
    if #all == 0 then return false end
    local plan = #fits > 0 and Layout.Plan(layout, { keep = keep }) or nil
    if not plan or plan.same or plan.count == 0 then
        ns.Print(L.LAYOUT_PUSHED_INFO:format(Join(all)))
        return false
    end
    return Layout.Ask(L.LAYOUT_REASON_PUSHED:format(Join(fits)), { accept = L.LAYOUT_SORT_IN, keep = keep })
end

-- Neuer Twink: einmal der Hinweis, sobald sein Layout genug zu legen hat. → true, wenn gefragt wurde
function Layout.CheckTwink()
    local char = Char()
    if not char or not ns.Enabled("layoutTwink") then return false end
    if char.layoutNew == nil then
        local level = Core.PlayerLevel and Core.PlayerLevel() or nil
        if not level then return false end
        char.layoutNew = level < Layout.TWINK_LEVEL
    end
    if not char.layoutNew or char.layoutTwinkDone then return false end
    local layout = Layout.Build()
    if not layout then return false end
    local plan = Layout.Plan(layout)
    if plan.count < Layout.TWINK_MIN or plan.same then return false end
    -- erledigt erst, wenn die Rückfrage kam (etwas am Mauszeiger: beim nächsten Anlass noch einmal)
    local asked = Layout.Ask(L.LAYOUT_REASON_TWINK, { accept = L.LAYOUT_APPLY_BUTTON })
    if asked then char.layoutTwinkDone = true end
    return asked
end

---------------------------------------------------------------------------
-- Leer-Erkennung (Stand je Talentgruppe)
---------------------------------------------------------------------------

function Layout.Filled()
    local count = 0
    for _, slot in ipairs(AS.USABLE) do
        if AS.Has(slot) then count = count + 1 end
    end
    return count
end

function Layout.IsEmptied(before, now)
    before, now = tonumber(before) or 0, tonumber(now) or 0
    return before >= Layout.EMPTY_MIN and now <= math.floor(before * Layout.EMPTY_SHARE)
end

local function Snaps()
    local char = Char()
    if not char then return nil end
    char.barSnap = type(char.barSnap) == "table" and char.barSnap or {}
    return char.barSnap
end

-- Merkt den Stand der aktiven Talentgruppe – nie über einen vollen Stand mit fast leeren Leisten (dafür force).
-- → true, wenn gemerkt
function Layout.Snapshot(force)
    if (Layout.snapHold and not force) or Core.InCombat() then return false end
    local snaps = Snaps()
    if not snaps then return false end
    local group, count = Group(), Layout.Filled()
    local old = snaps[group]
    if not force and type(old) == "table" and Layout.IsEmptied(old.count, count) then return false end
    snaps[group] = { time = Core.Now(), count = count, slots = BP.Capture() }
    return true
end

-- Nach dem Einloggen bzw. einem Wechsel der Talentgruppe: fast leer? Dann den gesicherten Stand anbieten.
-- Layout.emptyWait gilt von der Frage bis „Ja“ oder „Nein“: Ersetzt eine andere Rückfrage sie (Core.Confirm, Grund
-- "replaced") oder wird sie geschlossen ("closed"), bleibt der gesicherte Stand und die Frage kommt wieder, sobald keine
-- andere mehr offen ist. Nur „Nein“ nimmt den jetzigen Stand als neuen. → true, wenn gefragt wurde
function Layout.CheckEmpty()
    Layout.snapHold = false
    local snaps = Snaps()
    local snap = snaps and snaps[Group()]
    local now = Layout.Filled()
    if not (ns.Enabled("layoutEmpty") and type(snap) == "table" and type(snap.slots) == "table"
        and Layout.IsEmptied(snap.count, now)) then
        Layout.emptyWait = false
        Layout.Snapshot()
        return false
    end
    Layout.snapHold = true
    Layout.emptyWait = true
    local ask, group = {}, Group()
    Layout.emptyAsk = ask         -- ersetzt eine neuere Leer-Frage diese, tut ihr onCancel nichts
    Core.Confirm(L.EMPTY_ASK:format(now, tonumber(snap.count) or 0, Core.DateText(snap.time)), function()
        Layout.snapHold = false
        Layout.emptyWait = false
        if Group() ~= group then        -- inzwischen eine andere Talentgruppe: die Frage galt der vorigen
            ns.Print(L.LAYOUT_CHANGED)
            Layout.Queue("empty")
            return
        end
        if Layout.Blocked() then
            Layout.Queue("empty")       -- „Ja“ ging nicht (Kampf, Mauszeiger): gleich danach noch einmal fragen
            return
        end
        local slots = {}
        for _, slot in ipairs(AS.USABLE) do
            local locked = AS.Has(slot) and not AS.Info(slot)
            if not locked and (snap.slots[slot] or AS.Has(slot)) then slots[#slots + 1] = slot end
        end
        local Steps = Core.BarSteps
        local step = Steps.Push(slots, { owner = ADDON, name = L.EMPTY_STEP })
        local placed, removed, missing = BP.Restore(slots, snap.slots, { owner = ADDON })
        if not placed then
            if step then Steps.Drop(step) end
            ns.Print(L.LAYOUT_CHANGED)
            return
        end
        if step then Steps.Done(step) end
        ns.Print(L.EMPTY_DONE:format(placed, #missing))
        Layout.Snapshot(true)
    end, { accept = L.RESTORE_BUTTON, owner = ADDON, onCancel = function(reason)
        if Layout.emptyAsk ~= ask then return end
        Layout.snapHold = false
        if reason == "no" then
            Layout.emptyWait = false
            if Group() == group then Layout.Snapshot(true) end    -- „Nein“: der jetzige Stand gilt
        else
            Layout.Queue("empty")   -- ersetzt oder geschlossen: der gesicherte Stand bleibt, die Frage kommt wieder
        end
    end })
    return true
end

-- Inhalt aller Plätze als Text (Prüfsumme der Spielprüfung, gemerkter Stand eines Profil-Angebots)
function Layout.AllSlotsText()
    local parts = {}
    for _, slot in ipairs(AS.USABLE) do
        if AS.Has(slot) then parts[#parts + 1] = slot .. "=" .. Layout.SlotKey(slot) end
    end
    return table.concat(parts, "|"), #parts
end

---------------------------------------------------------------------------
-- Gegenstück beim Laden eines Leisten-Profils: die Volksfähigkeit des eigenen Volks an der Stelle der eines anderen
-- (fester Volksplatz; Core.BarProfiles.SetCounterpart)
---------------------------------------------------------------------------

function Layout.Counterpart(id)
    local api = Core.API and Core.API("ezCombat")
    if type(api) ~= "table" or type(api.Racials) ~= "function" then return nil end
    local all = Call(api.Racials)
    if type(all) ~= "table" then return nil end
    local ok, _, race = pcall(UnitRace, "player")
    race = ok and Core.Plain(race) or nil
    if type(race) ~= "string" then return nil end
    local kind
    for _, entry in ipairs(all) do
        if type(entry) == "table" and entry.id == id and entry.class == nil then
            if entry.race == race then return nil end
            kind = entry.kind
        end
    end
    if not kind then return nil end
    local first
    for _, entry in ipairs(all) do
        if type(entry) == "table" and entry.race == race and entry.class == nil and Known(entry.id) then
            if entry.kind == kind then return entry.id end
            first = first or entry.id
        end
    end
    return first
end
BP.SetCounterpart(Layout.Counterpart)

---------------------------------------------------------------------------
-- Spielprüfung „talentgruppe“ (T0): Führt Forever die Aktionsplätze je Talentgruppe getrennt? Je Lauf die Prüfsumme der
-- Plätze 1–120 und 145–180, gemerkt je Talentgruppe (nur bis /reload); dazu die Ereignisse seit dem Laden und das Layout
-- des Bearbeitungsmodus. Ausgabe deutsch wie alle Diagnosen.
---------------------------------------------------------------------------

local groupLog, groupSums = {}, {}
Layout.LOG_MAX = 12

local function LogEvent(event, ...)
    local args = {}
    for i = 1, select("#", ...) do
        local value = select(i, ...)
        args[#args + 1] = Core.IsSecret(value) and "gesperrt" or tostring(value)
    end
    local text = event .. (#args > 0 and ("(" .. table.concat(args, ", ") .. ")") or "")
    if event == "EDIT_MODE_LAYOUTS_UPDATED" and Core.EditMode and Core.EditMode.LayoutKey then
        text = text .. " Layout " .. tostring(Core.EditMode.LayoutKey())
    end
    groupLog[#groupLog + 1] = text
    if #groupLog > Layout.LOG_MAX then table.remove(groupLog, 1) end
end

function Layout.GroupLog() return groupLog end

function Layout.GroupCheck(out)
    local group = Group()
    local text, count = Layout.AllSlotsText()
    local sum = Layout.Hash(text)
    out("Talentgruppe jetzt (GetActiveSpecGroup)", group)
    out("Talentgruppen (GetNumSpecGroups)", Core.Talents.NumSpecGroups())
    out("Plätze belegt jetzt (1–120, 145–180)", count)
    out("Prüfsumme jetzt", sum)
    local snaps = Snaps() or {}
    for g = 1, 2 do
        local memo = groupSums[g]
        if memo then
            out(("Gruppe %d bei der letzten Prüfung"):format(g), ("%d belegt, Prüfsumme %s"):format(memo.count, memo.sum))
            if g ~= group then out(("Gruppe %d hat dieselbe Belegung wie jetzt"):format(g), memo.sum == sum) end
        end
        local snap = snaps[g]
        if type(snap) == "table" then
            out(("Gruppe %d, gesicherter Stand der Leer-Erkennung"):format(g),
                ("%d belegt, %s"):format(tonumber(snap.count) or 0, Core.DateText(snap.time)))
        end
    end
    out("Ereignisse seit dem Laden", #groupLog > 0 and table.concat(groupLog, "; ") or "keine")
    out("Layout des Bearbeitungsmodus (EditMode.LayoutKey)", Core.EditMode and Core.EditMode.LayoutKey
        and Core.EditMode.LayoutKey() or "nicht lesbar")
    out("Hinweis", "Talentgruppe wechseln (außerhalb des Kampfes) und die Prüfung erneut laufen lassen: „dieselbe "
        .. "Belegung: false“ heißt, Forever führt die Plätze je Talentgruppe getrennt")
    groupSums[group] = { sum = sum, count = count }
end

if Core.Debug and Core.Debug.AddCheck then
    Core.Debug.AddCheck("talentgruppe", {
        owner = "ezBars",
        title = "Aktionsplätze je Talentgruppe: Prüfsumme je Gruppe, Ereignisse beim Wechsel, Layout des Bearbeitungsmodus",
        combat = true,
        run = function(out) Layout.GroupCheck(out) end,
    })
end

---------------------------------------------------------------------------
-- Ereignisse
---------------------------------------------------------------------------

local snapSoon
ns.OnReady(function()
    snapSoon = ns.Throttle(function() Layout.Snapshot() end, Layout.SNAP_DELAY)
    Layout.Queue("login")
    Layout.Queue("empty")
end)

ns.On("ACTIONBAR_SLOT_CHANGED", function()
    if snapSoon and not Layout.snapHold then snapSoon() end
end)

ns.On("ACTIVE_TALENT_GROUP_CHANGED", function(event, ...)
    LogEvent(event, ...)
    Layout.snapHold = true
    Layout.Queue("group")
end)

ns.On("PLAYER_SPECIALIZATION_CHANGED", function(event, ...) LogEvent(event, ...) end)
ns.On("EDIT_MODE_LAYOUTS_UPDATED", function(event) LogEvent(event) end)

-- slot: Blizzards Aktionsplatz 1–180 (0 mit der Gamepad-Oberfläche; IconIntroAnimation.lua)
ns.On("SPELL_PUSHED_TO_ACTIONBAR", function(_, spellID, slot)
    spellID = Num(spellID)
    if not spellID then return end
    pushed[#pushed + 1] = { id = spellID, slot = Num(slot) }
    Layout.Queue("pushed")
    Layout.Queue("twink")
end)

-- Twink-Hinweis: neue Fähigkeiten kommen mit der Stufe und beim Lehrer (ohne Stufenaufstieg)
ns.On("PLAYER_LEVEL_UP", function() Layout.Queue("twink") end)
ns.On("LEARNED_SPELL_IN_SKILL_LINE", function() Layout.Queue("twink") end)

ns.OnLogout(function() Layout.Snapshot() end)

-- Hauptbaum der Talentgruppe gewechselt (Core.Talents: beim ersten Lesen und wenn sich die Punkte ändern)
Core.Listen("TALENTS_CHANGED", function(main)
    main = Num(main)
    local group = Group()
    if lastMain[group] == nil then
        lastMain[group] = main or false
        return
    end
    if (main or false) ~= lastMain[group] then
        lastMain[group] = main or false
        Layout.Queue("tree")
    end
end, ADDON)

-- ezCombat: Rotation gewählt oder ihre Schritte geändert (angemeldet von ezCombat, Rotation.MESSAGE)
Layout.ROTATION_MESSAGE = "EZCOMBAT_ROTATION_CHANGED"
Core.Listen(Layout.ROTATION_MESSAGE, function() Layout.Queue("rotation") end, ADDON)

---------------------------------------------------------------------------
-- Befehl /ezbars layout [ablegen | wiederherstellen]
---------------------------------------------------------------------------

function Layout.Slash(rest)
    local word = type(rest) == "string" and rest:lower():match("^%s*(%S*)") or ""
    if word == "ablegen" or word == "apply" then
        return Layout.Apply()
    elseif word == "wiederherstellen" or word == "restore" then
        return Layout.Restore()
    end
    return Layout.Show()
end
