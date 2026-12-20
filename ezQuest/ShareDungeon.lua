local ADDON, ns = ...
local L = ns.L
local Core = ezCore
local Share = ns.Share

--[[
    Dungeon-Quests beim Betreten teilen (Wunsch des Nutzers vom 20.12.2026, wörtlich „wenn ich einen dungeon betrete
    möchte ich diese spezfischen dungeon quests autom. teilen, aber nur die dungeon quests von dem aktuell betretenen
    dungeon“). Betrittst du in einer Gruppe einen Dungeon oder Schlachtzug, bietet ezQuest deinen Mitspielern die
    teilbaren Quests deines Logs an, die zu genau dieser Instanz gehören – über die gedrosselte Reihe von Share.lua
    (Share.Add mit dungeon = Kennung der Instanz; eine Quest je Share.GAP Sekunden, nach der Antwort auf die vorige,
    nie im Kampf, Wiederholung bei „beschäftigt“, „tot“ oder „zu weit“ über Share.Later).

    Welche Instanz: ezCores Dungeons.Current (GetInstanceInfo → Instanz-ID → Eintrag der Dungeon-Liste, Schlüssel
    entry.key). Welche Quests: ezQuests DungeonQuests.For – die Kopfzeile im Questlog (Blizzard sortiert Dungeon-Quests
    unter den Namen der Instanz), sonst bei Quests vom Typ „Dungeon“ die Instanz, die der Titel nennt. Gleich ist eine
    Quest, deren Eintrag denselben Schlüssel hat.

    Regeln (Entscheidungen des Nutzers vom 20.12.2026):
      - Sendet ohne Klick an andere Spieler: ab Werk AUS (dungeonShare), einmal je Account ein Hinweis an Blizzards
        Questverfolgung (Core.OptInHint), sobald du in einer Gruppe eine Instanz mit eigenen teilbaren Quests betrittst
        („Aus + Hinweis (Empfohlen)“).
      - Einmal je Instanz und Gruppe: „das erstmalige betreten der gruppe“. Wer hinausgeht, stirbt und zur Leiche läuft
        oder wieder hineinkommt, löst nichts mehr aus; erst wer die Gruppe verlässt oder in einer neuen steht (keiner
        der gemerkten Mitspieler mehr da), fängt neu an. Der Merker liegt je Charakter in ezQuestDB, /reload und
        Ausloggen vergessen ihn nicht; /reload und Einloggen in der Instanz sind kein Betreten (Dungeon.LOGIN, nur für
        diese Instanz; ein Ladebildschirm hinein zählt immer).
        Schaltest du den Schalter erst drinnen ein, teilt ezQuest dann.
      - Dungeons und Schlachtzüge („Dungeons und Schlachtzüge (Empfohlen)“), jede Instanz aus ezCores Liste; über
        Join.GROUP_MAX Spielern nie ohne Klick (wie beim Beitritt).
      - Dungeon.SETTLE Sekunden nach dem Ladebildschirm, damit die Mitspieler auch drinnen sind; wer noch draußen ist,
        bekommt sie über Share.Later später noch einmal. Verlässt du die Instanz vorher, entfällt der Rest.
      - Keine Obergrenze je Instanz: gewünscht sind alle Quests der Instanz.
      - Rücksicht (Leitlinie 9): teilt ein anderes Addon Quests (Funktion questShare), hält sich ezQuest zurück.
    Lücken (offen): Quests, die Blizzard unter dem Gebiet statt unter der Instanz führt und deren Titel die Instanz nicht
    nennt, und Instanzen, die ezCores Liste nicht kennt, teilt ezQuest nicht – bei Quests vom Typ „Dungeon“ sagt das
    schon heute ihr Tooltip (DungeonQuests.Unknown, L.DUNGEON_UNKNOWN). /ezq status nennt die zuletzt betretene Instanz und die Zahl.
    Sichtbar (Leitlinie 3): Haken auf der Einstellungsseite (Abschnitt „Quests teilen“) und im Zahnrad-Menü am Questlog.
]]

local Dungeon = Share.Dungeon     -- in Share.lua angelegt (mit leeren Fassungen)
local Call, Num = Core.Call, Core.Num

