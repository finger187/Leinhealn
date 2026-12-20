-- Leinheal'n – Meldungen: Reinigen, Buff-Waechter, Waffenoel, Reagenzien, Buff-Check
local ADDON, ns = ...

local issecret = issecretvalue or function() return false end

ns.COLORS = {
    rot = { 1, 0.25, 0.25 }, gelb = { 1, 0.85, 0.1 }, orange = { 1, 0.55, 0.1 },
    weiss = { 1, 1, 1 }, gruen = { 0.3, 1, 0.3 }, blau = { 0.4, 0.7, 1 },
}
ns.COLOR_LIST = {
    { "rot", "rot" }, { "gelb", "gelb" }, { "orange", "orange" },
    { "weiss", "weiß" }, { "gruen", "grün" }, { "blau", "blau" },
}

local cleanseFrame, alertFrame
local editing = false
local lastCount, lastSound = 0, 0
local missTimer, shownUntil = {}, {}
local checkLines, checkUntil = nil, 0

---------------------------------------------------------------------------
-- Meldungsfenster
---------------------------------------------------------------------------
local function MakeMsgFrame(name, posKey, defaultY, gripText, height)
    local f = CreateFrame("Frame", name, UIParent)
    f:SetSize(520, height)
    f:SetMovable(true)
    f:SetClampedToScreen(true)
    f:SetFrameStrata("HIGH")
    f.posKey, f.defaultY = posKey, defaultY
    f.bg = f:CreateTexture(nil, "BACKGROUND")
    f.bg:SetAllPoints()
    f.bg:SetColorTexture(0, 0, 0, 0.35)
    f.bg:Hide()
    f.text = f:CreateFontString(nil, "OVERLAY")
    f.text:SetPoint("TOP", 0, -4)
    f.text:SetWidth(510)
    f.text:SetJustifyH("CENTER")
    f.text:SetFont(STANDARD_TEXT_FONT, 20, "OUTLINE")
    f.grip = CreateFrame("Frame", nil, f)
    f.grip:SetPoint("BOTTOM", f, "TOP", 0, 1)
    f.grip:SetSize(150, 14)
    f.grip:EnableMouse(true)
    f.grip:RegisterForDrag("LeftButton")
    f.grip.bg = f.grip:CreateTexture(nil, "BACKGROUND")
    f.grip.bg:SetAllPoints()
    f.grip.bg:SetColorTexture(0.1, 0.4, 0.15, 0.9)
    f.grip.t = f.grip:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    f.grip.t:SetPoint("CENTER")
    f.grip.t:SetText(gripText)
    f.grip:SetScript("OnDragStart", function() f:StartMoving() end)
    f.grip:SetScript("OnDragStop", function()
        f:StopMovingOrSizing()
        local p, _, rp, x, y = f:GetPoint()
        ns.db[f.posKey] = { p, "UIParent", rp, x, y }
    end)
    f.grip:Hide()
    return f
end

local function ApplyPos(f)
    f:ClearAllPoints()
    local p = ns.db[f.posKey]
    if p then
        f:SetPoint(p[1], UIParent, p[3], p[4], p[5])
    else
        f:SetPoint("CENTER", UIParent, "CENTER", 0, f.defaultY)
    end
end

local function ApplyFont(f, size, color)
    f.text:SetFont(STANDARD_TEXT_FONT, size, "OUTLINE")
    local c = ns.COLORS[color] or ns.COLORS.gelb
    f.text:SetTextColor(c[1], c[2], c[3])
end

local function CleanseText(n)
    return ((ns.db.cleanseText or ""):gsub("%%anzahl", tostring(n)))
end

function ns.Alerts_Apply()
    if not cleanseFrame then return end
    ApplyPos(cleanseFrame)
    ApplyPos(alertFrame)
    ApplyFont(cleanseFrame, ns.db.cleanseFont, ns.db.cleanseColor)
    ApplyFont(alertFrame, ns.db.alertFont, ns.db.alertColor)
    if editing then
        cleanseFrame.text:SetText(CleanseText(2))
        alertFrame.text:SetText("Beispiel: Lagerfeuer läuft ab in 9s\nBeispiel: Schlafsack fehlt")
    end
end

function ns.Alerts_SetEditMode(on)
    editing = on and true or false
    for _, f in ipairs({ cleanseFrame, alertFrame }) do
        if f then
            f.grip:SetShown(editing)
            f.bg:SetShown(editing)
            f.text:SetText("")
        end
    end
    ns.Alerts_Apply()
end

---------------------------------------------------------------------------
-- Ton
---------------------------------------------------------------------------
function ns.Alerts_PlaySound(force)
    local now = GetTime()
    if not force and now - lastSound < 3 then return end
    lastSound = now
    local mode = ns.db.cleanseSound
    if mode == "raid" then
        pcall(PlaySound, (SOUNDKIT and SOUNDKIT.RAID_WARNING) or 8959, "Master")
    end
