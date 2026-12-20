local Core = ezCore

--[[
    Wortschatz der Zwecke: Core.Content (Paket S4 der SSOT/DRY-Prüfung vom 02.12.2026, Fund F7 in
    docs/roadmap/uebergreifend.md). Eine Stelle für die Zwecke einer Talentverteilung – die Antworten auf ezTalents
    Frage „Wofür?“ –, ihre Reihenfolge, ihre Gruppen und ihre Namen. Vorher standen die Zwecke von Hand in ezTalent
    (Advice.QUESTIONS.content, Advice.RELATED, die Gruppen in UI.PresetWhy), ezGear (Schlüssel von Value.ENEMY_LEVEL,
    Value.SOLO_CONTENT) und tools/talent_sim.lua (Werte von M.STYLE_PURPOSE), die Namen dreimal und verschieden
    („Raid“ in ezTalent, „Schlachtzug“ in ezGear). Ohne Abhängigkeiten beim Laden: die Werkzeuge laden die Datei über
    tools/kern.lua.

    Was ein Modul mit einem Zweck tut, bleibt im Modul: talent_sim M.STYLE_PURPOSE (Zwecke je Stil eines Inhalts), ezTalent
    UI.PRESET_GAP_PURPOSES (Zwecke, deren Lücke die Liste „Vorlagen“ nennt). Prüfungen stellen sicher, dass diese
    Listen nur Zwecke von hier nennen und Value.ENEMY_LEVEL jeden kennt (sonst fiele ein neuer Zweck in ezGear still auf
    die eigene Stufe zurück).

    Rollen (tank, healer, hybrid) stehen in purpose einer Verteilung neben den Zwecken, sind aber keine Antwort auf
    „Wofür?“ und bleiben in ezTalent (PRESET_PURPOSE_<Rolle>).

    Felder je Eintrag:
      key     Zweck; so gespeichert als Antwort „Wofür?“ (ezTalentDB.chars[<Charakter>].advice.content) – ein Schlüssel
              bleibt, sonst verlöre der Spieler seine Antwort
      group   verwandte Zwecke: "alone" (allein unterwegs: Leveln, Solo) oder "group" (in der Gruppe: Dungeon, Raid);
              ohne Gruppe (PvP) hat ein Zweck keinen verwandten
      enemy   Gegnerstufe: so viele Stufen über deiner (Entscheidung des Nutzers vom 30.11.2026 „Nach Spielweise
              (Empfohlen)“, eine Annahme). Bis 15.12.2026 stand sie in ezGear (Value.ENEMY_LEVEL, das jetzt hier liest);
              seitdem liest sie auch ezTalent (Trefferobergrenze, Talentvorschläge je Charakter, Teil 4) – Leitlinie 2

      Content.LIST           Einträge in der Reihenfolge der Anzeige (ezTalents Auswahl „Wofür?“)
      Content.Keys()         → neue Liste der Schlüssel in dieser Reihenfolge
      Content.Get(key)       → Eintrag | nil
      Content.Is(key)        → true, wenn key ein Zweck ist
      Content.Group(key)     → Gruppe | nil
      Content.Related(key)   → der andere Zweck derselben Gruppe | nil (ezTalent Advice.RELATED: zählt halb)
      Content.InGroup(group) → neue Tabelle { [Zweck] = true } aller Zwecke der Gruppe (ezGear Value.SOLO_CONTENT)
      Content.EnemyLevel(key) → Gegnerstufe über deiner (0 … 3) | nil, wenn key kein Zweck ist
      Content.EnemyLevels()  → neue Tabelle { [Zweck] = Gegnerstufe } (ezGear Value.ENEMY_LEVEL)
      Content.Name(key)      → Name des Zwecks (Text CONTENT_<Zweck> in ezCores Locale, Kern/Locale.lua) | nil, wenn
                               key kein Zweck ist oder ezCore keine Texte hat (Werkzeuge über tools/kern.lua)
    Namen: einer je Zweck (Entscheidung des Nutzers vom 02.12.2026 „Ja, ein Name“); die alten Texte der Module
    (ADVICE_content_<Zweck>, PRESET_PURPOSE_<Zweck> in ezTalent, ENEMY_<Zweck> in ezGear) leiten hierher weiter.
    Ein neuer Zweck: hier ein Eintrag mit Gegnerstufe (enemy), dazu CONTENT_<Zweck> (deutsch und englisch); die Prüfungen nennen jede fehlende Stelle (ezCore/Tests/zweck_test.lua,
    ezGear/Tests/zweck0312_test.lua, ezTalent/Tests/zweck0312.lua, tools/Tests/talent_sim_test.lua).
]]

local C = {}
Core.Content = C

C.LIST = {
    { key = "leveling", group = "alone", enemy = 0 },
    { key = "solo", group = "alone", enemy = 0 },
    { key = "dungeon", group = "group", enemy = 1 },
    { key = "raid", group = "group", enemy = 3 },
    { key = "pvp", enemy = 0 },
}

local BY_KEY = {}
for _, e in ipairs(C.LIST) do BY_KEY[e.key] = e end

function C.Keys()
    local out = {}
    for i, e in ipairs(C.LIST) do out[i] = e.key end
    return out
end

function C.Get(key)
    return key ~= nil and BY_KEY[key] or nil
end

function C.Is(key)
    return C.Get(key) ~= nil
end

function C.Group(key)
    local e = C.Get(key)
    return e and e.group or nil
end

function C.Related(key)
    local group = C.Group(key)
    if not group then return nil end
    for _, e in ipairs(C.LIST) do
        if e.group == group and e.key ~= key then return e.key end
    end
    return nil
end

function C.InGroup(group)
    local out = {}
    for _, e in ipairs(C.LIST) do
        if group ~= nil and e.group == group then out[e.key] = true end
    end
    return out
end

function C.EnemyLevel(key)
    local e = C.Get(key)
    return e and e.enemy or nil
end

function C.EnemyLevels()
    local out = {}
    for _, e in ipairs(C.LIST) do out[e.key] = e.enemy end
    return out
end

function C.Name(key)
    if not C.Is(key) then return nil end
    local L = Core.L
    return L and L["CONTENT_" .. key] or nil
end
