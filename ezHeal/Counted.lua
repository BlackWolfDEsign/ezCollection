local ADDON, ns = ...
local L = ns.L
local Core = ezCore

--[[
    Gezählte HoTs an Blizzards Gruppen- und Raidrahmen (20.12.2026, Vorschlag V-4; Schalter hotsCounted, ab Werk aus).
    Im Kampf sind die Auren der Mitglieder gesperrt. Klickst du einen Rahmen mit einer Klick-Belegung an, die einen
    eigenen HoT oder Schild wirkt (Blizzards Klick-Zaubern, das ezHeal pflegt), kennt ezHeal das Ziel: die Einheit
    dieses Rahmens. ezCore zählt den Wurf (Core.OwnCasts: der Klick wird über UNIT_SPELLCAST_SENT im selben Bild an die
    castGUID seines Wurfs gebunden, gezählt erst mit deren UNIT_SPELLCAST_SUCCEEDED, Dauer laut Client); ezHeal zeigt ihn an diesem Rahmen als kleines Symbol mit Restzeit, im
    Tooltip des Rahmens mit „gezählt“. Nichts wird gewirkt, kein Ziel gewählt, kein gesperrter Wert gelesen.

      Ziel nur, wo es sicher ist: nach Blizzards Klick-Skript am Rahmen (HookScript OnClick, läuft nach Blizzards
      SecureUnitButton_OnClick) die Einheit des Rahmens (Blizzards SecureButton_GetModifiedUnit, sonst
      Core.GroupFrames.Unit), die Belegung von Maustaste und Umschalttasten (Blizzards MakeModifiers und
      C_ClickBindings.GetBindingType, Eintrag über Core.ClickBindings.Find). Nur Zauber-Belegungen (keine Makros) und
      nur Zauber mit Aura-Dauer laut Client bis H.MAX_DURATION (wie die HoT-Reihe). Wurf über Taste, Ziel oder
      Mausziel: nicht gezählt (das Spiel nennt das Ziel nicht).
      Platz: eigener Teil am Platz midRight vor der HoT-Reihe (Core.GroupFrames.Reserve mit order 50: rechts außen,
      die HoT-Reihe rückt nach links); ausgeschaltet ist er 0 breit am Ende vorgemerkt. Teil und Haken legt ezCore nur
      außerhalb des Kampfes an; zu Kampfbeginn (vor der Sperre) steht der Teil sichtbar, im Kampf ändern sich nur
      Symbole und Zahlen (eigene Texturen und Texte, nicht geschützt); nach dem Kampf blendet ezHeal leere Teile aus.
      Offen gelesen ersetzt gezählt: Außerhalb des Kampfes liest ezHeal deine Auren am Mitglied (Core.Auras.Scan ohne
      gesperrte) und hält die Einträge dagegen (Core.OwnCasts.Reconcile).
      Grenzen: Entfernen, Bannen oder Überschreiben durch andere bleibt ungesehen; die Einheit eines Rahmens kann sich
      bei Umbau der Gruppe ändern (dann verfällt das Gezählte, sofern das Spiel die GUID nicht offen nennt).
]]

local C = {}
ns.Counted = C

C.OWNER = ADDON
C.SLOT = "midRight"
C.KEY = "counted"
C.MAX = 3
C.ORDER = 50              -- vor der HoT-Reihe (Standard 100): rechts außen
C.TICK = 0.5
C.TOOLTIP_KEY = "ezHeal.counted"
C.TOOLTIP_ORDER = 56      -- gleich nach der Klick-Legende

local GF = function() return Core.GroupFrames end
local OC = function() return Core.OwnCasts end

local hooked = setmetatable({}, { __mode = "k" })   -- [Blizzards Rahmen] = true: OnClick angehängt
local units = setmetatable({}, { __mode = "k" })    -- [Blizzards Rahmen] = Einheit
local ticker
local Clock = Core.Uptime   -- Laufzeit der Sitzung (Sekunden), wie Core.OwnCasts

function C.On() return ns.Enabled("hotsCounted") end

local function Icon() return ns.HoTs and ns.HoTs.ICON or (GF() and GF().AURA_SIZE) or 11 end

