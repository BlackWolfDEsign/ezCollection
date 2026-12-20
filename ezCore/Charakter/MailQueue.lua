local _, ns = ...
local Core = ezCore
local L = Core.L

--[[
    Eine Versand-Warteschlange für alle Module (vorher ezMail/SendQueue.lua und der Briefversand in
    ezChat/Mail.lua). Immer nur eine Aktion, dann warten, bis der Server fertig ist – so kommen sich
    Nachsenden (ezMail) und Offline-Briefe (ezChat) nie in die Quere.

    Anhänge (vorher ezMail):
      Queue.Attach(entries, done)                  hängt an, bis die Plätze voll sind;
                                                   done(übrig, stats { attached, failed, missing })
      Queue.Add(to, subject, body, entries, callback, owner)
                                                   verschickt alles in Briefen zu je 12 Stapeln;
                                                   callback(ok, verschickteBriefe, übrigeStapel)
      Einträge: { bag, slot, itemID, count = nil|n (nur genau so große Stapel), split = nil|n (erst abteilen) }
      Queue.IsBusy(), Queue.IsAttaching(), Queue.Progress(), Queue.Stop(), Queue.SendSlotsEmpty(),
      Queue.FreeSendSlots() → Liste der freien Anhangplätze

    Textbriefe (vorher ezChat):
      Queue.SendLetter(to, subject, body, callback)  reiht einen reinen Textbrief ein.
      Queue.SendMoney(to, copper, subject, body, callback)  dasselbe mit Gold (ohne eigene Rückfrage:
                                                   die stellt das aufrufende Modul, z. B. ezMail).
      callback(ok, reason): ok = true nach MAIL_SEND_SUCCESS. Sonst ist reason die Fehlermeldung des
      Spiels oder "closed", "money", "timeout", "blocked", "error" – bei einem Goldbrief nach Ablauf der Frist
      "unclear" (Ausgang unklar, siehe unten).
      Goldbrief und Blizzards Sicherheitsabfrage (Prüfung vom 05.12.2026, P3-ezCore-08): Gilt der Empfänger als
      „Fremder“, schickt Blizzard Gold erst nach „Annehmen“ in seinem Dialog SEND_MONEY_TO_STRANGER ab (Forever-Quelle
      1.60.1.71309, Blizzard_SecureTransferUI.lua; Annehmen frühestens nach 3 s). Ein Goldbrief wartet darum
      SEND_TIMEOUT (90 s) wie die Anhang-Schlange, ein reiner Textbrief weiter TEXT_TIMEOUT. Läuft die Frist ab, ist der
      Ausgang offen: Grund "unclear" statt "timeout" (das Formular wird geleert, V-025). Kommt danach noch
      MAIL_SEND_SUCCESS, bevor ein anderer Brief hinausgeht oder das Postfenster schließt, ruft die Warteschlange den
      Rückruf ein zweites Mal mit ok = true (bei MAIL_FAILED mit false und Blizzards Fehler). Schickt in der Wartezeit
      ein anderer einen Brief (Blizzards Senden-Knopf, SendMail über hooksecurefunc beobachtet), endet der Goldbrief sofort
      mit "unclear" ohne spätere Zuordnung – die nächste Antwort gehört dem anderen Brief. Ob Addons die Ereignisse der
      Abfrage bekommen (SECURE_TRANSFER_CONFIRM_SEND_MAIL, SECURE_TRANSFER_CANCEL), ist ungeprüft: Queue.SecureSeen()
      zählt sie nur mit (Prüfschritt „goldabfrage“), die Frist hängt nicht daran.
      Sperre (ADDON_ACTION_BLOCKED/FORBIDDEN für SendMail): Textbriefe UND die Anhang-Schlange hören sofort auf
      (Grund "BLOCKED"; Prüfung auf Blizzards Regeln vom 17.11.2026, Risiko 10) – vorher wartete die Anhang-Schlange
      bis SEND_TIMEOUT (90 s).
      Gesendet wird nur bei offenem Postfenster, leerem Senden-Formular und ruhender Anhang-Warteschlange.
      Ein nur vorbelegter Empfänger (z. B. ezMails „letzten Empfänger eintragen“) stört nicht: er wird
      gemerkt und nach dem Senden wieder eingetragen.

    Nachricht MAIL_QUEUE_CHANGED bei jeder Änderung. owner: Modul-ns, dessen Print die Meldungen
    bekommt (Standard ezCore).
]]

