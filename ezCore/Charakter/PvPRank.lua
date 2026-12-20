local _, ns = ...
local Core = ezCore

--[[
    PvP-Rang (P3-ezPanel-08): WoW Forever führt den PvP-Rang als Ruhm-Fraktion 2800 „PvP Rank Points“ – Faction.csv
    (Build 1.60.1.71309) mit RenownCurrencyID 3473 („Renown - PvP Rank“, MaxQty 14 in CurrencyTypes.csv); Blizzards
    Reiter „PvP“ im Charakterfenster liest ihn über C_MajorFactions (wow-ui-source, Zweig forever, 71309:
    Blizzard_UIPanels_Game/Camelot/PVPRankFrame.lua:1 PVP_RANK_POINTS_FACTION_ID = 2800, :91-118 Rang und Fortschritt,
    :132-160 Wochengrenze und Saison; MajorFactionsConstantsDocumentation.lua:40). Die Ranktitel bildet Blizzard aus
    Enum.PvPRanks (Rank_1 = 5 … Rank_14 = 18) und der Fraktion: PVP_RANK_<5..18>_<1 Allianz, 0 sonst> über GetText mit
    dem Geschlecht. ezCore liest dieselben Werte einmal für alle Module (nur lesen, gesperrte Werte zuerst geprüft):
      Core.PvPRank.FACTION, Core.PvPRank.HONOR        2800 bzw. 1792 („Honor Points“, MaxQty 25000 laut CurrencyTypes.csv)
      Core.PvPRank.Info()   → { rank, earned, threshold, weekMax, lastWeekMax, seasonMax, total, weekCap, seasonCap,
                                weekIncrease } oder nil (Client ohne Ruhm-Fraktion, keine Antwort oder gesperrt)
          rank        Rang 0..14 (renownLevel; 0 = ohne Rang)
          earned      Rangpunkte im Rang, threshold: Punkte bis zum nächsten Rang
          weekMax     höchster Rang, den die Wochengrenze jetzt erlaubt (currentWeekProgressiveMaxLevel);
                      lastWeekMax die der Vorwoche, seasonMax der höchste Rang der Saison (maxLevel)
          total       Punkte der Saison (GetTotalReputationForRenownLevel(rank) + earned); weekCap und seasonCap die
                      Punkte bis weekMax bzw. seasonMax; weekIncrease der Zuwachs der Wochengrenze in dieser Woche –
                      dieselbe Rechnung wie Blizzards PVPRankDetailFrameMixin:Refresh; nil, wenn der Client sie nicht nennt
      Core.PvPRank.Season()     → Rang 0..14 der laufenden Saison (nur renownLevel, ohne die Punkte-Abfragen von Info)
                                  oder nil
      Core.PvPRank.Lifetime()   → höchster Rang überhaupt (GetPVPLifetimeStats: lifetimeMaxPVPRank, ein Enum.PvPRanks-Wert,
                                  minus Offset()) oder nil
      Core.PvPRank.Ranks()      → Season(), Lifetime() – welcher der beiden einen Gegenstand freigibt (ItemSparse
                                  RequiredPVPRank), ist auf Forever unbestätigt; Knowledge.Requirement nennt beide
      Core.PvPRank.Offset()     → Versatz Enum.PvPRanks − Rang (Rank_1 − 1 = 4); die Zahl führt nur
                                  Core.ClientData.PVP_RANK_OFFSET (auch für ItemSparse), hier wird sie nur gelesen
      Core.PvPRank.Title(rank, sex, alliance) → Blizzards Ranktitel oder nil; ohne sex/alliance die des Spielers (ist
                                                seine Fraktion nicht lesbar: nil statt geraten); Rang 0 → PVP_RANK_0_NAME
      Core.PvPRank.TitleOf(charKey, rank) → Ranktitel eines Charakters aus seinen gemerkten Daten (c.sex, c.faction;
                                  Characters.lua merkt beides beim Einloggen) – nil, solange eines fehlt (ein Twink zählt
                                  erst nach seinem nächsten Einloggen); der gespielte Charakter und Rang 0 wie Title(rank)
      Core.PvPRank.SeasonEnds() → Sekunden bis zum Saisonende oder nil (Blizzard zeigt bei 0 nichts: unbekannt)
      Core.PvPRank.Of(charKey)  → gemerkter Stand { rank, earned, threshold, weekMax, seasonMax, t } (nur lesen) oder nil;
                                  t = Zeit des letzten Lesens
      Core.PvPRank.Save()       → liest neu und merkt ihn am Charakter (me.pvpRank); Nachricht PVPRANK_CHANGED (charKey),
                                  wenn sich etwas geändert hat. → true bei Änderung
    Nur Daten – Anzeige und Texte bleiben Sache der Module (ezPanel: Baustein „PvP-Rang“).
    Eine Quelle (Leitlinie 2, 15.12.2026): Vorher las Core.Factions.PvPRank (CharData.lua, für die Bedingungen der
    Gegenstände, P3-ezCore-15) denselben Rang mit eigener Fraktion 2800, und Title rechnete mit eigenem Rank_1 = 5. Jetzt
    leitet Factions.PvPRank hierher weiter (Ranks), Knowledge nimmt Ranks und Title, und den Versatz liest jeder aus
    ClientData.PVP_RANK_OFFSET.
]]