-- Platz vormerken: an → C.MAX Symbole vor der HoT-Reihe, aus → 0 breit ans Ende (die HoT-Reihe rückt nicht)
function C.Reserve()
    local G = GF()
    if not (G and type(G.Reserve) == "function") then return false end
    local size = Icon()
    if C.On() then
        G.Reserve(ADDON, C.SLOT, C.KEY, { size = { C.MAX * size + (C.MAX - 1), size }, order = C.ORDER })
    else
        G.Reserve(ADDON, C.SLOT, C.KEY, { size = { 0, 0 }, order = 1000 })
    end
    return true
end
C.Reserve()

-- Höchstens so lange Auren zählen wie die HoT-Reihe (HoTs und Schilde, keine Dauer-Buffs)
local function MaxDuration() return ns.HoTs and ns.HoTs.MAX_DURATION or 60 end

-- Zauber der Klick-Belegung für diese Maustaste mit den gedrückten Umschalttasten, wenn es ein eigener HoT bzw. Schild
-- mit Dauer laut Client ist. → Zauber-ID oder nil
function C.SpellFor(button, modifiers)
    if Core.IsSecret(button) or Core.IsSecret(modifiers) or type(button) ~= "string" then return nil end
    modifiers = Core.Num(modifiers)
    if not modifiers then return nil end
    local api = rawget(_G, "C_ClickBindings")
    local enum = rawget(_G, "Enum")
    local spellType = type(enum) == "table" and type(enum.ClickBindingType) == "table" and enum.ClickBindingType.Spell or 1
    if api and type(api.GetBindingType) == "function" then
        local kind = Core.Call(api.GetBindingType, button, modifiers)
        if Core.IsSecret(kind) or kind ~= spellType then return nil end
    end
    local CB = Core.ClickBindings
    if not (CB and type(CB.List) == "function" and type(CB.Find) == "function") then return nil end
    local list = CB.List()
    local entry = type(list) == "table" and CB.Find(list, button, modifiers) or nil
    if type(entry) ~= "table" or entry.kind ~= "spell" then return nil end
    local spell = Core.Num(entry.id)
    local O = OC()
    local seconds = spell and O and O.Duration(spell)
    if not seconds or seconds > MaxDuration() then return nil end
    return spell
end

-- Einheit, auf die Blizzards Klick eben gewirkt hat (Blizzards eigene Regel für Umschalt-Einheiten), sonst die des Rahmens
local function ClickUnit(frame, button)
    local unit = Core.Call(rawget(_G, "SecureButton_GetModifiedUnit"), frame, button)
    if Core.IsSecret(unit) or type(unit) ~= "string" or unit == "" then
        local G = GF()
        unit = G and type(G.Unit) == "function" and G.Unit(frame) or nil
    end
    if Core.IsSecret(unit) or type(unit) ~= "string" or unit == "" then return nil end
    local G = GF()
    if G and type(G.IsGroupUnit) == "function" and not G.IsGroupUnit(unit) then return nil end
    return unit
end

-- Nach Blizzards Klick-Skript (HookScript OnClick): Wurf erwarten
function C.OnClick(frame, button)
    if not C.On() then return false end
    local mods = Core.Call(rawget(_G, "MakeModifiers"))
    local spell = C.SpellFor(button, mods)
    if not spell then return false end
    local unit = ClickUnit(frame, button)
    local O = OC()
    if not (unit and O) then return false end
    return O.Expect(ADDON, unit, spell) == true
end

local function Hook(frame)
    if hooked[frame] or type(frame) ~= "table" or type(frame.HookScript) ~= "function" then return end
    if Core.InCombat() then
        -- ein Eintrag für alle wartenden Rahmen (derselbe Schlüssel ersetzt den vorigen Wunsch)
        ns.AfterCombat(function() for known in pairs(units) do Hook(known) end end, "Counted.Hook")
        return
    end
    hooked[frame] = true
    frame:HookScript("OnClick", function(self, button) ns.Try("Gezählte HoTs", C.OnClick, self, button) end)
end
C.Hook = Hook

---------------------------------------------------------------------------
-- Anzeige: bis C.MAX Symbole mit Restzeit in einem eigenen Teil am Platz midRight
---------------------------------------------------------------------------

