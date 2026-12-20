local _, ns = ...
local Core = ezCore

--[[
    Gesicherte Stände der Aktionsleisten – Core.BarSteps (15.12.2026, Leisten-Layouts T2; Antwort des Nutzers vom
    14./15.12.2026 auf „Was passiert mit dem, was schon auf deinen Leisten liegt?“: „Seiten leeren, neu belegen“, vorher
    automatisch gesichert, mit Knopf zum Wiederherstellen). Eine Stelle für alle Module (Leitlinie 2): ezBars sichert vor
    dem Ablegen eines Leisten-Layouts, Core.BarProfiles.Load vor dem Laden eines Leisten-Profils; „Wiederherstellen“ legt
    den Stand davor genau zurück (Core.BarProfiles.Restore: auch Rang und Makro; was noch auf diesen Plätzen liegt, wandert
    nur). Seit dem 19.12.2026 führt auch ezCombats „Zurück“ der Rotation auf Leiste 1–2 seine Schritte hier (Besitzer
    „ezCombat“; seine alten Schritte aus ezCombatDB.rotationBars übernimmt ezCombat einmal über BarSteps.Adopt).

    Ein Schritt merkt nur die Plätze, die sich ändern können, mit dem Inhalt davor (Core.BarProfiles.CaptureSlot) und –
    nach der Änderung (Done) – dem Inhalt danach. Was der Spieler seitdem selbst auf diese Plätze gelegt hat, nennt
    OwnChanges, damit die Rückfrage es sagen kann. Geschützte Aktionen (PickupAction, PlaceAction, PickupSpell) nur
    außerhalb des Kampfes und nie mit etwas am Mauszeiger – das prüft BarProfiles.Restore selbst (Leitlinie 5).

    Gespeichert: ezCoreDB.barSteps[charKey] = { step … } (der neueste zuletzt), step = { time, owner, name, group
    (Talentgruppe, Core.Talents.SpecGroup), slots = { Platz … }, before = { [Platz] = Daten }, after = { [Platz] = Daten }
    | nil (vor Done), tried (ein Wiederherstellen ließ Plätze aus) }. Höchstens BarSteps.MAX je Besitzer und
    Talentgruppe (ein Modul verdrängt nie die Stände eines anderen) – führt der Client die Plätze je Talentgruppe
    getrennt, gilt ein Stand nur für seine Gruppe. Vergisst ezCore einen Charakter (CHAR_FORGOTTEN), gehen seine Stände mit.

      BarSteps.Push(plätze, opts) → Schritt | nil   vor der Änderung; opts.owner (Modul), opts.name (Anzeigename),
                                                   opts.max (Grenze dieses Besitzers statt BarSteps.MAX);
                                                   gesperrte Plätze (Inhalt nicht lesbar, Leitlinie 6) bleiben außen vor
      BarSteps.Done(schritt)                       nach der Änderung: merkt, was jetzt dort liegt
      BarSteps.Last(owner?) → Schritt, Stelle | nil   der neueste der aktiven Talentgruppe (owner: nur dieses Moduls)
      BarSteps.List(owner?) → { Schritt … }        alle der aktiven Talentgruppe, der neueste zuerst
      BarSteps.Drop(schritt)
      BarSteps.Adopt({ Schritt … }, opts) → Zahl   fertige Schritte eines Moduls übernehmen (Altbestand): nach ihrer
                                                   Zeit eingereiht, Reihenfolge und Talentgruppe bleiben; opts.max
      BarSteps.OwnChanges(schritt) → { Daten … }, { Platz … }   seitdem selbst abgelegt (ginge beim Wiederherstellen von
                                                   der Leiste), dazu die Plätze, auf denen es liegt
      BarSteps.Restore(schritt, opts) → belegt, entfernt, { fehlende Plätze } | nil, Grund ("combat", "cursor",
          "missing") – ohne Rückfrage; ganz gelungen (oder der zweite Versuch): der Schritt fällt weg. Liegt ein
          jüngerer Schritt über denselben Plätzen (ein anderes Modul hat danach gesichert), merkt der dort jetzt den
          Stand vor dem zurückgenommenen – sein Wiederherstellen legte sonst zurück, was gerade abgeräumt wurde
      BarSteps.AskRestore(opts) → true (gefragt) | false, Grund ("blocked", "none") – die gemeinsame Rückfrage zu
          „Wiederherstellen“ (ezBars, ezMacros Werkzeug „Leisten-Profile“): nennt den letzten Stand, was der Spieler
          seitdem selbst abgelegt hat und einen zweiten Versuch; „Ja“ legt zurück (Restore). opts.owner (Modul der
          Rückfrage und Meldungen), opts.filter (nur Stände dieses Besitzers), opts.texts (Wortlaut des Moduls: none,
          step, ask, own, last, button, done, missing, changed, something, macro), opts.blocked() → true, wenn es
          gerade nicht geht (Kampf, Mauszeiger; das Modul meldet es selbst), opts.print(text), opts.join({ Namen }),
          opts.onDone(schritt, belegt, entfernt, fehlende)
      BarSteps.RestoreText(schritt, texts) → „Stand vor <Name> (<Zeit>), <n> Plätze“ (texts.step) | nil
      BarSteps.DataName(daten) → Name des Inhalts (Zauber, Makro, Gegenstand) | nil
      BarSteps.Forget(charKey) – die Stände eines Charakters vergessen (bei CHAR_FORGOTTEN)
      BarSteps.OnChange(fn) → true | false – fn() läuft, wenn ein Stand dazukommt oder wegfällt (Push, Adopt, Drop,
          Restore, Forget), egal von welchem Modul: wer den letzten Stand anzeigt, zeichnet dann neu. Nur Anzeige –
          fn läuft auch mitten in einem Ablegen, dort nichts an den Leisten ändern
]]

