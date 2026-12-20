local _, ns = ...
local L = ns.L

--[[
    Post-Aktionen nacheinander ausführen: Briefe öffnen (alles nehmen), zurückschicken oder löschen.
    Immer nur eine Aktion, dann eine kleine Pause und warten, bis der Server fertig ist –
    sonst drosselt er und Aktionen gehen verloren.

    Arten:
      "open" ohne Ziele  → gefiltertes „Alle öffnen“ (Filter aus den Einstellungen, Absender-Regeln)
      "auto"             → Einsammeln beim Öffnen des Briefkastens (Express.lua): Gold, AH-Verkäufe,
                           AH-Käufe, vertraute Absender – je nach Einstellung; Gold von anderen Spielern nie
                           (dort fragt das Spiel selbst nach, Runner.MaybeStranger), ebenso nicht aus NPC- und
                           Systempost (nicht sicher zu unterscheiden; was der Client je Brief sagt, zeigt der
                           Prüfschritt „postabsender“ in Express.lua)
      "open" mit Zielen  → ausgewählte Briefe öffnen
                           („open“ beide: Gold eines möglichen Fremden nur ein Versuch, die Anhänge trotzdem)
      "return" mit Zielen → ausgewählte Briefe zurückschicken
      "delete" mit Zielen → gelesene Briefe ohne Inhalt löschen (nie etwas mit Gold oder Gegenständen)
]]

local Runner = {}
ns.Runner = Runner

local STEP_DELAY = 0.3          -- Pause zwischen zwei Post-Aktionen
local PENDING_DELAY = 0.1       -- erneut prüfen, solange der Server noch arbeitet
local PENDING_TIMEOUT = 15      -- antwortet der Server so lange nicht, wird abgebrochen
-- Auf nachgeladene Briefe wartet ein Lauf so lange, wie der Client bis zum nächsten Abruf nennt
-- (ezCore.Mail.SecondsUntilCheck), dazu PENDING_TIMEOUT für die Antwort des Servers. Nur wenn der Client nichts nennt,
-- gilt WAIT_MORE_FALLBACK – eine Annahme ohne Quelle (der frühere feste Wert).
local WAIT_MORE_FALLBACK = 75
local MAX_ATTEMPTS = 3          -- danach wird eine Aktion übersprungen
local REPORT_DELAY = 1          -- Geldänderungen kommen etwas nach der letzten Aktion an
-- Gold eines möglichen Fremden (Runner.MaybeStranger): Blizzards Abfrage braucht Zeit zum Lesen und Bestätigen – so lange
-- darf der Server nach dem Nehmen beschäftigt sein, bevor der Lauf aufgibt (dieselbe Frist wie ezCores Goldbrief).
local STRANGER_PENDING_TIMEOUT = ezCore.MailQueue.MONEY_TIMEOUT or 90

local run                       -- laufender eigener Auftrag
local blizzRun                  -- Blizzards eigenes „Alle öffnen“ läuft
local mailOpen = false

-- Zähler für die Zeit am Briefkasten. Sie kommen aus ezCores Verlauf (HISTORY_ADDED, unten): ezCore erfasst
-- jede Entnahme, auch Blizzards eigene (Shift-Klick, „Alle öffnen“), damit die Zusammenfassung stimmt.
local session = { money = 0, items = 0, reported = 0 }
local counted = setmetatable({}, { __mode = "k" })   -- je Verlaufseintrag: gezähltes Gold und Gegenstände
local lastTakeTime = 0
local lastItem, lastEntry

local driver = CreateFrame("Frame")
driver:Hide()

-- Wartet der Server noch auf die Antwort zu einem Post-Befehl? Eine Stelle in ezCore (Core.Mail.CommandPending, W-14).
local CommandPending = ezCore.Mail.CommandPending
-- Wann darf der Client den Posteingang wieder abrufen, und ab wie vielen Briefen lädt Blizzard nichts nach? (ezCore)
local SecondsUntilCheck = ezCore.Mail.SecondsUntilCheck
local INBOX_MAX = ezCore.Mail.INBOX_MAX

local NumMails = ns.NumMails

local function CountKeys(t)
    local n = 0
    for _ in pairs(t) do n = n + 1 end
    return n
end

function Runner.IsRunning() return run ~= nil end
function Runner.IsBusy() return run ~= nil or blizzRun ~= nil end

