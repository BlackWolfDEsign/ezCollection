local _, ns = ...
local L = ns.L
local Glow = ns.Glow
local Core = ezCore

-- Eigene Buffs laufen aus (Spieltest: „auslaufen einer Fähigkeit wird nicht angezeigt“, z. B. Dämonenhaut):
-- Kurz vor dem Ende leuchtet der Aktionsknopf, der den Buff neu wirkt, in der Farbe „Buff fehlt“ (ezCore.GLOW_KINDS,
-- Art "missing"); auf Wunsch steht sein Symbol am Symbolplatz in der Bildschirmmitte („Dämonenhaut läuft aus“,
-- Rang 2 nach einem auslaufenden DoT). Ist er ausgelaufen, leuchtet der Knopf weiter, bis der Buff wieder wirkt
-- (höchstens eine Minute).
-- Gemeldet werden nur Buffs, die du selbst auf dich gewirkt hast und deren Zauber auf einer Aktionsleiste liegt –
-- so meldet sich kein Proc (Freizauber, Schattentrance …). Liegt der Zauber noch in der Abklingzeit (Schildwall,
-- Sprint …), schweigt ezCombat: neu wirken geht dann nicht. Gerechnet wird nur mit offenen Werten aus
-- ezCore.Auras.Scan. Sind deine Auren gesperrt (im Kampf üblich), gilt für einen vorher offen gelesenen Buff die
-- zuletzt gelesene Ablaufzeit weiter, solange das Spiel seine Instanz-ID nennt – so warnt ezCombat auch im Kampf vor
-- dem Ende der Dämonenhaut von vor dem Kampf. Fehlt die Instanz, ist der Buff weg (kurz vor seinem Ende: ausgelaufen).
-- Gibt das Spiel die Auren gar nicht heraus (die Abfrage wirft: ezCore.Auras, „ohne Zugriff“; Proben 14.11. und
-- 23.11.2026: im Kampf), kommt keine Warnung. Ebenso für das, was im Kampf neu gewirkt wird (weder Name noch
-- Ablaufzeit bekannt). Beides sagt /ezk status.
-- Mit „Mitzählen, wenn das Spiel Werte sperrt“ (rotationEstimate, ab Werk aus, die eine Abfrage:
-- RotationState.Estimating; Entscheidung des Nutzers vom 29.11.2026, wörtlich „ja mach“) gilt für einen vorher offen
-- gelesenen Buff die zuletzt gelesene Ablaufzeit auch ohne Auskunft über seine Instanz weiter. Das ist gezählt, nicht
-- gelesen: Entfernt jemand den Buff vorher, kommt die Warnung trotzdem; die Meldung trägt „gezählt“, und nach seiner
-- Ablaufzeit gilt er als ausgelaufen. Im Kampf neu Gewirktes bleibt auch damit unbekannt: Ein Zauber auf einen
-- Mitspieler (Machtwort: Seelenstärke, Segen, Mal der Wildnis …) meldet dasselbe Ereignis wie einer auf dich, und im
-- Kampf ist das nicht zu unterscheiden (Review 29.11.2026). Ein Buff, den ezCombat nie offen lesen konnte, ebenso.
-- ezBuff meldet fehlende Buffs außerhalb des Kampfes an Blizzards Buff-Leiste; ezCombat warnt am Aktionsknopf,
-- auch im Kampf, in den letzten Sekunden. Ist ezBuff für einen Buff zuständig (Watches) und meldet ihn gerade selbst
-- (außerhalb des Kampfes), leuchtet dort ezBuffs „fehlt“ – ezCombat meldet denselben Knopf dann nicht zusätzlich an (CB-40, Vollprüfung V-105; Entscheidung 13.11.2026 „ezBuff ist die eine Stelle“). Im Kampf schweigt
-- ezBuff, dann warnt ezCombat allein; die Anzeige über dem Charakter bleibt ezCombats.
local Buffs = {}
ns.Buffs = Buffs

