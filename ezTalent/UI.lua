local ADDON, ns = ...
local Core = ezCore
local L = ns.L
local Traits = ns.Traits
local Templates = ns.Templates
local Effects = ns.Effects
local Plan = ns.Plan
local Advice = ns.Advice

--[[
    Seitenreiter und Seitenteile an Blizzards Fenstern (Leitlinie 1: keine freien Fenster).

      Talente     PlayerSpellsFrame.TalentsFrame (Blizzard_PlayerSpells, Camelot-Fassung) – Reiter rechts am Talentfenster,
                  Seitenteil daneben; beides Kinder des Talentfensters, sichtbar nur mit ihm
      Vermächtnis LegacySystemFrame.TreePage (Blizzard_LegacySystem, nur Spieltyp camelot) – dieselben Reiter und
                  Seitenteile, Konfiguration und Baum liest ezTalent aus TreePage.LegacyTreeTraitPanel

    Reiter über ezCores Seitenreiter-Stapel (Core.CreateSideTab, eigener Stapel am Talent- bzw. Vermächtnisrahmen):
    „Vorlagen“ (order 10) und „Auswirkungen“ (order 20) an beiden Fenstern, am Talentfenster dazu „Twinks“ (order 30,
    TL-12). Ein Klick öffnet das Seitenteil, ein zweiter schließt es; es ist immer nur eines offen.

    Seitenteil „Vorlagen“ (Ablauf nach dem Spieltest vom 14.11.2026): Die Liste zeigt „Aktuelle Verteilung“, die
    eigenen Vorlagen und die Vorauswahl der Klasse. Ein Klick lädt den Eintrag als Vorschau in Blizzards Baum
    (Plan.lua) – kopiert oder gesetzt wird dabei nichts. Darunter die Knöpfe in der Reihenfolge des Ablaufs:
    „Übernehmen“ (Punkte der Vorschau gestaffelt setzen), „Anpassen“ (Planen an/aus), „Speichern“ (Vorschau bzw.
    aktuelle Verteilung als Vorlage ablegen), dann Teilen, Einfügen, Twinks, Umbenennen, Löschen und „Zurücksetzen
    und übernehmen“.

    Taint: Blizzards Rahmen werden nur gelesen (GetConfigID, GetTalentTreeID, IsLocked, GetTalentButtonByNodeID, Größe
    und Lage); eigene Rahmen hängen als Kinder daran; hooksecurefunc nur auf SetTalentTreeID der Instanz, HookScript
    auf OnShow/OnHide des Elternrahmens, Blizzards Rückruf „TalentFrameBase.ButtonsUpdated“ nur über
    EventRegistry:RegisterCallback. Bestätigt wird mit Blizzards Knopf.

    Lage (Forever-Quelle, Zweig forever):
      - Das Vermächtnis-Fenster hat rechts drei eigene Reiter (Blizzard_LegacySystem.xml: LegacyRewardTrackTab bei
        TOPLEFT → TOPRIGHT y −60, darunter LegacyChallengeTab und LegacyTreeTab mit je −2 Abstand; Vorlage
        LargeSideTabButtonTemplate, Größe aus dem Atlas „common-sidetab“, unter Camelot breiter). ezTalents Stapel
        beginnt deshalb darunter, die Breite liest UI.TabsBelow zur Laufzeit.
      - Das Talentfenster ist 1218 breit (TalentsFrame 1212) und steht mittig (Camelot/Blizzard_PlayerSpellsFrame.xml
        talentsWidth, AreaAttributeForTab: "center"). Das Seitenteil dockt außen rechts an (Spieltest 14.11.2026:
        innen verdeckte es den dritten Baum). UI.Place nimmt die Breite, die rechts frei ist (UI.PANEL_MIN bis
        UI.PANEL_WIDTH), und prüft das bei jedem Zeigen. Nur wenn nicht einmal die Mindestbreite passt, liegt es als
        letzter Ausweg innen rechts über dem Baum – zwischen Blizzards Kopf und Fußleiste –, sagt das im Kopf und
        klappt nie von selbst auf.
        Wie viel Platz der Nutzer hat, ist NICHT belegt (Gegenprüfung 14.11.2026). Rechnung für 16:9: Außen passt
        es, wenn rechts mindestens 280 Punkte frei sind (240 + Reiter 36 + Rand 4) – also ab einer Bildschirmbreite
        von 1772 Punkten (effektive UI-Skala bis etwa 0,77; bei 1920 Punkten sind es 314 statt der Wunschbreite). Ist
        UIParent 768 Punkte hoch (Skala 1,0; rund 1365 breit), bleiben rechts nur rund 77 Punkte: Dann liegt das
        Seitenteil weiter innen, und auch ein nach links gerücktes Fenster reichte nicht (1212 + 280 > 1365).
        Seit TL-13 (Entscheidungsfrage 5, Empfehlung umgesetzt, Antwort offen) macht ezTalent dann Platz: Blizzards
        Fenster rückt nach links und wird, wo das nicht reicht, verkleinert – nur solange ein Seitenteil offen ist,
        nie im Kampf, abschaltbar (UI.MakeRoom, UI.GiveRoom). Innen liegt es nur noch, wenn auch das nicht geht.
      - Der Reiter „Vorlagen“ klappt das Seitenteil auf und zu (Leitlinie 3; bis zum Spielbefund vom 19.11.2026 stand
        dafür zusätzlich ein Knopf „Vorlagen »“ neben Blizzards Suchfeld); ob es offen war, merkt sich ezTalent
        (ezTalentDB.ui.open) und stellt es beim ersten Öffnen des Fensters wieder her – am Talentfenster ab Werk offen.
      - Blizzard_PlayerSpells lädt erst bei Bedarf (TOC: LoadOnDemand); ezTalent hängt sich über
        ns.WhenAddOnLoaded an, sobald es geladen ist – auch beim ersten Öffnen mit der Taste.
]]

local UI = {}
ns.UI = UI
UI.hosts = {}

-- Ein Seitenteil zeichnen – als Zeichenlauf (Advice.Pass, 20.12.2026): Gelesenes am Baum gilt bis zum Ende des Laufs,
-- Suchen laufen danach in Scheiben über mehrere Bilder („wird berechnet …“), statt das Zeitlimit zu reißen.
local function RenderPanel(panel)
    Advice.Pass(ns.Try, "UI", panel.Render, panel)
end
UI.RenderPanel = RenderPanel
UI.PANEL_WIDTH = Core.PANEL_SIZE.width   -- Wunschbreite aller Seitenteile – Vorlagen, Empfehlung, Auswirkungen, Twinks gleich (Spieltest
                           -- 21.11.2026: „fenster und design … vereinheitlichen … etwas breiter aber schmaler als
                           -- auswirkungen“, Wahl „Alle 460“: ab 460 stehen in „Auswirkungen“ Wert und Unterschied in einer
                           -- Zeile; vorher 360, „Auswirkungen“ 480). Nur, wo rechts so viel Platz ist, sonst schmaler bis
                           -- UI.PANEL_MIN.
UI.PANEL_MIN = Core.PANEL_SIZE.min       -- schmaler wird es nicht (dann zwei statt drei Knöpfe je Reihe)
UI.COL_WIDTH = 112         -- Breite einer Wertspalte (UI.Fill, line.cols), schmaler nach Platz bis UI.COL_MIN
UI.COL_MIN = 56            -- schmaler nicht: dann stehen die Spalten unter dem Namen (UI.ColumnLayout)
UI.COL_JOIN = 100          -- ab dieser Spaltenbreite Wert und Unterschied in einer Zeile, sonst untereinander
UI.NAME_MIN = 110          -- so viel bleibt mindestens für den Namen links der Spalten
UI.CELL_PAD = 6            -- Abstand der letzten Spalte zum rechten Rand (die Liste schneidet 4 Punkte vor ihrem Inhalt ab)
UI.SCREEN_MARGIN = Core.PANEL_SIZE.margin   -- Luft zum Bildschirmrand
UI.BUTTON_COLUMNS_AT = 300 -- ab dieser Breite drei Knöpfe je Reihe
UI.ROW_GAP = 2
UI.TIP_NAMES = 4           -- so viele nicht gefundene Talente nennt der Tooltip, dann „und n weitere“
UI.TAB_WIDTH = 32          -- ezCores Seitenreiter (Core.BuildSideTab, 32 × 32)
UI.TAB_SPACE = 4           -- Abstand Reiter → Seitenteil
UI.STACK_SPACE = 12        -- Abstand Blizzards letzter Reiter → erster eigener (wie in ezCores Stapel: 44 − 32)
UI.LEGACY_TAB_TOP = -60    -- Blizzard_LegacySystem.xml: erster Reiter bei TOPLEFT → TOPRIGHT y −60
UI.LEGACY_TAB_GAP = 2      -- … die folgenden je 2 darunter
UI.INSET = { top = 60, bottom = 40, right = 4 }   -- innen angedockt: Kopf und Fußleiste von Blizzard bleiben frei
UI.PANEL_LEVEL = 1500      -- über dem Elternrahmen: Talentfenster 100 → 1600, über Blizzards Kopf (1010), unter der Suchvorschau (2000)

-- Ton je Zustand in „Auswirkungen“ (ns.TONES in Core.lua; Design-System 2.5, Welle 22)
local STATE_TONE = { new = "good", removed = "bad", changed = "gold" }

-- Rundgang (Tour.lua lädt nach dieser Datei): bei jedem Wechsel dessen, was zu sehen ist, die nächste Erklärblase
-- vormerken – Öffnen und Schließen des Fensters, Auf- und Zuklappen eines Seitenteils, Reiter an/aus.
local function TourSoon(host)
    if ns.Tour then ns.Try("Tour", ns.Tour.Soon, host) end
end

---------------------------------------------------------------------------
-- Kontext eines Fensters: welche Konfiguration, welcher Baum, welcher Scope?
---------------------------------------------------------------------------

local function Read(frame, method)
    if type(frame) ~= "table" or type(frame[method]) ~= "function" then return nil end
    return Core.Call(frame[method], frame)
end

function UI.Context(host)
    if not host then return nil end
    local frame = host.source()
    local configID = Core.Num(Read(frame, "GetConfigID"))
    local treeID = Core.Num(Read(frame, "GetTalentTreeID"))
    local ctx = { kind = host.kind }
    if host.kind == "class" then
        configID = configID or Traits.ClassConfigID()
        treeID = treeID or Traits.TreeOfConfig(configID)
        ctx.scope = Templates.ClassScope()
        ctx.inspecting = Read(frame, "IsInspecting") == true      -- Baum eines betrachteten Spielers
        ctx.locked = Read(frame, "IsLocked") == true or ctx.inspecting
        -- Baum der inaktiven Spezialisierung (Nr. 29): gesperrt, eigener Baum, aber nicht die aktive Konfiguration
        local active = Traits.ClassConfigID()
        ctx.inactive = ctx.locked and not ctx.inspecting and configID ~= nil and active ~= nil and configID ~= active
    else
        if not treeID then
            local first = Traits.LegacyTrees()[1]
            treeID = first and first.treeID
        end
        configID = configID or Traits.LegacyConfigID(treeID)
        ctx.scope = Templates.LegacyScope(treeID)
        ctx.legacyKey = Traits.LegacyKey(treeID)
    end
    ctx.configID, ctx.treeID = configID, treeID
    -- Blizzards „Übernehmen“ läuft gerade (Zauber mit Wirkzeit): Übernehmen, Zurücksetzen und Vormerkung warten (T7-NT1)
    ctx.committing = Traits.Committing(frame)
    return ctx
end

---------------------------------------------------------------------------
-- Bausteine
---------------------------------------------------------------------------

-- tipLeft = true: Tooltip links neben dem Knopf (Knöpfe im Seitenteil stehen am rechten Bildschirmrand)
-- Gesperrt zeigt der Knopf seinen Tooltip weiter (ezCores Toolbar.ShowTipWhileDisabled, Gesamtreview T9-7), darunter
-- den Grund in der Rolle „bad“: button.whyDisabled = Text oder fn() → Text.
local function DisabledReason(button)
    if button:IsEnabled() then return nil end
    local why = button.whyDisabled
    if type(why) == "function" then why = why() end
    return type(why) == "string" and why ~= "" and why or nil
end
UI.DisabledReason = DisabledReason

local function Button(parent, text, tip, onClick, width, tipLeft)
    local button = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    button:SetSize(width or 92, Core.PANEL_BUTTONS.height)
    button:SetText(text)
    Core.Toolbar.ShowTipWhileDisabled(button)
    button:SetScript("OnClick", function(self) ns.Try("UI", onClick, self) end)
    button:SetScript("OnEnter", function(self)
        local body, why = tip, DisabledReason(self)
        if why then body = (body and (body .. "\n\n") or "") .. ns.Tone("bad", why) end
        if tipLeft then UI.ShowRowTip(self, text, body) else Core.ShowTip(self, text, body) end
    end)
    button:SetScript("OnLeave", GameTooltip_Hide)
    return button
end

local function CreateScroll(parent)
    local ok, scroll = pcall(CreateFrame, "ScrollFrame", nil, parent, "ScrollFrameTemplate")
    if not (ok and scroll) then scroll = CreateFrame("ScrollFrame", nil, parent, "UIPanelScrollFrameTemplate") end
    local bar = scroll.ScrollBar
    if type(bar) == "table" and bar.SetHideIfUnscrollable then bar:SetHideIfUnscrollable(true) end
    scroll.content = CreateFrame("Frame", nil, scroll)
    scroll.content:SetSize(UI.PANEL_WIDTH - 40, 1)
    scroll:SetScrollChild(scroll.content)
    scroll.rows, scroll.used = {}, 0
    return scroll
end

-- Zeilen schreiben: lines = { { text, sub, font, subFont, indent, gap, onClick, tip, tipTitle, selected, cols } }
-- cols (freiwillig): Werte in Spalten rechts neben text, rechtsbündig, alle gleich breit (UI.ColumnWidth) – eine Tabelle
-- wie „Charakterwerte“ (Spielbefund 20.11.2026: „jetzt » mit | mit“ in einer Zeile brach mitten in den Zahlen um).
-- Je Eintrag eine Hauptzeile (text, Name) und höchstens eine Unterzeile (sub: Zweck · Verteilung · Zustand) – Spieltest
-- 15.11.2026: Einträge brachen mitten in der Zeile um, Unterzeilen standen in mehreren Farben und Größen durcheinander.
-- Schriften nur aus Blizzards Schrift-Objekten (UI.FONTS); beide Texte brechen an Wortgrenzen um, nichts wird gekürzt.
-- Maße und Schriften der Liste kommen aus ezCore (Core.PANEL_LIST, ein Ort für alle Seitenteile – ezTalent, ezCraft,
-- ezAuction; Auftrag des Nutzers vom 21.11.2026 „gleiches design und formatierung“, Entscheidung „Ja, umstellen“). Die
-- Namen UI.FONTS, UI.ENTRY_GAP usw. bleiben als Verweise darauf; nur der Kopf (headTitle, head) ist ezTalents eigen.
local LOOK = Core.PANEL_LIST
UI.FONTS = { row = LOOK.fonts.entry, sub = LOOK.fonts.sub, section = LOOK.fonts.section,
    note = LOOK.fonts.detail, headTitle = "GameFontNormal", head = "GameFontHighlight" }
UI.SUB_GAP = 1           -- Abstand Hauptzeile → Unterzeile
UI.ENTRY_GAP = LOOK.entryGap        -- Abstand zwischen zwei Einträgen
UI.SECTION_GAP = LOOK.sectionGap    -- Luft über einer Überschrift („Eigene Vorlagen“, „Vorauswahl“)
UI.ENTRY_INDENT, UI.DETAIL_INDENT = LOOK.entryIndent, LOOK.detailIndent   -- Eintrag bzw. aufgeklappte Einzelheiten
-- eine Stufe unter den Einzelheiten (Quellen einer Vorauswahl, Zeilen der wichtigsten Änderungen): 14 + 6. Entscheidung
-- des Nutzers vom 21.11.2026 („Ja, angleichen“): vorher eigene 12/18/20, Einzelheiten standen in Auswirkungen und
-- Empfehlung 12 statt 14 eingerückt.
UI.DEEP_INDENT = UI.DETAIL_INDENT + UI.ENTRY_INDENT
UI.LINE_HEIGHT = { GameFontHighlight = 14, GameFontNormal = 14, GameFontHighlightSmall = 12, GameFontDisableSmall = 12,
    GameFontNormalSmall = 12 }   -- Ersatz, wenn der Client (noch) keine Texthöhe nennt

local function TextHeight(fontString, font)
    local h = Core.Num(Read(fontString, "GetStringHeight"))
    if h and h > 0 then return h end
    return UI.LINE_HEIGHT[font or ""] or 12
end

local function Row(scroll, index)
    local row = scroll.rows[index]
    if row then return row end
    row = CreateFrame("Button", nil, scroll.content)
    row.text = row:CreateFontString(nil, "ARTWORK", UI.FONTS.row)
    row.text:SetJustifyH("LEFT")
    row.text:SetJustifyV("TOP")
    Core.Call(row.text.SetWordWrap, row.text, true)
    -- beide Anker oben: die Breite steht fest, die Höhe folgt dem umbrochenen Text
    row.text:SetPoint("TOPLEFT", row, "TOPLEFT", 0, -1)
    row.text:SetPoint("TOPRIGHT", row, "TOPRIGHT", -2, -1)
    -- Unterzeile direkt unter der Hauptzeile (gleiche Breite)
    row.sub = row:CreateFontString(nil, "ARTWORK", UI.FONTS.sub)
    row.sub:SetJustifyH("LEFT")
    row.sub:SetJustifyV("TOP")
    Core.Call(row.sub.SetWordWrap, row.sub, true)
    row.sub:SetPoint("TOPLEFT", row.text, "BOTTOMLEFT", 0, -UI.SUB_GAP)
    row.sub:SetPoint("TOPRIGHT", row.text, "BOTTOMRIGHT", 0, -UI.SUB_GAP)
    row.highlight = row:CreateTexture(nil, "HIGHLIGHT")
    row.highlight:SetAllPoints(row)
    row.highlight:SetColorTexture(1, 1, 1, 0.08)
    row.selected = row:CreateTexture(nil, "BACKGROUND")
    row.selected:SetAllPoints(row)
    row.selected:SetColorTexture(1, 0.82, 0, LOOK.selectAlpha)
    row:SetScript("OnEnter", function(self)
        if self.tip and self.tipWide then UI.ShowWideRowTip(self, self.tipTitle or "", self.tip)
        elseif self.tip then UI.ShowRowTip(self, self.tipTitle or "", self.tip) end
    end)
    row:SetScript("OnLeave", GameTooltip_Hide)
    row:SetScript("OnClick", function(self) if self.onClick then ns.Try("UI", self.onClick, self) end end)
    row.cells = {}
    scroll.rows[index] = row
    return row
end

-- Tooltip einer Listenzeile bzw. eines Knopfs im Seitenteil. Spieltest 14.11.2026: rechts daneben (ANCHOR_RIGHT) lief
-- der Tooltip mit den Quellen bis an den Bildschirmrand. Weiterleitung auf ezCores Core.ShowTip ohne Anker (TL-23):
-- Core.TipAnchor wählt die Seite nach dem Platz – links, wenn der Besitzer in der rechten Bildschirmhälfte steht –,
-- und der Text bricht um. Vorher stand der Tooltip hier immer links (eigene Fassung, solange ezCore das nicht konnte).
function UI.ShowRowTip(owner, title, body)
    if body == "" then body = nil end
    return Core.ShowTip(owner, title, body)
end

-- Lange Beschreibung einer Vorlage (Spielbefund des Nutzers vom 19.11.2026, Bild 38: „das fenster der beschreibung eines
-- presets sollte breiter sein und es fehlen abstände zwischen den texten“): ezCores breiter Tooltip, jede Zeile des
-- Texts ein Abschnitt mit Leerzeile dazwischen (Core.ShowWideTip).
function UI.ShowWideRowTip(owner, title, body)
    if body == "" then body = nil end
    if not Core.ShowWideTip then return UI.ShowRowTip(owner, title, body) end
    return Core.ShowWideTip(owner, title, body)
end

-- Höhe einer Zeile aus den Höhen von Haupt- und Unterzeile (rein gerechnet, für Fill und die Prüfung der Geometrie).
function UI.RowHeight(textH, subH)
    local h = (textH or 0) + 4
    if subH and subH > 0 then h = h + UI.SUB_GAP + subH end
    return math.max(14, h)
end

-- Lage der Wertspalten für eine Liste der Breite width (Inhalt, einmal je Fill – alle Zeilen gleiche Kanten): Breite
-- je Spalte bis UI.COL_WIDTH, der Name behält UI.NAME_MIN. Passt das nicht (Spalte schmaler als UI.COL_MIN; Review
-- 20.11.2026: bei 240 blieben dem Namen 24 Punkte), stehen die Spalten unter dem Namen über die ganze Breite (stacked).
-- join: Wert und Unterschied in einer Zeile (" ") oder untereinander (Zeilenumbruch) – sonst bräche
-- „12,34 % (+1,25 %)“ irgendwo um. → colW, stacked, join
function UI.ColumnLayout(width, count)
    if count <= 0 then return 0, false, " " end
    width = width or 0
    local colW = math.min(UI.COL_WIDTH, math.floor((width - UI.NAME_MIN - UI.CELL_PAD) / count))
    local stacked = colW < UI.COL_MIN
    if stacked then colW = math.floor((width - 12 - UI.CELL_PAD) / count) end
    return colW, stacked, colW >= UI.COL_JOIN and " " or "\n"
end

function UI.ColumnWidth(width, count)
    return (UI.ColumnLayout(width, count))
end

-- Text einer Zelle: Text, oder { Wert, Zusatz } (Zusatz = Unterschied, je nach Breite daneben oder darunter)
function UI.CellText(cell, join)
    if type(cell) == "table" then
        if cell[2] == nil or cell[2] == "" then return cell[1] or "" end
        return (cell[1] or "") .. join .. cell[2]
    end
    return cell or ""
end

local function Cell(row, k)
    local cell = row.cells[k]
    if cell then return cell end
    cell = row:CreateFontString(nil, "ARTWORK", UI.FONTS.row)
    cell:SetJustifyH("RIGHT")
    cell:SetJustifyV("TOP")
    Core.Call(cell.SetWordWrap, cell, true)
    row.cells[k] = cell
    return cell
end

-- Spalten einer Zeile setzen: Name links bis vor die Spalten, die Spalten von rechts; bei stacked der Name über die
-- ganze Breite und die Spalten darunter. width: Breite des Listeninhalts (nicht der Zeile – gleiche Kanten trotz
-- Einzug). → größte Höhe der Spalten, stacked
local function FillCells(row, line, font, width)
    local cols = type(line.cols) == "table" and line.cols or {}
    local n, tallest = #cols, 0
    local colW, stacked, join = UI.ColumnLayout(width, n)
    row.text:ClearAllPoints()
    row.text:SetPoint("TOPLEFT", row, "TOPLEFT", 0, -1)
    row.text:SetPoint("TOPRIGHT", row, "TOPRIGHT", (n > 0 and not stacked) and (-(n * colW) - UI.CELL_PAD) or -2, -1)
    for k = 1, math.max(n, #row.cells) do
        local cell = Cell(row, k)
        if k <= n then
            cell:SetFontObject(line.colFont or font)
            cell:SetText(UI.CellText(cols[k], join))
            cell:ClearAllPoints()
            local right = -(n - k) * colW - UI.CELL_PAD
            if stacked then          -- unter dem Namen, Kante wie sonst am rechten Rand der Zeile
                cell:SetPoint("TOPLEFT", row.text, "BOTTOMRIGHT", right - colW + 4 + 2, -UI.SUB_GAP)
                cell:SetPoint("TOPRIGHT", row.text, "BOTTOMRIGHT", right + 2, -UI.SUB_GAP)
            else
                cell:SetPoint("TOPLEFT", row, "TOPRIGHT", right - colW + 4, -1)
                cell:SetPoint("TOPRIGHT", row, "TOPRIGHT", right, -1)
            end
            cell:Show()
            tallest = math.max(tallest, TextHeight(cell, line.colFont or font))
        else
            cell:SetText("")
            cell:Hide()
        end
    end
    row.colWidth, row.stacked = n > 0 and colW or nil, n > 0 and stacked or nil
    return tallest, n > 0 and stacked
end

function UI.Fill(scroll, lines)
    local y = 0
    local width = Core.Num(Read(scroll.content, "GetWidth")) or (UI.PANEL_WIDTH - 40)
    for i, line in ipairs(lines) do
        local row = Row(scroll, i)
        local font = line.font or UI.FONTS.note
        row.text:SetFontObject(font)
        local cellsH, stacked = FillCells(row, line, font, width)
        row.text:SetText(line.text or "")
        local subFont = line.subFont or UI.FONTS.sub
        local hasSub = type(line.sub) == "string" and line.sub ~= ""
        row.sub:SetFontObject(subFont)
        row.sub:SetText(hasSub and line.sub or "")
        row.sub:SetShown(hasSub)
        row.onClick, row.tip, row.tipTitle, row.tipWide = line.onClick, line.tip, line.tipTitle, line.tipWide == true
        row.highlight:SetShown(line.onClick ~= nil)
        row.selected:SetShown(line.selected == true)
        y = y + (line.before or 0)                  -- Luft über einer Überschrift
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", scroll.content, "TOPLEFT", line.indent or 0, -y)
        row:SetPoint("RIGHT", scroll.content, "RIGHT", 0, 0)
        local textH = TextHeight(row.text, font)
        textH = stacked and (textH + UI.SUB_GAP + cellsH) or math.max(textH, cellsH)
        local height = UI.RowHeight(textH, hasSub and TextHeight(row.sub, subFont) or nil)
        row:SetHeight(height)
        row.top, row.bottom = y, y + height          -- Lage in der Liste (für die Prüfung: keine Überlappung)
        row:Show()
        y = y + height + (line.gap or UI.ROW_GAP)
    end
    for i = #lines + 1, #scroll.rows do scroll.rows[i]:Hide() end
    scroll.hasCols = false
    for _, line in ipairs(lines) do if type(line.cols) == "table" then scroll.hasCols = true end end
    scroll.used = #lines
    scroll.lines = lines
    scroll.content:SetHeight(math.max(1, y))
    return #lines
end

---------------------------------------------------------------------------
-- Lage: Blizzards Reiter freihalten, Seitenteil auf dem Bildschirm halten
---------------------------------------------------------------------------

-- Blizzards eigene Seitenreiter eines Fensters (parentArray "Tabs"), nur gelesen.
function UI.BlizzardTabs(frame)
    local tabs = {}
    local list = type(frame) == "table" and frame.Tabs
    if type(list) ~= "table" then return tabs end
    for _, tab in ipairs(list) do
        if type(tab) == "table" then tabs[#tabs + 1] = tab end
    end
    return tabs
end

-- Wo ein eigener Stapel unter Blizzards Reitern beginnt und wie breit diese sind.
-- → start (y für ezCores Stapel, von oben) oder nil (keine Blizzard-Reiter), Breite des breitesten Reiters
function UI.TabsBelow(tabs)
    if type(tabs) ~= "table" or #tabs == 0 then return nil, 0 end
    local first = tabs[1]
    local _, _, relPoint, _, y = Core.Call(first.GetPoint, first, 1)
    y = relPoint == "TOPRIGHT" and Core.Num(y) or UI.LEGACY_TAB_TOP
    -- Ersatz, falls ein Reiter (noch) keine Größe hat: wie Blizzard selbst aus dem Atlas (SharedUIPanelTemplates.lua,
    -- SidePanelTabButtonMixin.CalculateTabSizeBasedOnTabArt: Breite, Höhe − 5)
    local info = C_Texture and Core.Call(C_Texture.GetAtlasInfo, "common-sidetab")
    local atlasW = type(info) == "table" and Core.Num(info.width) or 0
    local atlasH = type(info) == "table" and Core.Num(info.height) and math.max(0, info.height - 5) or 0
    local width, height = 0, 0
    for i, tab in ipairs(tabs) do
        local h, w = Core.Num(Read(tab, "GetHeight")), Core.Num(Read(tab, "GetWidth"))
        height = height + ((h and h > 0) and h or atlasH) + (i > 1 and UI.LEGACY_TAB_GAP or 0)
        width = math.max(width, (w and w > 0) and w or atlasW)
    end
    return y - height - UI.STACK_SPACE, width
end

-- Abstand des Seitenteils zum Fenster: breitester Reiter (eigene 32, Blizzards evtl. breiter) plus Luft.
function UI.DockGap(blizzardWidth)
    return math.max(UI.TAB_WIDTH, Core.Num(blizzardWidth) or 0) + UI.TAB_SPACE
end

-- Wie viel Platz ist rechts neben dem Fenster für das Seitenteil (in dessen eigenen Punkten, nach Abstand und
-- Randluft)? nil, wenn die Lage (noch) unbekannt ist. Weiterleitung auf ezCores Core.DockRoom (TL-23: eine
-- Platzrechnung für alle Seitenteile; Bildschirm-Punkte = Wert × effektive Skala), dazu die Randluft von ezTalent.
function UI.RoomRight(anchor, panel, gap)
    local room = Core.DockRoom(panel, anchor, "right", gap or 0)
    return room and room - UI.SCREEN_MARGIN or nil
end

-- Breite aus dem freien Platz: Wunschbreite, sonst was frei ist (mindestens UI.PANEL_MIN). room = nil (Lage
-- unbekannt) gilt als genug. → Breite, oder nil = nicht einmal die Mindestbreite
function UI.WidthFor(room, wish)
    return Core.PanelWidth(room, wish or UI.PANEL_WIDTH, UI.PANEL_MIN)   -- eine Regel für alle Seitenteile (ezCore)
end

-- Breite für das Seitenteil außen rechts. → Breite, oder nil = außen passt nicht einmal die Mindestbreite
function UI.PanelWidth(anchor, panel, gap)
    return UI.WidthFor(UI.RoomRight(anchor, panel, gap), type(panel) == "table" and panel.wish or nil)
end

---------------------------------------------------------------------------
-- Platz machen (TL-13; Entscheidungsfrage 5, Empfehlung umgesetzt, Antwort offen): Passt das Seitenteil rechts nicht
-- neben das Talentfenster, rückt ezTalent Blizzards Fenster (PlayerSpellsFrame) nach links und verkleinert es, wo
-- das nicht reicht – nur solange ein Seitenteil offen ist, nur außerhalb des Kampfes, abschaltbar (Schalter
-- „makeRoom“). Blizzards eigene Lage und Größe sind der Ausgang: ezTalent merkt sie vor dem Rücken (Anker und Skala,
-- nur gelesen) und stellt sie beim Zuklappen bzw. Schließen wieder her – im Kampf erst danach (Core.AfterCombat).
-- Hat Blizzard (oder ezCores „Blizzard-Fenster verschieben“) das Fenster inzwischen selbst neu gesetzt, gilt dessen
-- Lage: dann wird nur die eigene Skala zurückgenommen. Nichts wird in Blizzards Tabellen geschrieben (Leitlinie 5).
---------------------------------------------------------------------------

UI.SHRINK_MIN = 0.7        -- kleiner macht ezTalent Blizzards Fenster nie – dann bleibt es beim letzten Ausweg innen

local function Same(a, b) return a ~= nil and b ~= nil and math.abs(a - b) < 0.01 end

UI.NEIGHBOR_AREAS = { "left", "center", "right", "doublewide" }   -- Plätze von Blizzards Fensterverwaltung

-- Bis wohin darf Blizzards Fenster nach links rücken (Bildschirm-Punkte)? Bis zum Rand samt Randluft – oder bis zum
-- rechten Rand eines anderen offenen Blizzard-Fensters links daneben (z. B. das Charakterfenster, das Blizzards
-- Fensterverwaltung links neben das Talentfenster setzt; nur gelesen über GetUIPanel). Fund der Gegenprüfung: sonst
-- rückte das Talentfenster über das Nachbarfenster.
function UI.LeftBound(frame, left, margin)
    local bound = margin
    local getPanel = rawget(_G, "GetUIPanel")
    if type(getPanel) ~= "function" then return bound end
    for _, area in ipairs(UI.NEIGHBOR_AREAS) do
        local other = Core.Call(getPanel, area)
        if type(other) == "table" and other ~= frame and Read(other, "IsVisible") == true then
            local r, e = Core.Num(Read(other, "GetRight")), Core.Num(Read(other, "GetEffectiveScale"))
            if r and e and r * e <= left + 1 then bound = math.max(bound, r * e) end
        end
    end
    return bound
end

-- Wie Blizzards Fenster weichen müsste, damit das Seitenteil außen mindestens UI.PANEL_MIN breit wird.
-- → { dx (Bildschirm-Punkte nach links), scale (Faktor, 1 = Größe bleibt), room (Platz rechts danach, in Punkten des
--   Seitenteils) } – dx = 0 und scale = 1, wenn es schon passt; nil, wenn die Lage unbekannt ist, es kein Fenster zum
--   Rücken gibt oder es kleiner als UI.SHRINK_MIN werden müsste
function UI.RoomPlan(host, panel)
    local frame = host.mover and host.mover()
    if type(frame) ~= "table" then return nil end
    local uiW, uiScale = Core.Num(Read(UIParent, "GetWidth")), Core.Num(Read(UIParent, "GetEffectiveScale"))
    local eff, left = Core.Num(Read(frame, "GetEffectiveScale")), Core.Num(Read(frame, "GetLeft"))
    local right, anchorEff = Core.Num(Read(host.anchor, "GetRight")), Core.Num(Read(host.anchor, "GetEffectiveScale"))
    if not (uiW and uiScale and eff and left and right and anchorEff) or eff <= 0 or anchorEff <= 0 then return nil end
    local panelEff = Core.Num(Read(panel, "GetEffectiveScale")) or anchorEff
    local screenW, margin = uiW * uiScale, UI.SCREEN_MARGIN * uiScale
    left, right = left * eff, right * anchorEff                       -- Bildschirm-Punkte
    local need = (UI.PANEL_MIN + 1 + host.gap + UI.SCREEN_MARGIN) * panelEff       -- 1 Punkt Luft gegen Rundung
    local bound = UI.LeftBound(frame, left, margin)
    local freeRight, freeLeft = screenW - right, math.max(0, left - bound)
    local function Room(r, scale) return r / (panelEff * scale) - host.gap - UI.SCREEN_MARGIN end
    if freeRight >= need then return { dx = 0, scale = 1, room = Room(freeRight, 1) } end
    if freeRight + freeLeft >= need then
        local dx = need - freeRight
        return { dx = dx, scale = 1, room = Room(freeRight + dx, 1) }
    end
    -- nach links an den Rand (bzw. ans Nachbarfenster) und verkleinern: Fenster samt Seitenteil passen mit dem Faktor
    -- f nebeneinander
    local f = (screenW - bound) / (right - left + need)
    if f < UI.SHRINK_MIN then return nil end
    return { dx = freeLeft, scale = f, room = Room(screenW - bound - (right - left) * f, f) }
end

-- Liegt Blizzards Fenster noch da, wo ezTalent es hingesetzt hat?
function UI.StillMoved(saved, frame)
    if type(saved) ~= "table" or type(frame) ~= "table" then return false end
    local point, rel, relPoint, x, y = Core.Call(frame.GetPoint, frame, 1)
    return point == "TOPLEFT" and rel == UIParent and relPoint == "BOTTOMLEFT" and Same(Core.Num(x), saved.x)
        and Same(Core.Num(y), saved.y)
end

-- Darf und kann ezTalent gerade Platz machen?
function UI.CanMakeRoom(host, panel)
    return ns.Enabled("makeRoom") and not Core.InCombat() and host.mover ~= nil and UI.RoomPlan(host, panel) ~= nil
end

-- Blizzards Fenster rücken bzw. verkleinern. → Platz rechts danach (Punkte des Seitenteils) oder nil (nichts getan)
function UI.MakeRoom(host, panel)
    if not ns.Enabled("makeRoom") or Core.InCombat() then return nil end
    local frame = host.mover and host.mover()
    local plan = UI.RoomPlan(host, panel)
    if not plan or (plan.dx <= 0 and plan.scale >= 1) then return nil end
    local scale = Core.Num(Read(frame, "GetScale")) or 1
    local eff, left, top = Core.Num(Read(frame, "GetEffectiveScale")), Core.Num(Read(frame, "GetLeft")),
        Core.Num(Read(frame, "GetTop"))
    if not (eff and left and top) or scale <= 0 then return nil end
    -- Ausgang merken: Blizzards Anker und Skala. Schon gerückt, aber inzwischen neu gesetzt: die neue Lage gilt, die
    -- ursprüngliche Skala bleibt (die jetzige ist noch die eigene).
    local old = host.moved
    local saved = { scale = scale, points = {} }
    if old and Same(scale, old.newScale) then saved.scale = old.scale end
    if old and UI.StillMoved(old, frame) then
        saved.points = old.points
    else
        for i = 1, Core.Num(Read(frame, "GetNumPoints")) or 0 do saved.points[i] = { Core.Call(frame.GetPoint, frame, i) } end
    end
    local newScale = scale * plan.scale
    local newEff = eff / scale * newScale
    local x, y = (left * eff - plan.dx) / newEff, top * eff / newEff      -- oben bleibt, wo es war
    if plan.scale < 1 then frame:SetScale(newScale) end
    frame:ClearAllPoints()
    frame:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", x, y)
    saved.x, saved.y, saved.newScale = x, y, newScale
    host.moved = saved
    return plan.room
end

-- Braucht ein offenes Seitenteil den gemachten Platz noch? (Fenster offen, Seitenteil gezeigt, Schalter an)
local function StillNeeded(host)
    local panel = host.open and host.panels[host.open]
    return ns.Enabled("makeRoom") and panel ~= nil and panel:IsShown() and Read(host.parent, "IsVisible") == true
end

-- Nach dem Kampf: Wurde das Seitenteil im Kampf zugeklappt und wieder geöffnet (bzw. das Fenster geschlossen und
-- wieder geöffnet), steht es am noch gerückten Fenster außen – dann bleibt der Platz, und das Seitenteil wird nur neu
-- gesetzt. Sonst zurückstellen und ein offenes Seitenteil neu setzen (Schalter im Kampf aus: dann innen mit Hinweis),
-- damit es nicht über den Bildschirmrand ragt (Fund der Gegenprüfung).
function UI.GiveRoomAfterCombat(host)
    if StillNeeded(host) or UI.GiveRoom(host) then
        ns.Try("UI", UI.PlaceOpen, host)
        UI.Refresh()          -- Kopf neu (Hinweis „innen“ an bzw. aus)
    end
end

-- Blizzards Lage und Größe wiederherstellen (Seitenteil zu, Fenster zu, Schalter aus). → true, wenn zurückgestellt
function UI.GiveRoom(host)
    local saved = host and host.moved
    if not saved then return false end
    local frame = host.mover and host.mover()
    if type(frame) ~= "table" then
        host.moved = nil
        return false
    end
    if Core.InCombat() then
        Core.AfterCombat(function() ns.Try("UI", UI.GiveRoomAfterCombat, host) end,
            "ezTalent.giveRoom." .. tostring(host.kind), ADDON)
        return false
    end
    host.moved = nil
    if Same(Core.Num(Read(frame, "GetScale")), saved.newScale) then frame:SetScale(saved.scale) end
    if UI.StillMoved(saved, frame) then
        frame:ClearAllPoints()
        for _, p in ipairs(saved.points) do
            if p[1] then frame:SetPoint(p[1], p[2], p[3], p[4], p[5]) end
        end
    end
    return true
end

-- Seitenteil setzen: außen rechts am Fenster, so breit wie dort Platz ist. Passt nicht einmal die Mindestbreite und
-- ist roomOK gesetzt (das Seitenteil wird gerade gezeigt), macht ezTalent Platz (UI.MakeRoom); geht auch das nicht,
-- liegt es als letzter Ausweg innen rechts. → true, wenn innen
function UI.Place(host, panel, roomOK)
    local width = UI.PanelWidth(host.anchor, panel, host.gap)
    if width == nil and roomOK then
        local room = UI.MakeRoom(host, panel)
        if room then width = UI.WidthFor(room, panel.wish) end
    end
    local inside = width == nil
    width = width or UI.PANEL_WIDTH
    if inside then
        local inset = host.inset or UI.INSET
        panel:ClearAllPoints()
        panel:SetPoint("TOPRIGHT", host.anchor, "TOPRIGHT", -inset.right, -inset.top)
        panel:SetPoint("BOTTOMRIGHT", host.anchor, "BOTTOMRIGHT", -inset.right, inset.bottom)
    else
        Core.Dock(panel, host.anchor, { gap = host.gap })
    end
    panel:SetWidth(width)
    panel.width, panel.inside = width, inside
    if panel.Layout then panel:Layout(width) end
    return inside
end

-- Knöpfe eines Seitenteils als Raster von unten nach oben: order = Knöpfe in Lesereihenfolge, wide = Knopf (oder Haken)
-- über die ganze Breite in der untersten Reihe, eine Liste solcher Zeilen von unten nach oben (in „Vorlagen“ der Haken
-- „Auf meine Punkte rechnen“ unter „Zurücksetzen und übernehmen“) oder nil. Drei je Reihe ab UI.BUTTON_COLUMNS_AT,
-- sonst zwei. → Höhe des Knopfbereichs (für die Unterkante der Liste)
function UI.LayoutButtons(panel, width, order, wide)
    -- Maße aus ezCore (Core.PANEL_BUTTONS; Abstand nebeneinander 6, Entscheidung des Nutzers vom 21.11.2026 „6 für alle“)
    local B = Core.PANEL_BUTTONS
    local left, gapX, rowH, bottom = B.left, B.space, B.height + 2, B.bottom
    local cols = width >= UI.BUTTON_COLUMNS_AT and 3 or 2
    local buttonW = math.floor((width - 2 * left - (cols - 1) * gapX) / cols)
    local rows = math.ceil(#order / cols)
    local base = bottom
    -- ein Rahmen hat ClearAllPoints, eine Liste nicht
    local wides = (type(wide) == "table" and wide.ClearAllPoints == nil) and wide or { wide }
    for i = 1, #wides do
        local w = wides[i]
        if w then
            w:ClearAllPoints()
            w:SetPoint("BOTTOMLEFT", panel, "BOTTOMLEFT", left, base)
            w:SetWidth(width - 2 * left)
            base = base + rowH
        end
    end
    for i, button in ipairs(order) do
        local row, col = math.floor((i - 1) / cols), (i - 1) % cols
        button:ClearAllPoints()
        button:SetPoint("BOTTOMLEFT", panel, "BOTTOMLEFT", left + col * (buttonW + gapX), base + (rows - 1 - row) * rowH)
        button:SetWidth(buttonW)
    end
    return base + rows * rowH
end

-- Geometrie des Seitenteils (Spieltest 15.11.2026: Titel „Vo…“ abgeschnitten, Kopf als ungegliederter Block). Alles
-- relativ zum Seitenteil, von oben: Blizzards Titelleiste (Titel zwischen linkem Rand und Schließen-Kreuz), darunter der
-- Kopf (headTitle, dann head; rechts daneben der Knopf „?“ mit Legende und Einzelheiten), dann die Liste bis zu den
-- Knöpfen. Jedes Teil hängt am vorigen – nichts überlappt, wie hoch der umbrochene Text auch ist (Tests/seitenteil.lua).
UI.TITLE_LEFT, UI.TITLE_RIGHT, UI.TITLE_TOP = 8, 26, -5   -- Schließen-Kreuz der Vorlage: 28 breit oben rechts (Camelot)
UI.HEAD_TOP = 30           -- Kopf beginnt unter der Titelleiste (ButtonFrameTemplate: Titelleiste 0 bis −24)
-- Liste im inneren Kasten (Core.PanelInset): Abstand zu seinem linken, oberen/unteren und rechten Rand (rechts Platz
-- für die Bildlaufleiste), Luft zwischen Kasten und oberster Knopfreihe
-- Inhaltsbreite = Breite − 40 wie vorher: bei 460 stehen in „Auswirkungen“ Wert und Unterschied mit Reserve in einer Zeile
UI.LIST_INSET_LEFT, UI.LIST_INSET_TOP, UI.LIST_INSET_RIGHT, UI.INSET_BUTTON_GAP =
    LOOK.insetLeft, LOOK.insetTop, LOOK.insetRight, LOOK.buttonGap
UI.HEAD_LEFT, UI.HEAD_RIGHT = LOOK.headLeft, LOOK.headLeft   -- rechts wie links (wie ezCraft)
UI.HELP_SIZE = 18          -- Knopf „?“ rechts neben der ersten Kopfzeile (oben 2 Punkte über ihr)
UI.HEAD_SPACING = 2        -- Zeilenabstand im Kopf
UI.HEAD_TITLE_GAP = 4      -- headTitle → head
UI.HEAD_LIST_GAP = LOOK.headGap   -- Kopf → Kasten mit der Liste (Core.PANEL_LIST)

-- Titeltext eines Seitenteils: Blizzards TitleText der Vorlage, sonst der eigene Ersatz.
function UI.TitleText(panel)
    local container = type(panel.TitleContainer) == "table" and panel.TitleContainer
    if container and type(container.TitleText) == "table" then return container.TitleText end
    if type(panel.TitleText) == "table" then return panel.TitleText end
    if type(panel.GetTitleText) == "function" then
        local fs = Core.Call(panel.GetTitleText, panel)
        if type(fs) == "table" then return fs end
    end
    return panel.title
end

-- Titel über die ganze Breite (ohne Umbruch, mittig) – direkt am Seitenteil, nicht an Blizzards Titel-Rahmen.
function UI.AnchorTitle(panel)
    local fs = panel.titleText
    if type(fs) ~= "table" or type(fs.SetPoint) ~= "function" then return end
    fs:ClearAllPoints()
    fs:SetPoint("TOPLEFT", panel, "TOPLEFT", UI.TITLE_LEFT, UI.TITLE_TOP)
    fs:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -UI.TITLE_RIGHT, UI.TITLE_TOP)
    Core.Call(fs.SetWordWrap, fs, false)
end

-- Rechter Abstand der ersten Kopfzeile: Platz für den Knopf „?“, falls das Seitenteil einen hat.
function UI.HeadRight(panel)
    return UI.HEAD_RIGHT + (panel.help and (UI.HELP_SIZE + 4) or 0)
end

-- Kopf verankern: headTitle oben (rechts Platz für „?“), head darunter über die volle Breite; ohne headTitle steht
-- head selbst oben.
function UI.AnchorHead(panel)
    local t, h = panel.headTitle, panel.head
    local right = UI.HeadRight(panel)
    t:ClearAllPoints()
    h:ClearAllPoints()
    t:SetPoint("TOPLEFT", panel, "TOPLEFT", UI.HEAD_LEFT, -UI.HEAD_TOP)
    t:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -right, -UI.HEAD_TOP)
    if t:IsShown() then
        h:SetPoint("TOPLEFT", t, "BOTTOMLEFT", 0, -UI.HEAD_TITLE_GAP)
        h:SetPoint("TOPRIGHT", t, "BOTTOMRIGHT", right - UI.HEAD_RIGHT, -UI.HEAD_TITLE_GAP)
    else
        h:SetPoint("TOPLEFT", panel, "TOPLEFT", UI.HEAD_LEFT, -UI.HEAD_TOP)
        h:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -right, -UI.HEAD_TOP)
    end
    if panel.help then
        panel.help:ClearAllPoints()
        panel.help:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -UI.HEAD_RIGHT, -UI.HEAD_TOP + 2)
    end
