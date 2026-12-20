local _, ns = ...
local Core = ezCore
local L = ns.L

-- Deine DoTs an den Namensplaketten anderer Gegner (Vorschlag V-1, Freigabe des Nutzers vom 20.12.2026: „Alle fünf“;
-- Schalter rotationPlateDots, ab Werk an, nur mit „Nächste Aktion vorschlagen“). Heute weiß die Rotation nach dem
-- Wechsel zu einem anderen Gegner nur über das jetzige Ziel Bescheid; das Wissen über die übrigen Gegner liegt aber
-- unter ihrem Schlüssel (RotationState, Abschnitte „Plaketten“ und „Mehrere Gegner“). An jeder sichtbaren Plakette eines
-- Gegners, dem ezCombat einen Schlüssel sicher zuordnen konnte, stehen kleine Symbole deiner laufenden DoTs mit
-- Restzeit; „gezählt“ steht daneben, sobald eine Restzeit aus deinem Wurf gezählt ist (im Kampf gibt das Spiel die
-- Auren nicht heraus). Das jetzige Ziel bekommt nichts – die Mitte nennt seine DoTs in der Rotation.
--
-- Rücksicht (Leitlinie 1 und 9, Nachbesserung vom 20.12.2026): Blizzards Plakette zeigt eigene Debuffs mit echten
-- Werten auf jeder feindlichen Plakette, nicht nur am Ziel – aber nicht alle (Blizzard_NamePlateAuras.lua, Forever
-- 1.60.1.71427): Die Liste ist nur da, wenn das Kästchen „Debuffs“ der Auren gegnerischer NPCs an ist (CVar
-- nameplateEnemyNpcAuraDisplay, Bit Enum.NamePlateEnemyNpcAuraDisplay.Debuffs = 2, Zeilen 404-410; feindliche Spieler:
-- nameplateEnemyPlayerAuraDisplay), und nie an vereinfachten Plaketten oder solchen nur mit Namen (ShouldBeShown, Zeilen
-- 384-402). In die Liste kommt ein eigener schädlicher Debuff nur mit dem Merkmal nameplateShowPersonal des Spiels oder
-- mit der CVar nameplateShowAllPersonalAuras (AddAura, Zeile 176; Blizzard_NamePlateConstants.lua:22, ohne Kästchen in
-- Blizzards Optionen); Kontrollzauber (C_Spell.IsSpellCrowdControl) und Auren mit nameplateShowAll gehen vorher in die
-- Liste „Kontrolle“, nie in die Debuff-Liste (AddAura, Zeilen 142-172). Hält sich ezCombat ganz zurück, wo Blizzard
-- sicher alle deine DoTs zeigt: nameplateShowAllPersonalAuras an UND an genau dieser Plakette Blizzards Debuff-Liste
-- sichtbar (DebuffListFrame:IsVisible, nur gelesen; ohne diesen Rahmen das Bit „Debuffs“). Dann zeichnet ezCombat dort
-- nichts daneben (das Original zuerst, nicht doppelt).
-- Einzelne DoTs weglassen (Entscheidung des Nutzers vom 20.12.2026: „Ja, weglassen (Empfohlen)“): Ist an einer Plakette
-- Blizzards Debuff-Liste zu sehen, fehlt dort jeder DoT, für den Blizzards Merkmal sicher „zeigt ihn“ sagt
-- (PlateDots.Personal). Das Merkmal steht in Blizzards AuraData; im Kampf gibt das Spiel die Auren nicht heraus. ezCombat
-- lernt es deshalb, wenn es deine Auren am Ziel offen liest (Rotation.UnitAuras → PlateDots.Learn): „zeigt ihn“ nur bei
-- nameplateShowPersonal = true, nameplateShowAll = false und C_Spell.IsSpellCrowdControl = false, alles offen gelesen.
-- Gesperrt, nicht lesbar oder widersprüchlich (zwei Lesungen unter einem Namen verschieden) ist unbekannt: dann zeichnet
-- ezCombat weiter (lieber doppelt als keinmal). Die Client-Tabellen des Builds führen das Merkmal nicht als Spalte
-- (wago-roh 1.60.1.71427: keine Spalte „nameplate“; welche Bits von SpellMisc.Attributes dahinterstehen, steht in
-- Blizzards Quelle nicht) – also die Laufzeit-Lesung als Quelle (Leitlinie 11). Gemerkt je Aura-Name: in der Sitzung und
-- für alle Charaktere in ezCombatDB.platePersonal = { stand = Client-Stand laut GetBuildInfo, spells = { [Name] = true |
-- false | "mixed" } }; ein anderer Client-Stand verwirft das Gemerkte (ein Build kann das Merkmal ändern), jede neue
-- offene Lesung gilt sofort. Blizzards Liste fasst höchstens 12 Debuffs (Blizzard_NamePlates.xml,
-- maxAuraItemsDisplayed) – bei 12 und mehr wegzulassenden DoTs lässt ezCombat nichts weg (PlateDots.LIST_MAX).
-- Ein Namensplaketten-Addon (ezCore-Schlüssel
-- plateAuras: Kui Nameplates, Plater) hält ezCombat an allen Plaketten zurück. Der Tooltip des Schalters nennt den
-- Grund, bei jedem Anzeigen neu (PlateDots.Tip). Lässt sich etwas nicht lesen, gilt es als aus (ezCombat zeichnet).
--
-- Leitlinie 1: am Blizzard-Fenster – ein eigener, unsichtbar für die Maus liegender Rahmen als Kind von Blizzards
-- Plakette (C_NamePlate.GetNamePlateForUnit ohne includeForbidden: nie eine verbotene Plakette), kein Rahmen unter
-- UIParent. Leitlinie 5: nichts an Blizzards Plakette wird geschrieben oder gehookt, nichts Geschütztes; der eigene
-- Rahmen zeigt und verbirgt nur sich selbst (geht auch im Kampf). Leitlinie 6: nur offene bzw. selbst gezählte Werte.
-- Leistung: ein Takt von TICK Sekunden, nur während des Kampfes mit eingeschaltetem Schalter (Core.Ticker), dazu ein
-- gedrosselter Neuaufbau beim Erscheinen und Verschwinden einer Plakette (ns.Throttle); kein OnUpdate je Plakette.
-- Der Kampf hängt an einem eigenen Merker: während PLAYER_REGEN_DISABLED meldet InCombatLockdown noch false (wie
-- Rescue.lua, Potions.lua); nach /reload im Kampf setzt OnReady den Merker aus dem Spiel und startet den Takt.
local PlateDots = {}
ns.PlateDots = PlateDots

