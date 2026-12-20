local ADDON, ns = ...
local Core = ezCore

--[[
    Stufe vor den Quests in den NPC-Dialogen: „[12] Titel“. Questlog und Verfolgung zeigen sie auf Forever
    schon selbst (Blizzards Camelot-Override GetQuestTitlePrefix), in der Gossip- und Begrüßungsliste und im
    Questfenster selbst (Details, Fortschritt, Belohnung; unten, seit dem 05.12.2026) fehlt sie.
    Taint-sicher: hooksecurefunc nach Blizzards Setup, dann Blizzards eigene Funktion mit dem neuen Titel –
    so bleiben graue und ignorierte Quests so formatiert wie bei Blizzard. Nichts wird in Blizzards Tabellen
    geschrieben. Dazu die Tönung neuer Forever-Quests (Tint.Row).
]]

local Levels = {}
ns.Levels = Levels

local Plain = Core.Plain   -- geheime Werte → nil (eine Fassung in ezCore, V-133)

-- Gossip-Knopf (GossipAvailableQuestButtonMixin/GossipActiveQuestButtonMixin): questInfo aus C_GossipInfo.
function Levels.DecorateGossip(button, questInfo)
    if type(questInfo) ~= "table" then return end
    local questID = Core.Num(questInfo.questID)
    local title = Plain(questInfo.title)
    if ns.Enabled("levelInDialogs") and type(title) == "string" and type(button.UpdateTitleForQuest) == "function" then
        local prefix = ns.LevelPrefix(questInfo.questLevel, questID)
        if prefix then
            button:UpdateTitleForQuest(questID, prefix .. title, questInfo.isIgnored, questInfo.isTrivial)
        end
    end
    ns.Tint.Row(button, questID)
end

-- Hook auf die Mixins, bevor Blizzard die Knöpfe beim ersten Gespräch anlegt (Mixin kopiert die Funktion).
function Levels.HookGossip()
    local hooked = 0
    for _, name in ipairs({ "GossipAvailableQuestButtonMixin", "GossipActiveQuestButtonMixin" }) do
        local mixin = rawget(_G, name)
        if type(mixin) == "table" and type(mixin.Setup) == "function" then
            hooksecurefunc(mixin, "Setup", function(button, questInfo)
                ns.Try("Gossip", Levels.DecorateGossip, button, questInfo)
            end)
            hooked = hooked + 1
        end
    end
    return hooked
end

local Call = Core.Call   -- geschützt, verträgt fehlende Funktionen

-- Begrüßungsliste (QUEST_GREETING): Blizzard füllt die Knöpfe aus einem Pool; ezQuest setzt den Titel
-- jedes Mal aus Blizzards Daten neu – zweimal aufgerufen ergibt dasselbe.
function Levels.DecorateGreeting()
    local panel = rawget(_G, "QuestFrameGreetingPanel")
    local pool = panel and panel.titleButtonPool
    if not (pool and pool.EnumerateActive) then return end
    for button in pool:EnumerateActive() do
        local index = button:GetID()
        local title, level, questID
        if button.isActive == 1 then
            title = Call(rawget(_G, "GetActiveTitle"), index)
            level = Call(rawget(_G, "GetActiveLevel"), index)
            questID = Call(rawget(_G, "GetActiveQuestID"), index)
        else
            title = Call(rawget(_G, "GetAvailableTitle"), index)
            level = Call(rawget(_G, "GetAvailableLevel"), index)
            questID = select(5, Call(rawget(_G, "GetAvailableQuestInfo"), index))
        end
        title = Plain(title)
        if ns.Enabled("levelInDialogs") and type(title) == "string" then
            local prefix = ns.LevelPrefix(level, questID)
            if prefix then
                button:SetText(prefix .. title)
                local iconHeight = button.Icon and button.Icon:GetHeight() or 0
                button:SetHeight(math.max(button:GetTextHeight() + 2, iconHeight))
            end
        end
        ns.Tint.Row(button, questID)
    end
end

function Levels.HookGreeting()
    local function Run() ns.Try("Greeting", Levels.DecorateGreeting) end
    -- Die XML-Vorlage ruft die Funktion beim Zeigen direkt, QUEST_LOG_UPDATE über den globalen Namen.
    local panel = rawget(_G, "QuestFrameGreetingPanel")
    if type(panel) == "table" and panel.HookScript then panel:HookScript("OnShow", Run) end
    if type(rawget(_G, "QuestFrameGreetingPanel_OnShow")) == "function" then
        hooksecurefunc("QuestFrameGreetingPanel_OnShow", Run)
    end
end