local MIN_DURATION = 5      -- Sekunden: kürzere Auren sind Procs, nichts zum Erneuern
local GONE_HOLD = 60        -- Sekunden: so lange leuchtet ein ausgelaufener Buff nach
local NATURAL_END = 0.5     -- Sekunden: verschwindet ein Buff so kurz vor seinem Ende, ist er ausgelaufen
local TICK = 0.25

local tracked = {}          -- [Name] = Aura (Felder wie ezCore.Auras.Scan), zuletzt offen gesehen; stale = gesperrt
                            -- und unbekannt (keine Warnung); recast = seit dem letzten offenen Lesen neu gewirkt;
                            -- counted = ohne Auskunft über die Instanz, Ablaufzeit gezählt (Mitzählen)
local gone = {}             -- [Name] = { at, icon, expires, counted } von selbst ausgelaufen (counted: nach der Zählung)
local announced = {}        -- [Name] = Ablaufzeit, für die das Symbol schon aufgesprungen ist
local demoUntil = 0

-- „Mitzählen, wenn das Spiel Werte sperrt“ an? Gefragt wird die eine Stelle beim Motor (RotationState.Estimating).
local function Counting()
    local State = ns.RotationState
    return State ~= nil and State.Estimating ~= nil and State.Estimating() == true
end

---------------------------------------------------------------------------
-- Lesen
---------------------------------------------------------------------------

-- Ab welcher Restzeit warnen: dieselbe Regel wie für DoTs (Auras.WarnRule, Spieltest vom 15.12.2026 – „Siegel des
-- Furors“): die eine feste Warnzeit (Einstellung dotWarn) plus Zauberzeit, bei kurzen Buffs (Zerhäckseln, Erneuerung
-- auf dir) höchstens 30 % der Dauer; ein Pandemie-Fenster nur, wenn das Spiel offen einen Übertrag über 0 meldet.
-- Bis dahin galt eine eigene Warnzeit für Buffs (buffWarn, ab Werk 10 s).
function Buffs.WarnAt(aura)
    return (ns.Auras.WarnRule(aura, "player"))
end

-- Zauber auf allen Aktionsleisten (auch verborgenen): { [Name] = true }
function Buffs.BarSpells()
    local names = {}
    for _, button in ipairs(Glow.Buttons()) do
        local name = Glow.SpellOf(button)
        if name then names[name] = true end
    end
    return names
end

-- Gezählt („Mitzählen“): Ohne Auskunft über seine Instanz gilt für einen gesperrten Buff die zuletzt offen gelesene
-- Ablaufzeit weiter; danach ist er ausgelaufen. Neu gewirkt (recast) bleibt er unbekannt (Dateikopf). Rückgabe wie
-- LockedState; ohne „Mitzählen“ "unknown". Eine eigene, schmale Zählung neben RotationState.OwnAura: Sie rechnet nur
-- mit der letzten offenen Lesung des Buffs – OwnAura führt diese Lesung nur, solange die Rotation bewertet, und zählt
-- zusätzlich ab dem eigenen Zauber, was hier aus dem Grund im Dateikopf nicht geht.
local function Counted(old, now)
    if old.recast or not Counting() then return "unknown" end
    local expires = ns.Num(old.expires)
    if not expires then return "unknown" end
    if expires <= now then return "gone", expires end
    return "counted", expires
end

-- Gesperrt gelesen: Was weiß ezCombat noch über einen vorher offen gelesenen Buff? Rückgabe: Zustand und – bei
-- "counted" und gezähltem "gone" – die Ablaufzeit.
--   "kept"    – seine Instanz-ID liegt noch: Die zuletzt offen gelesene Ablaufzeit gilt weiter.
--   "gone"    – seine Instanz-ID fehlt: Der Buff ist weg (wie offen gelesen); gezählt: seine Ablaufzeit ist vorbei.
--   "counted" – nur mit „Mitzählen“: keine Auskunft über die Instanz, nicht neu gewirkt – die zuletzt offen gelesene
--               Ablaufzeit gilt gezählt weiter (Counted).
--   "unknown" – keine Instanz-IDs vom Spiel, keine gemerkte Instanz (ohne „Mitzählen“), oder der Buff wurde seit dem
--               letzten offenen Lesen neu gewirkt (die neue Ablaufzeit kennt ezCombat nicht – nie raten): keine Warnung.
local function LockedState(old, present, now)
    if present and old.instance then
        if not present[old.instance] then return "gone" end
        if old.recast then return "unknown" end
        return "kept"
    end
    return Counted(old, now)
