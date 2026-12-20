local ADDON, ns = ...
local Core = ezCore

--[[
    Tooltip:
      * Zeile „+12 % für Verstärkung“ (grün; schlechtere rot) über ezCores Tooltip-Pipeline, gleich unter dem
        Item-Wissen von ezBag (Reihenfolge 20 → ezGear 25). Gilt überall, wo Blizzard einen Gegenstands-Tooltip zeigt –
        Tasche, Händler, Questbelohnung, Beute, Rezept-Ergebnis. Bei Ausrüstung sagt die Zeile immer, wie es steht
        (Leitlinie 3): besser (mit dem grünen Pfeil wie am Platz), schlechter (rot), keine zählenden Werte, Werte
        werden gelesen – und wenn Pawn die Pfeile übernimmt, dass er es tut. „Nicht tragbar“ schreibt ezGear NICHT in
        den Tooltip: Blizzard zeigt dort schon rot die Rüstungsart (Spieltest 14.11.2026). Fehlt nur die Stufe, steht seit
        dem 24.11.2026 der Vergleich mit „– ab Stufe N“ da (Nutzer: „ezgear zeigt pfeil nicht mehr weil das lvl höher ist
        als meins? blöd“); nennt ezCores Item-Wissen im selben Tooltip schon „Tragbar ab Stufe: 40 …“, bleibt nur der
        Vergleich (ezGear fragt Core.Tooltip.Shows; GEAR-01: je Fall höchstens eine Zeile zur Tragbarkeit). Der Stand
        selbst (Score.Verdict, Score.Describe) bleibt für Pfeile, /ezg status und die Schnittstelle. Seit dem Spieltest
        vom 15.12.2026 heißt ein solcher Vergleich nie „für dich“, sondern „+12 % sobald tragbar (Schutz)“; fehlen mehr
        Stufen, als „Gelber Pfeil: Stufen voraus“ zählt (Score.Ahead, ab Werk 5), steht grau „Kein Vergleich – mehr als 5
        Stufen voraus“ (Stand „far“, mit Umschalt die Einstellung dazu).
        Trägt der Knopf das Gold-Symbol, erklärt eine Zeile es; ebenso das Zeichen „Verzauberung fehlt“ an einem
        Platz des Charakterfensters (Character.lua).
        Mit gedrückter Umschalt-Taste steht unter der Vergleichszeile grau, woher die Gewichtung stammt
        (Regel „Datenquellen“: jede Angabe nennt ihre Quelle; Weights.Source – derselbe Text wie in /ezg status);
        nennt die Zeile einen Weg („erst … lernen“), steht darunter, woher Stufe, Lehrer und Ort stammen.
        Beim Drücken und Loslassen zeichnet der Tooltip neu (RefreshData, wie ezLoot) – auch das Fenster eines
        im Chat angeklickten Links (ItemRefTooltip).
        Darunter (Schalter tooltipEffect, 25.11.2026) „Für dich: Gesundheit −4,6 %, erlittener Schaden je Kampf −4,7 %, …“ – was
        der Tausch beim Spieler ausmacht, aus Werten des Clients; mit Umschalt auch, wie viel das Teil allein ausmacht. Seit dem
        29.11.2026 ist die Prozentzahl die gewichtete Summe dieser Zeile (Value.lua); mit Umschalt steht die Gewichtung darunter.
        Seit Paket 10 (30.11.2026) darunter „Setbonus: Name (3) kommt dazu“ und „Verzauberung geht verloren: …“ bzw.
        „Verzauberung kommt mit: …“ (Score.ExtrasText) – auch ohne die Zeile „Für dich“, denn sie stecken in der Zahl.
        Seit Paket 11 (01.12.2026) „Waffenfertigkeit Schwerter 1/110: bis geübt etwa 22,8 Prozentpunkte mehr Fehlschläge“ –
        die Zahl rechnet mit geübter Fertigkeit (Nutzer: „Geübt zählen (Empfohlen)“).
      * Zeile „Für Twinks: ↑ Mira +18 %“ (Alts.lua, Schalter tooltipAlts; Nutzer am 24.11.2026): wem ein Gegenstand, den du
        weitergeben kannst, etwas bringt. Diese Namen fehlen dann in der Zeile „Twinks“ des Item-Wissens (wer ihn tragen
        kann). Laden die Daten seiner Ausrüstung noch, zeichnet der Tooltip neu, sobald sie da sind.
      * Rezept-Ergebnis im Berufefenster (Idee von Forever Tweaks, hier selbst gebaut): Blizzards Vergleichs-Tooltips mit der angelegten
        Ausrüstung erscheinen von selbst, ohne Umschalt-Taste. Blizzard setzt den Tooltip dort jedes Bild neu
        (SetRecipeResultItem im OnUpdate); ezGear zeigt den Vergleich nur einmal je Gegenstand.
      * Breite (Spielbefund vom 03.12.2026 „ausrüstungen ist zu breit“; Entscheidung des Nutzers vom 03.12.2026 „Ja,
        zentral in ezCore“): jede Zeile geht über Core.Tooltip.Line – länger als Core.TIP_LINE_CHARS bricht sie um,
        kürzere bleiben einzeilig. Vorher brach die Hauptzeile mit Umschalt nur mit Gegenstück oder Rüstungsart um; mit
        dem Weg („– erst … lernen (Waffenmeister in …)“) machte sie den Tooltip breiter als Blizzards Zeilen.
        Farben über ezCores Rollen (design-system 2.7): grün good, Gold normal, rot bad, orange orange, grau hint.
]]

