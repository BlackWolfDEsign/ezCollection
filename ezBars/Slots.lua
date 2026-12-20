local _, ns = ...
local L = ns.L

--[[
    Aktionsplätze: Welche Seiten (je 12 Plätze) eine ezBars-Leiste zeigt.

    Forever wie Retail (Blizzard_ActionBar/Shared/MultiActionBars.lua, Zweig „forever“):
      Seite 1        Hauptleiste
      Seite 2        Hauptleiste, zweite Seite (Umschalt+Mausrad, „Aktionsleiste 2“ in der Tastaturbelegung)
      Seite 3 … 6    Blizzards Aktionsleisten 4, 5, 3, 2 (rechts, links, unten rechts, unten links); ist eine davon
                     aus, blättert die Hauptleiste mit „Aktionsleiste 3 … 6“ auf ihre Seite
      Seite 7 … 10   Gestalt- und Haltungsleisten: die Hauptleiste wechselt dorthin, welche Klasse welche nutzt, sagen die
                     Client-Tabellen (ezCore.ActionSlots.BONUS_PAGES; Build 1.60.1.71427: Krieger 7–9, Druide 7 und 9 –
                     dazu 8 bis zum Spieltest –, Schurke 7)
      Seite 11, 12   Blizzards Sonderleisten (Gedankenkontrolle, Fahrzeug) – nie für ezBars
      Seite 13 … 15  Blizzards Aktionsleisten 6, 7, 8 (MultiBar5–7)

    „Automatisch“ nimmt Seiten, die weder eine sichtbare Blizzard-Leiste noch die Gestaltleisten der Klasse nutzen,
    und merkt sie sich je Charakter (ezBarsDB.chars[charKey].pages). Sie bleiben fest, auch wenn später eine
    Blizzard-Leiste dieselben Plätze zeigt – dann meldet ezBars die Überschneidung, „Plätze neu wählen“ löst sie.

    Der Plan der Plätze steht in ezCore (Core.ActionSlots, eine Quelle für ezMacro, ezBars und ezCombat): Plätze je
    Seite, nutzbare Plätze, Blizzards Zusatzleisten je Seite und die Gestalt- und Haltungsseiten je Klasse. Hier steht
    nur, was ezBars daraus macht (welche Seiten wählbar sind und in welcher Reihenfolge „Automatisch“ sucht).
]]

local AS = ezCore.ActionSlots

local Slots = {}
ns.Slots = Slots

Slots.PER_PAGE = AS.PER_PAGE
-- Seite → Blizzards Aktionsleiste { bar, visible, frame } (Verweis auf ezCore, keine eigene Kopie)
Slots.BLIZZARD = AS.BLIZZARD_PAGES
-- Klassen, deren Hauptleiste mit Gestalt oder Haltung auf Seite 7 … 10 wechselt (Verweis auf ezCore)
Slots.STANCE = AS.BONUS_PAGES

local function Contains(list, value)
    for _, entry in ipairs(list or {}) do
        if entry == value then return true end
    end
    return false
end