end

-- Nicht mehr beobachten; verschwand der Buff kurz vor seinem Ende (counted: nach seiner gezählten Ablaufzeit), ist
-- er ausgelaufen.
local function Forget(name, old, expires, now, counted)
    if expires - now <= NATURAL_END then
        gone[name] = { at = now, icon = old.icon, expires = expires, counted = counted or nil }
    end
    tracked[name] = nil
end

-- Eigene Buffs neu lesen. Rückgabe: Anzahl gesperrter Auren.
function Buffs.Scan()
    local now = GetTime()
    -- Ganz gesperrte Auren zählt ezCore über ihre Instanz-IDs mit (seit ezCore 1.8.0), soweit das Spiel sie herausgibt.
    local auras, secret, ids, unread = Core.Auras.Scan("player", "HELPFUL|PLAYER")
    if secret > 0 then ns.NoteSecret("buffs") end
    -- Unlesbar (Instanz-ID da, keine Daten; oder gar kein Zugriff) zählt wie gesperrt: „nicht in der Liste“ heißt dann
    -- nicht „liegt nicht“.
    unread = ns.Num(unread) or 0
    local locked = secret > 0 or unread > 0
    local present           -- [Instanz-ID] = true; nil, wenn das Spiel keine Instanz-IDs nennt
    if type(ids) == "table" and #ids > 0 then
        present = {}
        for _, id in ipairs(ids) do present[id] = true end
    end
    if unread > 0 and not present then ns.NoteSecret("buffsUnread") end
    local seen = {}
    for _, aura in ipairs(auras) do
        if aura.name and aura.expires and aura.duration and aura.duration >= MIN_DURATION then
            seen[aura.name] = aura
        end
    end
    for name, old in pairs(tracked) do
        if not seen[name] then
            local state, expires = "gone", nil
            if locked then state, expires = LockedState(old, present, now) end
            if state == "unknown" then
                -- Gesperrt: Der Buff kann noch da sein (nur unlesbar) – nicht als ausgelaufen werten, nicht warnen.
                old.stale, old.counted = true, nil
            elseif state == "kept" then
                -- Gesperrt, aber dieselbe Instanz liegt noch: Die offen gelesene Ablaufzeit gilt weiter.
                old.stale, old.counted = nil, nil
            elseif state == "counted" then
                -- Gesperrt, ohne Auskunft über die Instanz, mit „Mitzählen“: die gelesene Ablaufzeit gilt gezählt weiter
                -- (die Meldung trägt „gezählt“).
                old.stale, old.counted = nil, true
            else
                Forget(name, old, old.expires, now, expires ~= nil)
            end
        end
    end
    for name, aura in pairs(seen) do
        tracked[name] = aura
        gone[name] = nil
    end
    return secret
end

---------------------------------------------------------------------------
-- Warnen
---------------------------------------------------------------------------

-- Erste Warnung je Ablauf merken (/ezk status); ausgelaufen springt das Symbol einmal kurz auf, falls vorher
-- keine Warnung kam.
local function Announce(name, icon, expires, gone, counted)
    if announced[name] == expires then return end
    announced[name] = expires
    Buffs.last = { when = GetTime(), name = name }
    if gone and ns.ShowAt("expiring", "center") then
        local text = counted and L.PULSE_BUFF_GONE_COUNTED or L.PULSE_BUFF_GONE
        ns.Symbol.Pop("buff", icon, text:format(name), "missing", nil, nil, { name = name })
    end
end