local Queue = {}
Core.MailQueue = Queue

local ATTACH_DELAY = 0.15      -- Pause zwischen zwei Anhänge-Schritten
local LOCK_WAIT = 3            -- so lange auf einen gesperrten Gegenstand warten (nach dem Abteilen)
local CURSOR_WAIT = 3          -- hält der Spieler etwas am Mauszeiger, so lange warten
local LETTER_DELAY = 1         -- Pause zwischen zwei Briefen
local SEND_TIMEOUT = 90        -- Antwort des Servers (oder Bestätigung der Sicherheitsabfrage)
local TEXT_PAUSE = 2           -- Pause zwischen zwei Textbriefen
local TEXT_TIMEOUT = 15        -- Textbrief ohne Antwort: lieber nicht doppelt senden
local MONEY_TIMEOUT = SEND_TIMEOUT   -- Goldbrief: Blizzards Sicherheitsabfrage bei „Fremden“ läuft mit (P3-ezCore-08)
Queue.TEXT_TIMEOUT, Queue.MONEY_TIMEOUT = TEXT_TIMEOUT, MONEY_TIMEOUT

local function Changed() Core.Fire("MAIL_QUEUE_CHANGED") end

local function MaxSend() return ATTACHMENTS_MAX_SEND or 12 end

-- Wartet der Server noch auf einen Post-Befehl? EINE Stelle: Core.Mail.CommandPending (Mail.lua)
local CommandPending = Core.Mail.CommandPending

local function SendFrameShown()
    return SendMailFrame ~= nil and SendMailFrame:IsVisible()
end

