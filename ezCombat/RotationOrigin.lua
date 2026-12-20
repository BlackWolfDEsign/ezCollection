local _, ns = ...
local Core = ezCore

--[[
    Herkunft einer neuen Aura am Ziel: „angekommen“ nur mit deiner eigenen (16.12.2026, „verfehlt“ in der Gruppe)

    Anlass, Wunsch des Nutzers vom 16.12.2026: „aber ezcombat kann prüfen ob vorher schon ein oder mehrere dots, buffs,
    debuffs und co drauf sind und prüfen ob nach meinem wirken ein weiterer (meiner) dazu gekommen ist und zudem drauf
    achten ob ein anderer ausgelaufen ist?“ und „und ja eine alternative lösung für das gruppen-problem wäre
    wünschenswert“. Bis dahin galt nach dem eigenen Wurf eines DoTs jedes UNIT_AURA des Ziels in der Frist als „dein DoT
    kam an“ (RotationState.lua, Abschnitt „verfehlt“) – in der Gruppe oft der Debuff eines Mitspielers, und ein
    verfehlter DoT kam nicht wieder.

    Jetzt bestimmt ezCombat die Herkunft, wo das Spiel sie offen nennt, und fällt sonst auf das bisherige Verhalten
    zurück – zur Laufzeit gewählt, nie geraten. „Deine kam“ heißt immer: deine Aura genau dieses Zaubers – „von dir“
    allein genügt nicht (eine andere eigene Aura, etwa dein zweiter DoT in derselben Frist, ist nicht dieser Wurf;
    Review Runde 1). Die Wege der Reihe nach (Origin.Verdict); der erste mit Antwort gilt:
      name     C_UnitAuras.GetAuraDataBySpellName(Ziel, Name, "HARMFUL|PLAYER"): deine Aura genau dieses Zaubers.
               Kommt sie offen zurück, ist sie nicht gesperrt: Deine kam an, wenn sie neu liegt – Ablauf minus Dauer
               frühestens Origin.NAME_SLACK vor dem Erfolg, so auch beim Erneuern (ein Wurf desselben DoTs liegt
               mindestens eine globale Abklingzeit zurück); sonst liegt nur die alte („nicht deine“). Kommt nichts
               zurück, heißt das nur „liegt nicht“, wenn die Aura nicht gesperrt sein kann: Laut Forever-Quelle (Build
               1.60.1.71427, UnitAuraDocumentation.lua und SecretPredicatesDocumentation.lua) gibt die Abfrage für eine
               gesperrte Aura nichts zurück („RequiresNonSecretAura … will return no values“), und die Stufe des Zaubers
               geht vor („Individual spells may be flagged as never or always secret, which takes priority over
               restrictions“, SecretWhenUnitAuraRestricted) – C_Secrets.ShouldAurasBeSecret sagt nur „generally“ und
               zählt darum nicht (Review Runde 1: ein immer gesperrter Zauber hieße sonst „liegt nicht“). Verlangt sind
               darum beide: die Gegenprobe – im laufenden Kampf kam die Aura dieses Zaubers schon einmal offen über diese
               Abfrage zurück (Origin.Probe; daher auch ihre Kennung, denn Blizzard prüft die Sperre an der spellId der
               Aura, Blizzard_AuraContainerUtil.lua) – und die Aura dieser Kennung ist laut Spiel jetzt nicht gesperrt
               (Origin.NameOpen: GetSpellAuraSecrecy „nie“ über Core.SpellAuraLocked → false oder
               C_Secrets.ShouldSpellAuraBeSecret → false). Nur für DoTs, deren Aura wie der Zauber heißt (cast.names
               hat nur diesen Namen).
      payload  die Nutzlast von UNIT_AURA (updateInfo; laut Forever-Quelle „SecretWhenAurasRestricted“, im Kampf also
               gesperrt zu erwarten): hinzugekommene Auren (addedAuras) mit offener Herkunft (isFromPlayerOrPlayerPet),
               sonst je Instanz über C_UnitAuras.IsAuraFilteredOutByInstanceID(Ziel, ID, "HARMFUL|PLAYER"); erneuerte
               (updatedAuraInstanceIDs) über GetAuraDataByAuraInstanceID, den Filter oder als Mitglied deiner Menge vor
               dem Wurf. Deine kam nur, wenn Name bzw. Kennung offen sind und zu diesem Zauber gehören; eine eigene ohne
               lesbaren Namen bleibt offen (der Filter sagt „deine“, nicht „dieser Zauber“). Ausgelaufene
               (removedAuraInstanceIDs) zählen nie als angekommen; ein Ereignis nur mit ihnen ist „nicht deine“.
      set      die Menge deiner schädlichen Auren am Ziel (Instanz-IDs über GetUnitAuraInstanceIDs mit
               "HARMFUL|PLAYER"; warum nicht GetAuraDataByIndex: bei Origin.OwnSet) vor dem Wurf gegen jetzt: Eine neue
               ID zählt nur, wenn GetAuraDataByAuraInstanceID ihren Namen bzw. ihre Kennung offen nennt und sie zu
               diesem Zauber gehört; ist eine neue ID nicht lesbar, bleibt es offen. Keine neue dieses Zaubers, und vor
               dem Wurf lag keine eigene, heißt „deine kam nicht“ (ausgelaufene fallen beim Vergleich heraus). Lag vorher
               schon eine eigene, bleibt es offen – erneuert behält die Aura ihre ID. Zum Schluss der Frist ohne
               Ereignis sagt dieser Weg nie „deine kam“. Kam das Ereignis vor dem Erfolg (State.LAND_BEFORE), gibt es
               keine Menge von vorher: der Weg entfällt.
    Instanz-IDs, die schon ein anderer Wurf als seine Aura bekam (taken, RotationState), zählen in den Wegen payload
    und set für keinen weiteren.
    Antwort: "own" (deine kam, dazu ihre Instanz-ID, wenn offen), "foreign" (dieses Ereignis ist sicher nicht deine
    Aura) oder nil (nicht bestimmbar – RotationState zählt dann wie bisher jedes UNIT_AURA in der Frist, in der Gruppe
    ohne dauerhaften Beleg). Gesperrte Werte zuerst über Core.IsSecret (Leitlinie 6), jede Abfrage geschützt:
    „RequiresUnitAuraAccess“ wirft laut Forever-Quelle („FailureMode Error“), die Probe vom 14.11.2026 sah das im
    Kampf für GetUnitAuraInstanceIDs (docs/archiv/probe-ergebnis-2026-11-14.md, Abschnitt 4). Grenzen: Eine eigene Aura
    ohne lesbaren Namen (ein Proc deines Zaubers, der Debuff deines Begleiters über isFromPlayerOrPlayerPet) ist nicht
    bestimmbar und lässt einen verfehlten DoT wie bisher als angekommen gelten; eine Aura gleichen Namens aus einem
    anderen deiner Zauber (etwa ein DoT, den ein anderer Zauber mitsetzt) zählt wie deine. Verfehlt der erste Wurf
    eines Kampfes, fehlt dem Weg „Name“ noch die Gegenprobe.
    Kein Weg: Blizzards Auren-Container (ezCore.AuraRow, Punkt „Verfehlter DoT in der Gruppe“ der Roadmap). Er sperrt sich
    für Addon-Code, sobald Auren gesperrt sind (AccessRestrictionFlags DenyTaintedAccessWhenAurasAreSecret,
    Blizzard_AuraContainerShared.lua), und setzt Sichtbarkeit und Größe gesperrt (SetShown und SetSize über secretwrap,
    Blizzard_CustomAuraButton.lua, Blizzard_CustomAuraContainer.lua) – die Zahl seiner Symbole ist im Kampf nicht lesbar.
    Prüfschritt: /ez debug pruefe auraquelle (Pruefschritte.lua) zeigt je Weg, ob er im Kampf offen antwortet.
]]