-- Für welche dieser Buffs ist ezBuff gerade zuständig? { [Name] = true }. Zuständig heißt: ezBuff kümmert sich um die
-- Gruppe des Buffs (ezCore.API("ezBuff").Watches mit dem Buff-Schlüssel aus ezCore.Spells.BuffKey) und meldet ihn
-- gerade selbst beim Leucht-Dienst als „fehlt“ (Grund ezBuff/missing in Core.Glow.List). Das tut ezBuff außerhalb des
-- Kampfes, sobald der Buff fehlt oder unter „Restzeit unter“ fällt (ab Werk 2 Minuten – früher als ezCombats
-- Warnzeit); im Kampf, mit ezBuffs Schalter „Knopf leuchtet“ aus oder bevor ezBuff neu geprüft hat, meldet ezBuff ihn
-- nicht – dann bleibt ezCombats Leuchten. Gelesen wird defensiv (pcall, nur true zählt); ohne ezBuff: leer.
function Buffs.HandledByEzBuff(names)
    local handled = {}
    local api = Core.API and Core.API("ezBuff")
    if type(api) ~= "table" or type(api.Watches) ~= "function" then return handled end
    local claimed
    for _, reason in ipairs(Core.Glow.List()) do
        if reason.owner == "ezBuff" and reason.kind == "missing" then
            for _, name in ipairs(reason.names or {}) do
                claimed = claimed or {}
                claimed[name] = true
            end
        end
    end
    if not claimed then return handled end
    for name in pairs(names or {}) do
        local key = claimed[name] and Core.Spells.BuffKey(name)
        if key then
            local ok, watches = pcall(api.Watches, key)
            if ok and watches == true then handled[name] = true end
        end
    end
    return handled
end

local symbolSet = false     -- steht gerade ein dauerhafter Eintrag „buff“ am Symbolplatz?
local symbolName            -- Name des Buffs, der dort als „läuft aus“ steht

-- Name des Buffs, den „Eigene Buffs“ gerade am Symbolplatz als auslaufend zeigt, sonst nil. Die Rotation meldet
-- denselben Buff dann nicht noch einmal unter „Vor dem Kampf“ (eine Meldung je Buff).
function Buffs.Showing()
    return symbolSet and symbolName or nil
end

