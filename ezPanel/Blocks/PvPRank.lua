local _, ns = ...
local L = ns.L

--[[
    PvP-Rang (P3-ezPanel-08; Entscheidung des Nutzers vom 14.12.2026, „Eigener Baustein (Empfohlen)“): Rang, Rangpunkte,
    Wochengrenze und Saisonende, wie Blizzards Reiter „PvP“ im Charakterfenster sie zeigt. Die Werte liest ezCore für alle
    Module (ezCore.PvPRank: Ruhm-Fraktion 2800 über C_MajorFactions, Ranktitel wie Blizzard, gemerkter Stand der Twinks);
    die Ehre (1792) kommt aus ezCores Währungen. Keine eigene Rechnung.
    Leiste: „Rang n – Titel“ (Titel abwählbar) und auf Wunsch die Rangpunkte bis zum nächsten Rang.
    Tooltip: Rangpunkte, Punkte der Saison gegen die Grenze dieser Woche, Zuwachs der Grenze, höchster Rang der Saison,
    Restzeit der Saison (fehlt, wenn der Client sie nicht nennt), Ehre mit Obergrenze und – mit dem gemeinsamen Schalter
    „Andere Charaktere im Tooltip“ – der gemerkte Rang der Twinks mit Stand.
    Linksklick öffnet Blizzards Charakterfenster auf dem Reiter PvP (PVPRankFrame; im Kampf ezCores Hinweis).
    Texte: Blizzards eigene, wo der Client sie hat (PVP_RANK_NUMBER_AND_TITLE, PVP_RANK_NUMBER, PVP_RANK_0_NAME,
    PVP_RANK_DETAIL_UNAVAILABLE, HONOR_POINTS), sonst ezPanels deutsche bzw. englische.
]]

local block = ns.RegisterBlock({
    id = "pvprank",
    command = "pvprang",
    name = L.PVPRANK_NAME,
    label = L.PVPRANK_LABEL,
    icon = "Interface\\Icons\\INV_BannerPVP_02",
    fallbackIcon = ezCore.ICON_FALLBACK,
    events = { "UPDATE_FACTION", "MAJOR_FACTION_RENOWN_LEVEL_CHANGED", "CURRENCY_DISPLAY_UPDATE", "PLAYER_ENTERING_WORLD" },
    defaults = {
        enabled = false, zone = "right", order = 48,
        title = true,        -- Ranktitel auf der Leiste
        progress = true,     -- Rangpunkte bis zum nächsten Rang auf der Leiste
    },
    hints = function() return { L.PVPRANK_HINT_LEFT } end,
})

-- Blizzards Text, sonst ezPanels eigener (Leitlinie 7).
local function Blizzard(name, own)
    local text = ezCore.Plain(rawget(_G, name))
    if type(text) == "string" and text ~= "" then return text end
    return own
end

local function Rank() return ezCore.PvPRank and ezCore.PvPRank.Info() or nil end
block.Rank = Rank

-- „Rang 3 – Sergeant“, „Rang 3“ bzw. bei Rang 0 Blizzards „Zivilist“. charKey: Titel eines Twinks aus ezCores
-- Charakterdaten (Geschlecht und Fraktion, Core.PvPRank.TitleOf; ohne beides kein Titel), sonst der des Spielers.
local function RankText(rank, withTitle, sex, alliance, charKey)
    local P = ezCore.PvPRank
    if not rank then return nil end
    if rank <= 0 then return (P and P.Title(0)) or Blizzard("PVP_RANK_0_NAME", L.PVPRANK_NONE) end
    local title
    if withTitle and P then
        if charKey then
            title = type(P.TitleOf) == "function" and P.TitleOf(charKey, rank) or nil
        else
            title = P.Title(rank, sex, alliance)
        end
    end
    if title then return Blizzard("PVP_RANK_NUMBER_AND_TITLE", L.PVPRANK_NUMBER_TITLE):format(rank, title) end
    return Blizzard("PVP_RANK_NUMBER", L.PVPRANK_NUMBER):format(rank)
end
block.RankText = RankText

local function Points(a, b)
    if not a then return "?" end
    if not b or b <= 0 then return ns.Number(a) end
    return ns.Number(a) .. " / " .. ns.Number(b)
end

function block:GetText()
    local info = Rank()
    if not info then return ns.Grey("–") end
    local text = RankText(info.rank, self.cfg.title)
    if self.cfg.progress and info.earned and (info.threshold or 0) > 0 then
        text = text .. " " .. ns.Grey(info.earned .. "/" .. info.threshold)
    end
    return text
end

-- Ehre (1792) aus ezCores Währungen: Menge, Obergrenze (nil, wenn unbekannt).
local function Honor()
    local C = ezCore.Currencies
    local info = C and C.Info and C.Info(ezCore.PvPRank and ezCore.PvPRank.HONOR or 1792)
    if type(info) ~= "table" then return nil end
    local max = ns.Num(info.maxQuantity)
    return ns.Num(info.quantity), max and max > 0 and max or nil
end