Dungeon.SETTLE = 5      -- Sekunden nach dem Betreten, bis die Quests in die Reihe kommen
Dungeon.LOGIN = 15      -- Sekunden nach /reload oder Einloggen, in denen nichts als Betreten zählt (die Gruppe lädt nach)
Dungeon.done = {}       -- [Instanz-Schlüssel] = true: in dieser Gruppe schon betreten; liegt je Charakter in ezQuestDB
                        -- (shareDungeon), damit /reload und Ausloggen draußen es nicht vergessen (Review vom 20.12.2026)
Dungeon.pending = {}    -- [Instanz-Schlüssel] = true, solange der Zeitgeber läuft
Dungeon.lastKey = nil   -- zuletzt betretene Instanz (für den Status)
Dungeon.lastName = nil
Dungeon.lastCount = 0   -- so viele Quests kamen dabei in die Reihe

-- Merker des Charakters in ezQuestDB: { done = { [Schlüssel] = true }, guids = { [GUID] = true } } – guids sind die
-- Mitspieler beim letzten Blick; ist keiner von ihnen mehr da, ist es eine neue Gruppe.
local function Store()
    local db, char = ns.db, ns.charKey or Core.charKey
    if type(db) ~= "table" or type(char) ~= "string" then return nil end
    if type(db.shareDungeon) ~= "table" then db.shareDungeon = {} end
    local s = db.shareDungeon[char]
    if type(s) ~= "table" then
        s = {}
        db.shareDungeon[char] = s
    end
    if type(s.done) ~= "table" then s.done = {} end
    if type(s.guids) ~= "table" then s.guids = {} end
    return s
end

-- Gespeicherten Merker übernehmen (OnReady).
function Dungeon.Load()
    local s = Store()
    if s then Dungeon.done = s.done end
    return s ~= nil
end

-- Alles vergessen: neue Gruppe oder keine mehr. keepGuids: die eben gemerkten Mitspieler der neuen Gruppe behalten.
function Dungeon.Forget(keepGuids)
    Dungeon.done, Dungeon.hintKey = {}, nil
    local s = Store()
    if s then
        s.done = Dungeon.done
        if not keepGuids then s.guids = {} end
    end
end

-- GUIDs der Mitspieler (ohne dich); gesperrte oder fehlende fallen weg. → Menge, Anzahl
local function MemberGuids()
    local set, n = {}, 0
    for _, unit in ipairs(Share.Members()) do
        local guid = Core.Plain(Call(rawget(_G, "UnitGUID"), unit))
        if type(guid) == "string" and guid ~= "" and not set[guid] then set[guid], n = true, n + 1 end
    end
    return set, n
end

-- Noch dieselbe Gruppe wie beim letzten Blick? Ja, solange einer der gemerkten Mitspieler da ist (oder nichts
-- lesbar ist); der Merker rückt mit, damit ein Wechsel einzelner Mitspieler die Gruppe nicht neu macht.
function Dungeon.SameGroup()
    local s = Store()
    local now, n = MemberGuids()
    if not s or n == 0 then return true end
    local same = next(s.guids) == nil
    for guid in pairs(s.guids) do
        if now[guid] then
            same = true
            break
        end
    end
    s.guids = now
    return same
end

function Dungeon.Active()
    return ns.Enabled("dungeonShare") and not Share.Other()
end

-- Instanz, in der du stehst: Schlüssel und Eintrag aus ezCores Liste, sonst nil.
function Dungeon.Here()
    local D = Core.Dungeons
    if type(D) ~= "table" or type(D.Current) ~= "function" then return nil end
    local entry = Call(D.Current)
    local key = type(entry) == "table" and Num(entry.key) or nil
    if not key then return nil end
    return key, entry
end