local Origin = {}
ns.RotationOrigin = Origin

Origin.FILTER = "HARMFUL|PLAYER"
Origin.MAX = 40             -- so viele eigene Auren liest die Menge höchstens (wie ezCore.Auras)
Origin.NAME_SLACK = 0.5     -- Sekunden: so lange vor dem Erfolg darf die Aura gesetzt sein (Reihenfolge, Verzögerung)
Origin.ORDER = { "name", "payload", "set" }
-- Namen der Wege für die Prüfschritte (Entwicklerwerkzeug, deutsch – Leitlinie 7)
Origin.WAYS = { name = "Name der Aura", payload = "Nutzlast von UNIT_AURA", set = "Menge der eigenen Auren" }

local Peek = Core.Peek

local function Api(name)
    local api = rawget(_G, "C_UnitAuras")
    local fn = type(api) == "table" and api[name] or nil
    if type(fn) == "function" then return fn end
    return nil
end
Origin.Api = Api

-- offener Wahrheitswert oder nil (gesperrt, fehlt, anderer Typ) – zuerst IsSecret (Leitlinie 6)
local function Bool(value)
    if Core.IsSecret(value) then return nil end
    if value == true or value == false then return value end
    return nil
end
local function Text(value)
    if Core.IsSecret(value) or type(value) ~= "string" or value == "" then return nil end
    return value
