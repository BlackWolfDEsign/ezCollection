local ADDON, ns = ...
local L = ns.L
local Core = ezCore
local Spells = Core.Spells

-- Bann-Hinweis: Was du dir oder einem Gruppenmitglied abnehmen kannst (Frage des Nutzers vom 24.11.2026, wörtlich: „… oder
-- gifte oder ... von mir oder jmd nehmen kann?“; Schalter dispelHint, seit dem 15.12.2026 ein gemeinsamer Schalter mit
-- ezHeals Bann-Zeichen in ezCore – Core.lua, ns.SHARED). Auf dem Porträt von Blizzards Spielerfenster und der
-- klassischen Gruppenrahmen erscheint das Symbol deines Bann-Zaubers, mit Blizzards Rand in der Farbe der Art, sobald dort
-- ein schädlicher Effekt liegt, den er nimmt – je gelerntem Zauber eines.
--   • C_UnitAuras.GetUnitAuraInstanceIDs geht dafür nicht: Es wirft im Kampf für Addon-Code (Proben 14.11. und 23.11.2026,
--     docs/datenprobe.md, Station R3; Forever-Quelle UnitAuraDocumentation.lua: RequiresUnitAuraAccess). Darum Blizzards
--     Auren-Container (ezCores Core.AuraRow): Blizzard wählt die Auren in seiner geschützten Umgebung selbst aus
--     (candidateFilters.includeDispelTypes, AuraContainerUtil.DoesAuraPassCandidateFilters) und zeigt den Knopf – ezCombat
--     liest nichts und weiß auch nicht, ob er gerade zu sehen ist. Der Knopf trägt statt des Symbols der Aura das des
--     Zaubers dagegen (Knopf-Vorlage texture).
--   • Filter „HARMFUL“ mit den Arten der eigenen Zauber statt „RAID_PLAYER_DISPELLABLE“: Der fragt laut Blizzards
--     AuraUtil-Kommentar, ob jemand im Schlachtzug bannen kann – nicht, ob du es kannst.
--   • Raidstil: nichts von ezCombat. Dort zeigt Blizzard die Art selbst (Optionen der Raidrahmen) und ezHeal das Symbol
--     deines Zaubers in seiner HoT-Reihe (ezHeal/Dispel.lua, 14.12.2026). An PlayerFrame und den klassischen
--     Gruppenrahmen zeigt es ezCombat; ezHeal fragt das über ezCore (Dispel.ShowsOn, Core.AuraRows.DispelsShownBy)
--     und hält sich dort zurück – nie zwei Zeichen am selben Rahmen.
--   • Ob der Zauber gerade geht (Mana, Reichweite, Abklingzeit), sagt das Symbol nicht: Der Container kennt nur die Aura.
--     Deshalb fehlt hier auch die Steingestalt der Zwerge (Abklingzeit) und Magie verschlingen (Zauber des Begleiters).
--   • Taint-sicher: Anlegen, Einheit und Sichtbarkeit ändert ezCore nur außerhalb des Kampfes. Maus aus – Klicks gehen an
--     Blizzards Rahmen (Klick-Zauber).
local Dispel = {}
ns.Dispel = Dispel

Dispel.WATCH = "ezCombat.dispel"     -- eigener Schlüssel: ezCombats Rückrufe für die Zahlen am Rahmen heißen „ezCombat“
Dispel.SLOT = "dispel"               -- Platz in Core.GroupFrames.SLOTS
Dispel.SPACING = 2
Dispel.LEVEL = 20                    -- Ebenen über Blizzards Rahmen (über Porträt und Balken)

local GF = Core.GroupFrames
local AR = Core.AuraRows
local rows = setmetatable({}, { __mode = "k" })   -- [Blizzards Rahmen] = Reihe
local watching = false

-- Gelernte Bann-Zauber: ezCore merkt sie bis zum nächsten Wechsel im Zauberbuch (Spells.KnownDispels, eine Stelle mit
-- ezHeals Bann-Zeichen). Gruppen, Schlüssel und Knopf-Vorlage kommen ebenso aus ezCore (Core.AuraRows.DispelGroups,
-- SyncDispels; Gegenprüfung des Pakets Bannen vom 14.12.2026 – vorher je eine Kopie hier und in ezHeal).
function Dispel.Known() return Spells.KnownDispels() end

