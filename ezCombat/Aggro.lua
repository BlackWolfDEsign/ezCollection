local _, ns = ...
local L = ns.L
local Core = ezCore

-- Aggro-Hinweis an Blizzards Gruppen- und Schlachtzugsrahmen (Wunsch des Nutzers, wörtlich: „Tanks, in Gruppe wenn er
-- Aggro verliert, bzw jmd Aggro hat und dadurch angegriffen wird“; Entscheidungen vom 05.12.2026: „Rahmen leuchtet + Ton
-- (Empfohlen)“, „Auch für Heiler“). Bist du in einer Gruppe Tank (Schalter aggroTank) oder Heiler (aggroHealer), leuchtet
-- der Rahmen jedes Mitglieds rot, das gerade angegriffen wird und nicht der Tank ist; bekommt jemand neu Aggro, kommt ein
-- kurzer Ton (aggroSound, gedrosselt). Alle drei ab Werk an.
--   • Erweitert statt nachgebaut (Leitlinie 1): Blizzards Raidrahmen zeigen Aggro schon selbst – eine rote Markierung
--     über UnitThreatSituation (Forever-Quelle Blizzard_UnitFrame/Shared/CompactUnitFrame.lua, ShouldShowAggroHighlight),
--     für jeden, auch den Tank. ezCombat liest dieselbe Abfrage (MeterTop.lua, Top.UnitThreatStatus – eine Stelle für
--     Bedrohung, wie die Rangliste der Aggro-Marken) und zeichnet nur für die, die nicht Tank sind, Blizzards eigenen
--     Bedrohungs-Umriss des Rahmens nach – rot (Art „interrupt“, „sofort“), doppelt und pulsierend (Aggro.Outline).
--   • Bündig (Spieltest vom 06.12.2026, Bildschirmfoto: der Leuchtrand saß versetzt neben bzw. über Blizzards Rahmen samt
--     Porträt). Ursache (aus dem Code; das Bildschirmfoto zeigt das Ergebnis): Bis dahin lag Blizzards Leuchtrand eines
--     Aktionsknopfs (ezCores Core.NewGlow, Faktor 1,12) mittig auf dem ganzen Rechteck des Rahmens. Bei den klassischen
--     Gruppenrahmen und dem Spielerfenster ist das Rechteck größer als das sichtbare Rahmenbild (Gruppe 120 × 53, Bild
--     endet 14 px über der Unterkante; Spieler 232 × 100, 25 px; ezCores GroupFrames.SLOTS, art) und schließt das
--     Porträt links ein – der Rand rutschte nach unten und über das Porträt. Und der Leuchtrand ist für quadratische
--     Knöpfe gebaut: Sein sichtbarer Ring liegt im Bild nach innen versetzt (Blizzards Faktor 1,4), bei 1,12 also im
--     Rahmen statt darum. Jetzt sitzt der Umriss auf Blizzards eigenem Bedrohungs-Umriss (Atlas und Lage gelesen):
--       Spielerfenster  PlayerFrame.PlayerFrameContainer.FrameFlash (wie das Leuchten „fast tot“, Danger.Flash)
--       Gruppenrahmen   PartyMemberFrame.Flash (Mainline/PartyFrameTemplates.xml: UI-HUD-UnitFrame-Party-PortraitOn-
--                       InCombat, TOPLEFT 1/−2, Atlasgröße – mit Porträt)
--       Raidstil        CompactUnitFrame.aggroHighlight (Shared/CompactUnitFrame.xml: RaidFrame-AgroFrame, ganzer Rahmen)
--     Damit wandert er mit Blizzards Rahmen (auch im Bearbeitungsmodus) und mit Blizzards Wechsel des Bilds (Fahrzeug,
--     Klassenleiste: der Atlas wird bei jedem Zeigen neu gelesen). Kennt ein Rahmen keinen solchen Umriss (fremde
--     Vorlage), bleibt der Leuchtrand von ezCore wie bisher.
--   • „Hat Aggro“ heißt Stand 2 oder 3 (wird angegriffen). Stand 1 (mehr Bedrohung als der Tank, noch nicht angegriffen)
--     leuchtet nicht – das zeigt Blizzards Markierung gelb.
--   • Rolle: deine aus ezCore (Core.PlayerRole: Gruppenrolle, sonst Talentbaum), die der anderen aus Blizzards
--     Gruppenrolle (Core.UnitRole). Als Heiler ohne erkennbaren Tank in der Gruppe ruht der Hinweis – sonst leuchtete der
--     Tank ohne Rolle ständig. Als Tank leuchtet jeder andere mit Aggro (du hast sie verloren).
--   • Geheime Werte (Leitlinie 6): ist ein Stand gesperrt, leuchtet dort nichts (kein Raten); Blizzards eigene Markierung
--     bleibt, /ezk status sagt es.
--   • Taint-sicher (Leitlinie 5): eigene, mausdurchlässige Kind-Rahmen über ezCores Core.GroupFrames.Attach (angelegt nur
--     außerhalb des Kampfes; neue Mitglieder im Kampf bekommen ihren Rahmen danach). In Blizzards Rahmen wird nichts
--     geschrieben; im Kampf wird nur der eigene Leuchtrand gezeigt oder versteckt.
--   • Rücksicht (Leitlinie 9): Ersetzt ein Addon die Gruppenrahmen (HealBot, VuhDo, Grid …), sind Blizzards Rahmen weg und
--     mit ihnen das Leuchten – der Tooltip sagt es (ezCore-Schlüssel healFrames).
local Aggro = {}
ns.Aggro = Aggro