local TICK = 0.5
local ICON, GAP, MAX_ICONS = 16, 2, 4
local holders = setmetatable({}, { __mode = "k" })   -- [Blizzards Plakette] = eigener Rahmen
local inCombat = Core.InCombat()   -- PLAYER_REGEN_DISABLED kommt vor der Kampfsperre: eigener Merker

PlateDots.AURA_CVAR = "nameplateEnemyNpcAuraDisplay"
PlateDots.AURA_DEBUFFS = 2          -- Enum.NamePlateEnemyNpcAuraDisplay.Debuffs (Forever 1.60.1.71427)
PlateDots.SHOW_ALL_CVAR = "nameplateShowAllPersonalAuras"   -- NamePlateConstants.SHOW_ALL_PERSONAL_AURAS_CVAR
PlateDots.OTHER = "plateAuras"      -- Schlüssel der Namensplaketten-Addons in ezCore (Core.WhoHandlesInfo)

-- Gilt die Anzeige gerade? Schalter an, Rotation an.
function PlateDots.Active()
    return ns.S ~= nil and ns.S.rotationPlateDots == true and ns.Enabled("rotation")
end

function PlateDots.InCombat() return inCombat end

-- Ist Blizzards Kästchen „Debuffs“ der Auren gegnerischer NPCs an? → true/false, nil wenn nicht lesbar
function PlateDots.BlizzardShowsDebuffs()
    local enum = rawget(_G, "Enum")
    local index = type(enum) == "table" and type(enum.NamePlateEnemyNpcAuraDisplay) == "table"
        and enum.NamePlateEnemyNpcAuraDisplay.Debuffs or PlateDots.AURA_DEBUFFS
    if ns.IsSecret(index) or type(index) ~= "number" then index = PlateDots.AURA_DEBUFFS end
    return Core.CVarBit(PlateDots.AURA_CVAR, index)
end

-- Nimmt Blizzard alle deine Debuffs in die Liste, nicht nur die mit Blizzards Merkmal? → true/false, nil wenn nicht lesbar
function PlateDots.BlizzardShowsAll()
    local value = Core.CVar(PlateDots.SHOW_ALL_CVAR)
    if ns.IsSecret(value) or value == nil then return nil end
    return value == "1" or value == 1 or value == true
end