local function FreeSendSlots()
    local free = {}
    for i = 1, MaxSend() do
        if not HasSendMailItem(i) then free[#free + 1] = i end
    end
    return free
end

-- Freie Anhangplätze des Briefs (Liste der Nummern) – auch für ezBags Umschalt+Rechtsklick (Stacks.lua)
Queue.FreeSendSlots = FreeSendSlots

function Queue.SendSlotsEmpty()
    for i = 1, MaxSend() do
        if HasSendMailItem(i) then return false end
    end
    return true
end

-- Freier Platz in einer normalen Tasche: ezCores Core.EmptyBagSlot (Bags.lua; ezBag verkauft Teilmengen damit)
local function EmptyBagSlot(used) return Core.EmptyBagSlot(used) end

---------------------------------------------------------------------------
-- Anhängen
---------------------------------------------------------------------------

local attachJob

function Queue.IsAttaching() return attachJob ~= nil end

local function FinishAttach()
    local job = attachJob
    if not job then return end
    attachJob = nil
    if job.ticker then job.ticker:Stop() end
    local left = {}
    for i = job.pos, #job.list do left[#left + 1] = job.list[i] end
    if job.done then ns.Try("Anhängen", job.done, left, job.stats) end
    Changed()
end

local function Skip(job, kind)
    job.stats[kind] = job.stats[kind] + 1
    job.pos = job.pos + 1
end

local function AttachStep()
    local job = attachJob
    if not job then return end
    if not SendFrameShown() then return FinishAttach() end
    if CursorHasItem() then
        job.cursorWait = job.cursorWait + ATTACH_DELAY
        if job.cursorWait > CURSOR_WAIT then FinishAttach() end
        return
    end
    job.cursorWait = 0

    local entry = job.list[job.pos]
    if not entry then return FinishAttach() end
    if job.unmailable[entry.itemID] then return Skip(job, "failed") end

    local info = C_Container.GetContainerItemInfo(entry.bag, entry.slot)
    if entry.splitTo and info == nil then
        -- gerade abgeteilt: Der Client meldet den neuen Platz leer, bis der Server das Abteilen bestätigt – warten
        -- (Spielbefund vom 22.11.2026: „verkaufen geht aber bei post nicht mehr, da legt der 8 statt 11 rein“ – der
        -- abgeteilte Rest wurde gleich als „fehlt“ übersprungen). Eigene Wartezeit, die Sperre danach zählt neu.
        entry.arriveWait = (entry.arriveWait or 0) + ATTACH_DELAY
        if entry.arriveWait > Core.SPLIT_ARRIVE_WAIT then
            entry.splitTo = nil
            Skip(job, "missing")
        end
        return
    end
    entry.splitTo = nil
    if not (info and info.itemID == entry.itemID) then return Skip(job, "missing") end
    if info.isLocked then
        entry.waited = (entry.waited or 0) + ATTACH_DELAY
        if entry.waited > LOCK_WAIT then Skip(job, "missing") end
        return
    end

    if entry.split and entry.split >= (info.stackCount or 0) then
        entry.split = nil                 -- teilen nicht nötig: der Stapel ist schon klein genug
    end
    if entry.split then
        local bag, slot = EmptyBagSlot(job.used)
        if not bag then return Skip(job, "missing") end
        C_Container.SplitContainerItem(entry.bag, entry.slot, entry.split)
        C_Container.PickupContainerItem(bag, slot)
        if CursorHasItem() then
            ClearCursor()
            return Skip(job, "missing")
        end
        job.used[bag * 1000 + slot] = true
        entry.bag, entry.slot, entry.count, entry.split, entry.waited = bag, slot, entry.split, nil, 0
        entry.splitTo, entry.arriveWait = true, 0
        return                            -- nächster Schritt hängt den neuen Stapel an, sobald er da und frei ist
    end
    if entry.count and info.stackCount ~= entry.count then return Skip(job, "missing") end

    local target = table.remove(job.free, 1)
    while target and HasSendMailItem(target) do target = table.remove(job.free, 1) end
    if not target then return FinishAttach() end   -- Plätze voll: Rest bleibt übrig

    C_Container.PickupContainerItem(entry.bag, entry.slot)
    if CursorHasItem() then
        ClickSendMailItemButton(target)
        if CursorHasItem() then
            ClearCursor()                  -- lässt sich nicht verschicken (z. B. gebunden): zurück in die Tasche
            table.insert(job.free, 1, target)
            job.unmailable[entry.itemID] = true
            return Skip(job, "failed")
        end
        job.stats.attached = job.stats.attached + 1
    end
    job.pos = job.pos + 1
end

-- Freie Anhangplätze werden zu Beginn reserviert: so wird nie ein belegter Platz getauscht.
function Queue.Attach(entries, done)
    if attachJob then return false end
    attachJob = {
        list = entries, pos = 1, done = done, free = FreeSendSlots(), used = {}, unmailable = {},
        cursorWait = 0, stats = { attached = 0, failed = 0, missing = 0 },
    }
    if #attachJob.free == 0 then
        FinishAttach()
        return true
    end
    Changed()
    AttachStep()
    -- Takt über ezCores Griff (#18c, 17.12.2026): Fehler mit Stapel in /ez fehler, von der Lastmessung gesehen
    if attachJob then attachJob.ticker = ns.Ticker(ATTACH_DELAY, AttachStep, nil, "MailQueue.AttachStep") end
    return true
end

---------------------------------------------------------------------------
-- Briefe mit Anhängen verschicken
---------------------------------------------------------------------------

local queue
local driver = CreateFrame("Frame")
driver:Hide()

function Queue.IsBusy() return queue ~= nil end

-- Laufender Brief und Gesamtzahl (für den Senden-Knopf).
function Queue.Progress()
    if not queue then return nil end
    return queue.sent + 1, queue.sent + math.ceil((#queue.list + queue.inLetter) / MaxSend())
end

-- Empfänger des laufenden Nachsendens (für Statuszeilen).
function Queue.Recipient()
    return queue and queue.to or nil
end

local PumpLetters

-- Grund für QUEUE_STOPPED: L.QUEUE_REASON_<Grund> (Kern/Locale.lua, deutsch und englisch; „BLOCKED“ = Sperre von
-- SendMail, Prüfung auf Blizzards Regeln vom 17.11.2026, Risiko 10), sonst der Grund selbst – etwa die Fehlermeldung
-- des Spiels.
local function ReasonText(reason)
    local key = "QUEUE_REASON_" .. tostring(reason)
    local text = L[key]
    if text == nil or text == key then text = tostring(reason) end
    return text
end

local function Finish(ok, reason)
    local q = queue
    if not q then return end
    queue = nil
    driver:Hide()
    if attachJob then
        attachJob.done = nil
        FinishAttach()
    end
    local left = #q.list
    local owner = q.owner or ns
    if ok then
        owner.Print(L.QUEUE_DONE:format(q.sent, q.to))
    else
        owner.Print(L.QUEUE_STOPPED:format(ReasonText(reason), q.sent, left + q.inLetter))
    end
    if q.skipped > 0 then owner.Print(L.QUEUE_SKIPPED:format(q.skipped)) end
    if q.callback then ns.Try("Nachsenden", q.callback, ok, q.sent, left) end
    Changed()
    PumpLetters(LETTER_DELAY)
end

local function NextLetter(q)
    if #q.list == 0 then return Finish(true) end
    if not SendFrameShown() and MailFrameTab_OnClick then MailFrameTab_OnClick(nil, 2) end
    if not SendFrameShown() then return Finish(false, "CLOSED") end
    -- Liegt schon etwas in den Anhangplätzen, käme es ungewollt mit: lieber anhalten.
    if not Queue.SendSlotsEmpty() then return Finish(false, "SLOTS") end

    local letter = {}
    while #letter < MaxSend() and #q.list > 0 do letter[#letter + 1] = table.remove(q.list, 1) end
    q.inLetter = #letter
    q.state = "attaching"
    Queue.Attach(letter, function(left, stats)
        if queue ~= q then return end
        -- Was nicht mehr passte, kommt in den nächsten Brief.
        for i = #left, 1, -1 do table.insert(q.list, 1, left[i]) end
        q.skipped = q.skipped + stats.failed + stats.missing
        q.inLetter = stats.attached
        if stats.attached > 0 then
            q.state = "send"
        elseif #left < #letter then
            q.state = "next"     -- diese Stapel waren weg oder nicht verschickbar: mit dem Rest weiter
        else
            Finish(false, "ATTACH")
        end
    end)
    Changed()
end

local textCurrent   -- Textbrief, auf dessen Antwort gerade gewartet wird

driver:SetScript("OnUpdate", function(_, elapsed)
    local q = queue
    if not q then return driver:Hide() end
    if not (MailFrame and MailFrame:IsShown()) then return Finish(false, "CLOSED") end
    q.wait = q.wait - elapsed
    if q.wait > 0 then return end

    if q.state == "next" then
        if CommandPending() or textCurrent then q.wait = 0.1 return end
        NextLetter(q)
    elseif q.state == "send" then
        if CommandPending() or CursorHasItem() then q.wait = 0.1 return end
        if SetSendMailCOD then SetSendMailCOD(0) end
        if SetSendMailMoney then SetSendMailMoney(0) end
        q.state = "waiting"
        q.since = GetTime()
        SendMail(q.to, q.subject, q.body)
        Changed()
    elseif q.state == "waiting" then
        if GetTime() - q.since > SEND_TIMEOUT then Finish(false, "TIMEOUT") end
        q.wait = 0.2
    end
end)

function Queue.Add(to, subject, body, entries, callback, owner)
    if queue or attachJob or not entries or #entries == 0 then return false end
    if not (MailFrame and MailFrame:IsShown()) then
        (owner or ns).Print(L.NEED_MAILBOX)
        return false
    end
    queue = {
        to = to, subject = subject, body = body or "", list = entries, callback = callback, owner = owner,
        sent = 0, inLetter = 0, skipped = 0, state = "next", wait = LETTER_DELAY,
    }
    driver:Show()
    Changed()
    return true
end

function Queue.Stop()
    if queue then Finish(false, "STOPPED") end
end

---------------------------------------------------------------------------
-- Textbriefe (vorher ezChat): nacheinander mit Pause, nur bei freiem Formular
---------------------------------------------------------------------------

local letters = {}          -- wartende Textbriefe { to, subject, body, callback }
local lastError
local busyUntil = 0
local pumpScheduled = false
local restoreName           -- vorbelegter Empfänger, der nach dem Senden zurück ins Feld kommt

function Queue.LettersWaiting() return #letters + (textCurrent and 1 or 0) end

-- Geht der gerade gesendete Brief auf einen Textbrief der Warteschlange zurück (nicht auf den Spieler)?
function Queue.IsSendingText() return textCurrent ~= nil end

local function Done(letter, ok, reason)
    if letter and type(letter.callback) == "function" then
        ns.Try("SendLetter", letter.callback, ok, reason)
    end
end

-- Alle wartenden Textbriefe mit Grund abbrechen (Postfenster zu, kein Geld, blockiert …).
-- V-025: Ein Goldbrief, der nicht hinausging, darf seinen Betrag nicht im Formular lassen – sonst meldet
-- Mail.FormIdle „belegt“ und die Textbriefe dahinter warten für immer.
local function ClearLetterMoney(letter)
    if letter and letter.money and type(SetSendMailMoney) == "function" then pcall(SetSendMailMoney, 0) end
end

-- currentReason: Grund für den gerade gesendeten Brief, wenn er ein anderer ist als für die wartenden ("unclear")
-- keepForm: das Formular gehört schon einem anderen Brief (Senden des Spielers) – den Betrag darin nicht anfassen
local function FailAll(reason, currentReason, keepForm)
    local list, letter = letters, textCurrent
    letters, textCurrent = {}, nil
    if not keepForm then ClearLetterMoney(letter) end
    if letter then Done(letter, false, currentReason or reason) end
    for _, item in ipairs(list) do Done(item, false, reason) end
    if letter or #list > 0 then Changed() end
end

-- Goldbrief mit offenem Ausgang (P3-ezCore-08): Frist abgelaufen, Blizzards Sicherheitsabfrage womöglich noch offen.
-- Gilt bis zur nächsten Antwort des Servers, bis ein anderer Brief hinausgeht (jeder SendMail-Aufruf, auch Blizzards
-- eigener Senden-Knopf – über hooksecurefunc, Leitlinie 5) oder bis das Postfenster schließt.
local unclear
local hookedSend               -- Blizzards SendMail nach dem Einhängen (einmal je Fassung)
local pumping                  -- Marke: der SendMail-Aufruf kommt aus Pump (eigener Textbrief)
local pumpSeen                 -- der Hook lief beim letzten eigenen Aufruf mit

local function ForgetUnclear() unclear = nil end

-- Jeder SendMail-Aufruf, der nicht aus Pump stammt (Blizzards Senden-Knopf, ein anderes Addon, die Anhang-Schlange),
-- schickt einen anderen Brief. Wartet in dem Moment noch ein Goldbrief – Blizzards Sicherheitsabfrage für „Fremde“ kann
-- bis zu MONEY_TIMEOUT offen sein, und ihr „Ablehnen“ meldet nichts –, gehört die nächste Antwort des Servers diesem
-- anderen Brief: Der Goldbrief endet sofort mit „unclear“, ohne spätere Zuordnung (Gegenprüfung P3-ezCore-R1-1).
-- Wartende Briefe dahinter enden wie nach der Frist mit „timeout“; das Formular (der Betrag des Spielers) bleibt.
local function OnSendMail()
    if pumping then pumpSeen = true return end
    ForgetUnclear()
    local letter = textCurrent
    if not (letter and letter.money) then return end
    restoreName = nil
    FailAll("timeout", "unclear", true)
end

-- Einhängen gleich beim Laden (hooksecurefunc, Leitlinie 5) und noch einmal, falls der Hook beim eigenen Aufruf in Pump
-- nicht mitlief (SendMail wurde ersetzt) – nicht bei jedem Aufruf, sonst hinge er hinter fremden Hooks doppelt.
local function WatchSends()
    local fn = rawget(_G, "SendMail")
    if type(fn) ~= "function" or fn == hookedSend or type(hooksecurefunc) ~= "function" then return end
    hooksecurefunc("SendMail", OnSendMail)
    hookedSend = rawget(_G, "SendMail")
end
WatchSends()

-- Der Hook hängt schon (beim Laden, sonst nach dem Aufruf in Pump): hier nicht noch einmal einhängen – hinter ezMails
-- eigenem Hook auf SendMail sähe WatchSends eine neue Fassung und hinge doppelt.
local function Unclear(letter)
    FailAll("timeout", "unclear")
    unclear = letter
end

function Queue.UnclearLetter() return unclear ~= nil end

local function RestoreName()
    local name = restoreName
    restoreName = nil
    local box = _G.SendMailNameEditBox
    if name and box and Core.Mail.FieldText(box) == "" and not (box.HasFocus and box:HasFocus()) then
        box:SetText(name)
    end
end

local function Pump()
    if not Core.Mail.IsOpen() or textCurrent or #letters == 0 then return end
    local wait = busyUntil - GetTime()
    if wait > 0 then return PumpLetters(wait + 0.1) end
    -- Nachsenden mit Anhängen hat Vorrang.
    if queue or attachJob or CommandPending() then return PumpLetters(1) end
    if not Core.Mail.FormIdle(true) then return PumpLetters(3) end
    local price = Core.Mail.Postage()   -- eine Stelle fürs Porto (V-062)
    local nextMoney = letters[1].money or 0
    if GetMoney() < price + nextMoney then
        if nextMoney > 0 then
            -- nur dieser Goldbrief scheitert; Textbriefe danach laufen weiter
            Done(table.remove(letters, 1), false, "money")
            Changed()
            return PumpLetters(0.1)
        end
        return FailAll("money")
    end

    local letter = table.remove(letters, 1)
    if letter.money then
        local okMoney, set = pcall(SetSendMailMoney, letter.money)
        if not okMoney or set == false then
            pcall(SetSendMailMoney, 0)
            Done(letter, false, "money")
            Changed()
            return PumpLetters(0.1)
        end
    end
    textCurrent, lastError = letter, nil
    unclear = nil                  -- ein neuer Brief geht hinaus: die nächste Antwort gehört ihm
    local nameText = Core.Mail.FieldText(_G.SendMailNameEditBox)
    restoreName = nameText ~= "" and nameText or nil
    pumping, pumpSeen = true, false
    local ok, err = pcall(SendMail, letter.to, letter.subject, letter.body)
    pumping = false
    if ok and not pumpSeen then WatchSends() end   -- Hook fehlt (SendMail ersetzt): für die Wartezeit einhängen
    if not ok then
        if letter.money then pcall(SetSendMailMoney, 0) end
        textCurrent = nil
        restoreName = nil
        ns.Error(err, "SendLetter")
        Done(letter, false, "error")
        busyUntil = GetTime() + TEXT_PAUSE
        return PumpLetters(TEXT_PAUSE + 0.1)
    end
    Changed()
    -- Keine Antwort vom Server: lieber nicht doppelt senden, für diesen Besuch aufhören. Ein Goldbrief wartet länger
    -- (Blizzards Sicherheitsabfrage) und gilt danach als „unklar“, nicht als „nicht verschickt“.
    C_Timer.After(letter.money and MONEY_TIMEOUT or TEXT_TIMEOUT, function()
        if textCurrent ~= letter then return end
        if letter.money then return Unclear(letter) end
        FailAll("timeout")
    end)
end

PumpLetters = function(delay)
    if pumpScheduled or #letters == 0 then return end
    pumpScheduled = true
    C_Timer.After(delay or 0.5, function()
        pumpScheduled = false
        local ok, err = pcall(Pump)
        if not ok then ns.Error(err, "SendLetter") end
    end)
end

function Queue.SendLetter(to, subject, body, callback, money)
    if not Core.Mail.IsOpen() or type(SendMail) ~= "function" then
        Done({ callback = callback }, false, "closed")
        return
    end
    letters[#letters + 1] = { to = to, subject = subject, body = body, callback = callback, money = money }
    Changed()
    PumpLetters(0.1)
end

-- Gold verschicken (Kupfer, ganze Zahl > 0). Die Rückfrage stellt das aufrufende Modul vorher selbst.
function Queue.SendMoney(to, copper, subject, body, callback)
    copper = Core.Num(copper)
    if not copper or copper <= 0 or copper ~= math.floor(copper) or type(SetSendMailMoney) ~= "function" then
        Done({ callback = callback }, false, "money")
        return
    end
    Queue.SendLetter(to, subject or "", body or "", callback, copper)
end

---------------------------------------------------------------------------
-- Antworten des Servers: erst das Nachsenden, dann die Textbriefe
---------------------------------------------------------------------------

ns.On("MAIL_SEND_SUCCESS", function()
    local q = queue
    if q and q.state == "waiting" then
        q.sent = q.sent + 1
        q.inLetter = 0
        q.state = "next"
        q.wait = LETTER_DELAY
        Changed()
        return
    end
    if textCurrent then
        local letter = textCurrent
        textCurrent = nil
        busyUntil = GetTime() + TEXT_PAUSE
        C_Timer.After(0, RestoreName)   -- Blizzard leert das Formular nach dem Senden
        Done(letter, true)
        Changed()
        PumpLetters(TEXT_PAUSE + 0.1)
        return
    end
    -- Goldbrief mit offenem Ausgang: Blizzards Sicherheitsabfrage wurde nach der Frist doch angenommen (P3-ezCore-08)
    if unclear then
        local letter = unclear
        unclear = nil
        Done(letter, true, "late")
        Changed()
    end
end)

ns.On("MAIL_FAILED", function()
    if queue and queue.state == "waiting" then return Finish(false, "FAILED") end
    if textCurrent then
        local letter = textCurrent
        textCurrent = nil
        ClearLetterMoney(letter)
        busyUntil = GetTime() + TEXT_PAUSE
        C_Timer.After(0, RestoreName)
        Done(letter, false, lastError or "error")
        Changed()
        PumpLetters(TEXT_PAUSE + 0.1)
        return
    end
    if unclear then
        local letter = unclear
        unclear = nil
        Done(letter, false, lastError or "error")
        Changed()
    end
end)

ns.On("UI_ERROR_MESSAGE", function(_, _, message)
    if (textCurrent or unclear) and type(message) == "string" and Core.Usable(message) then lastError = message end
end)

Core.Listen("MAILBOX_CLOSED", function()
    if queue then Finish(false, "CLOSED") end
    if attachJob then FinishAttach() end
    restoreName = nil
    unclear = nil
    FailAll("closed")
end)

---------------------------------------------------------------------------
-- Ereignisse von Blizzards Sicherheitsabfrage mitzählen (P3-ezCore-08): ob Addon-Rahmen sie bekommen und ob beim
-- „Ablehnen“ überhaupt eines kommt, ist ungeprüft (Blizzards Ablehnen-Knopf ruft für SEND_MONEY_TO_STRANGER kein
-- Abbrechen, nur Hide). Gezählt, nicht genutzt – erst nach der Messung im Spiel (Prüfschritt „goldabfrage“) darf die
-- Frist daran hängen. Ein Ereignis, das der Client nicht kennt, meldet Core.RegisterEvent mit false.
-- Ebenso gezählt: die Abfrage beim Nehmen von Gold eines möglichen Fremden (SECURE_TRANSFER_CONFIRM_TAKE_MAIL_MONEY,
-- Blizzard_SecureTransferUI.lua, Dialog TAKE_MONEY_FROM_STRANGER; Prüfung vom 05.12.2026, P3-ezMail-06, ezMails
-- Prüfschritt „postgold“), dazu je Ereignis, ob beim Eintreffen ein Post-Befehl lief (Mail.CommandPending).
--   Queue.SecureSeen() → { [ereignis] = { registered = true|false, n = Anzahl, at = Core.Uptime() des letzten,
--                          pending = true|false beim letzten } }
---------------------------------------------------------------------------

Queue.SECURE_EVENTS = { "SECURE_TRANSFER_CONFIRM_SEND_MAIL", "SECURE_TRANSFER_CANCEL",
    "SECURE_TRANSFER_CONFIRM_TAKE_MAIL_MONEY" }
local secureSeen = {}
for _, event in ipairs(Queue.SECURE_EVENTS) do
    local seen = { n = 0 }
    secureSeen[event] = seen
    seen.registered = Core.RegisterEvent(Core.name, event, function()
        seen.n = seen.n + 1
        seen.at = Core.Uptime()
        seen.pending = Core.Mail.CommandPending() and true or false
    end) == true
end

function Queue.SecureSeen()
    local out = {}
    for event, s in pairs(secureSeen) do
        out[event] = { registered = s.registered, n = s.n, at = s.at, pending = s.pending }
    end
    return out
end

-- Blockiert das Spiel SendMail für ein Addon, warten dessen Textbriefe auf einen Tastendruck. Die Anhang-Schlange hört
-- ebenso sofort auf (Risiko 10 der Prüfung vom 17.11.2026; damit auch ezCrafts „Alle verschicken“, Risiko 23): kein
-- weiterer Brief ohne neuen Klick, Meldung mit dem Grund L.QUEUE_REASON_BLOCKED (Kern/Locale.lua).
local function OnBlocked(_, addon, func)
    if addon ~= Core.name then return end
    if func and not tostring(func):find("SendMail", 1, true) then return end
    if queue then Finish(false, "BLOCKED") end
    if textCurrent or #letters > 0 then FailAll("blocked") end
end
ns.On("ADDON_ACTION_BLOCKED", OnBlocked)
ns.On("ADDON_ACTION_FORBIDDEN", OnBlocked)

-- Eine Statuszeile (z. B. für /ezm status).
function Queue.StatusLine()
    if queue then
        local current, total = Queue.Progress()
        return L.STATUS_QUEUE:format(L.STATUS_QUEUE_RUNNING:format(current, total, queue.to))
    end
    local text = attachJob and L.STATUS_QUEUE_ATTACHING or L.STATUS_QUEUE_IDLE
    if Queue.LettersWaiting() > 0 then text = text .. ", " .. L.STATUS_QUEUE_LETTERS:format(Queue.LettersWaiting()) end
    return L.STATUS_QUEUE:format(text)
end