end

---------------------------------------------------------------------------
-- Reinigen-Meldung (wird vom Kern alle 0,2 s mit der Anzahl gefuettert)
---------------------------------------------------------------------------
function ns.Alerts_Dispel(n, L)
    if not cleanseFrame or editing then return end
    if not (L and L.cleanseMsg) or not ns.ModOn("cleanseMsg") or n == 0 then
        cleanseFrame.text:SetText("")
        lastCount = 0
        return
    end
    cleanseFrame.text:SetText(CleanseText(n))
    if lastCount == 0 then ns.Alerts_PlaySound() end
    lastCount = n
end

---------------------------------------------------------------------------
-- Buff-Waechter, Waffenoel, Reagenzien
---------------------------------------------------------------------------
-- true/false = da/fehlt, nil = unbekannt; zweiter Wert = Ablaufzeitpunkt (GetTime-Skala) oder nil
local function PlayerAura(name, mine)
    if not (C_UnitAuras and C_UnitAuras.GetAuraDataBySpellName) then return nil end
    local ok, a = pcall(C_UnitAuras.GetAuraDataBySpellName, "player", name, mine and "HELPFUL|PLAYER" or "HELPFUL")
    if not ok or issecret(a) then return nil end
    if a == nil then return false end
    local exp = a.expirationTime
    if issecret(exp) then return true, nil end
    return true, exp
end

local function WeaponState(hand)
    if not GetWeaponEnchantInfo then return nil end
    local ok, hasMH, mhExp, _, _, hasOH, ohExp = pcall(GetWeaponEnchantInfo)
    if not ok then return nil end
    local has, ms
    if hand == "main" then has, ms = hasMH, mhExp else has, ms = hasOH, ohExp end
    if issecret(has) then return nil end
    if not has then return false end
    if issecret(ms) or not ms then return true, nil end
    return true, GetTime() + ms / 1000
end

local function GroupState(e)
    local found, bestExp, bestName, unknown = false, nil, nil, false
    for _, m in ipairs(e.members or {}) do
        local has, exp = PlayerAura(m, true)
        if has == true then
            found = true
            if not exp or exp == 0 then return true, nil, m end
            if not bestExp or exp > bestExp then bestExp, bestName = exp, m end
        elseif has == nil then
            unknown = true
        end
    end
    if found then return true, bestExp, bestName end
    if unknown then return nil end
    return false
end