-- Teilbare Quests deines Logs, die zu dieser Instanz gehören, in der Reihenfolge des Logs.
function Dungeon.Quests(key)
    local list = {}
    local DQ = ns.DungeonQuests
    if not key or type(DQ) ~= "table" or type(DQ.For) ~= "function" then return list end
    for _, row in ipairs(Core.QuestLogEntries() or {}) do
        local entry = DQ.For(row.id)
        if type(entry) == "table" and Num(entry.key) == key and Share.Pushable(row.id) then list[#list + 1] = row.id end
    end
    return list
end

-- Darf ezQuest jetzt ohne Klick teilen? Gruppe, Blizzards Teilen da, nicht zu groß.
function Dungeon.Allowed()
    return type(rawget(_G, "QuestLogPushQuest")) == "function" and Share.InGroup() and not Share.Join.Big()
end

-- Aus Share.lua (Next): Gilt ein Eintrag der Reihe noch? Schalter an und du stehst noch in derselben Instanz.
function Dungeon.Ready(_, key)
    if not Dungeon.Active() or not Dungeon.Allowed() then return false end
    return key ~= nil and Dungeon.Here() == key
end

-- Die Quests der Instanz in die Reihe stellen. → Anzahl neu in der Reihe
function Dungeon.Offer(key)
    if not key or Dungeon.done[key] or not Dungeon.Active() or not Dungeon.Allowed() then return 0 end
    local here, entry = Dungeon.Here()
    if here ~= key then return 0 end
    Dungeon.done[key] = true
    local added = 0
    for _, questID in ipairs(Dungeon.Quests(key)) do
        if Share.Add(questID, false, false, key) then added = added + 1 end
    end
    Dungeon.lastKey, Dungeon.lastName, Dungeon.lastCount = key, Core.Plain(entry and entry.name), added
    return added
end

-- Hinweis, wenn der Schalter aus ist und es hier etwas zu teilen gäbe (einmal je Account, Core.OptInHint).
local function Hint(key)
    if ns.Enabled("dungeonShare") or Share.Other() or not Dungeon.Allowed() then return false end
    if #Dungeon.Quests(key) == 0 then return false end
    Dungeon.hintKey = key
    local O = Core.OptInHint
    if O and O.ShowSoon then
        ns.AfterCombat(function() O.ShowSoon("tracker") end, "dungeonHint")
        return true
    end
    return false
end

-- Nachsehen, ob du gerade eine Instanz betreten hast. base: true = /reload oder Einloggen – kein Betreten; "enter" =
-- ein Ladebildschirm hinein, zählt immer als Betreten. Für Dungeon.LOGIN Sekunden nach /reload oder Einloggen gilt die
-- Instanz, in der du dabei standest, als schon betreten – meldet das Spiel die Gruppe erst danach, zählt ihr
-- Eintreffen nicht als Betreten; gehst du in der Spanne in eine Instanz hinein, schon (Gegenprüfung vom 20.12.2026).
-- → true, wenn das Teilen vorgemerkt ist
function Dungeon.Check(base)
    local now = Core.Uptime()
    if base == true then
        Dungeon.loginUntil, Dungeon.loginKey = now + Dungeon.LOGIN, Dungeon.Here()
        C_Timer.After(Dungeon.LOGIN, function() ns.Try("ShareDungeon", Dungeon.Check, "settled") end)
    end
    local window = base == "settled" or (Dungeon.loginUntil ~= nil and now < Dungeon.loginUntil)
    if not Share.InGroup() then
        -- ohne Gruppe fängt die nächste neu an (nach dem Einloggen erst, wenn die Spanne um ist)
        if not window or base == "settled" then Dungeon.Forget() end
        return false
    end
    if not Dungeon.SameGroup() then Dungeon.Forget(true) end
    local key = Dungeon.Here()
    if not key then return false end
    local settling = window and base ~= "enter" and key == Dungeon.loginKey
    if base == true or settling then
        Dungeon.done[key] = true
        return false
    end
    if Dungeon.done[key] or Dungeon.pending[key] then return false end
    if not Dungeon.Active() then
        Hint(key)
        return false
    end
    Dungeon.pending[key] = true
    C_Timer.After(Dungeon.SETTLE, function()
        Dungeon.pending[key] = nil
        ns.Try("ShareDungeon", Dungeon.Offer, key)
    end)
    return true
end

-- Zeilen für /ezq status
function Dungeon.StatusLines()
    if not Dungeon.lastKey then return {} end
    return { L.STATUS_DUNGEON_SHARE:format(Dungeon.lastName or tostring(Dungeon.lastKey), Dungeon.lastCount) }
end

-- Spielprüfung (/ez debug pruefe dungeonteilen): wo du stehst und welche Quests des Logs zu welcher Instanz gehören –
-- zeigt die Lücken der Zuordnung (Quest ohne Instanz, Instanz nicht in ezCores Liste).
function Dungeon.CheckReport(out)
    local key, entry = Dungeon.Here()
    local inside, kind = Core.InInstance()
    out("In einer Instanz", tostring(inside) .. " (" .. tostring(kind) .. ")")
    out("Instanz laut ezCores Liste", key and ((Core.Plain(entry.name) or "?") .. " (" .. key .. ")") or "keine")
    out("Gruppe / darf teilen", tostring(Share.InGroup()) .. " / " .. tostring(Dungeon.Allowed()))
    out("Schalter an / anderes Addon", tostring(ns.Enabled("dungeonShare")) .. " / " .. tostring(Share.Other()))
    out("In dieser Gruppe schon betreten", key and tostring(Dungeon.done[key] == true) or "-")
    local DQ = ns.DungeonQuests
    for _, row in ipairs(Core.QuestLogEntries() or {}) do
        local e = DQ and DQ.For(row.id)
        local where = type(e) == "table" and ((Core.Plain(e.name) or "?") .. " (" .. tostring(e.key) .. ")")
            or (DQ and DQ.Unknown(row.id) and "Dungeon-Quest ohne Zuordnung") or "-"
        out("Quest " .. row.id .. " " .. (Core.QuestTitle(row.id) or ""),
            where .. (Share.Pushable(row.id) and ", teilbar" or ", nicht teilbar")
            .. (key and type(e) == "table" and Num(e.key) == key and ", gehört hierher" or ""))
    end
end

if Core.Debug and Core.Debug.AddCheck then
    Core.Debug.AddCheck("dungeonteilen", {
        owner = "ezQuest", combat = true,
        title = "Dungeon-Quests beim Betreten teilen: Instanz, Gruppe und Zuordnung jeder Quest im Log",
        run = function(out) Dungeon.CheckReport(out) end,
    })
end

function Dungeon.RegisterOptInHint()
    local O = Core.OptInHint
    if not (O and O.Register) then return false end
    return O.Register("ezQuest.dungeonShare", {
        owner = ADDON,
        window = "tracker",
        label = function() return L.OPT_dungeonShare end,
        what = function() return L.OPTIN_dungeonShare end,
        where = function()
            return Core.SettingsPathText("ezQuest", "OPT_HEADER_SHARE", "OPT_dungeonShare", L) .. " " .. L.OPTIN_WHERE_autoShare
        end,
        isOn = function() return ns.Enabled("dungeonShare") end,
        enable = function()
            ns.SetSetting("dungeonShare", true)
            return ns.Enabled("dungeonShare")
        end,
        applies = function()
            local tour = ns.Tracker and ns.Tracker.TourShowing
            local key = Dungeon.Here()
            return key ~= nil and key == Dungeon.hintKey and not Share.Other() and Dungeon.Allowed()
                and not (tour and tour())
        end,
        side = "left",
    })
end
Dungeon.RegisterOptInHint()

ns.OnReady(function()
    Dungeon.Load()
    Dungeon.Check(true)
    ns.On("PLAYER_ENTERING_WORLD", function(_, initial, reload)
        local base = Core.Bool(initial, false) == true or Core.Bool(reload, false) == true
        Dungeon.Check(base or "enter")
    end)
    ns.On("ZONE_CHANGED_NEW_AREA", function() Dungeon.Check(false) end)
    -- in der Instanz einer Gruppe beigetreten: wie Betreten; Gruppe verlassen: alles vergessen
    ns.On("GROUP_JOINED", function() Dungeon.Check(false) end)
    -- (ohne verbleibende Gruppe oder beim Verlassen der Instanzgruppe der Dungeonsuche; wer neben ihr nur die
    -- Heimgruppe verlässt, behält den Merker)
    ns.On("GROUP_LEFT", function(_, category)
        local instance = rawget(_G, "LE_PARTY_CATEGORY_INSTANCE")
        category = Core.Num(category)
        if not Share.InGroup() or (instance ~= nil and category ~= nil and category == instance) then Dungeon.Forget() end
    end)
    -- ein vergessener Twink (Core.ForgetChar): seinen Merker streichen
    Core.Listen("CHAR_FORGOTTEN", function(char)
        if char ~= nil and char ~= (ns.charKey or Core.charKey) and type(ns.db) == "table"
            and type(ns.db.shareDungeon) == "table" then
            ns.db.shareDungeon[char] = nil
        end
    end, "ezQuest.ShareDungeon")
end)

ns.OnSettingChanged(function(key)
    if key == "dungeonShare" and ns.Enabled("dungeonShare") then ns.Try("ShareDungeon", Dungeon.Check, false) end
end)
