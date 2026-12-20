local _, ns = ...
local L = ns.L
local Core = ezCore
local Buffs = ns.Buffs

--[[
    Buff zurückgeben und danken (wie Manners): Bufft oder heilt dich ein Spieler außerhalb deiner Gruppe mit einem
    Zauber, der eine Aura auf dir hinterlässt, bietet der Knopf eine Minute lang an, ihm deinen Klassen-Buff
    zurückzugeben und mit Emote zu danken. Hast du nichts zu geben – oder war es ein HoT, ein Schild oder ein anderer
    hilfreicher Zauber –, bleibt das Danke. Gruppenmitglieder bekommen kein Angebot (Entscheidung vom 16.12.2026: „So
    lassen“); ihre Buffs deckt die Gruppenprüfung ab (Checks.lua).

    Woher ezBuff den Spender kennt (Befund 16.12.2026, „sporadisch kann ich mich … bedanken, manchmal nicht“):
      - aus jeder Prüfung (Check.Run → Rebuff.Collect) über die ohnehin gelesene Aurenliste: Auflage = expires - duration
        jünger als KEEP. Das deckt neue Auren, Erneuern (Blizzard meldet es als updatedAuraInstanceIDs), ein volles
        Update und Buffs aus dem Kampf ab – im letzten Kampf erhalten, beginnt das Zeitfenster mit dem Kampfende;
      - sofort aus addedAuras von UNIT_AURA (Rebuff.Seen), mit benanntem Spender auch für Auren ohne Dauer;
      - Spender = aura.sourceUnit. Blizzard nennt sie nur, solange der Spender ein Kürzel hat (Ziel, Maus,
        Namensplakette; Blizzard_NamePlateAuras.lua rechnet selbst mit nil). Fehlt es bei einem frischen Klassenzauber,
        steht „Spender unbekannt – zeig mit der Maus auf ihn“ am Knopf, und ezBuff fragt bei den Ereignissen in
        Rebuff.SEEK_EVENTS (Ziel, Maus, Namensplakette, Fokus, weiches Freundesziel) nur diese Auren neu ab
        (Rebuff.Seek). Die Aura wartet schon ab Rebuff.Seen, nicht erst ab der gedrosselten Prüfung (19.12.2026, G.8:
        die Maus kann in dieser halben Sekunde schon auf dem Spender stehen) – nur mit Blizzards Abfrage je Instanz.
        Das weiche Freundesziel wirkt nur, wenn der Spieler es selbst eingeschaltet hat; ezBuff setzt keine CVar.
    Welche Zauber hilfreich und auf andere wirkbar sind, steht in den Client-Tabellen: ezCores Buff-Gruppen (Klassen-Buffs,
    zurückgeben möglich) und die Arten „heal“ und „help“ der Klassenzauber (ezCore.SpellKinds, Wissen/Client/SpellKinds.lua,
    erzeugt aus wago.tools, Build 1.60.1.71427 – HoTs, Schilde, Einzel-Buffs: nur danken). Heilungen ohne Aura erkennt
    ezBuff nicht: Das Kampflog ist für Addons zu.

    Danke: je Spender höchstens eines je Zeitfenster (KEEP nach dem Danke). Das Zeitfenster gilt nur dem Danke: Ein neuer
    Klassen-Buff desselben Spenders bringt weiter das Zurückgeben, dann ohne Emote. Zurückgegeben wird je Fenster einmal;
    ein zweites Mal nur, wenn ezBuff am Spender sieht, dass ihm dein Buff fehlt (Kürzel – etwa nach gescheitertem
    Wirken), nie blind über das Makro. Hat der Spender beim Klick ein Kürzel, geht Blizzards Emote („/danke Name“,
    ezCore.PerformEmote); sonst – außer Reichweite oder nicht in Sicht – ein Text-Emote mit seinem Namen und dem Zauber
    (ezCore.SendChat, Art EMOTE; Entscheidung vom 16.12.2026: „Ja, Text mit Namen“). Nie während der Chat-Sperre. Wird das
    Danke nicht gesendet (Chat gesperrt, Emote abgelehnt), bleibt das Angebot bis KEEP, der Tooltip nennt den Grund.
    Tot, als Geist und auf dem Flug kein Angebot (Check.Run; wirken ginge nicht), danach wieder bis KEEP.

    Prüfschritt „/ez debug pruefe buffdanke“ (Rebuff.Report): Schalter, Kampf, Chat-Sperre, offene Angebote, die letzten
    Auren-Ereignisse mit Grund und der letzte Klick samt Antwort; dazu, ob Maus, Ziel, Fokus und weiches Freundesziel
    gerade eine Einheit liefern, die Zahl der Namensplaketten (alle und freundliche Spieler) und die Einstellungen des
    Spiels dazu (nur gelesen).
]]

local Rebuff = {}
ns.Rebuff = Rebuff