-- Gruppen der Reihe auf den gelernten Stand bringen (ezCore merkt im Kampf vor)
local function SyncGroups(row, size)
    AR.SyncDispels(row, size, true, Dispel.SPACING)
end

-- Wo steht der Hinweis? An PlayerFrame und den klassischen Gruppenrahmen, solange der Schalter an ist und der Platz
-- „dispel“ dort nicht aus ist – ezCore fragt es für andere Module (ezHeal zeigt seine Bann-Zeichen dann dort nicht:
-- Core.AuraRows.DispelsShownBy). Der Schalter ist seit dem 15.12.2026 ezCores gemeinsamer (ns.SHARED in Core.lua): Vor
-- dem Laden von ezCoreDB gilt dessen Standard (Core.SharedOn), sonst zeigte ezHeal beim Einloggen kurz dasselbe Zeichen.
function Dispel.ShowsOn(kind)
    if kind ~= "party" and kind ~= "player" then return false end
    local mod = type(Core.Module) == "function" and Core.Module(ADDON)
    if type(mod) == "table" and mod.blocked then return false end   -- ezCore zu alt: ezCombat zeigt nichts
    local spec = GF and GF.SlotSpec and GF.SlotSpec(kind, Dispel.SLOT)
    if not spec or spec.off then return false end
    return ns.Enabled("dispelHint") == true
end
if AR and AR.ProvideDispels then AR.ProvideDispels(ADDON, Dispel.ShowsOn) end

-- Reihe an einem Rahmen anlegen bzw. auffrischen. kind: "player" | "party" → Reihe oder nil, grund
function Dispel.Add(frame, unit, kind)
    if type(frame) ~= "table" or type(unit) ~= "string" then return nil, "invalid" end
    if not ns.Enabled("dispelHint") or not Core.AuraRow then return nil, "off" end
    if not rows[frame] and #Dispel.Known() == 0 then return nil, "none" end   -- diese Klasse kann (noch) nichts bannen
    local spec = GF.SlotSpec(kind, Dispel.SLOT)
    if not spec or spec.off then return nil, "slot" end
    local groups = AR.DispelGroups(spec.size, Dispel.SPACING)
    local fresh = rows[frame] == nil
    local row, reason = Core.AuraRow(ADDON, frame, {
        parent = frame, unit = unit, shown = true,
        anchor = { spec.point, frame, spec.relPoint, spec.x, spec.y }, groups = groups,
    })
    if not row then return nil, reason end
    rows[frame] = row
    SyncGroups(row, spec.size)
    if fresh then
        row:Do(function(container)
            container:SetFrameLevel((Core.Num(frame:GetFrameLevel()) or 1) + Dispel.LEVEL)
        end, "level")
    end
    return row, reason
end

function Dispel.Remove(frame)
    local row = rows[frame]
    if row then row:Release() end
    rows[frame] = nil
end

function Dispel.Stop()
    for frame in pairs(rows) do Dispel.Remove(frame) end
    Dispel.EndDemo()
end

function Dispel.Count()
    local n = 0
    for _ in pairs(rows) do n = n + 1 end
    return n
end

function Dispel.Row(frame) return rows[frame] end

-- Nur die klassischen Gruppenrahmen: den eigenen führt PlayerFrame selbst, im Raidstil zeigt Blizzard es
local function OnFrame(frame, unit, kind)
    if kind ~= "party" then return end
    ns.Try("Dispel", Dispel.Add, frame, unit, "party")
end

local function Watch()
    if watching or not (GF and GF.Watch) then return end
    watching = GF.Watch(Dispel.WATCH, {
        onAdd = function(frame, unit, kind) OnFrame(frame, unit, kind) end,
        onUnit = function(frame, unit, _, kind) OnFrame(frame, unit, kind) end,
        -- löst sich die Gruppe auf, meldet ezCore auch PlayerFrame ab (Art „player“): dessen Reihe bleibt
        onRemove = function(frame, _, kind)
            if kind == "party" then ns.Try("Dispel", Dispel.Remove, frame) end
        end,
    }) == true
end

-- Einstellung und gelernte Zauber anwenden
function Dispel.Update()
    if not ns.Enabled("dispelHint") then
        Dispel.Stop()
        return
    end
    local own = rawget(_G, "PlayerFrame")
    if type(own) == "table" then Dispel.Add(own, "player", "player") end
    if not watching then
        Watch()   -- onAdd läuft sofort für jeden schon bekannten Rahmen
    else
        for _, info in ipairs(GF.List()) do OnFrame(info.frame, info.unit, info.kind) end
    end