-- Ist Blizzards Debuff-Liste an dieser Plakette zu sehen? Nur gelesen (DebuffListFrame:IsVisible; ohne den Rahmen: das
-- Bit „Debuffs“). → true/false
function PlateDots.ListAt(plate)
    local unitFrame = type(plate) == "table" and rawget(plate, "UnitFrame")
    local auras = type(unitFrame) == "table" and rawget(unitFrame, "AurasFrame")
    local list = type(auras) == "table" and rawget(auras, "DebuffListFrame")
    if type(list) == "table" and type(list.IsVisible) == "function" then
        local ok, visible = pcall(list.IsVisible, list)
        return ok and not ns.IsSecret(visible) and visible == true
    end
    return PlateDots.BlizzardShowsDebuffs() == true
end

-- Zeigt Blizzard an dieser Plakette sicher alle deine DoTs? nameplateShowAllPersonalAuras an und Blizzards Debuff-Liste
-- dort zu sehen. → true/false
function PlateDots.BlizzardShowsAt(plate)
    if PlateDots.BlizzardShowsAll() ~= true then return false end
    return PlateDots.ListAt(plate)
end

-- Blizzards Merkmal je Aura-Name (Kopf, „Einzelne DoTs weglassen“): Sitzung und gespeichert je Client-Stand
local learned = {}          -- [Name] = true | false | "mixed" (diese Sitzung, offen gelesen)
PlateDots.STORE = "platePersonal"

local function Store(create)
    local db, State = ns.db, ns.RotationState
    local stand = State and State.ClientStand and State.ClientStand()
    if type(db) ~= "table" or not stand then return nil end
    local entry = db[PlateDots.STORE]
    if type(entry) == "table" and (entry.stand ~= stand or type(entry.spells) ~= "table") then
        db[PlateDots.STORE] = nil    -- anderer Build: das Merkmal kann sich geändert haben
        entry = nil
    end
    if not entry then
        if not create then return nil end
        entry = { stand = stand, spells = {} }
        db[PlateDots.STORE] = entry
    end
    return entry.spells
end

-- Gelerntes Merkmal eines Namens → Wert (true | false | "mixed") und Quelle ("read" diese Sitzung, "stored") oder nil
function PlateDots.Learned(name)
    if type(name) ~= "string" then return nil end
    if learned[name] ~= nil then return learned[name], "read" end
    local stored = Store(false)
    local value = stored and stored[name]
    if value == true or value == false or value == "mixed" then return value, "stored" end
    return nil
end

-- Ist der Zauber ein Kontrollzauber laut Blizzard? → true/false offen, sonst nil
local function CrowdControl(id)
    local api = rawget(_G, "C_Spell")
    local fn = type(api) == "table" and api.IsSpellCrowdControl
    if type(fn) ~= "function" or type(id) ~= "number" then return nil end
    local ok, value = pcall(fn, id)
    if not ok or ns.IsSecret(value) or type(value) ~= "boolean" then return nil end
    return value
end

-- Urteil für eine offen gelesene eigene Aura (Eintrag wie Core.Auras.Scan): true = in Blizzards Debuff-Liste,
-- false = nicht dort, nil = unbekannt
function PlateDots.Judge(aura)
    if type(aura) ~= "table" or aura.secret then return nil end
    local personal = aura.platePersonal
    if personal == false then return false end
    if personal ~= true then return nil end
    if aura.plateAll == true then return false end        -- geht in Blizzards Liste „Kontrolle“
    if aura.plateAll ~= false then return nil end
    local cc = CrowdControl(aura.spellId)
    if cc == true then return false end
    if cc == nil then return nil end
    return true
end

-- Offen gelesene eigene Auren (Liste wie Core.Auras.Scan) → Merkmal je Name merken. → Zahl der gemerkten
function PlateDots.Learn(list)
    local count = 0
    for _, aura in ipairs(type(list) == "table" and list or {}) do
        local name = type(aura) == "table" and not aura.secret and aura.name or nil
        local value = nil
        if not ns.IsSecret(name) and type(name) == "string" and learned[name] ~= "mixed" then
            value = PlateDots.Judge(aura)
        end
        -- schon so gelernt (die Rotation liest je Bewertung): nichts weiter, auch kein Schreiben in die Datenbank
        if value ~= nil and learned[name] == value then
            count = count + 1
        elseif value ~= nil then
            local before = PlateDots.Learned(name)
            if before ~= nil and before ~= value then value = "mixed" end
            if learned[name] ~= value then learned[name] = value end
            local stored = Store(true)
            if stored and stored[name] ~= value then stored[name] = value end
            count = count + 1
        end
    end
    return count
end

-- Gelerntes dieser Sitzung vergessen (das Gespeicherte bleibt; ein anderer Client-Stand verwirft es ohnehin). Für die
-- Prüfungen, die mit leerem Wissen beginnen.
function PlateDots.Forget() learned = {} end