Aggro.WATCH = "ezCombat.aggro"     -- eigener Schlüssel bei Core.GroupFrames (ezCombats Zahlen heißen „ezCombat“)
Aggro.PART = "aggro"
Aggro.KIND = "interrupt"           -- Farbe aus ezCore.GLOW_KINDS (Rot, „sofort“)
Aggro.LEVEL = 25                   -- Ebenen über Blizzards Rahmen
Aggro.FACTOR = 1.12                -- Größe des Leuchtrands zum Rahmen, nur noch ohne Blizzards Umriss (Rückfall)
Aggro.OUTSET = 2                   -- px: so weit ragt der zweite Umriss über Blizzards Umriss (wie Danger.OUTSET)
Aggro.PULSE_SECONDS = 0.5
Aggro.PULSE_FROM = 0.35
Aggro.TANKING = 2                  -- ab diesem Stand von UnitThreatSituation: wird angegriffen
Aggro.SOUND = "RAID_WARNING"       -- Blizzards Warnton (SOUNDKIT), wie ezCombats Waffen-Timer
Aggro.SOUND_GAP = 2                -- Sekunden: höchstens ein Ton so oft
Aggro.KEYS = { "aggroTank", "aggroHealer", "aggroSound" }

local GF = Core.GroupFrames
local lit = {}                     -- [Einheit] = true: leuchtet gerade (für den Ton beim Wechsel)
local lastSound = -math.huge
local lastWhy = "off"              -- Grund für /ezk status: "on" | "off" | "solo" | "role" | "notank" | "secret" | "missing"
local watching = false
local demoUntil = 0

-- In Gruppe oder Schlachtzug? Weiterleitung an Core.InGroup (P4-uebergreifend-01; vorher eine eigene Kopie samt
-- pcall-Helfer, die nur IsInGroup las).
local function InGroup()
    return Core.InGroup() == true
end

-- Einer der Schalter an, der einen Rahmen leuchten lassen kann?
function Aggro.AnyOn()
    return ns.Enabled("aggroTank") or ns.Enabled("aggroHealer")
end

-- Gilt der Hinweis gerade? → true | false, Grund
function Aggro.Active()
    if not Aggro.AnyOn() then return false, "off" end
    if not InGroup() then return false, "solo" end
    local role = Core.PlayerRole and Core.PlayerRole() or nil
    if role == "TANK" and ns.Enabled("aggroTank") then return true, "TANK" end
    if role == "HEALER" and ns.Enabled("aggroHealer") then return true, "HEALER" end
    return false, "role"
end

local function IsTank(unit)
    return Core.UnitRole and Core.UnitRole(unit) == "TANK" or false
end

local function Threat(unit)
    local Top = ns.MeterFrames and ns.MeterFrames.Top
    if not (Top and Top.UnitThreatStatus) then return nil, "missing" end
    return Top.UnitThreatStatus(unit)
end