end

local demoRow, demoRun = nil, 0
function Dispel.EndDemo()
    local row = demoRow
    demoRow = nil
    if row then row:Preview(0) end
end

-- Vorschau („Zeigen“): deine Bann-Zauber am Spielerfenster. → true, wenn etwas zu sehen ist
function Dispel.Demo(seconds)
    local row = ns.Enabled("dispelHint") and rows[rawget(_G, "PlayerFrame") or false]
    local spec = GF and GF.SlotSpec("player", Dispel.SLOT)
    local icons = {}
    for index, entry in ipairs(Dispel.Known()) do icons[index] = Spells.Icon(entry.id) or Core.ICON_FALLBACK_ID end
    if not row or not spec or #icons == 0 then return false end
    if not row:Preview(#icons, { icons = icons, size = spec.size, spacing = Dispel.SPACING, plain = true,
        at = { spec.point, PlayerFrame, spec.relPoint, spec.x, spec.y } }) then return false end
    demoRow, demoRun = row, demoRun + 1
    local run = demoRun
    C_Timer.After(Core.Num(seconds) or 4, function()
        if run == demoRun then Dispel.EndDemo() end   -- sonst läuft eine neuere Vorschau
    end)
    return true
end

-- „Entgiften (Gift), Krankheit heilen (Krankheit)“ – leer: nichts gelernt (Wortlaut aus ezCore, wie bei ezHeal)
function Dispel.KnownText() return Spells.DispelsText(Dispel.Known()) end

-- Tooltip des Schalters mit den gelernten Zaubern
function Dispel.Tip()
    local tip = L.OPT_dispelHint_TIP .. "\n\n" .. Spells.DispelsLine(Dispel.Known())
    -- Rücksicht auf Rahmen-Ersatz (HealBot, VuhDo …): Dort steht der Hinweis nicht, das sagt der Tooltip (Leitlinie 9)
    local other = ns.OtherInfo("healFrames")   -- nur Auskunft im Tooltip, zählt nicht als „gewichen“ (P3-ezCore-43)
    return other and (tip .. "\n\n" .. L.DISPEL_OTHER:format(other)) or tip
end

---------------------------------------------------------------------------

-- Nach dem Anwenden ezCore melden, dass sich geändert haben kann, wo der Hinweis steht (Dispel.ShowsOn): ezHeal
-- gleicht seine Bann-Zeichen dann sofort ab – beim Laden der Einstellungen und bei jedem Umschalten, ohne /reload
local function Changed()
    if AR and AR.DispelsChanged then AR.DispelsChanged(ADDON) end
end
ns.OnReady(function()
    ns.Try("Dispel", Dispel.Update)
    Changed()
end)
-- Im Kampf kein Beispiel: Es sähe aus wie ein Effekt, den du nehmen kannst
ns.On("PLAYER_REGEN_DISABLED", Dispel.EndDemo)
local Relearn = ns.Throttle(function()
    if Spells.ForgetKnownDispels then Spells.ForgetKnownDispels() end   -- fehlt nur mit zu altem ezCore (dann gesperrt)
    ns.Try("Dispel", Dispel.Update)
end, 0.5)
ns.On("SPELLS_CHANGED", function() Relearn() end)
ns.OnSettingChanged(function(key)
    if key == "dispelHint" then
        ns.Try("Dispel", Dispel.Update)
        Changed()
    end
end)
-- /ezk status: Ohne Blizzards Auren-Container gibt es keinen Hinweis (nichts wird geraten)
ns.AddStatusLine(function()
    if ns.Enabled("dispelHint") and Core.AuraRows and Core.AuraRows.Available() == false then return L.STATUS_DISPEL_MISSING end
end)

---------------------------------------------------------------------------
-- „Zeigen“ im Abschnitt: Trank, Rettungsfähigkeit, Leuchten und Bann-Zauber zusammen
ns.AddPreview("danger", 48, function()
    local seconds, shown = 4, false
    for _, part in ipairs({ ns.Potions, ns.Rescue, ns.Danger, Dispel }) do
        if part.Demo(seconds) then shown = true end
    end
    return shown
end)