-- Alles Gelernte (Prüfschritt „gegnerzahl“) → { { name, value, source } … } nach Namen
function PlateDots.LearnedList()
    local out, seen = {}, {}
    for name in pairs(learned) do seen[name] = true end
    for name in pairs(Store(false) or {}) do seen[name] = true end
    for name in pairs(seen) do
        local value, source = PlateDots.Learned(name)
        if value ~= nil then out[#out + 1] = { name = name, value = value, source = source } end
    end
    table.sort(out, function(a, b) return a.name < b.name end)
    return out
end

-- Zeigt Blizzards Debuff-Liste diesen DoT selbst? names: Namen der Aura (State.KeyDots, dot.names). → true nur, wenn
-- jeder Name sicher „zeigt ihn“ sagt (ein unbekannter Name kann der sein, unter dem der DoT gerade läuft); dazu die
-- Quelle. Sonst false bzw. "mixed" (mit Quelle) oder nil (unbekannt, auch ohne Namen).
function PlateDots.Personal(names)
    local result, source, unknown
    for _, name in ipairs(type(names) == "table" and names or {}) do
        local value, from = PlateDots.Learned(name)
        if value == false or value == "mixed" then return value, from end
        if value == true then result, source = true, source or from else unknown = true end
    end
    if unknown then return nil end
    return result, source
end

-- DoTs ohne die, die Blizzards Debuff-Liste an dieser Plakette selbst zeigt (Kopf, „Einzelne DoTs weglassen“)
-- Blizzards Debuff-Liste fasst höchstens so viele Einträge (Blizzard_NamePlates.xml, maxAuraItemsDisplayed, b71427);
-- sie nimmt an feindlichen Plaketten nur deine eigenen Debuffs (requireSourceIsLocalPlayer). Wären es so viele oder
-- mehr, könnte ein weggelassener DoT dort fehlen – dann lässt ezCombat nichts weg (lieber doppelt als keinmal).
PlateDots.LIST_MAX = 12

function PlateDots.Omit(plate, dots)
    if type(dots) ~= "table" or #dots == 0 or not PlateDots.ListAt(plate) then return dots end
    local out, left = {}, 0
    for _, dot in ipairs(dots) do
        if PlateDots.Personal(dot.names or { dot.name }) ~= true then out[#out + 1] = dot else left = left + 1 end
    end
    if left >= PlateDots.LIST_MAX then return dots end
    return out
end

-- Hält ezCombat sich zurück? → "addon", Name des Addons (an allen Plaketten) | "blizzard" (Blizzard zeigt alle deine
-- Debuffs, wo seine Liste sichtbar ist – an diesen Plaketten, PlateDots.BlizzardShowsAt) | nil
function PlateDots.HeldBack()
    local label = Core.WhoHandlesInfo and Core.WhoHandlesInfo(PlateDots.OTHER)
    if label then return "addon", label end
    if PlateDots.BlizzardShowsAll() == true and PlateDots.BlizzardShowsDebuffs() == true then return "blizzard" end
    return nil
end

-- Tooltip des Schalters, bei jedem Anzeigen neu (ein Namensplaketten-Addon meldet sich erst nach dem Anlegen der Seite):
-- dazu der Grund, wenn ezCombat sich zurückhält – ezCores „Übernimmt schon“ für ein Addon, sonst Blizzards Anzeige
function PlateDots.Tip()
    local tip = L.OPT_rotationPlateDots_TIP
    local why, label = PlateDots.HeldBack()
    if why == "addon" then return tip .. "\n\n" .. Core.L.COMFORT_HANDLED:format(label) end
    if why == "blizzard" then return tip .. "\n\n" .. L.PLATE_DOTS_HELD_BLIZZARD end
    return tip
end

local function SpellIcon(id)
    local api = rawget(_G, "C_Spell")
    local get = type(api) == "table" and api.GetSpellTexture
    if type(get) ~= "function" or not id then return nil end
    local ok, texture = pcall(get, id)
    if not ok or ns.IsSecret(texture) then return nil end
    return texture
end

local function Holder(plate)
    local holder = holders[plate]
    if holder then return holder end
    holder = CreateFrame("Frame", nil, plate)
    holder:SetSize(ICON, ICON)
    holder:SetPoint("BOTTOM", plate, "TOP", 0, 2)
    holder:EnableMouse(false)
    holder.icons = {}
    holder.note = holder:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    holder.note:SetText(L.ROTATION_STATE_COUNTED)
    holder:Hide()
    holders[plate] = holder
    return holder
end

local function Icon(holder, index)
    local icon = holder.icons[index]
    if icon then return icon end
    icon = holder:CreateTexture(nil, "ARTWORK")
    icon:SetSize(ICON, ICON)
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    icon.time = holder:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall")
    icon.time:SetPoint("CENTER", icon, "CENTER", 0, 0)
    holder.icons[index] = icon
    return icon
end

local function HideHolder(holder)
    if holder and holder:IsShown() then holder:Hide() end
end

-- Eine Plakette neu zeichnen: dots aus State.PlateDots (leer → verbergen). → Zahl der Symbole
function PlateDots.Draw(plate, dots)
    if type(dots) ~= "table" or #dots == 0 then
        HideHolder(holders[plate])
        return 0
    end
    local holder = Holder(plate)
    local shown, counted = 0, false
    for _, dot in ipairs(dots) do
        if shown >= MAX_ICONS then break end
        shown = shown + 1
        local icon = Icon(holder, shown)
        icon:SetTexture(SpellIcon(dot.id) or 134400)    -- 134400: Fragezeichen aus Blizzards Symbolen
        icon:ClearAllPoints()
        icon:SetPoint("LEFT", holder, "LEFT", (shown - 1) * (ICON + GAP), 0)
        icon.time:SetText(math.ceil(dot.left))
        icon:Show()
        icon.time:Show()
        if dot.source ~= "read" then counted = true end
    end
    for index = shown + 1, #holder.icons do
        holder.icons[index]:Hide()
        holder.icons[index].time:Hide()
    end
    holder:SetWidth(shown * ICON + (shown - 1) * GAP)
    holder.note:ClearAllPoints()
    holder.note:SetPoint("LEFT", holder, "RIGHT", GAP, 0)
    if counted then holder.note:Show() else holder.note:Hide() end
    holder:Show()
    return shown
end

-- Alle bekannten Plaketten neu zeichnen. → Zahl der Plaketten mit Symbolen
function PlateDots.Refresh(now)
    local State = ns.RotationState
    local active = PlateDots.Active() and PlateDots.HeldBack() ~= "addon" and State and State.Plates
    local target = active and State.PlateFrame("target") or nil
    local seen, drawn = {}, 0
    for _, plate in ipairs(active and State.Plates() or {}) do
        seen[plate.frame] = true
        local dots = plate.frame ~= target and not PlateDots.BlizzardShowsAt(plate.frame)
            and PlateDots.Omit(plate.frame, State.PlateDots(plate.frame, now)) or nil
        if PlateDots.Draw(plate.frame, dots) > 0 then drawn = drawn + 1 end
    end
    -- Plaketten, die State nicht mehr kennt (gelöst, verfallen): eigene Symbole weg
    for plate, holder in pairs(holders) do
        if not seen[plate] then HideHolder(holder) end
    end
    return drawn
end

local ticker = ns.Ticker(TICK, function() PlateDots.Refresh() end,
    function() return PlateDots.Active() and inCombat end, "PlateDots")
local refreshSoon = ns.Throttle(function() PlateDots.Refresh() end, 0.1)
PlateDots.ticker = ticker

if ns.RotationState then
    ns.RotationState.OnPlatesChanged = function() refreshSoon() end
end
ns.On("PLAYER_REGEN_DISABLED", function()
    inCombat = true
    ticker:Update()
end)
ns.On("PLAYER_REGEN_ENABLED", function()
    inCombat = false
    ticker:Update()
    PlateDots.Refresh()     -- nach dem Kampf ist das Wissen über die Gegner verworfen: alles weg
end)
ns.On("PLAYER_TARGET_CHANGED", function() refreshSoon() end)
ns.OnSettingChanged(function(key)
    if key == "rotationPlateDots" or key == "rotation" then
        ticker:Update()
        PlateDots.Refresh()
    end
end)
-- Blizzards Kästchen „Debuffs“ bzw. „alle eigenen Auren“ umgelegt: sofort zurückhalten bzw. wieder zeigen
ns.On("CVAR_UPDATE", function(_, name)
    if name == PlateDots.AURA_CVAR or name == PlateDots.SHOW_ALL_CVAR then PlateDots.Refresh() end
end)
-- Ein Namensplaketten-Addon sagt erst später, was es übernimmt (ezCore, Nachricht OTHER_ADDONS_CHANGED)
Core.Listen("OTHER_ADDONS_CHANGED", function() PlateDots.Refresh() end, "ezCombat")
-- /reload im Kampf: kein PLAYER_REGEN_DISABLED mehr – den Merker aus dem Spiel setzen, den Takt (mit Einstellungen) starten
ns.OnReady(function()
    inCombat = inCombat or Core.InCombat()
    ticker:Update()
end)
