-- Leinheal'n – Einrichtungs-Dialog: in ein paar Klicks zum passenden Aufbau fuer diesen Charakter
local ADDON, ns = ...

local GOLD = { 0.96, 0.78, 0.3 }
local f
local step, answers = 1, {}

local function Backdrop(fr, r, g, b, a, er, eg, eb, ea)
    fr:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
    fr:SetBackdropColor(r, g, b, a)
    fr:SetBackdropBorderColor(er or 0, eg or 0, eb or 0, ea or 1)
end

local function CharName() return UnitName("player") or "Charakter" end

-- Schritte: jede Antwort hat Wert, Beschriftung und eine kurze Erklaerung
local STEPS = {
    {
        key = "style",
        title = "Wie spielst du %s?",
        text = "Damit stelle ich ein, wie viel Leinheal'n anzeigt. Alles lässt sich später unter den Optionen ändern.",
        options = {
            { "heal", "Heiler", "Alle Felder bei allen Mitspielern, Klick-Belegung an – zum Heilen, Buffen und Reinigen." },
            { "plain", "Schlicht (Schaden / Tank)", "Nur Lebensbalken für die Mitspieler. Felder nur bei dir, ein Klick wählt die Person nur aus." },
            { "self", "Ich stelle selbst ein", "Nichts wird geändert. Der Dialog schließt sich." },
        },
    },
    {
        key = "selfRow",
        title = "Deine eigene Zeile",
        text = "Deine Zeile kann bei der Gruppe bleiben oder sich lösen. Gelöst ziehst du sie bei offenen Optionen frei an jede Stelle – sie bleibt auch allein und im Schlachtzug da.",
        options = {
            { false, "Bei der Gruppe lassen", "Deine Zeile steht wie bisher ganz oben in der Gruppe." },
            { true, "Lösen und frei verschieben", "Gut, wenn du deine Buffs, Zauber und Zähler z. B. mittig unter der Figur haben willst." },
        },
    },
    {
        key = "others",
        title = "Wie sollen die Mitspieler aussehen?",
        text = "Deine Zeile bleibt groß. Für die anderen kannst du Platz sparen.",
        options = {
            { "list", "Liste", "Alle untereinander, so groß wie deine Zeile." },
            { "grid2", "Gitter – 2 nebeneinander", "Halb so breite Kästen, zwei pro Reihe." },
            { "grid4", "Gitter – 4 nebeneinander", "Schmale Kästen, alle in einer Reihe unter dir." },
            { "compact", "Kompakt", "Untereinander, aber flach – nur Name und Leben." },
        },
    },
    {
        key = "pets",
        title = "Begleiter anzeigen?",
        text = "Dämonen, Tiere und andere Begleiter bekommen eigene kleine Balken unter der Gruppe. Nützlich für Hexer und Jäger – und für Heiler, wenn das Tier tankt.",
        options = {
            { true, "Ja, Begleiter zeigen", "Klick-Belegung gilt auch für die Begleiter." },
            { false, "Nein", "Nur Spieler." },
        },
    },
    {
        key = "profile",
        title = "Fertig – wohin speichern?",
        text = "",
        options = {
            { "new", "Eigenes Profil für %s", "Empfohlen: deine anderen Charaktere behalten ihre Einstellungen." },
            { "current", "Aktuelles Profil ändern (%p)", "Ändert das Profil, das gerade geladen ist – auch für andere Charaktere, die es nutzen." },
        },
    },
}

local function Fmt(t)
    return (t:gsub("%%s", CharName()):gsub("%%p", ns.CurrentProfile and ns.CurrentProfile() or "Standard"))
end

local function Summary()
    local names = {
        heal = "Heiler", plain = "Schlicht",
        list = "Liste", grid2 = "Gitter 2", grid4 = "Gitter 4", compact = "Kompakt",
    }
    return "Aufbau: " .. (names[answers.style] or "?")
        .. " · Eigene Zeile: " .. (answers.selfRow and "gelöst" or "bei der Gruppe")
        .. " · Mitspieler: " .. (names[answers.others] or "?")
        .. " · Begleiter: " .. (answers.pets and "ja" or "nein")
end

local function Apply()
    if InCombatLockdown() then ns.Print("Im Kampf nicht möglich – bitte danach noch einmal."); return false end
    if answers.profile == "new" then
        local name = CharName()
        if ns.ProfileList then
            local exists = false
            for _, p in ipairs(ns.ProfileList()) do if p == name then exists = true end end
            if exists then ns.SetProfile(name) else ns.SaveProfileAs(name) end
        end
    end
    local db = ns.db
    if answers.style == "heal" then
        db.clickCast = true
        db.fieldsSelfOnly = false
    elseif answers.style == "plain" then
        db.clickCast = false
        db.fieldsSelfOnly = true
    end
    db.selfRow = answers.selfRow and true or false
    db.showPets = answers.pets and true or false
    db.layouts["5"].othersMode = answers.others or "list"
    ns.cdb.setupDone = true
    ns.ApplySettings()
    if ns.RefreshActions then ns.RefreshActions() end
    ns.Print("Eingerichtet. Ändern kannst du alles unter Optionen → Meine Zeile & Begleiter.")
    return true
