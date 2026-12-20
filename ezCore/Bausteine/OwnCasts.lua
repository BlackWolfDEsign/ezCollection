local _, ns = ...
local Core = ezCore

--[[
    Eigene Würfe auf bekannte Gruppeneinheiten mitzählen (20.12.2026, Vorschläge V-4 ezHeal und V-5 ezBuff).
    Gezählt statt gelesen: Im Kampf sind Auren der Mitglieder gesperrt. Kennt ein Modul das Ziel eines eigenen Wurfs
    sicher – weil der Spieler eben auf einen Rahmen bzw. einen eigenen Knopf mit fester Einheit geklickt hat –, meldet
    es das hier an (Expect). Gebunden wird an den einzelnen Wurf: Blizzards Klick-Skript wirkt den Zauber, das Spiel
    meldet dabei im selben Bild (gleiches GetTime, vor dem HookScript bzw. PostClick) UNIT_SPELLCAST_SENT mit der
    castGUID des Wurfs. Genau ein solches SENT mit einem Zauber gleichen Namens (Ränge zählen gleich) bindet den Klick an
    diese castGUID; erst UNIT_SPELLCAST_SUCCEEDED mit derselben castGUID in der Frist trägt je Einheit einen Eintrag mit
    Wurfzeit und Dauer laut Client ein, FAILED, FAILED_QUIET oder INTERRUPTED derselben castGUID streichen das Wartende.
    Ohne passendes SENT im selben Bild, mit zwei passenden, mit einem gesperrten SENT in diesem Bild oder mit gesperrter
    castGUID wird nichts gezählt – lieber nichts als ein falsches Ziel. Nichts wird gewirkt, kein Ziel gewählt, kein
    gesperrter Wert gelesen oder verglichen (zuerst Core.IsSecret).

      Core.OwnCasts.Expect(owner, einheiten, zauber, opts) → true | false, grund
            einheiten  "party2" bzw. { "party1", "party3" } (Gruppenfassung: wen der Wurf mit trifft)
            zauber     Zauber-ID (offen); gezählt wird ein Wurf gleichen Namens
            opts       window = Sekunden nach der Zauberzeit (Standard OC.WINDOW), duration = feste Dauer statt der
                       laut Client
            grund      "secret" (gesperrter Wert, auch ein gesperrtes SENT in diesem Bild), "invalid", "duration"
                       (keine Dauer laut Client – dann nicht zählen), "unsent" (kein SENT gleichen Namens in diesem
                       Bild: der Klick hat nichts gewirkt), "target" (SENT gleichen Namens nur auf ein anderes Ziel:
                       nennt das SENT offen einen Zielnamen, muss er zu einer der Einheiten passen), "ambiguous"
                       (zwei solche), "failed" (schon abgelehnt)
          Kam SUCCEEDED derselben castGUID schon im selben Bild vor Expect, zählt der Wurf sofort. Mehrere Würfe
          warten nebeneinander, je castGUID; keiner ersetzt einen anderen.
      Core.OwnCasts.Record(owner, einheit, zauber, opts) → eintrag | nil, grund   direkt eintragen (opts.at, duration)
      Core.OwnCasts.Get(einheit, zauber) → eintrag, rest | nil   rest in Sekunden (≤ 0: laut Zählung abgelaufen)
      Core.OwnCasts.ForUnit(einheit, owner?) → { eintrag … } nach Ende sortiert, abgelaufene mit
      Core.OwnCasts.Seen(einheit, zauber, ende) offen gelesen: ende = Zahl (Ablauf laut Aura) ersetzt das Gezählte
          (counted = false); ende = false heißt „liegt offen gelesen nicht“ – der Eintrag fällt weg, außer der Wurf ist
          jünger als OC.LAND Sekunden (die Aura kommt etwas später an)
      Core.OwnCasts.Reconcile(einheit, auren, owner?) – eine offen gelesene Liste (Core.Auras.Scan ohne gesperrte, mit
          name/spellId/expires) gegen die Einträge dieser Einheit halten (Seen je Eintrag); mit owner nur gegen dessen
          Einträge (eine Liste mit den Auren aller Wirkenden darf die eines anderen Moduls nicht überschreiben)
      Core.OwnCasts.Forget(einheit, zauber?)   .Clear(owner?)   .Count() → Anzahl Einträge (alle, auch abgelaufene)
      Core.OwnCasts.Active(owner) → Anzahl noch laufender Einträge dieses Besitzers (für Takte: ohne GUID, ohne Sortierung)
      Core.OwnCasts.Watch() – Ereignisse anmelden (beim Anmelden von selbst; SENT muss vor dem ersten Klick gehört werden)
      Core.OwnCasts.Duration(zauber) → Sekunden, Quelle ("aura" vom Client gelernt | "client" Client-Tabellen) | nil
      Core.OwnCasts.OnChange(fn(einheit))  – nach jedem neuen, geänderten oder verworfenen Eintrag
      Core.OwnCasts.RosterChanged()        – intern bei GROUP_ROSTER_UPDATE
    eintrag = { owner, unit, guid, spell, name, at, duration, expires, counted }

    Zuordnung: unter der GUID der Einheit, wenn das Spiel sie offen nennt, sonst unter dem Einheiten-Kürzel. Ein Umbau
    der Gruppe (GROUP_ROSTER_UPDATE) verwirft nur Einträge unter einem Kürzel, deren Einheit sich nicht mehr sicher
    zuordnen lässt; Einträge unter einer GUID folgen dem Mitglied auf sein neues Kürzel. Kampfende verwirft nichts.
    Abgelaufene Einträge bleiben OC.KEEP Sekunden (für „laut Zählung abgelaufen“), danach fallen sie weg.
    Grenzen: Entfernen, Bannen oder Überschreiben durch andere sieht die Zählung nicht; Talente, die die Dauer ändern,
    sind nicht eingerechnet; ein Klick, dessen Wurf das Spiel erst später abschickt (vorgemerkter Zauber), zählt nicht.
    Tastenwurf und Klick im selben Bild (niedrige Bildrate), der Klick selbst ohne Wurf: Nennt das SENT des Tastenwurfs
    offen einen anderen Zielnamen, zählt nichts ("target"); ist der Zielname gesperrt, leer oder gleich (zwei Mitglieder
    gleichen Namens aus verschiedenen Realms ohne Realm-Angabe), kann der Klick das fremde SENT binden.
    Prüfschritt „/ez debug pruefe gezaehlt“ listet alle Einträge, wartende Würfe und warum Klicks nicht zählten.
]]

