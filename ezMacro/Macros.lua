local _, ns = ...
local L = ns.L
local Core = ezCore

-- Die eigenen Makros in Blizzards Makroverwaltung: auflisten, finden, welche auf keiner Leiste liegen,
-- löschen und als Text teilen. Angelegt und geändert wird über Import.lua (eine Stelle für CreateMacro/EditMacro).
local Macros = {}
ns.Macros = Macros

-- Aktionsplätze liest ezCore (Core.ActionSlots, eine Stelle für ezMacro, ezBars und ezCombat), Klick-Zauber
-- ebenfalls (Core.ClickBindings).
local AS = Core.ActionSlots

-- Alle Makros: { index, name, icon, body, perChar, dup, dups }. scope: nil = beide, "account", "char".
-- body ist der Text in Blizzards Makro; für lange Makros liefert ns.Import.BodyOf(index) den ganzen Text.
-- Blizzard verbietet gleiche Namen im selben Bereich nicht (Blizzard_MacroIconSelector.lua, OkayButton_OnClick: nur „"“
-- wird entfernt, Zweig forever b71427). Tragen mehrere Makros eines Bereichs denselben Namen, zählt dup sie in
-- Index-Reihenfolge (1, 2 …) und dups nennt ihre Zahl; bei eindeutigen Namen fehlen beide (P4-ezMacro-01).
function Macros.All(scope)
    local list = {}
    if type(GetMacroInfo) ~= "function" then return list end
    local numAccount, maxAccount, numChar = ns.Import.Counts()
    local same = {}
    local function Add(index, perChar)
        local name, icon, body = GetMacroInfo(index)
        if type(name) == "string" then
            local macro = { index = index, name = name, icon = icon, body = body or "", perChar = perChar }
            list[#list + 1] = macro
            local key = (perChar and "c:" or "a:") .. name
            same[key] = same[key] or {}
            table.insert(same[key], macro)
        end
    end
    if scope ~= "char" then
        for index = 1, numAccount do Add(index, false) end
    end
    if scope ~= "account" then
        for index = maxAccount + 1, maxAccount + numChar do Add(index, true) end
    end
    for _, group in pairs(same) do
        if #group > 1 then
            for n, macro in ipairs(group) do macro.dup, macro.dups = n, #group end
        end
    end
    return list
end

-- Steht an dieser Nummer noch das erwartete Makro? Name und Bereich müssen stimmen, dazu – wenn angegeben – der Text,
-- wie er in Blizzards Makro steht oder (lange Makros) ganz (ns.Import.BodyOf). Für alles, was ein Makro über eine
-- gemerkte Nummer ändert oder löscht: Zwischen Lesen und Schreiben kann sich die Nummer verschoben haben, und ein
-- gleichnamiges Makro im selben Bereich darf nie getroffen werden (P4-ezMacro-01).
function Macros.Is(index, name, perChar, body)
    if type(index) ~= "number" or type(name) ~= "string" or type(GetMacroInfo) ~= "function" then return false end
    if GetMacroInfo(index) ~= name then return false end
    local _, maxAccount = ns.Import.Counts()
    if (index > maxAccount) ~= (perChar and true or false) then return false end
    if body ~= nil and ns.Import.RawBody(index) ~= body and ns.Import.BodyOf(index) ~= body then return false end
    return true
end

-- Index eines Makros mit diesem Namen, nur im gewünschten Bereich (Charakter oder allgemein).
function Macros.Find(name, perChar)
    for _, macro in ipairs(Macros.All(perChar and "char" or "account")) do
        if macro.name == name then return macro.index end
    end
    return nil
end

-- Namen der Makros, die auf einem Aktionsplatz liegen (alle 180, auch Sonderleisten). Neuere Clients melden
-- bei Makros, die einen Zauber zeigen, dessen ID statt des Makro-Index – deshalb zählt der Name (Text des Platzes).
function Macros.OnBars()
    local names, indexes = {}, {}
    for slot = 1, AS.MAX do
        local info = AS.Info(slot)
        if info and info.kind == "macro" then
            if info.text then names[info.text] = true end
            if type(info.id) == "number" and info.subType == nil then indexes[info.id] = true end
        end
    end
    return names, indexes
end

local function KeyBound(name)
    if type(GetBindingKey) ~= "function" then return false end
    local ok, key = pcall(GetBindingKey, "MACRO " .. name)
    return ok and key ~= nil
end

-- Makros, die als Blizzards Klick-Zauber belegt sind: { [Makronummer] = true }. Über ezCores Klick-Zauber-Dienst;
-- ein älteres ezCore ohne ihn liefert dasselbe über ActionSlots.
local function MacroClicks()
    local CB = Core.ClickBindings
    if type(CB) == "table" and type(CB.IDs) == "function" then return CB.IDs("macro") end
    return AS.ClickBindings("macro")
end

-- Makros, die auf keiner Leiste liegen und auch nicht per Taste oder Klick-Zauber belegt sind.
function Macros.Unused()
    local names, indexes = Macros.OnBars()
    local clicks = MacroClicks()   -- Makros als Blizzards Klick-Zauber
    local list = {}
    for _, macro in ipairs(Macros.All()) do
        if not names[macro.name] and not indexes[macro.index] and not clicks[macro.index] and not KeyBound(macro.name) then
            list[#list + 1] = macro
        end
    end
    return list
end

-- Nummer für Löschen und Aufnehmen: mit gemerkter Nummer (index, dazu body: der damals gelesene Text) nur, wenn dort
-- noch dasselbe Makro steht – sonst nil und eine Meldung; ohne Nummer wie früher das erste Makro dieses Namens im
-- Bereich. Über den Namen allein träfe es bei gleichnamigen Makros das erste statt des gewählten (P4-ezMacro-01).
local function Target(name, perChar, index, body)
    if index == nil then return Macros.Find(name, perChar) end
    if Macros.Is(index, name, perChar, body) then return index end
    ns.Print(L.MSG_MACRO_MOVED:format(tostring(name)))
    return nil
end

-- Löscht ein Makro. Der Index verschiebt sich, solange Fenster offen sind: ohne index über den Namen, mit index (und
-- body) nur, wenn dort noch dieses Makro steht (Macros.Is). Nur außerhalb des Kampfes.
function Macros.Delete(name, perChar, index, body)
    if ns.InCombat() then
        ns.CombatNotice()
        return false
    end
    index = Target(name, perChar, index, body)
    if not index or type(DeleteMacro) ~= "function" then return false end
    local body = ns.Import.RawBody(index)
    DeleteMacro(index)
    if ns.Long then ns.Long.Release(body) end
    ns.Print(L.MSG_DELETED:format(name))
    ns.SettingChanged("macros")
    return true
end

-- Hängt ein vorhandenes Makro an den Mauszeiger (zum Ablegen auf einer Leiste); index und body wie bei Delete.
function Macros.PickUp(name, perChar, index, body)
    if ns.InCombat() then
        ns.CombatNotice()
        return false
    end
    index = Target(name, perChar, index, body)
    if not index or type(PickupMacro) ~= "function" then return false end
    ClearCursor()
    PickupMacro(index)
    return true
end

---------------------------------------------------------------------------
-- Als Text teilen: Die erste Zeile ist ein Kommentar mit dem Namen. Blizzard überspringt solche Zeilen,
-- der Text lässt sich also auch ohne ezMacro direkt in die Makroverwaltung kopieren.
---------------------------------------------------------------------------

local SHARE_PREFIX = "# ezMacro: "

function Macros.ShareText(name, body)
    return SHARE_PREFIX .. tostring(name or "") .. "\n" .. tostring(body or "")
end

-- Liefert Name (oder nil, wenn der Text keinen nennt) und Makrotext.
function Macros.ParseShareText(text)
    text = ns.Import.CleanBody(text):gsub("^%s*\n", "")
    local first, rest = text:match("^([^\n]*)\n?(.*)$")
    local name = first and first:match("^#%s*ezMacro:%s*(.-)%s*$")
    if name then
        return name ~= "" and name or nil, rest
    end
    return nil, text
end

-- Dialog mit dem Text zum Kopieren (Strg+C), z. B. für Gilde oder Discord.
function ns.Share(name, body)
    return ns.UI.TextDialog({
        title = L.SHARE_TITLE:format(name or ""),
        hint = L.SHARE_HINT,
        text = Macros.ShareText(name, body),
        select = true,
    })
end