--[[
    Questfenster selbst (Prüfung vom 05.12.2026, P3-ezQuest-07): Hat ein NPC nur eine Quest, startet ein Gegenstand sie
    oder teilt ein Mitspieler sie, zeigt Blizzard gleich die Seite der Quest – ohne Liste, also ohne „[12]“. Blizzards
    Forever-Quelle (Blizzard_UIPanels_Game/Mainline/QuestFrame.lua): QUEST_DETAIL, QUEST_PROGRESS und QUEST_COMPLETE
    blenden die Seite jedes Mal aus und wieder ein; ihr OnShow setzt den Titel neu (Details und Belohnung über
    QuestInfo_Display in QuestInfoTitleHeader, Fortschritt in QuestProgressTitleText). Ein HookScript("OnShow") läuft
    danach und setzt die Stufe davor – so steht das Präfix nie doppelt. Ein hooksecurefunc auf QuestInfo_ShowTitle
    griffe nicht: Blizzards Vorlage QUEST_TEMPLATE_DETAIL hält die ursprüngliche Funktion (Gegenprüfung vom 05.12.2026).
    Die Stufe kommt laut Client (C_QuestLog.GetQuestDifficultyLevel); ohne Antwort bleibt der Titel, wie er ist.
    Taint-sicher wie die Begrüßung: nur der Text an Blizzards Schrift, nichts in Blizzards Tabellen.
]]
Levels.FRAME_TITLES = {
    { panel = "QuestFrameDetailPanel", title = "QuestInfoTitleHeader" },
    { panel = "QuestFrameProgressPanel", title = "QuestProgressTitleText" },
    { panel = "QuestFrameRewardPanel", title = "QuestInfoTitleHeader" },
}

-- Stufe einer Quest laut Client → Zahl oder nil (gesperrt oder unbekannt)
function Levels.QuestFrameLevel(questID)
    questID = Core.Num(questID)
    if not questID or questID <= 0 then return nil end
    local log = rawget(_G, "C_QuestLog")
    return Core.Num(Call(type(log) == "table" and log.GetQuestDifficultyLevel or nil, questID))
end

-- „[12] “ vor den Titel des offenen Questfensters (fontString: Blizzards Titelschrift) → true, wenn gesetzt
function Levels.DecorateFrame(fontString)
    if not ns.Enabled("levelInDialogs") then return false end
    if type(fontString) ~= "table" or type(fontString.GetText) ~= "function" then return false end
    local questID = Core.Num(Call(rawget(_G, "GetQuestID")))
    local prefix = ns.LevelPrefix(Levels.QuestFrameLevel(questID), questID)
    local text = Plain(fontString:GetText())
    if not prefix or type(text) ~= "string" or text == "" then return false end
    if text:sub(1, #prefix) == prefix then return false end
    fontString:SetText(prefix .. text)
    return true
end

function Levels.HookQuestFrame()
    local hooked = 0
    for _, entry in ipairs(Levels.FRAME_TITLES) do
        local panel = rawget(_G, entry.panel)
        if type(panel) == "table" and panel.HookScript then
            panel:HookScript("OnShow", function()
                ns.Try("QuestFrameLevel", Levels.DecorateFrame, rawget(_G, entry.title))
            end)
            hooked = hooked + 1
        end
    end
    return hooked
end

-- Prüfschritt im Spiel (/ez debug pruefe questfenster): kommt die Stufe auch für eine Quest, die noch nicht im Log
-- steht (Angebot eines NPC, geteilte Quest, Gegenstand)? Ausgabe deutsch wie alle Diagnosen.
function Levels.CheckQuestFrame(out)
    local frame = rawget(_G, "QuestFrame")
    out("Questfenster offen", type(frame) == "table" and frame.IsShown and frame:IsShown() == true or false, true)
    out("Schalter „Stufe in den NPC-Dialogen“", ns.Enabled("levelInDialogs") == true, true)
    local questID = Core.Num(Call(rawget(_G, "GetQuestID")))
    out("Quest-ID (GetQuestID)", questID or "keine")
    out("Stufe laut Client (C_QuestLog.GetQuestDifficultyLevel)", Levels.QuestFrameLevel(questID) or "keine")
    for _, entry in ipairs(Levels.FRAME_TITLES) do
        local panel, title = rawget(_G, entry.panel), rawget(_G, entry.title)
        if type(panel) == "table" and panel.IsShown and panel:IsShown() and type(title) == "table" and title.GetText then
            out("Titel (" .. entry.panel .. ")", title:GetText() or "leer")
        end
    end
end

if Core.Debug and Core.Debug.AddCheck then
    Core.Debug.AddCheck("questfenster", {
        owner = "ezQuest", combat = true,
        title = "Stufe im Questfenster: Quest-ID, Stufe laut Client und Titel der offenen Seite",
        run = function(out) Levels.CheckQuestFrame(out) end,
    })
end

-- Gleich beim Laden: Blizzards Gossip-Knöpfe entstehen erst beim ersten Gespräch.
ns.Try("Levels", function()
    if Levels.HookGossip() == 0 then ns.OnReady(Levels.HookGossip) end
end)
ns.OnReady(function() ns.Try("Levels", Levels.HookGreeting) end)
ns.OnReady(function() ns.Try("Levels", Levels.HookQuestFrame) end)