-- Welche Knöpfe leuchten, was am Symbolplatz steht; Rückgabe true, solange es etwas zu beobachten gibt.
function Buffs.Check()
    local now = GetTime()
    local names = {}
    local first             -- der zuerst auslaufende Buff für den Symbolplatz
    for name, info in pairs(gone) do
        if now - info.at > GONE_HOLD then gone[name] = nil end
    end
    if ns.Enabled("buffs") then
        -- Erst die Kandidaten (Restzeit unter der Warnzeit), nur dann die Aktionsleisten durchsehen.
        local expiring = {}
        for name, aura in pairs(tracked) do
            local left = aura.expires - now
            if aura.counted and left <= 0 then
                -- gezählt abgelaufen, ohne Auskunft über die Instanz: ausgelaufen (ein Ereignis kommt dafür nicht sicher)
                Forget(name, aura, aura.expires, now, true)
            elseif not aura.stale and left > 0 and left <= Buffs.WarnAt(aura) then
                expiring[name] = aura
            end
        end
        if next(expiring) or next(gone) then
            local bar = Buffs.BarSpells()
            -- Blizzards Cooldown-Manager meldet den Buff selbst – „läuft aus“ mit dem Hinweis „Pandemie“, „ist weg“
            -- mit „Aura entfernt“: dann schweigt ezCombat dafür, wie bei „wieder bereit“ (Prüfung vom 15.12.2026,
            -- P4-ezCombat-19). Gelesen wird nur, solange es Kandidaten gibt.
            local Ready = ns.Ready
            local function Manager(event)
                if not (Ready and Ready.ManagerNames) then return {} end
                return Ready.ManagerNames(event)
            end
            local pandemic = next(expiring) and Manager("PandemicTime") or {}
            local removed = next(gone) and Manager("OnAuraRemoved") or {}
            for name, aura in pairs(expiring) do
                if bar[name] and not ns.OnCooldown(name) then
                    if pandemic[name] then
                        Ready.NoteManagerSkip(name, "PandemicTime")
                    else
                        names[name] = true
                        Announce(name, aura.icon, aura.expires, false)
                        if not first or aura.expires < first.expires then first = aura end
                    end
                end
            end
            for name, info in pairs(gone) do
                if bar[name] and not ns.OnCooldown(name) then
                    if removed[name] then
                        Ready.NoteManagerSkip(name, "OnAuraRemoved")
                    else
                        names[name] = true
                        Announce(name, info.icon, info.expires, true, info.counted)
                    end
                end
            end
        end
    end
    -- Leuchten am Knopf nur, wenn „läuft aus“ dort erscheinen soll (CB-N1); die Vorschau leuchtet immer.
    if not ns.ShowAt("expiring", "glow") then names = {} end
    -- Was ezBuff gerade selbst als „fehlt“ meldet, nicht noch einmal (CB-40).
    if next(names) then
        for name in pairs(Buffs.HandledByEzBuff(names)) do names[name] = nil end
    end
    if ns.Previewing(demoUntil) and Buffs.demo then names[Buffs.demo] = true end
    Glow.SetSpells("missing", names)
    -- Anzeige über dem Charakter, linker Platz (Rang 2, nach „DoT läuft aus“): der zuerst auslaufende Buff, solange
    -- er ausläuft, mit Restzeit (zuletzt offen gelesene Ablaufzeit).
    if first and ns.ShowAt("expiring", "center") then
        local timer = (ns.Num(first.expires) and ns.Num(first.duration))
            and { start = first.expires - first.duration, duration = first.duration } or nil
        local spell = ns.Plain(first.spellId) or ns.Plain(first.name)     -- für „noch nicht bereit“ (Symbol.lua)
        local text = first.counted and L.PULSE_BUFF_COUNTED or L.PULSE_BUFF
        ns.Symbol.Set("buff", first.icon, text:format(first.name), "missing", timer, spell, { name = first.name })
        symbolSet, symbolName = true, first.name
    elseif symbolSet then
        symbolSet, symbolName = false, nil
        local entry = ns.Symbol.Entry("buff")
        if entry and not entry.untilTime then ns.Symbol.Clear("buff") end
    end
    return next(tracked) ~= nil or next(gone) ~= nil
end

function Buffs.Update()
    Buffs.Scan()
    Buffs.Check()
end

-- Eigener Zauber: Er hat den gleichnamigen Buff neu gewirkt. Ein „ausgelaufen“ ist damit erledigt; ein
-- beobachteter Buff hat eine neue Ablaufzeit, die erst das nächste offene Lesen zeigt (bis dahin: recast – auch mit
-- „Mitzählen“ unbekannt, siehe Dateikopf).
function Buffs.OnOwnCast(name)
    if type(name) ~= "string" then return end
    gone[name] = nil
    if tracked[name] then tracked[name].recast = true end
end

-- Für die Tests: was gerade beobachtet wird.
function Buffs.Tracked() return tracked end
function Buffs.Gone() return gone end

local updateSoon = ns.Throttle(function() ns.Try("Buffs", Buffs.Update) end, 0.05)

