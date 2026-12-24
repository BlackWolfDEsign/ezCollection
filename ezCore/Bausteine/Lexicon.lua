local _, ns = ...
local Core = ezCore

--[[
    Lexikon: ein Rahmen, mehrere Kategorien (22.12.2026; Plan in docs/roadmap/lexikon.md). Wunsch des Nutzers, wörtlich:
    „ggf. können wir das lexikon dann um weitere dinge ergänzen“ und „ja aber gerne durchschaltbar, plane die anderen
    kategorien/umsetzungen gerne vollständig mit ein“ (ROADMAP-Index). Gebaut aus ezMerchants Lexikon der zähmbaren
    Tiere (#1096): was für jede Kategorie gleich ist, steht hier einmal (Leitlinie 2).

    Ein Seitenteil rechts am Zauberbuch (Kind von PlayerSpellsFrame über Core.NewSidePanel, ohne Pfeil – Leitlinie 1),
    geöffnet über einen Seitenreiter im Stapel rechts am Zauberbuch (Core.CreateSideTab; Spieltest vom 22.12.2026:
    „statt dem pfeil sollten wir einen button verwenden wie die anderen“). Oben die Kategorie (Auswahlfeld mit Pfeilen
    davor und dahinter: durchschaltbar) und die Suche, darunter bis zu drei Filter der Kategorie, links die Liste
    (Mausrad, Blättern), rechts Modell, Infos und die Knöpfe „Merken“ und „Auf Karte“. Infos kurz wie der Tooltip nach
    #1094; mit Umschalt bzw. „Tooltip immer ausführlich“ (Core.Tooltip.Detail) die Einzelheiten.

      Core.Lexicon.Add(key, spec) → true   eine Kategorie; spec:
        owner, order (Reihenfolge in der Auswahl), title, icon
        allowed()          → true, wenn die Kategorie zu sehen ist (der Seitenreiter erscheint, sobald eine es ist)
        onRender()         → (freiwillig) bei jedem Zeichnen der Kategorie, nur bei offenem Lexikon
        entries()          → { e … } mit e.id (Schlüssel), e.name, e.icon, freiwillig e.search (weiterer Suchtext)
        filters            { { key, all = Text „alle“, values(entries) → { { wert, text } … }, match(e, wert), scroll,
                           main, valueOf(e) → wert (freiwillig: zählt je Eintrag einmal statt match je Wert – für
                           Filter mit vielen Werten, etwa Gebiete; 23.12.2026) } … } – Filter mit main = true (sonst die ersten Lex.MAIN) stehen als Auswahlfeld oben,
                           alle übrigen samt den Optionen im Knopf „Filter (n aktiv)“ daneben, dazu „Zurücksetzen“
                           (Spieltest vom 22.12.2026: „vllt noch etwas besser und dau-freundlicher anordnen?“)
        sorts              { { key, text, less(a, b) } … } – Auswahlfeld „Sortieren“ (die erste ist ab Werk gewählt)
        options            { { key, text, tip, default } … } – Haken im Auswahlfeld „Optionen“; keep(e, opts) → false
                           blendet einen Eintrag aus (opts[key] = an/aus)
        row(e)             → Text der Zeile (Standard e.name), marks(e) → Zeichen rechts (Stern „gemerkt“ setzt der Rahmen)
        detail(e, voll)    → { { text, rolle } … }, mehr (true: es gibt Einzelheiten, Hinweis „Umschalt: Einzelheiten“)
        paint(text, rolle) Farbe einer Zeile (Standard: Core.Style.ColorText, „hint“ grau)
        model(e)           → { creature = npcID } | { display = creatureDisplayInfoID } | { item = itemID } (an dir über
                           Blizzards DressUpModel:TryOn, sonst Model:SetItem; seit 23.12.2026 für Transmog) | { icon = Bild } | nil
        model(e, true)     → dasselbe nur zum Nachsehen (Core.Lexicon.NoModel): dabei nichts beim Server fragen
        always(e)          → true: trotz fehlendem Modell immer in der Liste (selbst Gesehenes, Leitlinie 11); Besessenes ohnehin
        loading()          → true: die Liste entsteht noch (Seltene Gegner laut Questie); der Prüfschritt wartet darauf
        modelRule          false: keine Regel und kein Haken „ohne Modell“ für diese Kategorie (Transmog)
        filters[n].default fn() → Wert, mit dem der Filter beginnt und auf den „Zurücksetzen“ ihn stellt (23.12.2026,
                           Transmog: ab Werk die eigene Klasse) – sonst „alle“
        items(e)           → { Gegenstand … } des Eintrags: der Rahmen zeigt nur, was der Server liefert (Core.ServerItems;
                           24.12.2026, eine Regel für alle Kategorien) – abgelehnte und interne der Entwickler sind ab
                           Werk ausgeblendet, EIN Haken „Auch nicht Vorhandenes zeigen“ blendet beide ein, unter der Liste
                           steht, wie viele es sind. Was du besitzt, steht immer da.
        confirmed(e)       → false: der Server liefert es nicht – für Einträge ohne Gegenstand (Kreaturen)
        unanswered(e)      → true: der Server hat nicht geantwortet – der Eintrag bleibt stehen, mit Hinweis in den Infos
                           (für Gegenstände weiß es Core.ServerItems selbst)
        internal(e)        → true: interner Eintrag der Entwickler (für Einträge ohne Gegenstand)
        strict             true: ohne Haken, Ausgeblendetes nie zeigen (Tiere; Nutzer am 23.12.2026: „Entfernen (Empfohlen)“)
        noModel(e)         → Text statt „Kein Modell vom Server“ (etwa „noch nicht abgeglichen“) | nil; auch, wenn
                           model(e) nur ein Symbol nennt (der Grund steht darunter)
        place(e)           → { name, map, x, y } | nil („Auf Karte“: Weltkarte mit Wegpunkt, Core.Where.Show)
        tip(e, tooltip)    Tooltip einer Zeile;  status() → Text unter der Liste;  select(e) beim Wählen
        soon               Text (oder fn → Text) statt Einträgen (Kategorie folgt)
      Core.Lexicon.ReloadModel(key, id)  Modell des gewählten Eintrags neu laden, wenn es fehlt (Antwort des Servers kam später)
      Core.Lexicon.RefreshStatus()  nur die Zeile unter der Liste neu (für einen Takt, ohne die Liste neu aufzubauen)
    Aufeinander aufbauende Filter (22.12.2026; Nutzer: „die filter so nutzen und anwenden das sie teilweise aufeinander
    aufbauen?“): jede Auswahl nennt bei jedem Wert, wie viele Einträge mit den übrigen gesetzten Filtern bleiben
    („Wolf (12)“); Werte ohne Treffer stehen grau am Ende und bleiben wählbar. Ist eine gesetzte Auswahl durch die übrigen
    leer geworden, sagt das Feld „Wolf (0)“ und die leere Liste, woran es liegt. Gezählt wird einmal je Änderung von
    Suche, Filtern, Optionen oder Einträgen (Lex.Facets, Zwischenspeicher), wenn ein Menü aufgebaut wird oder die Liste
    leer ist – Blizzards Menü baut sich beim Auffrischen eines Felds mit auf, darum frischt der Rahmen die Felder nur auf,
    wenn sich ihr Text ändert.
      Core.Lexicon.Facets(key) → { [Filter] = { [Wert] = Zahl }, all = { [Filter] = Zahl } }
      Core.Lexicon.ForgetFacets(key)   neu zählen (etwa wenn sich ein Wert ändert, nach dem ein Filter fragt)
      Core.Lexicon.Changed(key)   Einträge neu holen (beim nächsten Zeigen bzw. sofort, wenn offen)
      Core.Lexicon.Refresh()      neu zeichnen (gedrosselt)
      Core.Lexicon.Open(key)      öffnet das passende Blizzard-Fenster (Core.OpenPanel, nicht im Kampf) und darin das
                                  Lexikon auf der Kategorie → true | false; ohne key die zuletzt gewählte
    Gastfenster (22.12.2026, Andocken; Nutzer: „Geteilt (Empfohlen)“): spec.host = "book" (Standard: Seitenteil und
    Seitenreiter rechts am Zauberbuch) oder "collections" (dasselbe an Blizzards Sammlungsfenster, CollectionsJournal).
    Je Gastfenster ein Seitenteil mit eigenem Reiter; der Inhalt (Liste, Modell, Infos) ist einer und wandert in das
    Seitenteil, das gerade aufgeht (Lex.HOSTS, Mount). Die Auswahl der Kategorie zeigt nur die des Gastfensters.
      Core.Lexicon.Entries(key), Filtered(key), State(key), IsFavorite(key, id), ToggleFavorite(key, id), Categories()
    Gespeichert (ezCoreDB.lexicon): offen und gewählte Kategorie je Gastfenster (open/cat, openColl/catColl), Merker je
    Kategorie.
]]

local Lex = {}
Core.Lexicon = Lex
Lex.WIDTH, Lex.ROWS, Lex.ROW_H, Lex.LIST_W, Lex.MODEL_H = 470, 12, 20, 210, 200
Lex.ROWS_MAX = 14       -- Zeilen der Liste höchstens (weniger Reihen über der Liste: mehr Zeilen)
Lex.FILTERS = 2         -- Auswahlfelder oben (die Hauptfilter); alle übrigen im Knopf „Filter“
Lex.MAIN = 2            -- so viele Hauptfilter, wenn keiner main = true trägt
Lex.CREATURE_TRIES = 8  -- bei Kreaturen länger: der Client muss sie erst beim Server erfragen (Spieltest 24.12.2026)
Lex.REASON_W = 220
Lex.MODEL_LOG = 60      -- so viele gezeigte Modelle merkt sich die Sitzung (Prüfschritt „lexmodell“)
Lex.MODEL_TRIES = 3     -- Versuche (je 1 s), bis „Kein Modell“ gilt
Lex.COMPARE_MAX = 3     -- Einträge im Vergleich (dazu eine Spalte für das, womit verglichen wird)
Lex.TAB_ORDER = 17      -- Seitenreiter am Zauberbuch: nach „Was kommt wann“ (10) und „Wo kommt was“ (15), vor ezMacro (20)
Lex.ICON = "Interface\\Icons\\INV_Misc_Book_09"
-- Gastfenster: Blizzard-Fenster, Addon, Name des Seitenteils, Felder in ezCoreDB.lexicon, Fenster für Core.OpenPanel, Reiter
Lex.HOSTS = {
    book = { frame = "PlayerSpellsFrame", addon = "Blizzard_PlayerSpells", name = "ezCoreLexicon", open = "open", cat = "cat",
        panel = "spellbook", page = "SpellBookFrame", tab = "ezCore.lexicon" },
    collections = { frame = "CollectionsJournal", addon = "Blizzard_Collections", name = "ezCoreLexiconCollections",
        open = "openColl", cat = "catColl", panel = "collections", tab = "ezCore.lexicon.collections",
        blizzTabs = { container = "TabContainer", layout = "CollectionsJournal_CheckAndDisplayTabs" } },
}
Lex.BLIZZ_TAB_GAP = 2       -- Abstand wie zwischen Blizzards Seitenreitern (CollectionsJournal_CheckAndDisplayTabs)
Lex.BLIZZ_TAB_TOP = -60     -- erster Reiter ohne sichtbare Blizzard-Reiter: wo Blizzards erster stünde

-- Abstand des Seitenteils zum Fenster: Platz für die Seitenreiter – an Blizzards Reiter-Stapel dessen Breite (Forever:
-- TabContainer 55 breit, Camelot/Blizzard_CollectionsTabs.xml; Review: mit 36 lag das Seitenteil über Blizzards Reitern)
Lex.BLIZZ_TABS_W = 55
function Lex.HostGap(h, frame)
    local own = Core.SIDETAB_SIZE + 4
    if not (h and h.blizzTabs) then return own end
    local box = type(frame) == "table" and Core.Peek(frame, h.blizzTabs.container) or nil
    local w = type(box) == "table" and box.GetWidth and Core.Num(box:GetWidth()) or nil
    if not w or w <= 0 then w = Lex.BLIZZ_TABS_W end
    return math.max(own, math.floor(w + 4))
end

-- Blizzards letzter sichtbarer Reiter im Stapel des Fensters (frame[container].Tabs) → Reiter | nil
function Lex.LastBlizzTab(frame, spec)
    local box = type(frame) == "table" and spec and Core.Peek(frame, spec.container) or nil
    local tabs = type(box) == "table" and Core.Peek(box, "Tabs") or nil
    local last
    for _, t in ipairs(type(tabs) == "table" and tabs or {}) do
        if type(t) == "table" and t.IsShown and t:IsShown() then last = t end
    end
    return last
end

-- eigenen Reiter unter Blizzards Stapel setzen, neu nach jedem Aufbau von Blizzards Reitern (hooksecurefunc) und beim
-- Zeigen des Fensters; nur der eigene Reiter wird verankert (Leitlinie 5)
function Lex.PlaceAfterBlizzTabs(tab, frame, spec)
    local function Place()
        if not tab then return end
        local last = Lex.LastBlizzTab(frame, spec)
        tab:ClearAllPoints()
        if last then tab:SetPoint("TOPLEFT", last, "BOTTOMLEFT", 0, -Lex.BLIZZ_TAB_GAP)
        else tab:SetPoint("TOPLEFT", frame, "TOPRIGHT", 0, Lex.BLIZZ_TAB_TOP) end
    end
    Place()
    if spec.layout and type(rawget(_G, spec.layout)) == "function" and hooksecurefunc then
        hooksecurefunc(spec.layout, function() Core.Try(Core.name, "Lexicon", Place) end)
    end
    if frame.HookScript then frame:HookScript("OnShow", function() Core.Try(Core.name, "Lexicon", Place) end) end
    return Place
end
Lex.HOST_ORDER = { "book", "collections" }
local function HostOf(spec) return type(spec) == "table" and Lex.HOSTS[spec.host] and spec.host or "book" end
Lex.HostOf = function(key) return HostOf(key and Lex.Spec and Lex.Spec(key)) end

local L = Core.NewLocale({
    LEXICON_TITLE = "Lexikon",
    LEXICON_TIP = "Nachschlagewerk rechts am Zauberbuch: zähmbare Tiere – mit Suche, Filtern, Modell, Herkunft und Fundort. Reittiere, Spielzeuge, Haustiere, seltene Gegner und Gegenstände stehen am Sammlungsfenster (Reiter mit dem Buch unter Blizzards Reitern).",
    LEXICON_TIP_COLL = "Nachschlagewerk rechts an den Sammlungen: Reittiere, Spielzeuge, Haustiere, seltene Gegner und Gegenstände – mit Suche, Filtern und Modell.",
    LEXICON_CAT_PREV = "Vorige Kategorie", LEXICON_CAT_NEXT = "Nächste Kategorie",
    LEXICON_PAGE = "%d–%d von %d",
    LEXICON_EMPTY = "Keine Einträge zu diesen Filtern",
    LEXICON_FACET = "%s (%d)",
    LEXICON_EMPTY_WHY = "„%s“ (0) passt nicht zu %s – „%s“ hebt das auf",
    LEXICON_EMPTY_OTHERS = "den übrigen Filtern", LEXICON_EMPTY_OPTIONS = "den Filtern im Knopf „%s“", LEXICON_QUOTE = "„%s“",
    LEXICON_PREV = "Vorige Seite", LEXICON_NEXT = "Nächste Seite",
    LEXICON_MODEL = "3D-Modell", LEXICON_MODEL_TIP = "Mit gedrückter Maustaste ziehen, um das Modell zu drehen.",
    LEXICON_NO_MODEL = "Kein Modell vom Server",
    LEXICON_NO_MODEL_SILENT = "Kein Modell: Der Server antwortet zu dieser Kreatur nicht",
    LEXICON_NO_MODEL_DISPLAY = "Kein Modell: Der Server kennt die Kreatur, der Client bekommt aber keine Anzeige-Nummer",
    LEXICON_NO_MODEL_LOAD = "Kein Modell: Der Client lädt es nicht (Anzeige %s), vielleicht fehlt die Datei in diesem Build",
    LEXICON_NO_MODEL_NONE = "Kein 3D-Modell bekannt",
    LEXICON_NO_MODEL_UNKNOWN = "Kein Modell: Der Grund lässt sich nicht ermitteln",
    LEXICON_SHORT_SILENT = "Server antwortet nicht", LEXICON_SHORT_DISPLAY = "Keine Anzeige-Nummer",
    LEXICON_SHORT_LOAD = "Modell lädt nicht", LEXICON_SHORT_NONE = "Kein Modell",
    LEXICON_MARK = "Auf Karte", LEXICON_MARK_TIP = "Öffnet die Weltkarte am Fundort und setzt Blizzards Wegpunkt.",
    LEXICON_NOPLACE = "Für diesen Eintrag ist kein Fundort bekannt.",
    LEXICON_FAV = "Merken", LEXICON_UNFAV = "Vergessen",
    LEXICON_FAV_TIP = "Merkt den Eintrag (Stern in der Liste) bzw. nimmt die Merkung weg.",
    LEXICON_SORT = "Sortieren: %s", LEXICON_MORE = "Filter", LEXICON_MORE_N = "Filter (%d aktiv)",
    LEXICON_RESET = "Filter zurücksetzen", LEXICON_RESET_TIP = "Suche, alle Filter und Optionen zurück auf den Standard.",
    LEXICON_CMP_ADD = "Vergleichen", LEXICON_CMP_DEL = "Aus Vergleich",
    LEXICON_CMP_ADD_TIP = "Legt den Eintrag in den Vergleich (bis zu drei) bzw. nimmt ihn heraus.",
    LEXICON_CMP_VIEW = "Vergleich (%d)", LEXICON_CMP_VIEW_TIP = "Zeigt die Einträge im Vergleich nebeneinander, mit Modell und Werten.",
    LEXICON_CMP_BACK = "Zurück", LEXICON_CMP_BACK_TIP = "Zurück zur Liste.",
    LEXICON_CMP_REF = "Verglichen mit: %s", LEXICON_CMP_NOREF = "nichts",
    LEXICON_CMP_FULL = "Im Vergleich sind schon %d Einträge – nimm erst einen heraus.",
    LEXICON_CMP_DROP = "Heraus", LEXICON_CMP_DROP_TIP = "Nimmt den Eintrag aus dem Vergleich.",
    LEXICON_CMP_BASIS = "geschätzt (Grundlage der Farben):",
    LEXICON_OPT_HIDDEN = "Auch nicht Vorhandenes zeigen",
    LEXICON_OPT_HIDDEN_TIP = "Zeigt auch, was der Server derzeit nicht liefert (laut Server-Abgleich), und interne Einträge der Entwickler wie „Monster - …“, „Test“ oder „[PH]“. Was du besitzt, steht immer da.",
    LEXICON_HIDDEN_NOTE = "Ausgeblendet: %s", LEXICON_HIDDEN_SHOWN = "Eingeblendet: %s",
    LEXICON_HIDDEN_REFUSED = "%d liefert der Server derzeit nicht", LEXICON_HIDDEN_BUILD = " (Build %s)",
    LEXICON_HIDDEN_INTERNAL = "%d interne der Entwickler", LEXICON_HIDDEN_NOMODEL = "%d ohne Modell",
    LEXICON_OPT_NOMODEL = "Auch Einträge ohne Modell zeigen",
    LEXICON_OPT_NOMODEL_TIP = "Zeigt auch Einträge ohne 3D-Modell: solche, zu denen der Client keines nennt, und solche, bei denen beim Ansehen keines kam (bis /reload, nach zwei Sitzungen bis zum nächsten Build). Was du besitzt oder selbst gesehen hast, steht immer da.",
    LEXICON_LINE_NOMODEL = "Beim Ansehen kam kein 3D-Modell; ohne den Haken „Auch Einträge ohne Modell zeigen“ steht der Eintrag nicht in der Liste.",
    LEXICON_LINE_NOMODEL_HOW = "Ohne den Haken „Auch Einträge ohne Modell zeigen“ steht der Eintrag nicht in der Liste.",
    LEXICON_MODEL_WAIT = "Server wird gefragt …",
    LEXICON_LINE_REFUSED = "Liefert der Server derzeit nicht (laut Server-Abgleich%s).",
    LEXICON_LINE_INTERNAL = "Interner Eintrag der Entwickler, im Spiel nicht zu bekommen.",
    LEXICON_LINE_UNCLEAR = "Vom Server nicht bestätigt: Er hat auf die Nachfrage nicht geantwortet.",
}, {
    LEXICON_TITLE = "Lexicon",
    LEXICON_TIP = "Reference to the right of the spellbook: tameable beasts – with search, filters, model, source and location. Mounts, toys, pets, rare creatures and items are at the collections window (the book tab below Blizzard's tabs).",
    LEXICON_TIP_COLL = "Reference to the right of the collections: mounts, toys, pets, rare creatures and items – with search, filters and model.",
    LEXICON_CAT_PREV = "Previous category", LEXICON_CAT_NEXT = "Next category",
    LEXICON_PAGE = "%d–%d of %d",
    LEXICON_EMPTY = "No entries for these filters",
    LEXICON_FACET = "%s (%d)",
    LEXICON_EMPTY_WHY = "\"%s\" (0) does not fit %s – \"%s\" clears it",
    LEXICON_EMPTY_OTHERS = "the other filters", LEXICON_EMPTY_OPTIONS = "the filters in the \"%s\" button", LEXICON_QUOTE = "\"%s\"",
    LEXICON_PREV = "Previous page", LEXICON_NEXT = "Next page",
    LEXICON_MODEL = "3D model", LEXICON_MODEL_TIP = "Drag with the mouse button held to turn the model.",
    LEXICON_NO_MODEL = "No model from the server",
    LEXICON_NO_MODEL_SILENT = "No model: the server does not answer for this creature",
    LEXICON_NO_MODEL_DISPLAY = "No model: the server knows the creature, but the client gets no display number",
    LEXICON_NO_MODEL_LOAD = "No model: the client does not load it (display %s), the file may be missing from this build",
    LEXICON_NO_MODEL_NONE = "No 3D model known",
    LEXICON_NO_MODEL_UNKNOWN = "No model: the reason cannot be determined",
    LEXICON_SHORT_SILENT = "Server does not answer", LEXICON_SHORT_DISPLAY = "No display number",
    LEXICON_SHORT_LOAD = "Model does not load", LEXICON_SHORT_NONE = "No model",
    LEXICON_MARK = "On map", LEXICON_MARK_TIP = "Opens the world map at the location and sets Blizzard's waypoint.",
    LEXICON_NOPLACE = "No location is known for this entry.",
    LEXICON_FAV = "Remember", LEXICON_UNFAV = "Forget",
    LEXICON_FAV_TIP = "Remembers the entry (star in the list) or removes the mark.",
    LEXICON_SORT = "Sort: %s", LEXICON_MORE = "Filters", LEXICON_MORE_N = "Filters (%d active)",
    LEXICON_RESET = "Reset filters", LEXICON_RESET_TIP = "Search, all filters and options back to their defaults.",
    LEXICON_CMP_ADD = "Compare", LEXICON_CMP_DEL = "Unpin",
    LEXICON_CMP_ADD_TIP = "Adds the entry to the comparison (up to three) or removes it.",
    LEXICON_CMP_VIEW = "Compare (%d)", LEXICON_CMP_VIEW_TIP = "Shows the entries in the comparison side by side, with model and values.",
    LEXICON_CMP_BACK = "Back", LEXICON_CMP_BACK_TIP = "Back to the list.",
    LEXICON_CMP_REF = "Compared with: %s", LEXICON_CMP_NOREF = "nothing",
    LEXICON_CMP_FULL = "The comparison already holds %d entries – remove one first.",
    LEXICON_CMP_DROP = "Remove", LEXICON_CMP_DROP_TIP = "Removes the entry from the comparison.",
    LEXICON_CMP_BASIS = "estimated (basis of the colours):",
    LEXICON_OPT_HIDDEN = "Also show what does not exist",
    LEXICON_OPT_HIDDEN_TIP = "Also shows what the server does not deliver at present (from the server check) and internal developer entries such as \"Monster - …\", \"Test\" or \"[PH]\". What you own is always listed.",
    LEXICON_HIDDEN_NOTE = "Hidden: %s", LEXICON_HIDDEN_SHOWN = "Shown: %s",
    LEXICON_HIDDEN_REFUSED = "%d not delivered by the server at present", LEXICON_HIDDEN_BUILD = " (build %s)",
    LEXICON_HIDDEN_INTERNAL = "%d internal developer entries", LEXICON_HIDDEN_NOMODEL = "%d without a model",
    LEXICON_OPT_NOMODEL = "Also show entries without a model",
    LEXICON_OPT_NOMODEL_TIP = "Also shows entries without a 3D model: those the client names none for, and those where none appeared when you looked at them (until /reload, after two sessions until the next build). What you own or have seen yourself is always listed.",
    LEXICON_LINE_NOMODEL = "No 3D model appeared when you looked at it; without \"Also show entries without a model\" the entry is not listed.",
    LEXICON_LINE_NOMODEL_HOW = "Without \"Also show entries without a model\" the entry is not listed.",
    LEXICON_MODEL_WAIT = "Asking the server …",
    LEXICON_LINE_REFUSED = "Not delivered by the server at present (from the server check%s).",
    LEXICON_LINE_INTERNAL = "Internal developer entry, not obtainable in the game.",
    LEXICON_LINE_UNCLEAR = "Not confirmed by the server: it did not answer the query.",
})
Lex.L = L


local function Store()
    local st = Core.OwnSettings("lexicon")
    if st and type(st.fav) ~= "table" then st.fav = {} end
    return st
end

local cats, order = {}, {}
local cache = {}                      -- [key] = Liste der Einträge (bis Changed)
local states = {}                     -- [key] = { search, filter = { [fkey] = wert }, offset, selected }
local ui = { shells = {}, tabs = {} }    -- ui.host: Gastfenster, in dem der Inhalt gerade hängt; ui.panel sein Seitenteil
Lex.ui = ui

local function Sorted()
    table.sort(order, function(a, b)
        local ca, cb = cats[a], cats[b]
        if (ca.order or 100) ~= (cb.order or 100) then return (ca.order or 100) < (cb.order or 100) end
        return a < b
    end)
end

local function Soon(c)
    if type(c.soon) == "function" then local ok, t = pcall(c.soon) return ok and t or nil end
    return c.soon
end

local function Allowed(key)
    local c = cats[key]
    if not c then return false end
    if type(c.allowed) ~= "function" then return true end
    local ok, yes = pcall(c.allowed)
    return ok and yes == true
end

-- Kategorien eines Gastfensters (Standard: das gerade gezeigte), "all": alle
function Lex.Categories(host)
    host = host or ui.host or "book"
    local out = {}
    for _, key in ipairs(order) do
        if Allowed(key) and (host == "all" or HostOf(cats[key]) == host) then out[#out + 1] = key end
    end
    return out
end
function Lex.Spec(key) return cats[key] end

-- Zustand je Kategorie: Suche, Filter, Seite nur für die Sitzung; Optionen (Haken) und Sortierung bleiben gespeichert
-- (ezCoreDB.lexicon.opt/sort; Review vom 22.12.2026: ein ausgeschalteter Wunsch-Schalter muss aus bleiben). Fehlende
-- Haken bekommen bei jedem Zugriff ihre Vorgabe (auch für später angemeldete Kategorien).
local function FilterDefaults(c, filter)
    for _, f in ipairs(c and c.filters or {}) do
        if type(f.default) == "function" then
            local ok, v = pcall(f.default)
            if ok then filter[f.key] = v end
        end
    end
end

function Lex.State(key)
    local c = cats[key]
    if not states[key] then
        states[key] = { search = "", filter = {}, offset = 0 }
        FilterDefaults(c, states[key].filter)
    end
    local s, st = states[key], Store()
    if st then
        if type(st.opt) ~= "table" then st.opt = {} end
        if type(st.sort) ~= "table" then st.sort = {} end
        if type(st.opt[key]) ~= "table" then st.opt[key] = {} end
        s.opt = st.opt[key]
    elseif type(s.opt) ~= "table" then
        s.opt = {}
    end
    for _, o in ipairs(c and c.options or {}) do
        if s.opt[o.key] == nil then s.opt[o.key] = o.default == true end
    end
    local want, valid = s.sort or (st and st.sort[key]), nil
    for _, so in ipairs(c and c.sorts or {}) do if so.key == want then valid = want end end
    s.sort = valid or (c and c.sorts and c.sorts[1] and c.sorts[1].key) or nil
    return s
end

function Lex.SetSort(key, sort)
    local s, st = Lex.State(key), Store()
    s.sort, s.offset = sort, 0
    if st and type(st.sort) == "table" then st.sort[key] = sort end
end

function Lex.IsFavorite(key, id)
    local st = Store()
    local set = st and st.fav[key]
    return type(set) == "table" and set[id] == true or false
end

function Lex.ToggleFavorite(key, id)
    local st = Store()
    if not (st and key and id ~= nil) then return false end
    if type(st.fav[key]) ~= "table" then st.fav[key] = {} end
    st.fav[key][id] = not st.fav[key][id] or nil
    return st.fav[key][id] == true
end

-- gemerkt unter einer anderen Nummer desselben Eintrags (Transmog: der gezeigte Gegenstand eines Aussehens kann sich mit
-- der Kopie des Servers ändern) → Stern auf id umziehen; true, wenn etwas umzog
function Lex.MoveFavorite(key, ids, id)
    local st = Store()
    local set = st and st.fav[key]
    if type(set) ~= "table" or next(set) == nil then return false end
    local moved = false
    for _, old in ipairs(ids or {}) do
        if old ~= id and set[old] then set[old] = nil moved = true end
    end
    if moved then set[id] = true end
    return moved
end

function Lex.Entries(key)
    local c = cats[key]
    if not c or Soon(c) or type(c.entries) ~= "function" then return {} end
    if cache[key] then return cache[key] end
    local ok, list = pcall(c.entries)
    if not ok then
        Core.Error(c.owner or Core.name, list, "Lexicon " .. key)
        list = {}
    end
    cache[key] = type(list) == "table" and list or {}
    return cache[key]
end

-- Kleinschreibung auch für Umlaute (Questies Fold, sonst nur ASCII): „ödland“ findet „Ödland“
local function Lower(s)
    if type(s) ~= "string" then return "" end
    local Q = Core.Sources and Core.Sources.Questie
    if Q and Q.Fold then return Q.Fold(s) end
    return s:lower()
end

---------------------------------------------------------------------------
-- Nur was der Server liefert (24.12.2026; eine Regel für alle Kategorien, spec.items/confirmed/internal)
---------------------------------------------------------------------------
Lex.HIDDEN = "hidden"                -- Schlüssel des Hakens in den Optionen
local hiddenMemo = {}

-- warum ein Eintrag ab Werk nicht dasteht → "refused" | "internal" | nil
function Lex.Hidden(key, e)
    local c = cats[key]
    if not (c and e) or e.owned == true then return nil end
    if c.confirmed and c.confirmed(e) == false then return "refused" end
    if c.internal and c.internal(e) == true then return "internal" end
    local SI = c.items and Core.ServerItems
    if not SI then return nil end
    -- je Stand der Kopie einmal je Eintrag (Transmog: 8 611 Einträge, je Zählung und Zeichnen gefragt)
    if e.hidGen ~= SI.gen then e.hidGen, e.hidWhy = SI.gen, SI.StateOf(c.items(e)) end
    return e.hidWhy
end

-- Einträge ohne anzeigbares Modell (Nutzer am 24.12.2026: „grundsätzlich sollte diesen nur via filter anschaltbar sein, weil
-- die meisten es visuell sehen wollen“): ab Werk aus, eigener Haken je Kategorie mit Modell (auch bei strict; nicht mit
-- spec.modelRule = false). Besessenes steht immer da.
Lex.NOMODEL = "nomodel"              -- Schlüssel des Hakens in den Optionen
-- [Schlüssel des Modells] = "silent" (keine Antwort) | "failed"; gilt bis /reload
local sessionFail = {}
local sessionCount = {}              -- [Schlüssel] = true: in dieser Sitzung schon gezählt
local sessionWhy = {}                -- [Schlüssel] = Grund als Text
Lex.FAILS = 2                        -- in so vielen Sitzungen kein Modell: ausgeblendet bis zum nächsten Build
local bareMemo = {}

function Lex.ModelKey(want)
    if not want or want.unit then return nil end
    return want.creature and ("c" .. want.creature) or want.display and ("d" .. want.display) or nil
end
local clientBuild
local function ClientBuild()
    if clientBuild then return clientBuild end
    local info = rawget(_G, "GetBuildInfo")
    if type(info) ~= "function" then return nil end
    local ok, _, build = pcall(info)
    clientBuild = ok and not Core.IsSecret(build) and build ~= nil and tostring(build) or nil
    return clientBuild
end
-- im Lexikon angesehen und kein Modell gekommen: ezCoreDB.lexicon.noModel = { build, ids = { [Schlüssel] = Sitzungen } }
local function Fails()
    local db = rawget(_G, "ezCoreDB")              -- ohne Store(): je Eintrag und Zeichnen gefragt
    local st = type(db) == "table" and type(db.lexicon) == "table" and db.lexicon.noModel or nil
    return type(st) == "table" and st.build == ClientBuild() and type(st.ids) == "table" and st.ids or nil
end
-- how: "failed" (Server kennt die Kreatur, kein Modell; zählt je Sitzung einmal) | "silent" (keine Antwort bzw. nicht
-- sicher; nur diese Sitzung) | nil (Modell ist da: Merkung weg)
function Lex.MarkModel(key, how, why)
    if not key then return end
    local ids = Fails()
    local was = sessionFail[key]
    if was == "failed" and how == "silent" then return end       -- das Sichere bleibt
    sessionWhy[key] = how and why or nil
    if how == was and (how ~= nil or not (ids and ids[key])) then return end
    if how == "failed" and not sessionCount[key] then
        sessionCount[key] = true
        local st = Store()
        if st and not ids then ids = {} st.noModel = { build = ClientBuild(), ids = ids } end
        if ids then ids[key] = (Core.Num(ids[key]) or 0) + 1 end
    elseif how == nil then
        sessionCount[key] = nil
        if ids then ids[key] = nil end
    end
    sessionFail[key] = how
    Lex.ForgetFacets()
    Lex.Refresh()
end
-- für die Prüfungen: neue Sitzung
function Lex.ForgetSessionModels() sessionFail, sessionWhy, sessionCount, clientBuild = {}, {}, {}, nil end
-- → "none" (die Kategorie nennt keines) | "failed" (angesehen, keines gekommen) | nil
function Lex.NoModel(key, e)
    local c = cats[key]
    if not (c and c.model and e) or c.modelRule == false or e.owned == true or c.always and c.always(e) == true then return nil end
    local id = e.mdlKey
    if not id then
        local want = c.model(e, true)
        if not want or want.icon then return "none" end
        id = Lex.ModelKey(want)
        e.mdlKey = id
        if not id then return nil end
    end
    if sessionFail[id] then return "failed" end
    local ids = Fails()
    return ids and (Core.Num(ids[id]) or 0) >= Lex.FAILS and "failed" or nil
end
-- ohne Modell und Haken aus? Der gerade gewählte Eintrag bleibt stehen, bis du einen anderen wählst (der Grund steht dort)
local function NoModelOut(key, e, opt)
    if opt[Lex.NOMODEL] then return false end
    local why = Lex.NoModel(key, e)
    return why == "none" or why == "failed" and not (states[key] and states[key].selected == e.id)
end

-- gerade ausgeblendet (Haken aus)? – auch für die Werte der Filter (Core.Lexicon.Zones: sonst stünden sie als „noch offen“)
function Lex.Skipped(key, e)
    local c = cats[key]
    if not c then return false end
    -- erst das Gemerkte am Eintrag, dann der Zustand (8 611 Einträge je Aufbau der Filterwerte)
    if Lex.Hidden(key, e) ~= nil and (c.strict or not Lex.State(key).opt[Lex.HIDDEN]) then return true end
    return Lex.NoModel(key, e) ~= nil and NoModelOut(key, e, Lex.State(key).opt)
end
local function Keep(key, c, e, opt)
    if (c.strict or not opt[Lex.HIDDEN]) and Lex.Hidden(key, e) then return false end
    if NoModelOut(key, e, opt) then return false end
    return not c.keep or c.keep(e, opt) ~= false
end

-- wie viele das sind (ganze Kategorie, ohne Filter) → abgelehnt, intern
function Lex.HiddenCounts(key)
    local entries, SI = Lex.Entries(key), Core.ServerItems
    local gen = SI and SI.gen
    local m = hiddenMemo[key]
    if m and m.entries == entries and m.gen == gen then return m.refused, m.internal end
    m = { entries = entries, gen = gen, refused = 0, internal = 0 }
    for _, e in ipairs(entries) do
        local why = Lex.Hidden(key, e)
        if why then m[why] = m[why] + 1 end
    end
    hiddenMemo[key] = m
    return m.refused, m.internal
end
local function BuildText()
    local build = Core.ServerItems and Core.ServerItems.Build()
    return build and L.LEXICON_HIDDEN_BUILD:format(build) or ""
end
-- wie viele der Haken betrifft (ganze Kategorie, ohne Filter): Haken aus » gerade deshalb nicht in der Liste, an » ohne
-- Modell → Zahl. Gemerkt bis ForgetFacets, je Stand der Haken und der Auswahl
function Lex.NoModelCount(key)
    local c, n = cats[key], 0
    if not (c and c.model) or c.modelRule == false then return 0 end
    local s, entries = Lex.State(key), Lex.Entries(key)
    local opt, sig = s.opt, { tostring(s.selected) }
    for _, o in ipairs(c.options or {}) do sig[#sig + 1] = tostring(opt[o.key]) end
    sig = table.concat(sig, ";")
    local gen = Core.ServerItems and Core.ServerItems.gen
    local m = bareMemo[key]
    if m and m.entries == entries and m.sig == sig and m.gen == gen then return m.n end
    local hides = c.strict or not opt[Lex.HIDDEN]
    for _, e in ipairs(entries) do
        if Lex.NoModel(key, e) and (opt[Lex.NOMODEL] or NoModelOut(key, e, opt)) and not (hides and Lex.Hidden(key, e))
            and (not c.keep or c.keep(e, opt) ~= false) then n = n + 1 end
    end
    bareMemo[key] = { entries = entries, sig = sig, gen = gen, n = n }
    return n
end
-- Vermerk unter der Liste („12 liefert der Server derzeit nicht (Build …)“) → Text | nil
function Lex.HiddenNote(key)
    local c = cats[key]
    if not c then return nil end
    local opt = Lex.State(key).opt
    local out, shown = {}, {}                       -- je Haken: ausgeblendet oder eingeblendet
    local refused, internal = 0, 0
    if not c.strict and (c.items or c.internal or c.confirmed) then refused, internal = Lex.HiddenCounts(key) end
    local parts = opt[Lex.HIDDEN] and shown or out
    if refused > 0 then parts[#parts + 1] = L.LEXICON_HIDDEN_REFUSED:format(refused) .. (c.items and BuildText() or "") end
    if internal > 0 then parts[#parts + 1] = L.LEXICON_HIDDEN_INTERNAL:format(internal) end
    local bare = Lex.NoModelCount(key)
    parts = opt[Lex.NOMODEL] and shown or out
    if bare > 0 then parts[#parts + 1] = L.LEXICON_HIDDEN_NOMODEL:format(bare) end
    local text = {}
    if #out > 0 then text[#text + 1] = L.LEXICON_HIDDEN_NOTE:format(table.concat(out, ", ")) end
    if #shown > 0 then text[#text + 1] = L.LEXICON_HIDDEN_SHOWN:format(table.concat(shown, ", ")) end
    return #text > 0 and table.concat(text, " ") or nil
end
-- Zeile in den Infos eines eingeblendeten oder unbestätigten Eintrags → Text | nil
function Lex.HiddenLine(key, e)
    local c, why = cats[key], Lex.Hidden(key, e)
    if why == "refused" then return L.LEXICON_LINE_REFUSED:format(c.items and BuildText() or "") end
    if why == "internal" then return L.LEXICON_LINE_INTERNAL end
    if not c or e.owned == true then return nil end
    if Lex.NoModel(key, e) == "failed" then
        local why = e.mdlKey and sessionWhy[e.mdlKey]
        return why and (why .. ". " .. L.LEXICON_LINE_NOMODEL_HOW) or L.LEXICON_LINE_NOMODEL
    end
    if c.unanswered and c.unanswered(e) == true then return L.LEXICON_LINE_UNCLEAR end
    if c.items and Core.ServerItems and Core.ServerItems.Unanswered(c.items(e)) then return L.LEXICON_LINE_UNCLEAR end
    return nil
end
local function StatusText(key, c)
    local text, note = c.status and c.status() or "", Lex.HiddenNote(key)
    if not note then return text end
    return text ~= "" and (text .. "\n" .. note) or note
end

function Lex.Filtered(key)
    local c, s, out = cats[key], Lex.State(key), {}
    if not c then return out end
    local search = Lower(s.search)
    for _, e in ipairs(Lex.Entries(key)) do
        local ok = search == "" or Lower(e.name):find(search, 1, true) ~= nil or Lower(e.search):find(search, 1, true) ~= nil
        for _, f in ipairs(c.filters or {}) do
            local want = s.filter[f.key]
            -- Mehrfachauswahl (f.multi): eine Menge { [wert] = true }, leer gilt wie „alle“
            if type(want) == "table" and next(want) == nil then want = nil end
            if ok and want ~= nil then ok = f.match(e, want) == true end
        end
        if ok then ok = Keep(key, c, e, s.opt) end
        if ok then out[#out + 1] = e end
    end
    -- teure Angaben einmal je Sortierung vorbereiten (etwa Abstand zum Spieler), nicht je Vergleich
    if c.prepare then
        local okPrep, err = pcall(c.prepare, out, s)
        if not okPrep then Core.Error(c.owner or Core.name, err, "Lexicon prepare " .. tostring(key)) end
    end
    for _, so in ipairs(c.sorts or {}) do
        if so.key == s.sort then table.sort(out, so.less) break end
    end
    return out
end

-- Hauptfilter oben, die übrigen im Knopf „Filter“ → main, more (Listen der Filter)
function Lex.SplitFilters(c)
    local main, more, flagged = {}, {}, false
    for _, f in ipairs(c and c.filters or {}) do if f.main then flagged = true end end
    for _, f in ipairs(c and c.filters or {}) do
        local isMain
        if flagged then isMain = f.main == true else isMain = #main < Lex.MAIN end
        if isMain and #main < Lex.FILTERS then main[#main + 1] = f else more[#more + 1] = f end
    end
    return main, more
end

local NONE = {}                     -- leere Werteliste für Filter mit valueOf (eine Tabelle statt einer je Eintrag)
local function FilterActive(v, f)
    if type(v) == "table" then return next(v) ~= nil end
    -- mit Standardwert (filters[n].default): gesetzt, wenn die Wahl davon abweicht – auch „alle“ (zweites Review)
    if f and type(f.default) == "function" then
        local ok, d = pcall(f.default)
        if ok and d ~= nil then return v ~= d end
    end
    return v ~= nil
end

-- wie viele Filter im Knopf „Filter“ und Optionen vom Standard abweichen → Zahl
function Lex.ActiveMore(key)
    local c = cats[key]
    if not c then return 0 end
    local s, n = Lex.State(key), 0
    local _, more = Lex.SplitFilters(c)
    for _, f in ipairs(more) do if FilterActive(s.filter[f.key], f) then n = n + 1 end end
    for _, o in ipairs(c.options or {}) do if (s.opt[o.key] == true) ~= (o.default == true) then n = n + 1 end end
    return n
end

-- irgendetwas gesetzt (Suche, ein Filter, eine Option abweichend vom Standard)?
function Lex.AnyActive(key)
    local c = cats[key]
    if not c then return false end
    local s = Lex.State(key)
    if s.search ~= "" then return true end
    for _, f in ipairs(c.filters or {}) do if FilterActive(s.filter[f.key], f) then return true end end
    return Lex.ActiveMore(key) > 0
end

-- „Zurücksetzen“: Suche leer, alle Filter „alle“, Optionen auf ihren Standard → true
function Lex.ResetFilters(key)
    local c = cats[key]
    if not c then return false end
    local s = Lex.State(key)
    s.search, s.offset = "", 0
    for k in pairs(s.filter) do s.filter[k] = nil end
    FilterDefaults(c, s.filter)
    for _, o in ipairs(c.options or {}) do s.opt[o.key] = o.default == true end
    return true
end

-- einen Filter von außen setzen (Transmog: Knopf „Noch nicht gesammelt“ in Blizzards „Vorlagen“ wählt den Platz) → true
function Lex.SetFilter(key, fkey, value)
    if not (cats[key] and fkey) then return false end
    local s = Lex.State(key)
    s.filter[fkey], s.offset = value, 0
    Lex.ForgetFacets(key)
    for _, dd in ipairs(ui.filters or {}) do dd.ezCat = nil end
    if Lex.Refresh then Lex.Refresh() end
    return true
end

-- Zählung der aufeinander aufbauenden Filter: einmal je Stand (Suche, Filter, Optionen, Einträge)
local facetMemo = {}
function Lex.ForgetFacets(key)
    if key then bareMemo[key] = nil else bareMemo = {} end
    if key then facetMemo[key], hiddenMemo[key] = nil, nil else facetMemo, hiddenMemo = {}, {} end
end

local function Signature(c, s)
    local parts = { s.search or "" }
    for _, f in ipairs(c.filters or {}) do
        local v = s.filter[f.key]
        if type(v) == "table" then
            local keys = {}
            for k in pairs(v) do keys[#keys + 1] = tostring(k) end
            table.sort(keys)
            v = "{" .. table.concat(keys, ",") .. "}"
        end
        parts[#parts + 1] = f.key .. "=" .. tostring(v)
    end
    for _, o in ipairs(c.options or {}) do parts[#parts + 1] = o.key .. "=" .. tostring(s.opt[o.key]) end
    return table.concat(parts, ";")
end

local function Wanted(s, f)
    local want = s.filter[f.key]
    if type(want) == "table" and next(want) == nil then want = nil end
    return want
end

function Lex.Facets(key)
    local c = cats[key]
    if not c then return { all = {} } end
    local s = Lex.State(key)
    local entries = Lex.Entries(key)
    local sig = Signature(c, s)
    local memo = facetMemo[key]
    if memo and memo.sig == sig and memo.entries == entries then return memo.data end
    local filters = c.filters or {}
    local data = { all = {} }
    for _, f in ipairs(filters) do data[f.key], data.all[f.key] = {}, 0 end
    local search = Lower(s.search)
    -- je Eintrag: Suche und Optionen müssen passen; von den Filtern darf höchstens einer scheitern – der zählt dann nur
    -- für seine eigene Auswahl
    local values = {}
    for _, f in ipairs(filters) do values[f.key] = f.values(entries) or {} end
    for _, e in ipairs(entries) do
        local ok = search == "" or Lower(e.name):find(search, 1, true) ~= nil or Lower(e.search):find(search, 1, true) ~= nil
        if ok then ok = Keep(key, c, e, s.opt) end
        if ok then
            local failed, nFailed = nil, 0
            for _, f in ipairs(filters) do
                local want = Wanted(s, f)
                if want ~= nil and f.match(e, want) ~= true then
                    failed, nFailed = f, nFailed + 1
                    if nFailed > 1 then break end
                end
            end
            if nFailed <= 1 then
                for _, f in ipairs(filters) do
                    if nFailed == 0 or failed == f then data.all[f.key] = data.all[f.key] + 1 end
                    -- eine Mehrfachauswahl, die selbst scheitert, bleibt mit jedem weiteren Wert gescheitert (alle müssen passen)
                    if (nFailed == 0 or failed == f) and not (f.multi and failed == f) then
                        local counts, want = data[f.key], Wanted(s, f)
                        if f.valueOf and not f.multi then
                            local v = f.valueOf(e)
                            if v ~= nil then counts[v] = (counts[v] or 0) + 1 end
                        end
                        for _, pair in ipairs(f.valueOf and not f.multi and NONE or values[f.key]) do
                            local probe = pair[1]
                            if f.multi then
                                -- Mehrfachauswahl (alle gewählten müssen passen): die Auswahl um diesen Wert erweitert
                                probe = { [pair[1]] = true }
                                for k in pairs(type(want) == "table" and want or {}) do probe[k] = true end
                            end
                            if f.match(e, probe) == true then counts[pair[1]] = (counts[pair[1]] or 0) + 1 end
                        end
                    end
                end
            end
        end
    end
    facetMemo[key] = { sig = sig, entries = entries, data = data }
    return data
end

-- Text eines Werts mit Zahl; ohne Treffer grau → Text, Zahl
function Lex.FacetText(key, f, value, text, facets)
    local counts = (facets or Lex.Facets(key))[f.key] or {}
    local n = counts[value] or 0
    local label = L.LEXICON_FACET:format(text, n)
    if n == 0 then label = Core.Grey and Core.Grey(label) or label end
    return label, n
end

-- gesetzte Auswahlen, die durch die übrigen Filter leer geworden sind → { { Filter, Text } … }
function Lex.EmptyChoices(key)
    local c = cats[key]
    local out = {}
    if not c then return out end
    local s, facets = Lex.State(key), Lex.Facets(key)
    for _, f in ipairs(c.filters or {}) do
        local want = Wanted(s, f)
        -- Einzelauswahl: ohne Treffer bei den übrigen Filtern (eine Mehrfachauswahl schränkt sich selbst ein, sie zählt nicht)
        if want ~= nil and not f.multi and (facets.all[f.key] or 0) > 0 and (facets[f.key][want] or 0) == 0 then
            out[#out + 1] = { f, Lex.FilterText(key, f, true) }
        end
    end
    return out
end

local function Current()
    local st = Store()
    local list = Lex.Categories()
    local key = st and st[Lex.HOSTS[ui.host or "book"].cat]
    for _, k in ipairs(list) do if k == key then return k, list end end
    return list[1], list
end

local function Selected(key)
    local s = Lex.State(key)
    for _, e in ipairs(Lex.Filtered(key)) do if e.id == s.selected then return e end end
end

local function DefaultPaint(text, role)
    if role == "hint" then return Core.Grey(text) end
    local Style = Core.Style
    local painted = Style and Style.ColorText and role and Style.ColorText(role, text) or nil
    return painted or text
end

---------------------------------------------------------------------------
-- Modell
---------------------------------------------------------------------------

-- Antwort des Servers zu einer Kreatur (Tooltip-Abfrage, dieselbe wie im Lexikon der Tiere) → true | false | nil (Abfrage
-- fehlt). Vermutung aus dem Spieltest vom 24.12.2026: SetCreature zeigt nur, was der Client schon kennt, und lädt nicht von
-- selbst nach (Spielzeuge, Seltene und Tiere nur teilweise mit Modell). Ein Platzhalter („Daten werden abgerufen“) ist
-- keine Antwort; ein gesperrter Name schon, aber nicht sicher (zweiter Wert true: nichts dauerhaft merken).
function Lex.CreatureKnown(npc)
    local N = Core.NpcInfo
    if not (N and N.Query and N.Link) then return nil end
    local q = N.Query(N.Link(npc))
    if not q then return nil end
    local name = q.lines[1]
    if name == "gesperrt" then return true, true end
    return name ~= nil and not (N.Placeholder and N.Placeholder(name))
end

-- gezeigte Modelle dieser Sitzung, für den Prüfschritt „lexmodell“ (nichts gespeichert)
Lex.modelLog = {}
local function Log(e, want)
    local list = Lex.modelLog
    for i = #list, 1, -1 do if list[i].id == e.id and list[i].cat == ui.modelCat then table.remove(list, i) end end
    local row = { cat = ui.modelCat, id = e.id, name = e.name, creature = want and want.creature, display = want and want.display,
        item = want and want.item }
    list[#list + 1] = row
    if #list > Lex.MODEL_LOG then table.remove(list, 1) end
    return row
end

-- warum kein Modell: die Kategorie weiß es zuerst (noch nicht abgeglichen, kein festes Modell), sonst der Rahmen
-- short: nur dies in die (schmale) Notiz schreiben; der volle Grund ist der Rückgabewert (Vergleich: Tooltip der Spalte)
local function ShowReason(c, e, fallback, note, short)
    local ok, why = false, nil
    if c and c.noModel and e then ok, why = Core.Try(c.owner or Core.name, "Lexicon noModel", c.noModel, e) end
    if not ok or type(why) ~= "string" or why == "" then why = fallback end
    if not (why and note) then return why end
    note:SetText(short or why)
    note:Show()
    return why
end

-- Ein Weg für jedes Modell des Lexikons (Hauptansicht, Vergleich, Prüfschritt „lexmodell alle“; 24.12.2026):
--   LoadModel(m, o)  o.want { unit | creature | display | item }, o.c und o.e (Kategorie, Eintrag; für den Grund),
--                    o.icon und o.note (Symbol und Text ohne Modell), o.texture, o.key (Schlüssel der Merkung | nil),
--                    o.log (wird gefüllt), o.closed() (Rahmen verdeckt, nichts zu schließen), o.done(log) (fertig),
--                    o.short (kurzer Grund in o.note), o.why(text) (voller Grund)
-- log.cause, wenn keines kam: "silent" keine Antwort des Servers | "nodisplay" Antwort, aber keine Anzeige-Nummer (0)
-- | "noload" Anzeige-Nummer da, Modell lädt nicht | "unknown" nicht zu sagen (gesperrt, Gegenstand)
-- Einen Platzhalter gibt es nicht: Die erfundene ID 999999 nennt 0 (Bericht vom 24.12.2026); die „785“ des ersten Spieltests
-- (22.12.2026) war die Nummer des Winterwolfs 1131, der davor im selben Rahmen stand – daher log.before.

local function ModelShown(m)
    local o = m.ezLoad
    if not o then return end
    m:SetAlpha(1)
    if o.icon then o.icon:Hide() end
    if o.note then o.note:Hide() end
    o.log.shown, o.log.cause = true, nil
    Lex.MarkModel(o.key, nil)
end
-- OnModelLoaded aller Modellrahmen des Lexikons
function Lex.ModelLoaded(m)
    if not m.ezWant then return end              -- gilt noch dem vorigen Eintrag
    m.ezLoaded = true                            -- den Rest entscheidet der nächste Blick (Watch) …
    if m.ezLoad and m.ezLoad.log.done then ModelShown(m) end      -- … oder es kam nach dem Ende doch noch
end

-- frisch setzen; bis dahin gemeldetes OnModelLoaded gilt dem vorigen. display: über die Anzeige-Nummer statt der Kreatur
-- (SetDisplayInfo braucht den Zwischenspeicher der Kreaturen nicht)
local function Put(m, o, display)
    local want, run = o.want, m.ezRun
    m.ezWant, m.ezLoaded = false, nil
    if m.ClearModel then pcall(m.ClearModel, m) end
    m.ezWant = true
    -- Nummer, die vor dem ersten Setzen noch dasteht: bleibt sie, gehört sie womöglich dem vorigen Modell
    if want.creature and o.log.before == nil then
        local ok, id = pcall(m.GetDisplayInfo, m)
        o.log.before = ok and Core.Num(Core.Plain(id)) or 0
    end
    if want.unit and m.SetUnit then pcall(m.SetUnit, m, want.unit)
    elseif display and m.SetDisplayInfo then pcall(m.SetDisplayInfo, m, display)
    elseif want.creature and m.SetCreature then pcall(m.SetCreature, m, want.creature)
    elseif want.display and m.SetDisplayInfo then pcall(m.SetDisplayInfo, m, want.display)
    elseif want.item and m.TryOn and m.SetUnit then
        -- Rüstung an dir wie in Blizzards Sammlung (DressUpModel: Undress, TryOn; native Gestalt wie Blizzards Sets).
        -- Ergebnis laut Blizzards Doku (Enum.ItemTryOnReason): 3 Daten fehlen » nachladen und noch einmal, 1/2 passt
        -- nicht » Model:SetItem bzw. das Symbol (zweites Review vom 23.12.2026)
        local PU = rawget(_G, "PlayerUtil")
        local native = PU and PU.ShouldUseNativeFormInModelScene and select(2, pcall(PU.ShouldUseNativeFormInModelScene)) or nil
        local item = want.item
        local function Dress(n)
            if m.ezRun ~= run then return end
            pcall(m.SetUnit, m, "player", false, native == true)
            if m.Undress then pcall(m.Undress, m) end
            local ok, reason = pcall(m.TryOn, m, "item:" .. tostring(item))
            reason = ok and Core.Plain(reason) or nil
            if reason == 3 and n < Lex.MODEL_TRIES then
                if Core.ItemLoad then Core.ItemLoad({ item }, { owner = o.c and o.c.owner, onDone = function() Dress(n + 1) end }) end
            elseif reason == 1 or reason == 2 then
                if m.ClearModel then pcall(m.ClearModel, m) end
                if m.SetItem then pcall(m.SetItem, m, item) end
            end
        end
        Dress(1)
    elseif want.item and m.SetItem then pcall(m.SetItem, m, want.item) end
end

-- Anzeige-Nummer, die der Client gerade führt → Zahl | nil (keine, die des vorigen Modells, gesperrt)
local function Display(m, log)
    local ok, id = pcall(m.GetDisplayInfo, m)
    if ok and Core.IsSecret(id) then log.display = "gesperrt" return nil end
    id = ok and Core.Num(id) or nil
    log.display = id
    if not id or id <= 0 then return nil end
    log.stale = log.before == id
    return not log.stale and id or nil
end
local CAUSE = { silent = L.LEXICON_NO_MODEL_SILENT, nodisplay = L.LEXICON_NO_MODEL_DISPLAY, unknown = L.LEXICON_NO_MODEL_UNKNOWN }
local SHORT = { silent = L.LEXICON_SHORT_SILENT, nodisplay = L.LEXICON_SHORT_DISPLAY, noload = L.LEXICON_SHORT_LOAD }
function Lex.CauseText(cause, display)
    if cause == "noload" then return L.LEXICON_NO_MODEL_LOAD:format(tostring(display or "?")) end
    return CAUSE[cause] or L.LEXICON_NO_MODEL
end

function Lex.LoadModel(m, o)
    m.ezRun = (m.ezRun or 0) + 1                    -- laufende Versuche davor enden
    m.ezLoad = o
    local want, log, run = o.want, o.log, m.ezRun
    local isCreature = want.creature ~= nil and not want.unit
    local known, locked                             -- Kreatur: hat der Server geantwortet?
    if isCreature then known, locked = Lex.CreatureKnown(want.creature) log.direct = known end
    m:Show()
    m:SetAlpha(1)
    Put(m, o)
    local timer = rawget(_G, "C_Timer")
    if not (timer and timer.After) then return end
    local resent, last = false, known == false and Lex.CREATURE_TRIES or Lex.MODEL_TRIES
    local function Symbol(text)
        m:SetAlpha(0)
        if o.icon then o.icon:SetTexture(o.texture or Lex.ICON) o.icon:Show() end
        if text and o.note then o.note:SetText(text) o.note:Show() end
    end
    local function Cause()
        if known == false then return "silent" end
        if locked or log.display == "gesperrt" then return "unknown" end
        if isCreature and known then
            local id = log.byDisplay or Display(m, log)
            return id and "noload" or log.stale and "unknown" or "nodisplay"
        end
        return want.display and "noload" or "unknown"
    end
    -- jede Sekunde nachsehen, ob das Modell da ist. Kreaturen: kommt die Antwort des Servers erst jetzt, neu setzen; ist sie da und nichts zu sehen, noch einmal, dann über die Anzeige-Nummer, falls der Client
    -- eine nennt; nach jedem Setzen Lex.MODEL_TRIES Sekunden Zeit
    local function Try(n)
        if m.ezRun ~= run then return end           -- anderer Eintrag, andere Kategorie, Lexikon zu
        -- verdeckt lädt der Client womöglich nichts: nie daraus schließen, beim nächsten Zeigen neu
        if m.IsVisible and not m:IsVisible() then
            m.ezRun = m.ezRun + 1
            if o.closed then o.closed() end
            return
        end
        log.tries = n
        local now, nowLocked
        if known == false then now, nowLocked = Lex.CreatureKnown(want.creature) end
        if now then
            known, locked, log.after = true, nowLocked, n
            last = math.max(last, n + Lex.MODEL_TRIES)
            Put(m, o)
        else
            local ok, file = pcall(m.GetModelFileID, m)
            if ok and Core.IsSecret(file) then log.file = "gesperrt" else log.file = ok and file or nil end
            log.loaded = m.ezLoaded == true
            local display = Display(m, log)
            if log.file or log.loaded then
                ModelShown(m)
                if known ~= false or n >= last then     -- sonst steht die Antwort noch aus
                    log.done = true
                    if o.done then o.done(log) end
                    return
                end
            elseif n >= last then
                log.shown, log.done, log.cause = false, true, Cause()
                Symbol()
                local why = ShowReason(o.c, o.e, Lex.CauseText(log.cause, isCreature and log.display or want.display), o.note,
                    o.short and (SHORT[log.cause] or L.LEXICON_SHORT_NONE))
                if o.why then o.why(why) end
                -- über die Sitzung hinaus nur, wenn der Server die Kreatur sicher kennt
                Lex.MarkModel(o.key, known == true and not locked and "failed" or "silent", why)
                if o.done then o.done(log) end
                return
            elseif (known == true or want.display) and not resent and n >= (log.after or 0) + 2 then
                resent, log.again = true, n
                last = math.max(last, n + Lex.MODEL_TRIES)
                log.byDisplay = isCreature and display or nil
                Put(m, o, log.byDisplay)
            elseif known == false and n == 2 then
                Symbol(L.LEXICON_MODEL_WAIT)
            end
        end
        timer.After(1, function() Try(n + 1) end)
    end
    timer.After(1, function() Try(1) end)
end

local function SetModel(c, e)
    local m, icon = ui.model, ui.icon
    if not icon then return end
    icon:Hide()
    ui.noModel:Hide()
    local want = e and c.model and c.model(e) or nil
    if m then
        -- weg von einem Eintrag ohne Modell: er fällt aus der Liste, die Zahlen der Filter neu
        if m.ezLoad and m.ezLoad.key and sessionFail[m.ezLoad.key] then Lex.ForgetFacets() end
        m.ezFor = e and e.id or nil
        m.ezRun = (m.ezRun or 0) + 1
        m.ezWant, m.ezLoaded, m.ezLoad = false, nil, nil
    end
    if not (e and want) or want.icon or not m then
        if m then
            if m.ClearModel then pcall(m.ClearModel, m) end
            m:Hide()
        end
        local texture = want and want.icon or e and e.icon
        if texture then
            icon:SetTexture(texture)
            icon:Show()
            if m and c.model then Log(e, want).symbol = true ShowReason(c, e, nil, ui.noModel) end
        end
        return
    end
    -- neuer Eintrag: Drehung zurück, kein hängendes Ziehen (Fremd-Review vom 22.12.2026)
    m.ezFacing, m.ezDragX = 0, nil
    if m.SetFacing then pcall(m.SetFacing, m, 0) end
    Lex.LoadModel(m, { want = want, c = c, e = e, icon = icon, note = ui.noModel, texture = e.icon, key = Lex.ModelKey(want),
        log = Log(e, want), closed = function() ui.modelFor = nil end })
end

-- Seitenteil zu, bevor ein Modell da war: Versuche enden, beim nächsten Öffnen neu
function Lex.ModelClosed()
    local m = ui.model
    local log = m and m.ezLoad and m.ezLoad.log
    if not log or log.done and log.shown then return end
    m.ezRun = (m.ezRun or 0) + 1
    ui.modelFor = nil
end

---------------------------------------------------------------------------
-- Zeichnen
---------------------------------------------------------------------------

local FILTER_W = 140

local RenderNow
-- Zeichnen geschützt: ein Fehler einer Kategorie landet in der Fehlerliste ihres Moduls, nicht beim Spieler
local function Render()
    if not (ui.panel and ui.panel:IsShown()) then return end
    local key = Current()
    local owner = key and cats[key] and cats[key].owner or Core.name
    Core.Try(owner, "Lexicon", RenderNow)
end

function RenderNow()
    local key, catList = Current()
    local c = key and cats[key]
    ui.cat:RefreshText()
    -- Pfeile nur, wenn es am Gastfenster mehr als eine Kategorie gibt (Spieltest vom 23.12.2026: am Zauberbuch steht nur
    -- „Zähmbare Tiere“, der Pfeil „Nächste Kategorie“ führte nirgends hin)
    local many = type(catList) == "table" and #catList > 1
    if ui.catPrev then ui.catPrev:SetEnabled(many) end
    if ui.catNext then ui.catNext:SetEnabled(many) end
    if ui.tab then ui.tab:SetChecked(ui.panel:IsOpen()) end
    if not c then return end
    -- freiwilliger Haken der Kategorie bei jedem Zeichnen (etwa: Arbeit im Hintergrund fortsetzen; 23.12.2026)
    if c.onRender then Core.Try(c.owner or Core.name, "Lexicon onRender", c.onRender) end
    -- neuer Build seit dem Server-Abgleich: die abgelehnten einmal ruhig nachfragen, nur bei offener Kategorie
    if c.items and Core.ServerItems then
        Core.ServerItems.Recheck(function()
            local now = ui.panel and ui.panel:IsShown() and cats[(Current())]
            return now and now.items ~= nil or false
        end)
    end
    local s = Lex.State(key)
    -- oben die Hauptfilter und „Sortieren“, darunter der Knopf „Filter (n aktiv)“ mit allen übrigen und „Zurücksetzen“
    local main, more = Lex.SplitFilters(c)
    for i, dd in ipairs(ui.filters) do
        local f = main[i]
        dd.ezFilter = f
        dd:SetShown(f ~= nil)
        if f and dd.ezCat ~= key then dd.ezCat = key dd:RefreshText() end
    end
    local hasSort = c.sorts ~= nil and #c.sorts > 0
    local hasMore = #more > 0 or (c.options ~= nil and #c.options > 0)
    ui.sort:SetShown(hasSort)
    ui.options:SetShown(hasMore)
    -- Text des Knopfs „Filter“ nur neu, wenn sich die Zahl ändert (RefreshText baut Blizzards Menü samt Zählung neu)
    local moreN = hasMore and Lex.ActiveMore(key) or 0
    if ui.options.ezShown ~= moreN .. key then ui.options.ezShown = moreN .. key ui.options:RefreshText() end
    ui.reset:SetEnabled(Lex.AnyActive(key))
    if ui.Place then ui.Place(#main, hasSort, hasMore) end
    if ui.sort.ezCat ~= key then ui.sort.ezCat = key ui.sort:RefreshText() end
    local list = Lex.Filtered(key)
    local nRows = ui.nRows or Lex.ROWS
    local maxOffset = math.max(0, #list - nRows)
    if s.offset > maxOffset then s.offset = maxOffset end
    for i, row in ipairs(ui.rows) do
        local e = i <= nRows and list[s.offset + i] or nil
        row.entry, row.cat = e, key
        if e then
            local text = c.row and c.row(e) or e.name or ("#" .. tostring(e.id))
            row.icon:SetTexture(e.icon or c.icon or Lex.ICON)
            row.text:SetText(text)
            local marks = c.marks and c.marks(e) or ""
            if Lex.IsFavorite(key, e.id) then marks = "|TInterface\\Common\\ReputationStar:12:12:0:0:32:32:0:16:0:16|t" .. marks end
            row.marks:SetText(marks)
            row.sel:SetShown(s.selected == e.id)
            row:Show()
        else
            row:Hide()
        end
    end
    -- Text der Hauptfelder („Wolf (0)“, wenn ein anderer Filter die Auswahl leer macht) nur neu, wenn er sich ändert
    ui.listEmpty = #list == 0
    for _, dd in ipairs(ui.filters) do
        if dd.ezFilter and dd:IsShown() then
            local want = Lex.FilterText(key, dd.ezFilter, false, #list == 0)
            if dd.ezShown ~= want then dd.ezShown = want dd:RefreshText() end
        end
    end
    ui.prev:SetEnabled(s.offset > 0)
    ui.next:SetEnabled(s.offset < maxOffset)
    ui.page:SetText(L.LEXICON_PAGE:format(#list == 0 and 0 or s.offset + 1, math.min(#list, s.offset + nRows), #list))
    local soon = Soon(c)
    local why = nil
    if not soon and #list == 0 then
        local emptyOnes, others = Lex.EmptyChoices(key), {}
        if #emptyOnes > 0 then
            for _, f in ipairs(c.filters or {}) do
                local isEmpty = false
                for _, x in ipairs(emptyOnes) do if x[1] == f then isEmpty = true end end
                if not isEmpty and Wanted(s, f) ~= nil then others[#others + 1] = Lex.FilterText(key, f, true) end
            end
            if s.search ~= "" then others[#others + 1] = L.LEXICON_QUOTE:format(s.search) end
            if Lex.ActiveMore(key) > 0 then others[#others + 1] = L.LEXICON_EMPTY_OPTIONS:format(L.LEXICON_MORE) end
            why = L.LEXICON_EMPTY_WHY:format(emptyOnes[1][2], #others > 0 and table.concat(others, ", ") or L.LEXICON_EMPTY_OTHERS,
                L.LEXICON_RESET)
        end
    end
    ui.empty:SetText(soon or why or L.LEXICON_EMPTY)
    ui.empty:SetShown(#list == 0)
    local sel
    for _, e in ipairs(list) do if e.id == s.selected then sel = e break end end
    sel = sel or list[1]
    if sel and s.selected ~= sel.id then s.selected = sel.id end
    ui.title:SetText(sel and (sel.name or ("#" .. tostring(sel.id))) or (soon and c.title or ""))
    local detail = Core.Tooltip and Core.Tooltip.Detail and Core.Tooltip.Detail() or false
    local lines, more = {}, false
    if sel and c.detail then
        local ok, l, m = pcall(c.detail, sel, detail)
        if ok and type(l) == "table" then lines, more = l, m end
        if not ok then Core.Error(c.owner or Core.name, l, "Lexicon detail " .. key) end
    end
    local hiddenLine = sel and Lex.HiddenLine(key, sel)
    if hiddenLine then lines[#lines + 1] = { hiddenLine, "hint" } end
    local paint = c.paint or DefaultPaint
    local text = {}
    for i, line in ipairs(lines) do
        if line[2] == "header" then
            -- Abschnitt in Blizzards Goldton, mit Abstand davor
            if i > 1 then text[#text + 1] = " " end
            text[#text + 1] = (Core.Style and Core.Style.ColorText and Core.Style.ColorText("normal", line[1])) or line[1]
        else
            text[#text + 1] = paint(line[1], line[2])
        end
    end
    if more and not detail then text[#text + 1] = " " text[#text + 1] = DefaultPaint(Core.L.TT_MORE_HINT, "hint") end
    ui.detail:SetText(table.concat(text, "\n"))
    if ui.detailChild then
        ui.detailChild:SetHeight(math.max(1, (ui.detail:GetStringHeight() or 0) + 4))
        if ui.detailScroll.ezFor ~= (sel and sel.id) then
            ui.detailScroll.ezFor = sel and sel.id
            if ui.detailScroll.SetVerticalScroll then ui.detailScroll:SetVerticalScroll(0) end
        end
    end
    if ui.modelFor ~= (sel and sel.id) or ui.modelCat ~= key then
        ui.modelCat, ui.modelFor = key, sel and sel.id
        SetModel(c, sel)
        if sel and c.select then pcall(c.select, sel) end
    end
    local place = sel and c.place and c.place(sel) or nil
    ui.markBtn:SetEnabled(place ~= nil)
    ui.favBtn:SetEnabled(sel ~= nil)
    ui.favBtn:SetText(sel and Lex.IsFavorite(key, sel.id) and L.LEXICON_UNFAV or L.LEXICON_FAV)
    ui.status:SetText(StatusText(key, c))
    -- Vergleichen
    local canCmp = c.compare ~= nil
    ui.cmpBtn:SetShown(canCmp)
    ui.viewBtn:SetShown(canCmp)
    Lex.LayoutButtons()
    Lex.ForgetColumns()
    local n = canCmp and #(Lex.PruneCompare(key)) or 0
    -- erst schließen (leer oder ohne Vergleich), dann die Knöpfe sperren (zweites Review)
    if ui.cmp and (not canCmp or n == 0) then ui.cmp:Hide() end
    local viewing = ui.cmp and ui.cmp:IsShown() and canCmp
    if viewing then ui.markBtn:SetEnabled(false) ui.favBtn:SetEnabled(false) end
    if canCmp then
        ui.cmpBtn:SetEnabled(sel ~= nil and not viewing)
        ui.cmpBtn:SetText(sel and Lex.InCompare(key, sel.id) and L.LEXICON_CMP_DEL or L.LEXICON_CMP_ADD)
        ui.viewBtn:SetText(L.LEXICON_CMP_VIEW:format(n))
        ui.viewBtn:SetEnabled(n > 0)
    end
    if viewing then Lex.RenderCompare(key) end
    Lex.ForgetColumns()          -- Menü und Feldtext rechnen beim nächsten Öffnen frisch
end

local throttled = Core.Throttle(function() Render() end, 0.3, Core.name)
-- Modell des gewählten Eintrags neu laden, wenn es um diesen geht (die Antwort des Servers kam später)
-- für die Prüfungen: das Modell eines Eintrags setzen (dieselbe Funktion wie beim Wählen)
Lex.SetModel = SetModel
function Lex.ReloadModel(key, id)
    if id == nil or ui.modelFor ~= id or ui.modelCat ~= key then return false end
    if not (ui.noModel and ui.noModel:IsShown()) then return false end       -- das Modell ist schon da
    ui.modelFor = nil
    if ui.panel and ui.panel:IsShown() then throttled() end
    return true
end
function Lex.Refresh() if ui.panel and ui.panel:IsShown() then throttled() end end
function Lex.RefreshStatus()
    if not (ui.panel and ui.panel:IsShown() and ui.status) then return false end
    local key = Current()
    local c = key and cats[key]
    if not (c and c.status) then return false end
    local ok, text = Core.Try(c.owner or Core.name, "Lexicon status", StatusText, key, c)
    if ok then ui.status:SetText(text or "") end
    return ok
end
function Lex.RefreshNow() Render() end

function Lex.Changed(key)
    if key then cache[key] = nil else cache = {} end
    Lex.ForgetFacets(key)
    Lex.Refresh()
end

-- Suchfeld auf die Suche der Kategorie (die Suche gilt je Kategorie)
local function SyncSearch(key)
    if ui.search and key then
        local want = Lex.State(key).search or ""
        if ui.search:GetText() ~= want then ui.search:SetText(want) end
    end
end

local function SetCategory(key)
    local st = Store()
    if st then st[Lex.HOSTS[ui.host or "book"].cat] = key end
    for _, dd in ipairs(ui.filters or {}) do dd.ezCat = nil end
    SyncSearch(key)
    Render()
end

local function Step(delta)
    local key, list = Current()
    for i, k in ipairs(list) do
        if k == key then return SetCategory(list[(i - 1 + delta) % #list + 1]) end
    end
end

---------------------------------------------------------------------------
-- Aufbau
---------------------------------------------------------------------------

-- Der Reiter steht nur bei aufgeschlagenem Zauberbuch (wie die Reiter der Zauberbuch-Ansichten, View:UpdateTab), nicht
-- auf der Seite „Talente“
local function BookShown()
    local frame = rawget(_G, "PlayerSpellsFrame")
    local book = frame and Core.Peek(frame, "SpellBookFrame")
    if type(book) ~= "table" or type(book.IsShown) ~= "function" then return true end
    return book:IsShown() and true or false
end

local function UpdateTab()
    for host, shell in pairs(ui.shells) do
        local any = #Lex.Categories(host) > 0
        local tab = ui.tabs[host]
        if tab then tab:SetShown(any and (host ~= "book" or BookShown())) end
        if not any and shell:IsOpen() then shell:Close() end
    end
end
Lex.UpdateTab = UpdateTab

local function PageButton(parent, prev, tip, fn)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(24, 24)
    local tex = prev and "Interface\\Buttons\\UI-SpellbookIcon-PrevPage" or "Interface\\Buttons\\UI-SpellbookIcon-NextPage"
    b:SetNormalTexture(tex .. "-Up")
    b:SetPushedTexture(tex .. "-Down")
    b:SetDisabledTexture(tex .. "-Disabled")
    b:SetHighlightTexture("Interface\\Buttons\\UI-Common-MouseHilight", "ADD")
    b:SetScript("OnClick", fn)
    b:SetScript("OnEnter", Core.TipScript(tip))
    b:SetScript("OnLeave", GameTooltip_Hide)
    return b
end

---------------------------------------------------------------------------
-- Vergleichen (22.12.2026; Nutzer: „tiere vergleichen wäre cool tiere mit meinen tieren vergleichen wäre cool“)
--   spec.compare = { stats = function(e) → { { key, label, value, text? } … }, source = text | nil,
--                    refs = function() → { { id, name, model, stats } … } (womit verglichen wird, etwa dein Begleiter),
--                    lower = { [key] = true } (kleiner ist besser) }
--   Bis zu Lex.COMPARE_MAX Einträge nebeneinander, dazu eine Spalte für die gewählte Vergleichsgröße; jeder Wert farbig
--   gegen sie (Blizzards Farben wie im Zähm-Urteil: besser grün, schlechter orange, gleich weiß; ±Lex.CMP_EQUAL).
---------------------------------------------------------------------------
Lex.CMP_EQUAL = 0.05

function Lex.CompareList(key)
    local s = Lex.State(key)
    if type(s.cmp) ~= "table" then s.cmp = {} end
    return s.cmp
end

function Lex.InCompare(key, id)
    for _, x in ipairs(Lex.CompareList(key)) do if x == id then return true end end
    return false
end

-- → true (drin), false (heraus) | nil, "full"
function Lex.ToggleCompare(key, id)
    Lex.ForgetColumns()
    local list = Lex.CompareList(key)
    for i, x in ipairs(list) do
        if x == id then table.remove(list, i) return false end
    end
    if #list >= Lex.COMPARE_MAX then return nil, "full" end
    list[#list + 1] = id
    return true
end

-- Farbe eines Werts gegen den Vergleichswert → "good" | "orange" | "highlight"
function Lex.CompareRole(value, ref, lower)
    value, ref = Core.Num(value), Core.Num(ref)
    if not (value and ref) or ref == 0 then return "highlight" end
    local r = value / ref
    if lower then r = 1 / r end
    if r > 1 + Lex.CMP_EQUAL then return "good" end
    if r < 1 - Lex.CMP_EQUAL then return "orange" end
    return "highlight"
end

-- Spalten des Vergleichs: { { id, name, model, stats, ref = true? } … }, die gewählte Vergleichsgröße zuletzt
-- IDs, deren Eintrag es nicht mehr gibt (etwa ein verworfener Kandidat), aus dem Vergleich nehmen
-- (nicht, solange die Kategorie gar keine Einträge liefert – etwa nach einem Fehler; zweites Review)
function Lex.PruneCompare(key)
    local list, byId, any = Lex.CompareList(key), {}, false
    for _, e in ipairs(Lex.Entries(key)) do byId[e.id] = e any = true end
    if not any then return {}, byId end
    for i = #list, 1, -1 do if byId[list[i]] == nil then table.remove(list, i) end end
    return list, byId
end

-- je Zeichnen einmal (RenderNow leert den Zwischenspeicher); die Wahl „Verglichen mit“ bleibt, auch wenn sie
-- kurz fehlt (Begleiter weggeschickt) – angezeigt wird dann der erste
local columnsMemo = {}
function Lex.ForgetColumns() columnsMemo = {} end
function Lex.CompareColumns(key)
    if columnsMemo[key] then return columnsMemo[key][1], columnsMemo[key][2], columnsMemo[key][3] end
    local c, s = cats[key], Lex.State(key)
    local cmp = c and c.compare
    if not cmp then return {} end
    local out = {}
    local list, byId = Lex.PruneCompare(key)
    for _, id in ipairs(list) do
        local e = byId[id]
        local ok, stats = pcall(cmp.stats, e)
        out[#out + 1] = { id = id, entry = e, name = e.name, model = c.model and c.model(e) or nil, stats = ok and stats or {} }
    end
    local refs = {}
    if cmp.refs then
        local ok, list = pcall(cmp.refs)
        refs = ok and type(list) == "table" and list or {}
    end
    local ref
    for _, r in ipairs(refs) do if r.id == s.ref then ref = r end end
    ref = ref or refs[1]
    if ref then
        out[#out + 1] = { id = ref.id, name = ref.name, model = ref.model, stats = ref.stats or {}, ref = true,
            basis = ref.basis, measured = ref.measured }
    end
    columnsMemo[key] = { out, refs, ref }
    return out, refs, ref
end

local function StatText(stats, refStats, lower)
    local byKey = {}
    for _, r in ipairs(refStats or {}) do byKey[r.key] = r.value end
    local lines = {}
    for _, st in ipairs(stats or {}) do
        local text = st.text or (Core.Num(st.value) and tostring(math.floor(st.value + 0.5))) or "?"
        local role = refStats and Lex.CompareRole(st.value, byKey[st.key], lower and lower[st.key]) or "highlight"
        local painted = (Core.Style and Core.Style.ColorText and Core.Style.ColorText(role, text)) or text
        lines[#lines + 1] = Core.Grey(st.label .. ": ") .. painted .. (st.tag and Core.Grey(" (" .. st.tag .. ")") or "")
    end
    return table.concat(lines, "\n")
end
Lex.StatText = StatText

-- Ansicht des Vergleichs: deckt Liste und Infos ab (Knöpfe unten bleiben), Spalten mit Modell, Name, Werten
function Lex.BuildCompare(panel, top, Button)
    local f = CreateFrame("Frame", nil, panel)
    f:SetPoint("TOPLEFT", panel, "TOPLEFT", 10, top - 28)
    f:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -10, 36)
    f:SetFrameLevel((panel:GetFrameLevel() or 1) + 20)
    f:EnableMouse(true)
    local bg = f:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(0.04, 0.04, 0.04, 0.97)
    f:Hide()
    ui.cmp = f
    f.back = Button(L.LEXICON_CMP_BACK, L.LEXICON_CMP_BACK_TIP, function() f:Hide() Render() end)
    f.back:SetParent(f)
    f.back:SetPoint("TOPRIGHT", f, "TOPRIGHT", -4, -4)
    f.ref = Core.Menu.Dropdown(f, 220, function(root)
        local key = Current()
        if not key then return end
        local s = Lex.State(key)
        local _, refs = Lex.CompareColumns(key)
        local function Get() local _, _, r = Lex.CompareColumns(key) return r and r.id end
        local function Set(v) s.ref = v Render() if f.ref then f.ref:RefreshText() end end
        for _, r in ipairs(refs or {}) do Core.Menu.Radio(root, r.name, Get, Set, r.id) end
    end, function()
        local key = Current()
        local _, _, ref = key and Lex.CompareColumns(key)
        return L.LEXICON_CMP_REF:format(ref and ref.name or L.LEXICON_CMP_NOREF)
    end, { fixedText = true })
    f.ref:SetPoint("TOPLEFT", f, "TOPLEFT", 4, -4)
    f.cols = {}
    local n = Lex.COMPARE_MAX + 1
    local w = (Lex.WIDTH - 20 - 8) / n
    for i = 1, n do
        local col = CreateFrame("Frame", nil, f)
        -- links oben und links unten an derselben Stelle: feste Breite, Höhe bis über die Quellenzeile
        -- (zweites Review: ein Anker „BOTTOM“ zog jede Spalte zur Mitte)
        col:SetWidth(w - 4)
        col:SetPoint("TOPLEFT", f, "TOPLEFT", 4 + (i - 1) * w, -34)
        col:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 4 + (i - 1) * w, 40)
        local okM, model = pcall(CreateFrame, "PlayerModel", nil, col)
        if okM and model then
            model:SetPoint("TOPLEFT", col, "TOPLEFT", 0, 0)
            model:SetPoint("TOPRIGHT", col, "TOPRIGHT", 0, 0)
            model:SetHeight(110)
            col.model = model
            if model.HookScript then pcall(model.HookScript, model, "OnModelLoaded", Lex.ModelLoaded) end
        end
        col.icon = col:CreateTexture(nil, "ARTWORK")
        col.icon:SetSize(48, 48)
        col.icon:SetPoint("TOP", col, "TOP", 0, -30)
        col.note = col:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")      -- warum kein Modell
        col.note:SetPoint("TOP", col.icon, "BOTTOM", 0, -2)
        col.note:SetWidth(w - 8)
        if col.note.SetMaxLines then col.note:SetMaxLines(2) end
        col.note:Hide()
        col:EnableMouse(true)                      -- der volle Grund als Tooltip (die Spalte ist schmal)
        col:SetScript("OnEnter", function(self)
            if not (self.ezWhy and self.note:IsShown()) then return end
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText(self.ezWhy, nil, nil, nil, nil, true)
            GameTooltip:Show()
        end)
        col:SetScript("OnLeave", function() GameTooltip:Hide() end)
        col.name = col:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        col.name:SetPoint("TOPLEFT", col, "TOPLEFT", 0, -114)
        col.name:SetPoint("RIGHT", col, "RIGHT", 0, 0)
        col.name:SetJustifyH("LEFT")
        col.stats = col:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        col.stats:SetPoint("TOPLEFT", col.name, "BOTTOMLEFT", 0, -4)
        col.stats:SetPoint("RIGHT", col, "RIGHT", 0, 0)
        col.stats:SetJustifyH("LEFT")
        col.stats:SetJustifyV("TOP")
        col.stats:SetSpacing(2)
        col.stats:SetPoint("BOTTOM", col, "BOTTOM", 0, 24)       -- endet über „Heraus“
        col.drop = CreateFrame("Button", nil, col, "UIPanelButtonTemplate")
        col.drop:SetSize(math.min(90, w - 8), 20)
        col.drop:SetPoint("BOTTOMLEFT", col, "BOTTOMLEFT", 0, 0)
        col.drop:SetText(L.LEXICON_CMP_DROP)
        col.drop:SetScript("OnEnter", Core.TipScript(L.LEXICON_CMP_DROP, L.LEXICON_CMP_DROP_TIP))
        col.drop:SetScript("OnLeave", GameTooltip_Hide)
        col.drop:SetScript("OnClick", function(self)
            local key = Current()
            if key and self.ezId ~= nil then Lex.ToggleCompare(key, self.ezId) Render() end
        end)
        f.cols[i] = col
    end
    f.source = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    f.source:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 4, 4)
    f.source:SetPoint("RIGHT", f, "RIGHT", -4, 0)
    f.source:SetJustifyH("LEFT")
    if f.source.SetMaxLines then f.source:SetMaxLines(2) end
    f:SetScript("OnHide", function() 
        for _, col in ipairs(f.cols) do
            col.ezFor = nil
            if col.model then col.model.ezRun = (col.model.ezRun or 0) + 1 end
        end
    end)
end

local function ColumnModel(col, want, icon, c, e)
    local m = col.model
    col.icon:Hide()
    if col.note then col.note:Hide() end
    col.ezWhy = nil
    if m then
        m.ezRun = (m.ezRun or 0) + 1
        m.ezWant, m.ezLoaded, m.ezLoad = false, nil, nil
        if m.ClearModel then pcall(m.ClearModel, m) end
    end
    if not (m and want) or want.icon then
        if m then m:Hide() end
        col.icon:SetTexture((want and want.icon) or icon or Lex.ICON)
        col.icon:Show()
        if want or e then col.ezWhy = ShowReason(c, e, L.LEXICON_NO_MODEL_NONE, col.note, L.LEXICON_SHORT_NONE) end
        return
    end
    Lex.LoadModel(m, { want = want, c = c, e = e, icon = col.icon, note = col.note, texture = icon, key = Lex.ModelKey(want),
        log = {}, closed = function() col.ezFor = nil end, short = true, why = function(text) col.ezWhy = text end })
end
Lex.ColumnModel = ColumnModel        -- für die Prüfungen

function Lex.RenderCompare(key)
    local f, c = ui.cmp, cats[key]
    if not (f and c and c.compare) then return end
    local cols, _, ref = Lex.CompareColumns(key)
    f.ref:RefreshText()
    -- gefärbt wird gegen die Vergleichsgrundlage (basis: etwa die Schätzung deines Begleiters auf gleicher Grundlage
    -- wie die Tiere), gezeigt werden seine Werte
    -- gemessen ohne Schätzung: nicht färben (Ungleiches; zweites Review)
    local refStats = ref and (ref.basis or (not ref.measured and ref.stats)) or nil
    for i, col in ipairs(f.cols) do
        local d = cols[i]
        col:SetShown(d ~= nil)
        if d then
            -- neu laden nur bei neuem Eintrag bzw. anderem Begleiter (model.key), nicht bei jedem Zeichnen
            local modelKey = tostring(d.id) .. (d.ref and "r" or "") .. tostring(d.model and d.model.key or "")
            if col.ezFor ~= modelKey then
                col.ezFor = modelKey
                ColumnModel(col, d.model, d.entry and d.entry.icon or nil, c, d.entry)
            end
            col.name:SetText(d.name or ("#" .. tostring(d.id)))
            local text = StatText(d.stats, not d.ref and refStats or nil, c.compare.lower)
            -- rechte Spalte: die Schätzung, gegen die gefärbt wird, sichtbar dazu (Leitlinie 11)
            if d.ref and d.basis then text = text .. "\n" .. Core.Grey(L.LEXICON_CMP_BASIS) .. "\n" .. StatText(d.basis) end
            col.stats:SetText(text)
            col.drop.ezId = not d.ref and d.id or nil
            col.drop:SetShown(not d.ref)
        end
    end
    local src = c.compare.source
    if type(src) == "function" then local ok, t = pcall(src) src = ok and t or nil end
    f.source:SetText(type(src) == "string" and src or "")
end

-- Einträge eines Filters in ein Menü (Auswahlfeld oben oder Untermenü im Knopf „Filter“); changed() nach jeder Wahl
function Lex.FillFilter(root, key, f, changed)
    local Menu = Core.Menu
    local s = Lex.State(key)
    local function Done() s.offset = 0 if changed then changed() end end
    local function Get() local v = s.filter[f.key] if v == nil then return "" end return v end
    local function Set(v)
        if v == "" then v = nil end
        s.filter[f.key] = v
        Done()
    end
    if f.scroll and root.SetScrollMode then root:SetScrollMode(400) end
    -- Werte mit Zahl (Lex.Facets), ohne Treffer grau am Ende – wählbar bleiben sie
    local pairsList, empty = {}, {}
    local facets = Lex.Facets(key)
    for _, pair in ipairs(f.values(Lex.Entries(key)) or {}) do
        local label, n = Lex.FacetText(key, f, pair[1], pair[2], facets)
        local chosen = s.filter[f.key]
        local isChosen = chosen == pair[1] or (type(chosen) == "table" and chosen[pair[1]] == true)
        local item = { pair[1], label }
        if n > 0 or isChosen then pairsList[#pairsList + 1] = item else empty[#empty + 1] = item end
    end
    for _, item in ipairs(empty) do pairsList[#pairsList + 1] = item end
    local allText = L.LEXICON_FACET:format(f.all, facets.all[f.key] or 0)
    if f.multi then
        -- Mehrfachauswahl mit Haken (spec.filters[i].multi = true): jeder gewählte Wert muss passen
        Menu.Radio(root, allText, function() local v = s.filter[f.key] return (type(v) ~= "table" or next(v) == nil) and "" or "x" end,
            function() s.filter[f.key] = nil Done() end, "")
        for _, pair in ipairs(pairsList) do
            Menu.Toggle(root, pair[2], function() local v = s.filter[f.key] return type(v) == "table" and v[pair[1]] == true end,
                function(on)
                    local v = type(s.filter[f.key]) == "table" and s.filter[f.key] or {}
                    v[pair[1]] = on and true or nil
                    s.filter[f.key] = v
                    Done()
                end)
        end
        return
    end
    Menu.Radio(root, allText, Get, Set, "")
    for _, pair in ipairs(pairsList) do Menu.Radio(root, pair[2], Get, Set, pair[1]) end
end

-- Text eines Filters: „alle“, der gewählte Wert oder „Name: n“ (Mehrfachauswahl); ist ein gewählter Wert durch die übrigen
-- Filter leer geworden: „Wolf (0)“ (plain = true: ohne diesen Zusatz)
function Lex.FilterText(key, f, plain, listEmpty)
    local v = Lex.State(key).filter[f.key]
    if type(v) == "table" then
        local n = 0
        for _ in pairs(v) do n = n + 1 end
        if n == 0 then return f.all end
        return (f.chosen or "%s: %d"):format(f.label or f.all, n)
    end
    if v == nil then return f.all end
    local text = tostring(v)
    for _, pair in ipairs(f.values(Lex.Entries(key)) or {}) do if pair[1] == v then text = pair[2] break end end
    -- die Zahl des gewählten Werts ist die Länge der Liste: nur bei leerer Liste zählen (Review: nicht je Zeichnen)
    if not plain then
        if listEmpty == nil then listEmpty = #Lex.Filtered(key) == 0 end
        if listEmpty and ((Lex.Facets(key)[f.key] or {})[v] or 0) == 0 then return L.LEXICON_FACET:format(text, 0) end
    end
    return text
end

-- ein Auswahlfeld für einen Hauptfilter der gerade gezeigten Kategorie (dd.ezFilter setzt RenderNow)
function Lex.NewFilterDropdown(panel)
    local Menu = Core.Menu
    local dd
    -- Blizzards SetupMenu ruft den Aufbau sofort auf, noch bevor dd gesetzt ist (Fehler im Spiel vom 22.12.2026:
    -- „attempt to index upvalue 'dd'“) – darum dd and …
    dd = Menu.Dropdown(panel, FILTER_W, function(root)
        local key, f = Current(), dd and dd.ezFilter
        if not (key and f) then return end
        Lex.FillFilter(root, key, f, function() Render() dd:RefreshText() end)
    end, function()
        local key, f = Current(), dd and dd.ezFilter
        if not (key and f) then return "" end
        return Lex.FilterText(key, f, false, ui.listEmpty)
    end, { fixedText = true })
    return dd
end

-- Inhalt in das Seitenteil eines Gastfensters hängen (das andere Seitenteil schließt, der Inhalt ist nur einmal da)
local BuildBody
local function Mount(host)
    local shell = ui.shells[host]
    if not shell then return end
    if ui.host ~= host then
        local old = ui.host and ui.shells[ui.host]
        ui.host = host
        for _, dd in ipairs(ui.filters or {}) do dd.ezCat = nil end
        if ui.sort then ui.sort.ezCat = nil end
        ui.modelFor, ui.modelCat = nil, nil
        -- nur ein sichtbares anderes Seitenteil schließen: ein verdecktes (sein Fenster ist zu) bleibt gemerkt offen und
        -- holt sich den Inhalt bei seinem eigenen OnShow zurück (Review vom 22.12.2026)
        if old and old ~= shell and old:IsOpen() and old.IsVisible and old:IsVisible() then old:Close() end
        local st = Store()
        if st then st.host = host end            -- zuletzt genutztes Gastfenster (Lex.Open ohne Kategorie, auch nach /reload)
    end
    ui.panel, ui.tab = shell, ui.tabs[host]
    if not ui.body then BuildBody(shell) end
    if ui.body:GetParent() ~= shell then
        ui.body:SetParent(shell)
        ui.body:ClearAllPoints()
        ui.body:SetAllPoints(shell)
    end
    -- Inhalt über Blizzards innerem Kasten; der Kasten reicht bis unter die Filterreihen (je Seitenteil einmal)
    if shell.GetFrameLevel and ui.body.SetFrameLevel then ui.body:SetFrameLevel((shell:GetFrameLevel() or 1) + 5) end
    if not shell.ezInset and ui.anchor and Core.PanelInset then
        shell.ezInset = Core.PanelInset(shell, ui.anchor, nil, { gap = 6 }) or true
    end
    ui.body:Show()
    SyncSearch(Current())
end
Lex.Mount = Mount

local function BuildShell(host, frame)
    local h = Lex.HOSTS[host]
    if ui.shells[host] or not (h and frame) then return end
    local st = Store()
    local shell = Core.NewSidePanel(frame, {
        name = h.name, width = Lex.WIDTH, owner = Core.name, template = "ButtonFrameTemplate",
        gap = Lex.HostGap(h, frame),          -- Platz für die Seitenreiter am Fenster (wie ezGear; Blizzards breitere Spalte)
        store = st, key = h.open, open = false, arrow = false,
        onToggle = function(open)
            if open then Mount(host) Render() end
            if ui.tabs[host] then ui.tabs[host]:SetChecked(open) end
        end,
    })
    if not shell then return end
    shell.ezHost = host
    ui.shells[host] = shell
    local tab
    if h.blizzTabs then
        -- an Blizzards eigenem Reiter-Stapel des Fensters (Forever: Sammlungsfenster mit großen Seitenreitern rechts, nur
        -- die mit Inhalt sichtbar): unter Blizzards letztem sichtbaren Reiter, mit Blizzards Abstand (Spieltest vom
        -- 23.12.2026: „sehe den rest nicht“ – der Reiter lag im eigenen Stapel unter Blizzards erstem Reiter)
        tab = Core.CreateSideTab(frame)
        Lex.PlaceAfterBlizzTabs(tab, frame, h.blizzTabs)
    else
        tab = Core.CreateSideTab(frame, { key = h.tab, order = Lex.TAB_ORDER, anchor = frame, owner = Core.name })
    end
    tab.Icon:SetTexture(Lex.ICON)
    tab:SetScript("OnClick", function(self)
        Core.PlaySound("IG_MAINMENU_OPTION_CHECKBOX_ON")
        shell:Toggle()
        self:SetChecked(shell:IsOpen())
    end)
    tab:SetScript("OnEnter", Core.TipScript(L.LEXICON_TITLE, host == "book" and L.LEXICON_TIP or L.LEXICON_TIP_COLL))
    tab:SetChecked(shell:IsOpen())
    ui.tabs[host] = tab
    Core.PanelLook(shell, L.LEXICON_TITLE, { close = true, onClose = function() shell:Close() end })
    shell:HookScript("OnShow", function() Mount(host) Render() end)
    shell:HookScript("OnHide", function() if ui.panel == shell then Lex.ModelClosed() end end)
    local page = h.page and Core.Peek(frame, h.page)
    -- Zauberbuch, Seite „Talente“: Reiter und Feld weg (gemerkt bleibt „offen“), zurück im Zauberbuch wieder da
    if type(page) == "table" and page.HookScript then
        page:HookScript("OnShow", function()
            UpdateTab()
            if shell:IsOpen() and not shell:IsShown() then shell:Show() end
        end)
        page:HookScript("OnHide", function()
            UpdateTab()
            if shell:IsShown() then shell:Hide() end
        end)
    end
    if not ui.body then Mount(host) end
    if shell:IsShown() and frame.IsVisible and frame:IsVisible() then Mount(host) Render() end
    UpdateTab()
end

function BuildBody(shell)
    local panel = CreateFrame("Frame", "ezCoreLexiconBody", shell)
    panel:SetAllPoints(shell)
    ui.body = panel
    local top = -(Core.PANEL_TOP or 30) - 6
    local Menu = Core.Menu

    -- Kategorie: Auswahlfeld mit Pfeilen davor und dahinter (durchschaltbar)
    ui.catPrev = PageButton(panel, true, L.LEXICON_CAT_PREV, function() Step(-1) end)
    ui.catPrev:SetPoint("TOPLEFT", panel, "TOPLEFT", 10, top + 2)
    ui.cat = Menu.Dropdown(panel, 170, function(root)
        local function Get() return (Current()) end
        for _, key in ipairs(Lex.Categories()) do
            Menu.Radio(root, cats[key].title, Get, SetCategory, key)
        end
    end, function() local key = Current() return key and cats[key].title or "" end)
    ui.cat:SetPoint("LEFT", ui.catPrev, "RIGHT", 2, 0)
    ui.catNext = PageButton(panel, false, L.LEXICON_CAT_NEXT, function() Step(1) end)
    ui.catNext:SetPoint("LEFT", ui.cat, "RIGHT", 2, 0)
    local okSearch, search = pcall(CreateFrame, "EditBox", nil, panel, "SearchBoxTemplate")
    if okSearch and search then
        search:SetSize(160, 20)
        search:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -16, top)
        search:SetAutoFocus(false)
        local later = Core.Throttle(function()
            local key = Current()
            if key then Lex.State(key).offset = 0 end
            Render()
        end, 0.2, Core.name)
        search:HookScript("OnTextChanged", function(self)
            local key = Current()
            if key then Lex.State(key).search = self:GetText() or "" end
            later()
        end)
        ui.search = search
    end

    -- Hauptfilter der Kategorie (Lex.FILTERS Auswahlfelder in der ersten Reihe, ui.Place)
    ui.filters = {}
    for i = 1, Lex.FILTERS do
        local dd = Lex.NewFilterDropdown(panel)
        dd:SetPoint("TOPLEFT", panel, "TOPLEFT", 14 + (i - 1) * (FILTER_W + 10), top - 30)
        dd:Hide()
        ui.filters[i] = dd
    end
    -- Sortieren und Optionen (Haken), dritte Reihe
    ui.sort = Menu.Dropdown(panel, FILTER_W, function(root)
        local key = Current()
        local c = key and cats[key]
        if not (c and c.sorts) then return end
        local s = Lex.State(key)
        local function Get() return s.sort end
        local function Set(v) Lex.SetSort(key, v) Render() if ui.sort then ui.sort:RefreshText() end end
        for _, so in ipairs(c.sorts) do Menu.Radio(root, so.text, Get, Set, so.key) end
    end, function()
        local key = Current()
        local c = key and cats[key]
        for _, so in ipairs(c and c.sorts or {}) do
            if so.key == Lex.State(key).sort then return L.LEXICON_SORT:format(so.text) end
        end
        return L.LEXICON_SORT:format("")
    end, { fixedText = true })
    ui.sort:SetPoint("TOPLEFT", panel, "TOPLEFT", 14, top - 86)
    ui.sort:Hide()
    -- Knopf „Filter (n aktiv)“: je übrigem Filter ein Untermenü, dann die Optionen als Haken
    ui.options = Menu.Dropdown(panel, FILTER_W, function(root)
        local key = Current()
        local c = key and cats[key]
        if not c then return end
        local s = Lex.State(key)
        local _, more = Lex.SplitFilters(c)
        local function Changed() Render() if ui.options then ui.options:RefreshText() end end
        for _, f in ipairs(more) do
            local sub = Menu.Button(root, Lex.FilterText(key, f, false, ui.listEmpty))
            if sub then Lex.FillFilter(sub, key, f, Changed) end
        end
        if #more > 0 and c.options and #c.options > 0 then Menu.Divider(root) end
        for _, o in ipairs(c.options or {}) do
            local item = Menu.Toggle(root, o.text, function() return s.opt[o.key] == true end, function(v)
                s.opt[o.key], s.offset = v and true or false, 0
                Changed()
            end)
            if o.tip and Menu.Tip then pcall(Menu.Tip, item, o.text, o.tip) end
        end
    end, function()
        local key = Current()
        local n = key and Lex.ActiveMore(key) or 0
        return n > 0 and L.LEXICON_MORE_N:format(n) or L.LEXICON_MORE
    end, { fixedText = true })
    ui.options:Hide()
    ui.reset = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    ui.reset:SetSize(FILTER_W, 22)
    ui.reset:SetText(L.LEXICON_RESET)
    ui.reset:SetScript("OnClick", function()
        local key = Current()
        if not (key and Lex.ResetFilters(key)) then return end
        if ui.search and ui.search.SetText then ui.search:SetText("") end
        for _, dd in ipairs(ui.filters) do dd:RefreshText() end
        Render()
    end)
    ui.reset:SetScript("OnEnter", Core.TipScript(L.LEXICON_RESET, L.LEXICON_RESET_TIP))
    ui.reset:SetScript("OnLeave", GameTooltip_Hide)
    ui.reset:Hide()
    -- unsichtbarer Anker unter der letzten belegten Reihe: daran hängen Rahmen und Liste (ui.Place)
    ui.anchor = CreateFrame("Frame", nil, panel)
    ui.anchor:SetSize(FILTER_W, 22)
    ui.anchor:SetPoint("TOPLEFT", panel, "TOPLEFT", 14, top - 86)       -- bis zum ersten Zeichnen (ui.Place)
    -- Blizzards innerer Kasten gehört dem Seitenteil, nicht dem Inhalt: ausgerichtet in Mount (Core.PanelInset)

    -- Liste
    local listTop = top - 118
    ui.rows = {}
    for i = 1, Lex.ROWS_MAX do
        local row = CreateFrame("Button", nil, panel)
        row:SetSize(Lex.LIST_W, Lex.ROW_H)
        row:SetPoint("TOPLEFT", panel, "TOPLEFT", 12, listTop - (i - 1) * Lex.ROW_H)   -- ui.Place setzt neu
        row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
        row.sel = row:CreateTexture(nil, "BACKGROUND")
        row.sel:SetAllPoints()
        row.sel:SetColorTexture(1, 0.82, 0, 0.15)
        row.icon = row:CreateTexture(nil, "ARTWORK")
        row.icon:SetSize(16, 16)
        row.icon:SetPoint("LEFT", 2, 0)
        row.marks = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        row.marks:SetPoint("RIGHT", -2, 0)
        row.text = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        row.text:SetPoint("LEFT", row.icon, "RIGHT", 4, 0)
        row.text:SetPoint("RIGHT", row.marks, "LEFT", -2, 0)
        row.text:SetJustifyH("LEFT")
        row.text:SetWordWrap(false)
        row:SetScript("OnClick", function(self)
            if self.entry then Lex.State(self.cat).selected = self.entry.id Render() end
        end)
        row:SetScript("OnEnter", function(self)
            local c = self.cat and cats[self.cat]
            if not (self.entry and c and c.tip) then return end
            GameTooltip:SetOwner(self, "ANCHOR_LEFT")
            local ok, err = pcall(c.tip, self.entry, GameTooltip)
            if not ok then Core.Error(c.owner or Core.name, err, "Lexicon tip") end
            GameTooltip:Show()
        end)
        row:SetScript("OnLeave", GameTooltip_Hide)
        row:EnableMouseWheel(true)
        row:SetScript("OnMouseWheel", function(self, delta)
            local key = self.cat or Current()
            if not key then return end
            local s = Lex.State(key)
            s.offset = math.max(0, s.offset - delta * 3)
            Render()
        end)
        ui.rows[i] = row
    end
    ui.empty = panel:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    ui.empty:SetPoint("TOPLEFT", ui.rows[1], "TOPLEFT", 4, -4)       -- wandert mit der Liste (ui.Place)
    ui.empty:SetWidth(Lex.LIST_W - 8)
    ui.empty:SetJustifyH("LEFT")
    local function Page(delta)
        local key = Current()
        if not key then return end
        local s = Lex.State(key)
        s.offset = math.max(0, s.offset + delta * (ui.nRows or Lex.ROWS))
        Render()
    end
    ui.prev = PageButton(panel, true, L.LEXICON_PREV, function() Page(-1) end)
    ui.next = PageButton(panel, false, L.LEXICON_NEXT, function() Page(1) end)
    ui.prev:SetPoint("TOPLEFT", ui.rows[#ui.rows], "BOTTOMLEFT", 0, -4)
    ui.next:SetPoint("LEFT", ui.prev, "RIGHT", 4, 0)
    ui.page = panel:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    ui.page:SetPoint("LEFT", ui.next, "RIGHT", 6, 0)
    ui.status = panel:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    ui.status:SetPoint("TOPLEFT", ui.prev, "BOTTOMLEFT", 2, -4)
    ui.status:SetWidth(Lex.LIST_W)
    ui.status:SetJustifyH("LEFT")

    -- rechts: Titel, Modell, Infos, Knöpfe
    ui.title = panel:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    ui.title:SetPoint("TOPLEFT", panel, "TOPLEFT", Lex.LIST_W + 22, listTop)
    ui.title:SetPoint("RIGHT", panel, "RIGHT", -14, 0)
    ui.title:SetJustifyH("LEFT")
    -- Reihen über der Liste: erste Reihe die Hauptfilter (nMain) und „Sortieren“, zweite „Filter (n aktiv)“ und
    -- „Zurücksetzen“; die Liste beginnt darunter und bekommt den gesparten Platz (Spieltest vom 22.12.2026)
    function ui.Place(nMain, hasSort, hasMore)
        local placeKey = nMain .. (hasSort and "s" or "") .. (hasMore and "m" or "")
        if ui.placed == placeKey then return end
        ui.placed = placeKey
        local function RowY(n) return top - 30 - (n - 1) * 28 end
        local first = (nMain > 0 or hasSort) and 1 or 0
        local rows = first + 1                     -- „Zurücksetzen“ steht immer da
        ui.sort:ClearAllPoints()
        ui.sort:SetPoint("TOPLEFT", panel, "TOPLEFT", 14 + nMain * (FILTER_W + 10), RowY(1))
        ui.options:ClearAllPoints()
        ui.options:SetPoint("TOPLEFT", panel, "TOPLEFT", 14, RowY(rows))
        ui.reset:ClearAllPoints()
        if hasMore then ui.reset:SetPoint("LEFT", ui.options, "RIGHT", 10, 0)
        else ui.reset:SetPoint("TOPLEFT", panel, "TOPLEFT", 14, RowY(rows)) end
        ui.reset:Show()
        local last = RowY(rows)
        ui.anchor:ClearAllPoints()
        ui.anchor:SetPoint("TOPLEFT", panel, "TOPLEFT", 14, last)
        local y = last - 32
        -- jede Reihe über drei kostet eine Listenzeile, jede darunter bringt eine (Platz für Blättern und Stand)
        ui.nRows = math.max(1, math.min(Lex.ROWS_MAX, Lex.ROWS - (rows - 3)))
        for i, row in ipairs(ui.rows) do
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", panel, "TOPLEFT", 12, y - (i - 1) * Lex.ROW_H)
        end
        if ui.prev then
            ui.prev:ClearAllPoints()
            ui.prev:SetPoint("TOPLEFT", ui.rows[ui.nRows], "BOTTOMLEFT", 0, -4)
        end
        ui.title:ClearAllPoints()
        ui.title:SetPoint("TOPLEFT", panel, "TOPLEFT", Lex.LIST_W + 22, y)
        ui.title:SetPoint("RIGHT", panel, "RIGHT", -14, 0)
    end
    -- Blizzards DressUpModel (ein PlayerModel, dazu Anprobieren – Gegenstände zeigt Blizzards Sammlung so, Review vom
    -- 23.12.2026); ohne die Art das schlichte PlayerModel
    local okModel, model = pcall(CreateFrame, "DressUpModel", nil, panel)
    if not (okModel and model) then okModel, model = pcall(CreateFrame, "PlayerModel", nil, panel) end
    if okModel and model then
        model:SetPoint("TOPLEFT", ui.title, "BOTTOMLEFT", 0, -4)
        model:SetPoint("RIGHT", panel, "RIGHT", -14, 0)
        model:SetHeight(Lex.MODEL_H)
        model:EnableMouse(true)
        model.ezFacing = 0
        model:SetScript("OnMouseDown", function(self) self.ezDragX = GetCursorPosition() end)
        model:SetScript("OnMouseUp", function(self) self.ezDragX = nil end)
        model:SetScript("OnHide", function(self) self.ezDragX = nil end)
        if model.HookScript then
            -- Modell kam doch noch: Symbol und „Kein Modell“ weg
            pcall(model.HookScript, model, "OnModelLoaded", Lex.ModelLoaded)
        end
        model:SetScript("OnUpdate", function(self)
            if not self.ezDragX then return end
            -- außerhalb losgelassen: Ziehen beenden
            if type(IsMouseButtonDown) == "function" and not IsMouseButtonDown("LeftButton") then self.ezDragX = nil return end
            local x = GetCursorPosition()
            self.ezFacing = (self.ezFacing or 0) + (x - self.ezDragX) / 80
            self.ezDragX = x
            if self.SetFacing then self:SetFacing(self.ezFacing) end
        end)
        -- rechts neben dem Modell, außerhalb des Lexikons (Spieltest vom 22.12.2026: der Tooltip lag über den Filtern)
        model:SetScript("OnEnter", Core.TipScript(L.LEXICON_MODEL, L.LEXICON_MODEL_TIP, "ANCHOR_RIGHT"))
        model:SetScript("OnLeave", GameTooltip_Hide)
        ui.model = model
    end
    ui.icon = panel:CreateTexture(nil, "ARTWORK")
    ui.icon:SetSize(64, 64)
    ui.icon:SetPoint("TOP", ui.title, "BOTTOM", 0, -40)
    ui.icon:Hide()
    ui.noModel = panel:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    ui.noModel:SetPoint("TOP", ui.icon, "BOTTOM", 0, -4)
    ui.noModel:SetWidth(Lex.REASON_W)              -- lange Gründe brechen um
    ui.noModel:SetText(L.LEXICON_NO_MODEL)
    ui.noModel:Hide()
    -- Infos in einem eigenen Bereich mit Bildlauf über den Knöpfen (Spieltest vom 22.12.2026: der Text lief unter
    -- „Merken“ und „Auf Karte“); Blizzards Vorlage UIPanelScrollFrameTemplate, sonst ein schlichter Bildlauf per Mausrad
    local okScroll, scroll = pcall(CreateFrame, "ScrollFrame", nil, panel, "UIPanelScrollFrameTemplate")
    if not (okScroll and scroll) then scroll = CreateFrame("ScrollFrame", nil, panel) end
    scroll:SetPoint("TOPLEFT", ui.title, "BOTTOMLEFT", 0, -(Lex.MODEL_H + 10))
    scroll:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -32, 40)
    local child = CreateFrame("Frame", nil, scroll)
    child:SetSize(Lex.WIDTH - Lex.LIST_W - 60, 1)
    scroll:SetScrollChild(child)
    scroll:EnableMouseWheel(true)
    scroll:SetScript("OnMouseWheel", function(self, delta)
        local max = self.GetVerticalScrollRange and self:GetVerticalScrollRange() or 0
        local now = self.GetVerticalScroll and self:GetVerticalScroll() or 0
        self:SetVerticalScroll(math.max(0, math.min(max, now - delta * 30)))
    end)
    ui.detailScroll, ui.detailChild = scroll, child
    ui.detail = child:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    ui.detail:SetPoint("TOPLEFT", child, "TOPLEFT", 0, 0)
    ui.detail:SetWidth(Lex.WIDTH - Lex.LIST_W - 60)
    ui.detail:SetJustifyH("LEFT")
    ui.detail:SetJustifyV("TOP")
    ui.detail:SetSpacing(2)
    local function Button(text, tip, fn)
        local b = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
        b:SetSize(104, Lex.BTN_H)
        b:SetText(text)
        b:SetScript("OnClick", fn)
        -- Tooltip unter dem Knopf, nicht über den Infos (Spieltest vom 23.12.2026)
        b:SetScript("OnEnter", Core.TipScript(text, tip, "ANCHOR_BOTTOM"))
        b:SetScript("OnLeave", GameTooltip_Hide)
        return b
    end
    ui.markBtn = Button(L.LEXICON_MARK, L.LEXICON_MARK_TIP, function()
        local key = Current()
        local e = key and Selected(key)
        if e then Lex.Mark(key, e) end
    end)
    ui.favBtn = Button(L.LEXICON_FAV, L.LEXICON_FAV_TIP, function()
        local key = Current()
        local e = key and Selected(key)
        if e then Lex.ToggleFavorite(key, e.id) Lex.ForgetFacets(key) Render() end
    end)
    -- Vergleichen: Eintrag hinein/heraus, Ansicht mit allen nebeneinander
    ui.cmpBtn = Button(L.LEXICON_CMP_ADD, L.LEXICON_CMP_ADD_TIP, function()
        local key = Current()
        local e = key and Selected(key)
        if not e then return end
        local ok, why = Lex.ToggleCompare(key, e.id)
        if ok == nil and why == "full" then Core.Print(cats[key].owner or Core.name, L.LEXICON_CMP_FULL:format(Lex.COMPARE_MAX)) end
        Render()
    end)
    ui.viewBtn = Button(L.LEXICON_CMP_VIEW:format(0), L.LEXICON_CMP_VIEW_TIP, function()
        if ui.cmp then ui.cmp:SetShown(not ui.cmp:IsShown()) end
        Render()
    end)
    ui.buttonRow = { ui.viewBtn, ui.cmpBtn, ui.favBtn, ui.markBtn }
    panel:HookScript("OnSizeChanged", function() Lex.LayoutButtons() end)
    Lex.LayoutButtons()
    Lex.BuildCompare(panel, top, Button)
end

-- Knopfleiste unten wie in Blizzards ButtonFrameTemplate (AddonList: SharedButtonSmallTemplate, 22 hoch, 4 vom Rand
-- unten und an den Seiten, Knöpfe ohne Lücke): die gezeigten Knöpfe teilen sich die ganze Breite des Seitenteils,
-- bei jeder Breite innerhalb des Rahmens (Spieltest vom 23.12.2026: „Auf Karte“ ragte über den Rand).
Lex.BTN_H, Lex.BTN_INSET = 22, 4
-- → Breite je Knopf bei Seitenbreite w und n gezeigten Knöpfen (abgerundet, nie unter 1)
function Lex.ButtonWidth(w, n)
    if not (tonumber(w) and tonumber(n)) or n < 1 then return nil end
    return math.max(1, math.floor((w - 2 * Lex.BTN_INSET) / n))
end

function Lex.LayoutButtons()
    local row, panel = ui.buttonRow, ui.body
    if not (row and panel) then return end
    local shown = {}
    for _, b in ipairs(row) do if b:IsShown() then shown[#shown + 1] = b end end
    local w = panel.GetWidth and panel:GetWidth() or 0
    if not w or w <= 0 then w = Lex.WIDTH end
    local bw = Lex.ButtonWidth(w, #shown)
    if not bw then return end
    for i, b in ipairs(shown) do
        b:ClearAllPoints()
        b:SetSize(bw, Lex.BTN_H)
        if i == 1 then b:SetPoint("BOTTOMLEFT", panel, "BOTTOMLEFT", Lex.BTN_INSET, Lex.BTN_INSET)
        else b:SetPoint("LEFT", shown[i - 1], "RIGHT", 0, 0) end
    end
end

-- Fundort auf Blizzards Weltkarte samt Wegpunkt (Core.Where) → true | false
function Lex.Mark(key, e)
    local c = cats[key]
    local place = c and c.place and e and c.place(e) or nil
    if not (place and place.map and place.x and place.y) then
        Core.Print(Core.name, L.LEXICON_NOPLACE)
        return false
    end
    if Core.Where and Core.Where.Show then
        return Core.Where.Show({ name = place.name or e.name, map = place.map, x = place.x, y = place.y }, { waypoint = true }) == true
    end
    return false
end

local function TryBuild()
    for _, host in ipairs(Lex.HOST_ORDER) do
        local frame = rawget(_G, Lex.HOSTS[host].frame)
        if frame and not ui.shells[host] and #Lex.Categories(host) > 0 then BuildShell(host, frame) end
    end
    UpdateTab()
end
Lex.TryBuild = TryBuild

function Lex.Add(key, spec)
    if type(key) ~= "string" or type(spec) ~= "table" then return false end
    if not cats[key] then order[#order + 1] = key end
    -- der gemeinsame Haken, hinter den eigenen der Kategorie (spec.options selbst bleibt unverändert)
    if (spec.items or spec.confirmed or spec.internal) and not spec.strict and not spec.ezHidden then
        local options = {}
        for _, o in ipairs(spec.options or {}) do options[#options + 1] = o end
        options[#options + 1] = { key = Lex.HIDDEN, text = L.LEXICON_OPT_HIDDEN, tip = L.LEXICON_OPT_HIDDEN_TIP, default = false }
        spec.options, spec.ezHidden = options, true
    end
    if spec.model and spec.modelRule ~= false and not spec.ezNoModel then
        local options = {}
        for _, o in ipairs(spec.options or {}) do options[#options + 1] = o end
        options[#options + 1] = { key = Lex.NOMODEL, text = L.LEXICON_OPT_NOMODEL, tip = L.LEXICON_OPT_NOMODEL_TIP, default = false }
        spec.options, spec.ezNoModel = options, true
    end
    cats[key] = spec
    cache[key] = nil
    Sorted()
    if Core.WhenAddOnLoaded then Core.WhenAddOnLoaded(Lex.HOSTS[HostOf(spec)].addon, TryBuild, Core.name) end
    return true
end

-- Antwort zu einer Kreatur kam nach dem letzten Versuch: beim nächsten Ansehen neu, wieder in der Liste
Core.Listen("NPC_INFO_CHANGED", function(id)
    local key = "c" .. tostring(id)
    if sessionFail[key] == "silent" then Lex.MarkModel(key, nil) end
end, Core.name)

-- der Server liefert einen bisher abgelehnten Gegenstand doch: Liste und Vermerk neu
Core.Listen("SERVER_ITEMS_CHANGED", function() Lex.ForgetFacets() Lex.Refresh() end, Core.name)

-- Sichtbarkeit einer Kategorie geändert (Schalter eines Moduls): Seitenreiter, Feld und Auswahl neu
function Lex.Update()
    TryBuild()
    if ui.panel and ui.panel:IsShown() then Render() end
end

-- → true | false, Grund ("combat": Kampf, Core.OpenPanel hat schon den Hinweis gezeigt; "self": das Zauberbuch öffnet
-- der Spieler selbst, der Hinweis mit dem Weg ist gezeigt; "none": keine Kategorie zu sehen)
function Lex.Open(key)
    local st = Store()
    if not key then
        -- ohne Kategorie: die zuletzt gewählte (im zuletzt genutzten Gastfenster), sonst die erste
        local host = ui.host or (st and Lex.HOSTS[st.host] and st.host) or "book"
        local want = st and st[Lex.HOSTS[host].cat]
        if want and cats[want] and Allowed(want) and HostOf(cats[want]) == host then key = want end
        key = key or Lex.Categories(host)[1] or Lex.Categories("all")[1]
        if not key then return false, "none" end
    end
    if not (cats[key] and Allowed(key)) then return false, "none" end
    local host = HostOf(cats[key])
    local h = Lex.HOSTS[host]
    local frame = rawget(_G, h.frame)
    local shown = frame and frame.IsShown and frame:IsShown() and (host ~= "book" or BookShown())
    if not shown then
        if host == "book" then
            -- Das Zauberbuch öffnet der Spieler selbst: aus Addon-Code geöffnet, laufen Blizzards Aktionsleisten im Kampf
            -- verunreinigt (Kern/Panels.lua, „leiste weg“). Gemerkt wird die Kategorie, sie geht mit dem Zauberbuch auf.
            if st then st[h.cat], st[h.open] = key, true end
            local hint = Core.Panels and Core.Panels.SelfHint and Core.Panels.SelfHint(h.panel)
            if hint then Core.Print(cats[key].owner or Core.name, hint) end
            return false, "self"
        end
        -- die Sammlungen öffnet ezCore über Blizzards eigene Funktion (Core.OpenPanel: nicht im Kampf, mit Hinweis)
        local ok, why = false, "missing"
        if Core.OpenPanel then ok, why = Core.OpenPanel(h.panel) end
        if not ok then return false, why end
        frame = rawget(_G, h.frame)
    end
    if st then st[h.cat] = key end
    TryBuild()
    local shell = ui.shells[host]
    if not shell then
        if st then st[h.open] = true end        -- geht beim Aufbau auf
        return false
    end
    shell:Open()
    Mount(host)
    SyncSearch(Current())
    Render()
    return true
end

function Lex.IsOpen(host)
    local shell = host and ui.shells[host] or ui.panel
    return shell ~= nil and shell:IsShown() and (not host or ui.host == host)
end
function Lex.Current() return (Current()) end

-- Umschalt: Infos ausführlich bzw. wieder kurz (wie der Tooltip)
Core.RegisterEvent(Core.name, "MODIFIER_STATE_CHANGED", function(_, key)
    if (key == "LSHIFT" or key == "RSHIFT") and ui.panel and ui.panel:IsShown() then Render() end
end)