local function Build(part)
    part.icons = {}
    for i = 1, C.MAX do
        local tex = part:CreateTexture(nil, "ARTWORK")
        local text = part:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall")
        text:SetPoint("BOTTOMRIGHT", tex, "BOTTOMRIGHT", 1, -1)
        tex:Hide()
        text:SetText("")
        part.icons[i] = { tex = tex, text = text }
    end
end

local function Size(frame)
    local G, size = GF(), Icon()
    local w, h = C.MAX * size + (C.MAX - 1), size
    if G and type(G.SlotSize) == "function" and type(G.SlotKind) == "function" then
        w, h = G.SlotSize(G.SlotKind(frame), C.SLOT, w, h)
    end
    return w, h
end

-- Teil anlegen bzw. holen (nur außerhalb des Kampfes legt ezCore an)
local function Part(frame, create)
    local G = GF()
    if not G then return nil end
    local part = type(G.Part) == "function" and G.Part(ADDON, frame, C.KEY) or nil
    if part or not create or Core.InCombat() or type(G.Slot) ~= "function" then return part end
    local w, h = Size(frame)
    part = G.Slot(ADDON, frame, C.SLOT, C.KEY, { size = { w, h }, onCreate = Build })
    return part
end

local function Fits(frame)
    local G = GF()
    if not (G and type(G.SlotRoom) == "function") then return true end
    return G.SlotRoom(frame, C.SLOT, ADDON, C.KEY) == true
end

local function Seconds(rest)
    return tostring(math.max(1, math.ceil(rest)))
end