-- Blizzards eigener Bedrohungs-Umriss eines Rahmens (Textur mit Atlas) oder nil – nur gelesen (Kopf der Datei)
function Aggro.Outline(frame)
    if type(frame) ~= "table" then return nil end
    local kind = GF and GF.SlotKind and GF.SlotKind(frame)
    local region
    if kind == "player" and ns.Danger and ns.Danger.Flash and frame == rawget(_G, "PlayerFrame") then
        region = ns.Danger.Flash()
    elseif kind == "party" then
        region = Core.Peek(frame, "Flash")
    else
        region = Core.Peek(frame, "aggroHighlight")
    end
    if type(region) ~= "table" or type(region.GetAtlas) ~= "function" then return nil end
    return region
end

-- Eigener Halter am Rahmen (deckt ihn, Maus aus; im Kampf erst danach) und sein Leuchtrand (Rückfall) → Leuchtrand oder nil
local function GlowOf(frame)
    local holder = GF and GF.Part(Aggro.WATCH, frame, Aggro.PART)
    if not holder then return nil end
    return Core.NewGlow(holder, { pulse = true, start = false, factor = Aggro.FACTOR })
end

-- Umriss auf Blizzards Bedrohungs-Umriss: ein eigener Rahmen im Halter mit zwei Texturen (der zweite um Aggro.OUTSET
-- weiter, additiv), angelegt und verankert nur außerhalb des Kampfes. → Umriss, Blizzards Textur; nil ohne Halter oder
-- ohne Blizzards Umriss (dann der Rückfall GlowOf)
local rings = setmetatable({}, { __mode = "k" })     -- [Halter] = Umriss
local function RingOf(frame)
    local holder = GF and GF.Part(Aggro.WATCH, frame, Aggro.PART)
    if not holder then return nil end
    local outline = Aggro.Outline(frame)
    local ring = rings[holder]
    if ring then return ring, outline end
    if not outline or ns.InCombat() then return nil end
    ring = CreateFrame("Frame", nil, holder)
    ring:SetAllPoints(holder)
    ring:EnableMouse(false)
    ring.textures = {}
    for index = 1, 2 do
        local texture = ring:CreateTexture(nil, "OVERLAY", nil, index)
        if index == 2 and texture.SetBlendMode then texture:SetBlendMode("ADD") end
        local out = (index - 1) * Aggro.OUTSET
        texture:SetPoint("TOPLEFT", outline, "TOPLEFT", -out, out)
        texture:SetPoint("BOTTOMRIGHT", outline, "BOTTOMRIGHT", out, -out)
        ring.textures[index] = texture
    end
    local anim = ring:CreateAnimationGroup()
    anim:SetLooping("BOUNCE")
    local fade = anim:CreateAnimation("Alpha")
    fade:SetFromAlpha(1)
    fade:SetToAlpha(Aggro.PULSE_FROM)
    fade:SetDuration(Aggro.PULSE_SECONDS)
    ring.anim = anim
    ring:SetScript("OnShow", function() anim:Play() end)
    ring:SetScript("OnHide", function() anim:Stop() end)
    ring:Hide()
    rings[holder] = ring
    return ring, outline
end

function Aggro.Prepare(frame)
    if type(frame) ~= "table" or not (GF and Aggro.AnyOn()) then return nil end
    local holder = GF.Attach(Aggro.WATCH, frame, Aggro.PART, { level = Aggro.LEVEL })
    if holder and not RingOf(frame) then GlowOf(frame) end
    return holder
end

-- Leuchtet der Rahmen gerade (Umriss oder Rückfall)?
function Aggro.IsLit(frame)
    local holder = GF and GF.Part(Aggro.WATCH, frame, Aggro.PART)
    local ring = holder and rings[holder]
    if ring then return ring:IsShown() == true end
    local glow = holder and Core.Glow.Get(holder)
    return glow ~= nil and glow:IsShown() and glow:Kind() == Aggro.KIND
end

local function Light(frame, on)
    local ring, outline = RingOf(frame)
    if ring then
        -- ein früher gezeigter Rückfall (Leuchtrand von ezCore) bleibt nicht stehen
        local old = Core.Glow.Get(GF.Part(Aggro.WATCH, frame, Aggro.PART))
        if old then old:Hide() end
        if on then
            -- Blizzards Bild kann wechseln (Fahrzeug, Klassenleiste): den Atlas bei jedem Zeigen neu lesen
            local atlas = outline and Core.PlainCall(outline.GetAtlas, outline)
            local r, g, b = Core.GlowColor(Aggro.KIND)
            for _, texture in ipairs(ring.textures) do
                if type(atlas) == "string" and atlas ~= "" then texture:SetAtlas(atlas) end
                texture:SetVertexColor(r, g, b)
            end
            ring:Show()
        else
            ring:Hide()
        end
        return on
    end
    local glow = GlowOf(frame)
    if not glow then return false end
    if on then glow:Show(Aggro.KIND) else glow:Hide() end
    return on