-- Wählbar: jede Seite, deren Plätze alle nutzbar sind (ezCore: keine Fahrzeug- und Sonderleisten), außer der
-- Hauptleiste (Seite 1) – also 2 … 10 und 13 … 15.
Slots.PAGES = {}
do
    local usable = {}
    for _, slot in ipairs(AS.USABLE) do usable[slot] = true end
    for page = 2, AS.PageOf(AS.MAX) do
        local all = true
        for _, slot in ipairs(AS.SlotsOfPage(page)) do
            if not usable[slot] then all = false end
        end
        if all then Slots.PAGES[#Slots.PAGES + 1] = page end
    end
end

-- Reihenfolge für „Automatisch“: nie gezeigte Seiten zuerst (Gestaltseiten, die die Klasse nicht nutzt, dann
-- Blizzards Leisten 6–8, dann 2, 3, 4, 5); Seite 2 (zweite Seite der Hauptleiste) nur von Hand.
Slots.AUTO_ORDER = {}
for _, page in ipairs({ 7, 8, 9, 10, 13, 14, 15, 6, 5, 3, 4 }) do
    if Contains(Slots.PAGES, page) then Slots.AUTO_ORDER[#Slots.AUTO_ORDER + 1] = page end
end

function Slots.Range(page)
    local slots = AS.SlotsOfPage(page)
    return slots[1], slots[#slots]
end

function Slots.IsAllowed(page) return Contains(Slots.PAGES, page) end

-- Nächste erlaubte Seite nach page (für Leisten mit mehr als 12 Knöpfen bei Seitenwahl von Hand).
function Slots.NextPage(page)
    for _, candidate in ipairs(Slots.PAGES) do
        if candidate > page then return candidate end
    end
    return nil
end

function Slots.Class() return ns.playerClass end

function Slots.IsStancePage(page, class)
    class = class or Slots.Class() or ""
    if AS.IsBonusPage(page, class) then return true end
    local learned = ns.db and ns.db.stancePages and ns.db.stancePages[class]
    return type(learned) == "table" and learned[page] == true
end

-- Dazulernen: Wechselt die Hauptleiste bei einer Klasse, die die Tabelle oben nicht kennt (oder auf einer Seite,
-- die dort fehlt), merkt ezBars die Seite für diese Klasse (ezBarsDB.stancePages) und meldet Überschneidungen.
-- Bonusleiste 1 … 4 = Seite 7 … 10 (ezCore.ActionSlots.BonusPage).
function Slots.LearnBonusBar()
    local class = Slots.Class()
    if not (class and ns.db) then return false end
    local page = AS.BonusPage()
    if not page or Slots.IsStancePage(page, class) then return false end
    ns.db.stancePages = type(ns.db.stancePages) == "table" and ns.db.stancePages or {}
    ns.db.stancePages[class] = type(ns.db.stancePages[class]) == "table" and ns.db.stancePages[class] or {}
    ns.db.stancePages[class][page] = true
    return true
end

-- Zeigt eine sichtbare Blizzard-Leiste diese Seite? Dann ihr Name, sonst nil.
function Slots.BlizzardUser(page)
    return AS.BarShown(page) and L.PAGE_BLIZZARD:format(AS.BLIZZARD_PAGES[page].bar) or nil
end

-- Namen der Gestalten bzw. Haltungen, mit denen die Hauptleiste der Klasse auf diese Seite wechselt (P3-ezBars-02): aus
-- den Client-Tabellen (ezCore.ClientData.StanceSpells, nach Blizzards Haltungsleiste), Namen in der Client-Sprache, jeder
-- Name einmal (die Ränge der Verstohlenheit heißen gleich). Alle, nicht nur die gelernten: Die Auswahl „Aktionsplätze“
-- entsteht einmal beim Einloggen und bliebe nach dem Lernen einer Gestalt sonst veraltet.
-- → „Katzengestalt“, „Terrorbärengestalt, Bärengestalt“ oder nil (keine Gestalt laut Tabelle, etwa eine Seite von Hand
-- oder eine dazugelernte)
function Slots.StanceNames(page, class)
    class = class or Slots.Class()
    local CD = ezCore.ClientData
    local spells = CD and CD.StanceSpells and CD.StanceSpells(class, page) or {}
    local list, seen = {}, {}
    for _, id in ipairs(spells) do
        local name = ezCore.SpellName(id)
        if name and not seen[name] then
            seen[name] = true
            list[#list + 1] = name
        end
    end
    return #list > 0 and table.concat(list, ", ") or nil
end

-- Name der Seite für die Auswahl und den Status. Seiten 7–10 heißen nur dann „Gestalt-/Haltungsleiste“, wenn die Klasse
-- sie nutzt (P3-ezBars-02), dann mit dem Namen der Gestalt; sonst „Seite n“ mit dem Hinweis, dass keine Gestalt/Haltung der
-- Klasse dorthin wechselt. Ohne bekannte Klasse (vor dem Einloggen) neutral „Gestalt-/Haltungsleiste n“.
function Slots.PageLabel(page)
    if page == 2 then return L.PAGE_2 end
    if Slots.BLIZZARD[page] then return L.PAGE_BLIZZARD:format(Slots.BLIZZARD[page].bar) end
    if page >= 7 and page <= 10 then
        if not Slots.Class() then return L.PAGE_STANCE:format(page - 6) end
        if not Slots.IsStancePage(page) then return L.PAGE_NO_STANCE:format(page) end
        local names = Slots.StanceNames(page)
        if names then return L.PAGE_STANCE_NAMED:format(page - 6, names) end
        return L.PAGE_STANCE:format(page - 6)
    end
    return tostring(page)
end

---------------------------------------------------------------------------
-- Seiten je Leiste
---------------------------------------------------------------------------

-- Anzahl Knöpfe einer Leiste (Spalten × Reihen, höchstens ns.MAX_BUTTONS = 12 × 12) und gewünschte Anzahl.
-- Wie viele davon einen Aktionsplatz bekommen, hängt an den freien Seiten (Slots.FreeButtons); der Rest bleibt leer.
function Slots.ButtonCount(n)
    local wanted = math.max(1, math.floor(ns.BarSetting(n, "Cols") or 1)) * math.max(1, math.floor(ns.BarSetting(n, "Rows") or 1))
    return math.min(wanted, ns.MAX_BUTTONS), wanted
end

function Slots.PagesNeeded(n)
    return math.ceil(Slots.ButtonCount(n) / Slots.PER_PAGE)
end

-- Von Hand gewählte erste Seite oder nil (= automatisch).
function Slots.ManualPage(n)
    local page = tonumber(ns.BarSetting(n, "Page"))
    if page and Slots.IsAllowed(page) then return page end
    return nil
end

local function ManualPages(n)
    local page = Slots.ManualPage(n)
    local pages = { page }
    for _ = 2, Slots.PagesNeeded(n) do
        page = page and Slots.NextPage(page)
        if page then pages[#pages + 1] = page end
    end
    return pages
end

-- Ist die Seite für „Automatisch“ frei? taken = { [Seite] = Leistennummer } der anderen Leisten.
function Slots.IsFree(page, taken, class)
    if taken and taken[page] then return false end
    if Slots.IsStancePage(page, class) then return false end
    if Slots.BlizzardUser(page) then return false end
    return true
end

-- Wählt count freie Seiten (Liste) oder nil, wenn nicht genug frei sind. partial = true: so viele, wie frei sind
-- (auch weniger oder keine) – damit baut ezBars die Leiste mit den freien Plätzen, der Rest bleibt leer.
function Slots.Allocate(count, taken, class, partial)
    local pages = {}
    for _, page in ipairs(Slots.AUTO_ORDER) do
        if #pages >= count then break end
        if Slots.IsFree(page, taken, class) then pages[#pages + 1] = page end
    end
    if #pages < count and not partial then return nil end
    return pages
end

-- Seiten aller Leisten dieses Charakters: { [n] = { Seite, … } }. Von Hand gewählte zuerst, dann die gemerkten
-- automatischen (auch abgeschalteter Leisten: dort liegen weiter ihre Zauber), zuletzt fehlende neu gewählt.
--
-- Resolve() rechnet nur (V-154): Tooltips, Status, /ezbars plaetze und die Schnittstelle fragen damit, ohne etwas zu
-- merken. Gemerkt wird allein mit commit = true – das rufen nur Bars.Apply und „Plätze neu wählen“. Ohne
-- Charakterdaten (vor dem Einloggen) wird nie gemerkt.
--
-- Wird eine Leiste kleiner, gibt sie ihre überzähligen Seiten frei (eine andere Leiste darf sie nehmen), merkt sie
-- sich aber als „frühere Seiten“ (char.spare[n]). Wächst sie wieder, bekommt sie zuerst diese zurück, soweit sie
-- noch frei sind – in derselben Reihenfolge, damit ihre Zauber wieder an derselben Stelle liegen.
function Slots.Resolve(commit)
    local char = ns.Char()
    local stored = char and char.pages or {}
    local spare = char and type(char.spare) == "table" and char.spare or {}
    local result, taken, missing, auto = {}, {}, {}, {}
    for n = 1, ns.MAX_BARS do
        if Slots.ManualPage(n) then
            result[n] = ManualPages(n)
            if #result[n] < Slots.PagesNeeded(n) then result[n].incomplete = true end     -- Seiten ab der gewählten reichen nicht
            if ns.BarSetting(n, "On") then
                for _, page in ipairs(result[n]) do taken[page] = taken[page] or n end
            end
        end
    end
    for n = 1, ns.MAX_BARS do
        if not result[n] then
            local keep = {}
            for _, page in ipairs(type(stored[n]) == "table" and stored[n] or {}) do
                if #keep < Slots.PagesNeeded(n) and Slots.IsAllowed(page) and not taken[page] then
                    keep[#keep + 1] = page
                    taken[page] = n
                end
            end
            result[n] = keep
            auto[n] = true
            if ns.BarSetting(n, "On") and #keep < Slots.PagesNeeded(n) then missing[#missing + 1] = n end
        end
    end
    for _, n in ipairs(missing) do
        local need = Slots.PagesNeeded(n)
        -- zuerst die früheren Seiten dieser Leiste, soweit noch frei
        for _, page in ipairs(type(spare[n]) == "table" and spare[n] or {}) do
            if #result[n] < need and Slots.IsAllowed(page) and Slots.IsFree(page, taken, Slots.Class()) then
                table.insert(result[n], page)
                taken[page] = n
            end
        end
        -- dann so viele Seiten wie frei; reicht es nicht, bekommt die Leiste die freien und der Rest bleibt leer
        local extra = Slots.Allocate(need - #result[n], taken, Slots.Class(), true)
        for _, page in ipairs(extra) do
            table.insert(result[n], page)
            taken[page] = n
        end
        if #result[n] < need then result[n].incomplete = true end
    end
    if commit and char then
        for n = 1, ns.MAX_BARS do
            if auto[n] then Slots.Remember(char, n, result[n]) end
        end
    end
    return result
end

-- Merkt die Seiten der Leiste n (nur aus Resolve(true)): char.pages[n] = Seiten, char.spare[n] = frühere Seiten,
-- die die Leiste gerade nicht nutzt (zuletzt abgegebene zuerst in ihrer alten Reihenfolge, dann ältere).
function Slots.Remember(char, n, pages)
    local old = type(char.pages[n]) == "table" and char.pages[n] or nil
    if not old and #pages == 0 then return false end
    local used, rest = {}, {}
    for _, page in ipairs(pages) do used[page] = true end
    local oldSpare = type(char.spare) == "table" and type(char.spare[n]) == "table" and char.spare[n] or {}
    for _, list in ipairs({ old or {}, oldSpare }) do
        for _, page in ipairs(list) do
            if not used[page] and Slots.IsAllowed(page) then
                used[page] = true
                rest[#rest + 1] = page
            end
        end
    end
    char.pages[n] = { unpack(pages) }
    if #rest > 0 or type(char.spare) == "table" then
        char.spare = type(char.spare) == "table" and char.spare or {}
        char.spare[n] = #rest > 0 and rest or nil
    end
    return true
end

-- Höchstzahl Knöpfe, die Leiste n gerade einen Aktionsplatz geben kann (je freie Seite 12, höchstens 12 × 12):
-- ihre eigenen Seiten plus die Seiten, die weder eine andere ezBars-Leiste, noch eine sichtbare Blizzard-Leiste,
-- noch die Gestalt-/Haltungsleisten der Klasse nutzen. Von Hand gewählt: die wählbaren Seiten ab der gewählten.
function Slots.FreeButtons(n, resolved)
    resolved = resolved or Slots.Resolve()
    local count = 0
    local manual = Slots.ManualPage(n)
    if manual then
        for _, page in ipairs(Slots.PAGES) do
            if page >= manual then count = count + 1 end
        end
    else
        local taken, own = {}, {}
        for m = 1, ns.MAX_BARS do
            -- wie Resolve: gemerkte Seiten abgeschalteter Leisten bleiben reserviert, von Hand gewählte nur, wenn an
            if m ~= n and (not Slots.ManualPage(m) or ns.BarSetting(m, "On")) then
                for _, page in ipairs(resolved[m] or {}) do taken[page] = m end
            end
        end
        for _, page in ipairs(resolved[n] or {}) do own[page] = true end
        for _, page in ipairs(Slots.PAGES) do
            if own[page] or (Contains(Slots.AUTO_ORDER, page) and Slots.IsFree(page, taken)) then count = count + 1 end
        end
    end
    return math.min(count * Slots.PER_PAGE, ns.MAX_BUTTONS)
end

-- Fehlende Plätze der eingeschalteten Leisten: { { n, count = Knöpfe, slots = Plätze, empty = leere Felder }, … }
function Slots.Shortages(resolved)
    resolved = resolved or Slots.Resolve()
    local list = {}
    for n = 1, ns.MAX_BARS do
        if ns.BarSetting(n, "On") then
            local count = Slots.ButtonCount(n)
            local slots = math.min(#(resolved[n] or {}) * Slots.PER_PAGE, count)
            if slots < count then list[#list + 1] = { n = n, count = count, slots = slots, empty = count - slots } end
        end
    end
    return list
end

function Slots.ShortageText(entry)
    return L.SHORT:format(ns.BarName(entry.n), entry.count, entry.slots, entry.empty)
end

function Slots.PagesFor(n)
    return Slots.Resolve()[n] or {}
end

-- Aktionsplatz für Knopf i einer Leiste mit diesen Seiten (oder nil, wenn die Seiten nicht reichen).
function Slots.SlotFor(pages, i)
    local page = pages[math.ceil(i / Slots.PER_PAGE)]
    if not page then return nil end
    return AS.SlotsOfPage(page)[((i - 1) % Slots.PER_PAGE) + 1]
end

-- Gemerkte automatische Seiten dieses Charakters vergessen und neu wählen.
function Slots.Reallocate()
    local char = ns.Char()
    if char then char.pages, char.spare = {}, nil end
    return Slots.Resolve(true)
end

---------------------------------------------------------------------------
-- Überschneidungen und Übersicht
---------------------------------------------------------------------------

-- Meldungen für alle sichtbaren Leisten: andere ezBars-Leiste, sichtbare Blizzard-Leiste, Gestaltleiste, zu wenig Plätze.
function Slots.Conflicts(resolved)
    resolved = resolved or Slots.Resolve()
    local list, owner = {}, {}
    for n = 1, ns.MAX_BARS do
        if ns.BarSetting(n, "On") then
            local pages = resolved[n] or {}
            local count, wanted = Slots.ButtonCount(n)
            local slots = math.min(#pages * Slots.PER_PAGE, count)
            if slots < count then
                list[#list + 1] = Slots.ShortageText({ n = n, count = count, slots = slots, empty = count - slots })
            end
            if wanted > count then list[#list + 1] = L.TRIMMED:format(ns.BarName(n), ns.MAX_BUTTONS, count, wanted) end
            for _, page in ipairs(pages) do
                local first, last = Slots.Range(page)
                if owner[page] then
                    list[#list + 1] = L.CONFLICT_BAR:format(ns.BarName(owner[page]), ns.BarName(n), first, last)
                else
                    owner[page] = n
                end
                local blizzard = Slots.BlizzardUser(page)
                if blizzard then list[#list + 1] = L.CONFLICT_BLIZZARD:format(ns.BarName(n), blizzard, first, last) end
                if Slots.IsStancePage(page) then list[#list + 1] = L.CONFLICT_STANCE:format(ns.BarName(n), first, last) end
            end
        end
    end
    return list
end

-- Zustand einer Seite für /ezbars plaetze.
function Slots.PageState(page, resolved)
    resolved = resolved or Slots.Resolve()
    local users = {}
    for n = 1, ns.MAX_BARS do
        if ns.BarSetting(n, "On") and Contains(resolved[n], page) then users[#users + 1] = ns.BarName(n) end
    end
    local states = {}
    if #users > 0 then states[#states + 1] = L.PAGE_STATE_EZBARS:format(table.concat(users, ", ")) end
    local blizzard = Slots.BlizzardUser(page)
    if blizzard then states[#states + 1] = L.PAGE_STATE_BLIZZARD:format(blizzard) end
    if Slots.IsStancePage(page) then states[#states + 1] = L.PAGE_STATE_STANCE end
    return #states > 0 and table.concat(states, "; ") or L.PAGE_STATE_FREE
end

-- Einträge für die Auswahl „Aktionsplätze“ (Wert als Text, wie Blizzards Dropdown-Einstellungen).
function Slots.DropdownValues()
    local values = { { "auto", L.PAGE_AUTO } }
    for _, page in ipairs(Slots.PAGES) do
        local first, last = Slots.Range(page)
        values[#values + 1] = { tostring(page), L.PAGE_LABEL:format(first, last, Slots.PageLabel(page)) }
    end
    return values
end

-- Für ns.API: Leisten mit Anordnung und Plätzen dieses Charakters.
function Slots.Describe()
    local resolved, list = Slots.Resolve(), {}
    for n = 1, ns.MAX_BARS do
        local count = Slots.ButtonCount(n)
        local slots = {}
        for i = 1, count do slots[#slots + 1] = Slots.SlotFor(resolved[n] or {}, i) end
        list[#list + 1] = {
            index = n, name = ns.BarName(n), shown = ns.BarSetting(n, "On") == true,
            cols = ns.BarSetting(n, "Cols"), rows = ns.BarSetting(n, "Rows"), buttons = count, slots = slots,
            empty = count - #slots,         -- Felder ohne Aktionsplatz (zu wenig freie Seiten)
        }
    end
    return list
end

function Slots.UsedSlots()
    local used = {}
    for _, bar in ipairs(Slots.Describe()) do
        if bar.shown then
            for _, slot in ipairs(bar.slots) do used[slot] = used[slot] or bar.index end
        end
    end
    return used
end

---------------------------------------------------------------------------
-- Blizzards Zauberbuch und ezBars-Leisten (Spielprüfung „zauberbuch“)
---------------------------------------------------------------------------

--[[
    Blizzards Zauberbuch prüft für jeden Zauber, ob er auf einer aktiven Aktionsleiste liegt, und kennt dabei nur
    Blizzards eigene Leisten (wow-ui-source forever, Build 1.60.1.71309: Blizzard_PlayerSpells/SpellBook/
    Blizzard_SpellBookItem.lua, UpdateActionBarStatus und die Tooltip-Zeile; Blizzard_ActionBar/Shared/
    ActionButtonUtil.lua, AddPlayerActionBarsContainingSlots und GetActionBarStatusFromMkbBars):
      Seiten 3–6, 13–15  zählen als Blizzards Aktionsleiste dieser Seite, aktiv nur, wenn sie eingeschaltet ist – sonst
                         „OnDisabledActionBar“ (TALENT_BUTTON_TOOLTIP_ON_DISABLED_ACTIONBAR: verborgene Leiste)
      Seiten 7–10        Haltungsleiste, wenn C_ActionBar.GetBonusBarIndexForSlot einen Wert liefert, aktiv nur in dieser
                         Haltung – sonst „OnInactiveBonusBar“ (…_ON_INACTIVE_BONUSBAR: andere Haltung); ohne Wert liegt
                         der Zauber für Blizzard auf keiner Leiste (Seite 7 und höher fehlen in VIEWABLE_ACTION_BAR_PAGES):
                         „MissingFromAllBars“ (…_NOT_ON_ACTION_BAR), und nur dann leuchtet er im Zauberbuch
      Seite 2            Hauptleiste, zweite Seite: aktiv
    Taint-sicher ändern lässt sich das nicht; ezBars erklärt es im Tooltip von „Aktionsplätze“ und in der Erklärblase
    „Aktionsplätze“. Welcher Zweig auf den Seiten 7–10 greift, entscheidet der Client – die Spielprüfung zeigt es: je
    Seite einer eingeschalteten Leiste die Blizzard-Leiste bzw. GetBonusBarIndexForSlot und für den ersten Zauber der
    Seite Blizzards Status (wie das Zauberbuch über SpellSearchUtil.GetActionbarStatusForSpell: ohne fremde Leisten, mit
    Haltungsleisten), dazu die übrigen Plätze dieses Zaubers außerhalb der Seite – Blizzard zählt sie mit, eine aktive
    Blizzard-Leiste überdeckt den Status der Seite. Nur lesen; Ausgabe deutsch wie alle Diagnosen. out(beschriftung, wert)
    wie bei ezCore.Debug.AddCheck.
]]
local function StatusName(status, names, tipOf)
    if ezCore.IsSecret(status) or status == nil then return status end    -- out zeigt „gesperrt“ bzw. „nil“
    local text = tostring(names[status] or status)
    local tip = type(tipOf) == "function" and ezCore.Plain((ezCore.Call(tipOf, status))) or nil
    if type(tip) == "string" and tip ~= "" then text = text .. " („" .. tip .. "“)" end
    return text
end

-- Weitere Plätze desselben Zaubers außerhalb dieser Seite. Blizzards Status zählt alle mit (GetMkbActionBarsForSpell
-- holt sie über C_ActionBar.FindSpellActionButtons(spellID, Enum.ActionBarSet.Mkb), GetActionBarStatusFromMkbBars gibt
-- „NotMissing“, sobald einer davon auf einer aktiven Leiste liegt; ActionButtonUtil.lua, Build 1.60.1.71309) – liegt
-- der Zauber auch auf einer Blizzard-Leiste, sagt der Status womöglich nichts über die ezBars-Seite. own: Plätze dieser
-- Seite; used: Slots.UsedSlots() (Platz → ezBars-Leiste). → Text, bei gesperrter Liste der Wert selbst („gesperrt“)
local function OtherSlots(spellID, own, used)
    local find = (C_ActionBar or {}).FindSpellActionButtons
    if type(find) ~= "function" then return "C_ActionBar.FindSpellActionButtons fehlt" end
    local enum = rawget(_G, "Enum")
    local mkb = type(enum) == "table" and type(enum.ActionBarSet) == "table" and enum.ActionBarSet.Mkb or 1  -- Mkb = 1
    local found = ezCore.Call(find, spellID, mkb)
    if ezCore.IsSecret(found) then return found end
    local parts, outside = {}, false
    for _, slot in ipairs(type(found) == "table" and found or {}) do
        if ezCore.IsSecret(slot) then
            parts[#parts + 1], outside = "gesperrt", true
        elseif type(slot) == "number" and not own[slot] then
            if used[slot] then
                parts[#parts + 1] = ("Platz %d (ezBars-Leiste %d)"):format(slot, used[slot])
            else
                parts[#parts + 1], outside = ("Platz %d (nicht ezBars)"):format(slot), true
            end
        end
    end
    if #parts == 0 then return "keine" end
    local text = table.concat(parts, ", ") .. " – Blizzards Status zählt diese Plätze mit"
    if outside then text = text .. "; für die Prüfung den Zauber nur auf ezBars-Plätze legen" end
    return text
end

function Slots.SpellbookCheck(out)
    local api = C_ActionBar or {}
    local util, search = rawget(_G, "ActionButtonUtil"), rawget(_G, "SpellSearchUtil")
    local statusOf = type(util) == "table" and util.GetActionBarStatusForSpell or nil
    local tipOf = type(search) == "table" and search.GetTooltipForActionBarStatus or nil
    local names = {}
    if type(util) == "table" and type(util.ActionBarActionStatus) == "table" then
        for name, value in pairs(util.ActionBarActionStatus) do names[value] = name end
    end
    out("Haltungsleiste jetzt (C_ActionBar.GetBonusBarIndex)", (ezCore.Call(api.GetBonusBarIndex)))
    local resolved, any, used = Slots.Resolve(), false, Slots.UsedSlots()
    for n = 1, ns.MAX_BARS do
        if ns.BarSetting(n, "On") then
            for _, page in ipairs(resolved[n] or {}) do
                any = true
                local slots = AS.SlotsOfPage(page)
                local label = ("Leiste %d, Plätze %d–%d"):format(n, slots[1], slots[#slots])     -- Diagnose: deutsch
                local blizzard = Slots.BLIZZARD[page]
                if blizzard then
                    out(label .. (": Blizzards Aktionsleiste %d eingeschaltet"):format(blizzard.bar), AS.BarShown(page) == true)
                else
                    out(label .. (": GetBonusBarIndexForSlot(%d)"):format(slots[1]),
                        (ezCore.Call(api.GetBonusBarIndexForSlot, slots[1])))
                end
                local spellID, where
                for _, slot in ipairs(slots) do
                    spellID = AS.SpellID(slot)
                    if spellID then where = slot break end
                end
                if not spellID then
                    out(label .. ": erster Zauber", "keiner – einen Zauber auf diese Plätze ziehen")
                elseif type(statusOf) ~= "function" then
                    out(label .. ": Status im Zauberbuch", "ActionButtonUtil fehlt")
                else
                    local status = ezCore.Call(statusOf, spellID, true, false)
                    out(("%s: Zauber %s auf Platz %d, Status im Zauberbuch"):format(label, tostring(spellID), where),
                        StatusName(status, names, tipOf))
                end
                if spellID then
                    local own = {}
                    for _, slot in ipairs(slots) do own[slot] = true end
                    out(label .. ": derselbe Zauber auch auf", OtherSlots(spellID, own, used))
                end
            end
        end
    end
    if not any then out("Hinweis", "keine ezBars-Leiste eingeschaltet") end
end

---------------------------------------------------------------------------
-- Gestalt- und Haltungsseiten im Spiel (Spielprüfung „haltungsseiten“, P3-ezBars-02)
---------------------------------------------------------------------------

-- Welche Seiten 7–10 ezBars für die Klasse freihält und woher (Client-Tabellen, von Hand in ezCore, im Spiel
-- dazugelernt), je Seite der Name der Gestalt laut Client, und was der Client gerade meldet: Haltungsleiste
-- (C_ActionBar.GetBonusBarIndex), Gestalt (GetShapeshiftForm, dazu ihr Zauber über GetShapeshiftFormInfo) und ob der
-- Charakter verstohlen ist (IsStealthed). Für den Druiden beim Schleichen in Katzengestalt: Meldet der Client dann
-- Seite 8 (GetBonusBarIndex nennt die Seite, wie Blizzards ActionBarController sie als „actionpage“ setzt), stimmt die
-- Seite von Hand (ezCore.ActionSlots.EXTRA_BONUS_PAGES). Nur lesen, auch im Kampf; Ausgabe deutsch wie alle
-- Diagnosen. out(beschriftung, wert) wie bei ezCore.Debug.AddCheck.
local function PageList(list)
    local copy = {}
    for _, page in ipairs(list or {}) do copy[#copy + 1] = page end
    table.sort(copy)
    return #copy > 0 and table.concat(copy, ", ") or "keine"
end

function Slots.StanceCheck(out)
    local class = Slots.Class() or "?"
    local CD = ezCore.ClientData
    out("Klasse", class)
    local fromClient = CD and CD.StancePages and CD.StancePages(class)
    out("Seiten laut Client-Tabellen", fromClient and PageList(fromClient) or "keine Tabelle geladen")
    out("Seiten von Hand (bis zum Spieltest)", PageList((AS.EXTRA_BONUS_PAGES or {})[class]))
    local learned = {}
    local db = ns.db and type(ns.db.stancePages) == "table" and ns.db.stancePages[class]
    for page, on in pairs(type(db) == "table" and db or {}) do
        if on == true then learned[#learned + 1] = page end
    end
    out("Seiten im Spiel dazugelernt", PageList(learned))
    for _, page in ipairs(AS.BONUS_PAGES[class] or {}) do
        local extra = AS.IsExtraBonusPage and AS.IsExtraBonusPage(page, class)
        out(("Seite %d (Plätze %d–%d)"):format(page, Slots.Range(page)), Slots.StanceNames(page, class)
            or (extra and "keine Gestalt laut Tabelle, von Hand freigehalten" or "keine Gestalt laut Tabelle"))
    end
    local api = C_ActionBar or {}
    out("Haltungsleiste jetzt (C_ActionBar.GetBonusBarIndex)", (ezCore.Call(api.GetBonusBarIndex)))
    out("Seite der Hauptleiste mit Haltung (ActionSlots.BonusPage)", AS.BonusPage() or "keine")
    local form = ezCore.Call(rawget(_G, "GetShapeshiftForm"))
    out("Gestalt jetzt (GetShapeshiftForm)", form)
    local index = ezCore.Num(form)
    if index and index > 0 then
        local _, _, _, spellID = ezCore.Call(rawget(_G, "GetShapeshiftFormInfo"), index)
        if ezCore.IsSecret(spellID) then
            out("Zauber der Gestalt", spellID)
        elseif type(spellID) == "number" then
            out("Zauber der Gestalt", ("%d (%s)"):format(spellID, ezCore.SpellName(spellID) or "?"))
        end
    end
    out("Verstohlen (IsStealthed)", (ezCore.Call(rawget(_G, "IsStealthed"))))
    if class == "DRUID" then
        out("Hinweis", "in Katzengestalt schleichen und erneut prüfen – meldet „Haltungsleiste jetzt“ dann 8, stimmt die "
            .. "Seite von Hand; meldet sie 7, ist Seite 8 frei")
    end
end

if ezCore.Debug and ezCore.Debug.AddCheck then
    ezCore.Debug.AddCheck("zauberbuch", {
        owner = "ezBars",
        title = "Was Blizzards Zauberbuch über Zauber auf ezBars-Leisten sagt (Blizzard-Leiste bzw. Haltungsleiste je Seite, Status des ersten Zaubers und seine übrigen Plätze)",
        run = function(out) Slots.SpellbookCheck(out) end,
    })
    ezCore.Debug.AddCheck("haltungsseiten", {
        owner = "ezBars",
        title = "Welche Gestalt- und Haltungsseiten ezBars freihält (Client-Tabellen, von Hand, dazugelernt) und welche Haltungsleiste der Client gerade meldet",
        combat = true,
        run = function(out) Slots.StanceCheck(out) end,
    })
end