-- Einträge mit Restzeit an dieser Einheit (nur ezHeals, nur noch laufende)
function C.Entries(unit)
    local O = OC()
    local out = {}
    if not (O and unit) then return out end
    local now = Clock()
    for _, entry in ipairs(O.ForUnit(unit, ADDON)) do
        if entry.expires > now then out[#out + 1] = entry end
    end
    return out
end

--[[
    Nie zweimal (20.12.2026, Entscheidung des Nutzers „Ja, verschwinden (Empfohlen)“): Zeigt Blizzards HoT-Reihe am
    selben Rahmen deine HoTs für dieses Mitglied, steht dort schon jeder deiner HoTs – Blizzard sammelt und zeichnet
    sie auch im Kampf bei gesperrten Auren selbst (Blizzard_AuraContainer, Forever-Quelle b71427:
    AuraContainerAuraGroupManagerMixin:RefreshAuraGroup über secretunwrap). Dann blendet ezHeal sein gezähltes Symbol
    aus. Nie keinmal: Das gezählte bleibt, sobald die Reihe es nicht sicher zeigt –
      - HoT-Gruppe der Reihe nicht angewendet an (Schalter „Eigene HoTs am Rahmen“ aus), keine Reihe an diesem Rahmen
        (oder Blizzards Vorlage fehlt),
      - Reihe ausgeblendet (Platz reicht nicht), durchsichtig (im Kampf neu belegt) oder für ein anderes Mitglied,
      - HoT-Gruppe nicht angemeldet bzw. aus, oder an der Reihe wartet noch etwas auf das Kampfende,
      - die Reihe könnte voll sein: Die gezählten HoTs und deine übrigen eigenen kurzen Auren am Mitglied (wie die
        Auswahl der Reihe: hilfreich, von dir, Dauer über 0 bis H.MAX_DURATION – auch per Taste oder Mausziel gewirkte
        HoTs und Nebenauren wie Kultivierung, Sühne oder Echo) passen nicht in ihre Plätze (Bann-Zeichen teilen sich die
        vier). Blizzard sortiert die Gruppe ohne sortMethod nach AuraUtil.DefaultAuraCompare – bei lauter eigenen Auren
        zuletzt nach auraInstanceID aufsteigend – und bricht nach maxFrameCount ab (Blizzard_FrameXMLUtil/AuraUtil.lua,
        Blizzard_AuraContainerGroups.lua RefreshAuraGroup; b71427): Es fällt gerade die neueste Aura heraus, also oft
        der eben per Klick gewirkte HoT. Lieber kurz doppelt als keinmal.
    Die übrigen Auren liest ezHeal außerhalb des Kampfes offen (C.Snapshot, nur ganz lesbar; bei UNIT_AURA sofort für
    das gemeldete Mitglied, damit auch eine Aura kurz vor dem Pull im Stand steht); im Kampf rechnet es mit dem letzten
    offen gelesenen Stand (zuletzt zu Kampfbeginn bzw. beim letzten UNIT_AURA davor), ohne die inzwischen abgelaufenen.
    Ist nichts offen gelesen, bleibt das gezählte.
    Würfe ohne bekanntes Ziel (Nachbesserung R2): Jeder eigene Wurf (UNIT_SPELLCAST_SUCCEEDED „player“) eines Zaubers
    mit Aura-Dauer laut Client bis H.MAX_DURATION, der laut Client nicht schadet und nicht über ezHeals Klick gezählt
    wurde (per Taste, Ziel oder Mausziel, auch eine Erneuerung), zählt im Kampf bis zu seinem Ablauf an jedem Mitglied
    als mögliche übrige Aura – das Spiel nennt sein Ziel nicht. Je Name höchstens eine (eine erneuerte Aura vom
    Kampfbeginn zählt nicht zweimal). Ist der Zauber eines eigenen Wurfs gesperrt, gilt „übrige Auren“ bis H.MAX_DURATION
    danach als unbekannt. Das macht im Kampf öfter doppelt, nie keinmal durch eigene Würfe.
    Abgeschaltet im Kampf: Steht der Wunsch „Eigene HoTs am Rahmen“ aus, bleibt die HoT-Gruppe bis Kampfende an,
    wenn die Reihe für die Bann-Zeichen bleibt – maßgeblich ist darum ezCores angewendeter Stand (reihe:Showing), nicht
    der Schalter; nur wenn der Wunsch die Gruppe einschaltet, wartet „noch nicht angewendet“ (Pending) auf das Kampfende.
    Gelesen wird nur ezCores angewendeter Stand der eigenen Reihe und offen lesbare Auren, kein Wert aus Blizzards Rahmen.
    Grenze: Nebenauren, die im Kampf ohne eigenen Wurf dazukommen (Kultivierung, Frühlingsblüten, Echo, Sühne – auch von
    einem Klick auf ein anderes Mitglied), sieht ezHeal erst nach dem Kampf – dann kann Blizzard den gezählten verdrängen.
]]
local seen = {}   -- [Einheit] = { { name, spell, expires } … }: eigene kurze Auren, zuletzt offen gelesen
local loose = {}  -- { { name, spell, at, expires } … }: eigene Würfe kurzer Zauber, Ziel unbekannt
local unknownUntil = 0   -- bis dahin war der Zauber eines eigenen Wurfs gesperrt: übrige Auren im Kampf unbekannt
C.pull = nil      -- Stand zu Kampfbeginn (Prüfschritt): { locked = Auren schon gesperrt?, read = offen gelesene Mitglieder }

local function SpellText(spell)
    local name = spell and Core.Spells and type(Core.Spells.Name) == "function" and Core.Spells.Name(spell) or nil
    if type(name) ~= "string" or name == "" then name = Core.SpellName and Core.SpellName(spell) or nil end
    return type(name) == "string" and name ~= "" and name or nil
end

-- Eigener Wurf (UNIT_SPELLCAST_SUCCEEDED „player“): merken, wenn er eine kurze, nicht schädliche Aura legen kann
-- → true (gemerkt bzw. gesperrt) | false
function C.OnOwnCast(spellID)
    if not C.On() then return false end
    local now = Clock()
    for i = #loose, 1, -1 do
        if loose[i].expires <= now then table.remove(loose, i) end
    end
    if Core.IsSecret(spellID) then
        unknownUntil = math.max(unknownUntil, now + MaxDuration())
        return true
    end
    local spell = Core.Num(spellID)
    local O = OC()
    local seconds = spell and O and type(O.Duration) == "function" and O.Duration(spell) or nil
    if not seconds or seconds > MaxDuration() then return false end
    local K = Core.SpellKinds
    local family = K and type(K.FromClient) == "function" and K.FromClient(spell) or nil
    if family == "harm" then return false end
    loose[#loose + 1] = { name = SpellText(spell), spell = spell, at = now, expires = now + seconds }
    return true
end

-- Kam dieser Wurf über ezHeals Klick (dann ist er gezählt und steht in den Einträgen)?
local function ViaClick(cast)
    local O = OC()
    if not O then return false end
    local done = {}
    for _, unit in pairs(units) do
        if not done[unit] then
            done[unit] = true
            for _, entry in ipairs(O.ForUnit(unit, ADDON)) do
                if (entry.spell == cast.spell or (cast.name and entry.name == cast.name))
                    and math.abs((entry.at or -1) - cast.at) < 0.05 then return true end
            end
        end
    end
    return false
end

-- Nur für Prüfungen: gemerkte Würfe ohne Ziel und den gesperrten Stand vergessen
function C.ForgetLoose() loose, unknownUntil = {}, 0 end

local function Short(aura)
    local d = Core.Num(aura.duration)
    return d ~= nil and d > 0 and d <= MaxDuration()
end

-- Eigene kurze hilfreiche Auren am Mitglied offen lesen (dieselbe Auswahl wie die HoT-Reihe) und merken.
-- → Liste | nil (gesperrt oder unlesbar: außerhalb des Kampfes vergessen, im Kampf bleibt der letzte Stand)
function C.Snapshot(unit)
    local A = Core.Auras
    if Core.IsSecret(unit) or type(unit) ~= "string" or not (A and type(A.Scan) == "function") then return nil end
    local list, secret, _, unread = A.Scan(unit, "HELPFUL|PLAYER")
    local locked = Core.AurasLocked ~= nil and Core.AurasLocked() == true
    if locked or type(list) ~= "table" or (Core.Num(secret) or 0) > 0 or (Core.Num(unread) or 0) > 0 then
        if not (locked or Core.InCombat()) then seen[unit] = nil end
        return nil
    end
    local out = {}
    for _, aura in ipairs(list) do
        if type(aura) == "table" and Short(aura) then
            local spell = Core.Num(aura.spellId)
            -- wie Core.OwnCasts.Reconcile: unter dem Namen der Aura und dem des Zaubers
            local byId = spell and Core.Spells and type(Core.Spells.Name) == "function" and Core.Spells.Name(spell) or nil
            out[#out + 1] = { name = aura.name, byId = type(byId) == "string" and byId or nil, spell = spell,
                expires = Core.Num(aura.expires) }
        end
    end
    seen[unit] = out
    return out
end

-- Alle bekannten Mitglieder offen lesen (Kampfbeginn, UNIT_AURA außerhalb des Kampfes)
function C.SnapshotAll()
    if not (C.On() and ns.Enabled("hots")) then return end
    local done = {}
    for _, unit in pairs(units) do
        if not done[unit] then
            done[unit] = true
            C.Snapshot(unit)
        end
    end
end

-- Steht diese Einheit an einem bekannten Rahmen?
function C.Known(unit)
    if Core.IsSecret(unit) or type(unit) ~= "string" then return false end
    for _, known in pairs(units) do
        if known == unit then return true end
    end
    return false
end

-- Kampfbeginn: merken, ob die Auren schon gesperrt waren und wie viele Mitglieder offen gelesen sind (Prüfschritt)
function C.NotePull()
    local read = 0
    for _ in pairs(seen) do read = read + 1 end
    C.pull = { locked = Core.AurasLocked ~= nil and Core.AurasLocked() == true, read = read, at = Clock() }
    return C.pull
end

-- Prüfschritt „/ez debug pruefe gezaehltreihe“ (Diagnose deutsch)
function C.RunCheck(out)
    local now = Clock()
    out("gezählte HoTs (Schalter)", C.On())
    out("HoT-Reihe (Schalter)", ns.Enabled("hots"))
    if C.pull then
        out("letzter Kampfbeginn: Auren schon gesperrt", C.pull.locked, false)
        out("letzter Kampfbeginn: offen gelesene Mitglieder", C.pull.read)
    else
        out("letzter Kampfbeginn", "noch keiner seit /reload")
    end
    out("im Kampf", Core.InCombat())
    local alive = 0
    for _, cast in ipairs(loose) do if cast.expires > now then alive = alive + 1 end end
    out("Würfe ohne Ziel laufen", alive)
    for _, cast in ipairs(loose) do
        if cast.expires > now then
            out("  " .. tostring(cast.name or cast.spell), ("noch %s%s"):format(Core.Seconds(math.ceil(cast.expires - now)),
                ViaClick(cast) and " (per Klick gezählt)" or ""))
        end
    end
    out("gesperrter Zauber: übrige Auren unbekannt", unknownUntil > now)
    local done = {}
    for frame, unit in pairs(units) do
        if not done[unit] then
            done[unit] = true
            local list = seen[unit]
            local others = C.Others(unit)
            out(unit, ("%s offen gelesen, übrige %s, abgedeckt %s"):format(type(list) == "table" and #list or "nichts",
                tostring(others), tostring(C.Covered(frame, unit, math.max(1, #C.Entries(unit))))))
        end
    end
end

if Core.Debug and Core.Debug.AddCheck then
    Core.Debug.AddCheck("gezaehltreihe", {
        owner = ADDON, combat = true,
        title = "Gezähltes HoT-Symbol neben der HoT-Reihe: Stand vom Kampfbeginn, Würfe ohne Ziel, je Mitglied abgedeckt?",
        run = function(out) C.RunCheck(out) end,
    })
end

-- Wie viele deiner übrigen kurzen Auren (nicht gezählt) liegen auf dem Mitglied? → Zahl | nil (unbekannt)
function C.Others(unit, entries)
    local list
    local now, fight = Clock(), Core.InCombat()
    if fight then
        if unknownUntil > now then return nil end
        list = seen[unit]
    else
        list = C.Snapshot(unit)
    end
    if type(list) ~= "table" then return nil end
    local counted = {}
    for _, entry in ipairs(entries or C.Entries(unit)) do
        if entry.name then counted[entry.name] = true end
        if entry.spell then counted[entry.spell] = true end
    end
    local names, n = {}, 0
    -- je Name höchstens eine übrige Aura (eine im Kampf erneuerte Aura vom Kampfbeginn liegt nur einmal)
    local function Take(a, b, c)
        if (a and names[a]) or (b and names[b]) or (c and names[c]) then return false end
        if a then names[a] = true end
        if b then names[b] = true end
        if c then names[c] = true end
        return true
    end
    for _, aura in ipairs(list) do
        local mine = (aura.name and counted[aura.name]) or (aura.byId and counted[aura.byId])
            or (aura.spell and counted[aura.spell])
        if not mine and (aura.expires == nil or aura.expires > now) and Take(aura.name, aura.byId, aura.spell) then
            n = n + 1
        end
    end
    -- im Kampf: eigene Würfe ohne bekanntes Ziel, solange sie laufen könnten
    if fight then
        for _, cast in ipairs(loose) do
            local mine = (cast.name and counted[cast.name]) or counted[cast.spell]
            if not mine and cast.expires > now and not ViaClick(cast) and Take(cast.name, nil, cast.spell) then
                n = n + 1
            end
        end
    end
    return n
end

function C.Covered(frame, unit, count, entries)
    if Core.IsSecret(unit) or type(unit) ~= "string" then return false end
    local H = ns.HoTs
    local row = H and type(H.Row) == "function" and H.Row(frame) or nil
    if type(row) ~= "table" or type(row.Showing) ~= "function" then return false end
    if ns.Enabled("hots") and type(row.Pending) == "function" and (row:Pending() or 0) > 0 then return false end
    local shown = row:Showing(H.GROUP)
    if Core.IsSecret(shown) or shown ~= unit then return false end
    local room = ns.Dispel and type(ns.Dispel.HotsMax) == "function" and ns.Dispel.HotsMax(row) or H.MAX
    local others = C.Others(unit, entries)
    if not others then return false end
    return (count or 1) + others <= room
end

-- Was am Rahmen als gezähltes Symbol steht: die laufenden Einträge, außer die HoT-Reihe zeigt sie schon (C.Covered)
function C.Visible(frame)
    local list = C.Entries(units[frame])
    if #list > 0 and C.Covered(frame, units[frame], #list, list) then return {} end
    return list
end

-- Symbole eines Rahmens neu zeichnen. Außerhalb des Kampfes: leer → Teil aus, sonst an (wenn Platz). Im Kampf nur
-- Symbole und Zahlen.
function C.Paint(frame)
    local part = Part(frame, C.On() and not Core.InCombat())
    if not (part and part.icons) then return 0 end
    local list = C.On() and C.Visible(frame) or {}
    local _, h = Size(frame)
    local now = Clock()
    for i, icon in ipairs(part.icons) do
        local entry = list[i]
        -- Größe und Lage nur außerhalb des Kampfes (im Kampf bleibt die Lage vom letzten Setzen)
        if not Core.InCombat() then
            icon.tex:SetSize(h, h)
            icon.tex:ClearAllPoints()
            icon.tex:SetPoint("RIGHT", part, "RIGHT", -(i - 1) * (h + 1), 0)
        end
        if entry then
            icon.tex:SetTexture(Core.Spells.Icon(entry.spell))
            icon.tex:Show()
            icon.text:SetText(Seconds(entry.expires - now))
        else
            icon.tex:Hide()
            icon.text:SetText("")
        end
    end
    if not Core.InCombat() then
        part:SetShown(C.On() and #list > 0 and Fits(frame))
    end
    return #list
end

function C.PaintAll()
    local n = 0
    for frame in pairs(units) do n = n + C.Paint(frame) end
    -- der letzte eigene Eintrag ist eben abgelaufen (das meldet kein OnChange): Takt anhalten, eben neu gezeichnet
    if ticker and ticker:Running() then ticker:Update() end
    return n
end

-- Nur für Prüfungen: läuft der Takt?
function C.Ticking() return ticker ~= nil and ticker:Running() end

-- Kampfbeginn (vor der Sperre): Teile mit Platz zeigen, damit ein HoT im Kampf erscheinen kann
function C.OnCombatStart()
    if not C.On() then return end
    for frame in pairs(units) do
        local part = Part(frame, false)
        if part and Fits(frame) then part:Show() end
    end
end

-- Takt nur, solange ein eigener Eintrag noch läuft (Einträge anderer Module und abgelaufene halten ihn nicht)
local function TickActive()
    local O = OC()
    return C.On() and O ~= nil and O.Active(ADDON) > 0
end

local function UpdateTicker()
    if not ticker then ticker = ns.Ticker(C.TICK, C.PaintAll, TickActive, "Counted.Tick") end
    ticker:Update()
end

-- Rahmen bekannt bzw. neu belegt (aus HoTs.lua, Core.GroupFrames.Watch)
function C.Frame(frame, unit)
    if type(frame) ~= "table" then return end
    units[frame] = (not Core.IsSecret(unit) and type(unit) == "string") and unit or nil
    if not C.On() then
        C.Paint(frame)
        return
    end
    Hook(frame)
    C.Paint(frame)
end

function C.Remove(frame)
    units[frame] = nil
    local part = Part(frame, false)
    if part and not Core.InCombat() then part:Hide() end
end

-- Offen gelesen ersetzt gezählt (nur außerhalb des Kampfes, nur ganz lesbare Auren)
function C.Reconcile(unit)
    local O, A = OC(), Core.Auras
    if not (O and A and type(A.Scan) == "function") or Core.InCombat() then return false end
    if Core.IsSecret(unit) or type(unit) ~= "string" or #O.ForUnit(unit, ADDON) == 0 then return false end
    local list, secret, _, unread = A.Scan(unit, "HELPFUL|PLAYER")
    if type(list) ~= "table" or (secret or 0) > 0 or (unread or 0) > 0 then return false end
    O.Reconcile(unit, list, ADDON)
    return true
end

function C.Apply()
    C.Reserve()
    local O = OC()
    if C.On() and O and type(O.Watch) == "function" then O.Watch() end   -- SENT vor dem ersten Klick hören
    local G = GF()
    if G and type(G.Relayout) == "function" and not Core.InCombat() then Core.Try(ADDON, "Counted.Relayout", G.Relayout) end
    if ns.HoTs then ns.HoTs.Apply() end
    for frame, unit in pairs(units) do C.Frame(frame, unit) end
    UpdateTicker()
end

---------------------------------------------------------------------------
-- Tooltip des Rahmens: Restzeit je gezähltem HoT mit Quelle
---------------------------------------------------------------------------

function C.Lines(unit)
    local lines = {}
    local now = Clock()
    for _, entry in ipairs(C.Entries(unit)) do
        local rest = Core.Seconds(math.max(1, math.ceil(entry.expires - now)))
        lines[#lines + 1] = { name = entry.name, left = L.COUNTED_LEFT:format(rest),
            counted = entry.counted }
    end
    return lines
end

function C.AddSection(tooltip)
    if not C.On() or not ns.Legend then return end
    local unit = ns.Legend.FrameUnit(tooltip)
    if not unit then return end
    local lines = C.Lines(unit)
    if #lines == 0 then return end
    Core.Tooltip.Gap(tooltip)
    Core.TipLine(tooltip, L.COUNTED_HEAD, "normal")
    for _, line in ipairs(lines) do
        Core.TipDoubleLine(tooltip, line.name, line.left .. " (" .. (line.counted and L.COUNTED_COUNTED or L.COUNTED_READ) .. ")",
            "highlight", line.counted and "hint" or "highlight")
    end
    Core.TipLine(tooltip, L.COUNTED_SOURCE, "hint", true)
end

if Core.Tooltip and Core.Tooltip.AddUnitSection then
    Core.Tooltip.AddUnitSection(C.TOOLTIP_KEY, C.TOOLTIP_ORDER, function(tooltip) C.AddSection(tooltip) end, ADDON)
end

function C.StatusLine()
    local O = OC()
    local n, seen = 0, {}
    for _, unit in pairs(units) do
        for _, entry in ipairs(C.Entries(unit)) do
            if not seen[entry] then   -- ein Mitglied kann an zwei Rahmen stehen (Gruppe und Schlachtzug)
                seen[entry] = true
                n = n + 1
            end
        end
    end
    return L.STATUS_COUNTED:format(C.On() and L.ON or L.OFF, O and n or 0)
end

---------------------------------------------------------------------------
-- Ereignisse
---------------------------------------------------------------------------

ns.OnReady(function()
    ns.Try("Gezählte HoTs", C.Apply)
    local O = OC()
    if O then
        O.OnChange(function()
            UpdateTicker()
            if C.On() then C.PaintAll() end
        end)
    end
    ns.On("PLAYER_REGEN_DISABLED", function()
        ns.Try("Gezählte HoTs", C.SnapshotAll)   -- letzter offener Stand für die Prüfung „Reihe voll?“ im Kampf
        ns.Try("Gezählte HoTs", C.NotePull)
        ns.Try("Gezählte HoTs", C.OnCombatStart)
    end)
    -- eigene Würfe ohne bekanntes Ziel (per Taste, Ziel, Mausziel) für die Prüfung „Reihe voll?“ im Kampf
    ns.OnUnit("UNIT_SPELLCAST_SUCCEEDED", { "player" }, function(_, unit, _, spellID)
        if Core.IsSecret(unit) or unit == "player" then ns.Try("Gezählte HoTs", C.OnOwnCast, spellID) end
    end)
    ns.On("PLAYER_REGEN_ENABLED", function()
        if not C.On() then return end
        for _, unit in pairs(units) do C.Reconcile(unit) end
        C.PaintAll()
    end)
    local throttled = ns.Throttle(function()
        if not C.On() or Core.InCombat() then return end
        for _, unit in pairs(units) do C.Reconcile(unit) end
        C.SnapshotAll()
        C.PaintAll()
    end, 0.5)
    ns.OnUnit("UNIT_AURA", O and O.GROUP_UNITS or { "player" }, function(_, unit)
        if C.On() and not Core.IsSecret(unit) and not Core.InCombat() then
            -- dieses Mitglied sofort offen lesen (nicht erst nach der Drossel: eine Aura kurz vor dem Pull)
            if ns.Enabled("hots") and C.Known(unit) then ns.Try("Gezählte HoTs", C.Snapshot, unit) end
            throttled()
        end
    end)
end)
ns.OnSettingChanged(function(key)
    if key == "hotsCounted" then ns.Try("Gezählte HoTs", C.Apply) end
end)