local Tip = {}
ns.Tooltip = Tip

-- Farbe einer Rolle als { r, g, b, role = Rolle }: gezeichnet wird über die Rolle (Core.Tooltip.Line), r, g, b geben
-- Tip.Line und Tip.WeaponLine weiter (Prüfungen, gelber Pfeil)
local function Tone(role)
    local r, g, b = 1, 1, 1
    if type(Core.RoleRGB) == "function" then r, g, b = Core.RoleRGB(role) end
    return { r, g, b, role = role }
end

local GREEN = Tone("good")
local GOLD = Tone("normal")      -- Blizzards Gold (NORMAL_FONT_COLOR)
local YELLOW = GOLD              -- „besser, sobald gelernt“ bzw. „… sobald die Stufe reicht“ (Score.LATER), wie der gelbe Pfeil (Marks.LEARN_COLOR)
local RED = Tone("bad")
local GREY = Tone("hint")        -- Quellen und Hinweise in ezCores Grau (Core.GREY)

-- Stände, die Blizzards Tooltip schon selbst rot nennt (Rüstungs- bzw. Waffenart, Klassen) – dazu schreibt ezGear keine
-- eigene Zeile.
local SAID_BY_BLIZZARD = { unusable = true }

-- Sagt Blizzards Tooltip diesen Stand schon?
function Tip.SaidByBlizzard(kind)
    return SAID_BY_BLIZZARD[kind] == true
end

-- Stand → Aussage, die ezCores Item-Wissen im selben Tooltip zeigen kann (Core.Tooltip.ClaimLine, FP-06):
-- "level" = „Tragbar ab Stufe“, "class" = „Nicht für deine Klasse“.
local SAID_BY_KNOWLEDGE = { level = "level", unusable = "class" }

-- Sagt das Item-Wissen diesen Stand im selben Tooltip schon (GEAR-01)? Nennt es die Stufe („Tragbar ab Stufe: 40 (Kette
-- erst ab Stufe 40)“), spricht ezGear nur über den Vergleich (Empfehlung „das Item-Wissen behält die Aussage“). Ohne
-- Item-Wissen-Zeile (Abschnitt aus, Schalter aus, ezCore ohne Core.Tooltip.Shows) → false, dann bleibt ezGears Zusatz.
function Tip.SaidByKnowledge(kind, link)
    local what = SAID_BY_KNOWLEDGE[kind]
    local tooltip = Core.Tooltip
    if not what or type(link) ~= "string" or not (tooltip and type(tooltip.Shows) == "function") then return false end
    local ok, shows = pcall(tooltip.Shows, Core.ItemID(link), what, link)
    return ok and shows == true
end

-- Kurz oder ausführlich (Entscheidung des Nutzers vom 01.12.2026; ezCore.Tooltip.Detail: Umschalt oder Schalter
-- „Tooltip immer ausführlich“). Mit tooltip zeichnet ezCore ihn beim Drücken der Umschalt-Taste neu.
function Tip.Detail(tooltip)
    local T = Core.Tooltip
    if type(T.Detail) == "function" then return T.Detail(tooltip) == true end
    return ns.Plain(ns.Call(IsShiftKeyDown)) == true