local ADDON = "ezCore"
local OC = {}
Core.OwnCasts = OC

OC.WINDOW = 1.5      -- Sekunden nach dem Ende der Zauberzeit, in denen der Wurf kommen muss
OC.MAX_CAST = 10     -- höchstens so lange Zauberzeit (Sekunden)
OC.LAND = 2          -- so lange nach dem Wurf heißt „offen nicht gelesen“ noch nicht „liegt nicht“
OC.KEEP = 600        -- so lange bleiben abgelaufene Einträge

local entries = {}   -- [schlüssel] = { [name] = eintrag }
local waits = {}     -- [castGUID] = { owner, units, name, spell, guid, until, duration }: angemeldete, wartende Würfe
local lastWait       -- zuletzt angemeldet (nur für OC.Pending)
local sent = { list = {} }   -- SENT dieses Bildes: at = GetTime, list = { { guid, name, spell, failed, done, bound } | { unknown } }
local refused = {}   -- [grund] = Anzahl nicht gezählter Klicks (Prüfschritt)
local listeners = {}
local watching = false   -- SENT ist angemeldet
local watchTried = false -- Anmeldung schon versucht (nimmt der Client SENT nicht an, nicht bei jedem Aufruf erneut)

local Plain = Core.Plain

local function Text(value)
    value = Plain(value)
    if type(value) == "string" and value ~= "" then return value end
    return nil
end

local function SpellName(spell)
    spell = Core.Num(Plain(spell))
    if not spell then return nil end
    -- ohne Namen vom Client zählt die ID selbst (dann gleichen sich Ränge nicht)
    return Text((Core.Spells and Core.Spells.Name and Core.Spells.Name(spell)) or Core.SpellName(spell)) or ("#" .. spell)
end

local function GuidOf(unit)
    return Text(Core.Call(rawget(_G, "UnitGUID"), unit))
end

local function UnitKey(unit) return "unit:" .. unit end

local function Notify(unit)
    for _, fn in ipairs(listeners) do Core.Try(ADDON, "OwnCasts.OnChange", fn, unit) end
end