function block:OnTooltip(tooltip)
    local info = Rank()
    if not info then
        ns.TipLine(tooltip, Blizzard("PVP_RANK_DETAIL_UNAVAILABLE", L.PVPRANK_UNAVAILABLE), "highlight", true)
    else
        ns.TipLine(tooltip, RankText(info.rank, true), "highlight")
        ns.TipDoubleLine(tooltip, L.PVPRANK_POINTS, Points(info.earned, info.threshold), "normal", "highlight")
        if info.total then
            ns.TipDoubleLine(tooltip, L.PVPRANK_SEASON, ns.Number(info.total), "normal", "highlight")
        end
        if info.weekMax and info.weekCap and info.weekCap > 0 then
            ns.TipDoubleLine(tooltip, L.PVPRANK_WEEK_CAP:format(info.weekMax), ns.Number(info.weekCap), "normal", "highlight")
        end
        if (info.weekIncrease or 0) > 0 then
            ns.TipDoubleLine(tooltip, L.PVPRANK_WEEK_INCREASE, "+" .. ns.Number(info.weekIncrease), "normal", "highlight")
        end
        if info.seasonMax and info.seasonMax > 0 then
            local cap = info.seasonCap and info.seasonCap > 0
                and (" " .. ns.Grey("(" .. L.PVPRANK_POINTS_SHORT:format(ns.Number(info.seasonCap)) .. ")")) or ""
            ns.TipDoubleLine(tooltip, L.PVPRANK_SEASON_MAX, RankText(info.seasonMax, false) .. cap, "normal", "highlight")
        end
        local left = ezCore.PvPRank.SeasonEnds()
        if left then ns.TipDoubleLine(tooltip, L.PVPRANK_SEASON_ENDS, ns.Duration(left, true), "normal", "highlight") end
    end
    local honor, max = Honor()
    if honor then
        tooltip:AddLine(" ")
        ns.TipDoubleLine(tooltip, Blizzard("HONOR_POINTS", L.PVPRANK_HONOR), Points(honor, max), "normal", "highlight")
    end

    if ns.TipAlts() and ezCore.PvPRank then
        local first = true
        for _, e in ipairs(ns.Characters()) do
            local saved = not e.isMe and ezCore.PvPRank.Of(e.key)
            local rank = saved and ns.Num(saved.rank)
            if rank then
                if first then
                    tooltip:AddLine(" ")
                    ns.TipLine(tooltip, L.OTHER_CHARS, "normal")
                    first = false
                end
                -- Twinks: Rang mit Titel, Stand des letzten Lesens. Der Titel hängt an Fraktion und Geschlecht des
                -- Twinks; beides merkt ezCore beim Einloggen (c.faction, c.sex) – bis zum nächsten Einloggen eines
                -- Twinks steht dort nur der Rang (Core.PvPRank.TitleOf gibt dann nil)
                ns.TipDoubleLine(tooltip, ns.CharName(e.c, e.key), RankText(rank, true, nil, nil, e.key)
                    .. ns.AltStand(e.c, saved.t), "highlight", "highlight")
            end
        end
    end
end

-- Blizzards Charakterfenster auf dem Reiter PvP (ezCore öffnet nie im Kampf und nennt dann den Grund).
local function OpenRankFrame() return ezCore.TogglePanel("character", "PVPRankFrame") end

block.actions = { { text = L.PVPRANK_OPEN, fn = OpenRankFrame } }

function block:OnClick(button)
    if button ~= "LeftButton" then return end
    OpenRankFrame()
end

function block:OnMenu(root)
    local cfg = self.cfg
    local bar = root:CreateButton(L.MENU_BAR_SHOWS)
    ns.MenuCheck(bar, L.PVPRANK_SHOW_TITLE, cfg, "title", self)
    ns.MenuCheck(bar, L.PVPRANK_POINTS, cfg, "progress", self)
    ns.MenuTipAlts(root, self)
end

-- Neuer Stand bei ezCore (auch nach dem Einloggen): neu zeichnen.
ezCore.Listen("PVPRANK_CHANGED", function() ns.QueueUpdate(block) end, "ezPanel")

-- Prüfschritt im Spiel (/ez debug pruefe pvprang, nur mit „/ez debug entwickler an“; Ausgabe deutsch wie alle
-- Diagnosen): was der Client zum PvP-Rang nennt, ob Blizzards Reiter da ist und ob die Ruhm-Fraktion 2800 auch in der
-- Ruf-Liste steht (dann zeigte der Ruf-Baustein sie mit gewöhnlichen Rufstufen – Vermerk im Bericht zu P3-ezPanel-08).
if ezCore.Debug and ezCore.Debug.AddCheck then
    ezCore.Debug.AddCheck("pvprang", {
        owner = "ezPanel", combat = true,
        title = "PvP-Rang: Werte des Clients (Fraktion 2800), Reiter PvP, Ruf-Liste",
        run = function(out)
            local P = ezCore.PvPRank
            local info = P and P.Info()
            if not info then return out("C_MajorFactions(2800)", "keine Antwort") end
            for _, key in ipairs({ "rank", "earned", "threshold", "weekMax", "lastWeekMax", "seasonMax", "total",
                "weekCap", "seasonCap", "weekIncrease" }) do
                out(key, info[key] == nil and "unbekannt" or info[key])
            end
            out("Titel", tostring(P.Title(info.rank)))
            out("Saisonende in Sekunden", P.SeasonEnds() or "unbekannt")
            local honor, max = Honor()
            out("Ehre (1792)", honor and Points(honor, max) or "unbekannt")
            out("PVPRankFrame vorhanden", rawget(_G, "PVPRankFrame") ~= nil, true)
            local R = rawget(_G, "C_Reputation")
            local major = R and R.IsMajorFaction and ezCore.Plain((ezCore.Call(R.IsMajorFaction, P.FACTION)))
            out("C_Reputation.IsMajorFaction(2800)", major == nil and "unbekannt" or major)
            local row
            for _, f in ipairs(ezCore.Factions and ezCore.Factions.List() or {}) do
                if f.id == P.FACTION then row = f.index end
            end
            out("Fraktion 2800 in der Ruf-Liste", row and ("ja, Zeile " .. row) or "nein")
        end,
    })
end