end

-- Tip.Line(link, short) → Text, Farbe, Stand (Score.Verdict), info, Weg oder nil (kein Ausrüstungsgegenstand, angelegt,
-- oder Blizzard bzw. das Item-Wissen sagt es schon). short = true: „+12 % für dich (Schutz)“; was noch fehlt („erst
-- Zweihandäxte lernen (Waffenmeister)“) kommt dann als fünfter Wert für eine eigene Zeile.
function Tip.Line(link, short)
    local info = ns.Score.Compare(link)
    local text, _, kind = ns.Score.Describe(info, nil, short)
    if not text or Tip.SaidByBlizzard(kind) then return nil end
    -- Die Stufe fehlt noch (Mindeststufe des Gegenstands, Platte ab 40): Nennt das Item-Wissen im selben Tooltip
    -- „Tragbar ab Stufe: 40 …“, bleibt der Vergleich ohne die Stufe (GEAR-01: je Fall höchstens eine Zeile zur
    -- Tragbarkeit); was beim Waffenmeister zu lernen ist, steht weiter da
    local withoutLevel = info and (info.usableFrom or ns.Score.LearnByLevel(info)) and Tip.SaidByKnowledge("level", link)
    if withoutLevel then
        text = ns.Score.Describe(info, true, short)
    end
    -- zu weit voraus (Stand „far“, Spieltest 15.12.2026): grau „Kein Vergleich – mehr als 5 Stufen voraus“, ohne Weg
    local way = short and kind ~= "pending" and kind ~= "far" and info and (info.learn or info.usableFrom)
        and ns.Score.WayText(info, withoutLevel) or nil
    -- „−8 %“ steht immer (Einstellungs-Prüfung 19.11.2026, Nr. 42): sonst wüsste man nicht, ob das Teil schlechter
    -- ist oder gar nicht bewertet wurde
    local color = GREY
    if kind == "better" then
        color = GREEN
        text = ns.Marks.ArrowIcon() .. " " .. text   -- derselbe Pfeil wie am Platz
    elseif ns.Score.LATER[kind] then
        -- „+18 % für Schaden – erst Schwerter lernen (Waffenmeister)“, „+12 % für Schaden – ab Stufe 24“, mit dem
        -- gelben Pfeil wie am Platz
        color = YELLOW
        text = ns.Marks.LearnIcon() .. " " .. text
    elseif kind == "worse" then
        color = RED
    end
    return text, color, kind, info, way
end

-- Stände, deren Aussage aus der Gewichtung kommt – nur dort nennt die Umschalt-Zeile deren Quelle.
local WEIGHTED = { better = true, learn = true, level = true, worse = true, same = true, nostats = true, armor = true }

-- Tip.SourceLine(kind) → „Quelle der Gewichtung: …“ (Weights.Source) – nur mit gedrückter Umschalt-Taste und nur
-- bei einem Stand, der aus der Gewichtung kommt; sonst nil
function Tip.SourceLine(kind)
    if not WEIGHTED[kind] then return nil end
    if not Tip.Detail() then return nil end
    local _, text = ns.Weights.Source()
    return text
end

-- Tip.WaySourceLine(link) → woher der Weg „erst … lernen“ stammt (Leitlinie 11) – nur mit gedrückter Umschalt-Taste
-- und nur, wenn der Vergleich einen Weg nennt: Stufe laut Client-Tabellen, Lehrer und Ort aus deinem Lehrerfenster
-- (Entdecker-Datenbank), aus Beiträgen anderer Spieler (way.shared, seit 25.11.2026) oder nach der Classic-Regel (Waffen beim Waffenmeister, Rüstung beim Klassenlehrer); sonst nil
function Tip.WaySourceLine(link)
    if not Tip.Detail() then return nil end
    local info = ns.Score.Compare(link)
    local way = info and info.learn
    if type(way) ~= "table" then return nil end
    if type(way.shared) == "string" then
        -- selbst gesehen, nur der Ort aus Beiträgen | Lehrer und Ort aus Beiträgen | nur der Lehrer (Ort unbekannt)
        local text = way.seen and ns.L.TIP_WAY_SOURCE_SHIP_PLACE
            or way.place and ns.L.TIP_WAY_SOURCE_SHIP or ns.L.TIP_WAY_SOURCE_SHIP_NOPLACE
        return text:format(way.shared)
    end
    if way.seen then return ns.L.TIP_WAY_SOURCE_SEEN end
    if way.trainer then return ns.L.TIP_WAY_SOURCE_RULE end
    return ns.L.TIP_WAY_SOURCE
