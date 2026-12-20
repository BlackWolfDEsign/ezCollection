local _, ns = ...
local Conv = ns.Conv

-- Zweier-Community: Blizzards Communities (C_Club) speichern Chat auf dem Server,
-- auch wenn der Empfänger offline ist. Gibt es eine Charakter-Community, in der nur
-- du und dein Gesprächspartner Mitglied seid, gehen Offline-Nachrichten aus dem
-- Gesprächsfenster dort hin, und ihre Nachrichten erscheinen im Gespräch.
-- Anlegen: Blizzards Communities-Fenster → Community erstellen → nur den Partner einladen.

local Community = {}
ns.Community = Community

local echo = {}         -- [Text] = GetTime() eigener Sendungen (Echo nicht doppelt aufnehmen)
local requested = {}    -- [clubId] = true: Verlauf schon angefordert
local cache, cacheAt = nil, 0

function Community.Available()
    return C_Club ~= nil and type(C_Club.GetSubscribedClubs) == "function" and type(C_Club.SendMessage) == "function"
        and Enum ~= nil and Enum.ClubType ~= nil
end

-- Aufruf mit pcall aus ezCore (nil bei Fehler oder fehlender Funktion); vorher eine eigene Kopie (V-072).
local Call = ezCore.Call
local Peek, IsSecret = ezCore.Peek, ezCore.IsSecret

