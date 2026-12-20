local _, ns = ...
local L = ns.L
local Core = ezCore
local Rotation = ns.Rotation
local Book = ns.RotationBook
local AS, BP = Core.ActionSlots, Core.BarProfiles
local Planner, BarSteps = Core.BarPlanner, Core.BarSteps

--[[
    Rotation auf die Aktionsleisten 1 und 2 legen (Wunsch des Nutzers vom 24.11.2026, wörtlich: „"rotationsvorlage" für
    sinnvolle aktionsleistenpresets? --> wenn user mag und blizzard erlaubt“, „gerne für aktionsleisten 1-2“).

    Nur auf Knopfdruck, nach einer Rückfrage und außerhalb des Kampfes (Blizzard: PickupAction, PlaceAction und
    C_Spell.PickupSpell sind im Kampf gesperrt); nichts geschieht von selbst. Plätze, Planen und Ablegen kommen aus ezCore
    (Core.ActionSlots, Core.BarPlanner – Arten "fill" und "arrange" –, Core.BarProfiles).

    Leiste 1 = die Hauptleiste (in einer Haltung oder Gestalt deren Seite, sonst Seite 1; weitergeblättert oder im Fahrzeug:
    Grund statt Knopf), Leiste 2 = Blizzards Aktionsleiste 2 (Plätze 61–72), solange sie eingeblendet ist.
    Anordnung: Leiste 1 bekommt den Kampf in der Reihenfolge der Rotation, dann den Einstieg; Leiste 2 Abklingzeiten,
    Fläche, Situatives und Vorbereitung. Was nicht passt, rutscht auf die andere Leiste. Nur Gelerntes und Eingeschaltetes;
    Haltungen und Gestalten nicht (dafür hat Blizzard eine eigene Leiste).

    Zurück: Jedes Ablegen ist ein Schritt mit dem Stand davor (nur die geänderten Plätze; je Charakter und Talentgruppe
    höchstens STEPS). „Zurück“ nimmt den letzten Schritt zurück; was der Spieler dort seitdem selbst geändert hat, nennt
    die Rückfrage. Die Schritte führt seit dem 19.12.2026 ezCore (Core.BarSteps, Besitzer „ezCombat“, gespeichert in
    ezCoreDB.barSteps – dieselbe Liste wie ezBars' „Wiederherstellen“, das so auch einen Schritt von hier in der richtigen
    Reihenfolge zurücknimmt). Schritt: { time, owner, name, page, group, slots, before, after }; group: Talentgruppe
    (Primär/Sekundär) – angeboten werden nur Schritte der aktiven, falls der Client die Aktionsplätze je Gruppe führt.
    Altbestand: ezCombatDB.rotationBars[Charakter] = { { time, name, page, group, slots, before, after (Texte) }, … } aus
    der Zeit davor geht beim Anmelden einmal nach Core.BarSteps (Bars.Ready → Bars.Adopt: Reihenfolge und Talentgruppe
    bleiben; „Zurück“ und das Ablegen sichern dasselbe ab) – so sehen auch ezBars' und ezMacros „Wiederherstellen“ ihn sofort;
    die Liste bleibt danach leer stehen und geht wie bisher mit, wenn ezCore den Charakter vergisst.

      Bars.Plan(rotation) → { target, entries, unlearned, fill, arrange, … } | nil, Grund (Text)
      Bars.Apply("fill" | "arrange", rotation) → true, wenn die Rückfrage kam
      Bars.UndoInfo() → letzter Schritt | nil      Bars.Undo() → true, wenn die Rückfrage kam
      Bars.Adopt() → Zahl der übernommenen alten Schritte      Bars.Ready() – beim Anmelden (ns.OnReady): Bars.Adopt
      Bars.Forget() → nächster Plan liest die Leisten neu
]]

local Bars = {}
ns.RotationBars = Bars