local function Remind(lines, key, text, now, every)
    local last = missTimer[key]
    if not last or now - last >= every then
        missTimer[key] = now
        shownUntil[key] = now + 5
    end
    if shownUntil[key] and now < shownUntil[key] then lines[#lines + 1] = text end
end

local function Tick()
    local db = ns.db
    if not db or not alertFrame or editing then return end
    local cd = ns.cdb
    if not cd then return end
    local w = cd.watch
    local now = GetTime()
    local lines = {}
    local silent = w.silentCombat and InCombatLockdown()
    local okD, dead = pcall(UnitIsDeadOrGhost, "player")
    dead = okD and not issecret(dead) and dead

    if not dead and not silent then
        local entries = {}
        if not ns.ModOn("watch") then w = { list = {} } end
        for _, e in ipairs(w.list) do
            if e.on ~= false then
                if e.members then
                    entries[#entries + 1] = { key = "g:" .. e.name, label = e.name, group = true, has = function() return GroupState(e) end }
                else
                    entries[#entries + 1] = { key = "b:" .. e.name, label = e.name, has = function() return PlayerAura(e.name) end }
                end
            end
        end
        if w.mainHand then entries[#entries + 1] = { key = "w:main", label = "Waffe (Haupthand)", has = function() return WeaponState("main") end } end
        if w.offHand then entries[#entries + 1] = { key = "w:off", label = "Waffe (Nebenhand)", has = function() return WeaponState("off") end } end

        local warnBefore = cd.watch.warnBefore
        local every = cd.watch.repeatEvery
        for _, e in ipairs(entries) do
            local has, exp, which = e.has()
            if has == true then
                missTimer[e.key], shownUntil[e.key] = nil, nil
                if exp and exp > 0 then
                    local left = exp - now
                    if left > 0 and left <= warnBefore then
                        lines[#lines + 1] = string.format("%s läuft ab in %ds", which or e.label, math.ceil(left))
                    end
                end
            elseif has == false then
                Remind(lines, e.key, e.label .. " fehlt", now, every)
            end
        end

        for _, rg in ipairs(ns.ModOn("reagents") and cd.reagents or {}) do
            local n = C_Item.GetItemCount(rg.id, false)
            if not issecret(n) and n and n < rg.min then
                Remind(lines, "r:" .. rg.id, string.format("%s: noch %d (min. %d)", rg.name or ("Gegenstand " .. rg.id), n, rg.min), now, every)
            else
                missTimer["r:" .. rg.id] = nil
            end
        end
    end

    if checkLines and now < checkUntil then
        for _, l in ipairs(checkLines) do lines[#lines + 1] = l end
    end
    alertFrame.text:SetText(table.concat(lines, "\n"))
end

---------------------------------------------------------------------------
-- Buff-Check vor dem Pull (Bereitschaftscheck oder /lh check)
---------------------------------------------------------------------------
function ns.Alerts_BuffCheck()
    if InCombatLockdown() or not alertFrame or not ns.ModOn("buffCheck") then return end
    local db = ns.db
    local counts, names, configured, total = {}, {}, false, 0
    for j = 1, ns.MAX_BUFFS do
        local info = db.buffs[j]
        if info and info.kind == "spell" then configured = true end
    end
    ns.ForEachRow(function(r)
        if r:IsVisible() and ns.Exists(r.unit) then
            total = total + 1
            for j = 1, ns.MAX_BUFFS do
                local info = db.buffs[j]
                if info and info.kind == "spell" then
                    local has, _, _, name = ns.UnitHasBuff(r.unit, info.id)
                    names[j] = name or names[j]
                    if has == false then counts[j] = (counts[j] or 0) + 1 end
                end
            end
        end
    end)
    checkLines = {}
    for j = 1, ns.MAX_BUFFS do
        if counts[j] then checkLines[#checkLines + 1] = string.format("%s fehlt: %d", names[j] or "?", counts[j]) end
    end
    if #checkLines == 0 then
        checkLines[1] = configured and "Buff-Check: alle gebufft" or "Buff-Check: keine Buff-Felder belegt"
    end
    checkUntil = GetTime() + 8
    Tick()
end

---------------------------------------------------------------------------
-- Listen-Helfer fuer das Optionsfenster
---------------------------------------------------------------------------
function ns.ActivePlayerBuffs()
    local t, seen = {}, {}
    if not (C_UnitAuras and C_UnitAuras.GetAuraDataByIndex) then return t end
    for i = 1, 40 do
        local ok, a = pcall(C_UnitAuras.GetAuraDataByIndex, "player", i, "HELPFUL")
        if not ok or a == nil or issecret(a) then break end
        local n = a.name
        if not issecret(n) and n and not seen[n] then
            seen[n] = true
            t[#t + 1] = n
        end
    end
    table.sort(t)
    return t
end

-- target: nil = einzelner Buff, sonst Name einer Gruppe
function ns.WatchAdd(name, target)
    name = name and strtrim(name) or ""
    if name == "" then return end
    local list = ns.cdb.watch.list
    if target then
        for _, e in ipairs(list) do
            if e.members and e.name == target then
                for _, m in ipairs(e.members) do if m == name then return end end
                table.insert(e.members, name)
                return
            end
        end
        return
    end
    for _, e in ipairs(list) do if not e.members and e.name == name then return end end
    table.insert(list, { name = name, on = true })
end

function ns.WatchAddGroup(name)
    name = name and strtrim(name) or ""
    if name == "" then return nil end
    for _, e in ipairs(ns.cdb.watch.list) do if e.members and e.name == name then return name end end
    table.insert(ns.cdb.watch.list, { name = name, on = true, members = {} })
    return name
end

function ns.WatchGroups()
    local t = {}
    for _, e in ipairs(ns.cdb.watch.list) do if e.members then t[#t + 1] = e end end
    return t
end

function ns.WatchRemove(i) table.remove(ns.cdb.watch.list, i) end

function ns.ReagentAdd(id)
    if not id then return end
    for _, rg in ipairs(ns.cdb.reagents) do if rg.id == id then return end end
    local name = C_Item.GetItemNameByID and C_Item.GetItemNameByID(id)
    if not name and GetItemInfo then name = GetItemInfo(id) end
    table.insert(ns.cdb.reagents, { id = id, name = name, min = 20 })
end

function ns.ReagentRemove(i) table.remove(ns.cdb.reagents, i) end

---------------------------------------------------------------------------
-- Aufbau
---------------------------------------------------------------------------
function ns.CreateAlerts()
    cleanseFrame = MakeMsgFrame("LeinhealnCleanseMsg", "cleanseMsgPos", 180, "Reinigen-Meldung ziehen", 50)
    alertFrame = MakeMsgFrame("LeinhealnAlertMsg", "alertPos", 120, "Buff-Meldungen ziehen", 130)
    ns.Alerts_Apply()
    C_Timer.NewTicker(1, Tick)
end
