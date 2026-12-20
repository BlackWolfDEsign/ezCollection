local _, ns = ...

-- Gespräche: ein Datensatz pro Gesprächspartner (Charakter oder Battle.net-Freund).
--
-- ns.C.convos[Schlüssel] = {
--     name   = voller Name (WoW Forever „Vorname Nachname“, sonst „Name-Realm“)
--              oder BattleTag "Name#1234",
--     bn     = true bei Battle.net-Freunden,
--     msgs   = { Nachricht, ... } (zeitlich sortiert),
--     unread = Anzahl ungelesener Nachrichten,
--     last   = Zeit der letzten Nachricht,
--     closed = true: aus der Gesprächsauswahl im Chatfenster entfernt (bis zur nächsten Nachricht),
--     class  = Klasse des Partners ("MAGE" …), sobald bekannt (Klassenfarbe im Gesprächsfenster),
--     alarm  = true: Ton und Blinken, wenn der Partner in Gilde, Gruppe oder einem Kanal schreibt,
--     muted  = true: stumm – Flüstern nur still im Gespräch (nicht im Chatfenster, kein Ton, nicht ungelesen),
--     keepDays = Aufbewahrung in Tagen nur für diesen Partner (0 = nie nach Tagen kürzen; nil = Einstellung keepDays),
-- }
-- Nachricht = {
--     t = Zeit (time()), m = Text,
--     o = true bei eigenen Nachrichten,
--     v = Weg: nil Flüstern, "w" später per Flüstern zugestellt, "b" Battle.net,
--         "p" Brief, "c" Zweier-Community,
--     s = nur eigene: "q" wartet auf Zustellung, "x" abgebrochen/nicht zustellbar,
--     d = Zeitpunkt der späteren Zustellung,
--     a = true bei der automatischen Antwort (Situation.lua): markiert das Gespräch nicht als gelesen,
--     cl = true: von Blizzard zensiert, der Link „[Show Message]“ galt nur in seiner Sitzung und ist entfernt – der
--          Text ist nicht mehr abrufbar (Conv.DropDeadCensorLinks, P3-ezChat-10),
--     nur wartende eigene Nachrichten (s = "q"; Delivery.lua, Prüfung auf Blizzards Regeln vom 17.11.2026, Risiko 9,
--     Welle 28):
--     n = Zahl der Zustellversuche, f = Zeit des ersten Versuchs (time()),
--     h = Zeitpunkt des Anhaltens (time()): angehalten nach Delivery.MAX_TRIES Versuchen bzw. Delivery.MAX_SPAN ab f –
--         wartet ohne weitere Versuche, bis der Spieler „Jetzt zustellen versuchen“ wählt oder dem Partner eine neue
--         Nachricht schreibt (Delivery.Retry bzw. Delivery.Queue setzen n, f und h zurück),
-- }

local Conv = {}
ns.Conv = Conv

local MAX_CONVOS = 50
local listeners = {}

