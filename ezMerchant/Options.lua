local _, ns = ...
local L = ns.L

-- Einstellungen unter Esc → Optionen → AddOns → ezCollection → ezMerchant (Seite von ezCore).
-- Hauptseite: „Allgemein“ → Themen mit den Hauptschaltern und allem, was ohne Klick Gold ausgibt, verkauft oder kauft;
-- alles Übrige steht auf der Unterseite „Feinheiten“ (page:Fine, ezCore), die mit „Erweitert“ endet (Antworten des
-- Nutzers vom 19.12.2026: „Unterseite „Feinheiten“ (Empfohlen)“, „Ja, so bauen (Empfohlen)“ und „Ans Ende von
-- „Feinheiten“ (Empfohlen)“). Die Liste hält Tests/feinheiten_1912.lua fest.
local page

local function Register()
    if page then return end
    page = ezCore.NewSettingsPage(ns)
    if not page then return end

    local function Columns(value) return L.UNIT_COLUMNS:format(value) end
    local function Rows(value) return L.UNIT_ROWS:format(value) end
    local limits = ns.LIMITS

    -- Allgemein: Hauptschalter
    page:Checkbox("merchant")
    -- Unterseite „Feinheiten“ mit dem Knopf „Feinheiten – Öffnen“ hier unter „Allgemein“; gefüllt wird sie nach der
    -- Hauptseite (ihre Unterschalter finden dann die Hauptschalter). Ohne Blizzards Unterseiten: alles auf diese Seite
    local fine = page:Fine() or page

    ---------------------------------------------------------------------------
    -- Hauptseite
    ---------------------------------------------------------------------------
    -- Die Filter der Warenliste (Nur nutzbare, Bekanntes ausblenden …) stehen seit der Einstellungs-Prüfung vom
    -- 19.11.2026 nur im Menü am Knopf „Filter“ des Händlerfensters (Merchant.lua, M.BuildMenu).

    -- Reparatur und Plunder-Automatik: Spiegel von ezCores gemeinsamen Schaltern (ns.SHARED in Core.lua). „Zuerst mit
    -- Gildengeld“ gilt auch für „Jetzt reparieren“ und bleibt bedienbar (wie im Abschnitt „Gemeinsame Schalter“ von
    -- ezCore; Gegenprüfung 19.11.2026). Die Meldung und „Jetzt reparieren“ stehen auf „Feinheiten“
    page:Header(L.OPT_HEADER_REPAIR)
    page:Checkbox("repairAuto")
    page:Checkbox("repairGuild")

    -- Plunder (Junk.lua): Knopf und Schalter stehen im Menü „Filter“; hier derselbe Schalter wie in ezBag
    page:Header(L.OPT_HEADER_JUNK)
    page:Checkbox("autoSellJunk")
    -- Auktionswert (AH-27): Auslassen beim Plunder-Verkauf – bestimmt, was verkauft wird; Rechnung in ezCore
    page:Checkbox("keepAuctionWorth")

    -- Vorrat (Restock.lua): Knopf und Automatik (kauft ohne Klick, ab Werk aus)
    page:Header(L.OPT_HEADER_RESTOCK)
    page:Checkbox("restock")
    -- Automatik und „Jetzt auffüllen“ ruhen ohne „restock“ (Restock.Run) – grau, solange es aus ist (Querschnitt „Unterschalter ausgrauen“, Einstellungs-Prüfung 19.11.2026)
    page:Checkbox("restockAuto", nil, { parent = "restock" })

    page:Header(L.OPT_HEADER_TRAINER)
    -- Übernimmt ein anderes Addon „alles lernen“ (Core.OTHER_ADDONS, Funktion trainAll), hängt ezCore den Satz
    -- „Übernimmt schon: …“ selbst an den Tooltip (page:Checkbox mit feature, Welle 23 A42; wie page:OwnCheckbox)
    page:Checkbox("learnAll", nil, { feature = "trainAll" })
    page:Checkbox("upcoming")
    page:Checkbox("where")

    ---------------------------------------------------------------------------
    -- Unterseite „Feinheiten“: Themen in derselben Reihenfolge, am Ende „Erweitert“
    ---------------------------------------------------------------------------
    -- Spalten, Zeilen, Marken und Stapel-Knopf gehören zum erweiterten Händlerfenster (M.Active verlangt „merchant“) –
    -- grau, solange es aus ist (Querschnitt „Unterschalter ausgrauen“, Einstellungs-Prüfung 19.11.2026); der
    -- Hauptschalter steht auf der Hauptseite unter „Allgemein“
    fine:Header(L.OPT_HEADER_MERCHANT)
    fine:Slider("columns", limits.columns[1], limits.columns[2], 1, Columns, nil, { parent = "merchant" })
    fine:Slider("rows", limits.rows[1], limits.rows[2], 1, Rows, nil, { parent = "merchant" })
    fine:Checkbox("markMissing", nil, { parent = "merchant" })
    fine:Checkbox("markList", nil, { parent = "merchant" })     -- Einkaufslisten-Marke (P4-ezMerchant-02)
    fine:Checkbox("markUpgrade", nil, { parent = "merchant" })
    fine:Checkbox("stackButton", nil, { parent = "merchant" })
    fine:Checkbox("vendorTip")      -- Tooltip des Händlers: Sortiment laut deinem letzten Besuch (VendorTip.lua)

    -- Reparatur: nur die Meldung ist grau, solange „Automatisch reparieren“ aus ist
    fine:Header(L.OPT_HEADER_REPAIR)
    fine:Checkbox("repairReport", nil, { parent = "repairAuto" })
    fine:Button(L.OPT_REPAIR_NOW, L.OPT_REPAIR_NOW_BUTTON, function() ns.API.RepairNow() end, L.OPT_REPAIR_NOW_TIP)

    fine:Header(L.OPT_HEADER_JUNK)
    fine:Button(L.OPT_SELL_JUNK, L.OPT_SELL_JUNK_BUTTON, function() ns.Junk.SellNow() end, L.OPT_SELL_JUNK_TIP)
    -- Auktionswert (AH-27): Zeile unter dem Händlerfenster; Rechnung in ezCore
    fine:Checkbox("auctionWorth")

    -- Vorrat: Vorschläge, „Jetzt auffüllen“ und die Übersicht der Sollmengen dieses Charakters
    fine:Header(L.OPT_HEADER_RESTOCK)
    -- Vorschläge im Untermenü „Sollmenge festlegen“ und die Warnung zur Munitionsart (P3-ezMerchant-07)
    fine:Checkbox("restockSuggest", nil, { parent = "restock" })
    fine:Button(L.OPT_RESTOCK_NOW, L.OPT_RESTOCK_NOW_BUTTON, function() ns.Restock.Run(false) end, L.OPT_RESTOCK_NOW_TIP,
        { parent = "restock" })
    fine:Button(L.OPT_RESTOCK_LIST, L.OPT_RESTOCK_LIST_BUTTON, function() ns.Restock.PrintList() end, L.OPT_RESTOCK_LIST_TIP)
    -- Blizzards Standardwort „Löschen“ (T18-22) über Core.Word – den Rückfall hält ezCore
    fine:Button(L.OPT_RESTOCK_CLEAR, ezCore.Word("DELETE"), function()
        ezCore.Confirm(L.RESTOCK_CLEAR_CONFIRM, function()
            ns.Restock.Clear()
            ns.Print(L.RESTOCK_CLEARED)
        end)
    end, L.OPT_RESTOCK_CLEAR_TIP)

    fine:Header(L.OPT_HEADER_TRAINER)
    fine:Checkbox("petHint")
    fine:Checkbox("petTrain")
    -- Zähm-Empfehlung (21.12.2026, Tame.lua): auf „Feinheiten“, die abgenommene Hauptseite bleibt (feinheiten_1912.lua);
    -- der Abschnitt „Zähmbare Tiere“ steht in „Wo kommt was“ – grau, solange der Reiter aus ist
    fine:Checkbox("tameTip")
    fine:Checkbox("tamePlate")
    -- „Begleiter für: Tank / Schaden / egal“ (22.12.2026): Wert in ezCore (Core.Tame.PetRole), Auswahl hier bei den Zähm-Schaltern
    local CT = ezCore.Tame
    if CT and CT.AddSettings then CT.AddSettings(fine) end      -- nur für Jäger sichtbar (opts.shown in ezCore)
    fine:Checkbox("tameList", nil, { parent = "where" })

    -- Stufenaufstieg: alle Meldungen nach dem Aufstieg an einer Stelle (Einstellungs-Prüfung vom 19.11.2026)
    fine:Header(L.OPT_HEADER_LEVELUP)
    fine:Checkbox("levelHint")
    fine:Checkbox("spellNames")     -- „Neu beim Lehrer“ und „… gelernt“ nennen die Zauber
    fine:Checkbox("levelDungeons")
    fine:Checkbox("levelGear")
    fine:Checkbox("levelTalent")

    fine:Advanced()
    -- Gesamtreview 18.11.2026: Zurücksetzen mit Rückfrage (T9-3; vorher sofort) und der Status-Knopf von ezCore (T9-2);
    -- setzt die Schalter beider Seiten zurück
    fine:ResetButton()
    fine:StatusButton(L.OPT_STATUS_TIP)
    fine:TourButton(ns.tour)       -- Erklärblasen beim nächsten Öffnen wieder von vorn (Tour.lua)
    fine:Companions()              -- ergänzende Addons (heute keine: Pflicht ist nur ezCore)

    page:Register()
end

ns.OnReady(function() ns.Try("Settings", Register) end)

function ns.OpenSettings()
    return page ~= nil and page:Open()
end
ns.API.OpenSettings = function() return ns.OpenSettings() end
