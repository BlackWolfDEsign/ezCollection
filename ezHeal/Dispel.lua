local ADDON, ns = ...
local L = ns.L
local Core = ezCore

--[[
    Bann-Zeichen an Blizzards Gruppen- und Raidrahmen (Spieltest vom 06.12.2026, Nutzer: „ezheal/ezbuff auch für flüche
    und co“; Entscheidung des Nutzers vom 14.12.2026 „Anzeige am Rahmen“: am Gruppen- und Raidrahmen steht, welche
    bannbare Schwächung liegt und ob du sie bannen kannst). Schalter dispelFrames, ab Werk an – seit dem 15.12.2026 ein
    gemeinsamer Schalter mit ezCombats Bann-Hinweis in ezCore (Core.lua, ns.SHARED); zu sehen ist nur etwas, wenn du
    einen Bann-Zauber gelernt hast.

    Was wo steht:
      • Welche Art liegt – auch eine, die du nicht bannen kannst –, zeigt Blizzard im Raidstil selbst (Zeichen der Art
        oben rechts, Blizzards Optionen der Raidrahmen; CompactUnitFrame.lua, Blizzard_PrivateAurasUI.lua: Anzeige
        „alle“ ab Werk), an den klassischen Gruppenrahmen in den Debuff-Symbolen mit Rand in der Farbe der Art
        (PartyMemberFrame.lua). Das baut ezHeal nicht nach.
      • Ob DU sie bannen kannst, zeigt Blizzard nicht zusammen mit allen Arten. Das ergänzt ezHeal: je gelerntem
        Bann-Zauber eine Gruppe in ezHeals Reihe am Platz midRight (HoTs.lua) – Symbol deines Zaubers mit Blizzards
        Rand in der Farbe der Art, sobald eine Schwächung liegt, die er nimmt. Blizzard wählt die Auren selbst aus
        (candidateFilters.includeDispelTypes, Blizzard_AuraContainerUtil.lua), auch im Kampf bei geheimen Werten;
        ezHeal liest dafür keinen Wert. Die Zeichen teilen sich die vier Plätze der HoT-Reihe (je Zauber ein HoT
        weniger), damit nichts in ezBuffs Seite wächst. Maus aus: Klicks gehen an Blizzards Rahmen – gebannt wird per
        Klick-Zauber (Vorlage „Heilen, Bannen, Wiederbeleben“, Platz „Bannen“).
      • Raidstil immer; an PlayerFrame und den klassischen Gruppenrahmen zeigt dasselbe ezCombats Bann-Hinweis
        (am Porträt; derselbe Schalter). Wer wo zeigt, weiß ezCore (Core.AuraRows.DispelsShownBy, ezCombat meldet es
        an): Dort zeigt ezHeal die Zeichen nur, wenn ezCombat nicht läuft oder dort keinen Platz hat – nie doppelt.
        Ändert sich das, meldet ezCore es (DISPEL_MARKS_CHANGED), und ezHeal gleicht sofort ab.
      • Gelernte Zauber, Gruppen, Schlüssel und Knopf-Vorlage sind ezCores Bann-Vorlage (Spells.KnownDispels,
        Core.AuraRows.SyncDispels; eine Stelle mit ezCombat).
      • Blizzards eigene Wahl „nur von mir bannbar“ (Einstellung raidFramesDispelIndicatorType) nennt der Tooltip mit
        Blizzards Namen und deinem Wert (D.BlizzardLine).
    Taint-sicher: Gruppen anlegen, ein- und ausschalten und die Zahl der HoT-Plätze ändern nur über ezCore.AuraRow
    (außerhalb des Kampfes, sonst danach). Prüfschritt „bannen“ (/ez debug pruefe bannen) unten.
]]

local Spells = Core.Spells
local AR = Core.AuraRows

local D = {}
ns.Dispel = D

D.HOTS_KEY = "hotsMax"      -- Schlüssel für reihe:Do (Zahl der HoT-Plätze)

local hotsMax = setmetatable({}, { __mode = "k" })   -- [Reihe] = zuletzt gewünschte Zahl der HoT-Plätze

-- Gelernte Bann-Zauber: ezCores Zwischenspeicher bis zum nächsten Wechsel im Zauberbuch (Spells.KnownDispels)
function D.Known() return Spells.KnownDispels() end

function D.Forget() if Spells.ForgetKnownDispels then Spells.ForgetKnownDispels() end end

function D.Count() return #D.Known() end

-- Ist der Teil überhaupt an? Schalter und mindestens ein gelernter Bann-Zauber
function D.AnyWanted()
    return ns.Enabled("dispelFrames") and D.Count() > 0
end

-- Zeigt ein anderes Modul an Rahmen dieser Art schon Bann-Zeichen? → Name (ezCombat an PlayerFrame und den
-- klassischen Gruppenrahmen) | nil. Gefragt über ezCore – ezHeal liest keine Einstellung eines anderen Moduls.
function D.ShownBy(kind)
    if not (AR and type(AR.DispelsShownBy) == "function") then return nil end
    return AR.DispelsShownBy(kind, ADDON)