end

local function Close(done)
    if done and ns.cdb then ns.cdb.setupDone = true end
    f:Hide()
end

local Render
local function Choose(value)
    local s = STEPS[step]
    answers[s.key] = value
    if s.key == "style" and value == "self" then Close(true); return end
    if step < #STEPS then
        step = step + 1
        Render()
    else
        if Apply() then Close(true) end
    end
end

local function Create()
    f = CreateFrame("Frame", "LeinhealnSetup", UIParent, "BackdropTemplate")
    f:SetSize(460, 360)
    f:SetPoint("CENTER", 0, 60)
    f:SetFrameStrata("DIALOG")
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    f:SetClampedToScreen(true)
    Backdrop(f, 0.07, 0.07, 0.09, 0.97, GOLD[1], GOLD[2], GOLD[3], 0.8)
    tinsert(UISpecialFrames, "LeinhealnSetup")

    f.head = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    f.head:SetPoint("TOPLEFT", 16, -12)
    f.head:SetTextColor(0.6, 0.6, 0.6)

    f.title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    f.title:SetPoint("TOPLEFT", 16, -30)
    f.title:SetWidth(428)
    f.title:SetJustifyH("LEFT")
    f.title:SetTextColor(GOLD[1], GOLD[2], GOLD[3])

    f.text = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    f.text:SetPoint("TOPLEFT", f.title, "BOTTOMLEFT", 0, -8)
    f.text:SetWidth(428)
    f.text:SetJustifyH("LEFT")

    f.opts = {}
    for i = 1, 4 do
        local b = CreateFrame("Button", nil, f, "BackdropTemplate")
        b:SetSize(428, 46)
        Backdrop(b, 0.12, 0.12, 0.15, 1, 0.3, 0.3, 0.34, 1)
        b.label = b:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        b.label:SetPoint("TOPLEFT", 10, -7)
        b.desc = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        b.desc:SetPoint("TOPLEFT", b.label, "BOTTOMLEFT", 0, -3)
        b.desc:SetWidth(408)
        b.desc:SetJustifyH("LEFT")
        b.desc:SetTextColor(0.75, 0.75, 0.75)
        b:SetScript("OnEnter", function(self) self:SetBackdropBorderColor(GOLD[1], GOLD[2], GOLD[3], 1) end)
        b:SetScript("OnLeave", function(self) self:SetBackdropBorderColor(0.3, 0.3, 0.34, 1) end)
        b:SetScript("OnClick", function(self) Choose(self.value) end)
        f.opts[i] = b
    end

    f.back = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    f.back:SetSize(90, 22)
    f.back:SetPoint("BOTTOMLEFT", 14, 12)
    f.back:SetText("Zurück")
    f.back:SetScript("OnClick", function() if step > 1 then step = step - 1; Render() end end)

    f.skip = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    f.skip:SetSize(110, 22)
    f.skip:SetPoint("BOTTOMRIGHT", -14, 12)
    f.skip:SetText("Überspringen")
    f.skip:SetScript("OnClick", function() Close(true) end)
end

Render = function()
    local s = STEPS[step]
    f.head:SetText("Leinheal'n einrichten · Schritt " .. step .. " von " .. #STEPS)
    f.title:SetText(Fmt(s.title))
    f.text:SetText(s.key == "profile" and Summary() or Fmt(s.text))
    local y = -30 - f.title:GetStringHeight() - 8 - f.text:GetStringHeight() - 14
    for i, b in ipairs(f.opts) do
        local o = s.options[i]
        if o then
            b.value = o[1]
            b.label:SetText(Fmt(o[2]))
            b.desc:SetText(Fmt(o[3]))
            b:ClearAllPoints()
            b:SetPoint("TOPLEFT", 16, y)
            y = y - 52
            b:Show()
        else
            b:Hide()
        end
    end
    f:SetHeight(math.max(260, -y + 50))
    f.back:SetShown(step > 1)
end

function ns.ShowSetup()
    if InCombatLockdown() then ns.Print("Im Kampf nicht möglich."); return end
    if not f then Create() end
    step, answers = 1, {}
    Render()
    f:Show()
end

-- Neuer Charakter (noch kein Profil gewaehlt): Dialog einmal von selbst anbieten
local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_LOGIN")
ev:SetScript("OnEvent", function()
    C_Timer.After(5, function()
        if ns.isNewChar and ns.cdb and not ns.cdb.setupDone and not InCombatLockdown() then ns.ShowSetup() end
    end)
end)