local PvPRank = {}
Core.PvPRank = PvPRank

PvPRank.FACTION = 2800
PvPRank.HONOR = 1792

Core.RegisterMessage("PVPRANK_CHANGED", "PvPRank.lua",
    "Der PvP-Rang des gespielten Charakters (Rang, Rangpunkte oder Wochengrenze) hat sich geändert (Core.PvPRank.Of).",
    "charKey")

local function MajorFactions()
    local M = rawget(_G, "C_MajorFactions")
    return type(M) == "table" and M or nil
end

-- Punkte bis zu einem Rang (GetTotalReputationForRenownLevel) oder nil.
local function TotalFor(level)
    local M = MajorFactions()
    if not (M and level) then return nil end
    return Core.Num((Core.Call(M.GetTotalReputationForRenownLevel, PvPRank.FACTION, level)))
end

function PvPRank.Info()
    local M = MajorFactions()
    if not M then return nil end
    local data = Core.Call(M.GetMajorFactionProgressionInfo, PvPRank.FACTION)
    if type(data) ~= "table" or Core.IsSecret(data) then return nil end
    local rank = Core.Num(Core.Peek(data, "renownLevel"))
    if not rank then return nil end
    local info = {
        rank = rank,
        earned = Core.Num(Core.Peek(data, "renownReputationEarned")),
        threshold = Core.Num(Core.Peek(data, "renownLevelThreshold")),
        weekMax = Core.Num(Core.Peek(data, "currentWeekProgressiveMaxLevel")),
        lastWeekMax = Core.Num(Core.Peek(data, "previousWeekProgressiveMaxLevel")),
        seasonMax = Core.Num(Core.Peek(data, "maxLevel")),
    }
    local base = TotalFor(rank)
    if base and info.earned then info.total = base + info.earned end
    info.weekCap = TotalFor(info.weekMax)
    info.seasonCap = TotalFor(info.seasonMax)
    local lastCap = TotalFor(info.lastWeekMax)
    if info.weekCap and lastCap then info.weekIncrease = info.weekCap - lastCap end
    return info
end

-- Versatz Enum.PvPRanks − Rang (PvpInfoConstantsDocumentation.lua: Rank_1 = 5); die Zahl steht nur in ClientData.
function PvPRank.Offset()
    local CD = Core.ClientData
    return CD and Core.Num(CD.PVP_RANK_OFFSET) or nil
end