end

-- An einem Rahmen dieser Art (ezCore.GroupFrames: "raid" | "party" | "player")? Nur, wenn dort kein anderes Modul
-- dasselbe zeigt (D.ShownBy; heute zeigt ezCombat an PlayerFrame und den klassischen Rahmen). Unbekannte Art: wie
-- Raidstil.
function D.WantedOn(kind)
    if not D.AnyWanted() then return false end
    return D.ShownBy(kind or "raid") == nil
end

-- Reihe auf den Stand bringen (HoTs.lua ruft es nach jedem Anlegen und Einheitenwechsel): Bann-Gruppen anmelden bzw.
-- ein- und ausschalten (ezCores Vorlage, so groß wie die HoTs); die HoTs bekommen die übrigen Plätze. on: Bann-Zeichen
-- an diesem Rahmen gewünscht.
function D.Sync(row, frame, on)
    if type(row) ~= "table" or not (AR and AR.SyncDispels) then return end
    local H = ns.HoTs
    local count = AR.SyncDispels(row, H.ICON, on)
    -- Vier Plätze für beides: je Bann-Zauber ein HoT weniger (mindestens einer bleibt)
    local hots = math.max(1, H.MAX - count)
    if type(row.Do) == "function" and hotsMax[row] ~= hots then
        hotsMax[row] = hots
        row:Do(function(container)
            if type(container.SetAuraGroupMaxFrameCount) == "function" then
                container:SetAuraGroupMaxFrameCount(H.GROUP, hots)
            end
        end, D.HOTS_KEY)
    end
end

-- Wie viele HoTs zeigt diese Reihe höchstens? (Plätze, die die Bann-Zeichen übrig lassen; Counted.lua fragt es)
function D.HotsMax(row)
    return hotsMax[row] or ns.HoTs.MAX
end

-- Neu lernen (Zauberbuch geändert) bzw. Schalter: alle Reihen neu abgleichen
function D.Apply()
    if ns.HoTs then ns.HoTs.Apply() end
end

-- „Magiebannung (Magie), Krankheit aufheben (Krankheit)“ – leer: nichts gelernt (Wortlaut aus ezCore, wie bei ezCombat)
function D.KnownText() return Spells.DispelsText(D.Known()) end

-- Blizzards eigene Anzeige der Arten an den Raidrahmen: Einstellung raidFramesDispelIndicatorType (Forever-Quelle
-- Blizzard_SettingsDefinitions_Frame/Mainline/InterfaceOverrides.lua, Wahl „aus“, „nur von mir bannbar“, „alle“; ab Werk
-- „alle“ laut Blizzard_UnitFrame/Mainline/CompactUnitFrameOptions.lua; Werte 0, 1, 2 laut Enum.RaidDispelDisplayType in
-- EditModeManagerConstantsDocumentation.lua, Build 1.60.1.71309). Namen aus dem Client (Leitlinie 11).
D.BLIZZ_CVAR = "raidFramesDispelIndicatorType"
D.BLIZZ_LABEL = "COMPACT_UNIT_FRAME_PROFILE_DISPELLABLE_INDICATOR_TYPE"
D.BLIZZ_CHOICES = {
    [0] = "COMPACT_UNIT_FRAME_PROFILE_DISPELLABLE_INDICATOR_TYPE_DISABLED",
    [1] = "COMPACT_UNIT_FRAME_PROFILE_DISPELLABLE_INDICATOR_TYPE_ME",
    [2] = "COMPACT_UNIT_FRAME_PROFILE_DISPELLABLE_INDICATOR_TYPE_ALL",
}

local function ClientText(name)
    local value = rawget(_G, name)
    if Core.IsSecret(value) or type(value) ~= "string" or value == "" then return nil end
    return value
end

-- „Blizzards Einstellung „…“ steht bei dir auf „…“ (Wahl „…“: nur die Arten, die du bannen kannst).“ – nil, wenn der
-- Client Namen oder Wert nicht nennt (dann sagt der Tooltip es nur allgemein)
function D.BlizzardLine()
    local label, me = ClientText(D.BLIZZ_LABEL), ClientText(D.BLIZZ_CHOICES[1])
    local raw = Core.Call(Core.CVar, D.BLIZZ_CVAR)
    local value = not Core.IsSecret(raw) and tonumber(raw) or nil
    local current = value and D.BLIZZ_CHOICES[value] and ClientText(D.BLIZZ_CHOICES[value])
    if not (label and me and current) then return nil end
    return L.DISPEL_FRAMES_BLIZZARD:format(label, current, me)
end

-- Tooltip des Schalters: Erklärung, deine gelernten Bann-Zauber und Blizzards Wahl an den Raidrahmen
function D.OptionTip()
    local tip = L.OPT_dispelFrames_TIP .. "\n\n" .. Spells.DispelsLine(D.Known())
    local blizzard = D.BlizzardLine()
    return blizzard and (tip .. "\n\n" .. blizzard) or tip