-- Chat-Sperre (P3-ezChat-02, Prüfung aller Module vom 05.12.2026): Blizzards Community-Daten werden dann geheim.
-- Forever-Quelle Blizzard_APIDocumentationGenerated/ClubDocumentation.lua: GetSubscribedClubs, GetClubMembers,
-- GetMemberInfo, GetStreams, GetMessageRanges, GetMessagesInRange und RequestMoreMessagesBefore tragen
-- SecretInChatMessagingLockdown – laut SecretPredicatesDocumentation.lua bei Begegnung, M+ und PvP-Match sowie auf einer
-- Karte mit Kommunikationssperre (Dungeon, Schlachtzug). Solange liest ezChat dort gar nichts. Welche Sperren zählen,
-- steht an einer Stelle (ns.ChatBlocked in Core.lua, seit P3-ezChat-04 auch für die grauen Schalter); hier zählt
-- zusätzlich die Addon-Sperre „chat“ (Nachrichten von Addons) – vorsichtig wie seit P3-ezChat-02.
local LOCK_KINDS = { "chat" }
for _, kind in ipairs(ns.CHAT_LOCK_KINDS) do LOCK_KINDS[#LOCK_KINDS + 1] = kind end
function Community.Locked()
    return ns.ChatBlocked() or ns.Restricted("chat")   -- „active“ wie „activating“ (Beginn der Sperre)
end

-- Feld aus Blizzards Antwort, nur wenn es lesbar und nicht geheim ist (ezCore.Peek: auch eine gesperrte Tabelle gibt
-- nil statt eines Fehlers); sonst nil. Für den Fall, dass eine Sperre nicht gemeldet wird (Leitlinie 6).
local function Field(t, key)
    local value = Peek(t, key)
    if IsSecret(value) then return nil end
    return value
end

-- Geheimes Feld: der ganze Eintrag gilt als unbekannt und wird übersprungen.
local function Hidden(t, key) return IsSecret(Peek(t, key)) end

local function Length(list) return #list end

-- Zahl der Einträge einer Liste aus Blizzards Antwort; geheime, gesperrte oder fehlende Liste → 0.
local function Count(list)
    if IsSecret(list) or type(list) ~= "table" then return 0 end
    local ok, n = pcall(Length, list)
    if not ok or IsSecret(n) or type(n) ~= "number" then return 0 end
    return n
end

local function Members(clubId)
    local members = {}
    local ids = Call(C_Club.GetClubMembers, clubId)
    for i = 1, Count(ids) do
        local memberId = Field(ids, i)
        local info = memberId ~= nil and Call(C_Club.GetMemberInfo, clubId, memberId) or nil
        local name = Field(info, "name")
        if type(name) == "string" and not Hidden(info, "isSelf") then
            members[#members + 1] = { full = ns.FullName(name), self = Field(info, "isSelf") == true }
        end
    end
    return members
end

local function DefaultStream(clubId)
    local streams = Call(C_Club.GetStreams, clubId)
    local general = Enum.ClubStreamType and Enum.ClubStreamType.General
    for i = 1, Count(streams) do
        local stream = Field(streams, i)
        local streamId = Field(stream, "streamId")
        if general ~= nil and streamId ~= nil and Field(stream, "streamType") == general then return streamId end
    end
    return Field(Field(streams, 1), "streamId")
end

-- Alle Zweier-Communities: { clubId, streamId, partner = "Name-Realm", name }. Während der Chat-Sperre leer, und
-- nicht gemerkt – nach der Sperre wird gleich neu gelesen.
function Community.Pairs()
    if Community.Locked() then return {} end
    if cache and GetTime() - cacheAt < 10 then return cache end
    local list = {}
    if Community.Available() and ns.C then
        local clubs = Call(C_Club.GetSubscribedClubs)
        for i = 1, Count(clubs) do
            local club = Field(clubs, i)
            local clubId = Field(club, "clubId")
            -- erst prüfen, ob die Mitgliederzahl geheim ist; nur eine offene darf mit nil und 2 verglichen werden
            local countHidden, memberCount = Hidden(club, "memberCount"), Field(club, "memberCount")
            if clubId ~= nil and not countHidden and Field(club, "clubType") == Enum.ClubType.Character
                and (memberCount == nil or memberCount == 2) then
                local inClub = Members(clubId)
                if #inClub == 2 then
                    local partner
                    for _, member in ipairs(inClub) do
                        if not member.self and member.full then partner = member.full end
                    end
                    local streamId = partner and DefaultStream(clubId)
                    if streamId then
                        list[#list + 1] = { clubId = clubId, streamId = streamId, partner = partner, name = Field(club, "name") }
                    end
                end
            end
        end
    end
    cache, cacheAt = list, GetTime()
    return list
end

function Community.FindFor(full)
    local key = Conv.KeyOf(full)
    if not key then return nil end
    for _, pair in ipairs(Community.Pairs()) do
        if Conv.KeyOf(pair.partner) == key then return pair end
    end
    return nil
end

-- Der Merker vergleicht mit messageId.epoch (Serveruhr in Mikrosekunden): darum die Serveruhr (ezCore.Time).
local function MarkSeen(clubId)
    local key = tostring(clubId)
    local now = ezCore.Time.Now("server") + 2
    ns.C.clubs[key] = math.max(ns.C.clubs[key] or 0, now * 1000000)
end

-- Nur aus einer Eingabe des Spielers heraus aufrufen.
function Community.TrySend(convo, msg)
    if not (ns.S.community and Community.Available()) or convo.bn or not msg then return false end
    local pair = Community.FindFor(convo.name)
    if not pair then return false end
    local ok = pcall(C_Club.SendMessage, pair.clubId, pair.streamId, msg.m)
    if not ok then return false end
    echo[msg.m] = GetTime()
    MarkSeen(pair.clubId)
    msg.s, msg.v, msg.d = nil, "c", time()
    Conv.Changed(Conv.KeyOf(convo.name))
    return true
end

---------------------------------------------------------------------------
-- Live-Nachrichten
---------------------------------------------------------------------------

ns.On("CHAT_MSG_COMMUNITIES_CHANNEL", function(_, text, sender, _, channelName)
    if not (ns.C and ns.S.community) or not ns.Usable(text, sender, channelName) then return end
    if type(text) ~= "string" or type(channelName) ~= "string" then return end
    ns.NoteRaw("community", sender)
    ns.NoteRaw("channel", channelName)
    local clubText = channelName:match("^Community:([^:]+):")
    if not clubText then return end
    local pair
    for _, candidate in ipairs(Community.Pairs()) do
        if tostring(candidate.clubId) == clubText then pair = candidate end
    end
    if not pair then return end
    MarkSeen(pair.clubId)

    local full = ns.FullName(sender)
    if full and ns.IsSelf(full) then
        if echo[text] and GetTime() - echo[text] < 30 then
            echo[text] = nil
            return
        end
        Conv.Add(pair.partner, false, { m = text, o = true, v = "c" })
    else
        Conv.Add(pair.partner, false, { m = text, v = "c" })
    end
end)

---------------------------------------------------------------------------
-- Nachholen, was während du offline warst geschrieben wurde
---------------------------------------------------------------------------

-- Eine nachgeholte Nachricht: nur mit offenem Text, Stempel und Absender (geheim → übersprungen, P3-ezChat-02).
-- → Stempel (Serveruhr in Mikrosekunden, 0 = unbekannt), Text oder nil, eigene Nachricht?
local function ReadMessage(m)
    local epoch = tonumber((Field(Field(m, "messageId"), "epoch"))) or 0
    local author = Field(m, "author")
    if Hidden(m, "destroyed") or Field(m, "destroyed") or Hidden(author, "isSelf") then return epoch, nil, false end
    local content = Field(m, "content")
    if type(content) ~= "string" then return epoch, nil, false end
    return epoch, content, Field(author, "isSelf") == true
end

function Community.CatchUp()
    if not (ns.C and ns.S.community and Community.Available()) or Community.Locked() then return end
    cache = nil
    for _, pair in ipairs(Community.Pairs()) do
        local key = tostring(pair.clubId)
        local last = ns.C.clubs[key] or 0
        local ranges = Call(C_Club.GetMessageRanges, pair.clubId, pair.streamId)
        local range = Field(ranges, Count(ranges))
        local oldest, newestId = Field(range, "oldestMessageId"), Field(range, "newestMessageId")
        if oldest ~= nil and newestId ~= nil then
            local msgs = Call(C_Club.GetMessagesInRange, pair.clubId, pair.streamId, oldest, newestId)
            local newest = last
            for i = 1, Count(msgs) do
                local epoch, content, mine = ReadMessage(Field(msgs, i))
                if epoch > last and content then
                    Conv.Add(pair.partner, false, {
                        -- Serverstempel auf die PC-Uhr umrechnen, mit der alle anderen Einträge (Conv.Add:
                        -- time()) sortiert, gekürzt und in Tage geteilt werden (T16-NZ4, Gesamtreview 18.11.2026)
                        t = math.floor(ezCore.Time.FromServer(math.floor(epoch / 1000000))),
                        m = content,
                        o = mine or nil,
                        v = "c",
                        quiet = (last == 0) or nil,   -- Erstübernahme nicht als ungelesen zählen
                    })
                end
                if epoch > newest then newest = epoch end
            end
            ns.C.clubs[key] = newest
        elseif not requested[key] then
            requested[key] = true
            Call(C_Club.RequestMoreMessagesBefore, pair.clubId, pair.streamId, nil, 50)
        end
    end
end

-- Nachrichten nachholen, gesammelt: Blizzard meldet nachgeladene Verläufe oft mehrmals hintereinander.
local CatchUpSoon = ns.Throttle(function() Community.CatchUp() end, 2)

ns.On("CLUB_MESSAGE_HISTORY_RECEIVED", function() CatchUpSoon() end)
ns.On("INITIAL_CLUBS_LOADED", function() CatchUpSoon() end)
ns.On("CLUB_MEMBER_ADDED", function() cache = nil end)
ns.On("CLUB_MEMBER_REMOVED", function() cache = nil end)
ns.On("CLUB_ADDED", function() cache = nil end)
ns.On("CLUB_REMOVED", function() cache = nil end)
-- Ende einer dieser Sperren oder der Kartensperre (Dungeon verlassen; ezCore meldet jeden Wechsel): Liste neu lesen
-- und einmal nachholen, was dabei liegen blieb. Das Ende einer reinen Kampfsperre zählt nicht. Nur der Zustand
-- „inactive“ ist ein Ende: Den Beginn meldet Blizzard mit „activating“ (ns.OnChatUnlocked, Core.lua).
ns.OnChatUnlocked(function()
    cache = nil
    CatchUpSoon()
end)

ns.OnReady(function()
    C_Timer.After(8, CatchUpSoon)   -- nach dem Einloggen etwas Zeit für Blizzards Community-Liste
end)

-- Spielprüfung „/ez debug pruefe zweier“ (Entwicklerwerkzeug, nur deutsch): welche Sperre gilt laut Blizzard und
-- ezCore, und liest die Zweier-Community gerade? Nur lesend, auch im Kampf (am Boss).
function Community.CheckLocks(out)
    out("Chat-Sperre (InChatMessagingLockdown)", ns.InLockdown() == true)
    for _, kind in ipairs(LOCK_KINDS) do out("Sperre " .. kind, ezCore.RestrictionState(kind) or "unbekannt") end
    out("Kartensperre (map)", ezCore.RestrictionState("map") or "unbekannt")
    local locked = Community.Locked()
    out("liest gerade nichts", locked)
    out("Zweier-Communities", locked and "– (Sperre)" or #Community.Pairs())
end
if ezCore.Debug and ezCore.Debug.AddCheck then
    ezCore.Debug.AddCheck("zweier", { owner = "ezChat", combat = true, run = Community.CheckLocks,
        title = "Zweier-Community: Sperren des Spiels und ob ezChat gerade liest" })
end