end

---------------------------------------------------------------------------
-- Menge deiner schädlichen Auren
---------------------------------------------------------------------------

-- Nur vollständig offen: eine gesperrte ID wäre eine Lücke in der Menge (Core.Auras.InstanceIDs lässt sie aus und
-- taugt darum nicht). → Menge, Anzahl, "ids" | nil, Grund ("missing" | "error" | "secret"), Fehlertext
local function SetByIDs(unit)
    local fn = Api("GetUnitAuraInstanceIDs")
    if not fn then return nil, "missing" end
    local ok, list = pcall(fn, unit, Origin.FILTER, Origin.MAX)
    if not ok then return nil, "error", list end
    if Core.IsSecret(list) or type(list) ~= "table" then return nil, "secret" end
    local set, count = {}, 0
    for _, raw in ipairs(list) do
        local id = Core.Num(raw)
        if not id then return nil, "secret" end
        if not set[id] then set[id], count = true, count + 1 end
    end
    return set, count, "ids"
end

-- Nur über GetUnitAuraInstanceIDs: Ihre Antwort ist eindeutig (eine Tabelle, auch leer, oder Fehler bzw. nichts).
-- GetAuraDataByIndex nicht – gibt das Spiel dort bei verweigertem Zugriff „nichts“ zurück statt zu werfen, sähe das aus
-- wie „keine eigene Aura“, und ein fremdes Ereignis hieße fälschlich „deine kam nicht“ (der Prüfschritt zeigt sie).
-- → Menge { [ID] = true }, Anzahl, Weg ("ids") oder nil, Grund, Fehlertext
function Origin.OwnSet(unit)
    if Core.IsSecret(unit) or type(unit) ~= "string" then return nil, "secret" end
    return SetByIDs(unit)
end

-- Stand vor dem Wurf: { set, count, how } oder { reason } (nicht offen lesbar)
function Origin.Before(unit)
    local set, count, how = Origin.OwnSet(unit)
    if set then return { set = set, count = count, how = how } end
    return { reason = count }
end

-- Ist die Aura (Instanz-ID) deine schädliche? → true | false | nil (Abfrage fehlt, wirft oder antwortet gesperrt)
function Origin.Filtered(unit, id)
    local fn = Api("IsAuraFilteredOutByInstanceID")
    id = Core.Num(id)
    if not fn or not id or Core.IsSecret(unit) or type(unit) ~= "string" then return nil end
    local ok, out = pcall(fn, unit, id, Origin.FILTER)
    if not ok then return nil end
    out = Bool(out)
    if out == nil then return nil end
    return not out
end

---------------------------------------------------------------------------
-- Nutzlast von UNIT_AURA
---------------------------------------------------------------------------

-- Felder einer Aura (AuraData) in den Eintrag; → false, wenn die Aura selbst gesperrt ist
local function ReadAura(record, aura)
    if Core.IsSecret(aura) or type(aura) ~= "table" then return false end
    local id = Core.Num(Peek(aura, "auraInstanceID"))
    record.id = record.id or id
    record.idOpen = record.id ~= nil
    local from = Bool(Peek(aura, "isFromPlayerOrPlayerPet"))
    record.fromOpen = from ~= nil
    if record.own == nil then record.own = from end
    local harmful = Bool(Peek(aura, "isHarmful"))
    if harmful ~= nil then record.harmful = harmful end
    record.name = record.name or Text(Peek(aura, "name"))
    record.spell = record.spell or Core.Num(Peek(aura, "spellId"))
    record.nameOpen = record.name ~= nil or record.spell ~= nil
    return true
end

