local _, ns = ...

-- Schnittstelle für andere Module: ezCore.API("ezMacro") liefert diese Tabelle (nil, wenn ezMacro nicht
-- geladen ist – also immer prüfen). Beschreibung je Schlüssel unten.
ns.API = {
    -- Emotes bietet die Schnittstelle nicht an: ezCore.EmoteCommand / ezCore.PerformEmote direkt aufrufen.

    -- Ansagen (z. B. ezMap: Klick auf einen Schlachtfeld-Timer sagt „Hof in 0:45“ an). Nur auf einen Klick des
    -- Spielers hin aufrufen – nichts automatisch senden.
    -- Announce(text, kind) → true, chatType | false, "empty" | "alone" | "locked" | "failed"
    --   kind: "warn" (Raidwarnung, wenn der Spieler darf) oder "group" (Standard); %t = Ziel, %z = Gebiet
    Announce = function(text, kind) return ns.Announce.Send(kind or "group", text) end,
    -- AnnounceChannel(kind) → "RAID_WARNING" | "RAID" | "INSTANCE_CHAT" | "PARTY" | nil (allein)
    AnnounceChannel = function(kind) return ns.Announce.Channel(kind or "group") end,

    -- Leisten-Profile. Seit dem Architektur-Review 22.11.2026 ein Dienst in ezCore (ezCore.BarProfiles), den ezBars
    -- direkt nutzt; diese Aufrufe bleiben unter ihren Namen und leiten über ns.Profiles dorthin weiter. slots: Liste
    -- von Aktionsplätzen, nil = alle (ezCore.ActionSlots.USABLE: 1–120 und 145–180; 121–144 nie).
    -- ProfileNames() → { "Name", … } sortiert
    ProfileNames = function() return ns.Profiles.Names() end,
    -- ProfileList() → { { name, class, saved = Zeit, slots = Anzahl, macros = Anzahl, partial }, … } sortiert
    ProfileList = function()
        local list = {}
        for _, name in ipairs(ns.Profiles.Names()) do
            local profile = ns.Profiles.Get(name)
            local slots, macros = ns.Profiles.Count(profile)
            list[#list + 1] = { name = name, class = profile.class, saved = profile.time, slots = slots,
                macros = macros, partial = profile.partial == true }
        end
        return list
    end,
    -- OpenProfiles() → öffnet ezMacros Werkzeug „Leisten-Profile“ (Makro-Browser, Reiter „Werkzeuge“)
    OpenProfiles = function()
        local tool = ns.Tools.Get("profiles")
        if tool then ns.Browser.ShowEntry(tool) end
        return tool ~= nil
    end,
    -- SaveProfile(name, slots) → Profil (überschreibt ein gleichnamiges; die Reihenfolge von slots wird mitgespeichert)
    SaveProfile = function(name, slots) return ns.Profiles.Save(name, { slots = slots }) end,
    -- LoadProfile(name, slots, opts) → true, wenn die Rückfrage gezeigt bzw. ausgeführt wurde.
    -- opts: macros, bindings, clearEmpty (Standard: Einstellungen von ezMacro); byOrder = true legt den k-ten
    -- gespeicherten Platz auf slots[k] (Leiste liegt auf einem anderen Charakter auf anderen Plätzen)
    LoadProfile = function(name, slots, opts)
        opts = opts or {}
        opts.slots = slots
        return ns.Profiles.Load(name, opts)
    end,
    -- Leisten-Makros für ezBars' Leisten-Layout (BarGoods.lua, 19.12.2026): die Gebrauchsgüter, die auf Blizzards
    -- Aktionsleiste 5 kommen – Essen, Trinken, Heiltrank, Verband, Ruhestein, Reittier und die Ein-Klick-Makros der
    -- eigenen Klasse.
    -- BarMacros() → { { key, name (Makroname, bei "ready" der heutige), state, why (Text zum Zustand | nil), exists,
    --   class (Klassen-Gut), updates (false: ezMacro hält es nicht aktuell – Schalter aus) }, … } in
    --   der Reihenfolge auf der Leiste; nur gelesen. state: "ready" (vorhanden), "create" (fehlt, ließe sich anlegen),
    --   "taken" (eigenes Makro des Spielers unter dem Namen – ezBars legt es unverändert ab, ezMacro fasst es nicht an),
    --   "nothing" (nichts Passendes in den Taschen …), "full"
    --   (Makroplätze voll), "api"
    BarMacros = function() return ns.BarGoods.List() end,
    -- EnsureBarMacro(key) → Name, Index | nil, Grund, Text – findet das Leisten-Makro oder legt es an. Nur außerhalb
    --   des Kampfes und ohne Rückfrage: nur nach einer eigenen Rückfrage des Aufrufers rufen (ezBars: „Ablegen“)
    EnsureBarMacro = function(key) return ns.BarGoods.Ensure(key) end,
    -- CaptureSlots(slots) → { [slot] = { kind, id, name, body … }, order = { slots … } }: Inhalt ohne Speichern
    CaptureSlots = function(slots)
        local data = ns.Profiles.Capture(slots)
        if slots then
            data.order = {}
            for index, slot in ipairs(slots) do data.order[index] = slot end
        end
        return data
    end,
}