end

local function NewPanel(host, title)
    local ok, panel = pcall(CreateFrame, "Frame", nil, host.parent, "ButtonFrameTemplate")
    if not (ok and panel) then panel = CreateFrame("Frame", nil, host.parent) end
    -- Rahmen wie die Seitenteile von ezAuction und ezCraft (ezCores Core.PanelLook, 21.11.2026); ezTalent behält
    -- Blizzards X und Knopfleiste
    Core.PanelLook(panel, nil, { close = true, buttonBar = true })
    panel:SetWidth(UI.PANEL_WIDTH)
    local level = Core.Num(Read(host.parent, "GetFrameLevel"))
    if level then panel:SetFrameLevel(level + UI.PANEL_LEVEL) end
    if not Core.PanelTitle(panel, title) then
        panel.title = panel:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        panel.title:SetText(title)
    end
    -- Titel: Blizzards Titeltext der Vorlage (bzw. der eigene Ersatz) – über die ganze Breite zwischen linkem Rand und
    -- Schließen-Kreuz, ohne Umbruch (Spieltest 15.11.2026: „Vo…“). Gesetzt in panel:Layout.
    panel.titleText = UI.TitleText(panel)
    if not panel.titleText then          -- Vorlage ohne Titeltext: eigener in Blizzards Schrift
        panel.title = panel:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        panel.title:SetText(title)
        panel.titleText = panel.title
    end
    -- Kopf in zwei Teilen: headTitle (eine gold Zeile, z. B. „Vorschau: Name · 30/0/21“) und head (die Zeilen darunter).
    -- Beide Anker oben: die Breite steht fest, die Höhe folgt dem umbrochenen Text (mit einem Anker „RIGHT“ läge die
    -- Mitte des Textfelds auf der Mitte des Seitenteils, und die Liste begänne erst darunter).
    panel.headTitle = panel:CreateFontString(nil, "ARTWORK", UI.FONTS.headTitle)
    panel.head = panel:CreateFontString(nil, "ARTWORK", UI.FONTS.head)
    for _, fs in ipairs({ panel.headTitle, panel.head }) do
        fs:SetJustifyH("LEFT")
        fs:SetJustifyV("TOP")
        Core.Call(fs.SetWordWrap, fs, true)
        Core.Call(fs.SetSpacing, fs, UI.HEAD_SPACING)
    end
    panel.headTitle:Hide()
    panel.scroll = CreateScroll(panel)
    -- Breite folgt dem Platz neben dem Fenster (UI.Place): Liste und Knöpfe richten sich danach. Die Liste beginnt
    -- unter dem Kopf (der umbricht und verschieden hoch ist) und endet über den Knöpfen (panel.LayoutButtons, falls
    -- das Seitenteil welche hat → Höhe des Knopfbereichs).
    -- Blizzards innerer Kasten (Inset der Vorlage) liegt zwischen Kopf und Knöpfen und trägt die Liste (Spieltest
    -- 21.11.2026: „der kopfbereich muss noch formatiert werden, sieht alles seltsam aus“ – der Kopf lief quer über die
    -- feste Oberkante des Kastens 60 unter dem Rand); ohne Kasten wie bisher unter dem Kopf.
    function panel:Layout(width)
        UI.AnchorTitle(self)
        UI.AnchorHead(self)
        local bottom = self.LayoutButtons and self:LayoutButtons(width) or 14
        self.buttonsTop = bottom
        self.scroll:ClearAllPoints()
        local inset = Core.PanelInset(self, self.head, bottom + UI.INSET_BUTTON_GAP,
            { left = UI.HEAD_LEFT, gap = UI.HEAD_LIST_GAP })
        if inset then
            self.scroll.content:SetWidth(width - UI.LIST_INSET_LEFT - UI.LIST_INSET_RIGHT
                - Core.PANEL_INSET_LEFT - Core.PANEL_INSET_RIGHT)
            self.scroll:SetPoint("TOPLEFT", inset, "TOPLEFT", UI.LIST_INSET_LEFT, -UI.LIST_INSET_TOP)
            self.scroll:SetPoint("BOTTOMRIGHT", inset, "BOTTOMRIGHT", -UI.LIST_INSET_RIGHT, UI.LIST_INSET_TOP)
        else
            self.scroll.content:SetWidth(width - 40)
            self.scroll:SetPoint("TOPLEFT", self.head, "BOTTOMLEFT", 0, -UI.HEAD_LIST_GAP)
            self.scroll:SetPoint("BOTTOMRIGHT", self, "BOTTOMRIGHT", -30, bottom)
        end
        -- neue Breite bei einer Liste mit Spalten: neu zeichnen, die Spalten rechnen mit der Breite (Review 20.11.2026)
        local changed = self.laidOut ~= nil and self.laidOut ~= width
        self.laidOut = width
        if changed and self.scroll.hasCols and self.Render and self:IsShown() then RenderPanel(self) end
    end
    UI.Place(host, panel)
    panel:Hide()
    -- OnHide kommt im Spiel auch, wenn Blizzards Fenster zugeht (das Seitenteil bleibt dabei „shown“): Nur wenn das
    -- Seitenteil selbst zugeklappt wurde, ist es nicht mehr offen.
    panel:HookScript("OnShow", function() ns.Try("UI", UI.UpdateTabs, host) end)
    panel:HookScript("OnHide", function(self)
        if self:IsShown() then return end
        if host.open and host.panels[host.open] == panel then
            host.open = nil
            UI.RememberOpen(host)       -- auch über das Schließen-Kreuz des Seitenteils zugeklappt: gemerkt
        end
        ns.Try("UI", UI.UpdateTabs, host)
        if not host.switching and not host.open then UI.GiveRoom(host) end   -- TL-13: Blizzards Lage zurück
        TourSoon(host)
    end)
    return panel
end

-- Hinweis, wenn das Seitenteil aus Platzmangel innen liegt (sonst nil).
function UI.InsideText(panel)
    if not (panel and panel.inside) then return nil end
    -- Wege über Core.SettingsPathText (T18-18): Fenster verschieben steht auf ezCores Übersichtsseite
    return ns.Tone("orange", L.HEAD_INSIDE:format(Core.SettingsPathText(nil, nil, "OPT_moveFrames"))
        .. (ns.Enabled("makeRoom") and "" or (" " .. L.HEAD_INSIDE_ROOM:format(L.OPT_makeRoom,
            ns.PathText("OPT_HEADER_TEMPLATES", "OPT_makeRoom")))))
end

-- Kopf eines Seitenteils: Text des Fensters (bei Auswirkungen und Twinks dazu der Hinweis „innen“; das Seitenteil
-- „Vorlagen“ nennt ihn selbst unter seinen Hinweisen, UI.HeadLines). title (freiwillig): gold erste Zeile.
local function SetHead(panel, text, title, noInside)
    local inside = not noInside and UI.InsideText(panel)
    if inside then text = (text ~= "" and (text .. "\n") or "") .. inside end
    panel.headTitle:SetText(title or "")
    panel.headTitle:SetShown(title ~= nil and title ~= "")
    panel.head:SetText(text)
    UI.AnchorHead(panel)
end

---------------------------------------------------------------------------
-- Meldungen
---------------------------------------------------------------------------