function Runner.ButtonText()
    if run and run.waitLeft then return L.BTN_WAIT:format(run.waitLeft) end
    return L.BTN_STOP
end

---------------------------------------------------------------------------
-- Zusammenfassung
---------------------------------------------------------------------------

local function Notes(r)
    if r.bagsFull then ns.Print(L.NOTE_BAGS_FULL) end
    -- Beim Einsammeln am Briefkasten nur das Nötigste: Nachnahme und GM-Post sieht man in der Liste.
    if r.kind == "auto" then return end
    local cod, gm, blocked = CountKeys(r.skipCOD), CountKeys(r.skipGM), CountKeys(r.skipRule)
    if cod > 0 then ns.Print(L.NOTE_COD:format(cod)) end
    if gm > 0 then ns.Print(L.NOTE_GM:format(gm)) end
    if blocked > 0 then ns.Print(L.NOTE_RULES:format(blocked)) end
    local moneyLeft = CountKeys(r.moneyLeft)
    if moneyLeft > 0 then ns.Print(L.NOTE_MONEY_LEFT:format(moneyLeft)) end
    if r.timedOut and r.moreLeft and r.moreLeft > 0 then ns.Print(L.NOTE_MORE:format(r.moreLeft)) end
    if r.inboxFull and r.moreLeft and r.moreLeft > 0 then ns.Print(L.NOTE_MORE_FULL:format(r.moreLeft, INBOX_MAX)) end
end