local IsSecret = Core.IsSecret
local Value = ns.Value
local KEEP = 60                 -- Sekunden, so lange bleibt das Angebot (und das Zeitfenster je Spender)
local LOG_SIZE = 10             -- so viele Auren-Ereignisse merkt sich der Prüfschritt
local givers = {}               -- [GUID] = { guid, name, class, at, since, spell, spellName, buff, blocked }
local thanked = {}              -- [GUID] = GetTime() des Danks (gesendet, oder nach zwei Ablehnungen aufgegeben)
local closed = {}               -- [GUID] = GetTime(), als ein Klick das Angebot erledigt hat: Auren bis dahin sind erledigt
local gave = {}                 -- [GUID] = GetTime(), als ein Klick deinen Buff zurückgegeben hat
local unknown = {}              -- [Schlüssel der Aura] = { spellName, kind, at, since, instance } – frisch, ohne Spender
local owners = {}               -- [Schlüssel der Aura] = { guid, name, class } – Spender, solange er ein Kürzel hatte
                                -- (Rebuff.Seek, Note): gilt weiter, wenn das Spiel die Aura danach ohne Spender nennt
local log = {}                  -- Ringpuffer: { at, spell, name, reason, who }
local logged = {}               -- [Schlüssel der Aura] = letzter Grund (nur ein Wechsel kommt ins Protokoll)
local lastClick                 -- { at, name, how, result, locked }
local combatStart, combatEnd    -- letzter Kampf (PLAYER_REGEN_DISABLED / _ENABLED)
Rebuff.KEEP = KEEP
Rebuff.LOG_SIZE = LOG_SIZE

-- Ein anderes Addon dankt schon selbst (Manners, docs/fremd-addons.md): dann hält sich ezBuff zurück.
-- Erkennung über ezCore (Funktion „rebuffThanks“); Rückgabe: Name des Addons oder nil.
function Rebuff.OtherAddOn()
    return (ns.OtherFor("rebuffThanks"))
end

function Rebuff.Active()
    return ns.S ~= nil and ns.S.rebuff == true and not Rebuff.OtherAddOn()
end

-- Emote-Funktion (ezCore.PerformEmote(token, name) → true gesendet, false gesperrt), sonst nil.
function Rebuff.EmoteAPI()
    if type(Core.PerformEmote) == "function" then return Core.PerformEmote end
    return nil
end