end

-- Waffe zur Spielweise (Paket ezgear/talent-empfehlung; Weights.WeaponFit): grün „passt“, orange „nutzt …“ – nur mit
-- ezTalents Werten unter „Automatisch“. → Text, Farbe | nil
local ORANGE = Tone("orange")    -- wie der Teil „… nutzt …“ in der kurzen Wirkungszeile
function Tip.WeaponLine(link)
    local fit, want, name, shield = ns.Weights.WeaponFit(link)
    if not fit then return nil end
    name = tostring(name or ns.L.WEIGHTS_TALENT_NAME)
    if fit == "match" then return (shield and ns.L.TIP_SHIELD_MATCH or ns.L.TIP_WEAPON_MATCH):format(name), GREEN end
    return ns.L.TIP_WEAPON_OTHER:format(name, tostring(want)), ORANGE
end

-- Kurze Form für die Wirkungszeile ohne Umschalt, nur wenn die Waffe nicht passt: „Schutz nutzt einen Schild“ (die
-- Quelle ezTalent nennt die Zeile mit Umschalt) → Text | nil
function Tip.WeaponBrief(link)
    local fit, want, name = ns.Weights.WeaponFit(link)
    if fit ~= "other" then return nil end
    name = ns.Weights.Short(tostring(name or ns.L.WEIGHTS_TALENT_NAME))
    return ns.L.BRIEF_WEAPON_OTHER:format(name, tostring(want))
end

-- Wem der Gegenstand etwas bringt (Alts.lua) → Zeile oder nil, laden noch Daten?
function Tip.AltsLine(link, data)
    local hits, pending = ns.Alts.For(link, ns.Stats.Facts(link), data)
    return hits and ns.Alts.Text(hits), pending
end