local function Report(money, items, mails, quiet)
    money, items = math.max(0, money or 0), math.max(0, items or 0)
    session.reported = session.reported + money
    if not ns.S.summary then return end
    if money == 0 and items == 0 then
        if not quiet then ns.Print(L.SUMMARY_NOTHING) end
        return
    end
    local parts = {}
    if money > 0 then parts[#parts + 1] = ns.CoinText(money) end
    if items > 0 then parts[#parts + 1] = L.ITEMS:format(items) end
    local what = table.concat(parts, L.AND)
    if mails and mails > 0 then
        ns.Print(L.SUMMARY:format(what, mails))
    else
        ns.Print(L.SUMMARY_SHORT:format(what))
    end
end

---------------------------------------------------------------------------
-- Nächste Aktion finden
---------------------------------------------------------------------------

-- Gold, bei dem das Spiel vor dem Nehmen selbst nachfragen kann (Prüfung vom 05.12.2026, P3-ezMail-06): Blizzards
-- Abfrage „Gold von jemandem nehmen, den du vielleicht nicht kennst“ (Forever-Quelle 1.60.1.71309,
-- Blizzard_SecureTransferUI.lua, Dialog TAKE_MONEY_FROM_STRANGER; GlobalStrings 71309 ID 60462). Wen der Server so
-- einstuft, erfährt ein Addon vorher nicht – darum gilt jeder Brief, der nicht vom Auktionshaus, von einem eigenen
-- Charakter oder einem Absender mit der Regel „vertraut“ kommt, als möglich.
function Runner.MaybeStranger(h)
    return ns.MailCategory(h.subject) == "other" and not ns.Rules.IsTrusted(h.sender)
end

-- Ein Brief für die Zählungen eines Laufs (Briefe in der Zusammenfassung, liegengebliebenes Gold): Absender, Betreff
-- und Kennzeichen (ns.Signature) samt Restzeit auf die Minute – zwei gleiche Briefe desselben Absenders zählen einzeln.
local function MailId(h)
    return ns.Signature(h) .. ":" .. floor(h.daysLeft * 1440)
end

-- Was ist an diesem Brief als Nächstes zu tun? Nachnahme und GM-Post nie automatisch.
local function ContentAction(index, h, moneyOnly)
    local sig = ns.Signature(h)
    if h.cod > 0 then
        run.skipCOD[sig .. h.items] = true
        return nil
    end
    if h.gm then
        run.skipGM[sig] = true
        return nil
    end

    -- Schlüssel enthält den Inhalt: Klappt eine Aktion, ändert er sich und der Zähler beginnt neu.
    local base = index .. ":" .. sig .. ":" .. h.money .. ":" .. h.items .. ":"
    if h.money > 0 then
        local tries = run.attempts[base .. "m"] or 0
        local id = MailId(h)
        -- Gold eines möglichen Fremden kam nach einem Versuch nicht an: Das Spiel hat nachgefragt (oder der Spieler hat
        -- abgelehnt). Nicht noch einmal nehmen – sonst fragt das Spiel erneut –, das Gold bleibt in diesem Lauf liegen.
        -- Die Anhänge darunter nimmt der Lauf trotzdem: Blizzard fragt nur beim Gold nach (Blizzard_SecureTransferUI.lua
        -- kennt beim Empfangen nur TAKE_MONEY_FROM_STRANGER). Der Versuch gilt je Brief (run.strangerTried), nicht nur
        -- je Inhalt – nach einem genommenen Anhang ändert sich base, das Gold bleibt trotzdem versucht.
        if Runner.MaybeStranger(h) and (tries > 0 or run.strangerTried[id]) then
            run.moneyLeft[id] = true
        elseif tries < MAX_ATTEMPTS then
            return "money", nil, base .. "m"
        end
    end
    if h.items > 0 and not moneyOnly then
        -- Währung im Brief (7. Wert von GetInboxItem, isCurrency, wie Blizzards OpenAllMailMixin in MailFrame.lua,
        -- Forever-Quelle 1.60.1.71309; P3-ezMail-05) braucht keinen Taschenplatz, und ihre Nummer ist keine
        -- Gegenstandsnummer – abgelehnte Gegenstände (run.failed) gelten nur für Gegenstände.
        local bagsFull = ns.FreeBagSlots() <= (ns.S.keepFree or 0)
        for attachment = ATTACHMENTS_MAX_RECEIVE or 16, 1, -1 do
            if HasInboxItem(index, attachment) then
                local _, itemID, _, _, _, _, isCurrency = GetInboxItem(index, attachment)
                isCurrency = ezCore.Bool(isCurrency, false)
                local key = base .. attachment
                if (run.attempts[key] or 0) < MAX_ATTEMPTS and (isCurrency or not (itemID and run.failed[itemID])) then
                    if isCurrency or not bagsFull then return "item", attachment, key end
                    run.bagsFull = true
                end
            end
        end
    end
    return nil
end

-- Gefiltertes „Alle öffnen“: Brief öffnen? Zweiter Wert: nur Gold nehmen.
-- Absender mit Regel „auslassen“ oder „zurückschicken“ bleiben liegen, vertraute auch ohne „Alle anderen“.
function Runner.WantedOpen(h)
    if ns.Rules.IsBlocked(h.sender) then return false, nil, true end
    local category = ns.MailCategory(h.subject)
    local wanted
    if category == "ahSold" then
        wanted = ns.S.openAHSold
    elseif category == "ahWon" then
        wanted = ns.S.openAHWon
    elseif category == "ahReturned" then
        wanted = ns.S.openAHReturned
    else
        wanted = ns.S.openOther or (ns.S.openTrusted and ns.Rules.IsTrusted(h.sender))
    end
    return wanted and true or false, ns.S.moneyOnly
end

-- Einsammeln beim Öffnen des Briefkastens (Auto-Express). Gegenstände nur aus AH-Käufen und von
-- vertrauten Absendern; Nachnahme, GM-Post und frei gehaltene Taschenplätze wie beim Öffnen.
-- Gold ohne Klick nur vom Auktionshaus, von eigenen Charakteren und von vertrauten Absendern: Bei Gold von anderen
-- Spielern fragt das Spiel selbst nach (Runner.MaybeStranger; P3-ezMail-06).
function Runner.WantedAuto(h)
    if ns.Rules.IsBlocked(h.sender) then return false, nil, true end
    local category = ns.MailCategory(h.subject)
    if category == "ahWon" and ns.S.autoAHWon then return true, false end
    if category == "ahSold" then return ns.S.autoAHSold and h.money > 0, true end
    if category == "other" and ns.S.autoTrusted and ns.Rules.IsTrusted(h.sender) then return true, false end
    return ns.S.autoMoney and h.money > 0 and not Runner.MaybeStranger(h), true
end

-- Gefiltert: von hinten nach vorn, damit gelöschte Briefe die übrigen Plätze nicht verschieben.
local function NextFiltered()
    local n = NumMails()
    local pick = run.kind == "auto" and Runner.WantedAuto or Runner.WantedOpen
    for index = n, 1, -1 do
        local h = ns.Header(index)
        if h then
            local wanted, moneyOnly, blocked = pick(h)
            if blocked then run.skipRule[ns.Signature(h)] = true end
            if wanted then
                local action, attachment, key = ContentAction(index, h, moneyOnly)
                if action then return action, index, attachment, key, h end
            end
        end
    end
end

-- Ausgewählt: Ziele sind absteigend sortiert, jeder Brief wird ganz geleert, dann der nächste.
local function NextSelected()
    local n = NumMails()
    while run.pos <= #run.targets do
        local t = run.targets[run.pos]
        local h = t.index <= n and ns.Header(t.index) or nil
        -- Anderer Brief auf dem Platz (Original gelöscht) oder mehr Inhalt als vorher: erledigt.
        if not h or ns.Signature(h) ~= t.sig or h.money > t.money or h.items > t.items then
            run.pos = run.pos + 1
        else
            t.money, t.items = h.money, h.items
            local action, attachment, key = ContentAction(t.index, h, false)
            if action then return action, t.index, attachment, key, h end
            run.pos = run.pos + 1
        end
    end
end

local function NextReturn()
    local n = NumMails()
    while run.pos <= #run.targets do
        local t = run.targets[run.pos]
        run.pos = run.pos + 1
        local h = t.index <= n and ns.Header(t.index) or nil
        if h and ns.Signature(h) == t.sig then
            if InboxItemCanDelete(t.index) then
                run.notReturnable = run.notReturnable + 1   -- Systempost oder schon zurückgeschickt
            else
                return "return", t.index
            end
        end
    end
end

local function NextDelete()
    local n = NumMails()
    while run.pos <= #run.targets do
        local t = run.targets[run.pos]
        run.pos = run.pos + 1
        local h = t.index <= n and ns.Header(t.index) or nil
        -- Vor dem Löschen noch einmal prüfen: derselbe Brief und weiterhin ohne Inhalt.
        if h and ns.Signature(h) == t.sig and ns.IsEmptyRead(t.index, h) then
            return "delete", t.index
        end
    end
end

local function ReturnMail(index)
    -- Ist der Brief gerade offen, Blizzards eigenen Weg nehmen (schickt zurück und schließt das Fenster).
    local viaBlizzard = OpenMailFrame and OpenMailFrame:IsShown() and InboxFrame and InboxFrame.openMailID == index
        and ns.ReturnOpenMail()
    if not viaBlizzard then ReturnInboxItem(index) end
end

---------------------------------------------------------------------------
-- Ablauf
---------------------------------------------------------------------------

local function Step()
    local action, index, attachment, key, h
    if run.kind == "return" then
        action, index = NextReturn()
    elseif run.kind == "delete" then
        action, index = NextDelete()
    elseif run.targets then
        action, index, attachment, key, h = NextSelected()
    else
        action, index, attachment, key, h = NextFiltered()
    end

    if action then
        run.waitUntil, run.waitLeft = nil, nil
        run.acted = true
        if key then run.attempts[key] = (run.attempts[key] or 0) + 1 end
        -- Gold eines möglichen Fremden: Der Server darf so lange beschäftigt sein, wie Blizzards Abfrage offen ist.
        local stranger = action == "money" and h ~= nil and Runner.MaybeStranger(h)
        run.strangerMoney = stranger or nil
        -- Der Brief zählt in der Zusammenfassung; beim Gold eines möglichen Fremden erst, wenn es nicht liegen blieb
        -- oder ein Anhang daraus kam (Runner.Finish).
        if h then
            if stranger then run.strangerTried[MailId(h)] = true else run.mails[MailId(h)] = true end
        end
        if action == "money" then
            TakeInboxMoney(index)
        elseif action == "item" then
            TakeInboxItem(index, attachment)
        elseif action == "return" then
            ReturnMail(index)
            run.returned = run.returned + 1
        elseif action == "delete" then
            DeleteInboxItem(index)
            run.deleted = run.deleted + 1
        end
        run.wait = STEP_DELAY
        return
    end

    -- Nichts mehr zu tun. Hat der Server noch Briefe, die Blizzard gleich nachlädt?
    local n, total = NumMails()
    -- Einsammeln beim Öffnen wartet nicht auf nachgeladene Briefe (dafür gibt es „Alle öffnen“).
    if run.kind == "open" and not run.targets and run.acted and total > n then
        if n >= INBOX_MAX then
            -- Blizzard holt erst wieder Briefe, wenn weniger als INBOX_MAX im Posteingang liegen: Warten bringt nichts.
            run.inboxFull = true
            run.moreLeft = total - n
            Runner.Finish()
            return
        end
        -- Die Grenze steht beim ersten Warten fest; findet Step() wieder Arbeit, beginnt sie beim nächsten Mal neu.
        if not run.waitUntil then
            local seconds = SecondsUntilCheck()
            run.waitUntil = ezCore.Uptime() + (seconds and seconds + PENDING_TIMEOUT or WAIT_MORE_FALLBACK)
        end
        local left = run.waitUntil - ezCore.Uptime()
        if left > 0 then
            local shown = math.ceil(left)
            if shown ~= run.waitLeft then
                run.waitLeft = shown
                ns.Fire("RUN_CHANGED")
            end
            run.wait = 1
            return
        end
        run.timedOut = true
        run.moreLeft = total - n
    end
    Runner.Finish()
end

driver:SetScript("OnUpdate", function(self, elapsed)
    if not run then
        self:Hide()
        return
    end
    if not (MailFrame and MailFrame:IsShown()) then
        Runner.Finish(true)
        return
    end
    run.wait = run.wait - elapsed
    if run.wait > 0 then return end
    if CommandPending() then
        -- Antwortet der Server gar nicht mehr, lieber aufhören als ewig warten.
        run.pendingSince = run.pendingSince or ezCore.Uptime()
        if ezCore.Uptime() - run.pendingSince > (run.strangerMoney and STRANGER_PENDING_TIMEOUT or PENDING_TIMEOUT) then
            Runner.Finish(true)
            return
        end
        run.wait = PENDING_DELAY
        return
    end
    run.pendingSince = nil
    local ok, err = pcall(Step)
    if not ok then
        geterrorhandler()(err)
        Runner.Finish()
    end
end)

-- opts.auto: von ezMail selbst beim Öffnen des Briefkastens gestartet (Meldungen mit Hinweis darauf).
function Runner.Start(kind, targets, opts)
    if run or blizzRun then return false end
    if not (MailFrame and MailFrame:IsShown()) then
        if not (opts and opts.auto) then ns.Print(L.NEED_MAILBOX) end
        return false
    end
    if targets and #targets == 0 then return false end

    -- Ein offener Brief würde beim Schließen auf einen verschobenen Platz zeigen: vorher zu.
    -- Über ezCore (eine Stelle für Blizzards Fenster): im Kampf bleibt er still offen wie bisher.
    if OpenMailFrame and OpenMailFrame:IsShown() then ezCore.ClosePanel("openmail", nil, true) end

    run = {
        kind = kind,
        targets = targets,
        pos = 1,
        wait = 0,
        money = session.money,
        items = session.items,
        mails = {},
        attempts = {},
        failed = {},
        skipCOD = {},
        skipGM = {},
        skipRule = {},
        moneyLeft = {},         -- Briefe (MailId), deren Gold nach einem Versuch nicht ankam (möglicher Fremder)
        strangerTried = {},     -- Briefe (MailId), deren Gold eines möglichen Fremden schon versucht wurde
        auto = opts and opts.auto or nil,
        returned = 0,
        notReturnable = 0,
        deleted = 0,
    }
    driver:Show()
    ns.Fire("RUN_CHANGED")
    return true
end

function Runner.Stop()
    if run then Runner.Finish(true) end
end

function Runner.Finish(stopped)
    local r = run
    if not r then return end
    run = nil
    driver:Hide()
    Runner.lastStopped = stopped and true or false   -- Express.lua: nach „Stopp“ nichts mehr automatisch
    Runner.lastMoneyLeft = CountKeys(r.moneyLeft)     -- Prüfschritt „postgold“

    if r.kind == "return" then
        ns.Print((r.auto and L.RETURN_DONE_RULES or L.RETURN_DONE):format(r.returned))
        if r.notReturnable > 0 then ns.Print(L.RETURN_SKIPPED:format(r.notReturnable)) end
    elseif r.kind == "delete" then
        ns.Print(L.DELETE_DONE:format(r.deleted))
    else
        if stopped then ns.Print(L.STOPPED) end
        -- Beim Anhalten sofort abrechnen (sonst zählte ein übernehmendes Blizzard-Öffnen mit),
        -- sonst kurz warten, bis das Gold der letzten Aktion angekommen ist.
        -- Briefe mit Ertrag: jeder mit einer Entnahme; ein Brief mit Gold eines möglichen Fremden nur, wenn das Gold nicht
        -- liegen blieb (kam ein Anhang daraus, steht er schon in r.mails)
        local mails = CountKeys(r.mails)
        for id in pairs(r.strangerTried) do
            if not r.mails[id] and not r.moneyLeft[id] then mails = mails + 1 end
        end
        local function Done()
            Report(session.money - r.money, session.items - r.items, mails, r.kind == "auto")
            Notes(r)
        end
        -- Blieb Gold liegen, nimmt ezCore es nach History.MAIL_MONEY_WAIT Sekunden aus dem Verlauf (P3-ezMail-06):
        -- so lange länger warten, damit die Zusammenfassung es nicht mitzählt.
        local delay = REPORT_DELAY
        if CountKeys(r.moneyLeft) > 0 then delay = delay + (ezCore.History.MAIL_MONEY_WAIT or 1) end
        if stopped then Done() else C_Timer.After(delay, Done) end
    end
    if r.targets and ns.Inbox then ns.Inbox.ClearSelection() end
    ns.Fire("RUN_CHANGED")
end

---------------------------------------------------------------------------
-- Mitzählen (auch Blizzards eigene Aktionen) über ezCores Verlauf
---------------------------------------------------------------------------

-- ezCore erfasst jede Entnahme aus dem Posteingang einmal je Brief und Anhang (hooksecurefunc auf
-- TakeInboxMoney, TakeInboxItem, AutoLootMailItem) und meldet sie als HISTORY_ADDED ("mail", dir = "in").
-- Lehnt der Server einen Anhang ab (MAIL_FAILED), nimmt ezCore die Entnahme zurück: HISTORY_REMOVED, oder
-- es streicht nur die Anhänge, wenn Gold dabei war. Gold aus Briefen von Spielern gilt bei ezCore erst, wenn es ankam
-- (History.MailMoneyWatch, P3-ezMail-06): Bleibt es nach Blizzards Abfrage liegen, nimmt ezCore den Eintrag zurück
-- (HISTORY_REMOVED) und trägt ihn nach, wenn das Gold später doch kommt (HISTORY_ADDED). Die Zusammenfassung folgt dem
-- Verlauf in allen Fällen. ezMail hängt sich nicht mehr selbst an die Entnahmen.
local function ItemCount(entry)
    local count = 0
    if type(entry.items) == "table" then
        for _, item in ipairs(entry.items) do count = count + (ezCore.Num(item.c) or 1) end
    end
    return count
end

-- Zähler an einen Eintrag angleichen, den ezCore gekürzt (removed = nil) oder entfernt hat (removed = true).
function Runner.Recount(entry, removed)
    local c = type(entry) == "table" and counted[entry]
    if not c then return end
    local money = removed and 0 or (ezCore.Num(entry.money) or 0)
    local items = removed and 0 or ItemCount(entry)
    session.money = math.max(0, session.money - (c.money - money))
    session.items = math.max(0, session.items - (c.items - items))
    c.money, c.items = money, items
    if removed then counted[entry] = nil end
end

function Runner.OnHistoryAdded(kind, entry)
    if kind ~= "mail" or type(entry) ~= "table" or entry.dir ~= "in" or not mailOpen then return end
    lastTakeTime = ezCore.Uptime()
    local money, count = ezCore.Num(entry.money) or 0, ItemCount(entry)
    session.money = session.money + money
    session.items = session.items + count
    counted[entry] = { money = money, items = count }
    lastEntry = entry
    -- Einzelner Anhang: merken, damit ein eigener Durchlauf ihn nach MAIL_FAILED nicht noch einmal versucht
    local items = type(entry.items) == "table" and entry.items or {}
    lastItem = #items == 1 and { id = items[1].i } or nil
end
ezCore.Listen("HISTORY_ADDED", Runner.OnHistoryAdded, ns.moduleName)
ezCore.Listen("HISTORY_REMOVED", function(kind, entry)
    if kind == "mail" then Runner.Recount(entry, true) end
end, ns.moduleName)

-- Blizzards „Alle öffnen“ bekommt dieselbe Zusammenfassung. Klickt man ihn, während ezMail
-- gefiltert öffnet, übernimmt Blizzard und ezMail hört auf.
ns.WhenMailUI("Zusammenfassung für „Alle öffnen“", function()
    local button = _G.OpenAllMail
    if not (button and button.StartOpening and button.StopOpening) then return end
    -- Startwerte vor dem Klick merken: Ist nichts zu tun, stoppt Blizzard noch innerhalb von StartOpening.
    button:HookScript("PreClick", function()
        if run then Runner.Finish(true) end
        if not blizzRun then blizzRun = { money = session.money, items = session.items } end
    end)
    hooksecurefunc(button, "StartOpening", function(self)
        if self:IsEnabled() then
            blizzRun = nil          -- schon wieder fertig, StopOpening hat bereits gemeldet
        elseif not blizzRun then
            blizzRun = { money = session.money, items = session.items }
        end
        ns.Fire("RUN_CHANGED")
    end)
    hooksecurefunc(button, "StopOpening", function()
        local b = blizzRun
        if not b then return end
        blizzRun = nil
        local bagsFull = ns.FreeBagSlots() == 0
        C_Timer.After(REPORT_DELAY, function()
            Report(session.money - b.money, session.items - b.items)
            if bagsFull then ns.Print(L.NOTE_BAGS_FULL) end
        end)
        ns.Fire("RUN_CHANGED")
    end)
end)

ns.On("MAIL_FAILED", function(_, itemID)
    local recent = ezCore.Uptime() - lastTakeTime <= 3
    if run and recent and (itemID or lastItem) then run.failed[itemID or lastItem.id] = true end
    lastItem = nil
    -- Hat ezCore beim selben Ereignis nur die Anhänge gestrichen (Gold kam an), danach angleichen.
    local entry = recent and lastEntry
    if entry then C_Timer.After(0, function() Runner.Recount(entry) end) end
end)

ns.On("MAIL_SHOW", function()
    mailOpen = true
    session.money, session.items, session.reported = 0, 0, 0
    counted, lastItem, lastEntry = setmetatable({}, { __mode = "k" }), nil, nil
end)

ns.On("MAIL_CLOSED", function()
    if not mailOpen then return end
    mailOpen = false
    if run then Runner.Finish(true) end
    blizzRun = nil
    -- Gesamtsumme nur, wenn auch außerhalb der gemeldeten Durchläufe Gold kam.
    C_Timer.After(REPORT_DELAY + 0.5, function()
        if ns.S.summary and session.money > 0 and session.money > session.reported then
            ns.Print(L.SESSION_TOTAL:format(ns.CoinText(session.money)))
        end
    end)
end)

-- Prüfschritt „/ez debug pruefe postabruf“ (nur mit „/ez debug entwickler an“; Prüfung aller Module vom 05.12.2026):
-- was der Client zum Nachladen sagt und wie lange ein laufendes „Alle öffnen“ noch darauf wartet.
-- out(beschriftung, wert, erwartet) wie bei ezCore.Debug.AddCheck
function Runner.Check(out)
    local api = rawget(_G, "C_Mail")
    out("C_Mail.CanCheckInbox vorhanden", type(api) == "table" and type(api.CanCheckInbox) == "function")
    local seconds = SecondsUntilCheck()
    out("Sekunden bis zum nächsten Abruf (0 = jetzt)", seconds == nil
        and ("keine Antwort – Rückfall " .. ezCore.Seconds(WAIT_MORE_FALLBACK)) or seconds)
    local n, total = NumMails()
    out("Briefe im Posteingang / auf dem Server", n .. " / " .. total)
    out("Blizzard lädt nach (weniger als " .. INBOX_MAX .. " gezeigt, mehr auf dem Server)", total > n and n < INBOX_MAX)
    out("Lauf wartet auf nachgeladene Briefe", run and run.waitLeft and ezCore.Seconds(run.waitLeft) or "nein")
    -- Obergrenze von „Warnen ab (Tage)“ (Gegenprüfung zu P3-ezMail-04): Restzeit eines frisch verschickten Briefs
    local longest
    for index = 1, n do
        local h = ns.Header(index)
        local days = h and ezCore.Num(h.daysLeft)
        if days and (not longest or days > longest) then longest = days end
    end
    out("Längste Restzeit eines Briefs (Tage; „Warnen ab“ reicht bis " .. ezCore.Mail.WARN_DAYS_MAX .. ")",
        longest and ("%.2f"):format(longest) or "kein Brief")
end

if ezCore.Debug and ezCore.Debug.AddCheck then
    ezCore.Debug.AddCheck("postabruf", {
        owner = "ezMail", combat = true,
        title = "Post nachladen: Wartezeit laut Client, Briefe im Posteingang und auf dem Server",
        run = function(out) Runner.Check(out) end,
    })
end

-- Prüfschritt „/ez debug pruefe postgold“ (nur mit „/ez debug entwickler an“; P3-ezMail-06): Gold von Spielern, bei
-- dem das Spiel vor dem Nehmen selbst nachfragen kann. Für den Spieltest: Kommen die Ereignisse der Abfrage bei Addons an
-- (ezCore zählt sie, MailQueue.SecureSeen) und lief dabei ein Post-Befehl? Kam beim Abbrechen MAIL_OPEN_ALL_CANCELED?
-- Was hat ezCores Verlauf aus dem Gold gemacht (History.MailMoneyWatch), und welches Gold blieb im letzten Lauf liegen?
local openAllCanceled = { n = 0 }
ns.On("MAIL_OPEN_ALL_CANCELED", function()
    openAllCanceled.n = openAllCanceled.n + 1
    openAllCanceled.at = ezCore.Uptime()
end)

local function Ago(at)
    return at and (", zuletzt vor " .. ezCore.Seconds(ezCore.Uptime() - at, 1)) or ""
end

local WATCH_STATE = { open = "wartet auf die Ankunft", off = "zurückgenommen (kam nicht an)",
    gone = "Brief weg, wartet auf das Gold", closing = "Briefkasten zu, wartet auf das Gold" }

function Runner.GoldCheck(out)
    local Q = ezCore.MailQueue
    local seen = Q and Q.SecureSeen and Q.SecureSeen() or {}
    for _, event in ipairs({ "SECURE_TRANSFER_CONFIRM_TAKE_MAIL_MONEY", "SECURE_TRANSFER_CANCEL" }) do
        local s = seen[event]
        if not s then
            out(event, "von ezCore nicht gezählt")
        elseif not s.registered then
            out(event, "nicht angemeldet – der Client kennt das Ereignis nicht")
        else
            out(event .. " gekommen", ("%d×%s%s"):format(s.n or 0, Ago(s.at),
                s.at and (s.pending and ", dabei lief ein Post-Befehl" or ", dabei lief kein Post-Befehl") or ""))
        end
    end
    out("MAIL_OPEN_ALL_CANCELED gekommen", ("%d×%s"):format(openAllCanceled.n, Ago(openAllCanceled.at)))
    out("Post-Befehl läuft gerade (laut Client)", CommandPending())
    -- Gemessen, nicht behauptet: wie viele dieser Briefe die Auswahl ohne Klick (Runner.WantedAuto) nehmen würde
    local letters, money, wanted = 0, 0, 0
    for index = 1, (NumMails()) do
        local h = ns.Header(index)
        if h and h.cod == 0 and not h.gm and h.money > 0 and Runner.MaybeStranger(h) then
            letters, money = letters + 1, money + h.money
            if Runner.WantedAuto(h) then wanted = wanted + 1 end
        end
    end
    out("Briefe mit Gold von möglichen Fremden im Posteingang",
        letters > 0 and (letters .. " (" .. ns.PlainMoney(money) .. ")") or 0)
    out("„Beim Öffnen einsammeln“ nähme davon", wanted, 0)
    local History = ezCore.History
    local watch = History and History.MailMoneyWatch and History.MailMoneyWatch() or {}
    out("Gold im Verlauf unter Beobachtung", #watch)
    for _, w in ipairs(watch) do
        out("  " .. tostring(w.who), ("%s – %s, seit %s"):format(ns.PlainMoney(w.money or 0),
            WATCH_STATE[w.state] or tostring(w.state), ezCore.Seconds(w.age or 0, 1)))
    end
    out("Letzter Lauf: Briefe, deren Gold nicht ankam", Runner.lastMoneyLeft or "noch kein Lauf")
    out("Weiter", "Brief mit etwas Gold von einem Charakter außerhalb von Freundesliste, Gilde und eigenem Account "
        .. "öffnen und Blizzards Gold-Knopf klicken: bei Blizzards Abfrage, nach dem Ablehnen und nach dem Annehmen je "
        .. "/ez debug pruefe postgold")
end

if ezCore.Debug and ezCore.Debug.AddCheck then
    ezCore.Debug.AddCheck("postgold", {
        owner = "ezMail", combat = true,
        title = "Gold von möglichen Fremden: Blizzards Abfrage beim Nehmen, Verlauf und Einsammeln",
        run = function(out) Runner.GoldCheck(out) end,
    })
end