local Steps = {}
Core.BarSteps = Steps

local AS, BP = Core.ActionSlots, Core.BarProfiles

Steps.MAX = 10

local scratch = {}   -- vor dem Laden von ezCoreDB: nichts kaputt machen

local function Store()
    local db = Core.db
    if type(db) ~= "table" then return scratch end
    if type(db.barSteps) ~= "table" then db.barSteps = {} end
    local key = Core.charKey or "?"
    if type(db.barSteps[key]) ~= "table" then db.barSteps[key] = {} end
    return db.barSteps[key]
end

local listeners = {}

local function Changed()
    for _, fn in ipairs(listeners) do Core.Try(Core.name, "BarSteps OnChange", fn) end
end

function Steps.OnChange(fn)
    if type(fn) ~= "function" then return false end
    listeners[#listeners + 1] = fn
    return true
end

local function Valid(step)
    return type(step) == "table" and type(step.slots) == "table" and type(step.before) == "table"
end

local function Group()
    local talents = Core.Talents
    return talents and talents.SpecGroup and talents.SpecGroup() or 1
end

-- Unbrauchbares fällt weg; je Besitzer und Talentgruppe bleiben die neuesten max.
local function Trim(store, group, owner, max)
    local same = 0
    for i = #store, 1, -1 do
        local other = store[i]
        if not Valid(other) then
            table.remove(store, i)
        elseif (other.group or group) == group and other.owner == owner then
            same = same + 1
            if same > max then table.remove(store, i) end
        end
    end
end

local function Max(opts)
    local max = tonumber(opts.max)
    return max and max >= 1 and math.floor(max) or Steps.MAX
end

function Steps.Push(slots, opts)
    opts = opts or {}
    local list, seen = {}, {}
    for _, slot in ipairs(type(slots) == "table" and slots or {}) do
        -- gesperrte Plätze (belegt, Inhalt nicht lesbar) bleiben außen vor: ein Wiederherstellen leerte sie sonst
        if AS.IsUsable(slot) and not seen[slot] and not (AS.Has(slot) and not AS.Info(slot)) then
            seen[slot] = true
            list[#list + 1] = slot
        end
    end
    if #list == 0 then return nil end
    local step = { time = Core.Now(), owner = opts.owner or Core.name, name = opts.name, group = Group(), slots = list,
        before = BP.Capture(list) }
    local store = Store()
    store[#store + 1] = step
    Trim(store, step.group, step.owner, Max(opts))
    Changed()
    return step
end

-- Fertige Schritte übernehmen (Altbestand eines Moduls, das seine Schritte bisher selbst führte): jeder braucht slots
-- und before wie von Push, dazu owner; time, name, group, after und tried bleiben, wie sie sind. Eingereiht nach der
-- Zeit (bei gleicher Zeit hinter dem Vorhandenen), die Reihenfolge untereinander bleibt. Vor dem Laden von ezCoreDB
-- wird nichts übernommen (0) – der Altbestand ginge sonst verloren. → Zahl der übernommenen
function Steps.Adopt(list, opts)
    opts = opts or {}
    if type(Core.db) ~= "table" then return 0 end
    local store, count, touched = Store(), 0, {}
    local function Time(step) return tonumber(step.time) or 0 end
    for _, step in ipairs(type(list) == "table" and list or {}) do
        if Valid(step) then
            step.owner = step.owner or opts.owner or Core.name
            if type(step.after) ~= "table" then step.after = nil end
            local at = #store + 1
            while at > 1 and Valid(store[at - 1]) and Time(store[at - 1]) > Time(step) do at = at - 1 end
            table.insert(store, at, step)
            count = count + 1
            touched[#touched + 1] = step
        end
    end
    local group = Group()
    for _, step in ipairs(touched) do Trim(store, step.group or group, step.owner, Max(opts)) end
    if count > 0 then Changed() end
    return count
end

function Steps.Done(step)
    if not Valid(step) then return end
    step.after = BP.Capture(step.slots)
end

function Steps.List(owner)
    local out, group, store = {}, Group(), Store()
    for i = #store, 1, -1 do
        local step = store[i]
        if Valid(step) and (step.group or group) == group and (owner == nil or step.owner == owner) then
            out[#out + 1] = step
        end
    end
    return out
end

function Steps.Last(owner)
    local group, store = Group(), Store()
    for i = #store, 1, -1 do
        local step = store[i]
        if Valid(step) and (step.group or group) == group and (owner == nil or step.owner == owner) then return step, i end
    end
    return nil
end

function Steps.Drop(step)
    local store, gone = Store(), false
    for i = #store, 1, -1 do
        if store[i] == step then
            table.remove(store, i)
            gone = true
        end
    end
    if gone then Changed() end
end

-- Liegt dort noch, was die Änderung hinterließ? Ein Zauber darf seinen Rang nach oben gewechselt haben (gleicher Name,
-- der Client hebt abgelegte Zauber beim Lernen an); ein niedrigerer Rang, den der Spieler selbst hingelegt hat, ist
-- eine eigene Änderung (Regel aus ezCombats „Zurück“, seit dem 19.12.2026 hier).
local function Untouched(now, after)
    if now == nil and after == nil then return true end
    if BP.Exact(now, after) then return true end
    if now and after and now.kind == "spell" and after.kind == "spell" then
        local a, b = Core.Spells.Name(now.id), Core.Spells.Name(after.id)
        return a ~= nil and a == b and Core.Spells.IsLowRank(now.id) ~= true
    end
    return false
end

function Steps.OwnChanges(step)
    if not (Valid(step) and type(step.after) == "table") then return {}, {} end
    local out, used, slots = {}, {}, {}
    for _, slot in ipairs(step.slots) do
        local now = BP.CaptureSlot(slot)
        if now and not Untouched(now, step.after[slot]) then
            -- lag es vorher auf einem dieser Plätze, wandert es nur zurück
            local returns = false
            for _, other in ipairs(step.slots) do
                if not returns and not used[other] and BP.Exact(step.before[other], now) then
                    used[other], returns = true, true
                end
            end
            if not returns then out[#out + 1], slots[#slots + 1] = now, slot end
        end
    end
    return out, slots
end

-- Ein älterer Schritt geht zurück, während jüngere über denselben Plätzen liegen (etwa ezCombats „Zurück“ nach einem
-- geladenen Leisten-Profil): Der Stand davor der jüngeren zeigt dort noch, was der zurückgenommene Schritt hinterließ.
-- Er wird zum Stand vor dem zurückgenommenen – die Kette bleibt stimmig, und ein Wiederherstellen des jüngeren führt
-- zum Ausgang statt zurück zu dem, was gerade abgeräumt wurde. Nur wo der jüngere genau das gemerkt hat, was der
-- ältere hinterließ (hat der Spieler dazwischen selbst etwas abgelegt, bleibt das sein Stand davor), und nur auf
-- Plätzen, die sich zurücklegen ließen.
local function Rebase(step, missing)
    if type(step.after) ~= "table" then return end
    local store, group, at, skip = Store(), Group(), nil, {}
    for i = 1, #store do
        if store[i] == step then at = i end
    end
    if not at then return end
    for _, slot in ipairs(missing) do skip[slot] = true end
    for i = at + 1, #store do
        local newer = store[i]
        if Valid(newer) and (newer.group or group) == (step.group or group) then
            local has = {}
            for _, slot in ipairs(newer.slots) do has[slot] = true end
            for _, slot in ipairs(step.slots) do
                if has[slot] and not skip[slot] and Untouched(newer.before[slot], step.after[slot]) then
                    newer.before[slot] = step.before[slot]
                end
            end
        end
    end
end

function Steps.Restore(step, opts)
    if not Valid(step) then return nil, "missing" end
    local placed, removed, missing = BP.Restore(step.slots, step.before, opts)
    if not placed then return nil, removed end
    Rebase(step, missing)
    if #missing == 0 or step.tried then
        Steps.Drop(step)
    else
        step.tried = true
        step.after = BP.Capture(step.slots)
        Changed()
    end
    return placed, removed, missing
end

function Steps.DataName(data)
    if type(data) ~= "table" then return nil end
    local name
    if data.kind == "spell" then
        name = Core.Spells.Name(data.id) or data.name
    elseif data.kind == "macro" then
        name = data.name
    elseif data.kind == "item" then
        name = Core.Plain((Core.Call(C_Item and C_Item.GetItemNameByID, data.id)))
    end
    if Core.IsSecret(name) or type(name) ~= "string" or name == "" then return nil end
    return name
end

-- Ein Stand in Worten (Rückfrage, Tooltip, Zeile im Werkzeug): texts.step mit Name, Zeit und Zahl der Plätze.
function Steps.RestoreText(step, texts)
    if not Valid(step) then return nil end
    local format = type(texts) == "table" and type(texts.step) == "string" and texts.step or "%s (%s), %d"
    return format:format(tostring(step.name or step.owner or "?"), Core.DateText(step.time), #step.slots)
end

-- Die gemeinsame Rückfrage zu „Wiederherstellen“ (Kopf der Datei). Geschützte Aktionen erst nach dem „Ja“ und nur über
-- Restore (außerhalb des Kampfes, nie mit etwas am Mauszeiger – Leitlinie 5); opts.blocked wird vor der Rückfrage und
-- nach dem „Ja“ gefragt. Die Rückfrage ist Blizzards StaticPopup (Core.Confirm), kein eigenes Fenster.
function Steps.AskRestore(opts)
    opts = type(opts) == "table" and opts or {}
    local texts = type(opts.texts) == "table" and opts.texts or {}
    local owner = opts.owner or Core.name
    local function Say(text)
        if type(text) ~= "string" then return end
        if type(opts.print) == "function" then opts.print(text) else Core.Print(owner, text) end
    end
    local function Blocked() return type(opts.blocked) == "function" and opts.blocked() == true end
    local function Join(names)
        if type(opts.join) == "function" then return opts.join(names) end
        return table.concat(names, ", ")
    end
    if Blocked() then return false, "blocked" end
    local step = Steps.Last(opts.filter)
    if not step then
        Say(texts.none)
        return false, "none"
    end
    local lines = { (texts.ask or "%s"):format(Steps.RestoreText(step, texts)) }
    local own = {}
    for _, data in ipairs((Steps.OwnChanges(step))) do
        local name = Steps.DataName(data)
        if name and data.kind == "macro" and type(texts.macro) == "string" then name = texts.macro:format(name) end
        own[#own + 1] = name or texts.something or "?"
    end
    if #own > 0 and texts.own then lines[#lines + 1] = texts.own:format(Join(own)) end
    if step.tried and texts.last then lines[#lines + 1] = texts.last end
    Core.Confirm(table.concat(lines, "\n"), function()
        if Blocked() then return end
        if Steps.Last(opts.filter) ~= step then
            Say(texts.changed)
            return
        end
        local placed, removed, missing = Steps.Restore(step, { owner = owner })
        if not placed then
            Say(texts.changed)
            return
        end
        if texts.done then Say(texts.done:format(placed, removed)) end
        if #missing > 0 and texts.missing then Say(texts.missing:format(#missing)) end
        if type(opts.onDone) == "function" then opts.onDone(step, placed, removed, missing) end
    end, { accept = texts.button, owner = owner })
    return true
end

function Steps.Forget(key)
    local db = Core.db
    if type(db) == "table" and type(db.barSteps) == "table" and key ~= nil and db.barSteps[key] ~= nil then
        db.barSteps[key] = nil
        Changed()
    end
end

Core.Listen("CHAR_FORGOTTEN", function(key) Steps.Forget(key) end, Core.name)