-- Liste der Nutzlast → Anzahl | "secret"; jeder Eintrag landet in event.auras
local function ReadList(event, list, added)
    if list == nil then return 0 end
    if Core.IsSecret(list) or type(list) ~= "table" then return "secret" end
    local count = 0
    for _, value in ipairs(list) do
        count = count + 1
        local record = { added = added }
        if added then
            if not ReadAura(record, value) then record.unread = true end
        else
            record.id = Core.Num(value)
            record.idOpen = record.id ~= nil
            if not record.id then record.unread = true end
        end
        if record.unread then event.unread = event.unread + 1 end
        event.auras[#event.auras + 1] = record
    end
    return count
end

local function CountList(list)
    if list == nil then return 0 end
    if Core.IsSecret(list) or type(list) ~= "table" then return "secret" end
    return #list
end

local function ReadInfo(event, info)
    local full = Peek(info, "isFullUpdate")
    if Core.IsSecret(full) then event.full = "secret" else event.full = full == true end
    event.added = ReadList(event, Peek(info, "addedAuras"), true)
    event.updated = ReadList(event, Peek(info, "updatedAuraInstanceIDs"), false)
    event.removed = CountList(Peek(info, "removedAuraInstanceIDs"))
end

-- Ein UNIT_AURA des Ziels → Eintrag { at, unitSecret, raw }; gelesen wird erst, wenn ihn ein wartender Wurf oder der
-- Prüfschritt braucht (Origin.Parse) – das Ereignis kommt in einer Gruppe oft.
function Origin.ReadEvent(info, now, unitSecret)
    return { at = now, unitSecret = unitSecret == true, raw = info }
end

-- → derselbe Eintrag mit secret (Nutzlast gesperrt), missing (keine Nutzlast), open (lesbar, kein volles Update),
-- full, added/updated/removed (Anzahl oder "secret"), auras { { id, added, own, harmful, name, spell, idOpen,
-- fromOpen, nameOpen, unread } }, unread
function Origin.Parse(event)
    if type(event) ~= "table" then return nil end
    if event.parsed then return event end
    event.parsed, event.auras, event.unread, event.open = true, {}, 0, false
    local info = event.raw
    event.raw = nil
    if Core.IsSecret(info) then
        event.secret = true
        return event
    end
    if type(info) ~= "table" then
        event.missing = true        -- keine Nutzlast: unbekannt, nicht „nichts kam dazu“
        return event
    end
    local ok = pcall(ReadInfo, event, info)
    event.open = ok and event.full == false and event.added ~= "secret" and event.updated ~= "secret"
    return event
end

-- Felder der Aura mit dieser Instanz-ID in den Eintrag (GetAuraDataByAuraInstanceID, geschützt)
local function ReadByID(unit, record)
    local fn = Api("GetAuraDataByAuraInstanceID")
    if not fn or Core.IsSecret(unit) or type(unit) ~= "string" then return end
    local ok, data = pcall(fn, unit, record.id)
    if ok then ReadAura(record, data) end
end

-- Für den Prüfschritt „auraquelle“: Eintrag { id, name, spell, nameOpen, own … } der Aura mit dieser Instanz-ID
function Origin.ReadByID(unit, id)
    local record = { id = Core.Num(id) }
    if record.id then ReadByID(unit, record) end
    return record
end

-- Herkunft eines Eintrags ohne offene Herkunft nachschlagen (einmal je Eintrag)
local function Resolve(unit, record, before)
    if record.resolved then return end
    record.resolved = true
    if record.own == nil and record.id and not record.added then ReadByID(unit, record) end
    if record.own == nil and record.id then record.own = Origin.Filtered(unit, record.id) end
    if record.own == nil and record.id and type(before) == "table" and before.set and before.set[record.id] then
        record.own = true       -- war vor dem Wurf schon eine deiner Auren (erneuert oder verändert)
    end
end

local function Named(cast, name)
    if not name then return false end
    for _, one in ipairs(cast.names or { cast.name }) do
        if one == name then return true end
    end
    return false
end

-- Ist der Eintrag die Aura dieses Wurfs (Kennung oder Name)?
local function Matches(cast, record)
    if record.spell and cast.id and record.spell == cast.id then return true end
    if Named(cast, record.name) then return true end
    if record.spell and ns.SpellName and Named(cast, ns.SpellName(record.spell)) then return true end
    return false
end

-- Bekam ein anderer Wurf diese neue Aura (Instanz-ID) schon als seine? (taken: { [ID] = Zeit } aus RotationState).
-- Nur für neue Auren – eine erneuerte behält ihre ID und gehört dann dem jüngeren Wurf desselben Zaubers.
local function Taken(taken, id)
    return id ~= nil and type(taken) == "table" and taken[id] ~= nil
end

local function PayloadVerdict(unit, cast, before, event, taken)
    event = Origin.Parse(event)
    if not (event and event.open) then return nil end
    local unknown = event.unread > 0
    for _, record in ipairs(event.auras) do
        if not record.unread and not (record.added and Taken(taken, record.id)) then
            Resolve(unit, record, before)
            if record.own == true and record.harmful ~= false then
                -- deine Aura: dieser Wurf nur mit offenem Namen bzw. offener Kennung dieses Zaubers; ohne lesbaren
                -- Namen nicht bestimmbar („von dir“ heißt nicht „dieser Zauber“, Review Runde 1); die eines anderen
                -- Zaubers ist nicht dieser Wurf
                if not record.nameOpen then
                    unknown = true
                elseif Matches(cast, record) then
                    return "own", record.id
                end
            elseif record.own == nil then
                unknown = true
            end
        end
    end
    if unknown then return nil end
    return "foreign"
end

---------------------------------------------------------------------------
-- Menge vorher gegen jetzt
---------------------------------------------------------------------------

-- Eine neue eigene Aura (Instanz-ID): die dieses Wurfs? → "match" | "other" (ein anderer deiner Zauber) | nil (Name
-- und Kennung nicht offen lesbar)
function Origin.SetMember(unit, cast, id)
    local record = { id = id }
    ReadByID(unit, record)
    if not record.nameOpen then return nil end
    if Matches(cast, record) then return "match" end
    return "other"
end

-- Neue IDs gegenüber dem Stand beim Wurf: nur die Aura dieses Zaubers zählt (Review Runde 1 – vorher zählte jede neue
-- eigene, auch dein zweiter DoT in derselben Frist). Zum Schluss der Frist ohne Ereignis (event nil) nie "own": Dort
-- fände der Weg sonst die Aura, deren Ereignis schon ein anderer Wurf bekam; es gilt dann wie bisher.
local function SetVerdict(unit, cast, before, event, taken)
    if type(before) ~= "table" or not before.set then return nil end
    local now = Origin.OwnSet(unit)
    if not now then return nil end
    local open = true
    for id in pairs(now) do
        if not before.set[id] and not Taken(taken, id) then
            local member = Origin.SetMember(unit, cast, id)
            if member == "match" and event ~= nil then return "own", id end
            if member ~= "other" then open = false end
        end
    end
    if open and before.count == 0 then return "foreign" end
    return nil
end

---------------------------------------------------------------------------
-- Name der Aura
---------------------------------------------------------------------------

-- Sperrt das Spiel die Aura dieses Zaubers jetzt? (C_Secrets.ShouldSpellAuraBeSecret: je Zauber, samt dessen eigener
-- Stufe „nie“/„immer“) → true | false | nil (Abfrage fehlt, wirft oder antwortet gesperrt)
function Origin.SpellAuraSecret(id)
    id = Core.Num(id)
    local api = rawget(_G, "C_Secrets")
    local fn = type(api) == "table" and api.ShouldSpellAuraBeSecret or nil
    if not id or type(fn) ~= "function" then return nil end
    local ok, value = pcall(fn, id)
    if not ok then return nil end
    return Bool(value)
end

-- Gibt das Spiel die Aura dieser Kennung jetzt offen heraus? (sonst heißt „keine Antwort“ nichts) Nur je Zauber
-- gefragt: ShouldAurasBeSecret sagt nur „generally“, ein immer gesperrter Zauber bliebe gesperrt (Review Runde 1).
function Origin.NameOpen(id)
    id = Core.Num(id)
    if not id then return false end
    if Core.SpellAuraLocked and Core.SpellAuraLocked(id) == false then return true end     -- laut Spiel nie gesperrt
    return Origin.SpellAuraSecret(id) == false
end

-- Gegenprobe je Zaubername: Name → Kennung der Aura (oder true), wenn sie im laufenden Kampf schon offen über
-- GetAuraDataBySpellName zurückkam. Nur im Kampf gemerkt, gilt bis zu seinem Ende (Origin.ForgetFight).
local probes = {}
function Origin.Probe(name) return probes[name] end
function Origin.ForgetFight() probes = {} end
local function NoteProbe(name, spell)
    if ns.InCombat and ns.InCombat() then probes[name] = spell or probes[name] or true end
end
ns.On("PLAYER_REGEN_ENABLED", function() Origin.ForgetFight() end)

-- Deine Aura dieses Namens am Ziel → "absent" | "secret" | "error" | Tabelle { expires, duration, id, spell, locked }
-- (offen gelesen)
function Origin.ByName(unit, name)
    local fn = Api("GetAuraDataBySpellName")
    if not fn then return "missing" end
    if Core.IsSecret(unit) or type(unit) ~= "string" or type(name) ~= "string" then return "secret" end
    local ok, data = pcall(fn, unit, name, Origin.FILTER)
    if not ok then return "error", data end
    if Core.IsSecret(data) then return "secret" end
    if data == nil then return "absent" end
    if type(data) ~= "table" then return "secret" end
    local expires, duration = Peek(data, "expirationTime"), Peek(data, "duration")
    return { expires = Core.Num(expires), duration = Core.Num(duration), id = Core.Num(Peek(data, "auraInstanceID")),
        spell = Core.Num(Peek(data, "spellId")), locked = Core.IsSecret(expires) or Core.IsSecret(duration) }
end

local function NameVerdict(unit, cast)
    local names = cast.names
    if type(cast.name) ~= "string" or (names and (#names ~= 1 or names[1] ~= cast.name)) then return nil end
    local found = Origin.ByName(unit, cast.name)
    if found == "absent" then
        -- „liegt nicht“ nur mit Gegenprobe in diesem Kampf und offener Sperre der Aura (Kennung aus der Gegenprobe,
        -- sonst die des Zaubers)
        local probe = probes[cast.name]
        if not probe then return nil end
        local id = Core.Num(probe) or Core.Num(cast.id) or (ns.SpellIDOf and Core.Num(ns.SpellIDOf(cast.name)))
        if id and Origin.NameOpen(id) then return "foreign" end
        return nil
    end
    if type(found) ~= "table" or found.locked then return nil end
    NoteProbe(cast.name, found.spell)       -- offen zurückgekommen: Gegenprobe für diesen Kampf
    local expires, duration, at = found.expires, found.duration, Core.Num(cast.at)
    if not (expires and duration and at) or expires <= 0 or duration <= 0 then return nil end
    if expires - duration >= at - Origin.NAME_SLACK then return "own", found.id end
    return "foreign"
end

---------------------------------------------------------------------------
-- Urteil für einen wartenden Wurf
---------------------------------------------------------------------------

-- cast: { name, id, at, names, any } (RotationState, eigener Wurf mit Aura am Ziel; any: der Schritt zählt den Debuff
-- von jedem, mine = false – etwa Feenfeuer, Mal des Jägers oder Versengen für die geteilte Feuerverwundbarkeit: Liegt
-- er schon von einem Mitspieler, kann deiner ihn nur erneuern, „fremd“ heißt dann nicht „nicht angekommen“, nur
-- „deine kam“ zählt; Review Runde 2); before: Origin.Before beim Wurf;
-- event: das UNIT_AURA (Origin.ReadEvent) oder nil (Schluss der Frist ohne Ereignis); early: das Ereignis kam vor dem
-- Erfolg – die Menge von vorher enthält es schon, der Weg "set" entfällt; taken: { [Instanz-ID] = Zeit } – neue Auren,
-- die schon ein anderer Wurf als seine bekam.
-- → "own" | "foreign" | nil, Weg ("name" | "payload" | "set"), bei "own" die Instanz-ID der Aura (wenn offen)
function Origin.Verdict(unit, cast, before, event, early, taken)
    if type(cast) ~= "table" then return nil end
    local function Keep(verdict)
        if verdict == "foreign" and cast.any then return nil end
        return verdict
    end
    local verdict, id = NameVerdict(unit, cast)
    verdict = Keep(verdict)
    if verdict then return verdict, "name", id end
    verdict, id = PayloadVerdict(unit, cast, before, event, taken)
    verdict = Keep(verdict)
    if verdict then return verdict, "payload", id end
    if early then return nil end
    verdict, id = SetVerdict(unit, cast, before, event, taken)
    verdict = Keep(verdict)
    if verdict then return verdict, "set", id end
    return nil
end