local function NameList(ctx, ids, limit)
    local names = {}
    for i, id in ipairs(ids) do
        if i > (limit or 5) then
            names[#names + 1] = ezCore.More(#ids - (limit or 5), true)
            break
        end
        names[#names + 1] = Traits.NodeName(ctx.configID, id)
    end
    return table.concat(names, ", ")
end

-- Warum Talente nach „Übernehmen“ fehlen (TL-09): je Talent, was der Client als ungedeckt meldet – Schwelle
-- („benötigt 10 Punkte im Baum (hast 5)“), Stufe oder Vorgänger. Ohne Angaben des Clients leer (dann bleibt es beim
-- allgemeinen „Voraussetzung, Stufe oder zu wenig Punkte“). Mehr als limit Talente mit Grund: „und n weitere“ zählt
-- nur die übrigen mit Grund (Fund der Gegenprüfung: Talente ohne Grund bekämen nie eine Zeile). → Text oder ""
function UI.MissingReasons(ctx, ids, limit)
    limit = limit or 5
    local parts, withReason, incoming = {}, 0, nil
    for _, id in ipairs(ids or {}) do
        local node = Traits.Node(ctx.configID, id)
        if node then
            incoming = incoming or Traits.Incoming(Traits.Nodes(ctx.configID, ctx.treeID))
            local reqs = Traits.Requirements(ctx.configID, ctx.treeID, node, incoming)
            if #reqs > 0 then
                withReason = withReason + 1
                if withReason <= limit then
                    local texts = {}
                    for i, req in ipairs(reqs) do texts[i] = Traits.RequirementText(ctx.configID, req) end
                    parts[#parts + 1] = Traits.NodeName(ctx.configID, id) .. ": " .. table.concat(texts, "; ")
                end
            end
        end
    end
    if withReason > limit then parts[#parts + 1] = ezCore.More(withReason - limit, true) end
    return table.concat(parts, " · ")
end

function UI.ReportApply(ctx, name, result, why)
    if not result then
        -- Kampf: ezCores Satz zur Kampfsperre (T18-1)
        ns.Print(why == "combat" and ns.CombatText() or L["APPLY_FAIL_" .. tostring(why)] or L.APPLY_FAIL_noconfig)
        return
    end
    local resetFailed = result.resetTried and not result.reset
    -- nur ein Teil der Währungen zurückgesetzt (T7-NT6): eigener Satz, damit niemand einen sauberen Baum erwartet
    if resetFailed then ns.Print(result.resetPartial and L.APPLY_RESET_PARTIAL or L.APPLY_RESET_FAIL) end
    ns.Print(L.APPLY_DONE:format(name, result.bought))
    if #result.missing > 0 then
        ns.Print(L.APPLY_MISSING:format(NameList(ctx, result.missing)))
        local reasons = UI.MissingReasons(ctx, result.missing)
        if reasons ~= "" then ns.Print(L.APPLY_MISSING_WHY:format(reasons)) end
    end
    if #result.unknown > 0 then ns.Print(L.APPLY_UNKNOWN:format(#result.unknown)) end
    if result.otherChoice and #result.otherChoice > 0 then
        ns.Print(L.APPLY_OTHER_CHOICE:format(NameList(ctx, result.otherChoice)))
    end
    if #result.extra > 0 then
        -- Die Empfehlung „Zurücksetzen und anwenden“ nur, wenn nicht gerade das Zurücksetzen fehlgeschlagen ist
        local useExtraClass = ctx.kind == "class" and not resetFailed
        ns.Print((useExtraClass and L.APPLY_EXTRA_CLASS or L.APPLY_EXTRA):format(NameList(ctx, result.extra)))
    end
    if result.bought > 0 or result.reset then ns.Print(L.APPLY_CONFIRM) end
end

---------------------------------------------------------------------------
-- Seitenteil „Vorlagen“
---------------------------------------------------------------------------

local function Selected(host, ctx)
    local name = host.selected
    if name and Templates.Get(ctx.scope, name) then return name, Templates.Get(ctx.scope, name) end
    host.selected = nil
    return nil
end

---------------------------------------------------------------------------
-- Vorschau (Plan.lua): Was ist in den Baum geladen?
---------------------------------------------------------------------------

-- Der geladene Plan dieses Fensters (eigene Vorlage, Vorauswahl oder neuer Plan), sonst nil = „Aktuelle Verteilung“.
-- host.selected (Name einer eigenen Vorlage) führt: Der Plan einer eigenen Vorlage gehört immer zu ihr; eine
-- Vorauswahl oder ein neuer Plan gilt nur, solange keine eigene Vorlage gewählt ist. Ist nichts gewählt, wird je Baum
-- einmal der gemerkte Plan geholt („liegt die Vorlage direkt immer vor, wenn ich das Fenster öffne“).
-- Klassentalente je Talentgruppe (seit 15.12.2026, Plan.Group): Zeigt das Fenster den Baum einer anderen Gruppe als
-- zuletzt (Spezialisierung gewechselt, Reiter der anderen Spezialisierung), gehören Vorschau, Auswahl und Planen der
-- vorigen Gruppe – dort bleiben sie gemerkt (Plan.Remember, samt ungespeicherten Rängen); hier gilt die gemerkte
-- Vorschau dieser Gruppe. host.group: die Gruppe, der der Zustand des Fensters gehört (UI.HoldPlan).
-- Herkunft „aus der Empfehlung“ (plan.advice) über das Wiederholen hinweg: Plan.Record merkt eine feste Feldliste
-- ohne sie; nach /reload, Login und jedem Wechsel der Talentgruppe gälte die wiedergeholte Vorschau sonst als selbst
-- gewählt, und eine Antwort im Seitenteil „Empfehlung“ lüde nichts mehr (Gegenprüfung 19.12.2026). Gemerkt wird je
-- Baum und Talentgruppe, WELCHE Vorschau aus der Empfehlung kam (Art, Vorauswahl bzw. Herkunft, „Für dich gerechnet“):
-- ezTalentDB.chars[<Charakter>].adviceMark["<Gruppe>|<Baum>"]. Die Marke gilt nur für genau diese Vorschau – eine
-- andere wiedergeholte bleibt selbst gewählt. → Kennung oder nil (eigene Vorlage, „Anpassen“ ohne Herkunft)
local function AdviceSign(plan)
    if type(plan) ~= "table" or plan.kind == "own" then return nil end
    local key = plan.kind == "preset" and plan.key or plan.from
    if key == nil then return nil end
    return tostring(plan.kind) .. ":" .. tostring(key) .. (plan.own and ":own" or "")
end

local function AdviceSlot(ctx)
    return tostring(Plan.Group(ctx) or 0) .. "|" .. tostring(ctx.scope)
end

-- Die Herkunft dieser Vorschau merken (plan.advice) bzw. die gemerkte wegnehmen. Für jede Stelle, die eine Vorschau
-- setzt und merkt (Pick, eingelöste Vormerkung).
function UI.MarkAdvice(ctx, plan)
    if not (type(ctx) == "table" and ctx.scope) then return end
    local sign = type(plan) == "table" and plan.advice == true and AdviceSign(plan) or nil
    local marks = ns.CharData("adviceMark", sign ~= nil)
    if marks then marks[AdviceSlot(ctx)] = sign end
end

-- Kam genau diese Vorschau aus der Empfehlung? (für die wiedergeholte Vorschau, UI.ActivePlan)
function UI.AdviceMarked(ctx, plan)
    if not (type(ctx) == "table" and ctx.scope) then return false end
    local sign = AdviceSign(plan)
    local marks = sign and ns.CharData("adviceMark", false)
    return (marks and marks[AdviceSlot(ctx)] == sign) or false
end

function UI.ActivePlan(host, ctx)
    if not (ctx and ctx.scope) then return nil end
    local group = Plan.Group(ctx)
    if group and host.group and host.group ~= group then
        host.plan, host.selected, host.recalled, host.editing = nil, nil, nil, false
    end
    host.group = group
    local plan = host.plan
    if plan and plan.scope ~= ctx.scope then plan, host.plan = nil, nil end
    local name = Selected(host, ctx)
    if name then
        if not (plan and plan.kind == "own" and plan.key == name) then
            plan = Plan.FromTemplate(ctx.scope, name)
            host.plan = plan
        end
    elseif plan and plan.kind == "own" then
        plan, host.plan = nil, nil
    end
    if not plan and not name and host.recalled ~= ctx.scope then
        host.recalled = ctx.scope
        plan = Plan.Recall(ctx)
        if plan and UI.AdviceMarked(ctx, plan) then plan.advice = true end
        host.plan = plan
        if plan and plan.kind == "own" then host.selected = plan.key end
    end
    return plan
end

-- Der Zustand des Fensters (Vorschau, Auswahl, „schon geholt“) gehört ab jetzt zu diesem Baum und – bei den
-- Klassentalenten – dieser Talentgruppe. Für jede Stelle, die host.plan bzw. host.selected selbst setzt (sonst nähme
-- UI.ActivePlan eine eben gewählte Vorschau als die einer anderen Gruppe wieder weg).
function UI.HoldPlan(host, ctx)
    host.recalled, host.group = ctx.scope, Plan.Group(ctx)
end

-- Vor dem Wechsel der Auswahl: ungespeicherte Änderungen der Vorschau nur nach Rückfrage verwerfen.
-- onCancel: bei „Nein“ auf die Rückfrage (Core.Confirm), etwa um einen Haken zurückzunehmen
local function LeavePlan(host, fn, onCancel)
    local plan = host.plan
    if plan and plan.edited then
        Core.Confirm(L.ASK_PLAN_DISCARD:format(plan.name or "?"), fn, { alert = true, onCancel = onCancel })
    else
        fn()
    end
end

-- advice: die Vorschau stammt aus der Empfehlung (Zeile unter „Passt zu dir“, „Für dich gerechnet“ oder automatisch
-- nach einer Antwort) – plan.advice; jede andere Wahl nimmt die Marke weg (UI.AdviceFollows, 19.12.2026). Die Marke
-- wird je Baum und Talentgruppe gemerkt (UI.MarkAdvice), damit sie /reload und den Gruppenwechsel übersteht.
local function Pick(host, ctx, selected, plan, advice)
    if type(plan) == "table" then plan.advice = advice and true or nil end
    host.selected, host.plan = selected, plan
    UI.HoldPlan(host, ctx)
    if not (selected or plan) then host.editing = false end
    local active = UI.ActivePlan(host, ctx)
    UI.MarkAdvice(ctx, active)
    Plan.Remember(ctx, active)
    UI.Refresh()
end

-- Klick auf eine eigene Vorlage: als Vorschau laden.
function UI.SelectOwn(host, name)
    local ctx = UI.Context(host)
    if not (ctx and ctx.scope) then return end
    LeavePlan(host, function() Pick(host, ctx, name, nil) end)
end

-- Chatzeile nach dem Laden einer nicht ganz zugeordneten Vorauswahl: EINE Zeile je Laden; die Abhilfe („Talente
-- erheben“) hängt nur an der ersten in der Sitzung (Spieltest 15.11.2026: je Laden zwei Zeilen, dieselbe Abhilfe
-- mehrmals untereinander). Tooltip und Kopf des Seitenteils nennen sie weiter jedes Mal. → Text oder nil (alles da)
function UI.PresetLoadLine(plan)
    if not (type(plan) == "table" and plan.total and plan.total > 0 and (plan.found or 0) < plan.total) then return nil end
    local text
    if (plan.found or 0) == 0 then
        text = L.PRESET_PLAN_NONE:format(plan.name or "?")
    else
        text = L.PRESET_PLAN_PARTIAL:format(plan.name or "?", plan.found, plan.total, UI.JoinNames(plan.missing, 5))
    end
    if not UI.surveyHinted then
        UI.surveyHinted = true
        text = text .. " " .. ns.SurveyShort()
    end
    return text
end

-- Klick auf eine Vorauswahl: als Vorschau laden – nichts wird kopiert oder gesetzt (Spieltest 14.11.2026: der Klick
-- kopierte sofort, zweimal geklickt gab „… (2)“). Teilweise zugeordnet zeigt die Vorschau, was zugeordnet ist.
-- advice: aus der Empfehlung geladen (Pick)
-- quiet: ohne Chatzeile (automatisch nach einer Antwort geladen, UI.AutoLoadAdvice – sonst je Antwort eine Zeile;
-- Tooltip und Kopf des Seitenteils nennen weiter, was nicht zugeordnet ist)
function UI.SelectPreset(host, preset, onCancel, advice, quiet)
    local ctx = UI.Context(host)
    if not (ctx and ctx.scope) then return end
    LeavePlan(host, function()
        local plan = Plan.FromPreset(preset, ctx)
        Pick(host, ctx, nil, plan, advice)
        local line = not quiet and UI.PresetLoadLine(plan)
        if line then ns.Print(line) end
    end, onCancel)
end

-- Ist diese Vorauswahl die in der Vorschau geladene? Eine Regel für die Auswahl in „Vorlagen“ und „Empfehlung“
-- (SSOT, Spieltest 21.11.2026: „empfehlung und vorlage müssen sich gleichen effekt für auswahl teilen“). Markiert wird
-- mit line.selected – derselbe Hintergrund (row.selected in UI.Fill) in beiden Seitenteilen. „Bestes mit n Punkten“
-- (Advice.BestPlan) zählt für die Verteilung, aus der es stammt (plan.from; Entscheidung des Nutzers vom 21.11.2026:
-- „Ja, Herkunft markieren“).
function UI.PresetLoaded(plan, preset)
    if type(plan) ~= "table" or type(preset) ~= "table" or preset.key == nil then return false end
    if plan.kind == "preset" then return plan.key == preset.key end
    return plan.kind == "new" and plan.from == preset.key
end

-- Klick auf „Aktuelle Verteilung“: keine Vorschau, der Baum wie er ist.
function UI.SelectCurrent(host)
    local ctx = UI.Context(host)
    if not (ctx and ctx.scope) then return end
    LeavePlan(host, function() Pick(host, ctx, nil, nil) end)
end

-- „Anpassen“: Planen an/aus. Ohne geladene Vorschau beginnt ein neuer Plan mit der aktuellen Verteilung; wird er
-- nicht geändert, verschwindet er beim Ausschalten wieder. Beim Betrachten eines anderen Spielers gesperrt
-- (P3-ezTalent-04): ein Plan aus dessen Baum bliebe sonst nach dem Betrachten unter deiner Klasse geladen.
function UI.ToggleEdit(host)
    local ctx = UI.Context(host)
    if not (ctx and ctx.scope) then return end
    if ctx.inspecting then ns.Print(L.INSPECT_BLOCKED) return end
    if not Plan.CanShow(host.source()) then ns.Print(L.PLAN_NO_TREE) return end
    if host.editing then
        UI.StopEditing(host)
    else
        -- erst den Plan dieser Talentgruppe holen: UI.ActivePlan setzt nach einem Gruppenwechsel auch host.editing zurück
        local plan = UI.ActivePlan(host, ctx)
        host.editing = true
        if not plan then
            host.plan = Plan.FromCurrent(ctx)
            UI.HoldPlan(host, ctx)
        end
    end
    UI.Refresh()
end

-- Planen beenden; ein neuer, nie geänderter Plan (nur die aktuelle Verteilung) verschwindet dabei wieder.
function UI.StopEditing(host)
    host.editing = false
    if host.plan and host.plan.kind == "new" and not host.plan.edited then host.plan = nil end
end

-- Klick auf ein Talent im Planen-Modus (Plan.Sync ruft das): ändert nur die Vorschau.
function UI.AdjustPlan(host, nodeID, delta)
    local ctx = UI.Context(host)
    local plan = ctx and UI.ActivePlan(host, ctx)
    local node = plan and Traits.Node(ctx.configID, nodeID)
    if not node then return end
    if Plan.Adjust(plan, node, delta) then
        Plan.Remember(ctx, plan)
        -- vorgemerkte Vorschau weiter angepasst: die Vormerkung bekommt die neuen Ränge (Nr. 29)
        if UI.IsQueuedHere(host, ctx) then UI.SetQueued(UI.QueueRecord(ctx, plan)) end
        UI.Refresh()
    end
end

-- „Bewerten“ als Text (Einzelheiten im Reiter „Empfehlung“ » „Als Text zeigen“; ohne den Reiter der Knopf selbst): der
-- geladene Baum (mit Vorschau die Vorschau, sonst der Baum, wie er steht) gegen das Beste jeder berechneten Verteilung
-- mit genau seinen Punkten (Advice.Rate, Spieltest 20.11.2026; vorher gegen die volle Verteilung). → Name, Text
function UI.RateText(host, ctx)
    local plan = UI.ActivePlan(host, ctx)
    local rating, why = Advice.Rate(ctx, plan, UI.AdvicePrefer(ctx), 99, true)
    local _, split = Plan.SpellRanks(plan or { tpl = Traits.Snapshot(ctx.configID, ctx.treeID, false) }, ctx)
    local name = plan and plan.name or L.RATE_CURRENT
    local lines = { L.RATE_HEAD:format(name, table.concat(split, "/")), "" }
    if not rating then
        lines[#lines + 1] = why == "empty" and L.RATE_EMPTY or L.RATE_NONE
        return name, table.concat(lines, "\n")
    end
    local function Num(x) return Core.Decimal(x, 1) end
    local ordered = { rating.ref }
    for _, r in ipairs(rating.results) do if r ~= rating.ref then ordered[#ordered + 1] = r end end
    for i, r in ipairs(ordered) do
        lines[#lines + 1] = L.RATE_LINE:format(Templates.PresetName(r.preset), Core.Percent(math.min(100, math.floor(r.pct + 0.5))),
            Num(r.value), Num(r.best), rating.points, tostring(r.preset.computed.model or "?"))
        if i == 1 then
            for _, row in ipairs(r.more) do
                lines[#lines + 1] = "    " .. L.RATE_MORE:format(UI.RateTalentName(row), row.mine, row.theirs, Num(row.delta))
            end
            for _, row in ipairs(r.less) do
                lines[#lines + 1] = "    " .. L.RATE_LESS:format(UI.RateTalentName(row), row.mine, row.theirs, Num(row.delta))
            end
            lines[#lines + 1] = ""
        end
    end
    lines[#lines + 1] = ""
    lines[#lines + 1] = L.RATE_NOTE
    return name, table.concat(lines, "\n")
end

function UI.Rate(host)
    local ctx = UI.Context(host)
    if not (ctx and ctx.configID and ctx.treeID and ctx.scope) then ns.Print(L.APPLY_FAIL_noconfig) return end
    -- nur der eigene Klassen-Talentbaum: die berechneten Verteilungen gelten für deine Klasse (Review)
    if ctx.kind ~= "class" or ctx.inspecting then ns.Print(L.RATE_BLOCKED) return end
    local name, text = UI.RateText(host, ctx)
    if Core.TextDialog then
        Core.TextDialog({ title = L.RATE_TITLE:format(name), hint = L.RATE_HINT, text = text, readOnly = true,
            owner = ADDON })
    else
        for line in text:gmatch("[^\n]+") do ns.Print(line) end
    end
end

-- „Speichern“ beim Betrachten eines anderen Spielers (P3-ezTalent-04; Entscheidung des Nutzers vom 14.12.2026: „Gleiche
-- Klasse: übernehmen (Empfohlen)“): nur ein Baum deiner Klasse – er landet unter deiner Klasse (ctx.scope); ein Baum
-- einer anderen Klasse passt zu keiner Vorlage, die du übernehmen kannst. Gleiche Klasse heißt: derselbe Talentbaum wie
-- deine aktive Konfiguration (laut Client-Tabellen hat jede Klasse genau einen traitTree). → nil (erlaubt) | Grund
function UI.InspectSaveBlocker(ctx)
    if not (ctx and ctx.inspecting) then return nil end
    local own = Traits.TreeOfConfig(Traits.ClassConfigID())
    if own ~= nil and ctx.treeID == own then return nil end
    return L.BTN_SAVE_INSPECT_OTHER
end

function UI.Save(host)
    local ctx = UI.Context(host)
    if not (ctx and ctx.configID and ctx.treeID and ctx.scope) then ns.Print(L.APPLY_FAIL_noconfig) return end
    local blocked = UI.InspectSaveBlocker(ctx)
    if blocked then ns.Print(blocked) return end
    -- beim Betrachten wird der gezeigte Baum gespeichert, nie deine eigene Vorschau (sonst stünde sie unter dem Namen
    -- des fremden Baums)
    local plan = not ctx.inspecting and UI.ActivePlan(host, ctx) or nil
    -- Unveränderte Vorauswahl: als eigene Vorlage kopieren (unvollständig zugeordnet nur nach Rückfrage, T1)
    if plan and plan.kind == "preset" and not plan.edited and plan.preset then
        UI.CopyPreset(host, ctx, plan.preset)
        return
    end
    local default = (not ctx.inspecting and host.selected)
        or Templates.UniqueName(ctx.scope, plan and plan.name or L.TEMPLATE_DEFAULT_NAME)
    Core.AskText(L.ASK_NAME, default, function(text)
        local name = Templates.CleanName(text)
        if name == "" then return end
        local function Do()
            -- Mit Vorschau wird die Vorschau gespeichert (die Zahlen an den Talenten), sonst der Baum, wie er steht
            local snap, meta
            if plan then
                snap = { nodes = plan.tpl.nodes, choices = plan.tpl.choices, tree = ctx.treeID, order = plan.tpl.order,
                    orderFrom = plan.tpl.orderFrom, orderEdited = plan.tpl.orderEdited }
                local split = Plan.Split(plan, ctx)
                meta = { groups = #split > 0 and split or nil, tree = ctx.treeID,
                    primary = #split == 0 and plan.tpl.primary or nil }
            else
                snap = Traits.Snapshot(ctx.configID, ctx.treeID, false)
                meta = { groups = ctx.kind == "class" and Traits.Groups(ctx.configID, ctx.treeID) or nil, tree = ctx.treeID }
            end
            local saved = Templates.Save(ctx.scope, name, snap, meta)
            if saved then
                -- beim Betrachten bleibt deine Auswahl, wie sie war: die neue Vorlage gälte sonst als Vorschau gegen
                -- den fremden Baum und bliebe danach gemerkt
                if not ctx.inspecting then
                    host.selected, host.plan = saved, nil
                    UI.HoldPlan(host, ctx)
                    Plan.Remember(ctx, UI.ActivePlan(host, ctx))
                end
                ns.Print(L.SAVED:format(saved, Traits.Points(snap)))
            end
            UI.Refresh()
        end
        -- Jede vorhandene Vorlage nur nach Rückfrage überschreiben – auch die gerade gewählte (Tooltip BTN_SAVE_TIP)
        if Templates.Get(ctx.scope, name) then
            Core.Confirm(L.ASK_OVERWRITE:format(name), Do)
        else
            Do()
        end
    end, Templates.MAX_NAME)
end

-- Erinnerung nach dem Übernehmen einer unvollständig zugeordneten Vorschau: eigene Vorlage mit Kennzeichen (T1) oder
-- Vorauswahl, deren Talente der Client nicht alle kennt.
local function RemindPartial(plan)
    local tpl = plan.tpl
    if tpl.unmatched then
        ns.Print(L.APPLY_PARTIAL:format(tpl.unmatched, tpl.matchTotal or tpl.unmatched))
    elseif plan.kind == "preset" and plan.total and (plan.found or 0) < plan.total then
        ns.Print(L.APPLY_PARTIAL:format(plan.total - (plan.found or 0), plan.total))
    end
end

-- Warum es mit dieser Vorschau nichts zu übernehmen gibt: "unmatched" (Vorauswahl, von der kein Talent im Client
-- zugeordnet ist), "empty" (Plan ohne einen Punkt), sonst nil. Gegenprüfung 14.11.2026: Mit einer leeren Vorschau
-- setzte „Übernehmen“ nichts, empfahl aber „Zurücksetzen und übernehmen“ – und das setzte den ganzen Baum zurück,
-- ohne etwas zu verteilen. Beide Knöpfe sind deshalb gesperrt und nennen den Grund.
function UI.EmptyReason(plan)
    if not Plan.IsEmpty(plan) then return nil end
    if plan.kind == "preset" and plan.total and plan.total > 0 and (plan.found or 0) == 0 then return "unmatched" end
    return "empty"
end

-- Grund, warum „Übernehmen“ nicht geht ("select", "locked", "commit", "unmatched", "empty"), sonst nil. Gleiche
-- Prüfung für Knopf (gesperrt + Tooltip) und Klick.
function UI.ApplyBlocker(host, ctx)
    ctx = ctx or UI.Context(host)
    local plan = ctx and UI.ActivePlan(host, ctx)
    if not plan then return "select" end
    if ctx.locked then return "locked" end
    if ctx.committing then return "commit" end
    return UI.EmptyReason(plan)
end

local APPLY_BLOCK_TEXT = { select = "SELECT_FIRST", locked = "APPLY_LOCKED" }
local SHARED_BLOCK_TEXT = { commit = "COMMIT_BUSY" }    -- gleicher Satz für „Übernehmen“ und „Zurücksetzen und übernehmen“

-- Text zu einem Grund aus UI.ApplyBlocker bzw. UI.ResetBlocker. Kampf: ezCores Satz (T18-1); „unmatched“ nennt den Weg
-- zu „Talente erheben“ (Core.SettingsPathText, T18-18).
function UI.BlockerText(why, apply)
    if why == "combat" then return ns.CombatText() end
    if why == "unmatched" then return L.RESET_NO_unmatched:format(ns.SurveyPath()) end
    return L[SHARED_BLOCK_TEXT[why] or (apply and APPLY_BLOCK_TEXT[why]) or ("RESET_NO_" .. tostring(why))] or L.RESET_NO_noapi
end

-- Vermächtnis mit „Vor dem Übernehmen zurücksetzen“ (legacyReset): Grund, warum das Zurücksetzen hier nicht geht
-- ("norefund", "noapi", "noconfig"), sonst nil. Im Kampf nil – dann ändert „Übernehmen“ ohnehin nichts (T7-NT3,
-- Gesamtreview 18.11.2026: vorher rief ezTalent ResetTree auch an Bäumen, die Blizzard nicht erstattet).
function UI.LegacyResetBlocked(ctx)
    if not (ctx and ctx.kind == "legacy" and ns.Enabled("legacyReset")) then return nil end
    local ok, why = Traits.CanReset(ctx.configID, ctx.treeID)
    if ok or why == "combat" or why == "noconfig" then return nil end    -- noconfig meldet Traits.Apply selbst
    return why or "noapi"
end

-- „Übernehmen“: die Punkte der geladenen Vorschau gestaffelt in Blizzards Baum setzen, soweit Stufe und Punkte reichen.
function UI.Apply(host)
    local ctx = UI.Context(host)
    local plan = ctx and UI.ActivePlan(host, ctx)
    local blocker = UI.ApplyBlocker(host, ctx)
    if blocker then ns.Print(UI.BlockerText(blocker, true)) return end
    local name, tpl = plan.name, plan.tpl
    local noReset = UI.LegacyResetBlocked(ctx)
    local reset = ctx.kind == "legacy" and ns.Enabled("legacyReset") and not noReset
    local function Do()
        if noReset then ns.Print(L["APPLY_LEGACY_NORESET_" .. noReset] or L.APPLY_LEGACY_NORESET_noapi) end
        local result, why = Traits.Apply(ctx.configID, ctx.treeID, tpl, { reset = reset, frame = host.source() })
        if result then Templates.NoteApplied(ctx.scope, name, ctx.configID) end
        UI.ReportApply(ctx, name, result, why)
        if result then
            RemindPartial(plan)
            UI.OfferLinks(ctx, plan)
        end
        UI.Refresh()
    end
    -- Vermächtnis setzt vorher zurück: noch nicht übernommene Vorschau-Punkte gingen dabei verloren → erst nachfragen
    if reset and Traits.HasStaged(ctx.configID) then
        Core.Confirm(L.ASK_LEGACY_RESET:format(name), Do, { alert = true })
    else
        Do()
    end
end

---------------------------------------------------------------------------
-- Vorlage für die inaktive Spezialisierung vormerken (Nr. 29 der Entscheidung des Nutzers vom 16.11.2026, Frage 4 in
-- docs/roadmap/ezTalent.md – Empfehlung umgesetzt, Antwort offen). Blizzard sperrt den Baum der inaktiven
-- Spezialisierung; dort heißt „Übernehmen“ deshalb „Vormerken“: ezTalent merkt sich die geladene Vorschau samt
-- Konfiguration (ezTalentDB.chars[<Charakter>].queued, ohne Namen anderer). Ist diese Spezialisierung aktiv und das
-- Talentfenster offen, setzt ezTalent die Punkte wie „Übernehmen“ – nur als Vorschau, endgültig erst mit Blizzards Knopf.
-- Umkehrbar: ein zweiter Klick hebt die Vormerkung auf. Die Vormerkung trägt den Plan selbst (Plan.Record): Die
-- Vorschau ist je Klasse eine (Templates.ClassScope gilt für beide Spezialisierungen) – wer danach an der aktiven
-- Spezialisierung eine andere Vorschau lädt, behält die Vormerkung (Fund der Gegenprüfung 16.11.2026). Sie verfällt
-- nur, wenn es ihre Vorlage bzw. Vorauswahl nicht mehr gibt; ungespeicherte Änderungen werden nur nach Rückfrage verworfen.
---------------------------------------------------------------------------

-- Datensatz dieses Charakters über ns.CharRecord (Core.lua, eine Stelle): „queued“ wird als Ganzes ersetzt
local function QueueStore(create) return ns.CharRecord(create) end

-- Die Vormerkung dieses Charakters ({ config, name, kind, plan = Plan.Record(…) }) oder nil.
function UI.Queued()
    local c = QueueStore(false)
    local q = c and c.queued
    if type(q) ~= "table" or not tonumber(q.config) or type(q.name) ~= "string" then return nil end
    return q
end

function UI.SetQueued(rec)
    local c = QueueStore(rec ~= nil)
    if c then c.queued = rec end
end

-- Lässt sich die geladene Vorschau hier vormerken? (inaktive Spezialisierung, Vorschau mit Punkten)
function UI.CanQueue(host, ctx)
    ctx = ctx or UI.Context(host)
    local plan = ctx and ctx.inactive and UI.ActivePlan(host, ctx)
    return plan ~= nil and plan ~= false and UI.EmptyReason(plan) == nil
end

-- Ist genau diese Vorschau für diesen Baum vorgemerkt?
function UI.IsQueuedHere(host, ctx)
    ctx = ctx or UI.Context(host)
    local plan = ctx and UI.ActivePlan(host, ctx)
    local q = UI.Queued()
    return q ~= nil and plan ~= nil and q.config == ctx.configID and q.name == plan.name
end

-- Klick auf „Vormerken“ bzw. „Aufheben“.
function UI.ToggleQueue(host)
    local ctx = UI.Context(host)
    if not UI.CanQueue(host, ctx) then
        ns.Print(UI.BlockerText(UI.ApplyBlocker(host, ctx) or "locked", true))
        return
    end
    local plan = UI.ActivePlan(host, ctx)
    if UI.IsQueuedHere(host, ctx) then
        UI.SetQueued(nil)
        ns.Print(L.QUEUE_CANCELLED:format(plan.name or "?"))
    else
        UI.SetQueued(UI.QueueRecord(ctx, plan))
        ns.Print(L.QUEUE_SET:format(plan.name or "?"))
    end
    UI.Refresh()
end

-- Merkbare Vormerkung: Konfiguration und der Plan selbst (eigene Tabellen – spätere Vorschauen ändern sie nicht).
function UI.QueueRecord(ctx, plan)
    return { config = ctx.configID, name = plan.name or "?", kind = plan.kind, plan = Plan.Record(plan, true) }
end

-- Umbenannte eigene Vorlage: die Vormerkung folgt ihr (sonst verfiele sie, weil es den alten Namen nicht mehr gibt).
function UI.RenameQueued(old, new)
    local q = UI.Queued()
    local rec = q and type(q.plan) == "table" and q.plan
    if not (rec and rec.kind == "own" and rec.key == old and new) then return end
    rec.key, rec.name, q.name = new, new, new
end

-- Gleicher Plan mit gleichen Rängen? (dann verwirft das Laden der Vormerkung nichts)
local function SameMap(a, b)
    a, b = type(a) == "table" and a or {}, type(b) == "table" and b or {}
    for k, v in pairs(a) do if b[k] ~= v then return false end end
    for k, v in pairs(b) do if a[k] ~= v then return false end end
    return true
end

local function SamePlan(a, b)
    return type(a) == "table" and type(b) == "table" and a.kind == b.kind and a.key == b.key and a.name == b.name
        and SameMap(a.tpl and a.tpl.nodes, b.tpl and b.tpl.nodes) and SameMap(a.tpl and a.tpl.choices, b.tpl and b.tpl.choices)
end

-- Vormerkung ausführen, sobald ihr Baum aktiv und das Talentfenster offen ist (aus UI.Refresh). Im Kampf wartet sie
-- und wird nach dem Kampf angestoßen (T7-NT9, Gesamtreview 18.11.2026: vorher blieb sie liegen, bis zufällig ein
-- TRAIT_*-Ereignis kam); ebenso, solange Blizzards „Übernehmen“ läuft (T7-NT1 – danach kommt TRAIT_CONFIG_UPDATED).
-- Der Plan kommt aus der Vormerkung (UI.QueueRecord), nicht aus der gerade geladenen Vorschau; er wird als Vorschau
-- geladen und wie „Übernehmen“ gesetzt. Hat die geladene Vorschau ungespeicherte Änderungen, erst nach Rückfrage –
-- einmal je Öffnen des Talentfensters (host.queueAsked). Gelöscht wird die Vormerkung erst mit „Ja“ (T7-NT2: vorher
-- schon beim Fragen, ein „Nein“ verlor sie ohne Meldung) und erst, wenn der Baum beim „Ja“ noch frei ist; nach „Nein“
-- bleibt sie und kommt beim nächsten Öffnen wieder.
-- → true, wenn „Übernehmen“ lief
UI.QUEUE_COMBAT_KEY = "ezTalent.runQueued"

function UI.RunQueued(host)
    local q = UI.Queued()
    if not (q and host and host.kind == "class") or Read(host.parent, "IsVisible") ~= true then return false end
    local ctx = UI.Context(host)
    if not ctx or ctx.inspecting or ctx.locked or ctx.configID ~= tonumber(q.config) then return false end
    if ns.InCombat() == true then
        -- einen Takt später: läuft AfterCombat sofort (Kampf schon vorbei), ruft sich UI.Refresh nicht selbst auf
        Core.AfterCombat(function() C_Timer.After(0, function() UI.Refresh() end) end, UI.QUEUE_COMBAT_KEY, ADDON)
        return false
    end
    if ctx.committing or host.queueAsked == q then return false end
    local plan = Plan.FromRecord(q.plan, ctx)
    if not plan then
        UI.SetQueued(nil)
        ns.Print(L.QUEUE_GONE:format(q.name))
        return false
    end
    local function Run()
        if UI.Queued() ~= q then return end     -- inzwischen aufgehoben oder ersetzt
        -- „Ja“ kann später kommen als die Frage. Ist der Baum dann nicht frei (Kampf, Blizzards „Übernehmen“, anderer
        -- Reiter), bleibt die Vormerkung samt „Ja“ (host.queueYes) und läuft ohne zweite Rückfrage, sobald er es wieder
        -- ist (Gegenprüfung zu T7-NT2: vorher gelöscht, dann scheiterte „Übernehmen“, und die Vormerkung war weg;
        -- am anderen Reiter kam dazu fälschlich „Die Vorlage gibt es nicht mehr“)
        local now = UI.Context(host)
        if ns.InCombat() == true or not now or now.committing or now.locked or now.inspecting
            or now.configID ~= ctx.configID then
            host.queueAsked, host.queueYes = nil, q
            if ns.InCombat() == true then
                Core.AfterCombat(function() C_Timer.After(0, function() UI.Refresh() end) end, UI.QUEUE_COMBAT_KEY, ADDON)
            end
            return
        end
        UI.SetQueued(nil)
        host.queueAsked, host.queueYes = nil, nil
        host.selected = plan.kind == "own" and plan.key or nil
        host.plan = plan
        UI.HoldPlan(host, now)
        UI.MarkAdvice(now, plan)        -- eine eingelöste Vormerkung ist selbst gewählt (keine Herkunft aus der Empfehlung)
        Plan.Remember(now, plan)
        ns.Print(L.QUEUE_RUN:format(q.name))
        UI.Apply(host)
    end
    -- die Vorschau dieser Talentgruppe (seit 15.12.2026 je Gruppe, UI.ActivePlan): Ungespeicherte Änderungen der
    -- anderen Gruppe bleiben dort gemerkt, das Setzen der Vormerkung verwirft sie nicht – keine Rückfrage
    local current = UI.ActivePlan(host, ctx)
    if host.queueYes ~= q and current and current.scope == ctx.scope and current.edited and not SamePlan(current, plan) then
        -- je Frage ein eigenes Zeichen: stellt ezTalent dieselbe Frage neu (Fenster ohne Esc geschlossen, Dialog blieb
        -- stehen, wieder geöffnet), meldet ezCore der alten „replaced“ – das darf die neue, offene Frage nicht als
        -- „Nein“ werten (q ist dieselbe Tabelle aus der DB, host.queueAsked allein unterscheidet die Fragen nicht)
        local token = {}
        host.queueAsked, host.queueToken = q, token
        host.queueDeclined = nil
        -- „Nein“ (auch Esc, eine andere Frage an ihrer Stelle) meldet ezCore über onCancel: dann sagt der Kopf, dass
        -- die Vormerkung bis zum nächsten Öffnen wartet (vorher stand dort beides, weil „Nein“ nicht gemeldet wurde)
        Core.Confirm(L.ASK_QUEUE_DISCARD:format(q.name, current.name or "?", q.name), Run, { alert = true, owner = ADDON,
            onCancel = function()
                if host.queueAsked ~= q or host.queueToken ~= token then return end
                host.queueDeclined = q
                UI.Refresh()
            end })
        return false
    end
    Run()
    return UI.Queued() ~= q
end

-- „Zurücksetzen und anwenden“ (Klassentalente; Entscheidung des Nutzers 13.11.2026: „beides“): Grund, warum es nicht
-- geht, sonst nil. Gleiche Prüfung für Knopf (gesperrt + Tooltip) und Klick.
function UI.ResetBlocker(host, ctx)
    ctx = ctx or UI.Context(host)
    if not ctx or ctx.kind ~= "class" then return "noconfig" end
    local plan = UI.ActivePlan(host, ctx)
    if not plan then return "select" end
    -- leere Vorschau: Zurücksetzen nähme alle Punkte weg und verteilte nichts
    local empty = UI.EmptyReason(plan)
    if empty then return empty end
    if ctx.locked then return "locked" end
    if ctx.committing then return "commit" end
    local ok, why = Traits.CanReset(ctx.configID, ctx.treeID)
    if not ok then return why or "noapi" end
    return nil
end

function UI.ResetApply(host)
    local ctx = UI.Context(host)
    local blocker = UI.ResetBlocker(host, ctx)
    if blocker then ns.Print(UI.BlockerText(blocker)) return end
    local plan = UI.ActivePlan(host, ctx)
    local name, tpl = plan.name, plan.tpl
    Core.Confirm(L.ASK_RESET_APPLY:format(name), function()
        -- Zwischen Rückfrage und Klick kann der Kampf begonnen oder die Spezialisierung gewechselt haben
        local again = UI.Context(host)
        local why = UI.ResetBlocker(host, again)
        if why then ns.Print(UI.BlockerText(why)) return end
        local result, fail = Traits.Apply(again.configID, again.treeID, tpl,
            { reset = true, byCurrency = true, frame = host.source() })
        if result then Templates.NoteApplied(again.scope, name, again.configID) end
        UI.ReportApply(again, name, result, fail)
        if result then
            RemindPartial(plan)
            UI.OfferLinks(again, plan)
        end
        UI.Refresh()
    end, { alert = true })
end

-- Datum aus den Daten (JJJJ-MM-TT) in der Schreibweise des Clients: ezCores Kalendertag (Core.IsoDayText, eine Stelle
-- für alle Module, Leitlinie 2; Folgepunkt der Fix-Runde vom 05.12.2026). Die Funktion bleibt als Weiterleitung
-- (Leitlinie 8), ezTalent ruft sie an rund 20 Stellen.
function UI.Date(iso)
    return Core.IsoDayText(iso)
end

local GRADE_TONE = { checked = "good", single = "gold", unchecked = "bad" }   -- ns.TONES (Design-System 2.5, Welle 22)

function UI.GradeText(preset)
    local grade = type(preset) == "table" and preset.grade or "unchecked"
    -- Berechnet (Welle 21): Farbe über das Design-System (Core.Style), nicht als eigener Farbcode
    if grade == "computed" then
        -- vorläufig (Welle 24): aus den Client-Tabellen ohne gemessene Grundwerte – schon in der Liste sichtbar
        local provisional = type(preset.computed) == "table" and preset.computed.provisional
        return UI.StyleText("highlight", provisional and L.PRESET_GRADE_computed_PROVISIONAL or L.PRESET_GRADE_computed)
    end
    return ns.Tone(GRADE_TONE[grade], L["PRESET_GRADE_" .. grade] or L.PRESET_GRADE_unchecked)
end

-- Text in einer Farb-Rolle des Design-Systems (docs/design-system.md 2.5); ohne Core.Style unverändert.
function UI.StyleText(role, text)
    local style = Core.Style
    if type(style) == "table" and type(style.ColorText) == "function" then return style.ColorText(role, text) end
    return text
end

-- Zeilen zur Herkunft einer berechneten Verteilung (Welle 21): berechnet am …, Annahmen, Quelle der Werte und – bei
-- einer Abweichung – die Grundverteilung; eine vorläufige (computed.provisional, Welle 24) nennt das zuerst:
-- „Vorläufig – Grundwerte geschätzt“ (Leitlinie 11). Leer für recherchierte Vorauswahl.
function UI.ComputedLines(preset)
    local lines = {}
    local info = Templates.IsComputed(preset) and type(preset.computed) == "table" and preset.computed
    if not info then return lines end
    if info.provisional then lines[#lines + 1] = UI.StyleText("highlight", L.PRESET_COMPUTED_PROVISIONAL) end
    local function Lang(field)
        if type(field) ~= "table" then return type(field) == "string" and field or nil end
        return (Core.IsGerman() and field.de) or field.en or field.de
    end
    if preset.variantOf then
        for _, other in ipairs(Templates.Presets()) do
            if other.key == preset.variantOf then
                lines[#lines + 1] = L.PRESET_COMPUTED_VARIANT:format(Templates.PresetName(other))
            end
        end
    end
    lines[#lines + 1] = L.PRESET_COMPUTED_AT:format(UI.Date(info.date), tostring(info.model or "?"), tostring(info.build or "?"))
    -- „%s“ in den Annahmen ist der geltende Befehl (tools/talent_sim.lua schreibt keinen festen Kurzbefehl; T18-2, D3)
    local assume, values = ns.CmdText(Lang(info.assumptions)), Lang(info.values)
    if assume then lines[#lines + 1] = L.PRESET_COMPUTED_ASSUME:format(assume) end
    if values then lines[#lines + 1] = UI.StyleText("gray", L.PRESET_COMPUTED_VALUES:format(values)) end
    return lines
end

-- Passende Rotationen einer Vorauswahl für den Tooltip („Vorlagen“ und „Empfehlung“; n:m, 24.11.2026): die Vorgabe zuerst.
-- Ohne Zuordnung der Grund (Core.RotationBuilds). → Text | nil ohne ezCombat
function UI.RotationTip(preset, all)
    if type(preset) ~= "table" then return nil end
    local list = Templates.RotationsForBuild(preset.key, nil, all)
    if not list then return nil end
    if #list == 0 then return Core.RotationBuilds.WhyBuild(Core.PlayerClass(), preset.key) or L.ROTATION_NONE end
    local names, default = {}, Templates.DefaultRotation(preset.key)
    for i, rotation in ipairs(list) do
        names[i] = (rotation.name or rotation.key) .. (#list > 1 and rotation.key == default and (" (" .. L.ROTATION_DEFAULT .. ")") or "")
    end
    return L.ROTATIONS_TIP:format(table.concat(names, ", "))
end

-- Kategorie einer Vorauswahl für die Listenzeile: wofür sie gedacht ist („Leveln, Solo“, „Dungeon, Raid“, „Tank“ …).
-- Zwecke aus Advice.Purposes – dieselbe Quelle wie Empfehlung und ezGear (Paket 3, A5, 02.12.2026); Namen aus
-- Advice.PurposeName (Zwecke aus ezCore, Paket S4).
function UI.PresetCategory(preset)
    local labels = {}
    for _, p in ipairs(Advice.Purposes(preset)) do
        labels[#labels + 1] = Advice.PurposeName(p)
    end
    return table.concat(labels, ", ")
end

-- Zwecke ohne recherchierten Baum der Klasse (Gesamtreview 18.11.2026, T14-5; Leitlinie 11 „nie stumm“): Leveln und
-- PvP, wenn keine recherchierte Vorauswahl (ohne „Berechnet“) sie nennt. → Text „Leveln, PvP“ oder nil
-- Eine Auswahl aus den Zwecken von ezCore (Core.Content); die Prüfung zweck0312 stellt sicher, dass es Zwecke sind.
UI.PRESET_GAP_PURPOSES = { "leveling", "pvp" }
function UI.PresetGaps(presets)
    local has = {}
    for _, preset in ipairs(type(presets) == "table" and presets or {}) do
        if not Templates.IsComputed(preset) then
            for _, p in ipairs(Advice.Purposes(preset)) do has[p] = true end
        end
    end
    local labels = {}
    for _, p in ipairs(UI.PRESET_GAP_PURPOSES) do
        if not has[p] then labels[#labels + 1] = Advice.PurposeName(p) end
    end
    return #labels > 0 and table.concat(labels, ", ") or nil
end

-- Kurzer Zweck in einem Halbsatz, aus den Angaben der Vorauswahl abgeleitet (Rolle vor Inhalt): Tank, Heiler,
-- Schaden zum Stufen oder Schaden in der Gruppe; dazu „auch zum Stufen“ bzw. „kann eine zweite Rolle“. Allein oder in
-- der Gruppe: die Gruppe des Zwecks laut ezCore (Core.Content.Group, Paket S4; vorher Leveln/Solo und Dungeon/Raid hier).
-- Ohne Rolle entscheidet die Gruppe des ersten Zwecks: der eigene steht vorn, Zwecke einer entfallenen gleichen
-- Abweichung hängt tools/talent_sim.lua hinten an (M.AddPurpose; Rest 2 aus Paket 3, Entscheidung des Nutzers vom
-- 03.12.2026 „A: Zweck anhängen“) – „Furor (berechnet)“ mit angehängtem Leveln bleibt „viel Schaden in der Gruppe, auch
-- zum Stufen“. Recherchierte Vorlagen nennen „allein“ vor „Gruppe“ (Presets.lua), für sie ändert das nichts.
function UI.PresetWhy(preset)
    local has, first = {}, nil
    for _, p in ipairs(Advice.Purposes(preset)) do
        has[p] = true
        first = first or Core.Content.Group(p)
    end
    local role = has.tank and "tank" or has.healer and "healer" or nil
    local key = role or (first == "alone" and "leveling") or (first == "group" and "group") or nil
    if not key then return "" end
    local text = L["PRESET_WHY_" .. key]
    if key ~= "leveling" and has.leveling then text = text .. ", " .. L.PRESET_WHY_also_leveling end
    if has.hybrid then text = text .. ", " .. L.PRESET_WHY_hybrid end
    return text
end

-- Listenzeile einer Vorauswahl: Name · Kategorie · Verteilung · kurzer Zweck (Wunsch des Nutzers, Spieltest
-- 14.11.2026: „mit name, kategorie, talent(verteilung) oder so, so dass jeder dau ungefähr weiß wofür und weshalb“),
-- dahinter die Einstufung und – falls nötig – das Kennzeichen der Zuordnung.
-- Seit dem Spieltest vom 15.11.2026 steht das in zwei Zeilen: Hauptzeile der Name, Unterzeile UI.PresetRowSub. Diese
-- Fassung (alles in einer Zeile) bleibt für Texte außerhalb der Liste.
function UI.PresetRowText(preset, found, total)
    return Templates.PresetName(preset) .. " · " .. UI.PresetRowSub(preset, found, total)
end

-- Unterzeile einer Vorauswahl: Kategorie · Verteilung · kurzer Zweck · Einstufung, dahinter falls nötig das Kennzeichen
-- der Zuordnung und „Hotfix-Vermerk“ (der Vermerk selbst steht im Tooltip – vorher als eigene orange Dauerzeile).
function UI.PresetRowSub(preset, found, total)
    local parts = {}
    local category, why = UI.PresetCategory(preset), UI.PresetWhy(preset)
    if category ~= "" then parts[#parts + 1] = category end
    if preset.split then parts[#parts + 1] = preset.split end
    if why ~= "" then parts[#parts + 1] = why end
    parts[#parts + 1] = UI.GradeText(preset)
    local tag = UI.MatchTag(found, total)
    if tag then parts[#parts + 1] = tag end
    if #Templates.PresetHotfixes(nil, preset) > 0 then parts[#parts + 1] = ns.Tone("orange", L.PRESET_HOTFIX_TAG) end
    return table.concat(parts, " · ")
end

-- Namen der Websites einer Vorauswahl, jede einmal („Icy Veins, Mobalytics“).
function UI.SourceSites(preset)
    local names, seen = {}, {}
    for _, src in ipairs(type(preset) == "table" and preset.sources or {}) do
        local site = ns.PRESET_SITES and ns.PRESET_SITES[src.site]
        local name = site and site.name or tostring(src.site or "?")
        if not seen[name] then
            seen[name] = true
            names[#names + 1] = name
        end
    end
    return names
end

-- Art einer Quelle samt Vermerk („im Kern gleich; Stand nur über die Sitemap belegt“).
local function SourceRole(src)
    local role = L["PRESET_ROLE_" .. tostring(src.role)] or tostring(src.role or "")
    if src.note and L["PRESET_NOTE_" .. src.note] then role = role .. "; " .. L["PRESET_NOTE_" .. src.note] end
    return role
end

-- Quellen einer Vorauswahl als kurze Zeilen ohne Adresse: „Icy Veins – Stand 04.11.2026, punktgenau“.
function UI.SourceLines(preset)
    local lines = {}
    for _, src in ipairs(type(preset) == "table" and preset.sources or {}) do
        local site = ns.PRESET_SITES and ns.PRESET_SITES[src.site]
        lines[#lines + 1] = L.PRESET_SOURCE_LINE:format(site and site.name or tostring(src.site or "?"), UI.Date(src.stand),
            SourceRole(src))
    end
    return lines
end

-- Punkte einer Vorauswahl, die nicht aus ihren Quellen stammen, sondern aus ezTalents Rechenmodell (preset.model,
-- Presets.lua; Leitlinie 11: jede Angabe nennt ihre Quelle) – „Gleichgewicht – Raid“ nach dem Talent-Hotfix vom
-- 25.11.2026. Namen wie im Client (Templates.ClientTalentName; entfallene Talente über ihre Zauber-ID, sonst englisch).
-- → Zeile ohne Farbe oder nil
function UI.ModelLine(preset)
    local model = type(preset) == "table" and preset.model
    if type(model) ~= "table" then return nil end
    local chosen, points = {}, 0
    for _, en in ipairs(model.talents or {}) do
        for _, t in ipairs(preset.talents or {}) do
            if t[3] == en then
                local ranks = tonumber(t[2]) or 0
                chosen[#chosen + 1] = L.PRESET_MODEL_ITEM:format(Templates.ClientTalentName(t), ranks)
                points = points + ranks
                break
            end
        end
    end
    if #chosen == 0 then return nil end
    local instead = {}
    for _, old in ipairs(model.instead or {}) do
        local name = type(old[3]) == "number" and Core.SpellName(old[3]) or nil
        if type(name) ~= "string" or name == "" then name = tostring(old[1] or "?") end
        instead[#instead + 1] = L.PRESET_MODEL_ITEM:format(name, tonumber(old[2]) or 0)
    end
    return L.PRESET_MODEL:format(points, table.concat(chosen, ", "), table.concat(instead, ", "), UI.Date(model.hotfix))
end

-- Quellen mit voller Adresse als Text zum Kopieren (ezCores Textfenster) – die Adressen stehen nicht mehr im Tooltip.
function UI.ShowSources(preset)
    local lines = { L.PRESET_SOURCES:format(UI.Date(preset.read)), "" }
    for i, src in ipairs(preset.sources or {}) do
        lines[#lines + 1] = UI.SourceLines(preset)[i]
        lines[#lines + 1] = Templates.SourceURL(src) or "?"
        lines[#lines + 1] = ""
    end
    local model = UI.ModelLine(preset)
    if model then lines[#lines + 1] = model end
    local text = table.concat(lines, "\n")
    if Core.TextDialog then
        Core.TextDialog({ title = L.SOURCES_TITLE:format(Templates.PresetName(preset)), hint = L.SOURCES_HINT, text = text,
            readOnly = true, owner = ADDON })
    else
        for line in text:gmatch("[^\n]+") do ns.Print(line) end
    end
end

-- Tooltip einer Vorauswahl – kurz: Zweck, Einstufung, Zuordnung im Client, Hotfix-Vermerke, Namen der Quellen.
-- Die Quellen mit Stand und Art stehen in der Liste unter der geladenen Vorauswahl, die Adressen zeigt „Quellen mit
-- Adressen zeigen »“ (UI.ShowSources) – vorher standen alle Adressen im Tooltip und zogen ihn bis zum Bildschirmrand.
-- how (freiwillig): { spell, pos, name } aus Templates.ResolvePreset – wie viele Talente über welchen Weg.
-- inspecting (freiwillig): Baum eines betrachteten Spielers – die letzte Zeile nennt dann den Grund der Sperre.
function UI.PresetTip(preset, found, total, missing, how, rotations, inspecting)
    local lines = {}
    local grade = preset.grade or "unchecked"
    local category, why, raid = UI.PresetCategory(preset), UI.PresetWhy(preset), false
    for _, p in ipairs(Advice.Purposes(preset)) do
        if p == "raid" then raid = true end
    end
    if category ~= "" then
        lines[#lines + 1] = L.PRESET_PURPOSE:format(category) .. (why ~= "" and (" – " .. why) or "")
    end
    if preset.split then lines[#lines + 1] = L.PRESET_SPLIT:format(preset.split) end
    lines[#lines + 1] = ns.Tone(GRADE_TONE[grade], L["PRESET_GRADE_" .. grade .. "_TIP"] or "")
    -- Punkte nach dem Rechenmodell statt aus den Quellen: direkt unter der Einstufung, die sonst „punktgenau“ sagt
    local model = UI.ModelLine(preset)
    if model then lines[#lines + 1] = ns.Tone("orange", model) end
    if raid then lines[#lines + 1] = L.PRESET_RAID_THEORY end
    for _, line in ipairs(UI.ComputedLines(preset)) do lines[#lines + 1] = line end
    lines[#lines + 1] = UI.RotationTip(preset, rotations)
    if total and total > 0 then
        lines[#lines + 1] = L.PRESET_MATCH:format(found or 0, total)
        if how and (how.name or 0) > 0 then lines[#lines + 1] = L.PRESET_MATCH_NAMES:format(how.name) end
        -- fehlt alles, wäre die Liste nur die ganze Vorauswahl – dann sagt es die Zeile darunter
        if missing and #missing > 0 and (found or 0) > 0 then
            lines[#lines + 1] = L.PRESET_MATCH_MISSING:format(UI.JoinNames(missing, UI.TIP_NAMES))
        end
        if UI.MatchTag(found, total) then
            lines[#lines + 1] = UI.MatchTag(found, total) .. " – "
                .. ((found or 0) > 0 and L.PRESET_PARTIAL_TIP or L.PRESET_UNMATCHED_TIP)
            lines[#lines + 1] = ns.SurveyHint()
        end
    end
    local fixes = Templates.PresetHotfixes(nil, preset)
    -- ein Vermerk: eigene Zeile; mehrere (seit dem Nachlesen am 22.11.2026 bis zu vier je Baum): eine Zeile, damit der
    -- Tooltip kurz bleibt
    if #fixes == 1 then
        lines[#lines + 1] = ns.Tone("orange", L.PRESET_HOTFIX:format(fixes[1].name, UI.Date(fixes[1].date)))
    elseif #fixes > 1 then
        local items = {}
        for _, fix in ipairs(fixes) do items[#items + 1] = L.PRESET_HOTFIX_ITEM:format(fix.name, UI.Date(fix.date)) end
        lines[#lines + 1] = ns.Tone("orange", L.PRESET_HOTFIX_LIST:format(table.concat(items, ", ")))
    end
    -- Erklärung und Quelle des Vermerks (vorher im Tooltip der eigenen Zeile unter dem Baum). Berechnete Verteilungen
    -- (seit dem 15.12.2026 mit eigenen Vermerken) haben keine älteren Quellen: Sie sind aus den Client-Tabellen
    -- berechnet, Werte mit build also eingerechnet – sofern die Verteilung auf demselben Build steht.
    local computed = Templates.IsComputed(preset)
    local computedBuild = computed and ns.COMPUTED_META and ns.COMPUTED_META.build
    if #fixes > 0 then
        lines[#lines + 1] = ns.Tone("hint", (computed and L.PRESET_HOTFIX_TIP_COMPUTED or L.PRESET_HOTFIX_TIP)
            :format(UI.Date(ns.PRESET_HOTFIX_READ)))
    end
    -- zweite Quelle: die Client-Tabellen des Builds (Leitlinie 12) – je Build die Talente, deren Werte dort stehen
    local byBuild, builds = {}, {}
    for _, fix in ipairs(fixes) do
        if fix.build then
            if not byBuild[fix.build] then byBuild[fix.build] = {}; builds[#builds + 1] = fix.build end
            table.insert(byBuild[fix.build], fix.name)
        end
    end
    for _, build in ipairs(builds) do
        local text = (computedBuild == build) and L.PRESET_HOTFIX_CLIENT_COMPUTED or L.PRESET_HOTFIX_CLIENT
        lines[#lines + 1] = ns.Tone("hint", text:format(UI.JoinNames(byBuild[build], UI.TIP_NAMES), build))
    end
    local sites = UI.SourceSites(preset)
    if #sites > 0 then
        lines[#lines + 1] = L.PRESET_SOURCES_SHORT:format(table.concat(sites, ", "), UI.Date(preset.read))
    end
    -- beim Betrachten eines anderen Spielers lädt der Klick nichts (UI.ClickPreset): der Grund statt „Klick lädt …“,
    -- wie am gesperrten Knopf „Anpassen“ (P3-ezTalent-04)
    lines[#lines + 1] = inspecting and ns.Tone("bad", L.INSPECT_BLOCKED) or L.PRESET_TIP
    return table.concat(lines, "\n")
end

-- Namen aufzählen, höchstens limit, dann „und n weitere“.
function UI.JoinNames(names, limit)
    limit = limit or 8
    local out, more = {}, nil
    for i, n in ipairs(names or {}) do
        if i > limit then
            more = ezCore.More(#names - limit, true)
            break
        end
        out[#out + 1] = n
    end
    return table.concat(out, ", ") .. (more and (" " .. more) or "")
end

-- Kennzeichen der Zuordnung einer Vorauswahl (T1): nil bei vollständiger Zuordnung bzw. ohne Talentliste.
function UI.MatchTag(found, total)
    if not (total and total > 0) or (found or 0) >= total then return nil end
    if (found or 0) == 0 then return ns.Tone("bad", L.PRESET_UNMATCHED) end
    return ns.Tone("orange", L.PRESET_PARTIAL)
end

function UI.CopyPreset(host, ctx, preset, partial)
    local name, why, found, total, missing = Templates.CopyPreset(nil, preset, ctx.configID, ctx.treeID,
        { partial = partial })
    if not name then
        if why == "nomatch" then
            ns.Print(L.PRESET_COPY_NONE:format(Templates.PresetName(preset)))
        elseif why == "partial" then
            -- Nie still eine Teilvorlage: erst nach Rückfrage mit „x von y“ und den fehlenden Talenten
            Core.Confirm(L.ASK_PRESET_PARTIAL:format(Templates.PresetName(preset), found or 0, total or 0,
                UI.JoinNames(missing)), function() UI.CopyPreset(host, UI.Context(host) or ctx, preset, true) end,
                { alert = true })
        end
        return
    end
    host.selected, host.plan = name, nil
    UI.HoldPlan(host, ctx)
    Plan.Remember(ctx, UI.ActivePlan(host, ctx))
    if total then
        -- EINE Zeile wie beim Laden (UI.PresetLoadLine), die fehlenden Talente gekürzt auf fünf Namen
        local text = L.PRESET_COPIED:format(Templates.PresetName(preset), name, found or 0, total)
        if missing and #missing > 0 then text = text .. " " .. L.PRESET_COPY_MISSING:format(UI.JoinNames(missing, 5)) end
        ns.Print(text)
    end
    UI.Refresh()
end

function UI.Share(host)
    local ctx = UI.Context(host)
    local name = Selected(host, ctx or {})
    if not name then ns.Print(L.SELECT_FIRST) return end
    local text = Templates.Export(ctx.scope, name)
    if not text then return end
    Core.TextDialog({ title = L.SHARE_TITLE:format(name), hint = L.SHARE_HINT, text = text, select = true,
        readOnly = true, owner = ADDON })
end

function UI.Import(host)
    local ctx = UI.Context(host)
    if not (ctx and ctx.scope) then return end
    Core.TextDialog({ title = L.IMPORT_TITLE, hint = L.IMPORT_HINT, text = "", accept = true, owner = ADDON,
        onAccept = function(text)
            local name, why = Templates.Import(text, ctx.scope)
            if not name then
                ns.Print(L["IMPORT_FAIL_" .. tostring(why)] or L.IMPORT_FAIL_format)
                return false
            end
            host.selected, host.plan = name, nil
            UI.HoldPlan(host, ctx)
            Plan.Remember(ctx, UI.ActivePlan(host, ctx))
            ns.Print(L.IMPORTED:format(name))
            UI.Refresh()
        end })
end

function UI.Rename(host)
    local ctx = UI.Context(host)
    local name = Selected(host, ctx or {})
    if not name then ns.Print(L.SELECT_FIRST) return end
    Core.AskText(L.ASK_RENAME, name, function(text)
        local ok, why = Templates.Rename(ctx.scope, name, text)
        if ok then
            host.selected = Templates.CleanName(text)
            -- die geladene Vorschau (samt ungespeicherten Änderungen) gehört weiter zu dieser Vorlage
            if host.plan and host.plan.kind == "own" and host.plan.key == name then
                host.plan.key, host.plan.name = host.selected, host.selected
            end
            UI.RenameQueued(name, host.selected)
            -- gemerkte Vorschau der anderen Talentgruppe, die die Vorlage nennt (seit 15.12.2026 je Gruppe)
            Plan.RenameRemembered(ctx.scope, name, host.selected)
            Plan.Remember(ctx, UI.ActivePlan(host, ctx))
        else
            ns.Print(L["RENAME_FAIL_" .. tostring(why)] or "")
        end
        UI.Refresh()
    end, Templates.MAX_NAME)
end

function UI.Delete(host)
    local ctx = UI.Context(host)
    local name = Selected(host, ctx or {})
    if not name then ns.Print(L.SELECT_FIRST) return end
    Core.Confirm(L.ASK_DELETE:format(name), function()
        Templates.Delete(ctx.scope, name)
        host.selected, host.plan = nil, nil
        Plan.Remember(ctx, nil)
        UI.Refresh()
    end, { alert = true })
end

---------------------------------------------------------------------------
-- Ausrüstungsset und Leistenprofil zur Vorlage (TL-02, VP-36; Frage 19 – Empfehlung umgesetzt, Antwort offen)
---------------------------------------------------------------------------

-- Texte je Feld; seit Welle 27 (Zweig modul/eztalent-menue) auch die des Menüs zur Wahl: Abschnitt (group, groupTip),
-- Tooltip je Eintrag (entryTip), Quelle (source, grau über L.SOURCES_ACCORDING) und Verwalten im Modul (manage).
-- Funde des code-reviewers vor dem Merge: Titelzeile ohne „»“ (title; „»“ zeigt nur an der Zeile im Seitenteil, dass
-- ein Klick ein Menü öffnet), eigener Tooltip für „Noch nichts angelegt“ (emptyTip; tip spricht von der Zeile darüber
-- im Seitenteil), Chatzeile, wenn das Modul sein Werkzeug nicht öffnen konnte (openFail).
local LINK_TEXT = {
    gear = { pick = "LINK_GEAR_PICK", use = "LINK_GEAR_USE", named = "LINK_GEAR_NAMED", tip = "LINK_GEAR_TIP",
        useTip = "LINK_GEAR_USE_TIP", gone = "LINK_GEAR_GONE", group = "LINK_GEAR_GROUP", groupTip = "LINK_GEAR_GROUP_TIP",
        entryTip = "LINK_GEAR_ENTRY_TIP", source = "LINK_GEAR_SOURCE", title = "LINK_GEAR_TITLE", emptyTip = "LINK_GEAR_EMPTY_TIP" },
    bars = { pick = "LINK_BARS_PICK", use = "LINK_BARS_USE", named = "LINK_BARS_NAMED", tip = "LINK_BARS_TIP",
        useTip = "LINK_BARS_USE_TIP", gone = "LINK_BARS_GONE", group = "LINK_BARS_NOCLASS", groupTip = "LINK_BARS_GROUP_TIP",
        entryTip = "LINK_BARS_ENTRY_TIP", source = "LINK_BARS_SOURCE", manage = "LINK_BARS_MANAGE",
        manageTip = "LINK_BARS_MANAGE_TIP", title = "LINK_BARS_TITLE", emptyTip = "LINK_BARS_EMPTY_TIP",
        openFail = "LINK_BARS_OPEN_FAIL", noModule = "LINK_BARS_NO_MODULE" },
}

--[[
    Symbole des Menüs zur Wahl an EINER Stelle (Welle 27, Zweig modul/eztalent-menue; Wunsch des Nutzers vom 16.11.2026
    „+ eztalente … also das menü“, Stil wie das ezMap-Menü, Design-System 2.3: Rolle line über ezCores Core.Menu.Icon).
    Quellen in dieser Reihenfolge (Leitlinien 1 und 11), keine eigenen Bilddateien:
      1. Blizzards Bild derselben Sache zur Laufzeit: das Bild eines Sets aus Blizzards Ausrüstungsmanager
         (C_EquipmentSet.GetEquipmentSetInfo über ezGears Sets), das Klassensymbol eines Profils über Blizzards Atlas
         „classicon-<klasse>“ bzw. Blizzards Datei Interface\Icons\ClassIcon_<Klasse>.
      2. Blizzards Datei für das Feld: dieselbe, die das Modul zeigt (Leistenprofile: ezMacros Werkzeug „Leisten-Profile“,
         ezMacro/Profiles.lua), für Sets ein Brustteil.
      3. ezCores Fragezeichen (Core.Menu.ICON_FALLBACK, über Core.Menu.Icon) – nie ein leeres Feld.
    UI.LINK_ICON[schlüssel] = Angabe für Core.Menu.Icon (file: eine Datei oder eine Liste); UI.LinkIcon(feld, eintrag)
    → Angabe je Eintrag.
    Das Buch der Leistenprofile bildet ezMacros Symbol des Werkzeugs „Leisten-Profile“ nach (ezMacro/Profiles.lua) –
    liefert ezMacro es über seine Schnittstelle, entfällt die Kopie (docs/roadmap/ezTalent.md, „Wartet auf ezGear und
    ezMacro“).
    „keins“ nimmt ezCores Symbol „nichts“ (Core.Menu.ICON_ALL_OFF) zur Laufzeit – keine Kopie hier (Leitlinie 2).
    Leisten-Layout aus der Rotation (15.12.2026): Blizzards Taschenuhr, wie ezCombats Reiter „Rotation“ im Zauberbuch.
]]
UI.LINK_ICON = {
    gear = { file = { "Interface\\Icons\\INV_Chest_Chain" }, crop = true },
    bars = { file = { "Interface\\Icons\\INV_Misc_Book_09", "Interface\\Icons\\INV_Misc_Book_11" }, crop = true },
    layout = { file = { "Interface\\Icons\\INV_Misc_PocketWatch_01" }, crop = true },
    gone = { atlas = "services-icon-warning", file = "Interface\\DialogFrame\\UI-Dialog-Icon-AlertNew" },
    info = { file = "Interface\\Common\\help-i" },
}

function UI.LinkIcon(field, entry)
    local base = UI.LINK_ICON[field] or UI.LINK_ICON.info
    if type(entry) ~= "table" then return base end
    local files, atlas = {}, base.atlas
    if field == "gear" and entry.icon ~= nil then files[1] = entry.icon end
    local class = entry.class
    if field == "bars" and type(class) == "string" and class:find("^%u+$") then
        atlas = "classicon-" .. class:lower()
        files[#files + 1] = "Interface\\Icons\\ClassIcon_" .. class:sub(1, 1) .. class:sub(2):lower()
    end
    -- base.file: eine Datei oder eine Liste (gone, info: eine; Fund des code-reviewers – ipairs auf eine Zeichenkette warf)
    local own = type(base.file) == "table" and base.file or { base.file }
    for _, file in ipairs(own) do files[#files + 1] = file end
    return { atlas = atlas, file = files, crop = true }
end

-- Abschnitte des Menüs (datengetrieben): { { title, icon, tip, entries } | { title, icon, tip, subs = { { title, icon,
-- entries } … } } }. Sets: ein Abschnitt. Profile nach der Klasse, mit der sie gespeichert wurden: eigene Klasse, ohne
-- Klasse, andere Klassen je in einem Untermenü (statt einer langen Liste); leere Abschnitte fehlen. Nennt ezMacro die
-- Klasse nicht (ältere Fassung ohne ProfileList, Templates.LinkHasClass), ein Abschnitt „Leistenprofile“ statt
-- „Profile ohne Klasse“ – die Klasse ist dann unbekannt, nicht leer (Fund des code-reviewers vor dem Merge).
function UI.LinkGroups(field, entries)
    local texts = LINK_TEXT[field]
    if field ~= "bars" then
        return { { title = L[texts.group], icon = UI.LinkIcon(field), tip = L[texts.groupTip], entries = entries } }
    end
    if not Templates.LinkHasClass(field) then
        if #entries == 0 then return {} end
        return { { title = L.LINK_BARS_GROUP, icon = UI.LinkIcon(field), tip = L.LINK_BARS_ALL_TIP, entries = entries } }
    end
    local mine = Core.PlayerClass()
    local own, none, other, classes = {}, {}, {}, {}
    for _, entry in ipairs(entries) do
        local class = entry.class
        if not class then
            none[#none + 1] = entry
        elseif class == mine then
            own[#own + 1] = entry
        else
            if not other[class] then
                other[class] = {}
                classes[#classes + 1] = class
            end
            table.insert(other[class], entry)
        end
    end
    local groups = {}
    if #own > 0 then
        groups[#groups + 1] = { title = L.LINK_BARS_OWN:format(Core.ClassName(mine) or mine),
            icon = UI.LinkIcon(field, { class = mine }), tip = L[texts.groupTip], entries = own }
    end
    if #none > 0 then
        groups[#groups + 1] = { title = L[texts.group], icon = UI.LinkIcon(field), tip = L[texts.groupTip], entries = none }
    end
    if #classes > 0 then
        local function Name(class) return Core.ClassName(class) or class end
        table.sort(classes, function(a, b) return Name(a) < Name(b) end)
        local subs = {}
        for i, class in ipairs(classes) do
            subs[i] = { title = Name(class), icon = UI.LinkIcon(field, { class = class }), entries = other[class] }
        end
        groups[#groups + 1] = { title = L.LINK_BARS_OTHER, icon = UI.LinkIcon(field), tip = L[texts.groupTip], subs = subs }
    end
    return groups
end

-- Nach „Übernehmen“ (nur eigene Vorlagen der Klassentalente): Set und Profil der Vorlage im Chat nennen – angelegt
-- bzw. geladen wird erst mit der Zeile im Seitenteil; was es im Modul nicht mehr gibt, wird nicht genannt. → Zahl der
-- genannten
function UI.OfferLinks(ctx, plan)
    if not (ctx and ctx.kind == "class" and type(plan) == "table" and plan.kind == "own") then return 0 end
    local tpl = Templates.Get(ctx.scope, plan.key)
    if not tpl then return 0 end
    local parts = {}
    for _, field in ipairs(Templates.LINKS) do
        if tpl[field] and Templates.LinkKnown(field, tpl[field]) then parts[#parts + 1] = L[LINK_TEXT[field].named]:format(tpl[field]) end
    end
    -- Leisten-Layout aus der Rotation der Vorlage (15.12.2026): nur, wenn ezBars und eine passende Rotation da sind
    if tpl.barsLayout then
        local rotation = Templates.LayoutRotation(ctx.scope, plan.key, ctx)
        if rotation then parts[#parts + 1] = L.LINK_LAYOUT_NAMED:format(rotation.name or tostring(rotation.key)) end
    end
    if #parts > 0 then ns.Print(L.APPLY_LINKS:format(table.concat(parts, ", "))) end
    return #parts
end

--[[
    „Leisten zur Vorlage“ – Leistenprofil oder Leisten-Layout aus der Rotation der Vorlage (15.12.2026; ezBars T6,
    Sammelfrage nach Runde 3, Punkt e). Das Menü zur Wahl bekommt einen Abschnitt „Leisten-Layout (ezBars)“ mit dem
    Eintrag „Aus der Rotation der Vorlage“; fehlt ezBars oder ezCombat oder passt keine Rotation, steht er grau mit
    Grund (Leitlinie 11). Unter der Vorlage steht dann „Leisten-Layout aus „…“ ablegen“: ezBars fragt nach, sichert
    und legt nur außerhalb des Kampfes ab (Templates.UseLayout). ezTalent fasst keine Aktionsplätze an.
    UI.LINK_LAYOUT: Wert des Eintrags im Menü (ein „|“ kommt in keinem Profilnamen vor, Templates.CleanLink).
]]
UI.LINK_LAYOUT = "|layout"

-- Stand der Wahl „Leisten-Layout aus der Rotation“ für die gewählte eigene Vorlage → { on (gewählt), rotation, how
-- ("chosen" | "first"), why (Grund ohne Rotation: "bars" | "combat" | "rotation" | "missing") } | nil (keine Vorlage)
function UI.LayoutState(host, ctx)
    ctx = ctx or UI.Context(host)
    local name = ctx and Selected(host, ctx)
    local tpl = name and Templates.Get(ctx.scope, name)
    if not tpl then return nil end
    local rotation, how = Templates.LayoutRotation(ctx.scope, name, ctx)
    if rotation then return { on = tpl.barsLayout == true, rotation = rotation, how = how } end
    return { on = tpl.barsLayout == true, why = how or "rotation" }
end

-- Name der Rotation für die Anzeige
local function LayoutName(rotation) return rotation and (rotation.name or tostring(rotation.key)) or nil end

-- Wert der Zeile „Leisten zur Vorlage: … »“ bzw. der Titelzeile des Menüs
function UI.BarsValue(tpl, state)
    if type(tpl) ~= "table" then return L.LINK_NONE end
    if tpl.bars then return tpl.bars end
    if tpl.barsLayout then
        local name = LayoutName(state and state.rotation)
        return name and L.LINK_LAYOUT_VALUE:format(name) or L.LINK_LAYOUT_VALUE_ANY
    end
    return L.LINK_NONE
end

-- Leisten-Layout wählen und neu zeichnen.
function UI.SetBarsLayout(host)
    local ctx = UI.Context(host)
    local name = ctx and Selected(host, ctx)
    if not name then return false end
    local ok = Templates.SetBarsLayout(ctx.scope, name, true)
    UI.Refresh()
    return ok
end

-- Leisten-Layout ablegen (Klick auf die Zeile): ezBars fragt nach. → true, wenn ezBars gefragt hat
function UI.UseLayout(host)
    local state = UI.LayoutState(host)
    if not (state and state.on) then return false end
    if not state.rotation then
        ns.Print(L["LINK_LAYOUT_WHY_" .. tostring(state.why) .. "_TIP"] or L.LINK_LAYOUT_FAILED)
        return false
    end
    local ok, why = Templates.UseLayout(state.rotation.key)
    if not ok and why == "bars" then ns.Print(L.LINK_LAYOUT_WHY_bars_TIP) end
    if not ok and why == "failed" then ns.Print(L.LINK_LAYOUT_FAILED) end
    return ok
end

-- Abschnitt „Leisten-Layout (ezBars)“ im Menü zur Wahl der Leisten: ein Eintrag, grau mit Grund, wo es nicht geht.
-- Ausgrauen über Blizzards SetEnabled am Menüeintrag (wie ezMap); kennt er es nicht, bleibt er klickbar und die
-- Erklärung steht im Tooltip.
local function LayoutMenu(root, host, state, Get)
    local Menu = Core.Menu
    local source = L.SOURCES_ACCORDING:format(L.LINK_LAYOUT_SOURCE)
    local section = Menu.Section(root, L.LINK_LAYOUT_GROUP, { icon = UI.LINK_ICON.layout, tip = L.LINK_LAYOUT_GROUP_TIP,
        source = source })
    local name = LayoutName(state and state.rotation)
    local text = name and L.LINK_LAYOUT_ENTRY_NAMED:format(name) or L.LINK_LAYOUT_ENTRY
    local radio = Menu.Radio(section, text, Get, function() UI.SetBarsLayout(host) end, UI.LINK_LAYOUT)
    Menu.Icon(radio, UI.LINK_ICON.layout)
    if name then
        Menu.Tip(radio, text, L.LINK_LAYOUT_ENTRY_TIP .. "\n" .. L["LINK_LAYOUT_HOW_" .. tostring(state.how)], source)
        return radio
    end
    local why = state and state.why or "rotation"
    Menu.Tip(radio, L.LINK_LAYOUT_BLOCKED:format(L["LINK_LAYOUT_WHY_" .. why] or why),
        L["LINK_LAYOUT_WHY_" .. why .. "_TIP"] or L.LINK_LAYOUT_ENTRY_TIP, source)
    if type(radio) == "table" and type(radio.SetEnabled) == "function" then pcall(radio.SetEnabled, radio, false) end
    return radio
end

-- Wahl setzen (nil: keins) und neu zeichnen.
function UI.SetLink(host, field, value)
    local ctx = UI.Context(host)
    local name = ctx and Selected(host, ctx)
    if not name then return false end
    local ok = Templates.SetLink(ctx.scope, name, field, value)
    UI.Refresh()
    return ok
end

-- Inhalt des Menüs zur Wahl (Welle 27, Zweig modul/eztalent-menue): Titelzeile mit dem Symbol des Felds, „keins“,
-- ein gemerkter Name, den es nicht mehr gibt (Warnsymbol), dann die Abschnitte aus UI.LinkGroups mit Überschrift
-- (Core.Menu.Section) – je Eintrag ein Symbol (UI.LinkIcon) und ein Tooltip nach Design-System 2.7 (Titel,
-- Beschreibung, Quelle grau). Zuletzt „Verwalten“ im Modul, wo es eine Schnittstelle gibt. Die Wahl landet über
-- UI.SetLink in der Vorlage (ezTalentDB, bleibt nach /reload). entries: Templates.LinkEntries(feld); nil ohne das Modul
-- (Leisten ohne ezMacro: nur „keins“, ein gemerktes Profil mit dem Grund „ezMacro fehlt“ und das Leisten-Layout). Für
-- die Leisten seit 15.12.2026 nach „keins“ der Abschnitt „Leisten-Layout (ezBars)“ (LayoutMenu); state: UI.LayoutState,
-- ohne Angabe neu bestimmt.
function UI.BuildLinkMenu(root, host, field, current, entries, state)
    local Menu = Core.Menu
    local texts = LINK_TEXT[field]
    local source = L.SOURCES_ACCORDING:format(L[texts.source])
    local mine = Core.PlayerClass()
    if field == "bars" then state = state or UI.LayoutState(host) end
    local layoutOn = field == "bars" and state and state.on and not current
    local function Get() return (layoutOn and UI.LINK_LAYOUT) or current or false end
    local function Value()
        if layoutOn then return UI.BarsValue({ barsLayout = true }, state) end
        return current or L.LINK_NONE
    end
    local function Entry(parent, entry)
        local radio = Menu.Radio(parent, entry.name, Get, function() UI.SetLink(host, field, entry.name) end, entry.name)
        Menu.Icon(radio, UI.LinkIcon(field, entry))
        local tip = L[texts.entryTip]
        if entry.equipped then tip = tip .. " " .. L.LINK_GEAR_EQUIPPED end
        if entry.class and entry.class ~= mine then tip = tip .. " " .. L.LINK_BARS_CLASS:format(Core.ClassName(entry.class) or entry.class) end
        Menu.Tip(radio, entry.name, tip, source)
        return radio
    end
    Menu.Icon(Menu.Title(root, L[texts.title]:format(Value())), UI.LinkIcon(field))
    local none = Menu.Radio(root, L.LINK_NONE, Get, function() UI.SetLink(host, field, nil) end, false)
    Menu.Icon(none, Menu.ICON_ALL_OFF)     -- „nichts“: ezCores Symbol (SSOT), zur Laufzeit gelesen
    Menu.Tip(none, L.LINK_NONE, L.LINK_NONE_TIP)
    local known = false
    for _, entry in ipairs(entries or {}) do if entry.name == current then known = true end end
    -- ohne das Modul (Leisten mit ezBars, aber ohne ezMacro) steht ein gemerkter Name auch hier – gewählt, mit Grund,
    -- damit er sich mit „keins“ sichtbar lösen lässt
    if current and not known then
        local gone = Menu.Radio(root, L.LINK_GONE_ENTRY:format(current), Get, function() UI.SetLink(host, field, current) end, current)
        Menu.Icon(gone, UI.LINK_ICON.gone)
        if entries or not texts.noModule then
            Menu.Tip(gone, L[texts.gone]:format(current), L.LINK_GONE_ENTRY_TIP, source)
        else
            Menu.Tip(gone, L[texts.noModule]:format(current), L[texts.noModule .. "_ENTRY_TIP"])
        end
    end
    if field == "bars" and state then LayoutMenu(root, host, state, Get) end
    if not entries then return end         -- ohne das Modul (ezMacro): keine Profile, kein „Verwalten“
    for _, group in ipairs(UI.LinkGroups(field, entries)) do
        local section = Menu.Section(root, group.title, { icon = group.icon, tip = group.tip, source = source })
        for _, entry in ipairs(group.entries or {}) do Entry(section, entry) end
        for _, sub in ipairs(group.subs or {}) do
            local button = Menu.Icon(Menu.Button(section, sub.title), sub.icon)
            Menu.Tip(button, sub.title, L[texts.groupTip], source)
            for _, entry in ipairs(sub.entries) do Entry(button, entry) end
        end
    end
    if #entries == 0 then
        local empty = Menu.Button(root, L.LINK_EMPTY, function() end)
        Menu.Icon(empty, UI.LINK_ICON.info)
        Menu.Tip(empty, L.LINK_EMPTY, L[texts.emptyTip], source)
    end
    if texts.manage and Templates.CanOpenLink(field) then
        Menu.Divider(root)
        local manage = Menu.Button(root, L[texts.manage], function()
            if not Templates.OpenLink(field) then ns.Print(L[texts.openFail]) end
        end)
        Menu.Icon(manage, UI.LinkIcon(field))
        Menu.Tip(manage, L[texts.manage], L[texts.manageTip], source)
    end
end

-- Auswahl über Blizzards Menü (Core.Menu, Inhalt: UI.BuildLinkMenu): „keins“ und alle Sets bzw. Profile. Ohne Menü
-- wechselt jeder Klick zum nächsten Eintrag (keins » erstes » zweites … » keins).
-- Leisten (seit 15.12.2026): auch ohne ezMacro, wenn ezBars da ist (dann nur „keins“ und das Leisten-Layout); ohne
-- Menü kommt das Leisten-Layout nach den Profilen dran, wenn es geht.
function UI.PickLink(host, owner, field)
    local ctx = UI.Context(host)
    local name = ctx and Selected(host, ctx)
    local tpl = name and Templates.Get(ctx.scope, name)
    if not tpl then return false end
    local choices = Templates.LinkChoices(field)
    -- wie UI.LinkLines: mit ezBars, oder eine schon getroffene Wahl (dann zum Lösen mit „keins“)
    local layout = field == "bars" and (Templates.LayoutAPI() ~= nil or tpl.barsLayout == true)
    if not (choices or layout) then return false end
    local current = tpl[field]
    local state = field == "bars" and UI.LayoutState(host, ctx) or nil
    local Menu = Core.Menu
    local opened = Menu and Menu.Open and Menu.Open(owner, function(root)
        UI.BuildLinkMenu(root, host, field, current, choices and (Templates.LinkEntries(field) or {}) or nil, state)
    end)
    if opened then return true end
    local cycle = {}
    for i, choice in ipairs(choices or {}) do cycle[i] = choice end
    if state and state.rotation then cycle[#cycle + 1] = UI.LINK_LAYOUT end
    local now = (field == "bars" and tpl.barsLayout and not current) and UI.LINK_LAYOUT or current
    local nextValue, at = cycle[1], nil
    for i, choice in ipairs(cycle) do if choice == now then at = i end end
    if at then nextValue = cycle[at + 1] end
    if nextValue == UI.LINK_LAYOUT then return UI.SetBarsLayout(host) end
    return UI.SetLink(host, field, nextValue)
end

-- Set anlegen bzw. Profil laden (Klick auf die Zeile).
function UI.UseLink(host, field)
    local ctx = UI.Context(host)
    local name = ctx and Selected(host, ctx)
    local tpl = name and Templates.Get(ctx.scope, name)
    if not (tpl and tpl[field]) then return false end
    if Templates.LinkKnown(field, tpl[field]) == false then        -- gelöscht oder umbenannt: sagen statt still nichts
        ns.Print(L[LINK_TEXT[field].gone]:format(tpl[field]) .. ".")
        return false
    end
    local ok, why = Templates.UseLink(field, tpl[field])
    if not ok and why == "module" then ns.Print(L.LINK_NO_MODULE) end
    return ok
end

-- Zeile zum Leisten-Layout aus der Rotation unter der gewählten Vorlage (15.12.2026): „… ablegen“, sonst grau mit Grund
-- (ezBars, ezCombat, keine passende Rotation, schon so belegt, nichts abzulegen).
function UI.LayoutLine(host, state, Add)
    if not state.rotation then
        local why = state.why or "rotation"
        local text = L.LINK_LAYOUT_BLOCKED:format(L["LINK_LAYOUT_WHY_" .. why] or why)
        Add({ text = ns.Tone("hint", text), indent = UI.ENTRY_INDENT, tipTitle = text,
            tip = L["LINK_LAYOUT_WHY_" .. why .. "_TIP"] or L.LINK_LAYOUT_ENTRY_TIP })
        return
    end
    local name = LayoutName(state.rotation)
    local plan, why = Templates.LayoutPlan(state.rotation.key)
    local how = L["LINK_LAYOUT_HOW_" .. tostring(state.how)] or ""
    if not plan then
        local text = L.LINK_LAYOUT_PLAN_FAIL:format(name)
        local reason = (type(why) == "string" and why ~= "failed" and why ~= "bars") and why or L.LINK_LAYOUT_PLAN_FAIL_TIP
        Add({ text = ns.Tone("hint", text), indent = UI.ENTRY_INDENT, tipTitle = text, tip = reason })
        return
    end
    if plan.same or (tonumber(plan.count) or 0) == 0 then
        local text = (plan.same and L.LINK_LAYOUT_SAME or L.LINK_LAYOUT_EMPTY):format(name)
        Add({ text = ns.Tone("hint", text), indent = UI.ENTRY_INDENT, tipTitle = text,
            tip = (plan.same and L.LINK_LAYOUT_SAME_TIP or L.LINK_LAYOUT_EMPTY_TIP) .. "\n" .. how })
        return
    end
    local text = L.LINK_LAYOUT_USE:format(name)
    local pages = type(plan.pages) == "table" and #plan.pages or 0
    Add({ text = text, indent = UI.ENTRY_INDENT, tipTitle = text,
        tip = L.LINK_LAYOUT_USE_TIP .. "\n\n" .. L.LINK_LAYOUT_PLAN:format(tonumber(plan.count) or 0, pages,
            tonumber(plan.new) or 0, tonumber(plan.moved) or 0) .. "\n" .. how,
        onClick = function() UI.UseLayout(host) end })
end

-- Zeilen unter der gewählten eigenen Vorlage: wählen (»), anlegen bzw. laden – je nur mit dem Modul (ohne keine Felder).
-- Gibt es den gemerkten Namen nicht mehr, steht statt „anlegen“ bzw. „laden“ grau, dass er fehlt. Leisten seit
-- 15.12.2026 auch mit ezBars allein (Leisten-Layout aus der Rotation, UI.LayoutLine).
function UI.LinkLines(host, ctx, Add)
    if ctx.kind ~= "class" then return end
    local name = Selected(host, ctx)
    local tpl = name and Templates.Get(ctx.scope, name)
    if not tpl then return end
    for _, field in ipairs(Templates.LINKS) do
        local module = Templates.LinkChoices(field) ~= nil
        -- Leisten-Layout: mit ezBars, und eine schon getroffene Wahl auch ohne – dann grau mit Grund
        local layout = field == "bars" and (Templates.LayoutAPI() ~= nil or tpl.barsLayout == true)
        if module or layout then
            local texts = LINK_TEXT[field]
            local state = field == "bars" and UI.LayoutState(host, ctx) or nil
            if tpl[field] and module and Templates.LinkKnown(field, tpl[field]) then
                Add({ text = L[texts.use]:format(tpl[field]), indent = UI.ENTRY_INDENT, tipTitle = L[texts.use]:format(tpl[field]),
                    tip = L[texts.useTip], onClick = function() UI.UseLink(host, field) end })
            elseif tpl[field] and module then
                Add({ text = ns.Tone("hint", L[texts.gone]:format(tpl[field])), indent = UI.ENTRY_INDENT,
                    tipTitle = L[texts.gone]:format(tpl[field]), tip = L.LINK_GONE_TIP })
            elseif tpl[field] and texts.noModule then
                -- gemerktes Leistenprofil, ezMacro fehlt (ezBars da): grau mit Grund statt nur des Namens (Leitlinie 11)
                local text = L[texts.noModule]:format(tpl[field])
                Add({ text = ns.Tone("hint", text), indent = UI.ENTRY_INDENT, tipTitle = text, tip = L[texts.noModule .. "_TIP"] })
            elseif field == "bars" and tpl.barsLayout and state then
                UI.LayoutLine(host, state, Add)
            end
            local value = field == "bars" and UI.BarsValue(tpl, state) or (tpl[field] or L.LINK_NONE)
            Add({ text = ns.Tone("hint", L[texts.pick]:format(value)), indent = UI.ENTRY_INDENT,
                tipTitle = L[texts.pick]:format(value), tip = L[texts.tip],
                onClick = function(row) UI.PickLink(host, row, field) end })
        end
    end
end

-- Klick auf eine Rotation: in ezCombat wählen (feste Wahl für diesen Charakter).
function UI.PickRotation(rotation)
    if not Templates.SelectRotation(rotation) then
        ns.Print(L.ROTATION_REFUSED:format(rotation.name or rotation.key))
        UI.Refresh()
        return false
    end
    ns.Print(L.ROTATION_SELECTED:format(rotation.name or rotation.key))
    UI.Refresh()
    return true
end

-- Abschnitt „Passende Rotationen (ezCombat)“ im Seitenteil „Vorlagen“ (n:m, 24.11.2026): jede Rotation zu dem, was im
-- Fenster liegt (Vorschau oder übernommene Verteilung), je Zeile anklickbar; die Vorgabe steht vorn, die in ezCombat
-- gewählte ist markiert. Nichts ohne ezCombat, ohne Punkte und beim Betrachten (fremde Klasse).
function UI.RotationLines(host, ctx, plan, Add)
    if ctx.inspecting then return end
    local list, build = Templates.RotationsForPlan(plan, ctx)
    if not list then return end
    Add({ text = L.ROTATIONS_TITLE, font = UI.FONTS.section, before = UI.SECTION_GAP - UI.ENTRY_GAP, section = true,
        tipTitle = L.ROTATIONS_TITLE, tip = L.ROTATIONS_TITLE_TIP })
    if #list == 0 then
        local why = build and Core.RotationBuilds.WhyBuild(Core.PlayerClass(), build)
        Add({ text = why or L.ROTATION_NONE, font = UI.FONTS.sub, indent = UI.ENTRY_INDENT, gap = UI.ENTRY_GAP })
        return
    end
    local chosen, auto = Templates.SelectedRotation()
    local default = build and Templates.DefaultRotation(build) or nil
    for _, rotation in ipairs(list) do
        local parts = {}
        if #list > 1 and default ~= nil and rotation.key == default then parts[#parts + 1] = L.ROTATION_DEFAULT end
        if Templates.IsOwnRotation(rotation) then parts[#parts + 1] = L.ROTATION_OWN end
        if rotation.key == chosen then parts[#parts + 1] = auto and L.ROTATION_BY_TREE or L.ROTATION_CHOSEN end
        local tip = L.ROTATION_ROW_TIP
        if rotation.how then tip = rotation.how .. "\n" .. tip end
        Add({ text = (rotation.name or rotation.key) .. " »", sub = table.concat(parts, " · "), font = UI.FONTS.row,
            indent = UI.ENTRY_INDENT, gap = UI.ENTRY_GAP, selected = rotation.key == chosen and not auto,
            tipTitle = rotation.name or rotation.key, tip = tip, tipWide = true, rotation = rotation.key,
            onClick = function() UI.PickRotation(rotation) end })
    end
end

-- Zeilen des Seitenteils „Vorlagen“ (ohne Rahmen – auch für die Tests).
-- Quellen einer geladenen Vorauswahl auf- bzw. zuklappen (Zeile „Quellen und Stand »“ unter dem Eintrag).
function UI.ToggleSources(host, key)
    host.sourcesOpen = host.sourcesOpen ~= key and key or nil
    UI.Refresh()
end

-- Zeilen des Seitenteils „Vorlagen“ (ohne Rahmen – auch für die Tests). Gliederung nach dem Spieltest vom 15.11.2026:
-- „Aktuelle Verteilung“, Abschnitt „Eigene Vorlagen“, Abschnitt „Vorauswahl“ – je mit Überschrift und Abstand; je
-- Eintrag die Hauptzeile (Name) und höchstens eine Unterzeile (text/sub). Hinweise (Hotfix-Vermerke, Zuordnung) stehen
-- im Tooltip des Eintrags, die Quellen der geladenen Vorauswahl klappen unter ihr auf. Der Hinweis auf einen fremden
-- Planer steht im Kopf (UI.HeadLines).
function UI.TemplateLines(host, ctx)
    local lines = {}
    local function Add(line) lines[#lines + 1] = line end
    local entry = UI.FONTS.row

    -- Was in den Baum geladen ist, ist markiert: „Aktuelle Verteilung“ (keine Vorschau), eine eigene Vorlage oder
    -- eine Vorauswahl. Ein Klick lädt – kopiert oder gesetzt wird dabei nichts.
    local plan = UI.ActivePlan(host, ctx)
    local currentSub
    if ctx.kind == "class" then
        local groups = Traits.Groups(ctx.configID, ctx.treeID)
        if #groups > 0 then currentSub = Traits.GroupText(groups) end
    end
    Add({ text = L.ROW_CURRENT, sub = currentSub, font = entry, selected = plan == nil, tipTitle = L.ROW_CURRENT,
        tip = L.ROW_CURRENT_TIP, gap = UI.ENTRY_GAP, onClick = function() UI.SelectCurrent(host) end })

    Add({ text = L.TEMPLATES_OWN, font = UI.FONTS.section, before = UI.SECTION_GAP - UI.ENTRY_GAP, section = true })
    local names = Templates.Names(ctx.scope)
    local selected = Selected(host, ctx)
    local fails = Templates.remapFail[ctx.scope] or {}
    for _, name in ipairs(names) do
        local tpl = Templates.Get(ctx.scope, name)
        -- Unterzeile: Verteilung · Punkte · Zustand (wie die Vorauswahl)
        local parts = {}
        if tpl.groups and #tpl.groups > 0 then parts[#parts + 1] = table.concat(tpl.groups, "/") end
        parts[#parts + 1] = L.TEMPLATE_POINTS:format(tpl.points or Traits.Points(tpl))
        local tip = L.TEMPLATE_ROW_TIP
        if tpl.unmatched then      -- aus einer nur teilweise zugeordneten Vorauswahl kopiert (T1)
            local found = (tpl.matchTotal or tpl.unmatched) - tpl.unmatched
            parts[#parts + 1] = UI.MatchTag(found, tpl.matchTotal)
            tip = tip .. "\n\n" .. L.PRESET_MATCH:format(found, tpl.matchTotal) .. "\n" .. L.TEMPLATE_PARTIAL_TIP
            if fails[name] then tip = tip .. "\n" .. ns.Tone("orange", L.REMAP_TIP:format(Templates.RemapWhy(fails[name]))) end
        end
        if tpl.order then parts[#parts + 1] = L.TEMPLATE_ORDER_SHORT:format(#tpl.order) end
        -- Reihenfolge der Punkte (TL-01), Set und Leistenprofil (TL-02): im Tooltip mit Quelle
        if tpl.order then tip = tip .. "\n\n" .. L.TEMPLATE_ORDER_TIP:format(#tpl.order, Plan.OrderSource(tpl)) end
        for _, field in ipairs(Templates.LINKS) do
            if tpl[field] then tip = tip .. "\n" .. L[LINK_TEXT[field].named]:format(tpl[field]) end
        end
        -- Leisten-Layout aus der Rotation (15.12.2026): die Rotation wird erst unter der gewählten Vorlage bestimmt
        if tpl.barsLayout then tip = tip .. "\n" .. L.LINK_LAYOUT_VALUE_ANY end
        Add({ text = name, sub = table.concat(parts, " · "), font = entry, indent = UI.ENTRY_INDENT, selected = name == selected,
            tipTitle = name, tip = tip, tipWide = true, gap = UI.ENTRY_GAP, onClick = function() UI.SelectOwn(host, name) end })
    end
    if #names == 0 then Add({ text = L.TEMPLATES_NONE, font = UI.FONTS.sub, indent = UI.ENTRY_INDENT, gap = UI.ENTRY_GAP }) end

    if ctx.kind == "class" then
        UI.RotationLines(host, ctx, plan, Add)
        UI.LinkLines(host, ctx, Add)
        Add({ text = L.PRESETS_TITLE, font = UI.FONTS.section, before = UI.SECTION_GAP - UI.ENTRY_GAP, section = true })
        local presets = Templates.Presets()
        local index = #presets > 0 and Templates.PresetIndex(ctx.configID, ctx.treeID) or nil
        local rotations = #presets > 0 and Templates.AllRotations() or nil      -- für die Tooltips, einmal je Zeichnen
        local computedShown = false
        -- im eigenen Baum gilt der Haken „Auf meine Punkte rechnen“ auch hier – dieselbe Bedingung wie der Klick
        -- (UI.ClickPreset: UI.AdviceContext)
        local ownPoints = Advice.Answers().ownPoints == true and UI.AdviceContext(host) ~= nil
        local gaps = #presets > 0 and UI.PresetGaps(presets) or nil
        local function AddGaps()
            if not gaps then return end
            Add({ text = L.PRESETS_GAP:format(gaps), font = UI.FONTS.note, indent = UI.ENTRY_INDENT, gap = UI.ENTRY_GAP,
                tipTitle = L.PRESETS_TITLE, tip = L.PRESETS_GAP_TIP })
            gaps = nil
        end
        for _, preset in ipairs(presets) do
            -- Berechnete Verteilungen (Welle 21) stehen hinter den recherchierten unter eigener Überschrift
            if Templates.IsComputed(preset) and not computedShown then
                AddGaps()   -- T14-5: Lücken der recherchierten Bäume vor „Berechnet“
                computedShown = true
                -- Erklärung der berechneten Verteilungen am Abschnitt (vorher im Tooltip des Schalters computedPresets)
                Add({ text = L.COMPUTED_TITLE, font = UI.FONTS.section, before = UI.SECTION_GAP - UI.ENTRY_GAP, section = true,
                    tipTitle = L.COMPUTED_TITLE, tip = L.COMPUTED_TITLE_TIP })
            end
            local found, total, missing, how
            if type(preset.talents) == "table" then
                local _
                _, found, total, missing, how = Templates.ResolvePreset(preset, ctx.configID, ctx.treeID, index)
            end
            local loaded = UI.PresetLoaded(plan, preset)
            local tip = UI.PresetTip(preset, found, total, missing, how, rotations, ctx.inspecting)
            -- Haken „Auf meine Punkte rechnen“: was ein Klick lädt, wie in „Empfehlung“ (UI.AdviceTip)
            if ownPoints and Templates.IsComputed(preset) then tip = tip .. "\n" .. ns.Tone("gold", L.ADVICE_TIP_LOAD_OWN) end
            Add({ text = Templates.PresetName(preset), sub = UI.PresetRowSub(preset, found, total), font = entry,
                indent = UI.ENTRY_INDENT, tipTitle = Templates.PresetName(preset), selected = loaded, gap = UI.ENTRY_GAP,
                tip = tip, tipWide = true, onClick = function() UI.ClickPreset(host, preset) end })
            -- Unter der geladenen Vorauswahl: ihre Quellen zum Aufklappen (mit Stand und Art, ohne Adressen) und der Weg
            -- zu den Adressen
            if loaded and type(preset.sources) == "table" and #preset.sources > 0 then
                local open = host.sourcesOpen == preset.key
                Add({ text = (open and L.SOURCES_TOGGLE_OPEN or L.SOURCES_TOGGLE):format(#preset.sources),
                    font = UI.FONTS.note, indent = UI.DETAIL_INDENT, gap = UI.ENTRY_GAP, tipTitle = L.SOURCES_TOGGLE_TITLE,
                    tip = L.SOURCES_TOGGLE_TIP:format(UI.Date(preset.read)),
                    onClick = function() UI.ToggleSources(host, preset.key) end })
                if open then
                    Add({ text = L.PRESET_SOURCES:format(UI.Date(preset.read)), font = UI.FONTS.sub, indent = UI.DEEP_INDENT })
                    for _, line in ipairs(UI.SourceLines(preset)) do
                        Add({ text = line, font = UI.FONTS.sub, indent = UI.DEEP_INDENT })
                    end
                    Add({ text = L.SOURCES_SHOW, font = UI.FONTS.note, indent = UI.DEEP_INDENT, gap = UI.ENTRY_GAP,
                        tipTitle = L.SOURCES_SHOW, tip = L.SOURCES_SHOW_TIP, onClick = function() UI.ShowSources(preset) end })
                end
            end
        end
        AddGaps()
        if #presets == 0 then Add({ text = L.PRESETS_NONE, font = UI.FONTS.sub, indent = UI.ENTRY_INDENT }) end
    end
    return lines
end

-- Satz zu einem gesperrten Baum: betrachteter Spieler (HEAD_INSPECT, P3-ezTalent-04) oder nicht aktive Spezialisierung.
-- ctx.locked bleibt für die Sperren unverändert (Betrachten ist auch gesperrt).
function UI.LockedText(ctx)
    return ctx and ctx.inspecting and L.HEAD_INSPECT or L.HEAD_LOCKED
end

-- Kopfzeile: Punkte und Vorschau-Hinweis.
function UI.HeadText(ctx)
    local parts = {}
    if ctx.kind == "class" then
        local groups = Traits.Groups(ctx.configID, ctx.treeID)
        if #groups > 0 then parts[#parts + 1] = L.HEAD_TREES:format(Traits.GroupText(groups)) end
        -- betrachteter Spieler: ein eigener Satz statt „Diese Spezialisierung ist nicht aktiv“ (P3-ezTalent-04)
        if ctx.locked then parts[#parts + 1] = UI.LockedText(ctx) end
    else
        local free, _, total = Traits.Currency(ctx.configID, ctx.treeID)
        if free then parts[#parts + 1] = L.HEAD_FREE:format(free, total) end
    end
    if Traits.HasStaged(ctx.configID) then parts[#parts + 1] = ns.Tone("gold", L.HEAD_STAGED) end
    if #parts == 0 then parts[1] = Traits.Available() and L.HEAD_EMPTY or L.HEAD_NOAPI end
    return table.concat(parts, "\n")
end

-- Zeile zur Reihenfolge der Punkte (TL-01, VP-57): nächster Schritt mit Quelle, „alle gesetzt“, beim Anpassen ohne
-- Reihenfolge der Hinweis, dass die Klicks sie festlegen. → Text oder nil
function UI.OrderText(plan, ctx, points, editing)
    local order = plan.tpl.order
    if type(order) ~= "table" or #order == 0 then
        -- der Hinweis nennt die Meldung beim Stufenaufstieg – die gibt es nur für Klassentalente
        return editing and type(ctx) == "table" and ctx.kind == "class" and ns.Tone("hint", L.PLAN_ORDER_HINT) or nil
    end
    local source = Plan.OrderSource(plan.tpl)
    local step = Plan.NextStep(plan, ctx)
    local text
    if step then
        text = L.PLAN_ORDER_NEXT:format(step.name, step.step, step.total, source)
    else
        text = L.PLAN_ORDER_DONE:format(#order, source)
    end
    if points and #order < points then text = text .. " " .. L.PLAN_ORDER_PART:format(#order, points) end
    return ns.Tone("next", text)
end

-- Alle Angaben zur geladenen Vorschau: Name, Verteilung, Fortschritt im Baum, was fehlt – und wie man sie bedient.
-- Seit dem Spieltest vom 15.11.2026 stehen sie im Tooltip des Knopfs „?“ („Einzelheiten“); der Kopf selbst zeigt die
-- kurze Fassung aus UI.HeadLines. noLegend = true: ohne die Zeile mit den Farben (die zeigt der Tooltip als Legende).
function UI.PlanText(host, ctx, noLegend)
    local plan = UI.ActivePlan(host, ctx)
    if not plan then return nil end
    local lines = {}
    -- Vorauswahl ohne jede Zuordnung: Die Vorschau ist leer – statt „0 von 0“ sagen, warum, und was hilft
    if plan.kind == "preset" and plan.total and plan.total > 0 and (plan.found or 0) == 0 then
        return table.concat({ L.PLAN_HEAD_EMPTY:format(plan.name or "?"), ns.Tone("bad", L.PRESET_UNMATCHED_TIP),
            ns.SurveyHint() }, "\n")
    end
    local split, points = Plan.Split(plan, ctx), Plan.Points(plan)
    if #split > 0 then
        lines[#lines + 1] = L.PLAN_HEAD_SPLIT:format(plan.name or "?", table.concat(split, "/"), points)
    else
        lines[#lines + 1] = L.PLAN_HEAD:format(plan.name or "?", points)
    end
    if plan.kind == "preset" and plan.total and plan.total > 0 and (plan.found or 0) < plan.total then
        lines[#lines + 1] = ns.Tone("orange", L.PLAN_MATCH:format(plan.found or 0, plan.total, UI.JoinNames(plan.missing, 4)))
    end
    -- Regeln des Baums (TL-10): Gesamtpunkte und was so nicht geht – schon beim Planen, nicht erst beim Übernehmen
    local check = Plan.Check(plan, ctx)
    if check.over then
        lines[#lines + 1] = ns.Tone("bad", L.PLAN_TOTAL_OVER:format(check.points, check.max))
    elseif check.max then
        lines[#lines + 1] = L.PLAN_TOTAL:format(check.points, check.max)
    end
    if #check.list > 0 then
        local parts = {}
        for i, id in ipairs(check.list) do
            if i > UI.TIP_NAMES then
                parts[#parts + 1] = ezCore.More(#check.list - UI.TIP_NAMES, true)
                break
            end
            parts[#parts + 1] = Traits.NodeName(ctx.configID, id) .. " (" .. Plan.BadText(ctx, check.bad[id]) .. ")"
        end
        lines[#lines + 1] = ns.Tone("invalid", L.PLAN_INVALID:format(table.concat(parts, ", ")))
    end
    local progress = Plan.Progress(plan, ctx)
    lines[#lines + 1] = L.PLAN_PROGRESS:format(progress.have, progress.want)
    if progress.short then lines[#lines + 1] = L.PLAN_SHORT:format(progress.free, progress.need) end
    if progress.extra > 0 then lines[#lines + 1] = ns.Tone("bad", L.PLAN_EXTRA:format(progress.extra)) end
    if progress.other > 0 then lines[#lines + 1] = ns.Tone("orange", L.PLAN_OTHER:format(progress.other)) end
    local orderLine = UI.OrderText(plan, ctx, points, host.editing)
    if orderLine then lines[#lines + 1] = orderLine end
    if plan.edited then lines[#lines + 1] = ns.Tone("gold", L.PLAN_EDITED) end
    if not Plan.CanShow(host.source()) then
        lines[#lines + 1] = L.PLAN_NO_TREE
    elseif host.editing then
        lines[#lines + 1] = ns.Tone("good", L.PLAN_EDITING)
    elseif not noLegend then
        lines[#lines + 1] = ns.Tone("hint", L.PLAN_LEGEND)
    end
    return table.concat(lines, "\n")
end

---------------------------------------------------------------------------
-- Kopf des Seitenteils „Vorlagen“ (Spieltest 15.11.2026: „das vorschau-talentfenster ist furchtbar formatiert“).
-- Eine gold Zeile (was geladen ist, mit Verteilung), darunter zwei Zeilen: „Gesetzt: n von m Punkten · frei: k“ und EIN
-- Satz, was „Übernehmen“ jetzt tut. Dazu höchstens UI.HEAD_NOTES farbige Hinweise (vorgemerkte Punkte, Regeln, Platz,
-- fremder Planer …); was nicht hineinpasst, zählt die letzte Zeile und zeigt der Knopf „?“ – dort auch die Legende der
-- Farben und alle Einzelheiten (UI.HeadText, UI.PlanText).
---------------------------------------------------------------------------

UI.HEAD_NOTES = 2          -- so viele Hinweise stehen im Kopf, der Rest unter „?“
UI.HEAD_MAX_LINES = 4      -- Zeilen unter der gold Kopfzeile: Fortschritt, Satz zu „Übernehmen“, zwei Hinweise

-- Ein Satz: was „Übernehmen“ mit der geladenen Vorschau gerade tut (Spieltest 15.11.2026: „ich dachte zwar das wählt
-- autom. die richtigen aus“ – die Vorschau markiert die Ziel-Talente und setzt nichts, solange die Punkte nicht reichen).
-- progress (freiwillig): Plan.Progress, falls schon gerechnet.
function UI.ApplyText(host, ctx, plan, progress)
    if host.editing then return ns.Tone("good", L.PLAN_EDITING) end
    if not plan then return ctx.locked and UI.LockedText(ctx) or L.ACT_PICK end
    if UI.EmptyReason(plan) then return L.ACT_EMPTY end
    if ctx.inactive then return UI.IsQueuedHere(host, ctx) and L.HEAD_QUEUED:format(plan.name or "?") or L.HEAD_LOCKED_QUEUE end
    if ctx.locked then return UI.LockedText(ctx) end
    if ctx.committing then return L.COMMIT_BUSY end
    if ctx.kind == "legacy" and ns.Enabled("legacyReset") and not UI.LegacyResetBlocked(ctx) then return L.ACT_LEGACY end
    progress = progress or Plan.Progress(plan, ctx)
    if progress.need <= 0 then return L.ACT_DONE end
    local lead = progress.have == 0 and (L.ACT_NOTHING .. " ") or ""
    local free, need = progress.free, progress.need
    if free ~= nil and free <= 0 then return lead .. L.ACT_NOFREE end
    if free == nil or not progress.short then
        return lead .. (need == 1 and L.ACT_ALL_ONE or L.ACT_ALL:format(need))
    end
    local first, _, step = Plan.FirstApply(plan, ctx)
    if not first then
        if step then return lead .. L.ACT_ORDER_BLOCKED:format(step.name) end
        return lead .. L.ACT_BLOCKED
    end
    if first.order then
        return lead .. (free == 1 and L.ACT_ORDER_ONE:format(first.name) or L.ACT_ORDER_MANY:format(free, first.name))
    end
    return lead .. (free == 1 and L.ACT_POS_ONE:format(first.name) or L.ACT_POS_MANY:format(free, first.name))
end

-- Hinweise zur Vorschau, nach Gewicht: was den Plan ungültig macht, was im Baum anders steht, was fehlt.
local function PlanNotes(host, ctx, plan, progress, Note)
    if plan.kind == "preset" and plan.total and plan.total > 0 and (plan.found or 0) == 0 then
        Note(ns.Tone("bad", L.PRESET_UNMATCHED_TIP))
        Note(ns.SurveyHint())
        return
    end
    local check = Plan.Check(plan, ctx)
    if check.over then Note(ns.Tone("bad", L.PLAN_TOTAL_OVER:format(check.points, check.max))) end
    if #check.list > 0 then
        local first = check.list[1]
        Note(ns.Tone("invalid", L.HEAD_INVALID:format(Traits.NodeName(ctx.configID, first) .. " ("
            .. Plan.BadText(ctx, check.bad[first]) .. ")" .. (#check.list > 1 and (" " .. ezCore.More(#check.list - 1, true)) or ""))))
    end
    if progress.extra > 0 then Note(ns.Tone("bad", L.PLAN_EXTRA:format(progress.extra))) end
    if progress.other > 0 then Note(ns.Tone("orange", L.HEAD_OTHER:format(progress.other))) end
    if plan.kind == "preset" and plan.total and plan.total > 0 and (plan.found or 0) < plan.total then
        Note(ns.Tone("orange", L.PLAN_MATCH:format(plan.found or 0, plan.total, UI.JoinNames(plan.missing, 2))))
    end
    -- Reihenfolge (TL-01): steht im Satz zu „Übernehmen“ nur, wenn die Punkte nicht reichen – sonst hier
    local orderLine = UI.OrderText(plan, ctx, Plan.Points(plan), host.editing)
    if orderLine and not (progress.short and (progress.free or 0) > 0) then Note(orderLine) end
    if plan.edited then Note(ns.Tone("gold", L.PLAN_EDITED)) end
    if not Plan.CanShow(host.source()) then Note(L.PLAN_NO_TREE) end
end

-- Kopf des Seitenteils „Vorlagen“. → { title = gold Zeile, lines = { Zeilen darunter } (höchstens UI.HEAD_MAX_LINES),
-- notes = { alle Hinweise }, hidden = Zahl der Hinweise, die nur unter „?“ stehen }
-- Titel der Vorschau: „Vorschau: Name · Verteilung“ bzw. „Keine Vorschau geladen“ – im Kopf von „Vorlagen“ und oben im
-- Talentfenster (UI.UpdateTreeLabel), ein Text für beide.
function UI.PlanTitle(ctx, plan)
    if not plan then return L.HEAD_NO_PLAN end
    local split = Plan.Split(plan, ctx)
    -- Verteilung vor dem Namen (Spieltest 21.11.2026: „31/12/“ brach am Zeilenende vor der „8“ um – WoW trennt auch nach
    -- „/“ und an Leerzeichen): vorn bleibt sie ganz, umbrechen bzw. gekürzt werden kann nur der Name (Review 21.11.2026)
    return #split > 0 and L.HEAD_PLAN_SPLIT:format(table.concat(split, "/"), plan.name or "?")
        or L.HEAD_PLAN:format(plan.name or "?")
end

function UI.HeadLines(host, ctx, panel)
    local plan = UI.ActivePlan(host, ctx)
    local out = { lines = {}, notes = {}, hidden = 0 }
    local function Note(text) if text and text ~= "" then out.notes[#out.notes + 1] = text end end
    local function Line(text) if text and text ~= "" then out.lines[#out.lines + 1] = text end end
    Note(UI.InsideText(panel))
    if Traits.HasStaged(ctx.configID) then Note(ns.Tone("gold", L.HEAD_STAGED)) end
    -- Vormerkung, zu der gefragt wurde (T7-NT2): solange die Rückfrage offen ist „wartet auf deine Antwort“, nach „Nein“
    -- (Core.Confirm meldet es über onCancel, host.queueDeclined) „fragt beim nächsten Öffnen wieder“
    local queued = UI.Queued()
    if queued and host.queueAsked == queued then
        local text = host.queueDeclined == queued and L.HEAD_QUEUE_WAIT or L.HEAD_QUEUE_ASKING
        Note(ns.Tone("gold", text:format(queued.name)))
    end
    local groups = ctx.kind == "class" and Traits.Groups(ctx.configID, ctx.treeID) or {}
    out.title = UI.PlanTitle(ctx, plan)
    if plan then
        local progress = Plan.Progress(plan, ctx)
        if UI.EmptyReason(plan) then
            Line(L.HEAD_EMPTY_PLAN)
        elseif progress.free ~= nil then
            Line(L.HEAD_SET_FREE:format(progress.have, progress.want, progress.free))
        else
            Line(L.HEAD_SET:format(progress.have, progress.want))
        end
        Line(UI.ApplyText(host, ctx, plan, progress))
        PlanNotes(host, ctx, plan, progress, Note)
    else
        if ctx.kind == "class" then
            if #groups > 0 then Line(L.HEAD_TREES:format(Traits.GroupText(groups))) end
        else
            local free, _, total = Traits.Currency(ctx.configID, ctx.treeID)
            if free then Line(L.HEAD_FREE:format(free, total)) end
        end
        if not Traits.Available() then Line(L.HEAD_NOAPI) end
        Line(UI.ApplyText(host, ctx, nil))
    end
    Note(ns.OtherHint(ctx.kind == "class" and "talentTemplates" or "legacyPlanner"))
    -- höchstens UI.HEAD_NOTES Hinweise; sonst der erste und „+ n weitere unter „?““
    local room = UI.HEAD_NOTES
    if #out.notes > room then
        for i = 1, room - 1 do Line(out.notes[i]) end
        out.hidden = #out.notes - (room - 1)
        Line(ns.Tone("hint", UI.MoreText(out.hidden)))
    else
        for _, note in ipairs(out.notes) do Line(note) end
    end
    return out
end

-- Rest der Hinweise, die nur unter „?“ stehen: ezCores „… und 3 weitere“ bzw. „… und noch 1“ (Core.More, eine Stelle
-- für alle gekürzten Listen; Welle 23) plus Zusatz „unter „?““ – vorher eigene Texte HEAD_MORE/HEAD_MORE_ONE.
function UI.MoreText(count)
    return ezCore.More(count) .. " " .. L.HEAD_MORE_WHERE
end

-- Legende der Zahlen am Talent: je Zustand das Wort in seinem Ton (Plan.TONE) – vorher ein Satz im Kopf.
UI.LEGEND_ORDER = { "done", "open", "next", "locked", "extra", "other", "invalid" }
function UI.LegendLines()
    local lines = { L.LEGEND_TITLE }
    for _, state in ipairs(UI.LEGEND_ORDER) do
        lines[#lines + 1] = ns.Tone(Plan.TONE[state], L["LEGEND_" .. state] or state)
    end
    return lines
end

-- Tooltip des Knopfs „?“: Legende, alle Hinweise und die Einzelheiten (Punkte je Baum, Plan, Regeln, Reihenfolge).
function UI.HelpText(host, ctx)
    ctx = ctx or UI.Context(host)
    local parts = { table.concat(UI.LegendLines(), "\n") }
    if ctx then
        local details = { UI.HeadText(ctx) }
        local planText = UI.PlanText(host, ctx, true)
        if planText then details[#details + 1] = planText end
        local panel = host.panels and host.panels.templates
        local inside = UI.InsideText(panel)
        if inside then details[#details + 1] = inside end
        local other = ns.OtherHint(ctx.kind == "class" and "talentTemplates" or "legacyPlanner")
        if other then details[#details + 1] = other end
        parts[#parts + 1] = L.HELP_DETAILS .. "\n" .. table.concat(details, "\n")
    end
    return table.concat(parts, "\n\n")
end

-- Eigene Vorlagen mit Kennzeichen einmal neu zuordnen (Templates.RemapOwn), sobald das Seitenteil einen Baum hat. Eine
-- gerade geladene, unveränderte eigene Vorlage wird danach neu aus der Vorlage gebaut.
function UI.RemapOnce(host, ctx)
    if not (ctx and ctx.kind == "class" and not ctx.inspecting) then return nil end
    local out = Templates.RemapOwn(ctx.scope, ctx.configID, ctx.treeID)
    if not out then return nil end
    Templates.ReportRemap(out)
    if (#out.done + #out.better) > 0 and host.plan and host.plan.kind == "own" and not host.plan.edited then host.plan = nil end
    return out
end

-- Kästchen „Vor dem Übernehmen zurücksetzen“ (Einstellung legacyReset) als Zeile über die ganze Breite: Blizzards
-- Kästchen-Vorlage und ein Text in Blizzards Schrift; der Tooltip ist der der früheren Einstellung.
-- Kästchen mit Text über die Breite des Seitenteils (Blizzards UICheckButtonTemplate): get() → an?, set(an).
function UI.CheckRow(panel, text, tip, get, set)
    local row = CreateFrame("Frame", nil, panel)
    row:SetHeight(22)
    local check = CreateFrame("CheckButton", nil, row, "UICheckButtonTemplate")
    check:SetSize(22, 22)
    check:SetPoint("LEFT", row, "LEFT", 0, 0)
    local label = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    label:SetPoint("LEFT", check, "RIGHT", 2, 0)
    label:SetPoint("RIGHT", row, "RIGHT", 0, 0)
    label:SetJustifyH("LEFT")
    label:SetText(text)
    check:SetChecked(get() == true)
    check:SetScript("OnClick", function(self) set(self:GetChecked() and true or false) end)
    check:SetScript("OnEnter", function(self) UI.ShowRowTip(self, text, tip) end)
    check:SetScript("OnLeave", GameTooltip_Hide)
    row.check, row.label = check, label
    return row
end

function UI.LegacyResetBox(panel)
    return UI.CheckRow(panel, L.OPT_legacyReset, L.OPT_legacyReset_TIP, function() return ns.Enabled("legacyReset") end,
        function(on) ns.SetSetting("legacyReset", on) end)
end

local function BuildTemplatesPanel(host)
    local panel = NewPanel(host, L.TEMPLATES_TITLE)
    local w = 92
    panel.buttons = {
        save = Button(panel, L.BTN_SAVE, L.BTN_SAVE_TIP, function() UI.Save(host) end, w, true),
        -- „Bewerten“ öffnet den Reiter „Empfehlung“ (Spieltest 20.11.2026); ist er aus, der Bericht als Text
        rate = Button(panel, L.BTN_RATE, L.BTN_RATE_TIP, function()
            if not UI.Open(host, "advice") then UI.Rate(host) end
        end, w, true),
        -- inaktive Spezialisierung: derselbe Knopf merkt vor (Nr. 29, UI.ToggleQueue)
        apply = Button(panel, L.BTN_APPLY, L.BTN_APPLY_TIP, function()
            if UI.CanQueue(host) then UI.ToggleQueue(host) else UI.Apply(host) end
        end, w, true),
        edit = Button(panel, L.BTN_EDIT, L.BTN_EDIT_TIP, function() UI.ToggleEdit(host) end, w, true),
        share = Button(panel, L.BTN_SHARE, L.BTN_SHARE_TIP, function() UI.Share(host) end, w, true),
        rename = Button(panel, L.BTN_RENAME, L.BTN_RENAME_TIP, function() UI.Rename(host) end, w, true),
        -- Blizzards DELETE (Gesamtreview T18-22) über Core.Word – den Rückfall hält ezCore
        delete = Button(panel, Core.Word("DELETE"), L.BTN_DELETE_TIP, function() UI.Delete(host) end, w, true),
        import = Button(panel, L.BTN_IMPORT, L.BTN_IMPORT_TIP, function() UI.Import(host) end, w, true),
        roster = Button(panel, L.BTN_ROSTER, L.BTN_ROSTER_TIP, function() ns.Roster.Show() end, w, true),
        resetApply = Button(panel, L.BTN_RESET_APPLY, L.BTN_RESET_APPLY_TIP, function() UI.ResetApply(host) end, 188, true),
    }
    local b = panel.buttons
    -- Grund am gesperrten Knopf (T9-7): Teilen, Umbenennen, Löschen nur bei eigener Vorlage; Planen nur, wenn Blizzards
    -- Fenster den Plan zeigen kann; Speichern nur mit Talentbaum. Beim Betrachten eines anderen Spielers (P3-ezTalent-04):
    -- Planen gesperrt, Speichern nur bei einem Baum deiner Klasse (UI.InspectSaveBlocker)
    b.share.whyDisabled, b.rename.whyDisabled, b.delete.whyDisabled = L.BTN_OWN_ONLY, L.BTN_OWN_ONLY, L.BTN_OWN_ONLY
    b.edit.whyDisabled = function()
        local ctx = UI.Context(host)
        return ctx and ctx.inspecting and L.INSPECT_BLOCKED or L.BTN_EDIT_BLOCKED
    end
    b.save.whyDisabled = function()
        return UI.InspectSaveBlocker(UI.Context(host)) or L.APPLY_FAIL_noconfig
    end
    b.rate.whyDisabled = L.RATE_BLOCKED
    b.resetApply:SetShown(host.kind == "class")    -- Vermächtnis setzt beim Anwenden ohnehin zurück (legacyReset)
    -- Vermächtnis: „Vor dem Übernehmen zurücksetzen“ als Kästchen direkt bei „Übernehmen“ (Einstellungs-Prüfung
    -- 19.11.2026, Abschnitt 3: diese Wahl trifft man beim Übernehmen; vorher auf der Einstellungsseite)
    if host.kind == "legacy" then panel.legacyReset = UI.LegacyResetBox(panel) end
    -- Klassentalente: derselbe Haken „Auf meine Punkte rechnen“ wie in „Empfehlung“ (Spieltest 23.11.2026, eine
    -- Einstellung: UI.OwnPointsBox) – ganz unten wie dort, darüber „Zurücksetzen und übernehmen“
    if host.kind == "class" then panel.ownPoints = UI.OwnPointsBox(panel, host, true) end
    -- Knopf „?“ rechts neben der ersten Kopfzeile: Legende der Farben, alle Hinweise und Einzelheiten (Spieltest
    -- 15.11.2026: die Legende stand als Fließtext im Kopf). Klick zeigt dasselbe (Leitlinie 3: sichtbarer Knopf).
    local function ShowHelp(self) UI.ShowRowTip(self, L.HELP_TITLE, UI.HelpText(host)) end
    panel.help = Button(panel, "?", nil, ShowHelp, UI.HELP_SIZE, true)
    panel.help:SetSize(UI.HELP_SIZE, UI.HELP_SIZE)
    panel.help:SetScript("OnEnter", ShowHelp)
    -- Reihenfolge wie der Ablauf: laden (Liste) » Übernehmen oder Anpassen » Speichern; darunter das Verwalten
    -- „Prüfen“ nur im Klassen-Talentbaum (Vermächtnis-Bäume haben keine berechneten Verteilungen)
    local order = { b.apply, b.edit, b.save }
    if host.kind == "class" then order[#order + 1] = b.rate else b.rate:Hide() end
    for _, button in ipairs({ b.share, b.import, b.roster, b.rename, b.delete }) do order[#order + 1] = button end
    -- breite Zeilen von unten: Haken, dann „Zurücksetzen und übernehmen“ (Liste ohne Lücken)
    local wide = { panel.ownPoints or panel.legacyReset }
    if host.kind == "class" then wide[#wide + 1] = b.resetApply end
    function panel:LayoutButtons(width)
        return UI.LayoutButtons(self, width, order, wide) + 8
    end
    panel:Layout(panel.width or UI.PANEL_WIDTH)
    -- „Speichern“ sagt im Tooltip, was es gerade ablegt: die geladene Vorschau oder den Baum, wie er steht
    b.save:SetScript("OnEnter", function(self)
        local ctx = UI.Context(host)
        local plan = ctx and not ctx.inspecting and UI.ActivePlan(host, ctx)
        local why = DisabledReason(self)
        local now = ctx and ctx.inspecting and L.BTN_SAVE_NOW_INSPECT
            or plan and L.BTN_SAVE_NOW_PLAN:format(plan.name or "?") or L.BTN_SAVE_NOW_CURRENT
        UI.ShowRowTip(self, L.BTN_SAVE, L.BTN_SAVE_TIP .. "\n\n" .. (why and ns.Tone("bad", why) or ns.Tone("gold", now)))
    end)
    -- Wird das Seitenteil zugeklappt, endet das Planen: sonst nähmen die Talente weiter Klicks für den Plan an, ohne
    -- dass man sähe, warum (der Schalter steht im Seitenteil)
    panel:HookScript("OnHide", function(self)
        if self:IsShown() or not host.editing then return end
        UI.StopEditing(host)
        ns.Try("UI", UI.SyncPlan, host)
    end)
    -- Gesperrt zeigt der Knopf den Grund (Core.Toolbar.ShowTipWhileDisabled im Knopf-Helfer Button, T9-7)
    b.resetApply:SetScript("OnEnter", function(self)
        local why = UI.ResetBlocker(host)
        local tip = L.BTN_RESET_APPLY_TIP
        if why then tip = tip .. "\n\n" .. ns.Tone("bad", UI.BlockerText(why)) end
        UI.ShowRowTip(self, L.BTN_RESET_APPLY, tip)
    end)
    b.apply:SetScript("OnEnter", function(self)
        if UI.CanQueue(host) then
            local here = UI.IsQueuedHere(host)
            UI.ShowRowTip(self, here and L.BTN_QUEUE_OFF or L.BTN_QUEUE, here and L.BTN_QUEUE_OFF_TIP or L.BTN_QUEUE_TIP)
            return
        end
        local why = UI.ApplyBlocker(host)
        local tip = L.BTN_APPLY_TIP
        if why then tip = tip .. "\n\n" .. ns.Tone("bad", UI.BlockerText(why, true)) end
        UI.ShowRowTip(self, L.BTN_APPLY, tip)
    end)
    function panel:Render()
        local ctx = UI.Context(host)
        if not ctx then return end
        UI.RemapOnce(host, ctx)
        local head = UI.HeadLines(host, ctx, self)
        self.headInfo = head
        SetHead(self, table.concat(head.lines, "\n"), head.title, true)
        UI.Fill(self.scroll, UI.TemplateLines(host, ctx))
        local own = Selected(host, ctx) ~= nil                  -- Teilen, Umbenennen, Löschen: nur eigene Vorlagen
        local queue = UI.CanQueue(host, ctx)
        b.apply:SetText(queue and (UI.IsQueuedHere(host, ctx) and L.BTN_QUEUE_OFF or L.BTN_QUEUE) or L.BTN_APPLY)
        b.apply:SetEnabled(queue or UI.ApplyBlocker(host, ctx) == nil)
        b.edit:SetEnabled(Plan.CanShow(host.source()) and not ctx.inspecting)
        b.edit:SetText(host.editing and L.BTN_EDIT_ON or L.BTN_EDIT)
        b.share:SetEnabled(own)
        b.rename:SetEnabled(own)
        b.delete:SetEnabled(own)
        b.save:SetEnabled(ctx.configID ~= nil and UI.InspectSaveBlocker(ctx) == nil)
        b.rate:SetEnabled(ctx.configID ~= nil and ctx.kind == "class" and not ctx.inspecting)
        if ctx.kind == "class" then b.resetApply:SetEnabled(UI.ResetBlocker(host, ctx) == nil) end
        if self.legacyReset then self.legacyReset.check:SetChecked(ns.Enabled("legacyReset")) end
        if self.ownPoints then self.ownPoints:Sync() end
    end
    return panel
end

---------------------------------------------------------------------------
-- Seitenteil „Auswirkungen“
---------------------------------------------------------------------------

-- Anderer Baum des Seitenteils „Auswirkungen“: ohne Wahl die geladene Vorschau (Entscheidung des Nutzers vom
-- 20.11.2026: „Die geladene Vorschau“), sonst host.compare = { kind = "own" | "preset" | "none", key, scope }.
-- → Plan, Herkunft ("preview" | "chosen") oder nil
function UI.ComparePlan(host, ctx)
    if not (host and ctx and ctx.scope) then return nil end
    local cmp = host.compare
    if type(cmp) == "table" and cmp.scope ~= ctx.scope then host.compare, cmp = nil, nil end
    if type(cmp) ~= "table" then
        if ctx.inspecting then return nil end
        local plan = UI.ActivePlan(host, ctx)
        if plan then return plan, "preview" end
        return nil
    end
    if cmp.kind == "own" then
        local plan = Plan.FromTemplate(ctx.scope, cmp.key)
        if plan then return plan, "chosen" end
    elseif cmp.kind == "preset" and ctx.kind == "class" then
        for _, preset in ipairs(Templates.Presets()) do
            if preset.key == cmp.key then return Plan.FromPreset(preset, ctx), "chosen" end
        end
    end
    return nil
end

-- Abschnitt „Charakterwerte“: jetzt (Client) » mit dem anderen Baum (Effects.CharacterRows); ohne anderen Baum, aber
-- mit vorgemerkten Punkten: » mit dem Vorgemerkten. second (freiwillig): ein zweiter Baum daneben – Vorlagen
-- vergleichen (Wunsch des Nutzers vom 20.11.2026: „und das auswirken mit den stats gerne auch um vorlagen zu
-- vergleichen“): plan ist dann die Vorschau, second die über „Anderen Baum wählen“ gewählte Vorlage. → Zeilen
function UI.CharacterLines(ctx, items, plan, how, second)
    local lines = {}
    -- Die Werte des Clients gelten dem eigenen Charakter in der aktiven Spezialisierung: beim Betrachten eines anderen
    -- Spielers und am Baum der inaktiven Spezialisierung passen sie nicht zu den Talenten darunter (Review 20.11.2026)
    if ctx.inspecting or ctx.inactive or ctx.kind ~= "class" then
        lines[#lines + 1] = { text = L.CHAR_TITLE, font = "GameFontNormal" }
        lines[#lines + 1] = { text = ns.Tone("hint", L.CHAR_OWN_ONLY), indent = UI.ENTRY_INDENT, gap = 8 }
        return lines
    end
    local stats = ns.Measure and ns.Measure.Stats() or {}
    local before = Effects.StatTotals(Effects.CommittedItems(items))
    local after, label, head
    if plan then
        after = Effects.StatTotals(Effects.PlanItems(ctx.configID, ctx.treeID, plan))
        label = (how == "preview" and L.CHAR_WITH_PREVIEW or L.CHAR_WITH_CHOSEN):format(plan.name or "?")
        head = { L.CHAR_COL_NOW, how == "preview" and L.CHAR_COL_PREVIEW or L.CHAR_COL_CHOSEN }
    else
        local new, removed, changed = Effects.Changes(items)
        if new + removed + changed > 0 then
            after = Effects.StatTotals(items)
            label = L.CHAR_WITH_PENDING
            head = { L.CHAR_COL_NOW, L.CHAR_COL_PENDING }
        end
    end
    local rows = Effects.CharacterRows(stats, before, after)
    local otherRow = {}
    if plan and second then
        -- beide Bäume vollständig, dann jede Zeile, die jetzt nicht 0 ist oder sich in einem der beiden ändert (Review)
        local after2 = Effects.StatTotals(Effects.PlanItems(ctx.configID, ctx.treeID, second))
        for _, row in ipairs(Effects.CharacterRows(stats, before, after2, true)) do otherRow[row.key] = row end
        local kept = {}
        for _, row in ipairs(Effects.CharacterRows(stats, before, after, true)) do
            local two = otherRow[row.key]
            if row.now ~= 0 or (row.diff or 0) ~= 0 or (two and (two.diff or 0) ~= 0) then kept[#kept + 1] = row end
        end
        rows = kept
        label = L.CHAR_WITH_BOTH:format(plan.name or "?", second.name or "?")
        head = { L.CHAR_COL_NOW, L.CHAR_COL_PREVIEW, L.CHAR_COL_CHOSEN }
    end
    -- Tabelle (Spielbefund 20.11.2026, Bild: „sollte erneut besser formatiert werden“): Überschrift mit den Spalten,
    -- darunter welche Bäume die Spalten zeigen; je Wert eine Zeile, gleiche Werte grau, Unterschiede farbig daneben
    lines[#lines + 1] = { text = L.CHAR_TITLE, font = "GameFontNormal", cols = head or { L.CHAR_COL_NOW }, colFont = "GameFontNormalSmall" }
    lines[#lines + 1] = { text = ns.Tone("hint", label or L.CHAR_NOW_ONLY), indent = UI.ENTRY_INDENT, gap = 2 }
    local function With(row)
        if not (row and row.with) then return ns.Tone("hint", "–") end
        local value = Effects.CharacterValue(row.with, row.kind)
        if row.diff == 0 then return ns.Tone("hint", value) end
        return { value, ns.Tone(row.diff > 0 and "good" or "bad", "(" .. Effects.CharacterValue(row.diff, row.kind, true) .. ")") }
    end
    for _, row in ipairs(rows) do
        local cols = { Effects.CharacterValue(row.now, row.kind) }
        if row.with then
            cols[2] = With(row)
            if second then cols[3] = With(otherRow[row.key]) end
        end
        lines[#lines + 1] = { text = L["CHAR_" .. row.key] or row.key, cols = cols, colFont = "GameFontHighlightSmall",
            indent = UI.ENTRY_INDENT, font = "GameFontHighlight" }
    end
    if #rows == 0 then lines[#lines + 1] = { text = ns.Tone("hint", L.CHAR_NONE), indent = UI.ENTRY_INDENT } end
    -- Quelle (Leitlinie 11): jetzt aus dem Client, „mit“ dazu die Talenttexte; Folgewerte nicht eingerechnet
    lines[#lines + 1] = { text = ns.Tone("hint", after and L.CHAR_SOURCE_WITH or L.CHAR_SOURCE), indent = UI.ENTRY_INDENT, gap = 8 }
    return lines
end

-- Vorlagen vergleichen: die geladene Vorschau neben einer gewählten Vorlage (nil, wenn keine gewählt oder es dieselbe
-- ist – außer die Vorschau ist ungespeichert geändert, dann zählt der Vergleich).
function UI.ComparePreview(host, ctx, plan, how)
    local preview = how == "chosen" and not ctx.inspecting and UI.ActivePlan(host, ctx) or nil
    if preview and plan and preview.kind == plan.kind and preview.key ~= nil and preview.key == plan.key
        and not preview.edited then preview = nil end
    return preview
end

-- Zeile im Kopf von „Auswirkungen“: was die Spalten zeigen und wie man vergleicht – immer sichtbar, auch wenn die
-- Überschrift der Charakterwerte weggescrollt ist (Spielbefund 20.11.2026: Knopf zum Vergleichen nicht gefunden).
function UI.CompareHead(host, ctx, plan, how)
    if ctx.inspecting or ctx.inactive or ctx.kind ~= "class" then return nil end
    local preview = UI.ComparePreview(host, ctx, plan, how)
    if preview then return L.EFFECTS_HEAD_BOTH:format(preview.name or "?", plan.name or "?") end
    if how == "chosen" then return L.EFFECTS_HEAD_CHOSEN:format(plan.name or "?") end
    if type(host.compare) == "table" and host.compare.kind == "none" then return L.EFFECTS_HEAD_OFF end
    if plan then return L.EFFECTS_HEAD_PREVIEW:format(plan.name or "?") end
    return L.EFFECTS_HEAD_NONE
end

-- Abschnitt „Werte“: zuerst die Charakterwerte (UI.CharacterLines), dann was die gewählten Talente laut ihrem Text an
-- Werten bewirken, mit dem anderen Baum (Effects.StatTotals, Effects.CompareStats). plan, how: der schon bestimmte
-- andere Baum (false = keiner) und seine Herkunft; ohne Angabe wird er hier bestimmt. → Zeilen
function UI.StatLines(host, ctx, items, plan, how)
    local lines = {}
    local now, recognised, general, info = Effects.StatTotals(items)
    if plan == nil then plan, how = UI.ComparePlan(host, ctx) end
    plan = plan or nil
    -- Vorlagen vergleichen: ist eine andere Vorlage gewählt und eine Vorschau geladen, stehen beide nebeneinander
    local preview = UI.ComparePreview(host, ctx, plan, how)
    local charLines = preview and UI.CharacterLines(ctx, items, preview, "preview", plan) or UI.CharacterLines(ctx, items, plan, how)
    for _, line in ipairs(charLines) do lines[#lines + 1] = line end
    local other = plan and Effects.StatTotals(Effects.PlanItems(ctx.configID, ctx.treeID, plan)) or nil
    local rows = Effects.CompareStats(now, other)
    -- als Tabelle wie die Charakterwerte: jetzt | mit dem anderen Baum (Spielbefund 20.11.2026)
    lines[#lines + 1] = { text = L.EFFECTS_STATS, font = "GameFontNormal", colFont = "GameFontNormalSmall",
        cols = plan and { L.CHAR_COL_NOW, how == "preview" and L.CHAR_COL_PREVIEW or L.CHAR_COL_CHOSEN } or { L.CHAR_COL_NOW } }
    if plan then
        lines[#lines + 1] = { text = ns.Tone("hint", L.EFFECTS_COMPARE_WITH:format(plan.name or "?")), indent = UI.ENTRY_INDENT, gap = 2 }
    end
    for _, row in ipairs(rows) do
        local cols = { Effects.StatValue(row.now, row.percent) }
        if row.diff then
            local value = Effects.StatValue(row.other, row.percent)
            cols[2] = row.diff == 0 and ns.Tone("hint", value)
                or { value, ns.Tone(row.diff > 0 and "good" or "bad", "(" .. Effects.StatValue(row.diff, row.percent) .. ")") }
        end
        -- Name aus ezCore (ein Name je Wert, Paket S5), die Erklärung dazu im Tooltip (STATNAME_<key>_TIP)
        local name = Core.EffectKeys.Name(row.key) or tostring(row.key)
        local tip = Core.EffectKeys.Tip(row.key)
        lines[#lines + 1] = { text = name, cols = cols, colFont = "GameFontHighlightSmall",
            indent = UI.ENTRY_INDENT, font = "GameFontHighlight", tip = tip, tipTitle = tip and name or nil }
    end
    if #rows == 0 then lines[#lines + 1] = { text = ns.Tone("hint", L.EFFECTS_STATS_NONE), indent = UI.ENTRY_INDENT } end
    -- Quelle (Leitlinie 11): aus den Texten des Clients, wie viele Talente ohne Zauberbezug erkannt wurden
    lines[#lines + 1] = { text = ns.Tone("hint", L.EFFECTS_STATS_SOURCE:format(recognised, general)), indent = UI.ENTRY_INDENT, gap = 8 }
    -- Paket 6: Werte laut Client-Tabelle (der Text nennt sie nicht) und Talente mit Wirkung ohne Wert, mit Grund
    for _, line in ipairs(UI.TableLines(info)) do lines[#lines + 1] = line end
    return lines
end

-- Fußzeilen zu den Werten (Paket 6 des Plans „Eine Zielverteilung, jede Wirkungsart“, 02.12.2026; Leitlinie 11): info
-- aus Effects.StatTotals → „Laut Client-Tabelle (Text nicht erkannt): Talent (Wert), …“ und „Talente ohne Wert: A, B
-- (Grund), …“ (nach Art zusammengefasst, Text TALENT_KIND_<Art> von ezCore) → Zeilen (leer ohne beides)
function UI.TableLines(info)
    local lines = {}
    if type(info) ~= "table" then return lines end
    local values, seen = {}, {}
    for _, t in ipairs(type(info.fromTable) == "table" and info.fromTable or {}) do
        local text = tostring(t.name) .. " (" .. (Core.EffectKeys.Name(t.key) or tostring(t.key)) .. " "
            .. Effects.StatValue(t.value, t.percent) .. ")"
        if not seen[text] then seen[text], values[#values + 1] = true, text end
    end
    if #values > 0 then
        lines[#lines + 1] = { text = ns.Tone("hint", L.EFFECTS_FROM_TABLE:format(table.concat(values, ", "))),
            indent = UI.ENTRY_INDENT }
    end
    local order, byKind = {}, {}
    for _, u in ipairs(type(info.unrated) == "table" and info.unrated or {}) do
        local kind = tostring(u.kind)
        local group = byKind[kind]
        if not group then
            group = { kind = kind, names = {}, seen = {} }
            byKind[kind] = group
            order[#order + 1] = group
        end
        local name = tostring(u.name)
        if not group.seen[name] then group.seen[name], group.names[#group.names + 1] = true, name end
    end
    if #order > 0 then
        local parts = {}
        for i, group in ipairs(order) do
            parts[i] = L.EFFECTS_REASON:format(table.concat(group.names, ", "), L["TALENT_KIND_" .. group.kind])
        end
        lines[#lines + 1] = { text = ns.Tone("hint", L.EFFECTS_TABLE_UNRATED:format(table.concat(parts, ", "))),
            indent = UI.ENTRY_INDENT }
    end
    return lines
end

-- plan: wie bei UI.StatLines (panel:Render bestimmt ihn einmal und gibt ihn weiter)
function UI.EffectLines(ctx, host, plan, how)
    local lines = {}
    local items = Effects.Collect(ctx.configID, ctx.treeID)
    local new, removed, changed = Effects.Changes(items)
    if new + removed + changed > 0 then
        lines[#lines + 1] = { text = L.EFFECTS_PREVIEW:format(new, changed, removed), font = "GameFontNormalSmall", gap = 6 }
    end
    if plan == nil then plan, how = UI.ComparePlan(host, ctx) end
    -- Charakterwerte immer (auch ohne Talente: die Werte jetzt), Talentwerte mit Talenten oder anderem Baum
    for _, line in ipairs(UI.StatLines(host, ctx, items, plan or false, how)) do lines[#lines + 1] = line end
    for _, group in ipairs(Effects.Grouped(items)) do
        lines[#lines + 1] = { text = group.title, font = "GameFontNormal" }
        for _, item in ipairs(group.items) do
            local tone = STATE_TONE[item.state]
            lines[#lines + 1] = { text = (tone and ns.Tone(tone, item.name) or item.name) .. "  " .. ns.Tone("hint", Effects.RankText(item)),
                indent = UI.ENTRY_INDENT, font = "GameFontHighlight" }
            -- Schwellen und Stufe des Talents bzw. Vorteils (TL-09), mit Stand: erfüllt oder fehlt
            for _, need in ipairs(item.needs or {}) do
                lines[#lines + 1] = { text = ns.Tone(need.met and "hint" or "orange", L.EFFECTS_NEED:format(need.text)
                    .. " – " .. (need.met and L.EFFECTS_NEED_MET or L.EFFECTS_NEED_OPEN)), indent = UI.DETAIL_INDENT }
            end
            if item.state == "changed" and item.textBefore and item.textBefore ~= "" then
                lines[#lines + 1] = { text = ns.Tone("hint", L.EFFECTS_BEFORE .. " " .. item.textBefore), indent = UI.DETAIL_INDENT }
                lines[#lines + 1] = { text = L.EFFECTS_AFTER .. " " .. (item.text or ""), indent = UI.DETAIL_INDENT, gap = 6 }
            elseif item.state == "removed" then
                lines[#lines + 1] = { text = ns.Tone("hint", item.text or ""), indent = UI.DETAIL_INDENT, gap = 6 }
            else
                lines[#lines + 1] = { text = item.text ~= "" and item.text or L.EFFECTS_NO_TEXT, indent = UI.DETAIL_INDENT, gap = 6 }
            end
        end
    end
    if #items == 0 then lines[#lines + 1] = { text = L.EFFECTS_EMPTY, font = "GameFontDisableSmall" } end
    return lines
end

-- Menü „Anderen Baum wählen“: die geladene Vorschau (Standard), keiner, eigene Vorlagen dieses Baums, (am
-- Talentfenster) die Vorauswahl der Klasse.
function UI.CompareMenu(host, root)
    local ctx = UI.Context(host)
    if not ctx then return end
    local function Get()
        local c = host.compare
        if type(c) ~= "table" then return "preview" end
        return c.kind == "none" and "none" or (c.kind .. ":" .. tostring(c.key))
    end
    local function Set(value)
        if value == "preview" then
            host.compare = nil
        elseif value == "none" then
            host.compare = { kind = "none", scope = ctx.scope }
        else
            local kind, key = value:match("^(%a+):(.+)$")
            host.compare = { kind = kind, key = key, scope = ctx.scope }
        end
        UI.Refresh()
    end
    Core.Menu.Radio(root, L.EFFECTS_COMPARE_PREVIEW, Get, Set, "preview")
    Core.Menu.Radio(root, L.EFFECTS_COMPARE_NONE, Get, Set, "none")
    local names = Templates.Names(ctx.scope)
    if #names > 0 then
        Core.Menu.Title(root, L.EFFECTS_COMPARE_OWN)
        for _, name in ipairs(names) do Core.Menu.Radio(root, name, Get, Set, "own:" .. name) end
    end
    if ctx.kind == "class" then
        local presets = Templates.Presets()
        if #presets > 0 then
            Core.Menu.Title(root, L.EFFECTS_COMPARE_PRESETS)
            for _, preset in ipairs(presets) do
                if preset.key then Core.Menu.Radio(root, Templates.PresetName(preset), Get, Set, "preset:" .. preset.key) end
            end
        end
    end
end

local function BuildEffectsPanel(host)
    local panel = NewPanel(host, L.EFFECTS_TITLE)
    -- Sichtbarer Knopf für den Vergleich (Leitlinie 3): öffnet die Auswahl der Vorlage
    panel.buttons = {
        compare = Button(panel, L.BTN_COMPARE, L.BTN_COMPARE_TIP, function(self)
            if not Core.Menu.Open(self, function(root) UI.CompareMenu(host, root) end) then ns.Print(L.BTN_COMPARE_NOMENU) end
        end, 188, true),
    }
    function panel:LayoutButtons(width)
        return UI.LayoutButtons(self, width, {}, self.buttons.compare) + 8
    end
    panel:Layout(panel.width or UI.PANEL_WIDTH)
    function panel:Render()
        local ctx = UI.Context(host)
        if not ctx then return end
        local plan, how = UI.ComparePlan(host, ctx)
        local head = UI.CompareHead(host, ctx, plan, how)
        SetHead(self, UI.HeadText(ctx) .. (head and ("\n" .. ns.Tone("gold", head)) or ""))
        self.buttons.compare:SetText(how == "chosen" and L.BTN_COMPARE_ON:format(plan.name or "?") or L.BTN_COMPARE)
        UI.Fill(self.scroll, UI.EffectLines(ctx, host, plan or false, how))
    end
    return panel
end

---------------------------------------------------------------------------
-- Seitenteil „Empfehlung“ (Spieltest 20.11.2026; Entscheidung des Nutzers „Neuer Reiter „Empfehlung““): Fragebogen
-- „Wie willst du spielen?“, die passende Verteilung mit Begründung und „Bewerten“ – dein Baum gegen das Beste des
-- Modells mit genau deinen Punkten (ns.Advice, ns.Optimize; Entwurf docs/talent-empfehlung.md, Abschnitt 3).
---------------------------------------------------------------------------

-- Nur der eigene Klassen-Talentbaum (berechnete Verteilungen gelten für deine Klasse). → ctx oder nil, Grund
function UI.AdviceContext(host)
    local ctx = UI.Context(host)
    if not (ctx and ctx.configID and ctx.treeID and ctx.scope) then return nil, L.APPLY_FAIL_noconfig end
    if ctx.kind ~= "class" or ctx.inspecting then return nil, L.RATE_BLOCKED end
    return ctx
end

-- Einen Plan als Vorschau laden wie ein Klick in „Vorlagen“ (ungespeicherte Änderungen nur nach Rückfrage).
-- advice: aus der Empfehlung geladen (Pick)
function UI.LoadPlan(host, plan, onCancel, advice)
    local ctx = UI.Context(host)
    if not (ctx and ctx.scope and type(plan) == "table") then return end
    LeavePlan(host, function() Pick(host, ctx, nil, plan, advice) end, onCancel)
end

-- Bezug fürs Bewerten: die Zielverteilung (Plan.Target – deine Vorschau, gemerkt, übernommen, sonst die Empfehlung),
-- ohne eigene Werte die berechnete, der sie am nächsten kommt; ohne Zielverteilung wählt Advice.Rate selbst. Bis
-- 02.12.2026 war es immer die erste Empfehlung (Spieltest: „kein ssot...“).
-- Zweiter Wert true: im Zeichenlauf fehlt für den Bezug noch eine Suche (Advice.Pass, „wird berechnet …“).
function UI.AdvicePrefer(ctx)
    local target = Plan.Target(ctx, { ref = Plan.Rateable })
    return target and target.ref and target.ref.key or nil, (target and target.pending) == true
end

-- Schlüssel der Verteilung, deren Werte ezGear nimmt (Marke „gilt für ezGear“ in „Passt zu dir“): die Vorauswahl der
-- Zielverteilung, bei einer eigenen Vorlage bzw. ohne Zielverteilung die Verteilung mit den Werten. Nur, wenn ezGear
-- läuft und dort die Gewichtung „Automatisch“ gilt (Pawn-Skala oder feste Rolle: keine Marke; Review 02.12.2026).
-- → Schlüssel oder nil
function UI.GearKey()
    if not (Core.API("ezGear") and ns.Gear) then return nil end
    if Core.AskModule(ns, "ezGear", "WeightsAuto") == false then return nil end
    local advice = ns.Gear.Advice()
    if type(advice) ~= "table" then return nil end
    return advice.targetKey or advice.key
end

-- Empfehlung Nummer i als Vorschau laden. Standard die volle Verteilung; mit dem Haken „Auf meine Punkte rechnen“
-- (Entscheidung des Nutzers vom 20.11.2026) das Beste mit deinen Punkten – nur bei berechneten (sie haben Werte je Talent).
-- i: Nummer in der Empfehlung, alt: Nummer unter den Alternativen anderer Spielweisen (Advice.Recommend).
-- Herkunft „aus der Empfehlung“ (Pick, UI.AdviceFollows) bekommt nur die oberste Empfehlung: Wer eine andere Zeile oder
-- eine Alternative anklickt, hat selbst gewählt – die nächste Antwort ersetzt das nicht (Gegenprüfung 19.12.2026 zur
-- Entscheidung „Nein, behalten (Empfohlen)“; vorher sprang die Vorschau von der geklickten zweiten Zeile zurück).
-- quiet: ohne Chatzeile (UI.AutoLoadAdvice)
function UI.LoadAdvice(host, i, alt, quiet)
    local ctx, why = UI.AdviceContext(host)
    if not ctx then ns.Print(why) return end
    local list = Advice.Recommend(ctx, Core.PlayerClass())
    local cand
    if alt then cand = list.alternatives and list.alternatives[alt] else cand = list[i or 1] end
    if not cand then ns.Print(L.ADVICE_RESULT_NONE) return end
    UI.LoadAdvicePreset(host, ctx, cand.preset, nil, not alt and (i or 1) == 1, quiet)
end

-- Eine Vorauswahl so laden, wie der Haken „Auf meine Punkte rechnen“ steht (LoadAdvice, ToggleOwnPoints, Klick in
-- „Vorlagen“ – UI.ClickPreset). Mit Haken baut „Bestes mit n Punkten“ auf den schon vergebenen Punkten auf und hält die
-- Reihen-Sperre (Spieltest 23.11.2026, Advice.BestPlan mit keep).
-- onCancel: bei „Nein“ auf die Rückfrage wegen ungespeicherter Änderungen.
-- advice: die Vorschau stammt aus der Empfehlung (Pick) – aus „Vorlagen“ nicht.
-- quiet: ohne Chatzeilen (automatisch nach einer Antwort, UI.AutoLoadAdvice): Der Grund, warum trotz Haken die volle
-- Verteilung lädt, käme sonst mit jeder Antwort neu in den Chat; der Klick auf die Zeile nennt ihn weiter.
function UI.LoadAdvicePreset(host, ctx, preset, onCancel, advice, quiet)
    if Advice.Answers().ownPoints then
        local plan, why = Advice.BestPlan(ctx, preset, Advice.OwnPoints(ctx), true)
        if plan then UI.LoadPlan(host, plan, onCancel, advice) return end
        -- volle Verteilung, mit dem Grund: recherchiert (keine Werte), keine Punkte, noch nichts mit Wert
        if not quiet then
            local name = Templates.PresetName(preset)
            if not Templates.IsComputed(preset) then ns.Print(L.ADVICE_OWN_NONE:format(name))
            else ns.Print(L["ADVICE_OWN_FAIL_" .. (why or "none")]:format(name)) end
        end
    end
    UI.SelectPreset(host, preset, onCancel, advice, quiet)
end

-- Klick auf eine Vorauswahl in „Vorlagen“: im eigenen Klassen-Talentbaum wie in „Empfehlung“ nach dem Haken „Auf meine
-- Punkte rechnen“ (Spieltest 23.11.2026: „bei vorlagen fehlt zudem die möglicheit "auf meine punkte rechnen"“), am
-- Vermächtnis die volle Vorauswahl. Beim Betrachten eines anderen Spielers nichts (P3-ezTalent-04): die Vorschau zeigt
-- ezTalent dort ohnehin nicht (UI.SyncPlan), ein Plan gegen den fremden Baum bliebe aber unter deiner Klasse gemerkt.
function UI.ClickPreset(host, preset)
    local here = UI.Context(host)
    if here and here.inspecting then ns.Print(L.INSPECT_BLOCKED) return end
    local ctx = UI.AdviceContext(host)
    if ctx then UI.LoadAdvicePreset(host, ctx, preset) else UI.SelectPreset(host, preset) end
end

-- Haken „Auf meine Punkte rechnen“ – eine Einstellung (Advice.Answers().ownPoints, je Charakter) und ein Verhalten
-- (UI.ToggleOwnPoints) in beiden Seitenteilen: „Empfehlung“ (Entscheidung des Nutzers vom 20.11.2026) und „Vorlagen“
-- (Spieltest 23.11.2026). quiet = true („Vorlagen“): ohne Vorschau lädt der Haken nichts (aus „Empfehlung“ lädt er dann
-- die Empfehlung). Gesperrt, wo er nichts bewirkt (betrachteter Spieler: UI.AdviceContext) – der Tooltip nennt den Grund.
-- → CheckRow mit row:Sync() (Stand und Sperre, aus Render)
function UI.OwnPointsBox(panel, host, quiet)
    local row = UI.CheckRow(panel, L.ADVICE_OWN_POINTS, L.ADVICE_OWN_POINTS_TIP,
        function() return Advice.Answers().ownPoints == true end,
        function(on) UI.ToggleOwnPoints(host, on, quiet) end)
    Core.Toolbar.ShowTipWhileDisabled(row.check)
    row.check:SetScript("OnEnter", function(self)
        local tip = L.ADVICE_OWN_POINTS_TIP
        if not self:IsEnabled() then tip = tip .. "\n\n" .. ns.Tone("bad", L.RATE_BLOCKED) end
        UI.ShowRowTip(self, L.ADVICE_OWN_POINTS, tip)
    end)
    function row:Sync()
        self.check:SetChecked(Advice.Answers().ownPoints == true)
        self.check:SetEnabled(UI.AdviceContext(host) ~= nil)
    end
    return row
end

-- Haken „Auf meine Punkte rechnen“: lädt sofort neu, beim Setzen wie beim Rausnehmen (Spieltest 21.11.2026: „auf
-- meine punkte rechnen muss autom. laden egal ob gesetzt oder rausgenommen wird der haken“): die Vorauswahl der
-- Vorschau (auch „Bestes mit n Punkten“ über seine Herkunft, auch eine außerhalb von „Passt zu dir“) im neuen Zustand;
-- ohne Vorschau die Empfehlung. Eine eigene Vorlage oder ein „Anpassen“ ohne Herkunft bleibt, wie sie ist (es gibt
-- nichts umzurechnen). „Nein“ auf die Rückfrage wegen ungespeicherter Änderungen nimmt den Haken zurück.
-- quiet (Haken in „Vorlagen“, Spieltest 23.11.2026): ohne Vorschau nichts laden – die Empfehlung käme dort überraschend.
-- Die Herkunft bleibt beim Umrechnen: Eine Vorschau aus der Empfehlung (plan.advice) ist es danach noch, eine selbst
-- gewählte wird keine.
function UI.ToggleOwnPoints(host, on, quiet)
    local was = Advice.Answers().ownPoints
    Advice.Set("ownPoints", on or nil)
    UI.Refresh()
    local ctx = UI.AdviceContext(host)
    if not ctx then return end
    local plan = UI.ActivePlan(host, ctx)
    if not plan then
        if not quiet and #Advice.Recommend(ctx, Core.PlayerClass()) > 0 then UI.LoadAdvice(host, 1) end
        return
    end
    local function Undo()
        Advice.Set("ownPoints", was)
        UI.Refresh()
    end
    -- „Für dich gerechnet“ (Teil 5) rechnet neu, statt die Grundlage zu laden
    if plan.kind == "new" and plan.own then UI.LoadOwnBuild(host, Undo) return end
    local key = (plan.kind == "preset" and plan.key) or (plan.kind == "new" and plan.from) or nil
    local preset = Templates.PresetByKey(key)
    if not preset then return end
    UI.LoadAdvicePreset(host, ctx, preset, Undo, plan.advice)
end

-- Das Beste des Bezugs mit den Punkten deines Baums als Vorschau (Bewerten): Blizzards Baum zeigt dann an jedem
-- Talent den Zielrang – gold, was fehlt, rot, was zu viel ist.
function UI.LoadBest(host)
    local ctx, why = UI.AdviceContext(host)
    if not ctx then ns.Print(why) return end
    local rating = Advice.Rate(ctx, nil, (UI.AdvicePrefer(ctx)))
    local plan, why = nil, "points"
    if rating then plan, why = Advice.BestPlan(ctx, rating.ref.preset, rating.points) end
    if plan then UI.LoadPlan(host, plan) return end
    ns.Print(why == "flat" and L.ADVICE_RATE_FLAT or (why == "points" and L.RATE_EMPTY or L.RATE_NONE))
end

-- „Neu fragen »“ und „alle Fragen wieder offen“ nehmen eine Vorschau aus der Empfehlung wieder weg – zurück zu
-- „Aktuelle Verteilung“ (Entscheidung des Nutzers vom 19.12.2026: „Ja, wegnehmen (Empfohlen)“). Nur wenn sie aus der
-- Empfehlung stammt und unverändert ist (UI.AdviceFollows, Marke aus UI.MarkAdvice); eine selbst gewählte oder
-- geänderte Vorschau bleibt, ebenso jede mit „Anpassen“ an. Derselbe Weg wie „Aktuelle Verteilung“ in „Vorlagen“
-- (Pick ohne Vorschau: nimmt Marke und gemerkte Vorschau weg, zeichnet neu) – ohne Rückfrage, im Kampf wie dort.
-- → true, wenn eine Vorschau weggenommen wurde (zeichnet selbst neu)
function UI.DropAdvicePreview(host)
    if type(host) ~= "table" then return false end
    local ctx = UI.AdviceContext(host)
    if not ctx then return false end
    local plan = UI.ActivePlan(host, ctx)
    if plan == nil or not UI.AdviceFollows(host, plan) then return false end
    Pick(host, ctx, nil, nil)
    return true
end

function UI.ResetAdvice(host)
    Advice.Reset()
    if not UI.DropAdvicePreview(host) then UI.Refresh() end
end

-- Darf eine neue Antwort diese Vorschau ersetzen? (Entscheidung des Nutzers vom 19.12.2026: „Nein, behalten
-- (Empfohlen)“ – automatisch geladen wird nur ohne Vorschau oder wenn die Vorschau selbst aus der Empfehlung stammt und
-- unverändert ist.) Aus der Empfehlung: plan.advice (Pick) – die oberste Empfehlung (automatisch oder per Klick auf
-- „Empfohlen:“) und „Für dich gerechnet“; die Marke übersteht /reload und den Gruppenwechsel (UI.MarkAdvice). Alles
-- selbst Gewählte bleibt – eine eigene Vorlage, eine Vorauswahl aus „Vorlagen“, eine andere Zeile oder Alternative
-- unter „Passt zu dir“, „Bestes mit n Punkten“ aus der Bewertung, geänderte Ränge, „Anpassen“ an.
function UI.AdviceFollows(host, plan)
    if host.editing then return false end
    if plan == nil then return true end
    return type(plan) == "table" and plan.advice == true and plan.kind ~= "own" and not plan.edited
end

-- Nach einer Antwort (Menü einer Frage, Klassenfrage, „Aus deinem Charakter übernehmen“) die oberste Empfehlung sofort
-- als Vorschau laden (Entscheidung des Nutzers vom 19.12.2026: „Laden, zwei Knöpfe weg (Empfohlen)“) – derselbe Weg wie
-- der Klick auf die Zeile „Empfohlen:“ (UI.LoadAdvice, achtet auf den Haken „Auf meine Punkte rechnen“); liegt „Für dich
-- gerechnet“ in der Vorschau, rechnet es neu. Ohne Empfehlung (alle Fragen offen) und bei einer selbst gewählten oder
-- geänderten Vorschau (UI.AdviceFollows) lädt nichts – ohne Rückfrage; dann lädt der Klick auf eine Zeile. Ohne
-- Chatzeilen (quiet): Die Meldungen des Ladens gehören zum Klick, nicht zu jeder Antwort.
-- → true, wenn geladen wurde (das Laden zeichnet selbst neu)
function UI.AutoLoadAdvice(host)
    local ctx = UI.AdviceContext(host)
    if not ctx then return false end
    local plan = UI.ActivePlan(host, ctx)
    if not UI.AdviceFollows(host, plan) then return false end
    -- alle Fragen wieder offen: wie „Neu fragen »“ – die Vorschau aus der Empfehlung geht mit weg
    if not Advice.Answered(Advice.Answers()) then return UI.DropAdvicePreview(host) end
    local class = Core.PlayerClass()
    if plan and plan.own and Advice.Now(Advice.OwnBuild, ctx, class) then
        UI.LoadOwnBuild(host)
        return true
    end
    if #Advice.Recommend(ctx, class) == 0 then return false end
    UI.LoadAdvice(host, 1, nil, true)
    return true
end

-- Menü einer Frage (Klick auf ihre Zeile): offen lassen oder eine Antwort. Wechselt die Rolle und passt die gewählte
-- Spielweise nicht mehr, wird sie wieder offen.
function UI.AdviceMenu(host, owner, key)
    local ctx = UI.AdviceContext(host)
    if not ctx then return end
    local class = Core.PlayerClass()
    local function Get()
        local v = Advice.Answers()[key]
        if v == nil then return "open" end
        -- „Hauptbaum“: die Antwort der Klassenfrage („2|base“, „2|pet|…“) gehört zu ihrem Baum (Teil 2)
        if key == "tree" and Advice.TreeOf(v) then return tostring(Advice.TreeOf(v)) end
        return v
    end
    local function Set(value)
        -- derselbe Baum noch einmal: die Antwort der Klassenfrage bleibt
        if key == "tree" and tonumber(value) and Advice.TreeOf(Advice.Answers().tree) == tonumber(value) then
            UI.Refresh()
            return
        end
        Advice.Set(key, value ~= "open" and value or nil)
        if key == "role" then
            local tree, fits = Advice.Answers().tree, false
            for _, o in ipairs(Advice.Options("tree", ctx, class, Advice.Answers())) do
                if o.value == tree or (Advice.TreeOf(tree) and o.value == tostring(Advice.TreeOf(tree))) then fits = true end
            end
            if tree ~= nil and not fits then Advice.Set("tree", nil) end
        end
        if not UI.AutoLoadAdvice(host) then UI.Refresh() end
    end
    local ok = Core.Menu.Open(owner, function(root)
        Core.Menu.Radio(root, L.ADVICE_OPEN, Get, Set, "open")
        for _, o in ipairs(Advice.Options(key, ctx, class, Advice.Answers())) do
            local entry = Core.Menu.Radio(root, o.text, Get, Set, o.value)
            if o.tip and Core.Menu.Tip then Core.Menu.Tip(entry, o.text, o.tip) end      -- style.label (Review 20.11.2026)
        end
    end)
    if not ok then ns.Print(L.BTN_COMPARE_NOMENU) end
end

-- Klassenfrage unter „Hauptbaum“ (Teil 2 vom 15.12.2026, Advice.ClassQuestion): Menü mit „offen“ (alle Verteilungen des
-- Baums) und den Antworten aus den Daten, je mit Beschreibung (style.label) im Tooltip.
function UI.ClassMenu(host, owner)
    local ctx = UI.AdviceContext(host)
    if not ctx then return end
    local question = Advice.ClassQuestion(ctx, Core.PlayerClass(), Advice.Answers())
    if not (question and question.options) then return end
    local open = tostring(question.tree)
    local function Get()
        local v = Advice.Answers().tree
        return Advice.ClassAnswerText(question, v) and v or "open"
    end
    local function Set(value)
        Advice.Set("tree", value ~= "open" and value or open)
        if not UI.AutoLoadAdvice(host) then UI.Refresh() end
    end
    local ok = Core.Menu.Open(owner, function(root)
        Core.Menu.Radio(root, L.ADVICE_OPEN, Get, Set, "open")
        for _, o in ipairs(question.options) do
            local entry = Core.Menu.Radio(root, o.text, Get, Set, o.value)
            if o.tip and Core.Menu.Tip then Core.Menu.Tip(entry, o.text, o.tip) end
        end
    end)
    if not ok then ns.Print(L.BTN_COMPARE_NOMENU) end
end

-- Zeilen der Klassenfrage: die Frage (nur wo die Antwort den Baum ändert) und je Verteilung, der ein Spielstil gleicht,
-- ein grauer Satz statt einer Frage.
function UI.ClassQuestionLines(host, ctx, class, answers, Add, suggest)
    local question = Advice.ClassQuestion(ctx, class, answers)
    if not question then return end
    if question.options then
        local text = Advice.ClassAnswerText(question, answers.tree)
        local mine = suggest and suggest.class
        Add({ text = question.title .. " »", sub = text and ns.Tone("gold", text) or UI.OpenText(mine),
            indent = UI.ENTRY_INDENT, font = "GameFontHighlight", tipTitle = question.title, tip = L.ADVICE_Q_CLASS_TIP,
            onClick = function(row) UI.ClassMenu(host, row) end })
    end
    for _, sentence in ipairs(question.same or {}) do
        Add({ text = ns.Tone("hint", sentence), indent = UI.ENTRY_INDENT })
    end
end

-- „offen“, mit Vorschlag aus dem Charakter grau dahinter (Teil 1)
function UI.OpenText(suggestion)
    if suggestion and suggestion.text then
        return ns.Tone("hint", L.ADVICE_OPEN .. "  " .. L.ADVICE_SUGGESTED:format(suggestion.text))
    end
    return ns.Tone("hint", L.ADVICE_OPEN)
end

-- Zeile „Aus deinem Charakter übernehmen“ (Teil 1, Leitlinie 3: sichtbar, ein Klick): die Vorschläge für die offenen
-- Fragen, im Tooltip je Antwort die Quelle. Mit host lädt das Übernehmen wie jede Antwort (UI.AutoLoadAdvice).
function UI.SuggestLine(suggest, Add, host)
    local parts, tips = {}, {}
    for _, key in ipairs(Advice.SUGGEST_KEYS) do
        local x = suggest[key]
        if x then
            parts[#parts + 1] = x.text
            local question = key == "class" and x.title or L["ADVICE_Q_" .. key]
            tips[#tips + 1] = L.ADVICE_SUGGEST_LINE:format(question, x.text, x.why)
        end
    end
    if #parts == 0 then return end
    tips[#tips + 1] = ""
    tips[#tips + 1] = L.ADVICE_SUGGEST_TIP:format(ns.PathText("OPT_HEADER_ADVICE", "OPT_adviceCharacter"))
    Add({ text = L.ADVICE_SUGGEST .. " »", sub = ns.Tone("gold", table.concat(parts, " · ")), indent = UI.ENTRY_INDENT,
        font = "GameFontHighlight", tipTitle = L.ADVICE_SUGGEST, tip = table.concat(tips, "\n"),
        onClick = function()
            Advice.ApplySuggestions(suggest)
            if not (host and UI.AutoLoadAdvice(host)) then UI.Refresh() end
        end })
end

-- Hinweis unter der Bewertung, wenn „Wofür“ PvP ist, es zum Hauptbaum des Bezugs aber keine PvP-Verteilung gibt
-- (Kampf-Schurke, 20.11.2026: „ist mein talentbaum nicht für pvp gut?“ – sonst liest man „82 %“ als PvP-Urteil).
-- Seit Rechenmodell 3 (PR 580) hat jede Schadens- und Heiler-Spezialisierung eine PvP-Verteilung; gleicht sie der
-- Grundverteilung, entfällt sie, und seit Rest 2 aus Paket 3 (03.12.2026, „A: Zweck anhängen“) trägt die
-- Grundverteilung dann selbst PvP – kein Hinweis. Übrig bleiben Tanks (keine PvP-Verteilung, orange) und Bäume ganz
-- ohne berechnete Verteilung (grau). Beide sagen dasselbe: es gibt keine PvP-Verteilung, die Bewertung gilt nicht für
-- PvP (ADVICE_RATE_NOT_FOR, ein Text). Vorher sagte der graue Hinweis „gleicht laut Rechenmodell der Grundverteilung“
-- (ADVICE_RATE_PVP_SAME) – im verbliebenen Fall falsch (Entscheidung des Nutzers vom 03.12.2026 „Ja, neuer Text“).
-- → Text, Ton oder nil
function UI.PvPNote(ctx, preset, class)
    local function ForPvP(p)
        for _, purpose in ipairs(Advice.Purposes(p)) do if purpose == "pvp" then return true end end
        return false
    end
    if type(preset) ~= "table" or ForPvP(preset) then return nil end
    local tree = tonumber(preset.tree)
    for _, p in ipairs(Templates.Presets(class)) do
        if ForPvP(p) and tonumber(p.tree) == tree then return nil end
    end
    local text = L.ADVICE_RATE_NOT_FOR:format(Advice.StyleLabel(ctx, preset), Templates.PresetName(preset))
    return text, Advice.Role(preset) == "tank" and "orange" or "hint"
end

-- Name eines Talents in einer Bewertung: der Verteilung bzw. des Clients.
function UI.RateTalentName(row)
    if row.preset then return Templates.TalentName(row.preset) end
    return Core.SpellName(row.spell) or tostring(row.spell)
end

-- Ampel als Punkt aus Blizzards Texturen (Schrift-Zeichen wie „●“ kennt Blizzards Schrift nicht sicher).
UI.ADVICE_LIGHT = { good = "Interface\\Common\\Indicator-Green", gold = "Interface\\Common\\Indicator-Yellow",
    bad = "Interface\\Common\\Indicator-Red", hint = "Interface\\Common\\Indicator-Gray" }
function UI.AdviceLight(tone)
    return (Core.Menu.IconMarkup(UI.ADVICE_LIGHT[tone] or UI.ADVICE_LIGHT.hint, 12))    -- ezCores Bild-Markup (Welle 27)
end

-- Tooltip einer Empfehlung: Begründung, Zweck, Grundlage (Leitlinie 11), was ein Klick lädt.
function UI.AdviceTip(cand, answers)
    local p = cand.preset
    local lines = {}
    if #cand.reasons > 0 then lines[#lines + 1] = L.ADVICE_TIP_WHY:format(table.concat(cand.reasons, ", ")) end
    -- Paket 6 des Plans „Eine Zielverteilung, jede Wirkungsart“ (02.12.2026): die Begründung nennt die drei größten Werte,
    -- mit Umschalt stehen alle da (Core.Tooltip.Detail: Umschalt-Taste oder Einstellung „immer Einzelheiten“)
    local f = cand.facts
    if f then
        local all = { { f.survivalAll, L.ADVICE_TIP_SURVIVAL_ALL }, { f.damageAll, L.ADVICE_TIP_DAMAGE_ALL } }
        local more = false
        for _, x in ipairs(all) do more = more or #(x[1] or {}) > Advice.PARTS_SHOWN end
        if Core.Tooltip and Core.Tooltip.Detail and Core.Tooltip.Detail() then
            for _, x in ipairs(all) do
                if #(x[1] or {}) > 0 then lines[#lines + 1] = x[2]:format(Advice.PartsText(x[1])) end
            end
        elseif more then
            lines[#lines + 1] = UI.StyleText("gray", L.ADVICE_TIP_SHIFT_ALL)
        end
    end
    local why = UI.PresetWhy(p)
    if why and why ~= "" then lines[#lines + 1] = why end
    for _, line in ipairs(UI.ComputedLines(p)) do lines[#lines + 1] = line end
    if not Templates.IsComputed(p) then lines[#lines + 1] = UI.GradeText(p) end
    lines[#lines + 1] = UI.RotationTip(p)
    local own = answers.ownPoints and Templates.IsComputed(p)
    if cand.facts then lines[#lines + 1] = UI.StyleText("gray", L.ADVICE_TIP_SOURCE) end   -- Quelle (Leitlinie 11)
    lines[#lines + 1] = ns.Tone("gold", own and L.ADVICE_TIP_LOAD_OWN or L.ADVICE_TIP_LOAD)
    return table.concat(lines, "\n")
end

-- Einzelheiten einer Bewertung: alle Unterschiede zum Bezug, dann die anderen Verteilungen.
local function AdviceDetails(host, rating, Add)
    local r = rating.ref
    for _, list in ipairs({ r.more, r.less }) do
        for _, row in ipairs(list) do
            local gain = row.theirs > row.mine
            Add({ text = UI.RateTalentName(row) .. ns.Tone("hint", "  " .. L.ADVICE_CHANGE:format(row.mine, row.theirs,
                (gain and "+" or "-") .. Core.Decimal(row.delta, 1))), indent = UI.DEEP_INDENT, font = "GameFontHighlightSmall" })
        end
    end
    if #rating.results > 1 then
        Add({ text = L.ADVICE_OTHERS, indent = UI.DETAIL_INDENT, font = "GameFontNormalSmall", before = 4 })
        for _, other in ipairs(rating.results) do
            if other ~= r then
                local pct = math.min(100, math.floor(other.pct + 0.5))
                Add({ text = UI.AdviceLight(Advice.Tone(other.pct)) .. " " .. Templates.PresetName(other.preset) .. "  "
                    .. ns.Tone("hint", Core.Percent(pct)), indent = UI.DEEP_INDENT, font = "GameFontHighlightSmall" })
            end
        end
    end
    Add({ text = ns.Tone("gold", L.ADVICE_AS_TEXT), indent = UI.DETAIL_INDENT, onClick = function() UI.Rate(host) end,
        tipTitle = L.ADVICE_AS_TEXT, tip = L.BTN_RATE_TIP })
end

-- Zeile „Für dich angepasst“ unter einer Bewertung mit points Punkten (dieselben Gewichte wie Advice.Rate): Kurzform
-- (Advice.NotesShort), jede Anpassung mit Grund im Tooltip; ohne Anpassung keine Zeile. Abschalten: Einstellung
-- „Empfehlung nach deinem Charakter“ (adviceCharacter).
function UI.AdjustLine(ctx, preset, Add, points)
    local _, notes = Advice.WeightsFor(ctx, preset, nil, points)
    local short = Advice.NotesShort(notes)
    if not short then return end
    local tip = {}
    for _, note in ipairs(notes) do tip[#tip + 1] = note.text end
    tip[#tip + 1] = ns.Tone("hint", L.ADVICE_ADJ_TIP:format(ns.PathText("OPT_HEADER_ADVICE", "OPT_adviceCharacter")))
    Add({ text = ns.Tone("orange", short), indent = UI.DETAIL_INDENT, font = "GameFontHighlightSmall",
        tipTitle = L.ADVICE_ADJ_TITLE, tip = table.concat(tip, "\n"), tipWide = true })
end

-- Umschalter „Einzelheiten ein/aus“ – hängt nicht an der Bewertung, steht darum auch unter „wird berechnet …“
local function DetailsToggle(host, Add)
    Add({ text = ns.Tone("gold", host.adviceDetails and L.ADVICE_DETAILS_OFF or L.ADVICE_DETAILS_ON), indent = UI.ENTRY_INDENT,
        onClick = function() host.adviceDetails = not host.adviceDetails UI.Refresh() end })
end

-- Abschnitt „Bewerten“. → nichts (fügt über Add an)
local function AdviceRating(host, ctx, Add)
    Add({ text = L.ADVICE_RATE, font = "GameFontNormal", before = 8 })
    -- die anderen Bäume nur mit aufgeklappten Einzelheiten (jede Suche kostet; Advice.Rate)
    local prefer, waiting = UI.AdvicePrefer(ctx)
    local rating, why = Advice.Rate(ctx, nil, prefer, nil, host.adviceDetails == true)
    -- eine Suche fehlt noch (Advice.Pass): Wartezeile, nach der Suche zeichnet ezTalent neu (20.12.2026)
    if waiting then rating, why = nil, "pending" end
    host.adviceRating = rating
    if why == "pending" then
        Add({ text = ns.Tone("hint", L.ADVICE_PENDING), indent = UI.ENTRY_INDENT, tipTitle = L.ADVICE_RATE,
            tip = L.ADVICE_PENDING_TIP })
        DetailsToggle(host, Add)
        return
    end
    if not rating then
        Add({ text = ns.Tone("hint", why == "empty" and L.RATE_EMPTY or L.RATE_NONE), indent = UI.ENTRY_INDENT })
        return
    end
    local r = rating.ref
    local pct = math.min(100, math.floor(r.pct + 0.5))
    local tone = r.flat and "hint" or Advice.Tone(r.pct)
    Add({ text = UI.AdviceLight(tone) .. " " .. ns.Tone(tone, L.ADVICE_RATE_LINE:format(Core.Percent(pct), rating.points)),
        sub = L.ADVICE_RATE_REF:format(Templates.PresetName(r.preset)), indent = UI.ENTRY_INDENT, font = "GameFontHighlight",
        tipTitle = L.ADVICE_RATE, tip = L.ADVICE_RATE_TIP })
    -- „Bestes mit n Punkten in die Vorschau »“ gleich unter der Bewertung: seit dem 19.12.2026 der einzige Einstieg (der
    -- Knopf „Bestes laden“ unten entfiel) – so früh wie möglich in der Liste. Ohne Rollen sichtbar ist sie damit nicht
    -- sicher (davor stehen Fragen und „Passt zu dir“); das klärt der Spieltest
    if not r.flat then
        Add({ text = ns.Tone("gold", L.ADVICE_LOAD_BEST:format(rating.points)), indent = UI.ENTRY_INDENT, onClick = function() UI.LoadBest(host) end,
            tipTitle = L.BTN_ADVICE_BEST, tip = L.BTN_ADVICE_BEST_TIP })
    end
    if r.flat then Add({ text = ns.Tone("hint", L.ADVICE_RATE_FLAT), indent = UI.DETAIL_INDENT }) end
    -- Für dich angepasst (Talentvorschläge je Charakter, Teile 3 und 4): sichtbar, was die Rechnung am Charakter ändert
    UI.AdjustLine(ctx, r.preset, Add, rating.points)
    -- PvP gewählt: sagen, wofür die Bewertung gilt, wenn es zum Hauptbaum keine PvP-Verteilung gibt (UI.PvPNote)
    if Advice.Answers().content == "pvp" then
        local text, tone = UI.PvPNote(ctx, r.preset, Core.PlayerClass())
        if text then Add({ text = ns.Tone(tone, text), indent = UI.DETAIL_INDENT }) end
    end
    -- die geladene Vorschau gegen denselben Bezug
    local plan = UI.ActivePlan(host, ctx)
    local previewRating, previewWhy
    if plan then previewRating, previewWhy = Advice.Rate(ctx, plan, r.preset.key) end
    if previewRating then
        local p = previewRating.ref
        Add({ text = UI.AdviceLight(p.flat and "hint" or Advice.Tone(p.pct)) .. " " .. L.ADVICE_RATE_PREVIEW:format(plan.name or "?",
            Core.Percent(math.min(100, math.floor(p.pct + 0.5))), previewRating.points), indent = UI.ENTRY_INDENT, font = "GameFontHighlightSmall" })
    elseif previewWhy == "pending" then
        -- die Suche für die Vorschau fehlt noch (Advice.Pass): nicht leer ohne Erklärung (Leitlinie 11)
        Add({ text = ns.Tone("hint", L.ADVICE_RATE_PREVIEW_PENDING:format(plan.name or "?") .. " " .. L.ADVICE_PENDING),
            indent = UI.ENTRY_INDENT, font = "GameFontHighlightSmall", tipTitle = L.ADVICE_RATE, tip = L.ADVICE_PENDING_TIP })
    end
    if #rating.changes > 0 then
        Add({ text = L.ADVICE_CHANGES, indent = UI.ENTRY_INDENT, font = "GameFontNormalSmall", before = 4 })
        for _, row in ipairs(rating.changes) do
            Add({ text = ns.Tone(row.gain and "good" or "bad", row.gain and "+ " or "- ") .. UI.RateTalentName(row)
                .. ns.Tone("hint", "  " .. L.ADVICE_CHANGE:format(row.mine, row.theirs,
                    (row.gain and "+" or "-") .. Core.Decimal(row.delta, 1))),
                indent = UI.DETAIL_INDENT, font = "GameFontHighlight", onClick = function() UI.LoadBest(host) end,
                tipTitle = UI.RateTalentName(row), tip = L.ADVICE_CHANGE_TIP })
        end
    elseif not r.flat then
        Add({ text = ns.Tone("good", L.ADVICE_NO_CHANGES), indent = UI.ENTRY_INDENT })
    end
    DetailsToggle(host, Add)
    if host.adviceDetails then AdviceDetails(host, rating, Add) end
    -- Grundlage (Leitlinie 11): Modell und Annahmen der Verteilung im Tooltip
    local c = r.preset.computed or {}
    local basis = UI.ComputedLines(r.preset)
    basis[#basis + 1] = UI.RotationTip(r.preset)
    Add({ text = ns.Tone("hint", (c.provisional and L.ADVICE_BASIS_PROVISIONAL or L.ADVICE_BASIS):format(tostring(c.model or "?"))),
        indent = UI.ENTRY_INDENT, gap = 8, tipTitle = Templates.PresetName(r.preset), tip = table.concat(basis, "\n"),
        tipWide = true })
end

-- Zeilen unter „Passt zu dir“: so viele Empfehlungen und Alternativen anderer Spielweisen
UI.ADVICE_SHOWN, UI.ADVICE_ALTS = 3, 2

-- Den eigenen Baum (Advice.OwnBuild, Teil 5) als Vorschau laden; ohne Ergebnis den Grund in den Chat.
function UI.LoadOwnBuild(host, onCancel)
    local ctx, why = UI.AdviceContext(host)
    if not ctx then ns.Print(why) return end
    local own, reason = Advice.Now(Advice.OwnBuild, ctx, Core.PlayerClass())     -- per Klick: sofort rechnen
    if own then UI.LoadPlan(host, own.plan, onCancel, true) return end
    ns.Print(L.ADVICE_OWN_BUILD .. " " .. (L["ADVICE_OWN_BUILD_" .. tostring(reason or "none")] or L.ADVICE_OWN_BUILD_none))
end

-- Zeile „Für dich gerechnet“ (Teil 5): Grundlage, Mischung, Punkte und – mit Teil 3 und 4 – was für dich angepasst ist;
-- ein Klick lädt den Baum. Ohne Ergebnis eine graue Zeile mit dem Grund (Leitlinie 11: nie leer ohne Erklärung).
-- → Ergebnis von Advice.OwnBuild oder nil
function UI.OwnBuildLine(host, ctx, class, answers, plan, Add)
    local own, why = Advice.OwnBuild(ctx, class, answers)
    if not own then
        if why == "pending" then
            Add({ text = ns.Tone("hint", L.ADVICE_OWN_BUILD .. " " .. L.ADVICE_PENDING), indent = UI.ENTRY_INDENT,
                font = "GameFontHighlightSmall", tipTitle = L.ADVICE_OWN_BUILD, tip = L.ADVICE_PENDING_TIP })
        elseif why ~= "answers" and why ~= "tree" then
            Add({ text = ns.Tone("hint", L.ADVICE_OWN_BUILD .. " " .. (L["ADVICE_OWN_BUILD_" .. tostring(why)] or L.ADVICE_OWN_BUILD_none)),
                indent = UI.ENTRY_INDENT, font = "GameFontHighlightSmall" })
        end
        return nil
    end
    local base = Templates.PresetName(own.preset)
    local mix = L.ADVICE_OWN_MIX:format(math.floor((1 - own.a) * 100 + 0.5), math.floor(own.a * 100 + 0.5))
    local sub = L.ADVICE_OWN_BUILD_SUB:format(base, mix, own.points)
    local tip = { L.ADVICE_OWN_BUILD_TIP, L.ADVICE_OWN_BUILD_FROM:format(base, mix) }
    local short = Advice.NotesShort(own.notes)
    if short then sub = sub .. " · " .. short end
    for _, note in ipairs(own.notes or {}) do tip[#tip + 1] = ns.Tone("orange", note.text) end
    tip[#tip + 1] = ns.Tone("gold", own.plan.keep and L.ADVICE_TIP_LOAD_OWN or L.ADVICE_OWN_BUILD_LOAD)
    Add({ text = ns.Tone("good", L.ADVICE_OWN_BUILD) .. " " .. base .. ns.Tone("hint", " · " .. table.concat(own.split, "/")),
        sub = sub, indent = UI.ENTRY_INDENT, font = "GameFontHighlight",
        selected = type(plan) == "table" and plan.own == true and plan.from == own.preset.key,
        onClick = function() UI.LoadOwnBuild(host) end, tipTitle = L.ADVICE_OWN_BUILD_NAME:format(base),
        tip = table.concat(tip, "\n"), tipWide = true })
    return own
end

-- Zeilen des Seitenteils „Empfehlung“.
function UI.AdviceLines(host, ctx)
    local lines = {}
    local function Add(line) lines[#lines + 1] = line end
    local class = Core.PlayerClass()
    local answers = Advice.Answers()
    -- Antworten je Talentgruppe (15.12.2026): mit zwei Gruppen sagt die Überschrift, für welche sie gelten
    local group = Advice.GroupLabel()
    Add({ text = group and L.ADVICE_QUESTIONS_GROUP:format(group) or L.ADVICE_QUESTIONS, font = "GameFontNormal",
        tipTitle = group and L.ADVICE_QUESTIONS or nil, tip = group and L.ADVICE_QUESTIONS_GROUP_TIP or nil })
    -- „Neu fragen »“ (bis 19.12.2026 ein Knopf unten; Entscheidung des Nutzers: eine Zeile oben unter „Wie willst du
    -- spielen?“): immer da, damit die Fragen darunter nicht springen – ohne Antwort grau und ohne Klick. Der Tooltip
    -- sagt in beiden Zuständen, was die Zeile tut; der frühere Zusatz ADVICE_RESULT_NONE („Beantworte oben eine Frage –
    -- dann steht hier die passende Verteilung“) passte nur zum Knopf unten: Die Fragen stehen jetzt darunter
    -- (Gegenprüfung 19.12.2026). Grau steht darunter der Grund (ADVICE_RESET_NONE).
    local answered = Advice.Answered(answers)
    Add({ text = ns.Tone(answered and "gold" or "hint", L.BTN_ADVICE_RESET .. " »"), indent = UI.ENTRY_INDENT,
        tipTitle = L.BTN_ADVICE_RESET,
        tip = answered and L.BTN_ADVICE_RESET_TIP or (L.BTN_ADVICE_RESET_TIP .. "\n\n" .. ns.Tone("bad", L.ADVICE_RESET_NONE)),
        onClick = answered and function() UI.ResetAdvice(host) end or nil })
    -- Vorschlag aus dem Charakter (Teil 1): eine Zeile zum Übernehmen, offene Fragen zeigen ihn grau
    local suggest = Advice.Suggestions(ctx, class, answers)
    UI.SuggestLine(suggest, Add, host)
    for _, q in ipairs(Advice.QUESTIONS) do
        local text = Advice.AnswerText(q.key, answers[q.key], ctx, class)
        -- Frage oben, Antwort darunter (Spielbefund 20.11.2026: „Spielweis…“ abgeschnitten, als beides in einer Zeile stand)
        Add({ text = L["ADVICE_Q_" .. q.key] .. " »", sub = text and ns.Tone("gold", text) or UI.OpenText(suggest[q.key]),
            indent = UI.ENTRY_INDENT, font = "GameFontHighlight", tipTitle = L["ADVICE_Q_" .. q.key], tip = Advice.QuestionTip(q.key),
            onClick = function(row) UI.AdviceMenu(host, row, q.key) end })
        if q.key == "tree" then UI.ClassQuestionLines(host, ctx, class, answers, Add, suggest) end
    end
    Add({ text = L.ADVICE_RESULT, font = "GameFontNormal", before = 8 })
    local list = Advice.Recommend(ctx, class, answers)
    if #list == 0 then
        Add({ text = ns.Tone("hint", Advice.Answered(answers) and L.RATE_NONE or L.ADVICE_RESULT_NONE), indent = UI.ENTRY_INDENT })
    else
        -- Für den Zweck gibt es in der gewählten Spielweise nichts: sagen, statt still eine andere zu nehmen
        if list.missing then
            local what = list.missing.content and Advice.PurposeName(list.missing.content) or ""
            local first = Templates.PresetName(list[1].preset)
            local m = list.missing
            local text
            if m.related then
                -- der verwandte Zweck zählt (Advice.Recommend, Plan Teil A6): „Für Dungeon gilt die Raid-Verteilung“
                text = L.ADVICE_MISSING_RELATED:format(what, Advice.PurposeName(m.related), first)
            elseif m.styleNone then text = L.ADVICE_STYLE_NONE:format(m.style, first)
            elseif m.style then text = L.ADVICE_MISSING:format(m.style, what, first)
            elseif m.role then text = L.ADVICE_MISSING_ROLE:format(what, first)
            else text = L.ADVICE_MISSING_ANY:format(what, first) end
            Add({ text = ns.Tone("orange", text), indent = UI.ENTRY_INDENT })
        end
        -- Markiert ist die Zeile, deren Verteilung in der Vorschau liegt – wie in „Vorlagen“ (UI.PresetLoaded); die
        -- Empfehlung selbst zeigt nur das Wort „Empfohlen:“, keinen eigenen Hintergrund (Spieltest 21.11.2026: „die
        -- empfohlene vorlage brauch keinen extra hintergrund“).
        local plan = UI.ActivePlan(host, ctx)
        -- Marke „gilt für ezGear“ (Plan Teil A6, Leitlinie 3: sichtbar): die Zeile, deren Verteilung ezGear nimmt
        -- (UI.GearKey) – „Empfohlen:“ bleibt die Empfehlung
        local gearKey = UI.GearKey()
        local function GearMark(p) return (gearKey ~= nil and p.key == gearKey) and ns.Tone("hint", "  " .. L.ADVICE_FOR_GEAR) or "" end
        local function GearTip(p, tip)
            if gearKey == nil or p.key ~= gearKey then return tip end
            return tip .. "\n" .. ns.Tone("hint", L.ADVICE_FOR_GEAR_TIP)
        end
        -- Eigener Baum aus den Antworten (Teil 5): eine Zeile „Für dich gerechnet“ über den fertigen Verteilungen; diese
        -- bleiben als Vergleich mit Ampel (ihr Wert mit denselben Gewichten, Advice.OwnShare)
        local own = UI.OwnBuildLine(host, ctx, class, answers, plan, Add)
        for i = 1, math.min(UI.ADVICE_SHOWN, #list) do
            local cand = list[i]
            local p = cand.preset
            local split = type(p.split) == "string" and p.split or ""
            local share = own and Advice.OwnShare(ctx, own, p)
            local light = share and (UI.AdviceLight(Advice.Tone(share)) .. " ") or ""
            local tip = UI.AdviceTip(cand, answers)
            if share then tip = tip .. "\n" .. ns.Tone("hint", L.ADVICE_OWN_SHARE:format(Core.Percent(math.min(100, math.floor(share + 0.5))))) end
            Add({ text = light .. (i == 1 and (ns.Tone("good", L.ADVICE_FIRST) .. " ") or "") .. Templates.PresetName(p)
                    .. (split ~= "" and ns.Tone("hint", " · " .. split) or "") .. GearMark(p),
                sub = #cand.reasons > 0 and table.concat(cand.reasons, " · ") or L.ADVICE_WHY_NONE,
                indent = UI.ENTRY_INDENT, font = i == 1 and "GameFontHighlight" or "GameFontHighlightSmall",
                selected = UI.PresetLoaded(plan, p) and not (plan and plan.own),
                onClick = function() UI.LoadAdvice(host, i) end, tipTitle = Templates.PresetName(p),
                tip = GearTip(p, tip), tipWide = true })
        end
        -- andere Spielweisen, die für den Zweck gedacht sind: nur darunter, als Alternative
        for j = 1, math.min(UI.ADVICE_ALTS, #(list.alternatives or {})) do
            local cand = list.alternatives[j]
            local p = cand.preset
            Add({ text = ns.Tone("hint", L.ADVICE_ALTERNATIVE) .. " " .. Templates.PresetName(p)
                    .. (type(p.split) == "string" and ns.Tone("hint", " · " .. p.split) or "") .. GearMark(p),
                sub = L.ADVICE_ALTERNATIVE_WHY:format(Advice.StyleLabel(ctx, p)), indent = UI.ENTRY_INDENT, font = "GameFontHighlightSmall",
                before = j == 1 and 4 or nil, selected = UI.PresetLoaded(plan, p) and not (plan and plan.own),
                onClick = function() UI.LoadAdvice(host, nil, j) end,
                tipTitle = Templates.PresetName(p), tip = GearTip(p, UI.AdviceTip(cand, answers)), tipWide = true })
        end
        if answers.ownPoints then
            local points = Advice.OwnPoints(ctx)
            Add({ text = ns.Tone("hint", L.ADVICE_OWN_LINE:format(points or 0)), indent = UI.ENTRY_INDENT })
        end
    end
    AdviceRating(host, ctx, Add)
    return lines
end

local function BuildAdvicePanel(host)
    local panel = NewPanel(host, L.ADVICE_TITLE)
    -- Keine Knöpfe mehr unten (Entscheidung des Nutzers vom 19.12.2026: „Laden, zwei Knöpfe weg (Empfohlen)“): „Laden“
    -- ist der Klick auf eine Zeile unter „Passt zu dir“ (und eine Antwort lädt sofort, UI.AutoLoadAdvice), „Bestes laden“
    -- die goldene Zeile unter der Bewertung, „Neu fragen“ die Zeile unter „Wie willst du spielen?“ (UI.AdviceLines). Die
    -- Funktionen bleiben (UI.LoadAdvice, UI.LoadBest, UI.ResetAdvice); der Platz der Knopfreihe gehört der Liste.
    panel.buttons = {}
    -- Haken „Auf meine Punkte rechnen“ (Entscheidung des Nutzers vom 20.11.2026), je Charakter gemerkt
    panel.ownPoints = UI.OwnPointsBox(panel, host)
    function panel:LayoutButtons(width)
        return UI.LayoutButtons(self, width, {}, self.ownPoints) + 8
    end
    panel:Layout(panel.width or UI.PANEL_WIDTH)
    function panel:Render()
        local ctx, why = UI.AdviceContext(host)
        if not ctx then
            SetHead(self, why or "")
            UI.Fill(self.scroll, {})
            self.ownPoints:Sync()
            return
        end
        SetHead(self, UI.HeadText(ctx))
        UI.Fill(self.scroll, UI.AdviceLines(host, ctx))
        self.ownPoints:Sync()
    end
    return panel
end

---------------------------------------------------------------------------
-- Seitenteil „Twinks“ (TL-12): die Übersicht der eigenen Charaktere als drittes Seitenteil am Talentfenster
-- (vorher nur ein Textfenster). Je Twink eine Zeile „Name · Stufe Klasse · Punkte je Baum“; ein Klick klappt die
-- Einzelheiten auf (Vorlage, Berufe, Vermächtnis) – ein zweiter wieder zu. Die Daten kommen aus Roster.List
-- (ezCores Charakterliste und Berufe, dazu was ezTalent je Twink merkt); „Als Text zeigen“ öffnet den Text zum Kopieren.
---------------------------------------------------------------------------

-- Aufbau wie „Vorlagen“ (Spieltest 21.11.2026: „gleiches design und formatierung … der größte ausreißer ist twinks“):
-- Überschriften „Dieser Charakter“ und „Weitere Charaktere“, je Charakter Name als Zeile und „Stufe Klasse · Punkte“
-- als Unterzeile, eingerückt, Abstände UI.ENTRY_GAP/UI.SECTION_GAP; die aufgeklappte Zeile ist markiert wie die
-- geladene Vorlage, ihre Einzelheiten stehen darunter wie die Quellen einer Vorauswahl.
function UI.RosterLines(host)
    local lines = {}
    local list = ns.Roster.List()
    for pass = 1, 2 do
        local me, headed = pass == 1, false
        for _, row in ipairs(list) do
            if (row.isMe == true) == me then
                if not headed then
                    lines[#lines + 1] = { text = me and L.ROSTER_SECTION_ME or L.ROSTER_SECTION_OTHERS, font = UI.FONTS.section,
                        section = true, before = #lines > 0 and (UI.SECTION_GAP - UI.ENTRY_GAP) or nil }
                    headed = true
                end
                local open = host.rosterOpen == row.key
                local details = ns.Roster.Details(row)
                lines[#lines + 1] = { text = row.name .. (row.isMe and (" " .. ns.Tone("hint", L.ROSTER_ME)) or "")
                        .. (open and "" or ns.Tone("hint", " »")),
                    sub = ns.Roster.Head(row) .. " · " .. (row.talents or L.ROSTER_UNKNOWN),
                    font = UI.FONTS.row, indent = UI.ENTRY_INDENT, selected = open, gap = UI.ENTRY_GAP, tipTitle = row.name,
                    tip = table.concat(details, "\n") .. "\n\n" .. L.ROSTER_ROW_TIP, tipWide = true,
                    onClick = function()
                        host.rosterOpen = (host.rosterOpen ~= row.key) and row.key or nil
                        UI.Refresh()
                    end }
                if open then
                    for i, detail in ipairs(details) do
                        lines[#lines + 1] = { text = detail, font = UI.FONTS.note, indent = UI.DETAIL_INDENT,
                            gap = i == #details and UI.ENTRY_GAP or 2 }
                    end
                end
            end
        end
    end
    if #lines == 0 then lines[1] = { text = L.ROSTER_EMPTY, font = UI.FONTS.sub, indent = UI.ENTRY_INDENT } end
    return lines
end

local function BuildRosterPanel(host)
    local panel = NewPanel(host, L.ROSTER_PANEL_TITLE)
    panel.buttons = {
        text = Button(panel, L.BTN_ROSTER_TEXT, L.BTN_ROSTER_TEXT_TIP, function() ns.Roster.ShowText() end, 92, true),
    }
    -- Knopfreihe wie „Empfehlung“ und „Vorlagen“ (Spieltest 21.11.2026: vorher ein Knopf über die ganze Breite)
    function panel:LayoutButtons(width)
        return UI.LayoutButtons(self, width, { self.buttons.text }) + 8
    end
    panel:Layout(panel.width or UI.PANEL_WIDTH)
    function panel:Render()
        SetHead(self, L.ROSTER_HINT)
        UI.Fill(self.scroll, UI.RosterLines(host))
    end
    return panel
end

---------------------------------------------------------------------------
-- Reiter und Fenster
---------------------------------------------------------------------------

-- „Vorlagen“ steht an beiden Fenstern immer (Einstellungs-Prüfung 19.11.2026, Nr. 37 und 39: Kernfunktion, öffnet sich
-- nur auf Klick; bis dahin Schalter templatesTab bzw. legacyTab).
local function TabEnabled(host, key)
    if key == "effects" then return ns.Enabled("effectsTab") end
    if key == "advice" then return ns.Enabled("adviceTab") end
    if key == "roster" then return ns.Enabled("rosterTab") end
    return true
end

-- Welches Seitenteil war an diesem Fenster zuletzt offen? (ezTalentDB.ui.open[kind] = Schlüssel oder false)
-- Noch nie gemerkt: am Talentfenster „Vorlagen“ (Spieltest 14.11.2026: beim Öffnen war nichts von ezTalent zu sehen),
-- am Vermächtnis-Fenster nichts.
local function OpenStore(create)
    local ui = ns.db and ns.db.ui
    if type(ui) ~= "table" then return nil end
    if type(ui.open) ~= "table" then
        if not create then return nil end
        ui.open = {}
    end
    return ui.open
end

function UI.RememberedOpen(host)
    local store = OpenStore(false)
    local key = store and store[host.kind]
    if key == nil and host.kind == "class" then key = "templates" end
    return (type(key) == "string" and host.panels[key]) and key or nil
end

function UI.RememberOpen(host)
    local store = OpenStore(true)
    if store then store[host.kind] = host.open or false end
end

-- quiet = true: nur zeigen, nichts merken (Wiederherstellen beim Öffnen des Fensters)
function UI.Toggle(host, key, quiet)
    local panel = host.panels[key]
    if not panel then return end
    if host.open == key and panel:IsShown() then
        panel:Hide()
        host.open = nil
        UI.GiveRoom(host)      -- kein Seitenteil mehr offen: Blizzards Lage und Größe zurück (TL-13)
    else
        -- Wechsel zwischen Seitenteilen: Blizzards Fenster bleibt, wo es ist (kein Zurück und gleich wieder Rücken)
        host.switching = true
        for other, p in pairs(host.panels) do
            if other ~= key then p:Hide() end
        end
        host.switching = nil
        host.open = key
        UI.Place(host, panel, true)
        panel:Show()
        RenderPanel(panel)
    end
    if not quiet then UI.RememberOpen(host) end
    UI.UpdateTabs(host)
    TourSoon(host)
end

-- Ein Seitenteil öffnen (offen lassen, wenn es schon offen ist). → true, wenn es jetzt offen ist
function UI.Open(host, key)
    local panel = host and host.panels[key]
    if not (panel and TabEnabled(host, key)) then return false end
    if host.open == key and panel:IsShown() then
        RenderPanel(panel)
    else
        UI.Toggle(host, key)
    end
    return host.open == key
end

-- /ezt twinks, Knopf „Twinks“ (Einstellungen, Seitenteil „Vorlagen“): das Seitenteil „Twinks“ am Talentfenster
-- öffnen – das Fenster vorher öffnen, wenn es zu ist (nicht im Kampf). → true, wenn das Seitenteil jetzt zu sehen ist;
-- false = Rückfall Text (Roster.Show)
function UI.ShowRoster()
    if not ns.Enabled("rosterTab") then return false end
    UI.pendingBuild = nil       -- eine vorgemerkte Vorlage (ShowBuild) klappte sonst darüber „Vorlagen“ auf
    local host = UI.hosts.class
    if not (host and Read(host.parent, "IsVisible") == true) then
        if Core.InCombat() then return false end
        if Core.PanelShown("talents") ~= true then ns.OpenTalents() end
        host = UI.hosts.class
    end
    if not (host and Read(host.parent, "IsVisible") == true) then return false end
    host.restored = true      -- nicht danach noch das gemerkte Seitenteil aufklappen (RestoreOpen)
    return UI.Open(host, "roster")
end

-- Eine Vorauswahl im Talentfenster zeigen (Knopf auf ezCombats Seite „Deine Rotation“, 24.11.2026): Seitenteil
-- „Vorlagen“, Vorschau laden – wie ein Klick dort, gesetzt wird nichts. Ist Blizzards Fenster offen, aber nicht auf den
-- Talenten (Zauberbuch, auch im Kampf), schaltet ezTalent nicht um – das verunreinigte Blizzards Aktionsleisten
-- (ezCore/Kern/Panels.lua, „selfOnly“; Spielbefund „leiste weg“ vom 23.11.2026). Dann wartet die Vorlage, bis der Spieler selbst zu den Talenten wechselt (höchstens UI.BUILD_WAIT Sekunden). Nur bei
-- geschlossenem Fenster öffnet ezTalent es, außerhalb des Kampfes.
-- → true (zu sehen, Rückfrage läuft oder vorgemerkt) | false (der Grund steht im Chat)
UI.BUILD_WAIT = 300

local function LoadBuild(host, preset)
    local ctx = UI.Context(host)
    if ctx and ctx.inspecting then ns.Print(L.BUILD_INSPECT) return false end
    if not UI.AdviceContext(host) then ns.Print(L.APPLY_FAIL_noconfig) return false end
    host.restored = true      -- nicht danach noch das gemerkte Seitenteil aufklappen (RestoreOpen)
    if not UI.Open(host, "templates") then ns.Print(L.BUILD_NO_WINDOW) return false end
    UI.ClickPreset(host, preset)
    return true
end

-- Das Talentfenster ist aufgegangen: eine vorgemerkte Vorlage zeigen. Beim Betrachten eines anderen und solange der
-- Client noch keine Konfiguration nennt, wartet sie weiter. → true, wenn sie jetzt zu sehen ist
function UI.ShowPendingBuild(host)
    local pending = UI.pendingBuild
    if not pending or host.kind ~= "class" or Read(host.parent, "IsVisible") ~= true then return false end
    if GetTime() > pending.till then
        UI.pendingBuild = nil
        return false
    end
    if not UI.AdviceContext(host) then return false end
    UI.pendingBuild = nil
    local preset = Templates.PresetByKey(pending.key)
    return preset ~= nil and LoadBuild(host, preset)
end

function UI.ShowBuild(key)
    local preset = Templates.PresetByKey(key)
    if not preset then ns.Print(L.BUILD_UNKNOWN) return false end
    UI.pendingBuild = nil
    local host = UI.hosts.class
    local shown = host and Read(host.parent, "IsVisible") == true
    if not shown then
        local why = Core.Panels.SelfOpen("talents")     -- Zauberbuch, Klick-Zauber oder bei Alt+Z die Talente selbst
        if not why then
            if Core.InCombat() then Core.CombatNotice(ns, L.BUILD_COMBAT_WHAT) return false end
            local _, reason = ns.OpenTalents(true)
            why = reason == "self" and reason or nil     -- ezCore lässt auch das Öffnen beim Spieler
        end
        if why then
            UI.pendingBuild = { key = key, till = GetTime() + UI.BUILD_WAIT }
            ns.Print(L.BUILD_WAIT:format(Templates.PresetName(preset), Core.Panels.SelfWay("talents")))
            return true
        end
        host = UI.hosts.class
        shown = host and Read(host.parent, "IsVisible") == true
    end
    if not shown then ns.Print(L.BUILD_NO_WINDOW) return false end
    return LoadBuild(host, preset)
end

-- Beim ersten Öffnen des Fensters in dieser Sitzung das zuletzt offene Seitenteil wieder aufklappen – nur wenn es
-- außen neben das Fenster passt, notfalls nachdem ezTalent Platz gemacht hat (TL-13); innen verdeckte es den Baum, das
-- soll nie von selbst geschehen.
function UI.RestoreOpen(host)
    if host.restored then return end
    host.restored = true
    if host.open then return end
    local key = UI.RememberedOpen(host)
    if not (key and TabEnabled(host, key)) then return end
    if UI.PanelWidth(host.anchor, host.panels[key], host.gap) == nil and not UI.CanMakeRoom(host, host.panels[key]) then return end
    UI.Toggle(host, key, true)
end

local TAB_ICONS = { templates = "Interface\\Icons\\INV_Misc_Book_09", effects = "Interface\\Icons\\INV_Misc_Book_11",
    roster = "Interface\\Icons\\INV_Misc_GroupNeedMore", advice = "Interface\\Icons\\INV_Misc_QuestionMark" }

local function BuildTab(host, key, order, title, tip)
    local tab = Core.CreateSideTab(host.parent, { key = "ezTalent." .. key, order = order, anchor = host.anchor,
        start = host.tabStart, owner = ADDON })
    if type(tab.Icon) == "table" then tab.Icon:SetTexture(TAB_ICONS[key]) end
    tab:SetScript("OnClick", Core.SideTabClick(function() UI.Toggle(host, key) end))
    tab:SetScript("OnEnter", function(self) Core.ShowTip(self, title, tip, "ANCHOR_RIGHT") end)
    return tab
end

-- Ein Knopf „Vorlagen“ (Spielbefund des Nutzers vom 19.11.2026: „talente hat 2 vorlagen buttons... unsinn“): der
-- Seitenreiter im Stapel mit „Auswirkungen“ und „Twinks“. Der zweite Klappknopf „Vorlagen »“ neben Blizzards Suchfeld
-- (BuildToggle, UI.UpdateToggle, PlaceClassToggle, UI.TOGGLE_LEVEL) ist entfernt – er öffnete dasselbe Seitenteil.

function UI.ApplySettings()
    for _, host in pairs(UI.hosts) do
        for key, tab in pairs(host.tabs) do
            local on = TabEnabled(host, key)
            tab:SetShown(on)
            if not on and host.panels[key] then host.panels[key]:Hide() end
        end
        TourSoon(host)
        -- „Talentfenster rücken“ aus: Blizzards Lage und Größe sofort zurück, das offene Seitenteil neu setzen
        if host.moved and not ns.Enabled("makeRoom") then
            UI.GiveRoom(host)
            ns.Try("UI", UI.PlaceOpen, host)
        elseif ns.Enabled("makeRoom") and host.open and host.panels[host.open] and host.panels[host.open].inside then
            ns.Try("UI", UI.PlaceOpen, host)        -- wieder an: gleich Platz machen statt innen
        end
    end
end

-- Die geladene Vorschau in Blizzards Baum zeigen bzw. abgleichen (Plan.Sync) – auch bei zugeklapptem Seitenteil,
-- solange das Fenster offen und „Vorlagen“ an diesem Fenster eingeschaltet ist. → Zahl der gezeigten Zahlen
function UI.SyncPlan(host)
    if Read(host.parent, "IsVisible") ~= true then return 0 end
    local ctx = UI.Context(host)
    -- nie über dem Baum eines betrachteten Spielers: die Zahlen gälten dessen Rängen
    local plan = ctx and not ctx.inspecting and TabEnabled(host, "templates") and UI.ActivePlan(host, ctx) or nil
    return Plan.Sync(host, ctx, plan, {
        editing = host.editing == true and plan ~= nil,
        onAdjust = function(nodeID, delta) UI.AdjustPlan(host, nodeID, delta) end,
        tipFn = function(nodeID)
            local now = UI.Context(host)
            local node = now and Traits.Node(now.configID, nodeID)
            if not node then return nil end
            return Plan.TipText(UI.ActivePlan(host, now), now, node)
        end,
    })
end

-- Nur sichtbare Seitenteile neu zeichnen: ein offenes Seitenteil bleibt „shown“, wenn Blizzards Fenster zugeht
-- (Kind des Fensters) – IsVisible prüft auch die Eltern.
-- Der Reiter des offenen Seitenteils ist markiert (goldener Leuchtrand, Core.CheckSideTabs – dieselbe Regel wie bei
-- ezCraft; Spieltest 21.11.2026: „das ausgewählte menü wird nicht hervorgehoben (goldener rahmen wie bei ezcraft)“).
function UI.UpdateTabs(host)
    local panel = host.open and host.panels[host.open]
    return Core.CheckSideTabs(host.tabs, panel and panel:IsShown() and host.open or nil)
end

local function RefreshHosts()
    for _, host in pairs(UI.hosts) do
        ns.Try("UI", UI.UpdateTabs, host)
        local panel = host.open and host.panels[host.open]
        if panel and panel:IsVisible() then RenderPanel(panel) end
        ns.Try("UI", UI.SyncPlan, host)
        ns.Try("UI", UI.UpdateTreeLabel, host)
    end
end

function UI.Refresh()
    -- Vormerkung für die (bisher) inaktive Spezialisierung zuerst (Nr. 29); sie ruft UI.Apply und damit UI.Refresh erneut
    if UI.hosts.class then ns.Try("UI", UI.RunQueued, UI.hosts.class) end
    -- danach ein Zeichenlauf (Advice.Pass): es wird nur noch gelesen, Gelesenes gilt bis zum Ende, Suchen in Scheiben
    Advice.Pass(RefreshHosts)      -- jeder Teil darin mit ns.Try
end

-- Die gewählte Vorlage oben im Talentfenster (Spieltest 21.11.2026 mit Bild, ein rotes Rechteck im leeren Streifen
-- unter Blizzards Reitern „Primär/Sekundär“: „dazu sollte hier in dem rechteck die ausgewählte vorlage stehen“).
-- Derselbe Text wie der Kopf von „Vorlagen“ (UI.PlanTitle); ein Klick öffnet „Vorlagen“ (Leitlinie 3). Lage nach
-- Blizzards Camelot-Talentfenster (Gethe/wow-ui-source, Zweig forever, Blizzard_PlayerSpells/Camelot/ClassTalents/
-- Blizzard_ClassTalentsFrame.xml): TabSystem sitzt mit BOTTOMLEFT x=70 auf BackgroundBorder, „Unverteilt“
-- (ClassCurrencyDisplay) rechts oben in derselben Höhe, ActiveSpec (164 breit) oben mittig – die Zeile beginnt unter
-- den Reitern und endet vor der Mitte. Nur eigener Rahmen als Kind von Blizzards Fenster, nichts an Blizzards Teilen.
-- Ebene wie Blizzards Kopfteile (TabSystem, SearchBox: frameLevel 1010), damit die Abdunklung über dem Baum
-- (DisabledOverlay an ClassBackground – inaktive Spezialisierung, „Übernehmen“ läuft) die Zeile nicht verdeckt; unter
-- der Suchvorschau (2000). Ohne BackgroundBorder (andere Fassung des Fensters) keine Zeile – sonst läge sie auf den
-- Reitern (Review 21.11.2026).
UI.TREE_LABEL_LEFT, UI.TREE_LABEL_TOP, UI.TREE_LABEL_CENTER_GAP, UI.TREE_LABEL_LEVEL = 70, -8, 100, 1010

local function BuildTreeLabel(host)
    local talents = host.parent
    local border = talents.BackgroundBorder
    if type(border) ~= "table" then return nil end
    local label = CreateFrame("Button", nil, talents)
    label:SetFrameLevel(UI.TREE_LABEL_LEVEL)
    label:SetHeight(22)
    label:SetPoint("TOPLEFT", border, "TOPLEFT", UI.TREE_LABEL_LEFT, UI.TREE_LABEL_TOP)
    label:SetPoint("RIGHT", border, "TOP", -UI.TREE_LABEL_CENTER_GAP, 0)
    label.text = label:CreateFontString(nil, "OVERLAY", "SystemFont_Shadow_Med1")
    label.text:SetPoint("LEFT", label, "LEFT", 0, 0)
    label.text:SetPoint("RIGHT", label, "RIGHT", 0, 0)
    label.text:SetJustifyH("LEFT")
    Core.Call(label.text.SetWordWrap, label.text, false)
    label:SetScript("OnClick", function()
        ns.Try("UI", function() if host.open ~= "templates" then UI.Open(host, "templates") end end)
    end)
    label:SetScript("OnEnter", function(self) UI.ShowRowTip(self, L.TREE_LABEL_TITLE, L.TREE_LABEL_TIP) end)
    label:SetScript("OnLeave", GameTooltip_Hide)
    return label
end

-- Text der Zeile oben im Talentfenster neu setzen; beim Betrachten eines anderen Spielers leer. Nur bei offenem
-- Fenster (wie UI.SyncPlan): beim Öffnen zeichnet UI.Refresh ohnehin neu (Review 21.11.2026).
function UI.UpdateTreeLabel(host)
    local label = host.treeLabel
    if not label or Read(host.parent, "IsVisible") ~= true then return end
    local ctx = UI.Context(host)
    if not (ctx and ctx.scope) or ctx.inspecting then
        label:Hide()
        return
    end
    label.text:SetText(UI.PlanTitle(ctx, UI.ActivePlan(host, ctx)))
    label:Show()
end

local refreshSoon = ns.Throttle(function() UI.Refresh() end, 0.2)
-- Suchen aus einem Zeichenlauf sind fertig (Advice.Pass): mit den Ergebnissen neu zeichnen
Advice.whenDone = function() refreshSoon() end

-- ezCombat hat eine andere Rotation gewählt oder ihre Schritte geändert (ezCores Nachricht EZCOMBAT_ROTATION_CHANGED;
-- Folgepunkt von P4-ezCombat-26, 16.12.2026): „Passende Rotationen“ im Seitenteil „Vorlagen“ markieren die in ezCombat
-- gewählte und hängen an ihren Schritten. Neu gezeichnet wird nur das offene Seitenteil „Vorlagen“ (nicht UI.Refresh:
-- das holte auch eine Vormerkung für die andere Talentgruppe nach), gedrosselt und im Kampf einmal danach
-- (Core.AfterCombat mit eigenem Schlüssel).
UI.ROTATION_COMBAT_KEY = "ezTalent.rotations"
function UI.RenderRotations()
    for _, host in pairs(UI.hosts) do
        local panel = host.open == "templates" and host.panels and host.panels.templates
        if panel and panel:IsVisible() then RenderPanel(panel) end
    end
end
UI.RotationsSoon = ns.Throttle(function()
    Core.AfterCombat(function() UI.RenderRotations() end, UI.ROTATION_COMBAT_KEY, ADDON)
end, 0.2)

-- Offenes Seitenteil neu setzen (das Fenster kann seit dem letzten Mal woanders stehen oder anders skaliert sein);
-- passt es nicht mehr, darf ezTalent wieder Platz machen (TL-13).
function UI.PlaceOpen(host)
    local panel = host.open and host.panels[host.open]
    if panel and panel:IsShown() and Read(host.parent, "IsVisible") == true then return UI.Place(host, panel, true) end
end

-- host = { kind, parent (Elternrahmen für Reiter und Seitenteile), anchor (Rand für Reiter und Andocken),
--          source = function → Blizzards Trait-Rahmen (für GetConfigID/GetTalentTreeID),
--          tabStart (y des ersten Reiters, nil = ezCores Standard), gap (Abstand des Seitenteils), inset,
--          mover (function → Blizzards Fenster, das für das Seitenteil weichen darf, TL-13), moved (gemerkter Ausgang) }
-- opts (freiwillig): { tabStart, gap, inset, mover = function → Rahmen }
function UI.Attach(kind, parent, anchor, source, opts)
    if UI.hosts[kind] or type(parent) ~= "table" then return UI.hosts[kind] end
    opts = opts or {}
    local host = { kind = kind, parent = parent, anchor = anchor or parent, source = source, tabs = {}, panels = {},
        tabStart = opts.tabStart, gap = opts.gap or UI.DockGap(), inset = opts.inset or UI.INSET, mover = opts.mover }
    UI.hosts[kind] = host
    host.panels.templates = BuildTemplatesPanel(host)
    host.panels.effects = BuildEffectsPanel(host)
    host.tabs.templates = BuildTab(host, "templates", 10, L.TEMPLATES_TITLE,
        kind == "class" and L.TAB_TEMPLATES_TIP or L.TAB_LEGACY_TIP)
    host.tabs.effects = BuildTab(host, "effects", 20, L.EFFECTS_TITLE, L.TAB_EFFECTS_TIP)
    if kind == "class" then   -- Empfehlung nur am Talentfenster (Spieltest 20.11.2026), Reiter-Zahl 15: nach Vorlagen
        host.panels.advice = BuildAdvicePanel(host)
        host.tabs.advice = BuildTab(host, "advice", 15, L.ADVICE_TITLE, L.TAB_ADVICE_TIP)
    end
    if kind == "class" then   -- Twinks nur am Talentfenster (TL-12), Reiter-Zahl 30
        host.panels.roster = BuildRosterPanel(host)
        host.tabs.roster = BuildTab(host, "roster", 30, L.ROSTER_PANEL_TITLE, L.TAB_ROSTER_TIP)
        host.treeLabel = BuildTreeLabel(host)   -- gewählte Vorlage oben im Talentfenster (21.11.2026)
    end
    local frame = source()
    if type(frame) == "table" and type(frame.SetTalentTreeID) == "function" then
        hooksecurefunc(frame, "SetTalentTreeID", function() refreshSoon() end)
    end
    -- Blizzards Bestätigung beginnt bzw. endet (TalentFrameBaseMixin:SetCommitStarted): Knöpfe neu sperren bzw.
    -- freigeben, eine wartende Vormerkung danach setzen (T7-NT1). Nur zugehört.
    if type(frame) == "table" and type(frame.SetCommitStarted) == "function" then
        hooksecurefunc(frame, "SetCommitStarted", function() refreshSoon() end)
    end
    -- Wechsel ins Betrachten bzw. zurück (ClassTalentsFrameMixin:UpdateInspecting): die Zeile oben und die Vorschau
    -- passen sich an (Review 21.11.2026). Nur zugehört.
    if type(frame) == "table" and type(frame.UpdateInspecting) == "function" then
        hooksecurefunc(frame, "UpdateInspecting", function() refreshSoon() end)
    end
    -- Blizzards Fensterverwaltung setzt Lage und Skala erst nach dem Zeigen – darum einen Takt später. Danach neu
    -- zeichnen: solange das Fenster zu war, hat UI.Refresh das offene Seitenteil übersprungen.
    local function Shown()
        C_Timer.After(0, function()
            ns.Try("UI", UI.PlaceOpen, host)
            ns.Try("UI", UI.ShowPendingBuild, host)      -- vor dem Merken: klappt „Vorlagen“ selbst auf
            ns.Try("UI", UI.RestoreOpen, host)
            UI.Refresh()
            TourSoon(host)
        end)
    end
    parent:HookScript("OnShow", Shown)
    -- Fenster zu: Planen aus – beim nächsten Öffnen gehen Klicks wieder an Blizzards Talente. Und die Erklärblase
    -- weg: sie kommt beim nächsten Öffnen nur wieder, wenn sie dann stehen darf (nicht im Kampf, nicht über dem Baum
    -- eines betrachteten Spielers).
    parent:HookScript("OnHide", function()
        host.queueAsked, host.queueYes, host.queueDeclined = nil, nil, nil   -- beim nächsten Öffnen wieder fragen (T7-NT2)
        UI.StopEditing(host)
        UI.GiveRoom(host)       -- Fenster zu: Blizzards Lage und Größe zurück (TL-13)
        TourSoon(host)
    end)
    UI.ApplySettings()
    -- Blizzard_PlayerSpells lädt erst beim ersten Öffnen: dann ist das Fenster schon offen, bevor ezTalent sich
    -- anhängt, und OnShow kommt nicht mehr – deshalb gleich nachholen.
    if Read(parent, "IsVisible") == true then Shown() end
    return host
end

local function AttachClass()
    local spells = rawget(_G, "PlayerSpellsFrame")
    local talents = spells and spells.TalentsFrame
    if not talents then return end
    -- Platz machen (TL-13) darf nur Blizzards äußeres Fenster (PlayerSpellsFrame), nie das Talentfenster darin
    UI.Attach("class", talents, talents, function() return talents end, {
        mover = function() return rawget(_G, "PlayerSpellsFrame") end })
end

local function AttachLegacy()
    local legacy = rawget(_G, "LegacySystemFrame")
    local page = legacy and legacy.TreePage
    if not page then return end
    -- Blizzards drei Reiter (Belohnungen, Herausforderungen, Vermächtnis) freihalten: eigener Stapel darunter,
    -- Seitenteil hinter dem breitesten Reiter.
    local start, width = UI.TabsBelow(UI.BlizzardTabs(legacy))
    UI.Attach("legacy", page, legacy, function() return page.LegacyTreeTraitPanel end,
        { tabStart = start, gap = UI.DockGap(width) })
end

ns.OnReady(function()
    ns.WhenAddOnLoaded("Blizzard_PlayerSpells", AttachClass)
    ns.WhenAddOnLoaded("Blizzard_LegacySystem", AttachLegacy)
    -- ACTIVE_TALENT_GROUP_CHANGED (15.12.2026): nach dem Wechsel der Talentgruppe deren gemerkte Vorschau zeigen
    for _, event in ipairs({ "TRAIT_CONFIG_UPDATED", "TRAIT_NODE_CHANGED", "TRAIT_TREE_CURRENCY_INFO_UPDATED",
        "TRAIT_TREE_CHANGED", "ACTIVE_COMBAT_CONFIG_CHANGED", "PLAYER_TALENT_UPDATE", "ACTIVE_TALENT_GROUP_CHANGED" }) do
        ns.On(event, function() refreshSoon() end)
    end
    ns.Listen("TEMPLATES_CHANGED", function() refreshSoon() end)
    -- „Werte laut Talenttext“ zählt Teile für eine Gestalt oder Waffenart, solange ihre Bedingung gilt (30.11.2026):
    -- offenes Seitenteil „Auswirkungen“ neu zeichnen, wenn sich Hände oder Gestalt ändern (Review)
    local effectsSoon = ns.Throttle(function()
        for _, host in pairs(UI.hosts) do
            local panel = host.open == "effects" and host.panels.effects
            if panel and panel:IsVisible() then RenderPanel(panel) end
        end
    end, 0.2)
    ns.On("PLAYER_EQUIPMENT_CHANGED", function(_, slot)
        if Core.IsSecret(slot) or slot == nil or slot == 16 or slot == 17 or slot == 18 then effectsSoon() end
    end)
    ns.On("UPDATE_SHAPESHIFT_FORM", function() effectsSoon() end)
    -- ezCore hat den Stand der Talente neu gelesen (auch nachträglich): „Passende Rotationen“ hängen daran
    Core.Listen("TALENTS_CHANGED", function() refreshSoon() end, ADDON)
    -- ezCombat: andere Rotation gewählt oder Schritte geändert – „Passende Rotationen“ neu (UI.RenderRotations oben)
    Core.Listen("EZCOMBAT_ROTATION_CHANGED", function() UI.RotationsSoon() end, ADDON)
    -- Blizzard (oder ezCores „Blizzard-Fenster verschieben“) hat Fenster neu gesetzt: offenes Seitenteil neu prüfen –
    -- ein gerücktes Fenster kann wieder an Blizzards Platz stehen (TL-13)
    Core.Listen("FRAME_MOVED", function()
        for _, host in pairs(UI.hosts) do
            if host.open then C_Timer.After(0, function() ns.Try("UI", UI.PlaceOpen, host) end) end
        end
    end, ADDON)
    ns.OnSettingChanged(function()
        UI.ApplySettings()
        UI.Refresh()
    end)
    -- Blizzard baut die Talentknöpfe neu auf (anderer Baum, andere Spezialisierung, Zurücksetzen): die Zahlen der
    -- Vorschau gehören dann an andere Knöpfe (Blizzard_SharedTalentFrame.lua meldet „TalentFrameBase.ButtonsUpdated“)
    local registry = rawget(_G, "EventRegistry")
    if type(registry) == "table" and type(registry.RegisterCallback) == "function" then
        Core.Call(registry.RegisterCallback, registry, "TalentFrameBase.ButtonsUpdated", function() refreshSoon() end, UI)
    end
end)