-- Im Kampf kommt UNIT_AURA mit gesperrten Werten, auch die Einheit (Forever-Quelle: SecretWhenAurasRestricted) –
-- ein Vergleich damit ist nicht erlaubt. Der Zuhörer hört deshalb nur auf den Spieler (ns.OnUnit: Blizzard weckt
-- ihn nur dafür) und nimmt eine gesperrte Einheit als den Spieler.
ns.OnUnit("UNIT_AURA", "player", function(_, unit)
    if ns.IsSecret(unit) or unit == "player" then updateSoon() end
end)
ns.OnUnit("UNIT_SPELLCAST_SUCCEEDED", "player", function(_, unit, _, spellID)
    if not (ns.IsSecret(unit) or unit == "player") then return end
    -- Name aus der Zauber-ID, gesperrt vom zuletzt gedrückten Aktionsknopf (Auras.CastInfo)
    Buffs.OnOwnCast((ns.Auras.CastInfo(spellID)))
    updateSoon()
end)
-- Kampfende, Addon-Sperre des Spiels geändert: Die Sperre fällt, ohne dass sich eine Aura ändert – neu lesen, damit
-- „gesperrt“ nicht stehen bleibt (fällt sie erst nach dem Kampfende, meldet es ezCore: Core.OnRestrictionChanged,
-- CB-22).
ns.On("PLAYER_REGEN_ENABLED", updateSoon)
ns.OnRestrictionChanged(updateSoon)
ns.On("PLAYER_ENTERING_WORLD", updateSoon)
ns.On("ACTIONBAR_SLOT_CHANGED", updateSoon)
ns.OnReady(updateSoon)
ns.OnSettingChanged(function(key)
    if key == "buffs" or key == "dotWarn" or key == "showExpiring" or key == "rotationEstimate" then updateSoon() end
end)

-- Restzeiten laufen ohne Ereignis ab: ein leiser Takt, nur solange ein Buff beobachtet wird. Takt mit Griff, der ganze
-- Rückruf in ezCombats Fehlerliste (ezCores Ticker-Helfer, Gesamtreview 18.11.2026, T7-3); er entsteht erst in OnReady
-- (ein älteres ezCore ohne ns.Ticker meldet dann nur „zu alt“, Gegenprüfung P19c). Er läuft auch bei ausgeschalteter
-- Warnung weiter: Buffs.Check räumt dann Leuchten, Symbolplatz und Vorschau ab (docs/roadmap/ezCombat.md, „Offen“).
ns.OnReady(function()
    Buffs.ticker = ns.Ticker(TICK, function()
        if next(tracked) or next(gone) then Buffs.Check() end
    end, nil, "Buffs")
end)

-- /ezk status: gesperrte Auren und die letzte Warnung.
ns.AddStatusLine(function()
    if ns.secretSeen.buffs then return L.STATUS_BUFFS_SECRET end
end)
-- … und wenn das Spiel sie gar nicht herausgab: Dann fehlt die Warnung, und der Status sagt es (wie bei den DoTs).
ns.AddStatusLine(function()
    if not (ns.Enabled("buffs") and ns.secretSeen.buffsUnread) then return end
    if Counting() then return L.STATUS_BUFFS_UNREAD_COUNTED:format(L.OPT_rotationEstimate) end
    return L.STATUS_BUFFS_UNREAD .. " "
        .. L.STATUS_BUFFS_COUNT_HINT:format(ns.PathText("SETTINGS_ADVANCED", "OPT_rotationEstimate"))
end)
ns.AddStatusLine(function()
    if not ns.Enabled("buffs") then return L.STATUS_BUFFS_OFF:format(ns.PathText("OPT_HEADER_BUFFS", "OPT_buffs")) end
    if Buffs.last then
        return L.STATUS_BUFFS_LAST:format(Buffs.last.name,
            L.STATUS_AGO:format(Core.Duration(GetTime() - Buffs.last.when, true)))
    end
    return L.STATUS_BUFFS_NONE
end)

-- Vorschau: ein Knopf mit Zauber leuchtet in der Farbe „Buff fehlt“, danach springt sein Symbol auf.
ns.AddPreview("buffs", 35, function()
    local chosen
    for _, button in ipairs(Glow.Buttons()) do
        if button:IsVisible() and Core.ActionSlots.Has(button.action) then chosen = button end
    end
    local name = chosen and Glow.SpellOf(chosen)
    if name then
        Buffs.demo = name
        demoUntil = GetTime() + 3
        Buffs.Check()
        C_Timer.After(3.1, function() Buffs.demo = nil; Buffs.Check() end)
    end
    local texture = chosen and Core.ActionSlots.Texture(chosen.action)
    ns.Symbol.Pop("buff", texture, L.PULSE_BUFF:format(name or L.PULSE_BUFF_EXAMPLE), "missing", 3, nil,
        { name = name or L.PULSE_BUFF_EXAMPLE })
    return true
end)