function OC.OnChange(fn)
    if type(fn) == "function" then listeners[#listeners + 1] = fn end
end

-- Einheit prüfen: offener, nicht leerer Text → Kürzel, sonst nil
local function UnitOf(unit)
    return Text(unit)
end

-- Dauer laut Client: zuerst, was ezCore vom Client gelernt hat (Spells.AuraSeconds), dann die Client-Tabellen
-- (Core.Periodic: Dauer periodischer Zauber; Core.ClientData.AuraDuration: Aura-Dauer je Rang). 0 = bis zum Abbrechen
-- zählt nicht (kein Ende zu zählen).
function OC.Duration(spell)
    spell = Core.Num(Plain(spell))
    if not spell then return nil end
    local seconds = Core.Spells and Core.Spells.AuraSeconds and Core.Num(Core.Spells.AuraSeconds(spell))
    if seconds and seconds > 0 then return seconds, "aura" end
    local P = Core.Periodic
    local info = P and type(P.Info) == "function" and P.Info(spell) or nil
    seconds = type(info) == "table" and Core.Num(info.duration) or nil
    if seconds and seconds > 0 then return seconds, "client" end
    local CD = Core.ClientData
    seconds = CD and type(CD.AuraDuration) == "function" and Core.Num(CD.AuraDuration(spell)) or nil
    if seconds and seconds > 0 then return seconds, "client" end
    return nil
end

-- Zauberzeit in Sekunden (offen; sonst 0), höchstens OC.MAX_CAST
local function CastSeconds(spell)
    local C = rawget(_G, "C_Spell")
    local info = C and Core.Call(C.GetSpellInfo, spell)
    local ms = type(info) == "table" and Core.Num(Plain(info.castTime)) or nil
    if not ms or ms <= 0 then return 0 end
    return math.min(ms / 1000, OC.MAX_CAST)
end

local function Bucket(unit, create)
    local guid = GuidOf(unit)
    local key = guid and ("guid:" .. guid) or UnitKey(unit)
    local bucket = entries[key]
    if not bucket and create then
        bucket = {}
        entries[key] = bucket
    end
    return bucket, key, guid
end

-- Alle Eimer einer Einheit: unter der GUID und unter dem Kürzel (Eintrag von früher, als die GUID gesperrt war)
local function Buckets(unit)
    local out = {}
    local guid = GuidOf(unit)
    if guid and entries["guid:" .. guid] then out[#out + 1] = entries["guid:" .. guid] end
    if entries[UnitKey(unit)] then out[#out + 1] = entries[UnitKey(unit)] end
    return out
end

local function Prune(bucket, now)
    for name, entry in pairs(bucket) do
        if entry.expires + OC.KEEP < now then bucket[name] = nil end
    end
end

function OC.Record(owner, unit, spell, opts)
    unit = UnitOf(unit)
    if Core.IsSecret(spell) then return nil, "secret" end
    spell = Core.Num(spell)
    if not unit or not spell then return nil, "invalid" end
    opts = type(opts) == "table" and opts or {}
    local name = SpellName(spell)
    if not name then return nil, "invalid" end
    local duration = Core.Num(Plain(opts.duration)) or OC.Duration(spell)
    if not duration or duration <= 0 then return nil, "duration" end
    local at = Core.Num(Plain(opts.at)) or Core.Uptime()
    local bucket, _, guid = Bucket(unit, true)
    local entry = { owner = tostring(owner or ADDON), unit = unit, guid = guid, spell = spell, name = name, at = at,
        duration = duration, expires = at + duration, counted = true }
    bucket[name] = entry
    -- derselbe Zauber unter dem Kürzel (älter, ohne GUID) ist damit überholt
    if guid and entries[UnitKey(unit)] then entries[UnitKey(unit)][name] = nil end
    Notify(unit)
    return entry
end

function OC.Get(unit, spell)
    unit = UnitOf(unit)
    local name = unit and SpellName(spell)
    if not name then return nil end
    local now = Core.Uptime()
    for _, bucket in ipairs(Buckets(unit)) do
        Prune(bucket, now)
        local entry = bucket[name]
        if entry then return entry, entry.expires - now end
    end
    return nil
end

function OC.ForUnit(unit, owner)
    local out = {}
    unit = UnitOf(unit)
    if not unit then return out end
    local now, seen = Core.Uptime(), {}
    for _, bucket in ipairs(Buckets(unit)) do
        Prune(bucket, now)
        for name, entry in pairs(bucket) do
            if not seen[name] and (owner == nil or entry.owner == owner) then
                seen[name] = true
                out[#out + 1] = entry
            end
        end
    end
    table.sort(out, function(a, b)
        if a.expires ~= b.expires then return a.expires < b.expires end
        return a.name < b.name
    end)
    return out
end

function OC.Forget(unit, spell)
    unit = UnitOf(unit)
    if not unit then return false end
    local name = spell ~= nil and SpellName(spell) or nil
    local removed = false
    for _, bucket in ipairs(Buckets(unit)) do
        for key in pairs(bucket) do
            if name == nil or key == name then
                bucket[key] = nil
                removed = true
            end
        end
    end
    if removed then Notify(unit) end
    return removed
end

function OC.Seen(unit, spell, expires)
    local entry = OC.Get(unit, spell)
    if not entry then return false end
    if expires == false then
        if Core.Uptime() - entry.at < OC.LAND then return false end
        return OC.Forget(unit, spell)
    end
    expires = Core.Num(Plain(expires))
    if not expires then return false end
    if expires <= 0 then return false end   -- dauerhaft oder ohne Ende laut Aura: das Gezählte bleibt
    entry.expires, entry.counted = expires, false
    Notify(entry.unit)
    return true
end

function OC.Reconcile(unit, auras, owner)
    unit = UnitOf(unit)
    if not unit or type(auras) ~= "table" then return 0 end
    local byName = {}
    for _, aura in ipairs(auras) do
        if type(aura) == "table" then
            -- unter dem Namen der Aura und dem des Zaubers (beide offen; ohne Namen vom Client die ID)
            local name, byId = Text(aura.name), SpellName(aura.spellId)
            if name then byName[name] = aura end
            if byId then byName[byId] = aura end
        end
    end
    local changed = 0
    for _, entry in ipairs(OC.ForUnit(unit, owner)) do
        local aura = byName[entry.name]
        local expires = aura and (Core.Num(Plain(aura.expires)) or Core.Num(Plain(aura.expirationTime)))
        if aura and expires and expires > 0 then
            if OC.Seen(unit, entry.spell, expires) then changed = changed + 1 end
        elseif not aura then
            if OC.Seen(unit, entry.spell, false) then changed = changed + 1 end
        end
    end
    return changed
end

function OC.Clear(owner)
    for key, bucket in pairs(entries) do
        for name, entry in pairs(bucket) do
            if owner == nil or entry.owner == owner then bucket[name] = nil end
        end
        if next(bucket) == nil then entries[key] = nil end
    end
    waits, lastWait, sent = {}, nil, { list = {} }
    Notify(nil)
end

function OC.Count()
    local n = 0
    for _, bucket in pairs(entries) do
        for _ in pairs(bucket) do n = n + 1 end
    end
    return n
end

function OC.Active(owner)
    local n, now = 0, Core.Uptime()
    for _, bucket in pairs(entries) do
        for _, entry in pairs(bucket) do
            if entry.owner == owner and entry.expires > now then n = n + 1 end
        end
    end
    return n
end

-- Umbau der Gruppe: Einträge unter einem Kürzel lassen sich nicht mehr sicher zuordnen (wer jetzt party2 ist, kann ein
-- anderer sein) – weg. GUID-Einträge folgen dem Mitglied: das Kürzel kommt aus der Gruppe neu.
local GROUP_UNITS = { "player", "party1", "party2", "party3", "party4" }
for i = 1, 40 do GROUP_UNITS[#GROUP_UNITS + 1] = "raid" .. i end
OC.GROUP_UNITS = GROUP_UNITS

function OC.RosterChanged()
    local changed = false
    for key, bucket in pairs(entries) do
        if key:sub(1, 5) == "unit:" then
            entries[key] = nil
            changed = true
        else
            local guid = key:sub(6)
            local now
            for _, unit in ipairs(GROUP_UNITS) do
                if GuidOf(unit) == guid then now = unit break end
            end
            for _, entry in pairs(bucket) do
                if now then entry.unit = now end
            end
            if not now then
                entries[key] = nil
                changed = true
            end
        end
    end
    waits, lastWait = {}, nil   -- wartende Würfe nennen Kürzel, die jetzt ein anderer sein kann
    if changed then Notify(nil) end
    return changed
end

-- Gezählt wird ein Wurf: auf alle Einheiten des Klicks, der an seine castGUID gebunden ist
local function Apply(wait, spell, at)
    for _, unit in ipairs(wait.units) do
        OC.Record(wait.owner, unit, spell, { at = at, duration = wait.duration })
    end
end

local function PruneWaits(now)
    for guid, wait in pairs(waits) do
        if now > wait["until"] then waits[guid] = nil end
    end
end

-- SENT dieses Bildes (ältere Bilder zählen nicht: der Klick und sein SENT liegen im selben Bild)
local function SentNow(now)
    if sent.at ~= now then sent = { at = now, list = {} } end
    return sent.list
end

local function SentFor(castGUID, now)
    if sent.at ~= now then return nil end
    for _, s in ipairs(sent.list) do
        if s.guid == castGUID then return s end
    end
    return nil
end

-- UNIT_SPELLCAST_SENT des Spielers: castGUID, Zauber und – wenn offen und nicht leer – den Zielnamen merken
-- (gesperrte castGUID oder Zauber: dieses Bild gilt als unklar; ein gesperrtes Ziel bleibt nur ungenannt)
function OC.OnSent(castGUID, spellID, target)
    local list = SentNow(Core.Uptime())
    if Core.IsSecret(castGUID) or Core.IsSecret(spellID) then
        list[#list + 1] = { unknown = true }
        return false
    end
    local guid, spell = Text(castGUID), Core.Num(spellID)
    local name = spell and SpellName(spell)
    if not (guid and name) then
        list[#list + 1] = { unknown = true }
        return false
    end
    list[#list + 1] = { guid = guid, name = name, spell = spell, target = Text(target) }
    return true
end

function OC.OnCast(castGUID, spellID)
    if Core.IsSecret(castGUID) then return false end
    local guid = Text(castGUID)
    if not guid then return false end
    local now = Core.Uptime()
    local spell = not Core.IsSecret(spellID) and Core.Num(spellID) or nil
    -- SUCCEEDED noch im selben Bild vor Expect: am SENT vormerken
    local s = SentFor(guid, now)
    if s then s.done = true end
    local wait = waits[guid]
    if not wait then return false end
    waits[guid] = nil
    if now > wait["until"] then return false end
    if spell and SpellName(spell) ~= wait.name then return false end
    Apply(wait, spell or wait.spell, now)
    return true
end

function OC.OnStop(castGUID)
    if Core.IsSecret(castGUID) then return end
    local guid = Text(castGUID)
    if not guid then return end
    waits[guid] = nil
    local s = SentFor(guid, Core.Uptime())
    if s then s.failed = true end   -- FAILED kam vor Expect (synchron im Klick)
end

function OC.Watch()
    if watchTried or type(Core.RegisterEvent) ~= "function" then return watching end
    watchTried = true
    -- gesperrte Einheit: zählt als eigener Wurf (zugeordnet wird ohnehin nur über die castGUID des gebundenen Klicks)
    local function Mine(unit) return Core.IsSecret(unit) or unit == "player" end
    -- SENT: (unit, target, castGUID, spellID); die übrigen: (unit, castGUID, spellID). SENT kommt nur für den Spieler.
    watching = Core.RegisterEvent(ADDON, "UNIT_SPELLCAST_SENT", function(_, unit, target, castGUID, spellID)
        if Mine(unit) then OC.OnSent(castGUID, spellID, target) end
    end, { "player" }) == true
    Core.RegisterEvent(ADDON, "UNIT_SPELLCAST_SUCCEEDED", function(_, unit, castGUID, spellID)
        if Mine(unit) then OC.OnCast(castGUID, spellID) end
    end, { "player" })
    for _, event in ipairs({ "UNIT_SPELLCAST_FAILED", "UNIT_SPELLCAST_FAILED_QUIET", "UNIT_SPELLCAST_INTERRUPTED" }) do
        Core.RegisterEvent(ADDON, event, function(_, unit, castGUID)
            if Mine(unit) then OC.OnStop(castGUID) end
        end, { "player" })
    end
    Core.RegisterEvent(ADDON, "GROUP_ROSTER_UPDATE", function() OC.RosterChanged() end)
    return watching
end

-- Passt das Ziel eines SENT zu einer der Einheiten des Klicks? Ohne offenen Zielnamen im SENT oder ohne offenen
-- Namen der Einheiten gilt es als passend (wie bisher); sonst muss der Name gleich sein (mit oder ohne „-Realm“).
local function TargetFits(target, units)
    if not target then return true end
    local known = false
    for _, unit in ipairs(units) do
        local name, realm = Core.PlainCall(rawget(_G, "UnitName"), unit)
        name, realm = Text(name), Text(realm)
        if name then
            known = true
            if target == name or (realm and target == name .. "-" .. realm) or target:match("^([^%-]+)%-") == name then
                return true
            end
        end
    end
    return not known
end

local function Refuse(reason)
    refused[reason] = (refused[reason] or 0) + 1
    return false, reason
end

function OC.Expect(owner, units, spell, opts)
    if Core.IsSecret(spell) or Core.IsSecret(units) then return false, "secret" end
    spell = Core.Num(spell)
    local name = spell and SpellName(spell)
    if not name then return false, "invalid" end
    opts = type(opts) == "table" and opts or {}
    local list = {}
    for _, unit in ipairs(type(units) == "table" and units or { units }) do
        if Core.IsSecret(unit) then return false, "secret" end
        unit = UnitOf(unit)
        if unit then list[#list + 1] = unit end
    end
    if #list == 0 then return false, "invalid" end
    local duration = Core.Num(Plain(opts.duration)) or OC.Duration(spell)
    if not duration or duration <= 0 then return false, "duration" end
    OC.Watch()
    local now = Core.Uptime()
    PruneWaits(now)
    -- genau ein SENT gleichen Namens in diesem Bild, noch an keinen Klick gebunden; ein gesperrtes macht es unklar
    -- (ein SENT, dessen offener Zielname zu keiner Einheit des Klicks passt, gehört zu einem anderen Wurf: etwa ein
    -- Tastenwurf im selben Bild wie ein Klick, der selbst nichts gewirkt hat)
    local match, unknown, twice, elsewhere = nil, false, false, false
    if sent.at == now then
        for _, s in ipairs(sent.list) do
            if s.unknown then
                unknown = true
            elseif s.name == name and not s.bound then
                if not TargetFits(s.target, list) then
                    elsewhere = true
                elseif match then twice = true else match = s end
            end
        end
    end
    if twice or (unknown and match) then return Refuse("ambiguous") end
    if unknown then return Refuse("secret") end
    if not match then return Refuse(elsewhere and "target" or "unsent") end
    match.bound = true
    if match.failed then return Refuse("failed") end
    local wait = { owner = tostring(owner or ADDON), units = list, name = name, spell = match.spell, guid = match.guid,
        duration = duration, ["until"] = now + CastSeconds(spell) + (Core.Num(opts.window) or OC.WINDOW) }
    if match.done then
        Apply(wait, match.spell, now)
        return true
    end
    waits[match.guid] = wait
    lastWait = wait
    return true
end

-- Nur für Prüfungen: der zuletzt angemeldete Wurf, solange er wartet; Anzahl wartender; Zähler nicht gezählter Klicks
function OC.Pending()
    if lastWait and waits[lastWait.guid] == lastWait then return lastWait end
    return nil
end
function OC.Waiting()
    local n = 0
    for _ in pairs(waits) do n = n + 1 end
    return n
end
function OC.Refused(reason) return refused[reason] or 0 end

-- Prüfschritt „/ez debug pruefe gezaehlt“ (Diagnose deutsch): alle Einträge mit Einheit, Rest und Quelle
function OC.RunCheck(out)
    local now = Core.Uptime()
    out("Einträge", OC.Count())
    local waiting = 0
    for _, wait in pairs(waits) do
        waiting = waiting + 1
        out("wartender Wurf", wait.name .. " auf " .. table.concat(wait.units, ", "))
    end
    if waiting == 0 then out("wartender Wurf", "keiner") end
    local why = {}
    for reason, n in pairs(refused) do why[#why + 1] = reason .. " " .. n end
    table.sort(why)
    out("nicht gezählte Klicks", #why > 0 and table.concat(why, ", ") or "keine")
    for key, bucket in pairs(entries) do
        for name, entry in pairs(bucket) do
            local rest = entry.expires - now
            out(entry.owner .. " " .. name, ("%s (%s) – noch %s, %s"):format(entry.unit,
                key:sub(1, 5) == "guid:" and "GUID" or "Kürzel", Core.Seconds(math.floor(rest + 0.5)),
                entry.counted and "gezählt" or "gelesen"))
        end
    end
end

-- angemeldet beim Anmelden (Werkzeuge/Diagnose.lua lädt nach dieser Datei)
ns.On("PLAYER_LOGIN", function()
    OC.Watch()
    local debug = Core.Debug
    if not (debug and debug.AddCheck) then return end
    debug.AddCheck("gezaehlt", {
        owner = ADDON, combat = true,
        title = "Gezählte eigene Würfe auf Gruppenmitglieder (ezHeal, ezBuff): Einheit, Rest, gezählt oder gelesen",
        run = function(out) OC.RunCheck(out) end,
    })
end)