-- Hinweis, wenn ein fremdes Addon (Pawn) Pfeile oder Vergleich übernimmt – sonst wüsste niemand, warum sie fehlen.
function Tip.HeldLines(link)
    local lines = {}
    local tipBy = ns.HeldBackBy("tooltip")     -- die Zeile ist fest (Nr. 41), nur Pawn hält sie zurück
    local arrowsBy = ns.Enabled("bagArrows") and ns.HeldBackBy("bagArrows")
    if not (tipBy or arrowsBy) or not ns.Score.Compare(link) then return lines end
    if tipBy then
        lines[#lines + 1] = ns.L.TIP_HELD_COMPARE:format(tipBy)
    elseif arrowsBy then
        lines[#lines + 1] = ns.L.TIP_HELD_ARROWS:format(arrowsBy)
    end
    return lines
end

-- Zeile zum Gold-Symbol, wenn der Knopf unter dem Tooltip es trägt (Questbelohnung, Knöpfe anderer Module). Sie nennt
-- die Quelle des Werts (Leitlinie 11; P3-uebergreifend-06): entschied ezCores gesicherter Auktionswert, steht dessen
-- Quelle da (Core.Prices.WorthSource: „laut deinen Erfassungen, an n Tagen gesehen, zuletzt vor …“), sonst der
-- Händlerpreis.
function Tip.ValueLine(tooltip)
    local owner = tooltip and tooltip.GetOwner and ns.Call(tooltip.GetOwner, tooltip)
    if type(owner) ~= "table" or not ns.Marks.ValueShown(owner) then return nil end
    local info = ns.Marks.ValueInfo and ns.Marks.ValueInfo(owner)
    local P = Core.Prices
    if type(info) == "table" and info.source == "auction" and type(P) == "table" and type(P.WorthSource) == "function" then
        local source = ns.Call(P.WorthSource, info.worth)
        if type(source) == "string" and source ~= "" then
            return ns.Marks.CoinIcon() .. " " .. ns.L.TIP_VALUE_AUCTION:format(source)
        end
    end
    return ns.Marks.CoinIcon() .. " " .. ns.L.TIP_VALUE
end

-- Zeile zum Zeichen „Verzauberung fehlt“, wenn der Platz-Knopf unter dem Tooltip es trägt (Charakterfenster)
function Tip.EnchantLine(tooltip)
    local owner = tooltip and tooltip.GetOwner and ns.Call(tooltip.GetOwner, tooltip)
    local char = ns.Character
    if type(owner) ~= "table" or not (char and char.EnchantShown and char.EnchantShown(owner)) then return nil end
    return ns.L.TIP_ENCHANT_MISSING
end

-- Zeile unter „Verzauberung fehlt“: wer den Platz verzaubern kann (P4-ezGear-02) – „du“ bzw. die Namen deiner Twinks
-- (höchstens Tip.ENCHANTERS_SHOWN, der Rest über Core.More), mit der Zahl der passenden Rezepte und der Quelle (Leitlinie
-- 11: Rezepte laut Client-Tabellen, wer sie kennt laut deinen Berufsfenstern); kennt keiner eines, sagt die Zeile das.
-- Kein neues Fenster. → Text oder nil (kein Zeichen am Platz, Tabelle fehlt)
Tip.ENCHANTERS_SHOWN = 3
function Tip.EnchanterLine(tooltip)
    local owner = tooltip and tooltip.GetOwner and ns.Call(tooltip.GetOwner, tooltip)
    local char = ns.Character
    if type(owner) ~= "table" or not (char and char.EnchantShown and char.EnchantShown(owner) and char.Enchanters) then
        return nil
    end
    local slot = ns.Call(owner.GetID, owner)
    local link = type(slot) == "number" and ns.Plain(ns.Call(GetInventoryItemLink, "player", slot)) or nil
    local info = link and char.Enchanters(link)
    if type(info) ~= "table" then return nil end
    local L = ns.L
    local recipes = Core.Plural(info.recipes, L.TIP_ENCHANT_RECIPES_ONE, L.TIP_ENCHANT_RECIPES_MANY)
    if #info.keys == 0 then return L.TIP_ENCHANT_NOBODY:format(recipes) end
    local names = {}
    for i = 1, math.min(#info.keys, Tip.ENCHANTERS_SHOWN) do
        local key = info.keys[i]
        names[i] = key == Core.charKey and L.TIP_ENCHANT_YOU or Core.CharName(Core.Char(key), key)
    end
    local text = table.concat(names, ", ")
    if #info.keys > Tip.ENCHANTERS_SHOWN then text = text .. " " .. Core.More(#info.keys - Tip.ENCHANTERS_SHOWN, true) end
    return L.TIP_ENCHANT_WHO:format(text, recipes)
end

-- Zeigt ein Tooltip gerade eine Vergleichszeile aus der Gewichtung? Dann zeichnet ein Wechsel der Umschalt-Taste
-- ihn neu (Tip.OnModifier). Je Tooltip gemerkt – der Abschnitt läuft für GameTooltip und für ItemRefTooltip (das
-- Fenster eines im Chat angeklickten Links; dort ließe sich die Quelle sonst nie einblenden, weil ein Umschalt-Klick
-- auf einen Link ihn einfügt statt das Fenster zu öffnen). Geleert, sobald der Tooltip geleert oder versteckt wird.
local weightedShown = {}     -- [Tooltip] = true
local watched = {}           -- [Tooltip] = true: OnHide und OnTooltipCleared sind angehängt
local altsOpen = {}          -- [Tooltip] = true: Daten für die Zeile „Für Twinks“ laden noch

local function Forget(tooltip) weightedShown[tooltip], altsOpen[tooltip] = nil, nil end

-- Eine Zeile über ezCores Breiten-Helfer (Spielbefund 03.12.2026): Farbe aus der Rolle (Tone), länger als
-- Core.TIP_LINE_CHARS → umbrochen, sonst einzeilig. Eine eigene Farbe ohne Rolle bricht nach derselben Grenze um.
local function Draw(tooltip, text, tone)
    local role = type(tone) == "table" and tone.role or nil
    if role then return Core.Tooltip.Line(tooltip, text, role) end
    local rgb = type(tone) == "table" and tone or GREY
    local long = (Core.Tooltip.Chars(text) or 0) > (Core.TIP_LINE_CHARS or 56)
    tooltip:AddLine(text, rgb[1], rgb[2], rgb[3], long)
end

-- Einmal je Tooltip: leeren, wenn er versteckt wird oder etwas anderes zeigt (Einheit, Zauber – dann läuft der
-- Abschnitt unten nicht). Nur HookScript (Leitlinie 5); kennt der Tooltip ein Skript nicht, bleibt das folgenlos.
local function Watch(tooltip)
    if watched[tooltip] then return end
    watched[tooltip] = true
    if type(tooltip.HookScript) ~= "function" then return end
    pcall(tooltip.HookScript, tooltip, "OnHide", Forget)
    pcall(tooltip.HookScript, tooltip, "OnTooltipCleared", Forget)
end

Core.Tooltip.AddItemSection("ezGear.upgrade", 25, function(tooltip, _, data)
    weightedShown[tooltip], altsOpen[tooltip] = nil, nil
    local link = Core.Tooltip.ItemLink(tooltip, data)
    if not link then return end
    -- Abstand (Spielbefund 18.11.2026 „auch hier fehlender abstand“, S-1811-Tooltipabstand): erst sammeln, dann vor
    -- der ersten Zeile ezCores einer Trenner (Core.Tooltip.Gap) – eine Leerzeile, nur wenn der Abschnitt schreibt
    -- Umbruch entscheidet die Länge (Draw, Tooltip-Breite 03.12.2026), nicht mehr jede Zeile selbst
    local out = {}
    local function Add(text, tone) out[#out + 1] = { text, tone } end
    -- Kurz oder ausführlich (Entscheidung des Nutzers vom 01.12.2026, „Kurz, je Modul 1 Zeile“): ohne Umschalt der
    -- Vergleich, was noch fehlt, und eine Zeile mit den größten Wirkungen; alles Weitere meldet ezCore mit der
    -- Hinweiszeile „Umschalt: Einzelheiten“ (Core.Tooltip.More)
    -- ohne tooltip: nur fragen; angemeldet (Neuzeichnen beim Drücken) wird er unten, wenn er Zeilen aus der Gewichtung
    -- oder „Für Twinks“ zeigt – sonst zeichnete jede Umschalt-Taste auch Tooltips ohne ezGear-Zeile neu
    local detail = Tip.Detail()
    local held = false
    local weaponDone = false
    if ns.Active("tooltip") and not detail then
        local text, color, kind, info, way = Tip.Line(link, true)
        if text then
            Add(text, color)
            if way then Add("   " .. way, color) end
            -- zu weit voraus: mit Umschalt steht, welche Einstellung die Vorausschau bestimmt (Leitlinie 3)
            if kind == "far" then
                held = true
                Tip.Detail(tooltip)
            end
            local parts = {}
            local brief = WEIGHTED[kind] and ns.Enabled("tooltipEffect") and ns.Score.EffectBrief(link, info)
            if brief then parts[1] = brief end
            if WEIGHTED[kind] then
                for _, tag in ipairs(ns.Score.ExtrasBrief(info)) do parts[#parts + 1] = tag end
            end
            -- Waffe passt nicht zur Spielweise: gehört in dieselbe Zeile, orange
            local weapon = Tip.WeaponBrief(link)
            if weapon then
                parts[#parts + 1] = Core.Style.ColorText("orange", weapon)
                weaponDone = true
                held = true      -- die ganze Zeile mit Quelle („… (ezTalent)“) steht mit Umschalt da
            end
            -- schlechter, obwohl ein gezählter Wert steigt: ohne Wirkungszeile die kurze Gegenüberstellung
            if not brief then
                local trade = (kind == "worse" or kind == "armor") and ns.Score.TradeText(link, info)
                if trade then table.insert(parts, 1, trade) end
            end
            if #parts > 0 then Add("   " .. table.concat(parts, " · "), GREY) end
            if WEIGHTED[kind] then
                Watch(tooltip)
                weightedShown[tooltip] = true
                held = true      -- „Für dich“ genau, Quellen, Annahmen, „Nicht bewertet“ stehen mit Umschalt da
            end
        end
    elseif ns.Active("tooltip") then
        local text, color, kind, info = Tip.Line(link)
        if text then
            -- mit Gegenstück, Rüstungsart oder Weg („– erst … lernen (…)“) wird die Zeile lang: Draw bricht sie um
            Add(text, color)
            if kind == "far" then
                Add(ns.L.TIP_FAR_SETTING, GREY)
                Tip.Detail(tooltip)
            end
            -- schlechter, obwohl ein gezählter Wert steigt: was dafür und was dagegen spricht (Nutzer am 24.11.2026 zum
            -- Schurken mit Bogen: „stimmt die ezgear aussage“)
            local trade = (kind == "worse" or kind == "armor") and ns.Score.TradeText(link, info)
            if trade then Add(trade, GREY) end
            local effect = WEIGHTED[kind] and ns.Enabled("tooltipEffect") and ns.Score.EffectText(link, info)
            if effect then Add(effect, GREY) end
            -- Gegenstandswirkungen (Paket 10): Setstufen, die an- bzw. ausgehen, und die Verzauberung, die verloren geht bzw.
            -- mitkommt (Entscheidung „Mitzählen, mit Hinweis“) – sie stecken in der Zahl, darum auch ohne „Für dich“
            if WEIGHTED[kind] then
                local set, lost, gained, skill = ns.Score.ExtrasText(info)
                if set then Add(set, GREY) end
                if lost then Add(lost, GREY) end
                if gained then Add(gained, GREY) end
                -- Waffenfertigkeit der neuen Waffe noch nicht geübt (Paket 11): nicht in der Zahl, nur als Hinweis
                if skill then Add(skill, GREY) end
            end
            -- was der Tausch ändert und nicht in die Zahl eingeht (Paket 8: nichts fällt still weg); „Ohne Wirkung“ mit
            -- Grund steht in der Umschalt-Zeile. Beides erklärt die Zeile „Für dich“ und folgt ihrem Schalter (ab Werk an;
            -- Review Paket 8: ohne sie stünde „Nicht bewertet“ ohne Bezug da)
            local unrated, zero
            if WEIGHTED[kind] and ns.Enabled("tooltipEffect") then unrated, zero = ns.Score.UnratedText(link, info) end
            if unrated then Add(unrated, GREY) end
            if WEIGHTED[kind] then
                Watch(tooltip)
                weightedShown[tooltip] = true
                local source = Tip.SourceLine(kind)
                local part = source and ns.Score.PartText(info)
                if part then Add(part, GREY) end
                -- Gewichtung, Leveln, Grundlage und Annahmen der Wirkung auf dich (Value.lua), je Thema eine Zeile
                -- (vorher ein Absatz; Spieltest 01.12.2026: „Viel zu viel Text und unübersichtlich“)
                local own = source and ns.Score.EffectSourceLines(info)
                for _, line in ipairs(own or {}) do Add(line, GREY) end
                if source and zero then Add(zero, GREY) end
                if source then Add(source, GREY) end
                local way = Tip.WaySourceLine(link)
                if way then Add(way, GREY) end
            end
        end
    end
    if ns.Active("tooltip") and not weaponDone then
        local weapon, rgb = Tip.WeaponLine(link)
        -- „Waffe passt zu …“ ist eine Bestätigung: nur ausführlich; „… nutzt Dolche“ steht immer
        if weapon and (detail or rgb ~= GREEN) then
            Add(weapon, rgb)
        elseif weapon then
            held = true
        end
        -- die Zeile hängt an der Umschalt-Taste: anmelden, damit Loslassen wieder kürzt (Review)
        if weapon then Tip.Detail(tooltip) end
    end
    local alts, altsPending = Tip.AltsLine(link, data)
    if alts then
        Add(alts, GREY)
        if detail then Add(ns.L.TIP_ALTS_SOURCE, GREY) else held = true end
    end
    if alts or altsPending then
        Watch(tooltip)
        weightedShown[tooltip] = true
        altsOpen[tooltip] = altsPending or nil
    end
    for _, line in ipairs(Tip.HeldLines(link)) do Add(line, GREY) end
    local value = Tip.ValueLine(tooltip)
    if value then Add(value, GOLD) end
    local enchant = Tip.EnchantLine(tooltip)
    if enchant then
        Add(enchant, RED)
        local who = Tip.EnchanterLine(tooltip)     -- wer helfen kann (P4-ezGear-02)
        if who then Add(who, GREY) end
    end
    if weightedShown[tooltip] then Tip.Detail(tooltip) end
    if held and type(Core.Tooltip.More) == "function" then Core.Tooltip.More(tooltip) end
    if #out == 0 then return end
    if Core.Tooltip.Gap then Core.Tooltip.Gap(tooltip) end
    for _, line in ipairs(out) do Draw(tooltip, line[1], line[2]) end
end, ADDON)

-- Einen Tooltip neu zeichnen, wenn er gerade eine Vergleichszeile aus der Gewichtung zeigt → true, wenn gezeichnet
local function Redraw(tooltip)
    if type(tooltip) ~= "table" or not weightedShown[tooltip] then return false end
    if not (tooltip.IsShown and tooltip:IsShown()) then return false end
    if tooltip.IsForbidden and tooltip:IsForbidden() then return false end
    if type(tooltip.RefreshData) ~= "function" then return false end
    return pcall(tooltip.RefreshData, tooltip) == true
end

-- Daten sind nachgeladen: Tooltips, deren Zeile „Für Twinks“ noch darauf wartete
function Tip.OnScores()
    for _, tooltip in ipairs({ GameTooltip, ItemRefTooltip }) do
        if altsOpen[tooltip] then Redraw(tooltip) end
    end
end

-- Umschalt gedrückt oder losgelassen: die Tooltips neu zeichnen, die gerade eine Vergleichszeile aus der
-- Gewichtung zeigen (GameTooltip und das Link-Fenster ItemRefTooltip) – die Zeile zur Quelle erscheint bzw.
-- verschwindet sofort. → true, wenn mindestens einer neu gezeichnet wurde
function Tip.OnModifier(key)
    key = ns.Plain(key)
    if key ~= "LSHIFT" and key ~= "RSHIFT" then return false end
    if not (ns.Active("tooltip") or ns.Enabled("tooltipAlts")) then return false end
    -- Zeichnet ezCore den Tooltip schon selbst neu (Core.Tooltip.Aware, seit dem 01.12.2026), nicht noch einmal
    local function Mine(tooltip)
        local aware = Core.Tooltip.Aware
        if type(aware) == "function" and aware(tooltip) then return false end
        return Redraw(tooltip)
    end
    local main = Mine(GameTooltip)
    local ref = Mine(ItemRefTooltip)
    return main or ref
end

---------------------------------------------------------------------------
-- Rezept-Ergebnis: Vergleich mit der angelegten Ausrüstung
---------------------------------------------------------------------------

local lastRecipeLink

local function Equippable(link)
    local fn = (C_Item and C_Item.IsEquippableItem) or IsEquippableItem
    local result = ns.Plain(ns.Call(fn, link))
    if result ~= nil then return result == true end
    return ns.Stats.EquipLoc(link) ~= nil
end

function Tip.OnRecipeResult(tooltip)
    if not ns.Enabled("recipeCompare") or tooltip ~= GameTooltip then return end
    if IsModifiedClick and IsModifiedClick("COMPAREITEMS") then return end   -- das macht Blizzard dann selbst
    if tooltip.IsForbidden and tooltip:IsForbidden() then return end
    local _, link = ns.Call(tooltip.GetItem, tooltip)
    link = ns.Plain(link)
    if type(link) ~= "string" or not Equippable(link) then return end
    local shopping = ShoppingTooltip1
    if link == lastRecipeLink and shopping and shopping.IsShown and shopping:IsShown() then return end
    lastRecipeLink = link
    if type(GameTooltip_ShowCompareItem) == "function" then
        ns.Call(GameTooltip_ShowCompareItem, tooltip)
    end
end

ns.OnReady(function()
    if GameTooltip and type(GameTooltip.SetRecipeResultItem) == "function" then
        hooksecurefunc(GameTooltip, "SetRecipeResultItem", function(self) ns.Try("RecipeCompare", Tip.OnRecipeResult, self) end)
    end
    if GameTooltip and GameTooltip.HookScript then
        GameTooltip:HookScript("OnHide", function() lastRecipeLink = nil end)
        Watch(GameTooltip)
    end
    ns.On("MODIFIER_STATE_CHANGED", function(_, key) ns.Try("TooltipShift", Tip.OnModifier, key) end)
    ns.Listen("SCORES_CHANGED", function() ns.Try("TooltipAlts", Tip.OnScores) end)
end)