Bars.BAR2_PAGE = 6                                                  -- Blizzards Aktionsleiste 2 (ActionSlots.BLIZZARD_PAGES)
Bars.FIRST = { "combat", "opener" }                                 -- Abschnitte für Leiste 1
Bars.SECOND = { "cooldown", "aoe", "situational", "prep" }          -- Abschnitte für Leiste 2
Bars.SETTLE = 1                                                     -- Sekunden, bis der Client die neuen Plätze nennt
Bars.STEPS = 10                                                     -- so viele Schritte merkt „Zurück“ je Charakter
Bars.SCAN_TTL = 2                                                   -- so lange gilt der gelesene Stand der Leisten (Sek.)

local OWNER = "ezCombat"

---------------------------------------------------------------------------
-- Was liegt wo, was soll wohin?
---------------------------------------------------------------------------

-- Plätze der beiden Leisten: { page, bars = { { 12 Plätze }, { 12 Plätze } }, slots } | nil, Grund
function Bars.Target()
    local page, why, shown = AS.MainPage()
    if not page then return nil, why == "page" and L.ROTATION_BARS_PAGED:format(shown) or L.ROTATION_BARS_VEHICLE end
    local target = { page = page, bars = { AS.SlotsOfPage(page) }, slots = {} }
    if AS.BarShown(Bars.BAR2_PAGE) == true then target.bars[2] = AS.SlotsOfPage(Bars.BAR2_PAGE) end
    for _, list in ipairs(target.bars) do
        for _, slot in ipairs(list) do target.slots[#target.slots + 1] = slot end
    end
    return target
end

-- Gelernte, eingeschaltete Fähigkeiten der Rotation, jede einmal: Listen für Leiste 1 und 2, Zahl der nicht gelernten.
function Bars.Wanted(rotation)
    local bySection, seen, missing, unlearned = {}, {}, {}, 0
    for _, section in ipairs(Rotation.Sections(rotation)) do
        bySection[section.key] = bySection[section.key] or {}
        for _, entry in ipairs(section.steps) do
            local step, name = entry.step, entry.name
            if entry.enabled and step.when ~= "form" and type(name) == "string" and Book.StaticApplies(step) then
                if not entry.known then
                    missing[name] = true
                else
                    table.insert(bySection[section.key], { id = entry.id, name = name, icon = entry.icon, section = section.key })
                end
            end
        end
    end
    local function Collect(keys)
        local list = {}
        for _, key in ipairs(keys) do
            for _, item in ipairs(bySection[key] or {}) do
                if not seen[item.name] then
                    seen[item.name] = true
                    list[#list + 1] = item
                end
            end
        end
        return list
    end
    local first, second = Collect(Bars.FIRST), Collect(Bars.SECOND)
    for name in pairs(missing) do
        if not seen[name] then unlearned = unlearned + 1 end
    end
    return first, second, unlearned
end

-- Was auf einem Platz liegt, als Text zum Vergleichen. Makros ohne Index und Zauber: ihr gezeigter Zauber wechselt von selbst.
local function Key(slot)
    local info = AS.Info(slot)
    if info then
        if info.kind == "macro" and info.text then return "macro:" .. info.text end
        return info.kind .. ":" .. tostring(info.id)
    end
    return AS.Has(slot) and "?" or ""
end

-- Name dessen, was auf einem Platz liegt, für die Rückfragen: Makros mit ihrem Namen, niedrige Ränge mit Rang.
local function SlotName(slot)
    local info = AS.Info(slot)
    if info and info.kind == "macro" then
        return info.text and L.ROTATION_BARS_MACRO:format(info.text) or ns.Glow.SlotSpellName(slot) or L.ROTATION_BARS_SOMETHING
    end
    local name = ns.Glow.SlotSpellName(slot) or AS.Text(slot)
    if name and info and info.kind == "spell" and Core.Spells.IsLowRank(info.id) then
        local rank = Core.Num(Core.Spells.Rank(info.id))
        if rank then return L.ROTATION_BARS_RANK:format(name, rank) end
    end
    if not name and info then
        if info.kind == "item" then
            name = Core.Call(C_Item and C_Item.GetItemNameByID, info.id)
        elseif info.kind == "summonmount" then
            name = Core.Call(C_MountJournal and C_MountJournal.GetMountInfoByID, info.id)
        elseif info.kind == "equipmentset" then
            name = info.id
        end
        name = Core.Plain(name)
    end
    return type(name) == "string" and name ~= "" and name or L.ROTATION_BARS_SOMETHING
end

-- Stand der Leisten (was liegt wo, was ist irgendwo zu sehen); gilt bis zum nächsten Leistenereignis (Bars.Forget).
local scan
function Bars.Forget() scan = nil end

local function Scan(target)
    local now = GetTime()
    if scan and scan.page == target.page and #scan.slots == #target.slots and (now - scan.at < Bars.SCAN_TTL or ns.InCombat()) then return scan end
    -- gelesen von ezCores Planer; der Name je Platz ist der Zauber, den der Knopf zeigt (auch der eines Makros)
    scan = Planner.Read(target.slots, function(slot) return ns.Glow.SlotSpellName(slot) end)
    scan.page, scan.slots, scan.at = target.page, target.slots, now
    scan.spellOn = scan.shown
    scan.visible = ns.Glow.VisibleNames()
    return scan
end

-- Der ganze Plan für eine Rotation; liest nur. Gerechnet von ezCores Planer (Core.BarPlanner): Leiste 1 ist die Seite,
-- Leiste 2 die geteilte Leiste (ausgeblendet: ihr Teil kommt auf Leiste 1). entries in der Reihenfolge der Seite:
--   { id, name, icon, section, slot, bar, index, now = Platz auf diesen Leisten, elsewhere = auf einer anderen }
-- fill = { want, new, noRoom = { Namen } }; arrange = { want, new, moved, dropped = { Plätze }, noRoom, same }
function Bars.Plan(rotation)
    local target, why = Bars.Target()
    if not target then return nil, why end
    local first, second, unlearned = Bars.Wanted(rotation)
    local plan = { target = target, slots = target.slots, unlearned = unlearned, entries = {}, have = 0,
        who = Core.WhoHandlesInfo("actionBars") }
    local state = Scan(target)
    local barOf, indexOf = {}, {}
    for bar, list in ipairs(target.bars) do
        for index, slot in ipairs(list) do barOf[slot], indexOf[slot] = bar, index end
    end
    -- Wo liegt jede Fähigkeit jetzt? Ein Makro, das sie zeigt, vor genau diesem Zauber, vor einem anderen Rang; sonst anderswo
    local located = Planner.Locate({ first, second }, target.slots, state)
    plan.entries, plan.have = located.entries, located.have
    local function ItemNames(list)
        local out = {}
        for i, item in ipairs(list) do out[i] = item.name end
        return out
    end
    local function Ask(mode)
        return Planner.Plan({ mode = mode, pages = { { slots = target.bars[1], items = first } },
            shared = { slots = target.bars[2], items = second }, state = state, located = located })
    end
    -- 1. Fehlende auf freie Plätze: nichts Vorhandenes wird angefasst
    local fill = Ask("fill")
    plan.fill = { want = fill.want, new = fill.new, noRoom = ItemNames(fill.noRoom) }
    -- 2. Beide Leisten nach der Rotation ordnen: Vorhandenes tauscht seinen Platz, Übriges rückt auf freie Plätze
    local arrange = Ask("arrange")
    plan.arrange = { want = arrange.want, new = arrange.new, moved = arrange.moved, dropped = arrange.dropped,
        noRoom = ItemNames(arrange.noRoom), same = arrange.same }
    for _, item in ipairs(plan.entries) do
        if item.slot then item.bar, item.index = barOf[item.slot], indexOf[item.slot] end
        if item.now then item.nowBar, item.nowIndex = barOf[item.now], indexOf[item.now] end
    end
    return plan
end

---------------------------------------------------------------------------
-- Schritte für „Zurück“ (je Charakter)
---------------------------------------------------------------------------

-- Altbestand: die Liste der alten Schritte dieses Charakters in ezCombatDB.rotationBars (bis zum 19.12.2026 der Speicher
-- von „Zurück“; bleibt als leere Liste stehen).
local function Steps()
    local db = ns.db
    if not db then return {} end
    db.rotationBars = type(db.rotationBars) == "table" and db.rotationBars or {}
    local key = Core.charKey or "?"
    db.rotationBars[key] = type(db.rotationBars[key]) == "table" and db.rotationBars[key] or {}
    return db.rotationBars[key]
end

-- Ein Eintrag „danach“ des Altbestands (Text wie von Key: "spell:123", "macro:Name", "item:6948", "new:123", "") als
-- Daten wie von Core.BarProfiles.CaptureSlot. Makros: Bereich (Konto/Charakter) wie beim gleichnamigen Makro davor.
local OLD_KINDS = { summonmount = "mount", summonpet = "pet", equipmentset = "equipmentset", flyout = "flyout", item = "item" }
local function OldAfter(text, before)
    if type(text) ~= "string" or text == "" or text == "?" then return nil end
    local kind, rest = text:match("^([^:]+):(.*)$")
    if not kind then return nil end
    if kind == "spell" or kind == "new" then
        local id = tonumber(rest)
        return id and { kind = "spell", id = id, name = (Core.Spells.Name(id)) } or nil
    elseif kind == "macro" then
        for _, data in pairs(before) do
            if type(data) == "table" and data.kind == "macro" and data.name == rest then return data end
        end
        return { kind = "macro", name = rest }
    elseif OLD_KINDS[kind] then
        return { kind = OLD_KINDS[kind], id = tonumber(rest) or rest }
    end
    return { kind = "other", id = tonumber(rest) or rest, type = kind }
end

-- Übernimmt die alten Schritte dieses Charakters einmal nach Core.BarSteps (Besitzer „ezCombat“): Zeit, Name, Seite,
-- Talentgruppe, Plätze und der Stand davor bleiben, der Stand danach wird in ezCores Form umgeschrieben. Unbrauchbares
-- (von Hand verändert) fällt weg. Erst wenn ezCoreDB geladen ist – vorher bleibt der Altbestand liegen. → Zahl
function Bars.Adopt()
    local old = Steps()
    if #old == 0 or type(Core.db) ~= "table" then return 0 end
    local list = {}
    for _, step in ipairs(old) do
        if type(step) == "table" and type(step.slots) == "table" and type(step.before) == "table"
            and type(step.after) == "table" then
            local after = {}
            for slot, text in pairs(step.after) do after[slot] = OldAfter(text, step.before) end
            list[#list + 1] = { time = step.time, owner = OWNER, name = step.name, page = step.page, group = step.group,
                slots = step.slots, before = step.before, after = after, tried = step.tried }
        end
    end
    local count = BarSteps.Adopt(list, { owner = OWNER, max = Bars.STEPS })
    for i = #old, 1, -1 do old[i] = nil end
    return count
end

-- Beim Anmelden (ezCoreDB und ezCombatDB sind geladen): den Altbestand gleich übernehmen. Sonst sähen ezBars' und
-- ezMacros „Wiederherstellen“ einen alten Schritt erst, nachdem die Rotationsseite einmal gezeichnet wurde, und nähmen
-- bis dahin einen älteren eigenen Stand vor einem jüngeren von hier.
function Bars.Ready() return Bars.Adopt() end
ns.OnReady(function() Bars.Ready() end)

-- Letzter Schritt der aktiven Talentgruppe (Core.BarSteps, nur die von ezCombat): { time, owner, name, page, group,
-- slots, before, after } | nil. Zweiter Wert: seine Stelle in ezCores Liste.
function Bars.UndoInfo()
    Bars.Adopt()
    return BarSteps.Last(OWNER)
end

-- Was der Spieler auf den Plätzen dieses Schritts seitdem selbst abgelegt hat und was beim Zurück von der Leiste ginge:
-- { Namen }. Was schon dort lag (before), wandert nur und zählt nicht (Core.BarSteps.OwnChanges; ein neu abgelegter
-- Zauber darf seinen Rang nach oben wechseln).
local function OwnChanges(step)
    local names = {}
    local _, slots = BarSteps.OwnChanges(step)
    for _, slot in ipairs(slots or {}) do names[#names + 1] = SlotName(slot) end
    return names
end

---------------------------------------------------------------------------
-- Ablegen und zurück
---------------------------------------------------------------------------

local function Changed(plan, want)
    local list = {}
    for _, slot in ipairs(plan.slots) do
        local target = want[slot]
        if target and target.from ~= slot or (not target and AS.Has(slot)) then list[#list + 1] = slot end
    end
    return list
end

-- Abdruck von Plätzen und Vorhaben: Hat sich zwischen Rückfrage und „Ja“ etwas geändert, gilt die Antwort nicht.
local function Stamp(slots, want)
    local parts = {}
    for _, slot in ipairs(slots) do
        local target = want and want[slot]
        parts[#parts + 1] = slot .. "=" .. Key(slot) .. ">" .. tostring(target and (target.from or ("s" .. tostring(target.spell))))
    end
    return table.concat(parts, "|")
end

-- Kampf oder etwas am Mauszeiger: Hinweis. → true, wenn es gerade nicht geht
local function Blocked()
    if ns.InCombat() then
        Core.CombatNotice(ns, L.ROTATION_BARS_WHAT)
        return true
    end
    if type(GetCursorInfo) == "function" and GetCursorInfo() ~= nil then
        ns.Print(L.ROTATION_BARS_CURSOR)
        return true
    end
    return false
end

local function Names(list) return table.concat(list, ", ") end

local function SlotNames(slots)
    local out = {}
    for i, slot in ipairs(slots) do out[i] = SlotName(slot) end
    return out
end

-- Neu lesen und zeichnen, gleich und wenn der Client die neuen Plätze nennt
local function Settle()
    Bars.Forget()
    Book.Refresh()
    C_Timer.After(Bars.SETTLE, function()
        Bars.Forget()
        Book.Refresh()
    end)
end

-- „Aktionsleisten 1–2“ bzw. „Aktionsleiste 1“ (Leiste 2 ausgeblendet)
function Bars.Title(plan)
    return plan.target.bars[2] and L.ROTATION_BARS_BOTH or L.ROTATION_BARS_ONE
end

local function Run(plan, part, changed, name)
    Bars.Adopt()
    local title = {}
    for _, slot in ipairs(plan.slots) do title[slot] = AS.Has(slot) and SlotName(slot) or nil end
    -- vor dem Ablegen sichern (Core.BarSteps): bricht etwas ab, ist der Stand davor schon gemerkt
    local step = BarSteps.Push(changed, { owner = OWNER, name = name, max = Bars.STEPS })
    if step then step.page = plan.target.page end
    local moved, placed, removed, _, result = BP.Rearrange(plan.slots, part.want, { owner = OWNER })
    if not moved then
        if step then BarSteps.Drop(step) end
        ns.Print(L.ROTATION_BARS_CHANGED)
        return false
    end
    if step then BarSteps.Done(step) end
    local failed = {}
    for _, slot in ipairs(plan.slots) do
        local is, want = result[slot], part.want[slot]
        if want and want.spell and not (is and is.spell == want.spell) then
            failed[#failed + 1] = ns.SpellName(want.spell) or L.ROTATION_BARS_SOMETHING
        elseif want and want.from and not (is and is.from == want.from) then
            failed[#failed + 1] = title[want.from] or L.ROTATION_BARS_SOMETHING
        end
    end
    ns.Print(L.ROTATION_BARS_DONE:format(Bars.Title(plan), placed, moved, removed))
    if #failed > 0 then ns.Print(L.ROTATION_BARS_MISSING:format(Names(failed))) end
    Settle()
    return true
end

-- Fragt und legt ab. mode: "fill" (Fehlende auf freie Plätze) | "arrange" (Leisten ordnen). → true, wenn gefragt wurde
function Bars.Apply(mode, rotation)
    if mode ~= "fill" and mode ~= "arrange" then return false end
    if Blocked() then return false end
    Bars.Forget()
    local plan, why = Bars.Plan(rotation)
    if not plan then ns.Print(why) return false end
    local part = plan[mode]
    if #Changed(plan, part.want) == 0 then ns.Print(L.ROTATION_BARS_NOTHING) return false end
    local name, lines = Rotation.Name(rotation), {}
    if mode == "fill" then
        lines[1] = L.ROTATION_BARS_ASK_FILL:format(name, Bars.Title(plan), part.new)
    else
        lines[1] = L.ROTATION_BARS_ASK_ARRANGE:format(Bars.Title(plan), name, part.new, part.moved)
        if #part.dropped > 0 then lines[#lines + 1] = L.ROTATION_BARS_ASK_DROPPED:format(Names(SlotNames(part.dropped))) end
    end
    if #part.noRoom > 0 then lines[#lines + 1] = L.ROTATION_BARS_ASK_NO_ROOM:format(Names(part.noRoom)) end
    if plan.target.page > 1 then lines[#lines + 1] = L.ROTATION_BARS_STANCE end
    lines[#lines + 1] = L.ROTATION_BARS_ASK_BACK
    local asked = Stamp(plan.slots, part.want)
    Core.Confirm(table.concat(lines, "\n"), function()
        if Blocked() then return end
        Bars.Forget()
        local now = Bars.Plan(rotation)
        if not now or Stamp(now.slots, now[mode].want) ~= asked then
            ns.Print(L.ROTATION_BARS_CHANGED)
            Book.Refresh()
            return
        end
        Run(now, now[mode], Changed(now, now[mode].want), name)
    end)
    return true
end

-- Den letzten Schritt zurücknehmen. → true, wenn gefragt wurde
function Bars.Undo()
    if Blocked() then return false end
    local step = Bars.UndoInfo()
    if not step then return false end
    local lines = { L.ROTATION_BARS_ASK_UNDO:format(tostring(step.name), Core.DateText(step.time), #step.slots) }
    local own = OwnChanges(step)
    if #own > 0 then lines[#lines + 1] = L.ROTATION_BARS_ASK_UNDO_OWN:format(Names(own)) end
    if step.tried then lines[#lines + 1] = L.ROTATION_BARS_ASK_UNDO_LAST end
    local asked = Stamp(step.slots)
    Core.Confirm(table.concat(lines, "\n"), function()
        if Blocked() then return end
        if Bars.UndoInfo() ~= step or Stamp(step.slots) ~= asked then
            ns.Print(L.ROTATION_BARS_CHANGED)
            Book.Refresh()
            return
        end
        -- Ließ sich etwas nicht ablegen, bleibt der Schritt für einen zweiten Versuch (Core.BarSteps.Restore)
        local placed, removed, missing = BarSteps.Restore(step, { owner = OWNER })
        if not placed then ns.Print(L.ROTATION_BARS_CHANGED) return end
        ns.Print(L.ROTATION_BARS_UNDONE:format(placed, removed))
        if #missing > 0 then ns.Print(L.ROTATION_BARS_MISSING:format(Names(Bars.BeforeNames(step, missing)))) end
        Settle()
    end)
    return true
end

-- Namen dessen, was vor dem Schritt auf diesen Plätzen lag.
function Bars.BeforeNames(step, slots)
    local out = {}
    for _, slot in ipairs(slots) do
        local data = step.before[slot] or {}
        local name = data.name
        if data.kind == "macro" and name then name = L.ROTATION_BARS_MACRO:format(name) end
        if data.kind == "item" then name = Core.Plain((Core.Call(C_Item and C_Item.GetItemNameByID, data.id))) end
        out[#out + 1] = type(name) == "string" and name or L.ROTATION_BARS_SOMETHING
    end
    return out
end

---------------------------------------------------------------------------
-- Zeilen auf der Seite „Deine Rotation“
---------------------------------------------------------------------------

local function PlaceText(bar, index)
    return bar and index and L.ROTATION_BARS_PLACE:format(bar, index) or nil
end

-- Wo eine Fähigkeit jetzt liegt, in Worten.
function Bars.NowText(item)
    if item.now then
        if item.now == item.slot then return L.ROTATION_BARS_NOW_THERE end
        return L.ROTATION_BARS_NOW_AT:format(PlaceText(item.nowBar, item.nowIndex))
    end
    return item.elsewhere and L.ROTATION_BARS_NOW_OTHER or L.ROTATION_BARS_NOW_NONE
end

-- Wo sie beim Ordnen läge.
function Bars.TargetText(item)
    return PlaceText(item.bar, item.index) or L.ROTATION_BARS_NO_SLOT
end