end

-- Zeile für /ezheal status
function D.StatusLine()
    local state = ns.Enabled("dispelFrames") and L.ON or L.OFF
    local text = D.KnownText()
    return L.STATUS_DISPEL:format(state, text ~= "" and text or L.DISPEL_FRAMES_NONE_SHORT)
end

---------------------------------------------------------------------------
-- Prüfschritt „bannen“ (/ez debug pruefe bannen; Ausgabe nur deutsch wie alle Diagnosen): je Gruppenmitglied die
-- bannbaren Schwächungen samt Art und dem passenden eigenen Zauber, dazu deine Bann-Zauber und die Reihen am Rahmen.
-- Liest nur; im Kampf steht bei gesperrten Auren „gesperrt“.
---------------------------------------------------------------------------

-- Mitglieder samt dir (im Schlachtzug bist du eine der raidN-Einheiten, dann nicht noch „player“ davor): ezCores eine
-- Schleife (Core.GroupUnits, P4-uebergreifend-01; vorher eine eigene mit ungeprüftem IsInRaid)
function D.CheckUnits()
    return Core.GroupUnits()
end

function D.RunCheck(out)
    local mine = D.KnownText()
    out("Deine Bann-Zauber", mine ~= "" and mine or "keine gelernt")
    out("Schalter „Was du bannen kannst, an den Rahmen zeigen“", ns.Enabled("dispelFrames") and "an" or "aus")
    local H, rows, marked = ns.HoTs, 0, 0
    for _, info in ipairs(Core.GroupFrames and Core.GroupFrames.List and Core.GroupFrames.List() or {}) do
        local row = H and H.Row(info.frame)
        if row then
            rows = rows + 1
            if D.WantedOn(info.kind) then marked = marked + 1 end
        end
    end
    out("Reihen an Blizzards Rahmen (davon mit Bann-Zeichen)", ("%d (%d)"):format(rows, marked))
    out("Bann-Zeichen an klassischen Rahmen zeigt", D.ShownBy("party") or (D.AnyWanted() and ADDON or "niemand"))
    local blizz = Core.Call(Core.CVar, D.BLIZZ_CVAR)
    blizz = Core.IsSecret(blizz) and "gesperrt" or tostring(blizz or "unbekannt")
    out("Blizzards Anzeige der Arten (raidFramesDispelIndicatorType)", blizz .. " (0 aus, 1 nur von mir bannbar, 2 alle)")
    for _, unit in ipairs(D.CheckUnits()) do
        if Core.Call(UnitExists, unit) == true then
            local name = Core.UnitFullName and Core.UnitFullName(unit) or unit
            if Core.IsSecret(name) or type(name) ~= "string" then name = unit end
            local list, unknown = Core.Auras.Dispellable(unit)
            if #list == 0 then
                out(name, unknown > 0 and "gesperrt" or "nichts Bannbares")
            else
                for _, aura in ipairs(list) do
                    local spell = Spells.DispelSpellFor(aura.dispel)
                    local own = spell and ("dein Zauber: " .. (Spells.Name(spell) or ("#" .. spell)))
                        or "du kannst das nicht bannen"
                    out(name, ("%s (%s) – %s"):format(aura.name or ("#" .. tostring(aura.spellId)),
                        Spells.DispelKindName(aura.dispel) or aura.dispel, own))
                end
                if unknown > 0 then out(name, ("dazu %d gesperrt"):format(unknown)) end
            end
        end
    end
end

if Core.Debug and Core.Debug.AddCheck then
    Core.Debug.AddCheck("bannen", {
        owner = "ezHeal", combat = true,
        title = "Bannbare Schwächungen je Gruppenmitglied und dein passender Bann-Zauber",
        run = function(out) D.RunCheck(out) end,
    })
end

---------------------------------------------------------------------------
-- Ereignisse
---------------------------------------------------------------------------

-- Zauberbuch geändert (gelernt, Stufe, Talente): neu lernen und abgleichen – wie ezCombats Bann-Hinweis schon beim
-- Laden angemeldet, damit das erste SPELLS_CHANGED nach dem Einloggen nicht verloren geht
local Relearn = ns.Throttle(function()
    D.Forget()
    ns.Try("Dispel", D.Apply)
end, 0.5)
ns.On("SPELLS_CHANGED", function() Relearn() end)
ns.OnSettingChanged(function(key)
    if key == "dispelFrames" then ns.Try("Dispel", D.Apply) end
end)
-- Ein anderes Modul zeigt jetzt anderswo Bann-Zeichen (ezCombats Schalter umgeschaltet, Einstellungen geladen): sofort
-- abgleichen, ohne /reload
if AR and AR.DISPELS_CHANGED then
    Core.Listen(AR.DISPELS_CHANGED, function(owner)
        if owner ~= ADDON then ns.Try("Dispel", D.Apply) end
    end, ADDON)
end
ns.AddStatusLine(function() return D.StatusLine() end)