end

-- Alle Rahmen neu bewerten (nach Blizzards Bedrohungs-Ereignissen, gedrosselt). → Anzahl leuchtender Rahmen
function Aggro.Update()
    if GetTime() < demoUntil or not GF then return 0 end
    local active, why = Aggro.Active()
    local list = GF.List()
    local want, anyTank, secret = {}, false, false
    if active then
        for _, item in ipairs(list) do
            if IsTank(item.unit) then anyTank = true end
        end
        if why == "HEALER" and not anyTank then active, why = false, "notank" end
    end
    if active then
        for _, item in ipairs(list) do
            if not IsTank(item.unit) then
                local status, reason = Threat(item.unit)
                if reason == "secret" then secret = true end
                if status and status >= Aggro.TANKING then want[item.unit] = true end
            end
        end
    end
    lastWhy = active and (secret and "secret" or "on") or why
    local count, fresh = 0, false
    for _, item in ipairs(list) do
        if Light(item.frame, want[item.unit] == true) then count = count + 1 end
    end
    for unit in pairs(want) do
        if not lit[unit] then fresh = true end
    end
    lit = want
    if fresh and ns.Enabled("aggroSound") and ns.InCombat() and GetTime() - lastSound >= Aggro.SOUND_GAP then
        lastSound = GetTime()
        Core.PlaySound(Aggro.SOUND, "Master")
    end
    return count
end

local UpdateSoon = ns.Throttle(function() ns.Try("Aggro", Aggro.Update) end, 0.1)
Aggro.UpdateSoon = UpdateSoon

function Aggro.Clear()
    lit = {}
    for _, item in ipairs(GF and GF.List() or {}) do Light(item.frame, false) end
end

local function Watch()
    if watching or not (GF and GF.Watch) then return end
    watching = GF.Watch(Aggro.WATCH, {
        onAdd = function(frame) ns.Try("Aggro", Aggro.Prepare, frame) end,
        onUnit = function(frame) ns.Try("Aggro", Aggro.Prepare, frame) end,
        onRemove = function(frame) ns.Try("Aggro", Light, frame, false) end,
    }) == true
end

-- Einstellungen anwenden
function Aggro.Apply()
    if Aggro.AnyOn() then
        if not watching then
            Watch()     -- onAdd läuft sofort für jeden schon bekannten Rahmen
        else
            for _, item in ipairs(GF.List()) do Aggro.Prepare(item.frame) end
        end
    end
    if Aggro.AnyOn() then
        Aggro.Update()
    else
        Aggro.Clear()
        lastWhy = "off"
    end
end

-- Vorschau („Zeigen“): die ersten zwei Rahmen der Gruppe leuchten (mit Ton, wenn an). → true, wenn etwas leuchtet
function Aggro.Demo(seconds)
    if not Aggro.AnyOn() or not GF then return false end
    seconds = Core.Num(seconds) or 4
    local shown = 0
    for _, item in ipairs(GF.List()) do
        if shown < 2 then
            Aggro.Prepare(item.frame)
            if Light(item.frame, true) then shown = shown + 1 end
        end
    end
    if shown == 0 then
        ns.Print(L.AGGRO_PREVIEW_SOLO)
        return false
    end
    local untilTime = GetTime() + seconds
    demoUntil = untilTime
    if ns.Enabled("aggroSound") then Core.PlaySound(Aggro.SOUND, "Master") end
    C_Timer.After(seconds, function()
        if demoUntil ~= untilTime then return end
        demoUntil = 0
        lit = {}
        Aggro.Clear()
        Aggro.Update()
    end)
    return true
end

-- Tooltip der Schalter: Rücksicht auf Rahmen-Ersatz
function Aggro.Tip(key)
    local tip = L["OPT_" .. key .. "_TIP"]
    local other = ns.OtherInfo and ns.OtherInfo("healFrames")   -- nur Auskunft (P3-ezCore-43)
    return other and (tip .. "\n\n" .. L.AGGRO_OTHER:format(other)) or tip
end