-- Nur der Rang der Saison: eine Abfrage, ohne die Punkte von Info() (Knowledge.Requirement fragt je Gegenstand).
function PvPRank.Season()
    local M = MajorFactions()
    if not M then return nil end
    local data = Core.Call(M.GetMajorFactionProgressionInfo, PvPRank.FACTION)
    if type(data) ~= "table" or Core.IsSecret(data) then return nil end
    return Core.Num(Core.Peek(data, "renownLevel"))
end

function PvPRank.Lifetime()
    local offset = PvPRank.Offset()
    if not offset then return nil end
    local _, max = Core.Call(rawget(_G, "GetPVPLifetimeStats"))
    max = Core.Num(max)
    if not max then return nil end
    return math.max(0, max - offset)
end

function PvPRank.Ranks()
    return PvPRank.Season(), PvPRank.Lifetime()
end

function PvPRank.Title(rank, sex, alliance)
    rank = Core.Num(rank)
    if not rank then return nil end
    if rank <= 0 then return Core.Plain(rawget(_G, "PVP_RANK_0_NAME")) end
    if sex == nil then sex = Core.Num((Core.Call(rawget(_G, "UnitSex"), "player"))) end
    if alliance == nil then
        local group = Core.Plain((Core.Call(rawget(_G, "UnitFactionGroup"), "player")))
        if type(group) ~= "string" or group == "" then return nil end
        alliance = group == "Alliance"
    end
    local offset = PvPRank.Offset()
    if not offset then return nil end
    local key = "PVP_RANK_" .. (rank + offset) .. "_" .. (alliance and 1 or 0)
    local getText = rawget(_G, "GetText")
    local text = type(getText) == "function" and Core.Plain((Core.Call(getText, key, sex))) or nil
    if type(text) ~= "string" or text == "" then
        text = (sex == 3 and rawget(_G, key .. "_FEMALE")) or rawget(_G, key)
    end
    return type(text) == "string" and text ~= "" and text or nil
end

function PvPRank.TitleOf(charKey, rank)
    if charKey == nil or charKey == Core.charKey or (Core.Num(rank) or 1) <= 0 then return PvPRank.Title(rank) end
    local c = Core.Char(charKey)
    if type(c) ~= "table" then return nil end
    local sex, faction = Core.Num(c.sex), Core.Plain(c.faction)
    if (sex ~= 2 and sex ~= 3) or type(faction) ~= "string" or faction == "" then return nil end
    return PvPRank.Title(rank, sex, faction == "Alliance")
end

function PvPRank.SeasonEnds()
    local S = rawget(_G, "C_SeasonInfo")
    local left = type(S) == "table" and Core.Num((Core.Call(S.GetTimeUntilCurrentPVPSeasonEnd))) or nil
    if not left or left <= 0 then return nil end
    return left
end

function PvPRank.Of(charKey)
    local c = Core.Char(charKey or Core.charKey)
    return c and type(c.pvpRank) == "table" and c.pvpRank or nil
end

local SAVED = { "rank", "earned", "threshold", "weekMax", "seasonMax" }

function PvPRank.Save()
    local me = Core.me
    if not me then return false end
    local info = PvPRank.Info()
    if not info then return false end
    local old = type(me.pvpRank) == "table" and me.pvpRank or {}
    local changed = false
    for _, key in ipairs(SAVED) do
        if old[key] ~= info[key] then changed = true end
    end
    local entry = { t = time() }   -- Zeit des Lesens: der Stand der Twinks („Stand 12.12.“), auch ohne Änderung
    for _, key in ipairs(SAVED) do entry[key] = info[key] end
    me.pvpRank = entry
    if changed then Core.Fire("PVPRANK_CHANGED", Core.charKey) end
    return changed
end

local SaveLater = Core.Throttle(function() PvPRank.Save() end, 1, Core.name)
ns.On("UPDATE_FACTION", SaveLater)
ns.On("MAJOR_FACTION_RENOWN_LEVEL_CHANGED", SaveLater)
Core.Listen("CHARS_READY", function() C_Timer.After(2, function() PvPRank.Save() end) end, "ezCore.PvPRank")