-- Aktuelles Einheiten-Kürzel eines Spielers (Ziel, Namensplakette …), nil wenn nicht sichtbar.
function Rebuff.Token(guid)
    if not guid then return nil end
    local token = Value(UnitTokenFromGUID, guid)
    if type(token) == "string" then return token end
    local candidates = { "target", "focus", "mouseover", "softfriend" }
    for index = 1, 40 do candidates[#candidates + 1] = "nameplate" .. index end
    for _, unit in ipairs(candidates) do
        if Value(UnitGUID, unit) == guid then return unit end
    end
    return nil
end

---------------------------------------------------------------------------
-- Auren einordnen
---------------------------------------------------------------------------

-- Hilfreicher Zauber, für den ezBuff dankt? → "buff", Buff-Schlüssel, Klasse (ezCores Buff-Gruppen: zurückgeben möglich) |
-- "help", nil, Klasse (Art heal oder help der Klassenzauber laut Client-Tabellen: nur danken) | nil
function Rebuff.KindOf(spellId, name)
    if IsSecret(spellId) or IsSecret(name) then return nil end
    local key = Buffs.KeyOf(spellId, name)
    if key then
        local class = Core.Call(Core.Spells and Core.Spells.BuffField, key, "class")
        if IsSecret(class) or type(class) ~= "string" then class = nil end
        return "buff", key, class
    end
    local SK = Core.SpellKinds
    if type(spellId) ~= "number" or type(SK) ~= "table" or type(SK.FromTable) ~= "function" then return nil end
    local kind, _, class = Core.Call(SK.FromTable, spellId)
    if type(kind) == "string" and type(SK.FAMILY) == "table" and SK.FAMILY[kind] == "help" then
        return "help", nil, type(class) == "string" and class or nil
    end
    return nil
end

-- Ein Klassenzauber? Nur dann heißt eine Aura ohne Spender „Spender unbekannt“ (Lagerfeuer, Welt-Buffs von NPCs und
-- Gegenstände ohne Spender sind keiner).
local function ClassSpell(kind, class)
    return kind == "help" or (kind == "buff" and class ~= nil)
end

-- Beginn des Zeitfensters einer Aura: ihre Auflage, im letzten Kampf erhalten das Kampfende. Eine Sekunde Spiel nach
-- vorn: expires - duration rechnet mit Gleitkommazahlen, und kurz vor dem Kampf Erhaltenes konnte man auch nicht danken.
local COMBAT_SLACK = 1
local function Since(applied)
    if combatStart and combatEnd and applied >= combatStart - COMBAT_SLACK and applied <= combatEnd then return combatEnd end
    return applied
end

-- Grund je Aura (Prüfschritt): secret, harmful, nosource, self, npc, group, nokind, handled, offered, unknown
local function Classify(entry)
    if entry.secret then return "secret" end
    if entry.helpful == false then return "harmful" end
    local kind, key, class = Rebuff.KindOf(entry.spellId, entry.name)
    local source = entry.source
    if IsSecret(source) or type(source) ~= "string" then
        return ClassSpell(kind, class) and "unknown" or "nosource", kind, key
    end
    if Value(UnitIsUnit, source, "player") then return "self" end
    if not Value(UnitIsPlayer, source) then return "npc" end
    if Value(UnitInParty, source) or Value(UnitInRaid, source) then return "group" end
    if not kind then return "nokind" end
    return "offered", kind, key
end

local function AuraKey(entry)
    if entry.instance then return "i" .. tostring(entry.instance) end
    return "s" .. tostring(entry.spellId) .. ":" .. tostring(entry.name)
end

local function Log(entry, reason, who, now)
    local key = AuraKey(entry)
    if logged[key] == reason then return end
    logged[key] = reason
    table.insert(log, 1, { at = now, spell = entry.spellId, name = entry.name, reason = reason, who = who })
    for index = #log, LOG_SIZE + 1, -1 do log[index] = nil end
end

-- Danke für diesen Spender vor weniger als KEEP (gesendet oder aufgegeben)? Dann kein zweites in diesem Zeitfenster.
local function RecentlyThanked(guid, now)
    local at = guid ~= nil and thanked[guid] or nil
    return at ~= nil and now - at <= KEEP
end

-- Eine offen gelesene Aura (entry: { spellId, name, source, instance, helpful, secret }) mit ihrer Auflage applied.
-- remember: „Spender unbekannt“ merken (wartet auf ein Kürzel) – aus der Aurenliste einer Prüfung immer, aus
-- Rebuff.Seen nur für Auren, die die Prüfung auch eintrüge. → Grund (Rebuff.REASONS) | nil (alt)
local function Note(entry, applied, now, remember)
    local since = Since(applied)
    if now - since > KEEP then return nil end   -- alt: kein Angebot und kein Eintrag im Protokoll
    local reason, kind, key = Classify(entry)
    local auraKey = AuraKey(entry)
    local who, guid, name, class
    if reason == "offered" then
        local source = entry.source
        guid, name = Value(UnitGUID, source), ns.UnitFullName(source)
        if type(guid) ~= "string" or type(name) ~= "string" then
            reason, guid = "nosource", nil
        else
            local _, unitClass = UnitClass(source)
            class = Core.Plain(unitClass)
            -- Spender zu dieser Aura merken (nur mit Instanz-ID: eindeutig je Auflage), falls das Kürzel gleich wieder fehlt
            if entry.instance then owners[auraKey] = { guid = guid, name = name, class = class } end
        end
    elseif reason == "unknown" and owners[auraKey] then
        -- Das Spiel nennt den Spender nicht mehr (Maus weitergezogen), ezBuff kennt ihn aber schon (Rebuff.Seek)
        local owner = owners[auraKey]
        reason, guid, name, class = "offered", owner.guid, owner.name, owner.class
    end
    if guid then
        local done = closed[guid]
        if done and applied <= done then
            -- erledigt: jede Aura bis zum Klick
            reason, who = "handled", name
        elseif kind ~= "buff" and RecentlyThanked(guid, now) then
            -- ein Danke je Spender und Zeitfenster; nur ein Klassen-Buff bringt danach noch das Zurückgeben
            reason, who = "handled", name
        else
            who = name
            local giver = givers[guid]
            if not giver then
                giver = { guid = guid, name = name, class = class, at = applied, since = since }
                givers[guid] = giver
            end
            if applied >= giver.at then
                giver.at = applied
                giver.spell, giver.spellName = entry.spellId, type(entry.name) == "string" and entry.name or nil
            end
            if since > giver.since then giver.since = since end
            if kind == "buff" then giver.buff, giver.key = true, giver.key or key end
        end
    elseif reason == "unknown" and remember then
        unknown[auraKey] = { spellName = type(entry.name) == "string" and entry.name or tostring(entry.spellId),
            kind = kind, at = applied, since = since, instance = entry.instance }
    end
    Log(entry, reason, who, now)
    return reason
end

-- Auflage einer Aura aus der Aurenliste: expires - duration (nur mit Dauer und Ablauf), sonst nil.
local function Applied(aura)
    local duration, expires = ns.Num(aura.duration), ns.Num(aura.expires)
    if not (duration and duration > 0 and expires) then return nil end
    return expires - duration
end

-- Aus jeder Prüfung (Check.Run): die Aurenliste, die Buffs.Scan ohnehin gelesen hat. Ist sie nil (eine Aura gesperrt
-- oder unlesbar), liest ezBuff selbst und nimmt die offenen Auren – eine gesperrte Aura auf dir leert das Danke nicht
-- mehr (Befund 16.12.2026). Im Kampf nichts.
function Rebuff.Collect(auras)
    if ns.InCombat() or not Rebuff.Active() then return false end
    local list = auras
    if type(list) ~= "table" then
        local ok, raw = pcall(Core.Auras.Scan, "player", "HELPFUL")
        list = ok and type(raw) == "table" and raw or {}
    end
    local now = GetTime()
    wipe(unknown)   -- „Spender unbekannt“ gilt nur, solange die Aura liegt
    local present = {}
    for _, aura in ipairs(list) do
        if type(aura) == "table" and not aura.secret then
            local entry = { spellId = aura.spellId, name = aura.name, source = aura.source, instance = aura.instance }
            present[AuraKey(entry)] = true
            local applied = Applied(aura)
            if applied then Note(entry, applied, now, true) end
        end
    end
    for _, map in ipairs({ logged, owners }) do
        for key in pairs(map) do
            if not present[key] then map[key] = nil end
        end
    end
    return true
end

-- Liest ezBuff einzelne Auren über Blizzards Abfrage je Instanz (Rebuff.Seek)? Der ältere Client kann es nicht.
local function PerInstance()
    return type(C_UnitAuras) == "table" and type(C_UnitAuras.GetAuraDataByAuraInstanceID) == "function"
end

-- Neue Aura auf dir (addedAuras von UNIT_AURA): von einem fremden Spieler? Ein frischer Klassenzauber ohne Spender
-- wartet ab hier (19.12.2026, G.8), damit Rebuff.Seek schon vor der gedrosselten Prüfung greift – nur was die Prüfung
-- (Rebuff.Collect) unter demselben Schlüssel auch eintrüge: mit lesbarer Instanz-ID, mit Dauer und Ablauf, mit einer
-- Auflage (Ablauf minus Dauer) nicht älter als KEEP – das Spiel kann nach einem Neuaufbau auch eine ältere Aura als
-- neu melden –, und nur mit Blizzards Abfrage je Instanz (ohne sie liest Seek nichts einzeln, dort bleibt es bei der
-- Prüfung).
function Rebuff.Seen(aura)
    if IsSecret(aura) or type(aura) ~= "table" then return end
    local source, helpful, spellId, name = aura.sourceUnit, aura.isHelpful, aura.spellId, aura.name
    local instance = aura.auraInstanceID
    if IsSecret(instance) then instance = nil end
    local now = GetTime()
    if IsSecret(source) or IsSecret(helpful) or IsSecret(spellId) or IsSecret(name) then
        Log({ spellId = not IsSecret(spellId) and spellId or nil, name = not IsSecret(name) and name or nil,
            instance = instance }, "secret", nil, now)
        return
    end
    local entry = { spellId = spellId, name = name, source = source, instance = instance, helpful = helpful }
    local duration = ns.Num(aura.duration)   -- ns.Num: gesperrte Werte zählen als nil
    local expires = ns.Num(aura.expirationTime)
    local remember = instance ~= nil and PerInstance() and duration ~= nil and duration > 0
        and expires ~= nil and now - Since(expires - duration) <= KEEP
    if Note(entry, now, now, remember) == "offered" and ns.Check then ns.Check.Request() end
end

-- Wartet ezBuff auf einen Spender? (frische Klassenzauber ohne Spender, nur außerhalb des Kampfes)
function Rebuff.Waiting()
    if ns.InCombat() or not Rebuff.Active() then return false end
    local now = GetTime()
    for _, p in pairs(unknown) do
        if now - p.since <= KEEP then return true end
    end
    return false
end

-- Ziel, Maus, Namensplakette, Fokus oder weiches Freundesziel gewechselt: Nennt eine der Auren ohne Spender ihn jetzt? Nur diese Auren werden neu
-- gelesen (ezCore.Auras.FromInstances) und gleich eingeordnet: Name und GUID aus dem Kürzel gelten dann, auch wenn
-- die Maus bis zur Prüfung weitergezogen ist (Review 16.12.2026: sonst ein Wettlauf mit der Drossel). Danach prüft
-- ezBuff alles (gedrosselt). Ohne Instanz-IDs oder ohne Blizzards Abfrage je Instanz (älterer Client: FromInstances
-- liest nichts und zählt nichts) gleich die ganze Prüfung.
function Rebuff.Seek()
    if not Rebuff.Waiting() then return false end
    local ids, byInstance = {}, {}
    for _, p in pairs(unknown) do
        if p.instance then
            ids[#ids + 1] = p.instance
            byInstance[p.instance] = p
        end
    end
    local found = #ids == 0 or not (Core.Auras and type(Core.Auras.FromInstances) == "function")
    if not found then
        local ok, list, secret, unread = pcall(Core.Auras.FromInstances, "player", ids)
        list = ok and type(list) == "table" and list or {}
        if ok and #list == 0 and (ns.Num(secret) or 0) == 0 and (ns.Num(unread) or 0) == 0 then found = true end
        local now = GetTime()
        for _, aura in ipairs(list) do
            if type(aura) == "table" and type(aura.source) == "string" then
                found = true
                local p = byInstance[aura.instance]
                local entry = { spellId = aura.spellId, name = aura.name, source = aura.source, instance = aura.instance }
                local applied = Applied(aura) or (p and p.at)
                if applied and Note(entry, applied, now, false) == "offered" then unknown[AuraKey(entry)] = nil end
            end
        end
    end
    if found and ns.Check then ns.Check.Request() end
    return found
end

---------------------------------------------------------------------------
-- Angebote
---------------------------------------------------------------------------

-- Was kann ich zurückgeben? Ein Klassen-Buff (für alle), den der Spieler noch nicht hat. verify: nur mit lesbaren
-- Auren des Spielers (schon zurückgegeben – ein zweites Mal nur, wenn ezBuff sieht, dass ihm dein Buff fehlt).
local function Gift(giver, token, verify)
    local auras = token and Buffs.Scan(token)
    if verify and not auras then return nil end
    local level = token and ns.Num(UnitLevel(token)) or nil
    for _, group in ipairs(ns.Check.Groups(ns.playerClass)) do
        -- situative Buffs (Dornen, Schattenschutz) nur nach ihrer Einstellung (Check.Wanted, P3-ezBuff-01)
        if group.target == "any" and ns.Check.Wanted(group, token) then
            local has = false
            for _, entry in ipairs(group.entries) do
                if auras and Buffs.Has(auras, entry.key, 0) then has = true end
            end
            if not has then
                local entry, spell = ns.Check.Choose(group, level)
                if entry then return entry, spell end
            end
        end
    end
    return nil
end

-- Klick-Aktion für den Knopf: mit Kürzel direkt (feste Einheit), sonst über ein Makro mit /targetexact. Das Makro
-- leert vorher das Ziel und wirkt nur auf ein vorhandenes Ziel: Findet /targetexact den Spieler nicht (zu weit weg),
-- wirkt es auf niemanden statt auf dein bisheriges Ziel (Spieltest des Nutzers vom 15.11.2026: nie auf das Ziel
-- ausweichen); /targetlasttarget holt dein Ziel zurück.
local REBUFF_MACRO = "/cleartarget\n/targetexact %s\n/cast [@target,exists] %s\n/targetlasttarget"
Rebuff.MACRO = REBUFF_MACRO
local function Action(giver, spell)
    local token = Rebuff.Token(giver.guid)
    if token then return { type = "spell", spell = spell, unit = token }, token end
    local spellName = Core.Spells.Name(spell)
    if not spellName then return nil end
    return { type = "macro", macrotext = REBUFF_MACRO:format(giver.name, spellName) }
end

local function Prune(now)
    for _, map in ipairs({ thanked, gave }) do
        for guid, at in pairs(map) do
            if now - at > KEEP then map[guid] = nil end
        end
    end
    -- Ein Klick im Kampf (die Taste drückt den ausgeblendeten Knopf): Auren aus diesem Kampf gelten bis KEEP nach dem
    -- Kampfende als frisch – so lange bleibt auch der Merker „erledigt“.
    for guid, at in pairs(closed) do
        local last = (combatEnd and combatEnd > at) and combatEnd or at
        if now - last > KEEP and not ns.InCombat() then closed[guid] = nil end
    end
    for guid, giver in pairs(givers) do
        if now - giver.since > KEEP then givers[guid] = nil end
    end
    for key, p in pairs(unknown) do
        if now - p.since > KEEP then unknown[key] = nil end
    end
end

function Rebuff.Tasks()
    local list, now = {}, GetTime()
    local emote = ns.S.thank and Rebuff.EmoteAPI() ~= nil
    Prune(now)
    for guid, giver in pairs(givers) do
        local token = Rebuff.Token(guid)
        local entry, spell
        -- zurückgeben nur nach einem Klassen-Buff (HoTs, Schilde, Einzel-Buffs: nur danken). Schon zurückgegeben: im
        -- selben Fenster nur noch, wenn ezBuff seine Auren liest und ihm dein Buff fehlt (Wirken gescheitert) – ohne
        -- Kürzel nicht noch einmal blind über das Makro.
        if giver.buff and (not gave[guid] or token) then entry, spell = Gift(giver, token, gave[guid] ~= nil) end
        -- schon gedankt (dieses Zeitfenster): weiter zurückgeben, aber ohne Emote (Rebuff.Done dankt dann nicht)
        local thank = emote and not RecentlyThanked(guid, now)
        local task = { kind = "rebuff", key = guid, guid = guid, target = giver.name, at = giver.at, thank = thank,
            giverSpell = giver.spellName }
        if entry then
            task.label = L.REBUFF:format(Buffs.Name(entry, spell), giver.name)
            task.icon = Core.Spells.Icon(spell)
            task.spellName = Core.Spells.Name(spell)
            task.action = Action(giver, spell)
            -- Das Kürzel kann sich bis zum Klick ändern: der Knopf fragt vor dem Klick neu.
            task.refresh = function() return (Action(giver, spell)) end
        elseif thank then
            task.label = giver.spellName and L.THANK_FOR:format(giver.name, giver.spellName) or L.THANK:format(giver.name)
            task.thankOnly = true
        end
        -- Danke beim letzten Klick nicht gesendet: Grund sichtbar, das Angebot bleibt bis KEEP
        if task.label and thank and giver.blocked then task.note = L["THANK_BLOCKED_" .. giver.blocked] end
        if task.label then list[#list + 1] = task end
    end
    table.sort(list, function(a, b) return a.at > b.at end)
    -- Frische Klassenzauber ohne Spender: eine Zeile mit dem Grund statt Stille (zurückgeben ginge nur nach einem Buff)
    local names, newest = {}, nil
    for _, p in pairs(unknown) do
        if now - p.since <= KEEP and (emote or p.kind == "buff") then
            names[#names + 1] = p.spellName
            if not newest or p.at > newest then newest = p.at end
        end
    end
    if #names > 0 then
        table.sort(names)
        list[#list + 1] = { kind = "rebuff", key = "unknown", at = newest, hint = true,
            label = L.THANK_UNKNOWN:format(table.concat(names, ", ")), note = L.THANK_UNKNOWN_HOW }
    end
    return list
end

-- Wie geht das Danke? "emote" (Blizzards „/danke Name“, der Spender hat ein Kürzel) | "text", Text (Text-Emote mit
-- Namen und Zauber, der Spender ist nicht in Sicht – etwa außer Reichweite) | nil (kein Danke)
function Rebuff.ThankWay(task)
    if type(task) ~= "table" or task.kind ~= "rebuff" or task.hint or not task.thank then return nil end
    if task.guid ~= nil and Rebuff.Token(task.guid) then return "emote" end
    local spell = task.giverSpell
    local text = type(spell) == "string" and L.THANK_TEXT:format(task.target or "?", spell)
        or L.THANK_TEXT_PLAIN:format(task.target or "?")
    return "text", text
end

-- Schon gedankt? Für diese Aufgabe oder – je Spender ein Danke je Zeitfenster – für diesen Spender vor weniger als KEEP.
function Rebuff.Thanked(task)
    if type(task) ~= "table" then return false end
    if task.thanked == true then return true end
    return RecentlyThanked(task.guid, GetTime())
end

-- Nach dem Klick: danken und das Angebot schließen. Gedankt wird höchstens einmal je Spender und Zeitfenster (Blizzards
-- Regeln, Chat: kein Spam an andere Spieler): Ein zweiter Druck – Doppelklick, bevor die Prüfung die Aufgabe abräumt,
-- oder die Taste im Kampf, wo der Knopf seine Aufgabe bis nach dem Kampf behält – dankt nicht erneut. Ein nicht
-- gesendetes Danke (Chat gesperrt, Emote abgelehnt) zählt nicht: Das Angebot bleibt bis KEEP mit dem Grund, nur das
-- Zurückgeben gilt als erledigt. Auren des Spenders bis zum Klick sind danach erledigt (closed); neue bringen weiter
-- das Zurückgeben (Rebuff.Tasks). Rückgabe: true, wenn jetzt gedankt wurde.
function Rebuff.Done(task)
    if not task or task.kind ~= "rebuff" or task.hint then return false end
    local guid, now = task.guid, GetTime()
    local sent, pending = false, false
    if task.thank and not Rebuff.Thanked(task) then
        local how, text = Rebuff.ThankWay(task)
        local locked = Core.ChatLocked()
        local ok, result
        if how == "text" then
            ok, result = pcall(Core.SendChat, text, "EMOTE")
        else
            local emote = Rebuff.EmoteAPI()
            -- Mit dem Spielernamen („/danke Name“); der Server nennt ihn nur in Reichweite.
            if emote then ok, result = pcall(emote, "THANK", task.target) end
        end
        if ok ~= nil then
            sent = ok == true and result == true
            lastClick = { at = now, name = task.target, how = how or "emote", locked = locked,
                result = ok and tostring(result) or "Fehler" }
            if sent then
                task.thanked = true
                if guid ~= nil then thanked[guid] = now end
            else
                -- Chat gesperrt: ezCore sendet dann gar nichts, ein neuer Klick ist ohne Risiko. Abgelehnt ohne Sperre:
                -- höchstens ein zweiter Versuch – sollte das Spiel die Antwort anders meinen als Blizzards eigener Chat
                -- (ChatFrameEditBox.lua liest sie als „eingeschränkt“), ginge sonst jedes Klicken als Emote hinaus.
                local giver = guid ~= nil and givers[guid] or nil
                local tries = (giver and giver.tries or 0) + (locked and 0 or 1)   -- nur Ablehnungen zählen
                pending = locked or tries < 2
                if giver then giver.blocked, giver.tries = locked and "locked" or "rejected", tries end
                -- zweimal abgelehnt: für dieses Zeitfenster aufgegeben – auch ein neuer Buff desselben Spenders bringt
                -- keinen dritten Versuch (das Zurückgeben bleibt)
                if not pending and guid ~= nil then thanked[guid] = now end
            end
        end
    end
    if guid ~= nil then
        if task.action then gave[guid] = now end
        if not pending then
            givers[guid] = nil
            closed[guid] = now
        end
    end
    return sent
end

function Rebuff.Forget()
    for _, map in ipairs({ givers, thanked, closed, gave, unknown, owners, logged }) do wipe(map) end
    wipe(log)
    lastClick, combatStart, combatEnd = nil, nil, nil
end

-- Für Status und Prüfschritt: Zahl der offenen Angebote und der frischen Buffs ohne Spender
function Rebuff.Counts()
    local open, waiting, now = 0, 0, GetTime()
    for _, giver in pairs(givers) do
        if now - giver.since <= KEEP then open = open + 1 end
    end
    for _, p in pairs(unknown) do
        if now - p.since <= KEEP then waiting = waiting + 1 end
    end
    return open, waiting
end

function Rebuff.Log() return log end
function Rebuff.LastClick() return lastClick end

---------------------------------------------------------------------------
-- Prüfschritt „/ez debug pruefe buffdanke“ (16.12.2026; Diagnose deutsch, Leitlinie 7): liest nur, auch im Kampf
---------------------------------------------------------------------------

Rebuff.REASONS = {
    secret = "gesperrt", harmful = "schädlich", nosource = "kein Spender", unknown = "kein Spender (Klassenzauber, wartet)",
    self = "du selbst", npc = "kein Spieler", group = "Gruppe",
    nokind = "keine Buff-Gruppe und kein hilfreicher Zauber laut Client-Tabellen",
    handled = "erledigt (Klick davor oder schon gedankt, Zeitfenster)", offered = "angeboten",
}

local function Age(now, at) return Core.Seconds(math.floor(now - (at or now) + 0.5), 0, true) end

-- Kürzel, die der Prüfschritt einzeln nennt (die Namensplaketten zählt er)
Rebuff.SEEK_UNITS = { { "mouseover", "Maus" }, { "target", "Ziel" }, { "focus", "Fokus" },
    { "softfriend", "weiches Freundesziel" } }

-- Liefert das Kürzel gerade eine Einheit? Eine gesperrte Antwort wird nie verglichen (Leitlinie 6).
local function UnitState(unit)
    local exists = Core.Call(UnitExists, unit)
    if IsSecret(exists) then return "gesperrt" end
    if not exists then return "nein" end
    local player = Core.Call(UnitIsPlayer, unit)
    if IsSecret(player) then return "ja, Art gesperrt" end
    return player and "ja, Spieler" or "ja, kein Spieler"
end

-- Namensplaketten mit Einheit: alle, und davon freundliche Spieler – nur über deren Plakette kann das Spiel einen
-- Spender nennen. Eine gesperrte Antwort zählt nicht (ns.Value → nil, Leitlinie 6).
local function Plates()
    local all, friends = 0, 0
    for index = 1, 40 do
        local unit = "nameplate" .. index
        if Value(UnitExists, unit) then
            all = all + 1
            if Value(UnitIsPlayer, unit) and Value(UnitIsFriend, "player", unit) then friends = friends + 1 end
        end
    end
    return all, friends
end

-- Einstellung des Spiels für den Prüfschritt, nur gelesen: Wert und Werkswert. Kennt der Client sie nicht, steht das da.
local function CVarText(name)
    local value = Core.Plain((Core.Call(Core.CVar, name)))
    if value == nil then return "kennt der Client nicht (oder gesperrt)" end
    local default = Core.Plain((Core.Call(C_CVar and C_CVar.GetCVarDefault, name)))
    return ("%s, ab Werk %s"):format(tostring(value), default ~= nil and tostring(default) or "unbekannt")
end
Rebuff.SEEK_CVARS = { { "SoftTargetFriend", "weiches Freundesziel" }, { "nameplateShowFriends", "freundliche Namensplaketten" } }

function Rebuff.Report(out)
    local now = GetTime()
    out("Buff zurückgeben (rebuff)", ns.S and ns.S.rebuff == true)
    out("Mit Emote danken (thank)", ns.S and ns.S.thank == true)
    out("anderes Addon dankt", Rebuff.OtherAddOn() or "nein")
    out("aktiv", Rebuff.Active())
    out("im Kampf", ns.InCombat())
    out("Chat-Sperre", Core.ChatLocked())
    out("Emote-Funktion", Rebuff.EmoteAPI() ~= nil)
    local open, waiting = Rebuff.Counts()
    out("offene Angebote", open)
    for guid, giver in pairs(givers) do
        out("  " .. tostring(giver.name), ("Alter %s, Kürzel %s, Zauber %s, %s%s"):format(Age(now, giver.at),
            tostring(Rebuff.Token(guid) or "keins"), tostring(giver.spellName or giver.spell),
            giver.buff and "zurückgeben möglich" or "nur danken",
            giver.blocked and (", Danke nicht gesendet: " .. giver.blocked) or ""))
    end
    out("Buffs ohne Spender (wartet auf Ziel, Maus, Namensplakette, Fokus oder weiches Freundesziel)", waiting)
    for _, p in pairs(unknown) do
        out("  " .. tostring(p.spellName), ("Alter %s, Instanz %s"):format(Age(now, p.at), tostring(p.instance)))
    end
    -- Liefern die Kürzel, über die das Spiel einen Spender nennen kann, gerade eine Einheit? (19.12.2026, G.8)
    -- Der Kopf zählt, wie viele der Kürzel gerade eine Einheit liefern (nicht die feste Länge der Liste).
    local states, present = {}, 0
    for index, pair in ipairs(Rebuff.SEEK_UNITS) do
        states[index] = UnitState(pair[1])
        if states[index]:sub(1, 2) == "ja" then present = present + 1 end
    end
    out("Einheiten, über die das Spiel den Spender nennen kann",
        ("%d von %d liefern gerade eine"):format(present, #Rebuff.SEEK_UNITS))
    for index, pair in ipairs(Rebuff.SEEK_UNITS) do
        out("  " .. pair[2] .. " (" .. pair[1] .. ")", states[index])
    end
    local plates, friends = Plates()
    out("  Namensplaketten (nameplate1–40)", ("%d, davon freundliche Spieler: %d"):format(plates, friends))
    -- Einstellungen des Spiels dazu, nur gelesen (ezBuff setzt keine): „nein“ beim weichen Freundesziel heißt sonst
    -- beides – ausgeschaltet oder gerade niemand im Blick.
    for _, pair in ipairs(Rebuff.SEEK_CVARS) do
        out("  Einstellung " .. pair[1] .. " (" .. pair[2] .. ")", CVarText(pair[1]))
    end
    out("Auren-Ereignisse (letzte " .. LOG_SIZE .. ")", #log)
    for _, e in ipairs(log) do
        out("  vor " .. Age(now, e.at), ("%s (%s) – %s%s"):format(tostring(e.name), tostring(e.spell),
            Rebuff.REASONS[e.reason] or tostring(e.reason), e.who and (", " .. e.who) or ""))
    end
    if lastClick then
        out("letzter Klick", ("vor %s an %s, %s – Antwort %s, Chat gesperrt: %s"):format(Age(now, lastClick.at),
            tostring(lastClick.name), lastClick.how == "text" and "Text-Emote" or "Emote „/danke“",
            tostring(lastClick.result), lastClick.locked and "ja" or "nein"))
    else
        out("letzter Klick", "noch keiner")
    end
end

if Core.Debug and Core.Debug.AddCheck then
    Core.Debug.AddCheck("buffdanke", {
        owner = "ezBuff", combat = true,
        title = "Danke per Klick: Schalter, Angebote je Spender, letzte Auren mit Grund, letzter Klick",
        run = function(out) Rebuff.Report(out) end,
    })
end

---------------------------------------------------------------------------
-- Ereignisse
---------------------------------------------------------------------------

-- Bei diesen Ereignissen kann der Spender ein Kürzel bekommen haben (Rebuff.Seek). PLAYER_SOFT_FRIEND_CHANGED kommt
-- nur, wenn der Spieler das weiche Freundesziel selbst eingeschaltet hat.
Rebuff.SEEK_EVENTS = { "PLAYER_TARGET_CHANGED", "UPDATE_MOUSEOVER_UNIT", "NAME_PLATE_UNIT_ADDED", "PLAYER_FOCUS_CHANGED",
    "PLAYER_SOFT_FRIEND_CHANGED" }

ns.OnReady(function()
    local other = Rebuff.OtherAddOn()
    if ns.S.rebuff and other then ns.Print(L.STATUS_MANNERS:format(other)) end
    -- Gesperrte Einheit (W-04): nie vergleichen, hinter ns.OnUnit mit „player“ zählt sie als Treffer. Im Kampf ruht
    -- das Zurückgeben (die Prüfung danach liest die Auren aus dem Kampf); gesperrte Angaben verwirft Rebuff.Seen.
    ns.OnUnit("UNIT_AURA", "player", function(_, unit, info)
        if ns.InCombat() or not Rebuff.Active() then return end
        if not IsSecret(unit) and unit ~= "player" then return end
        if IsSecret(info) or type(info) ~= "table" then return end
        local added = info.addedAuras
        if IsSecret(added) or type(added) ~= "table" then return end
        for _, aura in ipairs(added) do Rebuff.Seen(aura) end
    end)
    ns.On("PLAYER_REGEN_DISABLED", function() combatStart, combatEnd = GetTime(), nil end)
    ns.On("PLAYER_REGEN_ENABLED", function() combatEnd = GetTime() end)
    -- Spender unbekannt: neu fragen, sobald er ein Kürzel bekommen kann (nur solange eine solche Aura wartet).
    -- Kennt der Client eines der Ereignisse nicht, meldet ezCore es ohne Fehler nicht an (ns.On → false).
    for _, event in ipairs(Rebuff.SEEK_EVENTS) do
        ns.On(event, function() Rebuff.Seek() end)
    end
end)