function Aggro.Why() return lastWhy end
function Aggro.Lit()
    local units = {}
    for unit in pairs(lit) do units[#units + 1] = unit end
    table.sort(units)
    return units
end

-- /ezk status: nur, wenn ein Schalter an ist
function Aggro.StatusLine()
    if not Aggro.AnyOn() then return nil end
    return L.STATUS_AGGRO:format(L["STATUS_AGGRO_" .. string.upper(lastWhy)] or lastWhy)
end

-- Spielprüfung „/ez debug pruefe aggro“ (05.12.2026; nur mit dem Entwicklerschalter, Ausgabe deutsch – Leitlinie 7):
-- Rolle, Gruppe, Grund, und je Rahmen Einheit, Gruppenrolle, Aggro-Stand (gesperrt heißt „gesperrt“) und Leuchten
function Aggro.CheckState(out)
    out("Schalter Tank / Heiler / Ton", (ns.Enabled("aggroTank") and "an" or "aus") .. " / "
        .. (ns.Enabled("aggroHealer") and "an" or "aus") .. " / " .. (ns.Enabled("aggroSound") and "an" or "aus"))
    out("Deine Rolle", (Core.PlayerRole and Core.PlayerRole()) or "unbekannt")
    out("In einer Gruppe", InGroup() and "ja" or "nein")
    local active, why = Aggro.Active()
    out("Hinweis aktiv", active and "ja" or ("nein (" .. tostring(why) .. ")"))
    out("Letzter Grund", lastWhy)
    for _, item in ipairs(GF and GF.List() or {}) do
        local status, reason = Threat(item.unit)
        local outline = Aggro.Outline(item.frame)
        local atlas = outline and Core.PlainCall(outline.GetAtlas, outline)
        out(item.unit .. " (" .. tostring(item.kind) .. ")", ("Rolle %s, Aggro %s, Leuchten %s, Halter %s, Umriss %s"):format(
            tostring(Core.UnitRole and Core.UnitRole(item.unit) or "?"), status ~= nil and tostring(status) or tostring(reason),
            Aggro.IsLit(item.frame) and "ja" or "nein", GF.Part(Aggro.WATCH, item.frame, Aggro.PART) and "ja" or "nein",
            outline and ("Blizzards " .. tostring(atlas or "Textur")) or "keiner (Leuchtrand von ezCore)"))
    end
end

---------------------------------------------------------------------------

ns.OnReady(function() ns.Try("Aggro", Aggro.Apply) end)
-- Bedrohung nur für die Einheiten der Gruppe (ns.OnUnit: der Client filtert, Namensplaketten wecken nichts; eine gesperrte
-- Einheit wird nie verglichen – es wird ohnehin alles neu gelesen)
Aggro.UNITS = { "player", "party1", "party2", "party3", "party4" }
for i = 1, 40 do Aggro.UNITS[#Aggro.UNITS + 1] = "raid" .. i end
for _, event in ipairs({ "UNIT_THREAT_SITUATION_UPDATE", "UNIT_THREAT_LIST_UPDATE" }) do
    ns.OnUnit(event, Aggro.UNITS, function() UpdateSoon() end)
end
for _, event in ipairs({ "GROUP_ROSTER_UPDATE", "PLAYER_ROLES_ASSIGNED", "PLAYER_REGEN_DISABLED" }) do
    ns.On(event, function() UpdateSoon() end)
end
-- Kampfende: nichts leuchtet nach; neue Rahmen aus dem Kampf bekommen ihren Halter (ezCore holt ihn nach)
ns.On("PLAYER_REGEN_ENABLED", function()
    lit = {}
    ns.Try("Aggro", Aggro.Clear)
    UpdateSoon()
end)
ns.OnSettingChanged(function(key)
    for _, name in ipairs(Aggro.KEYS) do
        if key == name then ns.Try("Aggro", Aggro.Apply) return end
    end
end)
ns.AddStatusLine(function() return Aggro.StatusLine() end)
ns.AddPreview("aggro", 49, function() return Aggro.Demo(4) end)

if Core.Debug and Core.Debug.AddCheck then
    Core.Debug.AddCheck("aggro", {
        owner = "ezCombat", combat = true,
        title = "Aggro-Hinweis: Rolle, Gruppe, je Rahmen Aggro-Stand und Leuchten",
        run = function(out) Aggro.CheckState(out) end,
    })
end