function Conv.OnChange(fn) listeners[#listeners + 1] = fn end

function Conv.Changed(key)
    for _, fn in ipairs(listeners) do
        local ok, err = pcall(fn, key)
        if not ok then ns.Error(err) end
    end
end

-- Gelesen: Zähler auf 0 und nur den Zählern Bescheid geben (Chat-Knopfleiste, Freundesliste, Schnittstelle).
-- Bewusst ohne Conv.Changed, das Fenster und Gesprächsansicht neu aufbauen würde.
local readListeners = {}
function Conv.OnRead(fn) readListeners[#readListeners + 1] = fn end

function Conv.MarkRead(convo)
    if not convo or (convo.unread or 0) == 0 then return end
    convo.unread = 0
    for _, fn in ipairs(readListeners) do ns.Try("Read", fn) end
end

function Conv.KeyOf(name, bn)
    if type(name) ~= "string" then return nil end
    return (bn and "bn:" or "") .. name:lower()
end

-- Menüzeile eines Gesprächs: Name (Battle.net hellblau), „(ungelesen)“ in Gold, „wartet“ in Grau – dieselbe
-- Zeile im Menü „Neues Gespräch → Zuletzt“ und in der Gesprächsauswahl am Chat (V-072).
function Conv.MenuLabel(convo)
    local label = Conv.Display(convo)
    if not convo then return label end
    if convo.bn then label = ns.ColorText("bnet", label) end
    local unread, queued = convo.unread or 0, Conv.CountQueued(convo)
    if unread > 0 then label = label .. " " .. ezCore.Gold("(" .. unread .. ")") end
    if queued > 0 then label = label .. " " .. ezCore.Grey(ns.L.ROW_QUEUED:format(queued)) end
    return label
end

function Conv.Display(convo)
    if not convo then return "?" end
    if convo.bn then return convo.name:match("^(.-)#") or convo.name end
    return ns.Short(convo.name)
end

function Conv.Sorted()
    local list = {}
    if not ns.C then return list end
    for key, convo in pairs(ns.C.convos) do
        list[#list + 1] = { key = key, convo = convo }
    end
    table.sort(list, function(a, b)
        local ta, tb = a.convo.last or 0, b.convo.last or 0
        if ta ~= tb then return ta > tb end
        return a.key < b.key
    end)
    return list
end

-- Offene Gespräche (Auswahl in der Reiterleiste), neueste zuerst.
function Conv.Open()
    local list = {}
    for _, item in ipairs(Conv.Sorted()) do
        if not item.convo.closed then list[#list + 1] = item end
    end
    return list
end

function Conv.FirstQueued(convo)
    if not convo then return nil end
    for _, msg in ipairs(convo.msgs) do
        if msg.o and msg.s == "q" then return msg end
    end
    return nil
end

function Conv.CountQueued(convo)
    local count = 0
    if convo then
        for _, msg in ipairs(convo.msgs) do
            if msg.o and msg.s == "q" then count = count + 1 end
        end
    end
    return count
end

-- Ungelesene bzw. wartende Nachrichten über alle Gespräche (Chat-Knopfleiste, Freundesliste, Schnittstelle).
function Conv.UnreadTotal()
    local total = 0
    if ns.C then
        for _, convo in pairs(ns.C.convos) do total = total + (convo.unread or 0) end
    end
    return total
end

-- Anzahl der Gespräche mit ungelesenen Nachrichten (ezPanels Meldung „n ungelesene Gespräche“). Stumme zählen
-- nicht – auch dann nicht, wenn alte Daten dort noch einen Zähler tragen.
function Conv.UnreadConvos()
    local count = 0
    if ns.C then
        for _, convo in pairs(ns.C.convos) do
            if not convo.muted and (convo.unread or 0) > 0 then count = count + 1 end
        end
    end
    return count
end

function Conv.QueuedTotal()
    local total = 0
    if ns.C then
        for _, convo in pairs(ns.C.convos) do total = total + Conv.CountQueued(convo) end
    end
    return total
end

function Conv.QueuedKeys()
    local keys = {}
    if not ns.C then return keys end
    for key, convo in pairs(ns.C.convos) do
        if Conv.FirstQueued(convo) then keys[#keys + 1] = key end
    end
    return keys
end

-- Trägt das Gespräch eigene Schalter des Spielers – Stumm, Alarm oder eine eigene Aufbewahrung (auch „nie kürzen“)?
-- Solche Gespräche bleiben beim Ausloggen (Conv.Keeps) und fallen nie der Obergrenze zum Opfer (Conv.Prune;
-- P3-ezChat-03, Prüfung aller Module vom 05.12.2026: vorher löschte die Obergrenze sie samt Stumm und Verlauf).
function Conv.HasOwnSettings(convo)
    return convo ~= nil and (convo.muted == true or convo.alarm == true or convo.keepDays ~= nil)
end

-- Höchstens MAX_CONVOS Gespräche mit Verlauf; die ältesten ohne wartende Nachrichten fallen weg.
-- Leere Gespräche (nur geöffnet, noch nichts geschrieben) zählen nicht mit und verdrängen keinen
-- Verlauf; sie fallen beim Ausloggen weg. Gespräche mit eigenen Schaltern (Conv.HasOwnSettings) zählen auch nicht
-- mit und bleiben – sie entstehen nur durch eine Wahl des Spielers. keepKey: das Gespräch, das gerade eine
-- Nachricht bekommt – es bleibt, auch wenn sein Zeitstempel alt ist (früher geöffnet, alter Brief).
Conv.MAX_CONVOS = MAX_CONVOS
function Conv.Prune(keepKey)
    local keep = keepKey and ns.C.convos[keepKey]
    -- zählt vorab mit, damit dafür ein anderes weicht
    local filled = (keep and #keep.msgs > 0 and not Conv.HasOwnSettings(keep)) and 1 or 0
    for _, item in ipairs(Conv.Sorted()) do
        if item.key ~= keepKey and #item.convo.msgs > 0 and not Conv.HasOwnSettings(item.convo) then
            filled = filled + 1
            if filled > MAX_CONVOS and not Conv.FirstQueued(item.convo) then ns.C.convos[item.key] = nil end
        end
    end
end

function Conv.Get(name, bn, create)
    local key = Conv.KeyOf(name, bn)
    if not key or not ns.C then return nil end
    local convo = ns.C.convos[key]
    if not convo and create then
        convo = { name = name, bn = bn and true or nil, msgs = {}, unread = 0, last = time() }
        ns.C.convos[key] = convo
        Conv.Prune()
    end
    return convo, key
end

-- Gespräch unter einem neuen Namen führen; gibt es den schon, werden beide zusammengelegt.
function Conv.Rename(key, newName)
    local convo = ns.C and ns.C.convos[key]
    local newKey = Conv.KeyOf(newName, convo and convo.bn)
    if not convo or not newKey then return key end
    if newKey == key then
        convo.name = newName
        return key
    end
    local target = ns.C.convos[newKey]
    ns.C.convos[key] = nil
    if not target then
        convo.name = newName
        ns.C.convos[newKey] = convo
    else
        for _, msg in ipairs(convo.msgs) do target.msgs[#target.msgs + 1] = msg end
        table.sort(target.msgs, function(a, b) return (a.t or 0) < (b.t or 0) end)
        target.last = math.max(target.last or 0, convo.last or 0)
        -- Stumm und Alarm gelten weiter, wenn eines der beiden sie hatte; die Klasse bleibt, wenn das Ziel keine
        -- kennt; offen in der Gesprächsauswahl, sobald eines der beiden offen war (V-070).
        target.muted = (target.muted or convo.muted) and true or nil
        target.alarm = (target.alarm or convo.alarm) and true or nil
        target.class = target.class or convo.class
        if not convo.closed then target.closed = nil end
        target.unread = target.muted and 0 or ((target.unread or 0) + (convo.unread or 0))
        Conv.TrimMessages(target.msgs, ns.Number("keepCount"))
    end
    if ns.Window and ns.Window.Renamed then ns.Window.Renamed(key, newKey) end
    if ns.ChatView and ns.ChatView.Renamed then ns.ChatView.Renamed(key, newKey) end
    Conv.Changed(newKey)
    return newKey
end

-- Namen eines Charakter-Gesprächs vereinheitlichen und auf Forever den Nachnamen
-- ergänzen, wenn er inzwischen bekannt ist. Gibt den (neuen) Schlüssel zurück.
function Conv.Fix(key)
    local convo = key and ns.C and ns.C.convos[key]
    if not convo or convo.bn then return key end
    local full = ns.CompleteName(ns.FullName(convo.name) or convo.name)
    if full ~= convo.name then return Conv.Rename(key, full) end
    return key
end

-- Älteste Nachrichten über der Obergrenze entfernen, wartende bleiben immer.
local Trim
function Conv.TrimMessages(msgs, cap) return Trim(msgs, cap) end
function Trim(msgs, cap)
    local excess = #msgs - cap
    if excess <= 0 then return end
    local kept = {}
    for _, msg in ipairs(msgs) do
        if excess > 0 and msg.s ~= "q" then
            excess = excess - 1
        else
            kept[#kept + 1] = msg
        end
    end
    wipe(msgs)
    for i, msg in ipairs(kept) do msgs[i] = msg end
end

-- entry.quiet = true: nicht als ungelesen zählen (z. B. Erstübernahme alter Nachrichten).
function Conv.Add(name, bn, entry)
    local convo, key = Conv.Get(name, bn, true)
    if not convo then return nil end
    local quiet = entry.quiet
    entry.quiet = nil
    entry.t = entry.t or time()

    local msgs = convo.msgs
    local i = #msgs
    while i > 0 and (msgs[i].t or 0) > entry.t do i = i - 1 end
    table.insert(msgs, i + 1, entry)
    Trim(msgs, ns.Number("keepCount"))

    if entry.t > (convo.last or 0) then convo.last = entry.t end
    if #msgs == 1 then Conv.Prune(key) end   -- erst mit der ersten Nachricht zählt das Gespräch zur Obergrenze
    if not convo.muted then convo.closed = nil end   -- neue Nachricht: wieder unter den offenen Gesprächen
    if entry.o and not entry.a then convo.unread = 0 end   -- wer antwortet, hat gelesen (die automatische Antwort nicht)
    if not entry.o and not quiet and not convo.muted then
        convo.unread = (convo.unread or 0) + 1
        if ns.Window then ns.Window.OnIncoming(key) end
        if entry.v == "p" and ns.Chat then ns.Chat.ShowIncoming(key, convo, entry) end
        if ns.Alarms then ns.Alarms.Incoming(convo, entry) end
    end
    Conv.Changed(key)
    return convo, key, entry
end

-- Stumm bzw. Alarm für ein Gespräch umschalten (Knöpfe im Gesprächsfenster, Menü der Gesprächsauswahl).
function Conv.SetFlag(key, flag, value)
    local convo = key and ns.C and ns.C.convos[key]
    if not convo or (flag ~= "muted" and flag ~= "alarm") then return end
    convo[flag] = value and true or nil
    if flag == "muted" and value then convo.unread = 0 end
    Conv.Changed(key)
end

---------------------------------------------------------------------------
-- Klasse des Partners (Klassenfarbe im Gesprächsfenster)
---------------------------------------------------------------------------

-- Klasse aus der GUID eines Ereignisses merken (Flüstern liefert sie mit).
function Conv.NoteClass(key, guid)
    local convo = key and ns.C and ns.C.convos[key]
    if not convo or convo.bn then return end
    convo.class = ezCore.ClassOfGUID(guid) or convo.class
end

-- Klasse des Partners: gemerkt, sonst aus Freundesliste, Battle.net oder Gilde (und dann gemerkt).
function Conv.ClassOf(convo)
    if not convo then return nil end
    if convo.class then return convo.class end
    local info = ns.Delivery and ns.Delivery.PartnerInfo(convo)
    if info and type(info.classFile) == "string" and info.classFile ~= "" then
        if not convo.bn then convo.class = info.classFile end
        return info.classFile
    end
    return nil
end

---------------------------------------------------------------------------
-- Suche
---------------------------------------------------------------------------

-- Passt das Gespräch zur Suche (query klein geschrieben)? Rückgabe: Anzahl passender Nachrichten,
-- die neueste davon und ob der Name passt.
function Conv.Search(convo, query)
    if not convo or type(query) ~= "string" or query == "" then return 0, nil, false end
    local byName = Conv.Display(convo):lower():find(query, 1, true) ~= nil
        or convo.name:lower():find(query, 1, true) ~= nil
    local count, last = 0, nil
    for _, msg in ipairs(convo.msgs) do
        if type(msg.m) == "string" and ns.PlainText(msg.m):lower():find(query, 1, true) then
            count = count + 1
            last = msg
        end
    end
    return count, last, byName
end

function Conv.MessageMatches(msg, query)
    if not query or query == "" then return true end
    return type(msg.m) == "string" and ns.PlainText(msg.m):lower():find(query, 1, true) ~= nil
end

function Conv.Cancel(key)
    local convo = ns.C and ns.C.convos[key]
    if not convo then return 0 end
    local count = 0
    for _, msg in ipairs(convo.msgs) do
        if msg.o and msg.s == "q" then
            msg.s = "x"
            count = count + 1
        end
    end
    if count > 0 then Conv.Changed(key) end
    return count
end

function Conv.Delete(key)
    if not ns.C then return end
    ns.C.convos[key] = nil
    Conv.Changed(key)
end

---------------------------------------------------------------------------
-- Verlaufspflege: Aufbewahrung nach Tagen, Verlauf eines Partners löschen oder kopieren
---------------------------------------------------------------------------

-- Aufbewahrung in Tagen für dieses Gespräch: eigene Wahl (Menü des Gesprächs), sonst die Einstellung keepDays.
-- 0 = nie nach Tagen kürzen (die Obergrenze „Nachrichten je Gespräch“ gilt immer).
function Conv.KeepDays(convo)
    local own = convo and tonumber(convo.keepDays)
    if own then return math.max(0, math.floor(own)) end
    return math.max(0, ns.Number("keepDays"))
end

-- Nachrichten, die älter sind als die Aufbewahrung, entfernen; wartende bleiben immer. Der Bereich „Gefiltert“
-- (Spam.lua) folgt der Einstellung keepDays. → Anzahl entfernter Nachrichten in Gesprächen
function Conv.Expire(now)
    if not ns.C then return 0 end
    now = now or time()
    if ns.Spam then ns.Spam.Expire(now) end
    local removed = 0
    for key, convo in pairs(ns.C.convos) do
        local days = Conv.KeepDays(convo)
        if days > 0 then
            local cutoff, kept = now - days * 86400, {}
            for _, msg in ipairs(convo.msgs) do
                if msg.s == "q" or (msg.t or now) >= cutoff then kept[#kept + 1] = msg end
            end
            if #kept < #convo.msgs then
                removed = removed + #convo.msgs - #kept
                convo.msgs = kept
                if (convo.unread or 0) > #kept then convo.unread = #kept end
                Conv.Changed(key)
            end
        end
    end
    return removed
end

-- Eigene Aufbewahrung eines Gesprächs setzen (nil = wie eingestellt). → Anzahl dabei entfernter Nachrichten
function Conv.SetKeepDays(key, days)
    local convo = key and ns.C and ns.C.convos[key]
    if not convo then return 0 end
    convo.keepDays = days and math.max(0, math.floor(tonumber(days) or 0)) or nil
    local removed = Conv.Expire()
    Conv.Changed(key)
    return removed
end

-- Verlauf eines Partners löschen: das Gespräch bleibt (Stumm, Alarm, Aufbewahrung – auch über das Ausloggen hinaus,
-- Conv.Keeps), wartende Nachrichten auch.
-- → Anzahl gelöschter Nachrichten
function Conv.ClearHistory(key)
    local convo = key and ns.C and ns.C.convos[key]
    if not convo then return 0 end
    local kept = {}
    for _, msg in ipairs(convo.msgs) do
        if msg.s == "q" then kept[#kept + 1] = msg end
    end
    local removed = #convo.msgs - #kept
    convo.msgs = kept
    convo.unread = 0
    Conv.Changed(key)
    return removed
end

-- Verlauf eines Gesprächs als reiner Text zum Kopieren (eine Zeile je Nachricht, ohne Farben und Links).
function Conv.CopyText(convo)
    if not convo then return "" end
    local lines, partner = {}, Conv.Display(convo)
    for _, msg in ipairs(convo.msgs) do
        local who = msg.o and ns.L.YOU or partner
        lines[#lines + 1] = ("[%s] %s: %s"):format(date(ns.L.DATE_YEAR .. " %H:%M", msg.t), who, ns.PlainText(msg.m or ""))
    end
    return table.concat(lines, "\n")
end

-- Ungefähre Größe des gespeicherten Verlaufs (für /ezchat diag): Gespräche, Nachrichten, Bytes (Text und
-- geschätzter Aufwand je Eintrag in der SavedVariables-Datei).
function Conv.StorageSize()
    local convos, msgs, bytes = 0, 0, 0
    for key, convo in pairs(ns.C and ns.C.convos or {}) do
        convos = convos + 1
        bytes = bytes + #key + #(convo.name or "") + 40
        for _, msg in ipairs(convo.msgs) do
            msgs = msgs + 1
            bytes = bytes + #(type(msg.m) == "string" and msg.m or "") + 30
        end
    end
    return convos, msgs, bytes
end

-- Verlauf löschen: alles außer wartenden Nachrichten, dazu der Bereich „Gefiltert“ (Spam.lua).
function Conv.ClearAll()
    if not ns.C then return end
    if ns.Spam then ns.Spam.Clear() end
    for key, convo in pairs(ns.C.convos) do
        local kept = {}
        for _, msg in ipairs(convo.msgs) do
            if msg.s == "q" then kept[#kept + 1] = msg end
        end
        convo.msgs = kept
        convo.unread = 0
        if #kept == 0 then ns.C.convos[key] = nil end
    end
    Conv.Changed(nil)
end

---------------------------------------------------------------------------
-- Flüstern mitschreiben
---------------------------------------------------------------------------

-- Absender/Empfänger eines Flüsterns → voller Name (Nachname notfalls ergänzt).
local function WhisperName(raw)
    local full = ns.FullName(raw)
    return full and ns.CompleteName(full)
end

-- Argument 12 der Flüster-Ereignisse ist die GUID des Partners (für die Klassenfarbe).
-- GUID je Gespräch, nur im Arbeitsspeicher: für Blizzards Spieler-Menü im Gesprächskopf (Window.PlayerMenu).
Conv.guids = {}

---------------------------------------------------------------------------
-- Flüstern während der Chat-Sperre (P3-ezChat-05, Prüfung aller Module vom 05.12.2026)
---------------------------------------------------------------------------
-- Während der Chat-Sperre (ns.ChatBlocked: Bosskampf, Mythisch+, PvP-Match, Dungeon, Schlachtzug) kommen Flüstern und
-- Battle.net-Flüstern mit geheimem Text und Absender (ChatInfoDocumentation.lua: CHAT_MSG_WHISPER,
-- CHAT_MSG_BN_WHISPER – SecretInChatMessagingLockdown). ezChat kann sie weder speichern noch einem Gespräch zuordnen;
-- Blizzard schreibt sie nur in sein Chatfenster. Auslöser ist das Ereignis selbst, keine vermutete Lage: Jedes
-- eingehende Flüstern mit geheimem Text oder Absender zählt seit dem Einloggen mit (/ezchat status, Prüfschritt). Verdeckt
-- die Gesprächsansicht Blizzards Chatfenster gerade, zählt es zusätzlich ein Zähler, den der Reiter „Gespräche“, das
-- Symbol „Gesprächsfenster“ in der Chat-Knopfleiste und der Kopf der Gesprächsansicht zeigen (ChatView.lua, ChatBar.lua);
-- ohne Ansicht steht das Flüstern sichtbar in Blizzards Chatfenster, dann bleiben Zahl und Leuchten weg. Zurück auf 0
-- geht der Zähler, sobald du Blizzards Chatfenster wieder siehst (Klick auf einen Chat-Reiter, Ansicht schließen). Nur
-- Zahlen, nie ein Inhalt; nichts davon wird gespeichert.
local locked = 0                                     -- verdeckt von der Gesprächsansicht, seit dem letzten Blick ins Chatfenster
local seen = { whisper = { 0, 0 }, bn = { 0, 0 } }   -- seit dem Einloggen: { lesbar, gesperrt }

-- Eingehendes Flüstern zählen. → true, wenn es gesperrt war (dann nichts weiter damit tun).
function Conv.NoteWhisper(bn, ...)
    local count = seen[bn and "bn" or "whisper"]
    if ns.Usable(...) then
        count[1] = count[1] + 1
        return false
    end
    count[2] = count[2] + 1
    if ns.ChatView and ns.ChatView.Active() then
        locked = locked + 1
        Conv.Changed(nil)   -- Reiter, Chat-Knopfleiste und Kopf der Gesprächsansicht nennen es
    end
    return true
end

-- Gesperrtes Flüstern, das die Gesprächsansicht verdeckt (Reiter, Chat-Knopfleiste, Kopf der Ansicht)
function Conv.LockedWhispers() return locked end
-- Gesperrtes Flüstern seit dem Einloggen, mit Battle.net (/ezchat status)
function Conv.LockedSinceLogin() return seen.whisper[2] + seen.bn[2] end

-- Blizzards Chatfenster ist wieder zu sehen: Zähler zurück auf 0.
function Conv.ClearLocked()
    if locked == 0 then return false end
    locked = 0
    Conv.Changed(nil)
    return true
end

-- Prüfschritt „/ez debug pruefe chatsperre“ (Entwicklerwerkzeug, nur deutsch, nur lesend, auch im Kampf): welche
-- Sperre gilt laut Blizzard und ezCore, ob Addon-Nachrichten gesperrt sind und wie viele Flüsternachrichten seit dem
-- Einloggen lesbar bzw. gesperrt ankamen – je Lage einmal ausführen (Dungeon ohne Kampf, im Kampf, am Boss,
-- Schlachtfeld). Nie ein Inhalt, nie ein Name.
function Conv.CheckLocks(out)
    out("Chat-Sperre (InChatMessagingLockdown)", ns.InLockdown() == true)
    for _, kind in ipairs(ezCore.RESTRICTIONS or {}) do
        out("Sperre " .. kind, ezCore.RestrictionState(kind) or "unbekannt")
    end
    local api = rawget(_G, "C_ChatInfo")
    local outgoing = api and ezCore.Call(api.AreOutgoingAddonChatMessagesRestricted)
    out("Addon-Nachrichten gesperrt (AreOutgoingAddonChatMessagesRestricted)", outgoing == nil and "unbekannt" or outgoing)
    out("Im Kampf", ns.InCombat() == true)
    local inside, kind = ezCore.InInstance()
    out("In einer Instanz", inside == true and tostring(kind or "?") or false)
    out("ezChat sieht die Sperre (graue Schalter, liest nichts)", ns.ChatBlocked())
    out("Flüstern seit dem Einloggen: lesbar / gesperrt", seen.whisper[1] .. " / " .. seen.whisper[2])
    out("Battle.net-Flüstern seit dem Einloggen: lesbar / gesperrt", seen.bn[1] .. " / " .. seen.bn[2])
    out("Zähler am Reiter „Gespräche“", locked)
end
if ezCore.Debug and ezCore.Debug.AddCheck then
    ezCore.Debug.AddCheck("chatsperre", { owner = "ezChat", combat = true, run = Conv.CheckLocks,
        title = "Chat-Sperre: Sperren des Spiels und lesbares bzw. gesperrtes Flüstern" })
end

---------------------------------------------------------------------------
-- Von Blizzard zensierte Flüsternachrichten (P3-ezChat-10, Prüfung aller Module vom 05.12.2026)
---------------------------------------------------------------------------
-- Mit Blizzards Echtzeit-Chatfilter (Optionen → Soziales, GlobalStrings CENSOR_SOURCE_EXCLUDE, CVar
-- excludedCensorSources; Forever-Quelle Blizzard_SettingsDefinitions_Frame/Mainline/SocialOverrides.lua, Build 71309)
-- kommt eine beanstandete Nachricht als Platzhalter
-- mit Link „[Show Message]“ (Client-Tabelle GlobalStrings, CENSORED_MESSAGE_HIDDEN: „|Hcensoredmessage:<lineID>|h“;
-- Blizzards Chatfenster zeigt dann Argument 1 unverändert, ChatFrameOverrides.lua). Erst ein Klick darauf hebt die
-- Zensur auf (C_ChatInfo.UncensorChatLine), den Text liefert danach C_ChatInfo.GetChatLineText(lineID)
-- (ItemRefHandlersShared.lua). ezChat merkt sich die lineID (Argument 11) nur im Arbeitsspeicher und ersetzt den
-- Platzhalter nach dem Klick – in Blizzards Fenstern wie in ezChats Verlauf, der den Link über SetItemRef an Blizzard
-- gibt – durch den Text. Beide Abfragen nehmen ein geheimes Argument nur ungetaintet an (AllowedWhenUntainted),
-- GetChatLineText ist während der Chat-Sperre geheim: dann wird der Text nach dem Ende der Sperre nachgetragen.
-- Dasselbe gilt für Flüstern im Bereich „Gefiltert“ (Spam.Keep); „Doch zeigen“ nimmt die gemerkte Zeile ins Gespräch
-- mit (Conv.MoveCensored). Nach /reload gilt keine lineID mehr: der tote Link fällt beim Laden weg, in Gesprächen wie
-- unter „Gefiltert“ (Merkmal cl, grauer Vermerk).
local CENSOR_LINK = "|Hcensoredmessage:"
Conv.censored = {}         -- [lineID] = Eintrag eines Gesprächs oder des Bereichs „Gefiltert“ (nur diese Sitzung)
local uncensorLater = {}   -- [lineID] = true: Text war geheim, nach dem Ende der Sperre nachtragen

local function CensoredLine(lineID, text)
    if ns.IsSecret(lineID) or type(lineID) ~= "number" then return false end
    if not ns.IsSecret(text) and type(text) == "string" and text:find(CENSOR_LINK, 1, true) then return true end
    local api = rawget(_G, "C_ChatInfo")
    local censored = api and ezCore.Call(api.IsChatLineCensored, lineID)
    return not ns.IsSecret(censored) and censored == true
end

-- Zensierte Zeile merken (aus den Flüster-Ereignissen). → true, wenn gemerkt
function Conv.NoteCensored(lineID, text, msg)
    if type(msg) ~= "table" or not CensoredLine(lineID, text) then return false end
    Conv.censored[lineID] = msg
    return true
end

-- Eintrag zieht um („Doch zeigen“ holt Gefiltertes ins Gespräch, Spam.Release): eine gemerkte zensierte Zeile zeigt
-- danach auf den neuen Eintrag. → true, wenn eine gemerkt war
function Conv.MoveCensored(from, to)
    if type(from) ~= "table" or type(to) ~= "table" then return false end
    for lineID, msg in pairs(Conv.censored) do
        if msg == from then
            Conv.censored[lineID] = to
            return true
        end
    end
    return false
end

-- Zensur aufgehoben (Blizzards Link-Klick, aus Blizzards Fenstern wie aus ezChats Verlauf): Text nachtragen.
-- → true, wenn der Eintrag jetzt den Text trägt
function Conv.Uncensor(lineID)
    if ns.IsSecret(lineID) or type(lineID) ~= "number" then return false end
    local msg = Conv.censored[lineID]
    if not msg then return false end
    local api = rawget(_G, "C_ChatInfo")
    local text = api and ezCore.Call(api.GetChatLineText, lineID)
    if ns.IsSecret(text) or type(text) ~= "string" or text == "" then
        uncensorLater[lineID] = true   -- Chat-Sperre: nichts vergleichen, nach dem Ende der Sperre noch einmal
        return false
    end
    msg.m = text
    Conv.censored[lineID] = nil
    uncensorLater[lineID] = nil
    Conv.Changed(nil)
    return true
end

-- Nach dem Ende der Chat-Sperre: liegen gebliebene Texte nachtragen. → Zahl der nachgetragenen
function Conv.UncensorLater()
    local done = 0
    for lineID in pairs(uncensorLater) do
        if Conv.Uncensor(lineID) then done = done + 1 end
    end
    return done
end
ns.OnChatUnlocked(Conv.UncensorLater)

-- Toter Link eines Eintrags (nicht aus dieser Sitzung gemerkt): entfernen, Merkmal cl. → true, wenn entfernt
local function DropDeadLink(msg)
    local text = type(msg) == "table" and msg.m
    if type(text) ~= "string" or not text:find(CENSOR_LINK, 1, true) then return false end
    local lineID = tonumber(text:match("|Hcensoredmessage:(%d+)"))
    if lineID and Conv.censored[lineID] == msg then return false end
    msg.m = (text:gsub("|Hcensoredmessage:[^|]*|h.-|h", ""))
    msg.cl = true
    return true
end

-- Nach /reload bzw. dem Einloggen: Links auf zensierte Zeilen, die nicht aus dieser Sitzung stammen, führen ins Leere.
-- Sie fallen weg – in Gesprächen wie im Bereich „Gefiltert“ –, der Eintrag bekommt das Merkmal cl (grauer Vermerk
-- L.CENSORED_LOST). → Zahl der Einträge
function Conv.DropDeadCensorLinks()
    if not ns.C then return 0 end
    local dropped = 0
    for _, convo in pairs(ns.C.convos) do
        for _, msg in ipairs(convo.msgs) do
            if DropDeadLink(msg) then dropped = dropped + 1 end
        end
    end
    for _, entry in ipairs(type(ns.C.filtered) == "table" and ns.C.filtered or {}) do
        if DropDeadLink(entry) then dropped = dropped + 1 end
    end
    if dropped > 0 then Conv.Changed(nil) end
    return dropped
end
ns.OnReady(Conv.DropDeadCensorLinks)

-- Nach Blizzards Aufheben der Zensur nachziehen: nur hooksecurefunc (Leitlinie 5), einmal je Sitzung. → true, wenn
-- jetzt eingehängt
local uncensorHooked = false
function Conv.HookUncensor()
    local api = rawget(_G, "C_ChatInfo")
    if uncensorHooked or type(api) ~= "table" or type(api.UncensorChatLine) ~= "function" then return false end
    uncensorHooked = true
    hooksecurefunc(api, "UncensorChatLine", function(lineID) ns.Try("UncensorChatLine", Conv.Uncensor, lineID) end)
    return true
end
Conv.HookUncensor()

ns.On("CHAT_MSG_WHISPER", function(_, text, sender, _, _, _, flags, _, _, _, _, lineID, guid)
    if not ns.C or Conv.NoteWhisper(false, text, sender) or type(text) ~= "string" then return end
    ns.NoteRaw("whisper", sender)
    local full = WhisperName(sender)
    if not full then return end
    -- Spam (Spam.lua): still in den Bereich „Gefiltert“ – kein Gespräch, kein Ton, keine automatische Antwort
    local reason = ns.Spam and ns.Spam.Check(text, sender, guid, flags)
    if reason then return ns.Spam.Keep(full, text, reason, lineID) end
    local _, key, msg = Conv.Add(full, false, { m = text })
    Conv.NoteCensored(lineID, text, msg)
    Conv.NoteClass(key, guid)
    if key and not ns.IsSecret(guid) and type(guid) == "string" then Conv.guids[key] = guid end
    if ns.Delivery then ns.Delivery.Online(Conv.KeyOf(full)) end
    if ns.Situation then ns.Situation.OnWhisper(key, full, false) end
end)

ns.On("CHAT_MSG_WHISPER_INFORM", function(_, text, target, _, _, _, _, _, _, _, _, _, guid)
    if not ns.C or not ns.Usable(text, target) or type(text) ~= "string" then return end
    ns.NoteRaw("inform", target)
    local full = WhisperName(target)
    if not full then return end
    local key = Conv.KeyOf(full)
    if ns.Situation and ns.Situation.TakeOwn(key, text) then
        Conv.Add(full, false, { m = text, o = true, a = true })   -- die automatische Antwort
    elseif not (ns.Delivery and ns.Delivery.OnInform(key, text)) then
        Conv.Add(full, false, { m = text, o = true })
    end
    Conv.NoteClass(key, guid)
end)

-- Battle.net: Absender kommt als Konto-ID (Argument 13), gespeichert wird der BattleTag.
ns.On("CHAT_MSG_BN_WHISPER", function(_, text, _, _, _, _, _, _, _, _, _, lineID, _, bnSenderID)
    if not ns.C or Conv.NoteWhisper(true, text, bnSenderID) or type(text) ~= "string" then return end
    local tag = ns.BNTagOf(bnSenderID)
    if not tag then return end
    local _, key, msg = Conv.Add(tag, true, { m = text, v = "b" })
    Conv.NoteCensored(lineID, text, msg)
    if ns.Delivery then ns.Delivery.Online(Conv.KeyOf(tag, true)) end
    if ns.Situation then ns.Situation.OnWhisper(key, tag, true, bnSenderID) end
end)

ns.On("CHAT_MSG_BN_WHISPER_INFORM", function(_, text, _, _, _, _, _, _, _, _, _, _, _, bnSenderID)
    if not ns.C or not ns.Usable(text) or type(text) ~= "string" then return end
    local tag = ns.BNTagOf(bnSenderID)
    if not tag then return end
    local key = Conv.KeyOf(tag, true)
    if ns.Situation and ns.Situation.TakeOwn(key, text) then
        Conv.Add(tag, true, { m = text, o = true, v = "b", a = true })   -- die automatische Antwort
        return
    end
    if ns.Delivery and ns.Delivery.OnInform(key, text) then return end
    Conv.Add(tag, true, { m = text, o = true, v = "b" })
end)

-- Gespräche aus 1.0.0 (Forever: nur Vorname mit Realm) auf volle Namen umstellen.
-- Die Gilde lädt ihr Roster erst nach dem Einloggen, darum auch danach noch einmal.
local function FixAll()
    if not ns.C then return end
    local keys = {}
    for key in pairs(ns.C.convos) do keys[#keys + 1] = key end
    for _, key in ipairs(keys) do Conv.Fix(key) end
end
ns.OnReady(FixAll)
ns.OnReady(function() Conv.Expire() end)   -- Aufbewahrung nach Tagen: beim Einloggen und beim Ausloggen
local lastFix = 0
ns.On("GUILD_ROSTER_UPDATE", function()
    if not ns.uniqueNames or not ns.C or GetTime() - lastFix < 60 then return end
    lastFix = GetTime()
    for _, convo in pairs(ns.C.convos) do
        if not convo.bn and ns.MissingSurname(convo.name) then return FixAll() end
    end
end)

-- Bleibt ein Gespräch ohne Nachrichten erhalten? Ja, wenn es eigene Schalter trägt: Stumm, Alarm oder eine eigene
-- Aufbewahrung (sonst wären sie nach „Verlauf dieses Partners löschen“ oder der Aufbewahrung beim Ausloggen weg).
function Conv.Keeps(convo)
    return convo ~= nil and (#convo.msgs > 0 or Conv.HasOwnSettings(convo))
end

-- Beim Ausloggen: Flüstern nur behalten, wenn "speichern" an ist – auch die gefilterten im Bereich „Gefiltert“.
-- Wartende Nachrichten, Briefe und Community-Nachrichten bleiben immer.
function Conv.Purge()
    if not ns.C then return end
    Conv.Expire()
    if not ns.S.historyWhisper and ns.Spam then ns.Spam.Clear() end
    for key, convo in pairs(ns.C.convos) do
        local keep
        if convo.bn then keep = ns.S.historyBN else keep = ns.S.historyWhisper end
        if not keep then
            local kept = {}
            for _, msg in ipairs(convo.msgs) do
                if msg.s == "q" or msg.v == "p" or msg.v == "c" then kept[#kept + 1] = msg end
            end
            convo.msgs = kept
        end
        if not Conv.Keeps(convo) then ns.C.convos[key] = nil end
    end
end
ns.OnLogout(Conv.Purge)

-- Spielprüfung „chatlast“ (Prüfung aller Module vom 05.12.2026, P3-uebergreifend-01: statt zweier langer /run-Zeilen
-- in docs/roadmap/ezChat.md, „Im Spiel messen“): Rechenzeit von ezCore, ezChat und ezSocial laut Blizzards
-- Addon-Profiler und die Zahl der Chatfenster, die Kanäle zeigen (so oft läuft ezChats Filter je Kanalzeile). Liest nur.
if ezCore.Debug and ezCore.Debug.AddCheck then
    ezCore.Debug.AddCheck("chatlast", {
        owner = "ezChat", combat = true,
        title = "Rechenzeit von ezCore, ezChat und ezSocial (Addon-Profiler) und Chatfenster mit Kanälen",
        run = function(out)
            local P = rawget(_G, "C_AddOnProfiler")
            local M = Enum and Enum.AddOnProfilerMetric
            if type(P) == "table" and type(M) == "table" then
                out("Profiler an", ezCore.Call(P.IsEnabled))
                for _, addon in ipairs({ "ezCore", "ezChat", "ezSocial" }) do
                    out(addon, ("Schnitt %s ms, Spitze %s ms, über 1 ms: %s"):format(
                        tostring(ezCore.Call(P.GetAddOnMetric, addon, M.RecentAverageTime)),
                        tostring(ezCore.Call(P.GetAddOnMetric, addon, M.PeakTime)),
                        tostring(ezCore.Call(P.GetAddOnMetric, addon, M.CountTimeOver1Ms))))
                end
            else
                out("C_AddOnProfiler", "fehlt")
            end
            local n = 0
            for i = 1, ns.NumChatWindows() do
                local frame = rawget(_G, "ChatFrame" .. i)
                if frame and frame.IsEventRegistered and frame:IsEventRegistered("CHAT_MSG_CHANNEL") then n = n + 1 end
            end
            out("Chatfenster mit Kanälen", n)
        end,
    })
end
