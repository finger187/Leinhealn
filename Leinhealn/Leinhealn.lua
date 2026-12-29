-- Leinheal'n v0.15 – persoenliches Heiler-Addon fuer WoW Forever
local ADDON, ns = ...

local function Print(msg) print("|cff33ff99Leinheal'n|r: " .. msg) end
ns.Print = Print

local PARTY_UNITS = { "player", "party1", "party2", "party3", "party4" }
local PET_UNITS = { "pet", "partypet1", "partypet2", "partypet3", "partypet4" }
local MAX_SLOTS, MAX_BUFFS, MAX_POTIONS, MAX_RAID = 12, 8, 8, 40
ns.MAX_SLOTS, ns.MAX_BUFFS, ns.MAX_POTIONS = MAX_SLOTS, MAX_BUFFS, MAX_POTIONS
local QUESTION_MARK = 134400
local BAR_TEX = "Interface\\TargetingFrame\\UI-StatusBar"

ns.DEFAULTS = {
    point = { "CENTER", "UIParent", "CENTER", 0, 0 },
    scale = 1.0, numPotions = 4, potionSize = 26, potionRows = 1, potionPos = nil,
    minimapShow = true, minimapAngle = 220, optionsPos = nil,
    locked = false, showTitle = true,
    bgAlpha = 0, rowBgAlpha = 0.7,
    classColors = true, showRole = true, roleSize = 0, rolePos = "inline",
    showRange = true, showRaidIcon = true, showReady = true,
    specialMenu = "off", specialTarget = "off",
    autoRankSlots = true, autoRankBuffs = true, rankShow = "edit", deadClickRebirth = false, optionsScale = 1, optionsSize = nil,
    showTarget = true, showAggro = true, showRes = true, hideBlizzard = false,
    showHealPred = true, showAbsorb = true,
    manaPos = "top", manaHeight = 14, manaPct = true, manaFsr = true, fsrStripe = true,
    clickCast = false, clicks = {}, hoverKeys = false, deadClick = true,
    fieldsSelfOnly = false, selfRow = false, selfPos = nil, showPets = false, counterOn = true, counterItem = nil,
    selfWidth = 0, selfHeight = 0,
    petPos = "group", petFreePos = nil, petWidth = 0, petHeight = 0, petCols = 0, petGap = 2,
    snapSize = 10, buffDur = {},
    cleanseText = "Reinigen! (%anzahl)", cleanseFont = 26, cleanseColor = "rot", cleanseSound = "off", dispelFilter = "HARMFUL|RAID_PLAYER_DISPELLABLE", cleanseMsgPos = nil,
    alertPos = nil, alertFont = 18, alertColor = "gelb",
    watch = { enabled = true, list = {}, mainHand = false, offHand = false, warnBefore = 10, repeatEvery = 15, silentCombat = true },
    reagents = {}, buffCheckOnReady = true,
    mod = { cleanseField = true, cleanseMsg = true, watch = true, reagents = true, buffCheck = true,
            buffFields = true, potionBar = true, manaBar = true, dispelContainer = true, auraContainer = false, buffContainer = false },
    slots = {}, buffs = {}, potions = {},
    layouts = {},
}

-- Einstellungen je Gruppengroesse
ns.LAYOUT_SIZES = { "5", "10", "25", "40" }
local function LD(t)
    local base = {
        width = 160, height = 26, spacing = 3,
        numSlots = 6, slotRows = 1, slotSize = 26,
        numBuffs = 3, buffMode = "side", buffSize = 0,
        showCleanse = true, buffMarker = true, cleanseMsg = true, groupOrient = {},
        textLeft = "name", textRight = "percent", showRowMana = false,
        cleanseMode = "field", ownBuffs = "bar", textPos = "sides", nameSize = 0, valueSize = 0, nameMax = 0,
        nameColor = "white", textOutline = "OUTLINE",
        raidLayout = "auto", raidOrient = "vertical", raidGroupsPerRow = 4, raidGroups = 8,
        blockPos = {},
        othersMode = "list", othersWidth = 0, othersHeight = 0,
    }
    for k, v in pairs(t) do base[k] = v end
    return base
end
ns.LAYOUT_DEFAULTS = {
    ["5"]  = LD({}),
    ["10"] = LD({ numSlots = 4, numBuffs = 2, raidGroupsPerRow = 2, raidGroups = 2 }),
    ["25"] = LD({ width = 120, height = 22, slotSize = 22, numSlots = 3, numBuffs = 0, raidGroupsPerRow = 5, raidGroups = 5 }),
    ["40"] = LD({ width = 100, height = 20, slotSize = 20, numSlots = 2, numBuffs = 0, raidGroupsPerRow = 8, raidGroups = 8 }),
}

local HOVER_KEYS = { "1", "2", "3", "4", "5", "6", "7", "8", "9", "0", "-", "=" }
ns.CLICK_KEYS = {
    { "", 1, "Linksklick (leer = Ziel)" }, { "", 2, "Rechtsklick" },
    { "shift-", 1, "Shift + Linksklick" }, { "shift-", 2, "Shift + Rechtsklick" },
    { "ctrl-", 1, "Strg + Linksklick" }, { "ctrl-", 2, "Strg + Rechtsklick" },
    { "alt-", 1, "Alt + Linksklick" }, { "alt-", 2, "Alt + Rechtsklick" },
    { "", 3, "Mausrad-Klick" }, { "shift-", 3, "Shift + Mausrad-Klick" },
    { "ctrl-", 3, "Strg + Mausrad-Klick" }, { "alt-", 3, "Alt + Mausrad-Klick" },
}

local issecret = issecretvalue or function() return false end
ns.issecret = issecret

local db, root, charKey
local potionBar, potionGrip, minimapBtn
local main, tab, manaBlock, manaBar, fsrBar, manaPctText, manaFsrText
local partyC, raidC, keyHeader
local partyRows, blocks, rowByUnit, potionButtons = {}, {}, {}, {}
local selfRow, petRows, petHolder, petGrip = nil, {}, nil, nil
local layoutPending, refreshPending, assignPending = false, false, false
local editMode, preview = false, 0
local mana = {}
ns.mana = mana

local function M(key) return db and db.mod and db.mod[key] ~= false end
ns.ModOn = M
-- ns.hasCleanse = false, wenn die Klasse keinen Reinigungszauber kennt (Krieger, Schurke, ...)
local function CleanseOn(L) -- Reinigen-Feld links
    return L and (L.cleanseMode == "field" or L.cleanseMode == "both") and M("cleanseField") and ns.hasCleanse ~= false
end
local function CleanseFrameOn(L) -- roter Rahmen um den Balken
    return L and (L.cleanseMode == "frame" or L.cleanseMode == "both") and M("cleanseField") and ns.hasCleanse ~= false
end
ns.CleanseAnyOn = function(L) return CleanseOn(L) or CleanseFrameOn(L) end

local function clamp(v, lo, hi) if v < lo then return lo elseif v > hi then return hi end return v end
local function nz(v) if issecret(v) then return v end return v or 0 end
local function Exists(u)
    local e = UnitExists(u)
    if issecret(e) then return true end
    return e
end
local function IsPlayerUnit(u)
    if u == "player" then return true end
    local ok, same = pcall(UnitIsUnit, u, "player")
    return ok and not issecret(same) and same and true or false
end
-- Sicht auf ein Layout mit ein paar geaenderten Werten (Rest kommt aus L)
local function View(L, over) return setmetatable(over, { __index = L }) end

local function Short(n)
    if n >= 1e6 then return string.format("%.1fM", n / 1e6)
    elseif n >= 1e4 then return string.format("%.0fk", n / 1e3)
    elseif n >= 1e3 then return string.format("%.1fk", n / 1e3) end
    return tostring(math.floor(n))
end

local function ForEachRow(fn)
    for _, r in ipairs(partyRows) do fn(r) end
    for _, r in ipairs(petRows) do fn(r) end
    if selfRow then fn(selfRow) end
    for _, B in ipairs(blocks) do for _, r in ipairs(B.rows) do fn(r) end end
end

local function ForEachButton(fn)
    ForEachRow(function(r)
        for _, b in ipairs(r.slots) do fn(b) end
        for _, b in ipairs(r.buffs) do fn(b) end
    end)
    for _, b in ipairs(potionButtons) do fn(b) end
end

---------------------------------------------------------------------------
-- Aktionen
---------------------------------------------------------------------------
local ApplyBuffContainer -- forward (Aura-Container fuer Buff-Felder)

local function GetActionIcon(info)
    if not info then return nil end
    if info.kind == "spell" then
        return C_Spell.GetSpellTexture(info.id)
    elseif info.kind == "macro" then
        local idx = GetMacroIndexByName(info.name)
        if idx and idx > 0 then
            local _, icon = GetMacroInfo(idx)
            return icon
        end
    elseif info.kind == "item" then
        return C_Item.GetItemIconByID(info.id)
    end
end
ns.GetActionIcon = GetActionIcon

local function PickupInfo(info)
    if info.kind == "spell" then
        if C_Spell.PickupSpell then C_Spell.PickupSpell(info.id) else PickupSpell(info.id) end
    elseif info.kind == "macro" then
        PickupMacro(info.name)
    elseif info.kind == "item" then
        if C_Item.PickupItem then C_Item.PickupItem(info.id) else PickupItem(info.id) end
    end
end
ns.PickupInfo = PickupInfo

local function CursorToInfo()
    local kind, a, _, c = GetCursorInfo()
    if kind == "spell" then
        local id = c
        if not id and C_SpellBook and C_SpellBook.GetSpellBookItemInfo then
            local ok, si = pcall(C_SpellBook.GetSpellBookItemInfo, a, Enum.SpellBookSpellBank.Player)
            if ok and si then id = si.spellID end
        end
        if id then return { kind = "spell", id = id } end
    elseif kind == "macro" then
        local name = GetMacroInfo(a)
        if name then return { kind = "macro", name = name } end
    elseif kind == "item" then
        return { kind = "item", id = a }
    end
end
ns.CursorToInfo = CursorToInfo

-- Fester Rang? Schloss am Feld, oder "immer hoechster Rang" fuer diese Seite abgewaehlt
local function IsFixedRank(info, group)
    if info.lock then return true end
    if not db then return false end
    if group == "buffs" then return db.autoRankBuffs == false end
    return db.autoRankSlots == false
end
ns.IsFixedRank = IsFixedRank

-- Zauber ohne festen Rang werden per Name gewirkt = immer hoechster bekannter Rang
local function SpellValue(info, group)
    if IsFixedRank(info, group) then return info.id end
    return C_Spell.GetSpellName(info.id) or info.id
end
ns.SpellValue = SpellValue

local function RankNumber(id)
    local ok, sub = pcall(function() return C_Spell.GetSpellSubtext and C_Spell.GetSpellSubtext(id) end)
    if ok and not issecret(sub) and type(sub) == "string" then return sub:match("(%d+)") end
end
ns.RankNumber = RankNumber

-- ID des hoechsten bekannten Rangs (Abfrage per Name liefert den hoechsten)
local function HighestID(id)
    local name = C_Spell.GetSpellName(id)
    if not name then return id end
    local ok, si = pcall(C_Spell.GetSpellInfo, name)
    if ok and type(si) == "table" and si.spellID and not issecret(si.spellID) then return si.spellID end
    return id
end

-- Rang-Beschriftung: gold = fest, grau = automatisch hoechster Rang
local function RankLabel(info, group)
    if not info or info.kind ~= "spell" then return "", false end
    if IsFixedRank(info, group) then
        local r = RankNumber(info.id)
        return r and ("R" .. r) or (info.lock and "R?" or ""), true
    end
    local r = RankNumber(HighestID(info.id))
    return r and ("R" .. r) or "", false
end
ns.RankLabel = RankLabel

local function SetRankText(fs, info, group, force)
    local mode = db and db.rankShow or "edit"
    if not force and (mode == "off" or (mode == "edit" and not editMode)) then fs:SetText(""); return end
    local txt, fixed = RankLabel(info, group)
    fs:SetText(txt)
    if fixed then fs:SetTextColor(1, 0.82, 0) else fs:SetTextColor(0.75, 0.75, 0.75) end
end
ns.SetRankText = SetRankText

local function ActionAttr(info, group)
    if info.kind == "spell" then return "spell", "spell", SpellValue(info, group)
    elseif info.kind == "macro" then return "macro", "macro", info.name
    elseif info.kind == "item" then return "item", "item", "item:" .. info.id
    elseif info.kind == "special" then return (info.id == "menu" and "togglemenu" or "target"), nil, nil end
end

-- nur ausserhalb des Kampfes
local function ApplyAction(btn, info)
    btn.info = info
    if btn.rank then SetRankText(btn.rank, info, btn.group) end
    btn.icon:SetTexture(GetActionIcon(info) or QUESTION_MARK)
    btn.icon:SetAlpha(info and 1 or 0.25)
    if not info then btn.cd:Clear(); btn.text:SetText("") end
    btn:SetAttribute("type1", nil)
    btn:SetAttribute("spell", nil)
    btn:SetAttribute("macro", nil)
    btn:SetAttribute("item", nil)
    if btn.group == "buffs" then ApplyBuffContainer(btn, info) end
    if not info then return end
    local t, attr, val = ActionAttr(info, btn.group)
    btn:SetAttribute(attr, val)
    btn:SetAttribute("type1", t)
end

---------------------------------------------------------------------------
-- Buttons
---------------------------------------------------------------------------
local RefreshGroup, ApplyClicks, RowDragStart, RowDragStop -- forward
local castTrack, pendingBuff = {}, nil
local sentCasts = {}

local function SetSlot(group, index, info)
    db[group][index] = info
    RefreshGroup(group, index)
end

local function ShowTooltip(self)
    local info = self.info
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    if not info then
        GameTooltip:SetText("Leer")
        GameTooltip:AddLine("Zauber, Makro oder Gegenstand hierher ziehen", 1, 1, 1)
    elseif info.kind == "spell" then
        GameTooltip:SetSpellByID(info.id)
        if info.lock then
            GameTooltip:AddLine("Fester Rang " .. (RankNumber(info.id) or "?") .. " (Alt+Klick bei offenen Optionen löst)", 1, 0.82, 0)
        elseif IsFixedRank(info, self.group) then
            GameTooltip:AddLine("Rang " .. (RankNumber(info.id) or "?") .. " wie hineingezogen („immer höchster Rang“ ist für diese Seite aus)", 1, 0.82, 0)
        else
            GameTooltip:AddLine("Immer höchster Rang" .. ((RankNumber(HighestID(info.id)) and (", gerade Rang " .. RankNumber(HighestID(info.id)))) or "") .. " (Alt+Klick bei offenen Optionen = Rang festhalten)", 0.6, 0.8, 1)
        end
    elseif info.kind == "item" then
        GameTooltip:SetItemByID(info.id)
    else
        GameTooltip:SetText("Makro: " .. info.name)
    end
    if editMode then
        GameTooltip:AddLine("Bearbeiten: ziehen = verschieben/entfernen, Rechtsklick = leeren", 0.4, 1, 0.4)
    else
        GameTooltip:AddLine("Shift+Rechtsklick: Feld leeren", 0.6, 0.6, 0.6)
    end
    GameTooltip:Show()
end

local function OnDrop(self)
    if InCombatLockdown() then Print("Im Kampf nicht möglich."); return end
    local info = CursorToInfo()
    if not info then return end
    ClearCursor()
    local old = db[self.group][self.index]
    SetSlot(self.group, self.index, info)
    if editMode and old then PickupInfo(old) end
end

local function OnDragStart(self)
    if not editMode or InCombatLockdown() or not self.info then return end
    local info = self.info
    SetSlot(self.group, self.index, nil)
    PickupInfo(info)
end

local function OnMouseUp(self, button)
    if InCombatLockdown() then return end
    if button == "RightButton" and (editMode or IsShiftKeyDown()) then
        SetSlot(self.group, self.index, nil)
    end
end

local function NewIconButton(parent, name, template)
    local b = CreateFrame("Button", name, parent, template)
    b.bg = b:CreateTexture(nil, "BACKGROUND", nil, -1)
    b.bg:SetPoint("TOPLEFT", -1, 1)
    b.bg:SetPoint("BOTTOMRIGHT", 1, -1)
    b.bg:SetColorTexture(0, 0, 0, 1)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetAllPoints()
    b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    b:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
    return b
end

local function AddOverlay(b, r, g, bl)
    local ov = CreateFrame("Button", nil, b)
    ov:SetAllPoints(b)
    ov:SetFrameLevel(b:GetFrameLevel() + 10)
    ov:RegisterForDrag("LeftButton")
    ov:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    ov.tex = ov:CreateTexture(nil, "OVERLAY")
    ov.tex:SetAllPoints()
    ov.tex:SetColorTexture(r, g, bl, 0.15)
    ov:SetShown(editMode)
    b.ov = ov
    return ov
end

local function CreateActionButton(parent, name, group, index, unit)
    local b = NewIconButton(parent, name, "SecureActionButtonTemplate")
    b:RegisterForClicks("AnyUp", "AnyDown")
    if unit then b:SetAttribute("unit", unit) end
    b.group, b.index = group, index

    b.border = b:CreateTexture(nil, "BACKGROUND", nil, -2)
    b.border:SetPoint("TOPLEFT", -2, 2)
    b.border:SetPoint("BOTTOMRIGHT", 2, -2)
    b.border:SetColorTexture(1, 0.25, 0.1, 1)
    b.border:Hide()

    b.cd = CreateFrame("Cooldown", nil, b, "CooldownFrameTemplate")
    b.cd:SetAllPoints()
    b.rank = b:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall")
    b.rank:SetPoint("TOPLEFT", 1, -1)
    b.rank:SetTextColor(1, 0.82, 0)
    b.text = b:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall")
    b.text:SetPoint("BOTTOMRIGHT", -1, 1)

    b.acd = CreateFrame("Cooldown", nil, b, "CooldownFrameTemplate")
    b.acd:SetAllPoints()
    pcall(b.acd.SetReverse, b.acd, true)
    pcall(b.acd.SetDrawEdge, b.acd, false)

    b:SetScript("OnEnter", ShowTooltip)
    b:SetScript("OnLeave", GameTooltip_Hide)
    b:SetScript("OnReceiveDrag", OnDrop)
    b:HookScript("OnMouseUp", OnMouseUp)
    if group == "buffs" then
        b:HookScript("PostClick", function(self)
            local info = db.buffs[self.index]
            if info and info.kind == "spell" then
                pendingBuff = { unit = self:GetAttribute("unit"), name = C_Spell.GetSpellName(info.id), t = GetTime() }
            end
        end)
    end

    -- Bearbeiten-Modus: ungesicherte Schicht darueber, faengt Klicks ab (darf jederzeit ein/aus)
    local ov = AddOverlay(b, 0.2, 1, 0.2)
    ov:SetScript("OnReceiveDrag", function() OnDrop(b) end)
    ov:SetScript("OnDragStart", function() OnDragStart(b) end)
    ov:SetScript("OnClick", function(_, button)
        if InCombatLockdown() then return end
        if button == "RightButton" then
            SetSlot(b.group, b.index, nil)
        elseif IsAltKeyDown() then
            local info = db[b.group][b.index]
            if info and info.kind == "spell" then
                info.lock = not info.lock or nil
                SetSlot(b.group, b.index, info)
            end
        end
    end)
    ov:SetScript("OnEnter", function() ShowTooltip(b) end)
    ov:SetScript("OnLeave", GameTooltip_Hide)

    ApplyAction(b, db[group][index])
    return b
end

---------------------------------------------------------------------------
-- Reinigen
---------------------------------------------------------------------------
local CLEANSE_SPELLS = { -- Reihenfolge = Prioritaet
    { 4987, { Magic = true, Poison = true, Disease = true } }, -- Laeutern (Paladin)
    { 1152, { Poison = true, Disease = true } },               -- Reinigung (Paladin)
    { 527,  { Magic = true } },                                -- Magie bannen (Priester)
    { 552,  { Disease = true } },                              -- Krankheit aufheben (Priester)
    { 528,  { Disease = true } },                              -- Krankheit heilen (Priester)
    { 2782, { Curse = true } },                                -- Fluch aufheben (Druide)
    { 2893, { Poison = true } },                               -- Vergiftung aufheben (Druide)
    { 8946, { Poison = true } },                               -- Vergiftung heilen (Druide)
    { 475,  { Curse = true } },                                -- Geringen Fluch aufheben (Magier)
    { 526,  { Poison = true } },                               -- Vergiftung heilen (Schamane)
    { 2870, { Disease = true } },                              -- Krankheit heilen (Schamane)
}
local cleanse = {}

local function StrictKnown(id)
    for _, fn in ipairs({ IsPlayerSpell, IsSpellKnownOrOverridesKnown, IsSpellKnown,
                          C_SpellBook and C_SpellBook.IsSpellKnown }) do
        if fn then
            local ok, k = pcall(fn, id)
            if ok and not issecret(k) and k then return true end
        end
    end
    return false
end

local function PickCleanse()
    local before = ns.hasCleanse
    cleanse.id, cleanse.name, cleanse.types = nil, nil, nil
    for _, c in ipairs(CLEANSE_SPELLS) do
        if StrictKnown(c[1]) then
            cleanse.id, cleanse.name, cleanse.types = c[1], C_Spell.GetSpellName(c[1]), c[2]
            break
        end
    end
    ns.hasCleanse = cleanse.id ~= nil
    return before ~= nil and before ~= ns.hasCleanse -- true = Layout neu noetig
end

local RES_SPELLS = { 7328, 2006, 2008, 20484 } -- Erloesung, Auferstehung, Geist der Ahnen, Wiedergeburt
local REBIRTH = 20484 -- Kampf-Wiederbelebung mit langer Abklingzeit: nur auf Wunsch
local res = {}
local function PickRes()
    res.id, res.name = nil, nil
    for _, id in ipairs(RES_SPELLS) do
        if (id ~= REBIRTH or (db and db.deadClickRebirth)) and StrictKnown(id) then
            res.id, res.name = id, C_Spell.GetSpellName(id); return
        end
    end
end
ns.PickRes = function() PickRes(); if not InCombatLockdown() then ForEachRow(ApplyClicks) end end

local function SpellCastName(id)
    local n = C_Spell.GetSpellName(id) or ""
    local ok, sub = pcall(function() return C_Spell.GetSpellSubtext and C_Spell.GetSpellSubtext(id) end)
    if ok and not issecret(sub) and type(sub) == "string" and sub:find("%d") then
        return n .. "(" .. sub .. ")"
    end
    return n
end

local function ApplyCleanse(b)
    b:SetAttribute("type1", nil)
    b:SetAttribute("spell", nil)
    if cleanse.id then
        b:SetAttribute("type1", "spell")
        b:SetAttribute("spell", cleanse.name or cleanse.id)
    end
    b.icon:SetTexture(cleanse.id and C_Spell.GetSpellTexture(cleanse.id) or QUESTION_MARK)
    if b.engIcon then b.engIcon:SetTexture(cleanse.id and C_Spell.GetSpellTexture(cleanse.id) or QUESTION_MARK) end
end

-- Mehrere Wege, weil nicht jeder Client jeden Filter kennt.
-- Rueckgabe: true = loesbar, false = nichts; zweiter Wert = welcher Weg es erkannt hat
local function HasDispellable(unit)
    if not cleanse.id or not (C_UnitAuras and C_UnitAuras.GetAuraDataByIndex) then return false end
    local get = C_UnitAuras.GetAuraDataByIndex
    -- 1) Blizzard-Filter "kann ich loesen"
    local ok, a = pcall(get, unit, 1, "HARMFUL|RAID_PLAYER_DISPELLABLE")
    if ok and (issecret(a) or a ~= nil) then return true, "RAID_PLAYER_DISPELLABLE" end
    -- 2) Aelterer Filter RAID (bei Debuffs: was der Spieler loesen kann)
    for i = 1, 40 do
        local ok2, d = pcall(get, unit, i, "HARMFUL|RAID")
        if not ok2 or d == nil then break end
        if issecret(d) then return true, "RAID (versteckt)" end
        local t = d.dispelName
        if issecret(t) then return true, "RAID (Typ versteckt)" end
        if t and cleanse.types[t] then return true, "RAID" end
    end
    -- 3) Alle Debuffs durchsehen und Typ vergleichen
    for i = 1, 40 do
        local ok3, d = pcall(get, unit, i, "HARMFUL")
        if not ok3 or d == nil or issecret(d) then break end
        local t = d.dispelName
        if not issecret(t) and t and cleanse.types[t] then return true, "Typ-Vergleich" end
    end
    return false
end

local function SetCleanseGlow(b, on)
    b.glowing = on and true or false
    if on then
        b.glow:Show()
        if not b.ag:IsPlaying() then b.ag:Play() end
        b.icon:SetAlpha(1)
    else
        b.ag:Stop()
        b.glow:Hide()
        -- im Kampf weiss nur der Container, ob etwas da ist: zeigt er seinen Rahmen, bleibt das Symbol hell
        b.icon:SetAlpha((b.contShown and cleanse.id) and 1 or (cleanse.id and 0.15 or 0))
    end
end

-- Blizzards Aura-Container: das Spiel zeigt loesbare Debuffs selbst an, auch im Kampf.
-- Die Schnittstelle ist neu, deshalb ist alles abgesichert und wird fuer die Diagnose protokolliert.
ns.containerInfo = { tried = false, created = false, ok = false, err = nil, methods = {}, buffOk = 0, buffErr = nil }
local CONTAINER_METHODS = { "SetUnit", "AddAuraGroup", "AddAuraSlot", "RemoveAuraSlot", "SetAuraBorder",
                            "SetAuraGroupLayout", "SetAuraGroupFilterString", "SetMouseMotionEnabled" }

local function NewAuraContainer(parent)
    local ok, c = pcall(CreateFrame, "AuraContainer", nil, parent)
    local ci = ns.containerInfo
    ci.tried = true
    if not ok or not c then
        ci.err = "CreateFrame: " .. tostring(c)
        return nil
    end
    ci.created = true
    for _, m in ipairs(CONTAINER_METHODS) do ci.methods[m] = c[m] ~= nil end
    pcall(c.EnableMouse, c, false)
    if c.SetMouseMotionEnabled then pcall(c.SetMouseMotionEnabled, c, false) end
    return c
end

local function QuietButton(btn)
    pcall(btn.EnableMouse, btn, false)
    if btn.SetMouseClickEnabled then pcall(btn.SetMouseClickEnabled, btn, false) end
    if btn.SetMouseMotionEnabled then pcall(btn.SetMouseMotionEnabled, btn, false) end
end

-- Container ueber Blizzards Vorlage "CustomAuraContainerTemplate" (bringt AddAuraSlot/AddAuraGroup mit)
local function NewTemplateContainer(parent)
    local ok, c = pcall(CreateFrame, "AuraContainer", nil, parent, "CustomAuraContainerTemplate")
    if not ok or not c then ok, c = pcall(CreateFrame, "Frame", nil, parent, "CustomAuraContainerTemplate") end
    local ci = ns.containerInfo
    ci.tried = true
    if not ok or not c then
        ci.err = "Vorlage: " .. tostring(c)
        return nil
    end
    ci.created = true
    for _, m in ipairs(CONTAINER_METHODS) do ci.methods[m] = c[m] ~= nil end
    pcall(c.EnableMouse, c, false)
    if c.SetMouseMotionEnabled then pcall(c.SetMouseMotionEnabled, c, false) end
    return c
end

local function RedBorder(btn)
    if btn.lhBorder then return end
    btn.lhBorder = {}
    local function edge(p1, p2, w, h, x1, y1, x2, y2)
        local t = btn:CreateTexture(nil, "OVERLAY", nil, 7)
        t:SetColorTexture(1, 0.1, 0.1, 1)
        t:SetPoint(p1, btn, p1, x1, y1)
        t:SetPoint(p2, btn, p2, x2, y2)
        if w then t:SetWidth(w) end
        if h then t:SetHeight(h) end
        btn.lhBorder[#btn.lhBorder + 1] = t
    end
    edge("TOPLEFT", "TOPRIGHT", nil, 3, -3, 3, 3, 3)
    edge("BOTTOMLEFT", "BOTTOMRIGHT", nil, 3, -3, -3, 3, -3)
    edge("TOPLEFT", "BOTTOMLEFT", 3, nil, -3, 3, -3, -3)
    edge("TOPRIGHT", "BOTTOMRIGHT", 3, nil, 3, 3, 3, -3)
end

local function MakeDispelContainer(r, anchor, level, watchBtn)
    if not M("dispelContainer") then return end
    local c = NewTemplateContainer(r)
    if not c then return end
    c:SetPoint("TOPLEFT", anchor, "TOPLEFT")
    c:SetPoint("BOTTOMRIGHT", anchor, "BOTTOMRIGHT")
    pcall(c.SetFrameLevel, c, level)
    if c.SetUnit then
        local okU, eU = pcall(c.SetUnit, c, r.unit)
        if not okU then ns.containerInfo.unitErr = "SetUnit: " .. tostring(eU) end
    end
    local function init(btn)
        QuietButton(btn)
        pcall(function()
            btn:ClearAllPoints()
            btn:SetAllPoints(c)
            RedBorder(btn)
        end)
        if watchBtn then
            -- Keine OnShow/OnHide-Hooks: dann darf die Engine den Knopf nicht mehr ein-/ausblenden.
            -- Stattdessen bekommt der Engine-Knopf ein helles Reinigen-Symbol, das mit ihm erscheint.
            pcall(function()
                local t = btn:CreateTexture(nil, "ARTWORK")
                t:SetAllPoints(btn)
                t:SetTexCoord(0.08, 0.92, 0.08, 0.92)
                t:SetTexture(cleanse.id and C_Spell.GetSpellTexture(cleanse.id) or QUESTION_MARK)
                watchBtn.engIcon = t
            end)
        end
    end
    local ok, err
    if c.AddAuraSlot then
        ok, err = pcall(c.AddAuraSlot, c, "lhdispel", db.dispelFilter, { initializeFrame = init })
        if ok then ns.containerInfo.how = "AddAuraSlot" end
    end
    if not ok and c.AddAuraGroup then
        ok, err = pcall(c.AddAuraGroup, c, "lhdispel", db.dispelFilter, { maxFrameCount = 1, initializeFrame = init })
        if ok then ns.containerInfo.how = "AddAuraGroup" end
    end
    if ok then
        ns.containerInfo.ok = true
        if not ns.containerInfo.fieldErr then ns.containerInfo.err = nil end
        return c
    else
        ns.containerInfo.err = (watchBtn and "Feld: " or "Rahmen: ") .. tostring(err)
        if watchBtn then ns.containerInfo.fieldErr = ns.containerInfo.err end
        pcall(c.Hide, c)
    end
end

-- Eigene Buffs mit Restzeit: das Spiel zeichnet Symbol und Zeit selbst, darum auch im Kampf
local OWN_BUFF_MAX = 6
local function SetupBuffContainer(r)
    if not M("dispelContainer") then return end
    local c = NewTemplateContainer(r)
    if not c then return end
    pcall(c.SetFrameLevel, c, r.textFrame:GetFrameLevel() + 2)
    r.bcFrames = {}
    local function init(btn)
        QuietButton(btn)
        r.bcFrames[#r.bcFrames + 1] = btn
        local sz = r.bcSize or 12
        pcall(btn.SetSize, btn, sz, sz)
    end
    pcall(c.SetFlowLayoutAnchorPoint, c, "BOTTOMRIGHT")
    pcall(c.SetFlowLayoutGrowthDirection, c, "LEFT")
    pcall(c.SetFlowLayoutPadding, c, 1)
    if c.SetUnit then pcall(c.SetUnit, c, r.unit) end
    local ok, err = pcall(c.AddAuraGroup, c, "lhown", "HELPFUL|PLAYER", { maxFrameCount = OWN_BUFF_MAX, initializeFrame = init })
    if ok then
        r.bcont = c
    else
        ns.containerInfo.buffErr = tostring(err)
        pcall(c.Hide, c)
    end
end
ns.PlayerRow = function() return rowByUnit and rowByUnit["player"] end
ns.OwnBuffFrameCount = function(r) return r and r.bcFrames and #r.bcFrames or 0 end

local function SetupDispelContainer(r)
    r.dcont = MakeDispelContainer(r, r.cleanse, r.cleanse:GetFrameLevel() + 6, r.cleanse)
    r.fcont = MakeDispelContainer(r, r, r.textFrame:GetFrameLevel() + 3)
end

-- Wie viele Felder zeigt der Container gerade? Nur fuer die Diagnose (ausserhalb vom Kampf lesbar).
function ns.DispelFrameCount(unit)
    local cnt, found = 0, false
    ForEachRow(function(r)
        if not found and r.unit == unit and r.dcont then
            found = true
            for _, ch in ipairs({ r.dcont:GetChildren() }) do
                local ok, shown = pcall(ch.IsVisible, ch)
                if ok and not issecret(shown) and shown then cnt = cnt + 1 end
            end
        end
    end)
    return found and cnt or nil
end

-- experimentell: Buff-Feld zeigt seinen Buff ueber einen Container (Restzeit auch im Kampf)
local slotSerial = 0
-- Gegenstand in einem Buff-Feld: welcher Buff gehoert dazu?
local FOOD_SPELLS = { ["Essen"] = true, ["Food"] = true, ["Trinken"] = true, ["Drink"] = true,
                      ["Essen & Trinken"] = true, ["Food & Drink"] = true }
local WELL_FED = { "Satt", "Wohlgenährt", "Well Fed" }
local function ItemBuff(info)
    if not (info and info.kind == "item") then return nil end
    local ok, name, sid = pcall(C_Item.GetItemSpell, info.id)
    if not ok or issecret(sid) or not sid then return nil end
    if name and FOOD_SPELLS[name] then return nil, true end
    return sid
end
ns.ItemBuff = ItemBuff
-- Buff-Felder ueber Blizzards Aura-Engine: das Spiel zeigt Symbol + Restzeit
-- deines eigenen Buffs auch im Kampf. Fehlt er, sieht man den roten Rand darunter.
local function BuffSlotIDs(info)
    if info and info.kind == "item" then
        local sid = ItemBuff(info)
        return sid and { [sid] = true } or nil
    end
    if not (info and info.kind == "spell") then return nil end
    -- Format laut Test im Spiel: Nachschlage-Tabelle { [spellID] = true }
    local ids = {}
    local function add(id) if id then ids[id] = true end end
    add(info.id)
    add(HighestID(info.id))
    local name = C_Spell.GetSpellName(info.id)
    if name then
        for _, pre in ipairs({ "Großer ", "Greater " }) do -- Grosser Segen zaehlt wie der Segen
            local ok, si = pcall(C_Spell.GetSpellInfo, pre .. name)
            if ok and type(si) == "table" and si.spellID and not issecret(si.spellID) then add(si.spellID) end
        end
    end
    return ids
end

-- Restzeit nur als Zahl (Minuten, unter 1 Min Sekunden) – das Spiel formatiert selbst,
-- weil die Restzeit im Kampf geheim ist. Klappt der Formatierer nicht, bleibt Blizzards Standard.
local buffFmt
local function BuffTimeFormatter()
    if buffFmt ~= nil then return buffFmt or nil end
    buffFmt = false
    if not (C_StringUtil and C_StringUtil.CreateNumericRuleFormatter) then
        ns.containerInfo.fmt = "fehlt"; return nil
    end
    local Up = Enum.NumericRuleFormatRounding and Enum.NumericRuleFormatRounding.Up
    local ok, f = pcall(C_StringUtil.CreateNumericRuleFormatter)
    if not ok or not f then ns.containerInfo.fmt = "fehlt"; return nil end
    local okB = pcall(f.SetBreakpoints, f, {
        { threshold = 0,  format = "%d", step = 1, rounding = Up },
        { threshold = 60, format = "%d", step = 1, rounding = Up, components = { { div = 60, step = 1, rounding = Up } } },
    })
    local okA, a = pcall(f.FormatNumber, f, 30)
    local okM, m = pcall(f.FormatNumber, f, 125)
    if okB and okA and okM and a == "30" and type(m) == "string" and m:match("^%d+$") then
        buffFmt = f; ns.containerInfo.fmt = "nur Zahl"
    else
        ns.containerInfo.fmt = "Standard (" .. tostring(okM and m) .. ")"
    end
    return buffFmt or nil
end

local function DressBuffButton(btn, c)
    QuietButton(btn)
    pcall(function()
        btn:ClearAllPoints()
        btn:SetAllPoints(c)
        local bg = btn:CreateTexture(nil, "BACKGROUND")
        bg:SetAllPoints()
        bg:SetColorTexture(0, 0, 0, 1)
        local icon = btn:CreateTexture(nil, "ARTWORK")
        icon:SetPoint("TOPLEFT", 2, -2)
        icon:SetPoint("BOTTOMRIGHT", -2, 2)
        icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        btn:SetIcon(icon)
        local cd = CreateFrame("Cooldown", nil, btn, "CooldownFrameTemplate")
        cd:SetAllPoints(icon)
        pcall(cd.SetReverse, cd, true)
        pcall(cd.SetDrawEdge, cd, false)
        pcall(cd.SetHideCountdownNumbers, cd, true)
        btn:SetDurationCooldown(cd)
        local fs = btn:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall")
        fs:SetPoint("CENTER", 0, 0)
        fs:SetJustifyH("CENTER")
        local fmt = BuffTimeFormatter()
        if not (fmt and pcall(btn.SetDurationText, btn, fs, { textFormatter = fmt })) then
            btn:SetDurationText(fs, nil)
        end
        c.lhText = fs
    end)
end

ApplyBuffContainer = function(b, info)
    if not M("dispelContainer") or b.group ~= "buffs" or InCombatLockdown() then return end
    if not b.bcont then
        local c = NewTemplateContainer(b)
        if not c then return end
        c:SetPoint("TOPLEFT", b, "TOPLEFT", -2, 2)
        c:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", 2, -2)
        pcall(c.SetFrameLevel, c, b:GetFrameLevel() + 3)
        b.bcont = c
        local ok, err = pcall(c.AddAuraSlot, c, "lhb", "HELPFUL|PLAYER", {
            candidateFilters = { includeSpellIDs = { [0] = true } },
            initializeFrame = function(btn) DressBuffButton(btn, c) end,
        })
        if ok then
            b.bslot = "lhb"
            ns.containerInfo.buffOk = (ns.containerInfo.buffOk or 0) + 1
        else
            ns.containerInfo.buffErr = tostring(err)
        end
    end
    local c = b.bcont
    if c.SetUnit then pcall(c.SetUnit, c, b:GetAttribute("unit")) end
    if not b.bslot then b.engine = false; return end
    local ids = BuffSlotIDs(info)
    local okF, errF = pcall(c.SetAuraSlotCandidateFilters, c, "lhb", { includeSpellIDs = ids or { [0] = true } })
    if not okF then ns.containerInfo.buffErr = "Filter: " .. tostring(errF) end
    pcall(c.SetAuraSlotEnabled, c, "lhb", ids ~= nil)
    b.engine = okF and ids ~= nil
end

local function CreateCleanseButton(r)
    local b = NewIconButton(r, r:GetName() .. "Cleanse", "SecureActionButtonTemplate")
    b:RegisterForClicks("AnyUp", "AnyDown")
    b:SetAttribute("unit", r.unit)
    b.bg:SetColorTexture(0, 0, 0, 0.5)
    b.glow = b:CreateTexture(nil, "BACKGROUND", nil, -2)
    b.glow:SetPoint("TOPLEFT", -3, 3)
    b.glow:SetPoint("BOTTOMRIGHT", 3, -3)
    b.glow:SetColorTexture(1, 0.1, 0.1, 1)
    b.glow:Hide()
    b.ag = b.glow:CreateAnimationGroup()
    b.ag:SetLooping("BOUNCE")
    local anim = b.ag:CreateAnimation("Alpha")
    anim:SetFromAlpha(1)
    anim:SetToAlpha(0.25)
    anim:SetDuration(0.45)
    b:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        if cleanse.id then
            GameTooltip:SetSpellByID(cleanse.id)
            GameTooltip:AddLine("Leuchtet rot, wenn du hier etwas lösen kannst", 1, 0.4, 0.4)
        else
            GameTooltip:SetText("Kein Reinigungszauber bekannt")
        end
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", GameTooltip_Hide)
    local ov = AddOverlay(b, 1, 0.3, 0.3)
    ov:SetScript("OnEnter", function() b:GetScript("OnEnter")(b) end)
    ov:SetScript("OnLeave", GameTooltip_Hide)
    ApplyCleanse(b)
    SetCleanseGlow(b, false)
    return b
end

---------------------------------------------------------------------------
-- Zeilen
---------------------------------------------------------------------------
local function NewBar(parent, r, g, bl, a)
    local s = CreateFrame("StatusBar", nil, parent)
    s:SetStatusBarTexture(BAR_TEX)
    s:SetStatusBarColor(r, g, bl, a or 1)
    s:SetMinMaxValues(0, 1)
    s:SetValue(0)
    return s
end

local function NewBorder(parent, r, g, b, inset, thick, level)
    local f = CreateFrame("Frame", nil, parent)
    f:SetPoint("TOPLEFT", -inset, inset)
    f:SetPoint("BOTTOMRIGHT", inset, -inset)
    f:SetFrameLevel(parent:GetFrameLevel() + level)
    local function edge(p1, p2, w, h)
        local t = f:CreateTexture(nil, "OVERLAY")
        t:SetColorTexture(r, g, b, 1)
        t:SetPoint(p1)
        t:SetPoint(p2)
        if w then t:SetWidth(w) end
        if h then t:SetHeight(h) end
    end
    edge("TOPLEFT", "TOPRIGHT", nil, thick)
    edge("BOTTOMLEFT", "BOTTOMRIGHT", nil, thick)
    edge("TOPLEFT", "BOTTOMLEFT", thick, nil)
    edge("TOPRIGHT", "BOTTOMRIGHT", thick, nil)
    f:Hide()
    return f
end

local function Snap(v)
    local st = db.snapSize or 0
    if st <= 1 then return v end
    return math.floor(v / st + 0.5) * st
end

local function SaveBlockPos(frame)
    for g, B in ipairs(blocks) do
        if B.frame == frame and ns.activeRaidL then
            local l, t = frame:GetLeft(), frame:GetTop()
            if l and t then
                l, t = Snap(l), Snap(t)
                frame:ClearAllPoints()
                frame:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", l, t)
                ns.activeRaidL.blockPos[g] = { "TOPLEFT", "UIParent", "BOTTOMLEFT", l, t }
            end
        end
    end
end

RowDragStart = function(r)
    if InCombatLockdown() then return end
    if r.isSelf then r.moving = r; r:StartMoving(); return end
    local L = ns.activeRaidL
    r.moving = (r.isRaid and L and L.raidLayout == "free") and r:GetParent() or main
    r.moving:StartMoving()
end

RowDragStop = function(r)
    local m = r.moving
    if not m then return end
    r.moving = nil
    m:StopMovingOrSizing()
    if m == selfRow then
        local l, t = m:GetLeft(), m:GetTop()
        if l and t then
            l, t = Snap(l), Snap(t)
            m:ClearAllPoints()
            m:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", l, t)
            db.selfPos = { l, t }
        end
    elseif m == main then
        local p, _, rp, x, y = m:GetPoint()
        db.point = { p, "UIParent", rp, x, y }
    else
        SaveBlockPos(m)
    end
end

local HOVER_ENTER = [[
    if not owner:GetAttribute("lh-enabled") then return end
    local n = self:GetAttribute("lh-n") or 0
    for i = 1, n do
        local key = owner:GetAttribute("lh-key" .. i)
        local btn = self:GetAttribute("lh-slot" .. i)
        if key and btn then owner:SetBindingClick(true, key, btn, "LeftButton") end
    end
]]
local HOVER_LEAVE = [[ owner:ClearBindings() ]]

local CycleManualRole
local function CreateRow(unit, parent, name, isRaid)
    local r = CreateFrame("Button", name, parent, "SecureUnitButtonTemplate")
    r.unit, r.isRaid = unit, isRaid
    r.nSlots, r.nBuffs = 0, 0
    r:SetAttribute("unit", unit)
    r:SetAttribute("type1", "target")
    r:RegisterForClicks("AnyUp", "AnyDown")

    r.bg = r:CreateTexture(nil, "BACKGROUND")
    r.bg:SetAllPoints()

    r.hp = NewBar(r, 0.2, 0.8, 0.2)
    r.hp:SetPoint("TOPLEFT", 1, -1)
    r.hp:SetValue(1)
    r.hp:SetClipsChildren(true)
    local hpTex = r.hp:GetStatusBarTexture()
    r.heal = NewBar(r.hp, 0.1, 0.95, 0.3, 0.55)
    r.heal:SetPoint("TOPLEFT", hpTex, "TOPRIGHT")
    r.heal:SetPoint("BOTTOMLEFT", hpTex, "BOTTOMRIGHT")
    local healTex = r.heal:GetStatusBarTexture()
    r.absorb = NewBar(r.hp, 0.65, 0.85, 1, 0.65)
    r.absorb:SetPoint("TOPLEFT", healTex, "TOPRIGHT")
    r.absorb:SetPoint("BOTTOMLEFT", healTex, "BOTTOMRIGHT")

    r.fsr = r.hp:CreateTexture(nil, "OVERLAY", nil, 6)
    r.fsr:SetColorTexture(1, 0.55, 0.05, 0.95)
    r.fsr:SetPoint("TOPLEFT", r.hp, "TOPLEFT", 0, 0)
    r.fsr:SetHeight(2)
    r.fsr:Hide()
    r.textFrame = CreateFrame("Frame", nil, r.hp)
    r.textFrame:SetAllPoints()
    r.textFrame:SetFrameLevel(r.hp:GetFrameLevel() + 5)
    r.role = r.textFrame:CreateTexture(nil, "OVERLAY")
    r.role:SetPoint("LEFT", 3, 0)
    r.leftText = r.textFrame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    r.leftText:SetPoint("LEFT", 4, 0)
    r.rightText = r.textFrame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    r.rightText:SetPoint("RIGHT", -4, 0)
    r.res = r.textFrame:CreateTexture(nil, "OVERLAY")
    r.res:SetTexture("Interface\\RaidFrame\\Raid-Icon-Rez")
    r.res:SetPoint("CENTER")
    r.res:Hide()
    r.raidIcon = r.textFrame:CreateTexture(nil, "OVERLAY")
    r.raidIcon:SetTexture("Interface\\TargetingFrame\\UI-RaidTargetingIcons")
    r.raidIcon:SetPoint("TOP", 0, 1)
    r.raidIcon:Hide()
    r.ready = r.textFrame:CreateTexture(nil, "OVERLAY", nil, 2)
    r.ready:SetPoint("CENTER")
    r.ready:Hide()
    r.marker = r.textFrame:CreateTexture(nil, "OVERLAY")
    r.marker:SetColorTexture(1, 0.82, 0, 1)
    r.marker:SetPoint("TOPRIGHT", 0, 0)
    r.marker:SetSize(6, 6)
    r.marker:Hide()

    r.mana = NewBar(r, 0.2, 0.4, 1)
    r.mana:SetPoint("BOTTOMLEFT", 1, 1)
    r.mana:SetPoint("BOTTOMRIGHT", -1, 1)

    r.aggro = NewBorder(r, 1, 0.15, 0.15, 0, 2, 8)
    r.cframe = NewBorder(r, 1, 0.1, 0.1, 3, 3, 10) -- Reinigen-Rahmen (ausserhalb vom Kampf, falls kein Container)
    r.target = NewBorder(r, 1, 1, 1, 1, 1, 9)

    r.slots, r.buffs = {}, {}
    r.cleanse = CreateCleanseButton(r)
    SetupDispelContainer(r)

    r.ov = CreateFrame("Button", nil, r)
    r.ov:SetAllPoints(r)
    r.ov:SetFrameLevel(r.textFrame:GetFrameLevel() + 1)
    r.ov:RegisterForDrag("LeftButton")
    r.ov.tex = r.ov:CreateTexture(nil, "OVERLAY")
    r.ov.tex:SetAllPoints()
    r.ov.tex:SetColorTexture(0.2, 0.6, 1, 0.12)
    r.ov:SetScript("OnDragStart", function() RowDragStart(r) end)
    r.ov:SetScript("OnDragStop", function() RowDragStop(r) end)
    r.ov:RegisterForClicks("RightButtonUp")
    r.ov:SetScript("OnClick", function() CycleManualRole(r) end)
    r.ov:SetShown(editMode)
    r:SetScript("OnEnter", function() end)
    r:SetScript("OnLeave", function() end)
    r:SetScript("OnHide", function() end)
    SecureHandlerWrapScript(r, "OnEnter", keyHeader, HOVER_ENTER)
    SecureHandlerWrapScript(r, "OnLeave", keyHeader, HOVER_LEAVE)
    SecureHandlerWrapScript(r, "OnHide", keyHeader, HOVER_LEAVE) -- Tasten nie haengen lassen

    RegisterUnitWatch(r)
    r.watched = true
    rowByUnit[unit] = r
    return r
end

-- Sichtbarkeit per Einheit an/aus (nur ausserhalb des Kampfes)
local function SetWatched(r, on)
    if not r then return end
    if on then
        if not r.watched then RegisterUnitWatch(r); r.watched = true end
    else
        if r.watched ~= false then UnregisterUnitWatch(r) end
        r.watched = false
        r:Hide()
    end
end

local function SetRowUnit(r, unit) -- nur ausserhalb des Kampfes
    if r.unit == unit then return end
    if rowByUnit[r.unit] == r then rowByUnit[r.unit] = nil end
    r.unit = unit
    r:SetAttribute("unit", unit)
    for _, b in ipairs(r.slots) do b:SetAttribute("unit", unit) end
    for _, b in ipairs(r.buffs) do b:SetAttribute("unit", unit) end
    r.cleanse:SetAttribute("unit", unit)
    if r.dcont and r.dcont.SetUnit then pcall(r.dcont.SetUnit, r.dcont, unit) end
    if r.fcont and r.fcont.SetUnit then pcall(r.fcont.SetUnit, r.fcont, unit) end
    for _, b in ipairs(r.buffs or {}) do
        if b.bcont and b.bcont.SetUnit then pcall(b.bcont.SetUnit, b.bcont, unit) end
    end
    for _, b in ipairs(r.buffs) do if b.bcont and b.bcont.SetUnit then pcall(b.bcont.SetUnit, b.bcont, unit) end end
    rowByUnit[unit] = r
    ApplyClicks(r)
end

local function EnsureButtons(r, nSlots, nBuffs)
    for j = #r.slots + 1, nSlots do
        local b = CreateActionButton(r, r:GetName() .. "Slot" .. j, "slots", j, r.unit)
        r.slots[j] = b
        r:SetAttribute("lh-slot" .. j, b:GetName())
    end
    for j = #r.buffs + 1, nBuffs do
        r.buffs[j] = CreateActionButton(r, r:GetName() .. "Buff" .. j, "buffs", j, r.unit)
    end
end

local function EnsurePotions()
    for j = #potionButtons + 1, db.numPotions do
        potionButtons[j] = CreateActionButton(potionBar, "LeinhealnPotion" .. j, "potions", j, nil)
    end
end

ApplyClicks = function(r) -- nur ausserhalb des Kampfes
    for _, k in ipairs(ns.CLICK_KEYS) do
        local mod, btn = k[1], k[2]
        local info = db.clickCast and db.clicks[mod .. btn] or nil
        if db.specialMenu == mod .. btn then info = { kind = "special", id = "menu" }
        elseif db.specialTarget == mod .. btn then info = { kind = "special", id = "target" } end
        for _, a in ipairs({ "type", "spell", "macro", "item", "macrotext" }) do
            r:SetAttribute(mod .. a .. btn, nil)
        end
        local u = r.unit
        local isMenu = info and info.kind == "special" and info.id == "menu"
        if mod == "" and btn == 1 and db.deadClick and res.name and not (info and info.kind == "macro") and not isMenu then
            -- Tot-Klick: Tote werden wiederbelebt, sonst normale Belegung bzw. Ziel auswaehlen
            local text = "/cast [@" .. u .. ",dead] " .. res.name
            if info and info.kind == "spell" then
                text = text .. "; [@" .. u .. "] " .. (IsFixedRank(info, "clicks") and SpellCastName(info.id) or (C_Spell.GetSpellName(info.id) or ""))
            elseif info and info.kind == "item" then
                text = text .. "\n/use [@" .. u .. ",nodead] item:" .. info.id
            else
                text = text .. "\n/target " .. u
            end
            r:SetAttribute("type1", "macro")
            r:SetAttribute("macrotext1", text)
        elseif info then
            local t, attr, val = ActionAttr(info, "clicks")
            r:SetAttribute(mod .. "type" .. btn, t)
            if attr then r:SetAttribute(mod .. attr .. btn, val) end
        elseif mod == "" and btn == 1 then
            r:SetAttribute("type1", "target")
        end
    end
end

---------------------------------------------------------------------------
-- Anzeige-Updates
---------------------------------------------------------------------------
local ROLE_ATLAS = { TANK = "roleicon-tiny-tank", HEALER = "roleicon-tiny-healer", DAMAGER = "roleicon-tiny-dps" }

-- Texte und Rollensymbol auf dem Balken anordnen
local function PositionTexts(r)
    local L = r.L or (db and db.layouts["5"])
    if not L then return end
    local w = L.width or 160
    local top = r.textTop
    local roleShown = r.role:IsShown()
    local rpos = db.rolePos or "inline"
    local inline = roleShown and rpos == "inline"
    r.role:ClearAllPoints()
    r.leftText:ClearAllPoints()
    r.rightText:ClearAllPoints()
    if rpos == "topleft" then r.role:SetPoint("TOPLEFT", 1, -1)
    elseif rpos == "topright" then r.role:SetPoint("TOPRIGHT", -1, -1)
    elseif rpos == "bottomright" then r.role:SetPoint("BOTTOMRIGHT", -1, 1)
    else r.role:SetPoint(top and "TOPLEFT" or "LEFT", 3, top and -2 or 0) end
    local roleW = inline and (r.role:GetWidth() + 2) or 0
    local mode = L.textPos or "sides"
    local hasRight = L.textRight ~= "none"
    local hasLeft = L.textLeft ~= "none"
    if mode == "center" then
        local gap = (hasLeft and hasRight) and math.floor((L.nameSize > 0 and L.nameSize or 10) / 2) + 1 or 0
        if top then
            r.leftText:SetPoint("TOP", 0, -2)
            r.rightText:SetPoint("TOPRIGHT", -3, -2)
        else
            r.leftText:SetPoint("CENTER", 0, hasRight and gap or 0)
            r.rightText:SetPoint("CENTER", 0, hasLeft and -gap or 0)
        end
        r.leftText:SetWidth(math.max(w - 6 - 2 * roleW, 10))
        r.leftText:SetJustifyH("CENTER")
    elseif mode == "stacked" then
        if inline then r.leftText:SetPoint("TOPLEFT", r.role, "TOPRIGHT", 2, 0)
        else r.leftText:SetPoint("TOPLEFT", 4, -2) end
        r.rightText:SetPoint("BOTTOMRIGHT", -4, 2)
        r.leftText:SetWidth(math.max(w - 8 - roleW, 10))
        r.leftText:SetJustifyH("LEFT")
    else
        if inline then
            r.leftText:SetPoint(top and "TOPLEFT" or "LEFT", r.role, top and "TOPRIGHT" or "RIGHT", 2, 0)
        else
            r.leftText:SetPoint(top and "TOPLEFT" or "LEFT", 4, top and -2 or 0)
        end
        r.rightText:SetPoint(top and "TOPRIGHT" or "RIGHT", -4, top and -2 or 0)
        r.leftText:SetWidth(math.max((hasRight and w * 0.66 or w - 8) - roleW, 10))
        r.leftText:SetJustifyH("LEFT")
    end
end
ns.PositionTexts = PositionTexts

local function SetRole(r, role)
    local show = db.showRole and ROLE_ATLAS[role] ~= nil
    if show then
        local ok, res = pcall(r.role.SetAtlas, r.role, ROLE_ATLAS[role])
        if not ok or res == false then
            r.role:SetTexture("Interface\\LFGFrame\\UI-LFG-ICON-PORTRAITROLES")
            if GetTexCoordsForRoleSmallCircle then r.role:SetTexCoord(GetTexCoordsForRoleSmallCircle(role)) end
        end
    end
    r.role:SetShown(show)
    PositionTexts(r)
end

-- Rollen per Hand (nur für dich sichtbar, gespeichert pro Spielername, accountweit)
local ROLE_CYCLE = { NONE = "TANK", TANK = "HEALER", HEALER = "DAMAGER", DAMAGER = "NONE" }
local ROLE_NAME = { NONE = "keine Rolle", TANK = "Tank", HEALER = "Heiler", DAMAGER = "DD" }
local function RowName(r)
    local n
    pcall(function()
        local v = GetUnitName(r.unit, true)
        if v and not issecret(v) then n = v end
    end)
    return n
end
local function ManualRole(r)
    local n = root and root.manualRoles and RowName(r)
    return n and root.manualRoles[n]
end

local function UpdateRole(r)
    local role = "NONE"
    pcall(function()
        local v = UnitGroupRolesAssigned(r.unit)
        if not issecret(v) and v then role = v end
    end)
    if role == "NONE" then role = ManualRole(r) or "NONE" end
    SetRole(r, role)
end

CycleManualRole = function(r)
    local n = RowName(r)
    if not n then print("|cff33ff99Leinheal'n:|r In dieser Zeile ist gerade kein Spieler."); return end
    root.manualRoles = root.manualRoles or {}
    local new = ROLE_CYCLE[root.manualRoles[n] or "NONE"]
    root.manualRoles[n] = (new ~= "NONE") and new or nil
    UpdateRole(r)
    print("|cff33ff99Leinheal'n:|r " .. n .. " ist jetzt: " .. ROLE_NAME[new] .. " (nur für dich)")
end

-- UTF-8-sicher kuerzen (Umlaute zaehlen als ein Zeichen)
local function Utf8Cut(str, n)
    if not n or n <= 0 then return str end
    local i, count = 1, 0
    while i <= #str do
        count = count + 1
        if count > n then return str:sub(1, i - 1) end
        local c = str:byte(i)
        i = i + ((c >= 240 and 4) or (c >= 224 and 3) or (c >= 192 and 2) or 1)
    end
    return str
end
ns.Utf8Cut = Utf8Cut

local function SetUnitText(fs, mode, u, isDead, L)
    if mode == "none" then fs:SetText(""); return end
    if mode == "name" then
        local n = UnitName(u)
        if issecret(n) then fs:SetText(n)
        else fs:SetText(Utf8Cut(n or "", L and L.nameMax or 0)) end
        local c
        if L and L.nameColor == "class" then
            local _, class = UnitClass(u)
            if not issecret(class) and class then c = RAID_CLASS_COLORS[class] end
        end
        if c then fs:SetTextColor(c.r, c.g, c.b) else fs:SetTextColor(1, 1, 1) end
        return
    end
    fs:SetTextColor(1, 1, 1)
    if isDead then fs:SetText("Tot"); return end
    local ok = pcall(function()
        local hp, mx = UnitHealth(u), UnitHealthMax(u)
        local plain = not issecret(hp) and not issecret(mx)
        if mode == "percent" then
            if plain then
                fs:SetFormattedText("%d%%", mx > 0 and math.floor(hp / mx * 100 + 0.5) or 0)
            else
                fs:SetFormattedText("%d%%", UnitHealthPercent(u, true, CurveConstants.ScaleTo100))
            end
        elseif mode == "current" then
            if plain then fs:SetText(Short(hp)) else fs:SetText(AbbreviateNumbers(hp)) end
        elseif mode == "deficit" then
            if plain then
                local m = mx - hp
                fs:SetText(m > 0 and ("-" .. Short(m)) or "")
            else
                fs:SetText(AbbreviateNumbers(UnitHealthMissing(u)))
            end
        end
    end)
    if not ok then fs:SetText("") end
end

local function UpdateRowMana(r)
    if not (r.L and r.L.showRowMana) then return end
    pcall(function()
        local u = r.unit
        r.mana:SetMinMaxValues(0, UnitPowerMax(u))
        r.mana:SetValue(UnitPower(u))
        local pt = UnitPowerType(u)
        if not issecret(pt) and pt and PowerBarColor[pt] then
            local c = PowerBarColor[pt]
            r.mana:SetStatusBarColor(c.r, c.g, c.b)
        end
    end)
end

local function UpdateTarget(r)
    if preview > 0 or not db.showTarget then r.target:Hide(); return end
    local ok, is = pcall(UnitIsUnit, r.unit, "target")
    if ok and issecret(is) then
        r.target:Show()
        if r.target.SetAlphaFromBoolean then pcall(r.target.SetAlphaFromBoolean, r.target, is, 1, 0) end
    else
        r.target:SetAlpha(1)
        r.target:SetShown(ok and is and true or false)
    end
end

local function UpdateAggro(r)
    if preview > 0 or not db.showAggro then r.aggro:Hide(); return end
    local ok, s = pcall(UnitThreatSituation, r.unit)
    r.aggro:SetShown(ok and not issecret(s) and s ~= nil and s >= 2)
end

local function UpdateRes(r)
    if preview > 0 or not db.showRes then r.res:Hide(); return end
    local ok, v = pcall(UnitHasIncomingResurrection, r.unit)
    r.res:SetShown(ok and not issecret(v) and v and true or false)
end

local function SetIconIndex(tex, idx)
    local c, row = (idx - 1) % 4, math.floor((idx - 1) / 4)
    tex:SetTexCoord(c * 0.25, (c + 1) * 0.25, row * 0.25, (row + 1) * 0.25)
end

local function UpdateRaidIcon(r)
    if preview > 0 or not db.showRaidIcon then r.raidIcon:Hide(); return end
    local ok, idx = pcall(GetRaidTargetIndex, r.unit)
    if ok and not issecret(idx) and idx and idx >= 1 and idx <= 8 then
        SetIconIndex(r.raidIcon, idx)
        r.raidIcon:Show()
    else
        r.raidIcon:Hide()
    end
end

local READY_TEX = {
    ready = READY_CHECK_READY_TEXTURE or "Interface\\RaidFrame\\ReadyCheck-Ready",
    notready = READY_CHECK_NOT_READY_TEXTURE or "Interface\\RaidFrame\\ReadyCheck-NotReady",
    waiting = READY_CHECK_WAITING_TEXTURE or "Interface\\RaidFrame\\ReadyCheck-Waiting",
}
local readyActive = false
local function UpdateReady(r)
    if preview > 0 or not db.showReady or not readyActive then r.ready:Hide(); return end
    local ok, st = pcall(GetReadyCheckStatus, r.unit)
    if ok and not issecret(st) and st and READY_TEX[st] then
        r.ready:SetTexture(READY_TEX[st])
        r.ready:Show()
    else
        r.ready:Hide()
    end
end

local function CounterItem()
    if db.counterItem then return db.counterItem end
    local _, c = UnitClass("player")
    if c == "WARLOCK" then return 6265 end -- Seelensplitter
end
ns.CounterItem = CounterItem

local function UpdateCounter(r)
    local id = db.counterOn and CounterItem()
    local mine = id and not r.isPet and (r.isSelf or IsPlayerUnit(r.unit))
    if mine and db.selfRow and selfRow and not r.isSelf then mine = false end
    if not mine then if r.counter then r.counter:Hide() end return end
    if not r.counter then
        r.counter = r.textFrame:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall")
        r.counter:SetPoint("BOTTOMRIGHT", -2, 1)
    end
    local n = C_Item.GetItemCount(id, false, false)
    if issecret(n) then n = "?" end
    local okT, tex = pcall(C_Item.GetItemIconByID, id)
    r.counter:SetText(((okT and tex) and ("|T" .. tex .. ":0|t") or "") .. tostring(n or 0))
    r.counter:Show()
end

local function UpdateRow(r)
    if preview > 0 then return end
    local u = r.unit
    if not Exists(u) then return end
    local mx = UnitHealthMax(u)
    r.hp:SetMinMaxValues(0, mx)
    r.hp:SetValue(UnitHealth(u))
    if db.showHealPred then
        r.heal:Show()
        pcall(function() r.heal:SetMinMaxValues(0, mx); r.heal:SetValue(nz(UnitGetIncomingHeals(u))) end)
    else
        r.heal:Hide()
    end
    if db.showAbsorb then
        r.absorb:Show()
        pcall(function() r.absorb:SetMinMaxValues(0, mx); r.absorb:SetValue(nz(UnitGetTotalAbsorbs(u))) end)
    else
        r.absorb:Hide()
    end
    local dead = UnitIsDeadOrGhost(u)
    local isDead = not issecret(dead) and dead
    local _, class = UnitClass(u)
    local c
    if db.classColors and not issecret(class) and class then c = RAID_CLASS_COLORS[class] end
    if r.isPet then c = { r = 0.45, g = 0.72, b = 0.3 } end
    if isDead then r.hp:SetStatusBarColor(0.4, 0.4, 0.4)
    elseif c then r.hp:SetStatusBarColor(c.r, c.g, c.b)
    else r.hp:SetStatusBarColor(0.2, 0.8, 0.2) end
    UpdateRole(r)
    local L = r.L or db.layouts["5"]
    SetUnitText(r.leftText, L.textLeft, u, isDead, L)
    SetUnitText(r.rightText, L.textRight, u, isDead, L)
    UpdateRaidIcon(r)
    UpdateRowMana(r)
    UpdateTarget(r)
    UpdateAggro(r)
    UpdateRes(r)
    UpdateCounter(r)
end

local function UpdateRange(r)
    if preview > 0 or not r:IsVisible() then return end
    if r.unit == "player" or not db.showRange then r:SetAlpha(1); return end
    pcall(function()
        local inR, checked = UnitInRange(r.unit)
        if issecret(inR) then
            if r.SetAlphaFromBoolean then r:SetAlphaFromBoolean(inR, 1, 0.45) end
        elseif not issecret(checked) and checked and not inR then
            r:SetAlpha(0.45)
        else
            r:SetAlpha(1)
        end
    end)
end

local function UnitHasBuff(unit, spellID)
    if not (C_UnitAuras and C_UnitAuras.GetAuraDataBySpellName) then return nil end
    local name = C_Spell.GetSpellName(spellID)
    if not name then return nil end
    local ok, aura = pcall(C_UnitAuras.GetAuraDataBySpellName, unit, name, "HELPFUL")
    if not ok or issecret(aura) then return nil, nil, nil, name end
    if aura == nil then return false, nil, nil, name end
    local exp, dur = aura.expirationTime, aura.duration
    if not issecret(dur) and dur and dur > 0 then db.buffDur[name] = dur end
    if issecret(exp) then return true, nil, aura, name end
    return true, exp, aura, name
end
ns.UnitHasBuff = UnitHasBuff

local function SetLeftText(b, left)
    if left < 60 then b.border:Show() end
    b.text:SetText(left >= 60 and (math.floor(left / 60) .. "m") or tostring(math.floor(left)))
end

-- Stufe 3: eigene Zauber merken
local function TrackText(b, unit, name)
    local t = castTrack[unit] and name and castTrack[unit][name]
    local dur = name and db.buffDur[name]
    if t and dur then
        local left = dur - (GetTime() - t)
        if left > 0 then
            b.icon:SetAlpha(0.4)
            SetLeftText(b, left)
        end
    end
end

local function UpdateBuffs(r)
    local inCombat = InCombatLockdown()
    local exists = preview == 0 and Exists(r.unit)
    for j = 1, math.min(r.nBuffs, #r.buffs) do
        local b, info = r.buffs[j], db.buffs[j]
        b.border:Hide()
        b.text:SetText("")
        if info then b.icon:SetAlpha(1) end
        local durShown = false
        if b.engine then
            -- das Spiel deckt den Rand mit dem Buff-Symbol ab, solange dein Buff drauf ist
            b.border:SetShown(exists and true or false)
        elseif info and info.kind == "item" and exists and not inCombat and select(2, ItemBuff(info)) then
            -- Essen: der Satt-Buff hat keine feste Zauber-ID, deshalb nur ausserhalb des Kampfes per Name
            local fed = false
            for _, n in ipairs(WELL_FED) do
                local ok, a = pcall(C_UnitAuras.GetAuraDataBySpellName, r.unit, n, "HELPFUL")
                if ok and not issecret(a) and a then
                    fed = true
                    local ex = a.expirationTime
                    if not issecret(ex) and ex and ex > 0 then b.icon:SetAlpha(0.4); SetLeftText(b, ex - GetTime()) end
                    break
                end
            end
            if not fed then b.border:Show() end
        elseif info and (info.kind == "spell" or ItemBuff(info)) and exists then
            local sid = info.kind == "spell" and info.id or ItemBuff(info)
            local has, exp, aura, name = UnitHasBuff(r.unit, sid)
            if has == false then
                b.border:Show()
            elseif has then
                b.icon:SetAlpha(0.4)
                local left = exp and exp > 0 and (exp - GetTime()) or nil
                if left then
                    SetLeftText(b, left)
                elseif aura and C_UnitAuras.GetAuraDuration then
                    -- Stufe 2: versteckte Zeit direkt als Uhrzeiger anzeigen
                    local okI, iid = pcall(function() return aura.auraInstanceID end)
                    if okI and not issecret(iid) and iid then
                        durShown = pcall(function()
                            b.acd:SetCooldownFromDurationObject(C_UnitAuras.GetAuraDuration(r.unit, iid))
                        end)
                    end
                    if not durShown then TrackText(b, r.unit, name) end
                else
                    TrackText(b, r.unit, name)
                end
            else
                TrackText(b, r.unit, name)
            end
        end
        if not durShown then pcall(b.acd.Clear, b.acd) end
    end
    -- Buff-Marker: goldene Ecke, wenn keine Buff-Felder sichtbar sind und ein Buff fehlt
    local missing = false
    if r.L and r.L.buffMarker and r.nBuffs == 0 and exists and not inCombat then
        for j = 1, MAX_BUFFS do
            local info = db.buffs[j]
            if info and info.kind == "spell" and UnitHasBuff(r.unit, info.id) == false then missing = true; break end
        end
    end
    r.marker:SetShown(missing)
end

local function UpdateCleanse(r)
    if preview > 0 then return false end
    local d = r:IsVisible() and Exists(r.unit) and HasDispellable(r.unit) == true or false
    if CleanseOn(r.L) then SetCleanseGlow(r.cleanse, d) end
    r.cframe:SetShown(CleanseFrameOn(r.L) and not r.fcont and d and true or false)
    return d
end

-- Ereignisse kommen teils unter "player", die Zeile heisst aber z. B. "raid7"
local function ForRowsOfUnit(u, fn)
    local direct = rowByUnit[u]
    if direct then fn(direct) end
    if type(u) ~= "string" or not (u == "player" or u:find("^party") or u:find("^raid")) then return end
    ForEachRow(function(x)
        if x ~= direct and x:IsVisible() then
            local ok, same = pcall(UnitIsUnit, x.unit, u)
            if ok and not issecret(same) and same then fn(x) end
        end
    end)
end

local function SetSpellCD(cd, id)
    local ok = pcall(function()
        local d = C_Spell.GetSpellCooldownDuration and C_Spell.GetSpellCooldownDuration(id)
        if d and cd.SetCooldownFromDurationObject then cd:SetCooldownFromDurationObject(d) else error("fallback") end
    end)
    if ok then return end
    pcall(function()
        local i = C_Spell.GetSpellCooldown(id)
        if i and not issecret(i.startTime) then cd:SetCooldown(i.startTime, i.duration) end
    end)
end

local function SetItemCD(cd, id)
    pcall(function()
        local s, d = C_Container.GetItemCooldown(id)
        if not issecret(s) and s then cd:SetCooldown(s, d) end
    end)
end

local function IsKnown(id)
    local known, anyAnswer = false, false
    for _, fn in ipairs({ IsPlayerSpell, IsSpellKnownOrOverridesKnown, IsSpellKnown,
                          C_SpellBook and C_SpellBook.IsSpellKnown }) do
        if fn then
            local ok, k = pcall(fn, id)
            if ok and not issecret(k) then
                anyAnswer = true
                if k then known = true end
            end
        end
    end
    return known or not anyAnswer
end

local function UpdateUsable(b, info)
    if not (b and info) then return end
    local r, g, bl, desat = 1, 1, 1, false
    if info.kind == "spell" then
        if not IsKnown(info.id) then
            r, g, bl, desat = 0.85, 0.15, 0.15, true
        else
            local ok, _, noMana = pcall(C_Spell.IsSpellUsable, info.id)
            if ok and not issecret(noMana) and noMana then r, g, bl = 1, 0.3, 0.3 end
        end
    elseif info.kind == "item" then
        local n = C_Item.GetItemCount(info.id, false, true)
        if not issecret(n) and n == 0 then r, g, bl, desat = 0.85, 0.15, 0.15, true end
    end
    b.icon:SetDesaturated(desat)
    b.icon:SetVertexColor(r, g, bl)
end

local function UpdateButtonState(b, info)
    if not (b and info) then return end
    if info.kind == "spell" then
        SetSpellCD(b.cd, info.id)
    elseif info.kind == "item" then
        SetItemCD(b.cd, info.id)
        local n = C_Item.GetItemCount(info.id, false, true)
        if not issecret(n) and n then
            if b.group == "buffs" and b.rank then b.rank:SetText(n); b.rank:SetTextColor(1, 1, 1)
            else b.text:SetText(n) end
        end
    end
end

local function ForEachVisibleButton(fn)
    ForEachRow(function(r)
        if r:IsVisible() then
            for j = 1, math.min(r.nSlots, #r.slots) do fn(r.slots[j], db.slots[j]) end
            for j = 1, math.min(r.nBuffs, #r.buffs) do fn(r.buffs[j], db.buffs[j]) end
        end
    end)
    for j = 1, math.min(db.numPotions, #potionButtons) do fn(potionButtons[j], db.potions[j]) end
end

local usableDirty = true
local function UpdateCooldowns()
    usableDirty = true
    ForEachVisibleButton(UpdateButtonState)
end

---------------------------------------------------------------------------
-- Mana und 5-Sekunden-Regel
---------------------------------------------------------------------------
local function GameRegen()
    if not GetPowerRegen then return nil end
    local ok, inactive, active = pcall(GetPowerRegen)
    if not ok or issecret(inactive) or issecret(active) then return nil end
    return inactive, active
end
ns.GameRegen = GameRegen

local function OnManaUpdate()
    local pt = Enum.PowerType.Mana
    local cur, mx = UnitPower("player", pt), UnitPowerMax("player", pt)
    manaBar:SetMinMaxValues(0, mx)
    manaBar:SetValue(cur)
    mana.secret = issecret(cur) or issecret(mx)
    if mana.secret then mana.last, mana.cur = nil, nil; return end
    mana.cur, mana.max = cur, mx
    if mana.last and cur < mana.last then mana.fsrStart = GetTime() end
    mana.last = cur
end

-- 5-Sekunden-Streifen oben im eigenen Lebensbalken (laeuft unabhaengig von der Manaleiste)
local stripeFrame = CreateFrame("Frame")
local stripeWasOn = false
stripeFrame:SetScript("OnUpdate", function()
    local on = db and db.fsrStripe and mana.fsrStart and (GetTime() - mana.fsrStart) < 5 or false
    if not on and not stripeWasOn then return end -- nichts zu tun, spart Leistung
    stripeWasOn = on
    local frac = on and (GetTime() - mana.fsrStart) / 5 or 0
    local r = rowByUnit["player"]
    if r then
        if on and r:IsVisible() then
            local w = r.hp:GetWidth()
            r.fsr:SetHeight(math.max(2, math.floor(r.hp:GetHeight() * 0.1)))
            r.fsr:SetWidth(math.max(1, w * frac))
            r.fsr:Show()
        else
            r.fsr:Hide()
        end
    end
    -- in Raid-Zeilen steht man ggf. unter "raidN"
    if not r or not r:IsVisible() then
        ForEachRow(function(x)
            if x ~= r and x.fsr then
                local mine = false
                if on and x:IsVisible() then
                    local okU, same = pcall(UnitIsUnit, x.unit, "player")
                    mine = okU and not issecret(same) and same
                end
                if mine then
                    x.fsr:SetHeight(math.max(2, math.floor(x.hp:GetHeight() * 0.1)))
                    x.fsr:SetWidth(math.max(1, x.hp:GetWidth() * frac))
                    x.fsr:Show()
                elseif x.fsr:IsShown() then
                    x.fsr:Hide()
                end
            end
        end)
    end
end)

local manaAcc = 0
local function OnManaTick(_, elapsed)
    manaAcc = manaAcc + elapsed
    if manaAcc < 0.1 then return end
    manaAcc = 0
    local fsrLeft = mana.fsrStart and math.max(0, 5 - (GetTime() - mana.fsrStart)) or 0
    fsrBar:SetValue(fsrLeft)
    fsrBar:SetShown(db.manaFsr and fsrLeft > 0)
    manaFsrText:SetText((db.manaFsr and fsrLeft > 0) and string.format("5s %.1f", fsrLeft) or "")
    if db.manaPct then
        if not mana.secret and mana.max then
            manaPctText:SetFormattedText("%d%%", mana.max > 0 and math.floor(mana.cur / mana.max * 100 + 0.5) or 0)
        elseif not pcall(function()
            manaPctText:SetFormattedText("%d%%", UnitPowerPercent("player", Enum.PowerType.Mana, false, CurveConstants.ScaleTo100))
        end) then
            manaPctText:SetText("")
        end
    else
        manaPctText:SetText("")
    end
end

---------------------------------------------------------------------------
-- Schlachtzug: Zuordnung der Mitglieder zu Gruppenbloecken
---------------------------------------------------------------------------
local function AssignRaid()
    if InCombatLockdown() then assignPending = true; return end
    assignPending = false
    local fill, used = { 0, 0, 0, 0, 0, 0, 0, 0 }, {}
    local function place(g, i)
        if g < 1 or g > 8 or fill[g] >= 5 then return false end
        fill[g] = fill[g] + 1
        SetRowUnit(blocks[g].rows[fill[g]], "raid" .. i)
        used[i] = true
        return true
    end
    if IsInRaid() then
        for i = 1, MAX_RAID do
            local ok, name, _, sub = pcall(GetRaidRosterInfo, i)
            if ok and not issecret(name) and name and db.selfRow and IsPlayerUnit("raid" .. i) then
                used[i] = true -- du stehst in deiner eigenen Zeile
            elseif ok and not issecret(name) and name then
                if issecret(sub) or not sub or not place(sub, i) then
                    for g = 1, 8 do if place(g, i) then break end end
                end
            end
        end
    end
    -- restliche Zeilen bekommen unbenutzte (nicht existierende) Raid-Einheiten
    local nextFree = 1
    for g = 1, 8 do
        for k = fill[g] + 1, 5 do
            while used[nextFree] do nextFree = nextFree + 1 end
            SetRowUnit(blocks[g].rows[k], "raid" .. nextFree)
            used[nextFree] = true
        end
    end
end

---------------------------------------------------------------------------
-- Layout (nur ausserhalb des Kampfes)
---------------------------------------------------------------------------
local CLASSES = { "PRIEST", "WARRIOR", "MAGE", "DRUID", "ROGUE", "HUNTER", "PALADIN", "WARLOCK", "SHAMAN" }

local function FakeRow(r, i)
    local v = 35 + (i * 37) % 66
    r.hp:SetMinMaxValues(0, 100); r.hp:SetValue(v)
    r.heal:SetMinMaxValues(0, 100); r.heal:SetValue(i % 3 == 0 and 15 or 0); r.heal:SetShown(db.showHealPred)
    r.absorb:SetMinMaxValues(0, 100); r.absorb:SetValue(i % 4 == 0 and 10 or 0); r.absorb:SetShown(db.showAbsorb)
    r.mana:SetMinMaxValues(0, 100); r.mana:SetValue(60); r.mana:SetStatusBarColor(0.2, 0.4, 1)
    SetRole(r, i == 1 and "TANK" or (i == 2 and "HEALER" or "DAMAGER"))
    SetCleanseGlow(r.cleanse, i % 4 == 2)
    r.marker:SetShown(r.L and r.L.buffMarker and r.nBuffs == 0 and i % 5 == 3 or false)
    r.aggro:SetShown(db.showAggro and i == 1)
    r.target:SetAlpha(1); r.target:SetShown(db.showTarget and i == 3)
    r.res:SetShown(false)
    local c = RAID_CLASS_COLORS[CLASSES[(i - 1) % #CLASSES + 1]]
    if db.classColors and c then r.hp:SetStatusBarColor(c.r, c.g, c.b) else r.hp:SetStatusBarColor(0.2, 0.8, 0.2) end
    local function txt(mode)
        if mode == "name" then return Utf8Cut("Mitglied " .. i, r.L.nameMax)
        elseif mode == "percent" then return v .. "%"
        elseif mode == "current" then return Short(v * 120)
        elseif mode == "deficit" then return v < 100 and ("-" .. Short((100 - v) * 120)) or "" end
        return ""
    end
    r.leftText:SetText(txt(r.L.textLeft))
    r.rightText:SetText(txt(r.L.textRight))
    for _, pair in ipairs({ { r.leftText, r.L.textLeft }, { r.rightText, r.L.textRight } }) do
        if pair[2] == "name" and r.L.nameColor == "class" and c then pair[1]:SetTextColor(c.r, c.g, c.b)
        else pair[1]:SetTextColor(1, 1, 1) end
    end
    r.cframe:SetShown(CleanseFrameOn(r.L) and i % 4 == 2 or false)
    r.raidIcon:SetShown(db.showRaidIcon and i == 1 or false)
    if db.showRaidIcon and i == 1 then SetIconIndex(r.raidIcon, 8) end
    r.ready:SetShown(false)
    r:SetAlpha(1)
end

local GAP = 2

-- Masse einer Zeile fuer ein Layout L
local function Metrics(L)
    local rows = clamp(L.slotRows or 1, 1, 2)
    local size = L.slotSize
    local H = math.max(L.height, rows * size + (rows - 1) * GAP)
    local nSlots = L.numSlots
    local nBuffs = (L.buffMode == "off" or not M("buffFields")) and 0 or L.numBuffs
    local slotCols = math.ceil(nSlots / rows)
    local buffCols = (L.buffMode == "side") and math.ceil(nBuffs / rows) or 0
    local left = buffCols * (size + GAP) + 3 + (CleanseOn(L) and (H + 8) or 0)
    local right = slotCols * (size + GAP) + 3
    return { rows = rows, size = size, H = H, nSlots = nSlots, nBuffs = nBuffs,
             slotCols = slotCols, buffCols = buffCols, left = left, right = right }
end

local function LayoutRow(r, L, M)
    r.L = L
    r.nSlots, r.nBuffs = M.nSlots, M.nBuffs
    local w, H, size, rows = L.width, M.H, M.size, M.rows
    r:SetSize(w, H)
    r.bg:SetColorTexture(0, 0, 0, db.rowBgAlpha)
    local manaH = L.showRowMana and math.max(2, math.floor(H * 0.12)) or 0
    r.hp:SetPoint("BOTTOMRIGHT", -1, 1 + manaH)
    r.mana:SetHeight(math.max(manaH, 1))
    r.mana:SetShown(L.showRowMana)
    r.heal:SetWidth(w - 2)
    r.absorb:SetWidth(w - 2)
    local fsize = clamp(math.floor(math.min(H, 30) * 0.42), 8, 16)
    local rs = (db.roleSize and db.roleSize > 0) and db.roleSize or (fsize + 2)
    r.role:SetSize(rs, rs)
    r.res:SetSize(math.min(H - 4, 28), math.min(H - 4, 28))
    local iconS = clamp(math.floor(H * 0.55), 8, 20)
    r.raidIcon:SetSize(iconS, iconS)
    r.ready:SetSize(math.min(H - 2, 24), math.min(H - 2, 24))
    local flags = L.textOutline == "shadow" and "" or (L.textOutline or "OUTLINE")
    local function sizeFor(mode)
        if mode == "name" then return (L.nameSize and L.nameSize > 0) and L.nameSize or fsize end
        return (L.valueSize and L.valueSize > 0) and L.valueSize or fsize
    end
    for _, pair in ipairs({ { r.leftText, L.textLeft }, { r.rightText, L.textRight } }) do
        local fs = pair[1]
        fs:SetFont(STANDARD_TEXT_FONT, sizeFor(pair[2]), flags)
        fs:SetWordWrap(false)
        if L.textOutline == "shadow" then fs:SetShadowOffset(1, -1); fs:SetShadowColor(0, 0, 0, 1)
        else fs:SetShadowOffset(0, 0) end
    end
    EnsureButtons(r, M.nSlots, M.nBuffs)
    r:SetAttribute("lh-n", math.min(M.nSlots, #HOVER_KEYS))

    local blockH = rows * size + (rows - 1) * GAP
    local y0 = math.floor((H - blockH) / 2)
    for j, b in ipairs(r.slots) do
        b:SetSize(size, size)
        b:ClearAllPoints()
        if j <= M.nSlots then
            local col, row = (j - 1) % M.slotCols, math.floor((j - 1) / M.slotCols)
            b:SetPoint("TOPLEFT", r, "TOPRIGHT", GAP + 1 + col * (size + GAP), -(y0 + row * (size + GAP)))
            b:Show()
        else
            b:Hide()
        end
    end

    r.textTop = (L.buffMode == "inbar" and M.nBuffs > 0)
    local inbarSize = (L.buffSize and L.buffSize > 0) and L.buffSize or math.max(8, math.floor(H * 0.4))
    for j, b in ipairs(r.buffs) do
        b:ClearAllPoints()
        if j <= M.nBuffs then
            if L.buffMode == "inbar" then
                b:SetSize(inbarSize, inbarSize)
                b:SetFrameLevel(r.textFrame:GetFrameLevel() + 2)
                b:SetPoint("BOTTOMLEFT", r.hp, "BOTTOMLEFT", 2 + (j - 1) * (inbarSize + 1), 2)
            else
                local cols = math.max(M.buffCols, 1)
                local col, row = (j - 1) % cols, math.floor((j - 1) / cols)
                b:SetSize(size, size)
                b:SetFrameLevel(r:GetFrameLevel() + 2)
                b:SetPoint("TOPRIGHT", r, "TOPLEFT", -(GAP + 1 + col * (size + GAP)), -(y0 + row * (size + GAP)))
            end
            if b.bcont then pcall(b.bcont.SetFrameLevel, b.bcont, b:GetFrameLevel() + 3) end
            if b.bcont and b.bcont.lhText then
                local bsz = L.buffMode == "inbar" and inbarSize or size
                pcall(b.bcont.lhText.SetFont, b.bcont.lhText, STANDARD_TEXT_FONT, clamp(math.floor(bsz * 0.6), 8, 20), "OUTLINE")
            end
            b:Show()
        else
            b:Hide()
        end
    end

    local cs = math.min(H, 40)
    r.cleanse:SetSize(cs, cs)
    r.cleanse:ClearAllPoints()
    r.cleanse:SetPoint("RIGHT", r, "LEFT", -(GAP + 1 + M.buffCols * (size + GAP) + 6), 0)
    r.cleanse:SetShown(CleanseOn(L) and true or false)
    if r.dcont then pcall(r.dcont.SetShown, r.dcont, CleanseOn(L) and true or false) end
    if r.fcont then pcall(r.fcont.SetShown, r.fcont, CleanseFrameOn(L) and true or false) end
    if not CleanseFrameOn(L) then r.cframe:Hide() end
    if r.bcont then
        local mode = L.ownBuffs or "off"
        local bs = clamp(math.floor(H * 0.45), 8, 18)
        r.bcSize = bs
        for _, f in ipairs(r.bcFrames or {}) do pcall(f.SetSize, f, bs, bs) end
        pcall(r.bcont.ClearAllPoints, r.bcont)
        pcall(r.bcont.SetSize, r.bcont, OWN_BUFF_MAX * (bs + 1), bs)
        if mode == "left" then
            local off = GAP + 1 + M.buffCols * (size + GAP) + (CleanseOn(L) and (cs + 8) or 4)
            pcall(r.bcont.SetPoint, r.bcont, "RIGHT", r, "LEFT", -off, 0)
        else
            pcall(r.bcont.SetPoint, r.bcont, "BOTTOMRIGHT", r.hp, "BOTTOMRIGHT", -2, 2)
        end
        pcall(r.bcont.SetShown, r.bcont, mode ~= "off")
    end
    PositionTexts(r)
    ApplyClicks(r)
    UpdateCounter(r)
end

local function ActiveRaidSize()
    if preview > 5 then
        return preview <= 10 and "10" or (preview <= 25 and "25" or "40")
    end
    local n = GetNumGroupMembers and GetNumGroupMembers() or 40
    if issecret(n) then n = 40 end
    return n <= 10 and "10" or (n <= 25 and "25" or "40")
end
ns.ActiveRaidSize = ActiveRaidSize

local function UpdateTab()
    tab:SetShown(db.showTitle)
    local optionsOpen = ns.optionsFrame and ns.optionsFrame:IsShown()
    tab:SetAlpha((db.locked and not optionsOpen) and 0 or 1)
    local L = db.layouts[ActiveRaidSize()]
    local free = L.raidLayout == "free" and not db.locked
    for _, B in ipairs(blocks) do B.tab:SetShown((free or optionsOpen) and true or false) end
end
ns.UpdateTab = UpdateTab

local function Layout()
    if InCombatLockdown() then layoutPending = true; return end
    layoutPending = false

    local inRaid = (preview == 0 and IsInRaid()) or preview > 5
    local Lp = db.layouts["5"]
    local Mp = Metrics(Lp)
    local Lr = db.layouts[ActiveRaidSize()]
    local Mr = Metrics(Lr)
    ns.activeRaidL = Lr
    local La, Ma = Lp, Mp
    if inRaid then La, Ma = Lr, Mr end

    main:SetScale(db.scale)
    main.bg:SetColorTexture(0, 0, 0, db.bgAlpha)
    keyHeader:SetAttribute("lh-enabled", db.hoverKeys and true or false)
    if not db.hoverKeys then ClearOverrideBindings(keyHeader) end

    -- Gruppe: deine Zeile, Mitspieler (Liste/Gitter/Kompakt), Begleiter
    local selfOn = db.selfRow and selfRow ~= nil
    local mode = Lp.othersMode or "list"
    local cols = tonumber(mode:match("^grid(%d)$") or "") or 1
    local grid = cols > 1
    local Lo, Mo = Lp, Mp
    if mode ~= "list" or db.fieldsSelfOnly then
        local ow = (Lp.othersWidth or 0) > 0 and Lp.othersWidth
            or (grid and math.floor((Lp.width - (cols - 1) * Lp.spacing) / cols) or Lp.width)
        local oh = (Lp.othersHeight or 0) > 0 and Lp.othersHeight
            or (mode == "compact" and math.max(12, math.floor(Lp.height * 0.6)) or Lp.height)
        local over = { width = math.max(ow, 30), height = oh, numSlots = 0, numBuffs = 0 }
        if grid and CleanseOn(Lp) then over.cleanseMode = "frame" end -- Feld links wuerde den Nachbarn verdecken
        Lo = View(Lp, over)
        Mo = Metrics(Lo)
    end
    local x0 = selfOn and Mo.left or Mp.left

    local left = inRaid and 0 or x0
    local y = -3
    ns.LayoutPotions()

    local manaH = db.manaHeight + 4
    manaBlock:SetSize(La.width, db.manaHeight)
    local _, pclass = UnitClass("player")
    local noMana = pclass == "WARRIOR" or pclass == "ROGUE"
    local mpos = (M("manaBar") and not noMana) and db.manaPos or "off"
    manaBlock:SetShown(mpos ~= "off")
    if mpos == "top" then
        manaBlock:ClearAllPoints()
        manaBlock:SetPoint("TOPLEFT", main, "TOPLEFT", inRaid and Mr.left or left, y)
        y = y - manaH
    end
    local fsize = clamp(math.floor(db.manaHeight * 0.75), 7, 16)
    manaPctText:SetFont(STANDARD_TEXT_FONT, fsize, "OUTLINE")
    manaFsrText:SetFont(STANDARD_TEXT_FONT, fsize, "OUTLINE")

    local rowsTop = y
    local yy = rowsTop
    local partyW = 0
    local p1 = partyRows[1]
    LayoutRow(p1, Lp, Mp)
    p1:ClearAllPoints()
    p1:SetPoint("TOPLEFT", main, "TOPLEFT", x0, yy)
    if not selfOn then
        yy = yy - (Mp.H + Lp.spacing)
        partyW = Lp.width + Mp.right
    end
    local function placeGrid(list, Lx, Mx, startIdx)
        local n = #list - startIdx + 1
        for k = startIdx, #list do
            local r = list[k]
            local idx = k - startIdx
            local col, row = idx % cols, math.floor(idx / cols)
            LayoutRow(r, Lx, Mx)
            r:ClearAllPoints()
            r:SetPoint("TOPLEFT", main, "TOPLEFT", x0 + col * (Lx.width + Lp.spacing), yy - row * (Mx.H + Lp.spacing))
        end
        local rowsN = math.ceil(n / cols)
        yy = yy - rowsN * (Mx.H + Lp.spacing)
        partyW = math.max(partyW, math.min(n, cols) * (Lx.width + Lp.spacing) + Mx.right)
    end
    placeGrid(partyRows, Lo, Mo, 2)
    local partyBottom = yy
    local partyLeft = x0

    -- deine eigene Zeile (frei verschiebbar, auch im Schlachtzug), eigene Groesse moeglich
    local Ls, Ms = Lp, Mp
    if (db.selfWidth or 0) > 0 or (db.selfHeight or 0) > 0 then
        Ls = View(Lp, { width = (db.selfWidth or 0) > 0 and db.selfWidth or Lp.width,
                        height = (db.selfHeight or 0) > 0 and db.selfHeight or Lp.height })
        Ms = Metrics(Ls)
    end
    if selfRow then
        selfRow:SetScale(db.scale)
        LayoutRow(selfRow, Ls, Ms)
        selfRow:ClearAllPoints()
        if db.selfPos then
            selfRow:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", db.selfPos[1], db.selfPos[2])
        else
            selfRow:SetPoint("BOTTOMLEFT", main, "TOPLEFT", x0, 24)
        end
        selfRow:SetMovable(true)
        selfRow:SetClampedToScreen(true)
    end
    rowByUnit["player"] = selfOn and selfRow or partyRows[1]

    -- Begleiter: unter der Gruppe, direkt unter deiner Zeile oder frei
    if petHolder then
        petHolder:SetScale(1) -- erbt die Skalierung vom Hauptfenster
        local pcols = (db.petCols or 0) > 0 and db.petCols or (db.petPos == "group" and cols or 1)
        local pw = (db.petWidth or 0) > 0 and db.petWidth or Lo.width
        local ph = (db.petHeight or 0) > 0 and db.petHeight or math.max(10, math.floor(Lo.height * 0.75))
        local Lpet = View(Lo, { numSlots = 0, numBuffs = 0, width = pw, height = ph,
                                cleanseMode = CleanseFrameOn(Lp) and "frame" or "off" })
        local Mpet = Metrics(Lpet)
        local gap = db.petGap or 2
        for k, r in ipairs(petRows) do
            local idx = k - 1
            local col, row = idx % pcols, math.floor(idx / pcols)
            LayoutRow(r, Lpet, Mpet)
            r:ClearAllPoints()
            r:SetPoint("TOPLEFT", petHolder, "TOPLEFT", col * (pw + gap), -row * (Mpet.H + gap))
        end
        local prow = math.ceil(#petRows / pcols)
        petHolder:SetSize(math.min(#petRows, pcols) * (pw + gap), prow * (Mpet.H + gap))
        petHolder:ClearAllPoints()
        local mine = selfOn and selfRow or partyRows[1]
        if db.petPos == "free" and db.petFreePos then
            petHolder:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", db.petFreePos[1], db.petFreePos[2])
        elseif db.petPos == "self" or db.petPos == "free" then
            petHolder:SetPoint("TOPLEFT", mine, "BOTTOMLEFT", 0, -gap)
        else
            petHolder:SetPoint("TOPLEFT", main, "TOPLEFT", partyLeft, partyBottom)
            if db.showPets then
                partyBottom = partyBottom - prow * (Mpet.H + gap)
                partyW = math.max(partyW, math.min(#petRows, pcols) * (pw + gap))
            end
        end
        petGrip:SetShown(editMode and db.showPets and db.petPos == "free")
    end
    if preview == 0 then
        SetWatched(partyRows[1], not selfOn)
        SetWatched(selfRow, selfOn)
        for _, pr in ipairs(petRows) do SetWatched(pr, db.showPets) end
    end

    -- Schlachtzug: Mitspieler auf Wunsch kleiner (wie bei der Gruppe), Felder auf Wunsch nur bei dir
    local rmode = Lr.othersMode or "list"
    local rcols = tonumber(rmode:match("^grid(%d)$") or "") or 1
    local small = rmode ~= "list" or (Lr.othersWidth or 0) > 0 or (Lr.othersHeight or 0) > 0
    local rover = { numSlots = 0, numBuffs = 0 }
    if small then
        rover.width = (Lr.othersWidth or 0) > 0 and Lr.othersWidth
            or (rcols > 1 and math.max(30, math.floor((Lr.width - (rcols - 1) * Lr.spacing) / rcols)) or Lr.width)
        rover.height = (Lr.othersHeight or 0) > 0 and Lr.othersHeight
            or (rmode == "compact" and math.max(12, math.floor(Lr.height * 0.6)) or Lr.height)
        if CleanseOn(Lr) and rcols > 1 then rover.cleanseMode = "frame" end
    end
    local LrO = View(Lr, rover)
    local MrO = Metrics(LrO)
    local Lc, Mc = Lr, Mr
    if small then Lc, Mc = LrO, MrO end -- im Raster haben alle Kaesten dieselbe Groesse
    local cellW = Mc.left + Lc.width + Mc.right
    local rowStep = Mc.H + Lr.spacing
    local per = Lr.raidGroupsPerRow
    local nGroups = preview > 5 and math.ceil(preview / 5) or Lr.raidGroups
    local function isVert(g) return (Lr.groupOrient[g] or Lr.raidOrient) == "vertical" end
    local blockW, blockH = 0, 0
    for g = 1, 8 do
        local v = isVert(g)
        blockW = math.max(blockW, v and cellW or 5 * cellW)
        blockH = math.max(blockH, v and 5 * rowStep or rowStep)
    end
    for g, B in ipairs(blocks) do
        local vertical = isVert(g)
        B.frame:SetSize(vertical and cellW or 5 * cellW, vertical and 5 * rowStep or rowStep)
        B.tab.t:SetText("Gruppe " .. g .. (vertical and " ||" or " –"))
        for k, r in ipairs(B.rows) do
            if small or (db.fieldsSelfOnly and not IsPlayerUnit(r.unit)) then LayoutRow(r, LrO, MrO) else LayoutRow(r, Lr, Mr) end
            r:ClearAllPoints()
            if vertical then
                r:SetPoint("TOPLEFT", B.frame, "TOPLEFT", Mc.left, -(k - 1) * rowStep)
            else
                r:SetPoint("TOPLEFT", B.frame, "TOPLEFT", Mc.left + (k - 1) * cellW, 0)
            end
        end
        B.frame:ClearAllPoints()
        local col, row = (g - 1) % per, math.floor((g - 1) / per)
        local p = Lr.blockPos[g]
        if Lr.raidLayout == "free" and p then
            B.frame:SetPoint(p[1], UIParent, p[3], p[4], p[5])
        else
            B.frame:SetPoint("TOPLEFT", main, "TOPLEFT", col * (blockW + 8), rowsTop - 14 - row * (blockH + 16))
        end
        B.frame:SetShown(g <= nGroups)
    end

    local bottom, width
    if inRaid and Lr.raidLayout == "auto" then
        local cols = math.min(per, nGroups)
        local rows = math.ceil(nGroups / per)
        bottom = rowsTop - 14 - rows * (blockH + 16)
        width = cols * (blockW + 8)
    elseif inRaid then
        bottom = rowsTop - 14
        width = cellW
    else
        bottom = partyBottom
        width = x0 + math.max(partyW, 40)
    end
    if mpos == "bottom" then
        manaBlock:ClearAllPoints()
        manaBlock:SetPoint("TOPLEFT", main, "TOPLEFT", inRaid and Mr.left or left, bottom - 2)
        bottom = bottom - manaH
    end
    main:SetSize(math.max(width, 120), -bottom + 4)
    main:ClearAllPoints()
    local mp = db.point
    main:SetPoint(mp[1], UIParent, mp[3], mp[4], mp[5])
    UpdateTab()

    if preview == 5 then
        for i, r in ipairs(partyRows) do FakeRow(r, i) end
        if db.showPets then for i, r in ipairs(petRows) do FakeRow(r, i + 5) end end
        if selfRow then FakeRow(selfRow, 1) end
    elseif preview > 5 then
        if selfRow then FakeRow(selfRow, 1) end
        local n = 0
        for _, B in ipairs(blocks) do
            for _, r in ipairs(B.rows) do
                n = n + 1
                if n <= preview then FakeRow(r, n) end
            end
        end
    end
    -- Texte/Rollen neu verankern (Text oben, wenn Buffs im Balken sitzen)
    if preview == 0 then ForEachRow(UpdateRole) end
end

---------------------------------------------------------------------------
-- Aktualisieren, Bearbeiten, Vorschau
---------------------------------------------------------------------------
RefreshGroup = function(group, index)
    if InCombatLockdown() then refreshPending = true; return end
    local info = db[group][index]
    if group == "potions" then
        if potionButtons[index] then ApplyAction(potionButtons[index], info) end
    else
        ForEachRow(function(r)
            local b = r[group][index]
            if b then ApplyAction(b, info) end
        end)
    end
    UpdateCooldowns()
    ForEachRow(UpdateBuffs)
end

local function RefreshAll()
    if InCombatLockdown() then refreshPending = true; return end
    refreshPending = false
    ForEachButton(function(b) ApplyAction(b, db[b.group][b.index]) end)
    PickCleanse()
    PickRes()
    ForEachRow(function(r)
        ApplyCleanse(r.cleanse); ApplyClicks(r)
        UpdateCleanse(r); UpdateRow(r); UpdateBuffs(r); UpdateRange(r)
    end)
    UpdateCooldowns()
    OnManaUpdate()
end
ns.RefreshActions = RefreshAll

function ns.ApplySettings()
    Layout()
    ForEachButton(function(b) if b.rank then SetRankText(b.rank, b.info, b.group) end end)
    if ns.Alerts_Apply then ns.Alerts_Apply() end
    ns.UpdateMinimapButton()
    if not InCombatLockdown() and preview == 0 then
        ForEachRow(function(r) ApplyClicks(r); UpdateRow(r); UpdateBuffs(r); UpdateCleanse(r) end)
        UpdateCooldowns()
    end
end

function ns.SetEditMode(on)
    editMode = on and true or false
    ForEachButton(function(b)
        if b.ov then b.ov:SetShown(editMode) end
        if b.rank then SetRankText(b.rank, b.info, b.group) end
    end)
    ForEachRow(function(r)
        r.ov:SetShown(editMode)
        r.cleanse.ov:SetShown(editMode)
    end)
    potionGrip:SetShown(editMode and M("potionBar") and db.numPotions > 0)
    if petGrip then petGrip:SetShown(editMode and db.showPets and db.petPos == "free") end
    if ns.Alerts_SetEditMode then ns.Alerts_SetEditMode(editMode) end
    UpdateTab()
end
function ns.IsEditMode() return editMode end

-- Startaufstellung: aktuelles Raster als Ausgangspunkt fuer freie Anordnung
function ns.RaidStartLayout()
    if InCombatLockdown() then Print("Im Kampf nicht möglich."); return end
    local L = ns.activeRaidL
    if not L then return end
    L.raidLayout = "auto"
    Layout()
    for g, B in ipairs(blocks) do
        local l, t = B.frame:GetLeft(), B.frame:GetTop()
        if l and t then L.blockPos[g] = { "TOPLEFT", "UIParent", "BOTTOMLEFT", Snap(l), Snap(t) } end
    end
    L.raidLayout = "free"
    Layout()
    Print("Startaufstellung gesetzt – jetzt kannst du die Gruppen verschieben.")
end

function ns.ToggleGroupOrient(g)
    if InCombatLockdown() then return end
    local L = ns.activeRaidL
    if not L then return end
    local cur = L.groupOrient[g] or L.raidOrient
    L.groupOrient[g] = (cur == "vertical") and "horizontal" or "vertical"
    ns.ApplySettings()
end

function ns.CurrentLayout()
    if preview > 5 or (preview == 0 and IsInRaid()) then return db.layouts[ActiveRaidSize()] end
    return db.layouts["5"]
end

local PARTY_VIS, RAID_VIS = "[group:raid] hide; show", "[group:raid] show; hide"

function ns.SetPreview(n)
    if InCombatLockdown() then Print("Im Kampf nicht möglich."); return end
    preview = n
    ForEachRow(function(r) UnregisterUnitWatch(r); r.watched = false end)
    if n > 0 then
        UnregisterStateDriver(partyC, "visibility")
        UnregisterStateDriver(raidC, "visibility")
        partyC:SetShown(n == 5)
        raidC:SetShown(n > 5)
        ForEachRow(function(r) r:Hide() end)
        if n == 5 then
            for _, r in ipairs(partyRows) do r:Show() end
            if db.showPets then for _, r in ipairs(petRows) do r:Show() end end
            if db.selfRow and selfRow then partyRows[1]:Hide() end
        else
            local c = 0
            for _, B in ipairs(blocks) do
                for _, r in ipairs(B.rows) do
                    c = c + 1
                    if c <= n then r:Show() end
                end
            end
        end
        if db.selfRow and selfRow then selfRow:Show() end
        Layout()
    else
        RegisterStateDriver(partyC, "visibility", PARTY_VIS)
        RegisterStateDriver(raidC, "visibility", RAID_VIS)
        ForEachRow(function(r) RegisterUnitWatch(r); r.watched = true end)
        AssignRaid()
        Layout()
        RefreshAll()
    end
    if ns.OnPreviewChanged then ns.OnPreviewChanged() end
end
function ns.GetPreview() return preview end

---------------------------------------------------------------------------
-- Profile
---------------------------------------------------------------------------
local function FillDefaults(p)
    for k, v in pairs(ns.DEFAULTS) do
        if p[k] == nil then p[k] = type(v) == "table" and CopyTable(v) or v end
    end
    for k, v in pairs(ns.DEFAULTS.mod) do
        if p.mod[k] == nil then p.mod[k] = v end
    end
    if p.cleanseSound == "duck" then p.cleanseSound = "off" end
    p.mod.auraContainer, p.mod.buffContainer = false, false -- Forever kennt die neue Container-Schnittstelle nicht
    for _, size in ipairs(ns.LAYOUT_SIZES) do
        local fresh = p.layouts[size] == nil
        p.layouts[size] = p.layouts[size] or {}
        local L = p.layouts[size]
        if fresh then -- Umstieg von v0.4: alte Werte uebernehmen
            if size == "5" then
                for _, k in ipairs({ "width", "height", "spacing", "numSlots", "numBuffs", "showCleanse",
                                     "textLeft", "textRight", "showRowMana" }) do
                    if p[k] ~= nil then L[k] = p[k] end
                end
                if p.height then L.slotSize = p.height end
            else
                if p.raidSlots then L.numSlots = p.raidSlots end
                if p.raidBuffs then L.numBuffs = p.raidBuffs end
                for _, k in ipairs({ "raidLayout", "raidOrient", "buffMarker", "showCleanse",
                                     "textLeft", "textRight", "showRowMana" }) do
                    if p[k] ~= nil then L[k] = p[k] end
                end
            end
        end
        if L.cleanseMode == nil and L.showCleanse == false then L.cleanseMode = "off" end -- Umstieg von v0.9
        for k, v in pairs(ns.LAYOUT_DEFAULTS[size]) do
            if L[k] == nil then L[k] = type(v) == "table" and CopyTable(v) or v end
        end
    end
end

function ns.ProfileList()
    local t = {}
    for name in pairs(root.profiles) do t[#t + 1] = name end
    table.sort(t)
    return t
end
-- Aussehen einer Gruppengröße auf eine andere übertragen (Raid-Anordnung bleibt)
local RAID_ONLY = { raidLayout = true, raidOrient = true, raidGroupsPerRow = true, raidGroups = true,
                    groupOrient = true, blockPos = true }
function ns.CopyLayout(from, to)
    if from == to or InCombatLockdown() then return false end
    local S, D = db.layouts[from], db.layouts[to]
    if not S or not D then return false end
    for k, v in pairs(S) do
        if not RAID_ONLY[k] then D[k] = type(v) == "table" and CopyTable(v) or v end
    end
    ns.ApplySettings()
    return true
end

function ns.CurrentProfile() return root.chars[charKey] or "Standard" end
function ns.CharKey() return charKey end

local lastSpecKey -- forward fuer die Spezialisierungs-Zuordnung

function ns.SetProfile(name, fromSpec)
    if InCombatLockdown() then Print("Im Kampf nicht möglich."); return end
    root.profiles[name] = root.profiles[name] or {}
    root.chars[charKey] = name
    db = root.profiles[name]
    FillDefaults(db)
    ns.db = db
    Layout()
    RefreshAll()
    -- von Hand gewaehlt: gilt ab jetzt fuer die aktuelle Spezialisierung
    if not fromSpec and lastSpecKey and ns.cdb then
        ns.cdb.specProfiles = ns.cdb.specProfiles or {}
        ns.cdb.specProfiles[lastSpecKey] = name
    end
    if not fromSpec then Print("Profil: " .. name) end
    if ns.OnProfileChanged then ns.OnProfileChanged() end
end

function ns.NewProfile(name)
    if not root.profiles[name] then root.profiles[name] = CopyTable(db) end
    ns.SetProfile(name)
end

-- Buff-Waechter, Waffenoel und Reagenzien gehoeren dem Charakter, nicht dem Profil
local CHAR_DEFAULTS = {
    watch = { list = {}, mainHand = false, offHand = false, warnBefore = 10, repeatEvery = 15, silentCombat = true },
    reagents = {},
}
function ns.SetupCharData()
    root.charData = root.charData or {}
    local cd = root.charData[charKey]
    if not cd then
        cd = {}
        if db.watch and not db.watchMoved then -- einmaliger Umzug aus dem Profil an den ersten Char
            cd.watch = CopyTable(db.watch)
            cd.reagents = CopyTable(db.reagents or {})
            db.watchMoved = true
        end
        root.charData[charKey] = cd
    end
    for k, v in pairs(CHAR_DEFAULTS) do
        if cd[k] == nil then cd[k] = CopyTable(v) end
    end
    for k, v in pairs(CHAR_DEFAULTS.watch) do
        if cd.watch[k] == nil then cd.watch[k] = type(v) == "table" and CopyTable(v) or v end
    end
    ns.cdb = cd
end

function ns.OtherChars()
    local t = {}
    for k in pairs(root.charData or {}) do if k ~= charKey then t[#t + 1] = k end end
    table.sort(t)
    return t
end

function ns.CopyCharData(from)
    local src = root.charData and root.charData[from]
    if not src then return end
    ns.cdb.watch = CopyTable(src.watch or CHAR_DEFAULTS.watch)
    ns.cdb.reagents = CopyTable(src.reagents or {})
    ns.SetupCharData()
    Print("Buff-Wächter und Reagenzien von " .. from .. " übernommen.")
end

function ns.ImportProfile(t)
    if InCombatLockdown() then Print("Im Kampf nicht möglich."); return end
    local cur = ns.CurrentProfile()
    root.profiles[cur] = t
    ns.SetProfile(cur)
end

function ns.DeleteProfile(name)
    if InCombatLockdown() then Print("Im Kampf nicht möglich."); return end
    name = name or ns.CurrentProfile()
    if name == "Standard" then Print("Das Profil „Standard“ kann nicht gelöscht werden."); return end
    root.profiles[name] = nil
    for k, v in pairs(root.chars) do if v == name then root.chars[k] = nil end end
    for _, cd in pairs(root.charData or {}) do
        for sk, pn in pairs(cd.specProfiles or {}) do if pn == name then cd.specProfiles[sk] = nil end end
    end
    if ns.CurrentProfile() == "Standard" and db ~= root.profiles.Standard then ns.SetProfile("Standard", true) end
    Print("Profil „" .. name .. "“ gelöscht.")
    if ns.OnProfileChanged then ns.OnProfileChanged() end
end

local function CleanName(name)
    name = name and name:gsub("^%s+", ""):gsub("%s+$", "") or ""
    if name == "" then Print("Bitte einen Namen eingeben."); return nil end
    return name
end

-- aktuelle Belegung unter neuem Namen speichern und dorthin wechseln
function ns.SaveProfileAs(name)
    if InCombatLockdown() then Print("Im Kampf nicht möglich."); return end
    name = CleanName(name)
    if not name then return end
    if root.profiles[name] then Print("Profil „" .. name .. "“ gibt es schon – nimm „Überschreiben“."); return end
    root.profiles[name] = CopyTable(db)
    ns.SetProfile(name)
end

-- aktuelle Belegung in ein bestehendes Profil schreiben
function ns.OverwriteProfile(name)
    if InCombatLockdown() then Print("Im Kampf nicht möglich."); return end
    if not root.profiles[name] then return end
    if name == ns.CurrentProfile() then Print("Das ist schon das aktive Profil."); return end
    root.profiles[name] = CopyTable(db)
    Print("Aktuelle Belegung nach „" .. name .. "“ gespeichert.")
end

function ns.RenameProfile(old, new)
    if InCombatLockdown() then Print("Im Kampf nicht möglich."); return end
    new = CleanName(new)
    if not new or not root.profiles[old] then return end
    if old == "Standard" then Print("„Standard“ kann nicht umbenannt werden."); return end
    if root.profiles[new] then Print("Profil „" .. new .. "“ gibt es schon."); return end
    root.profiles[new] = root.profiles[old]
    root.profiles[old] = nil
    for k, v in pairs(root.chars) do if v == old then root.chars[k] = new end end
    for _, cd in pairs(root.charData or {}) do
        for sk, pn in pairs(cd.specProfiles or {}) do if pn == old then cd.specProfiles[sk] = new end end
    end
    Print("Profil umbenannt: „" .. old .. "“ → „" .. new .. "“")
    if ns.OnProfileChanged then ns.OnProfileChanged() end
end

-- welche Profile gehoeren zu welcher Spezialisierung (fuer die Liste)
function ns.ProfileSpecs(name)
    local t = {}
    for sk, pn in pairs(ns.cdb and ns.cdb.specProfiles or {}) do if pn == name then t[#t + 1] = sk end end
    table.sort(t)
    return t
end

---------------------------------------------------------------------------
-- Spezialisierung erkennen und Profil mitwechseln
---------------------------------------------------------------------------
-- Forever: Primaer-/Sekundaer-Talente = Talentgruppe 1/2 (die Spezialisierungs-ID bleibt gleich)
local SPEC_GROUP_NAMES = { "Primäre Talente", "Sekundäre Talente" }
local function SpecKey()
    local S = C_SpecializationInfo
    if S and S.GetActiveSpecGroup then
        local ok, g = pcall(S.GetActiveSpecGroup)
        if ok and type(g) == "number" and not issecret(g) then return SPEC_GROUP_NAMES[g] or ("Talentgruppe " .. g) end
    end
    if GetActiveTalentGroup then
        local ok, g = pcall(GetActiveTalentGroup)
        if ok and type(g) == "number" then return SPEC_GROUP_NAMES[g] or ("Talentgruppe " .. g) end
    end
    return nil
end
ns.SpecKey = function() return lastSpecKey or SpecKey() end

local specPopup, askPending
local function ShowSpecPopup(key)
    if InCombatLockdown() then askPending = key; return end
    askPending = nil
    if not specPopup then
        local p = CreateFrame("Frame", "LeinhealnSpecPopup", UIParent, "BackdropTemplate")
        p:SetFrameStrata("DIALOG")
        p:SetPoint("CENTER", 0, 120)
        p:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
        p:SetBackdropColor(0.07, 0.07, 0.09, 0.96)
        p:SetBackdropBorderColor(0.96, 0.78, 0.3, 0.9)
        p:EnableMouse(true)
        p:SetMovable(true)
        p:RegisterForDrag("LeftButton")
        p:SetScript("OnDragStart", p.StartMoving)
        p:SetScript("OnDragStop", p.StopMovingOrSizing)
        p.title = p:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        p.title:SetPoint("TOP", 0, -10)
        p.sub = p:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        p.sub:SetPoint("TOP", p.title, "BOTTOM", 0, -4)
        p.sub:SetWidth(260)
        p.buttons = {}
        tinsert(UISpecialFrames, "LeinhealnSpecPopup")
        specPopup = p
    end
    local p = specPopup
    p.title:SetText("Leinheal'n – " .. key)
    p.sub:SetText(ns.cdb.specAsk and "Talente gewechselt. Welches Profil laden?" or "Neue Spezialisierung. Welches Profil gehört dazu? (Wird gemerkt und künftig automatisch geladen.)")
    local list = ns.ProfileList()
    local cur = ns.CurrentProfile()
    local function choose(name)
        ns.cdb.specProfiles = ns.cdb.specProfiles or {}
        ns.cdb.specProfiles[key] = name
        p:Hide()
        if name ~= ns.CurrentProfile() then
            ns.SetProfile(name, true)
            Print("Profil „" .. name .. "“ gehört jetzt zu „" .. key .. "“.")
        else
            Print("„" .. key .. "“ bleibt beim Profil „" .. name .. "“.")
        end
    end
    local y = -56
    for i, name in ipairs(list) do
        local b = p.buttons[i]
        if not b then
            b = CreateFrame("Button", nil, p, "UIPanelButtonTemplate")
            b:SetSize(240, 22)
            p.buttons[i] = b
        end
        b:ClearAllPoints()
        b:SetPoint("TOP", 0, y)
        local mapped = ns.cdb.specProfiles and ns.cdb.specProfiles[key] == name
        b:SetText((name == cur and (name .. " (aktiv)") or name) .. (mapped and " ★" or ""))
        b:SetScript("OnClick", function() choose(name) end)
        b:Show()
        y = y - 26
    end
    for i = #list + 1, #p.buttons do p.buttons[i]:Hide() end
    p:SetSize(280, -y + 14)
    p:Show()
end

local function CheckSpec()
    if not ns.cdb then return end
    local key = SpecKey()
    if not key then return end
    ns.cdb.specProfiles = ns.cdb.specProfiles or {}
    if key == lastSpecKey and not askPending then return end
    local first = lastSpecKey == nil
    lastSpecKey = key
    local want = ns.cdb.specProfiles[key]
    if want and not root.profiles[want] then want = nil end
    if first then
        if not want then ns.cdb.specProfiles[key] = ns.CurrentProfile() end
        return
    end
    if not want or ns.cdb.specAsk then
        ShowSpecPopup(key)
        return
    end
    if want ~= ns.CurrentProfile() then
        if InCombatLockdown() then lastSpecKey = nil; return end -- nach dem Kampf erneut
        ns.SetProfile(want, true)
        Print("Spezialisierung „" .. key .. "“ – Profil „" .. want .. "“ geladen.")
    end
end
local specTimer
local function QueueSpecCheck()
    if specTimer then specTimer:Cancel() end
    specTimer = C_Timer.NewTimer(1, function() specTimer = nil; CheckSpec() end)
end
ns.QueueSpecCheck = QueueSpecCheck
ns.CheckSpecPending = function()
    if askPending then ShowSpecPopup(askPending) end
    if lastSpecKey == nil then QueueSpecCheck() end
end

---------------------------------------------------------------------------
-- Blizzard-Gruppenfenster ausblenden
---------------------------------------------------------------------------
local function HideBlizzardFrames()
    if not db.hideBlizzard or InCombatLockdown() then return end
    local hider = ns.hider or CreateFrame("Frame")
    ns.hider = hider
    hider:Hide()
    for _, name in ipairs({ "PartyFrame", "CompactPartyFrame", "CompactRaidFrameManager", "CompactRaidFrameContainer" }) do
        local f = _G[name]
        if f then pcall(f.SetParent, f, hider) end
    end
end
ns.HideBlizzardFrames = HideBlizzardFrames

---------------------------------------------------------------------------
-- Aufbau
---------------------------------------------------------------------------
---------------------------------------------------------------------------
-- Obere Leiste (Traenke/Makros) – eigenes Fenster mit fester Bildschirmposition
---------------------------------------------------------------------------
function ns.LayoutPotions() -- nur ausserhalb des Kampfes
    if InCombatLockdown() then layoutPending = true; return end
    EnsurePotions()
    potionBar:SetScale(db.scale)
    local n = M("potionBar") and db.numPotions or 0
    local rows = clamp(db.potionRows or 1, 1, 2)
    local size = db.potionSize
    local perRow = math.max(1, math.ceil(n / rows))
    for j, b in ipairs(potionButtons) do
        b:SetSize(size, size)
        b:ClearAllPoints()
        if j <= n then
            local col, row = (j - 1) % perRow, math.floor((j - 1) / perRow)
            b:SetPoint("TOPLEFT", potionBar, "TOPLEFT", 1 + col * (size + GAP), -1 - row * (size + GAP))
            b:Show()
        else
            b:Hide()
        end
    end
    local usedRows = n > 0 and math.ceil(n / perRow) or 1
    potionBar:SetSize(math.max(perRow * (size + GAP), 20), math.max(usedRows * (size + GAP), 10))
    potionBar:SetShown(n > 0)
    potionBar:ClearAllPoints()
    local p = db.potionPos
    if p then
        potionBar:SetPoint(p[1], UIParent, p[3], p[4], p[5])
    else
        -- erste Platzierung: ueber dem Gruppenfenster, danach fest am Bildschirm
        potionBar:SetPoint("BOTTOMLEFT", main, "TOPLEFT", 0, 18)
        local l, b = potionBar:GetLeft(), potionBar:GetBottom()
        if l and b then
            db.potionPos = { "BOTTOMLEFT", "UIParent", "BOTTOMLEFT", l, b }
            potionBar:ClearAllPoints()
            potionBar:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", l, b)
        end
    end
    potionGrip:SetShown(editMode and n > 0)
end

local function CreatePotionBar()
    potionBar = CreateFrame("Frame", "LeinhealnPotionBar", UIParent)
    potionBar:SetMovable(true)
    potionBar:SetClampedToScreen(true)
    potionGrip = CreateFrame("Frame", nil, potionBar)
    potionGrip:SetPoint("BOTTOMLEFT", potionBar, "TOPLEFT", 0, 1)
    potionGrip:SetSize(70, 12)
    potionGrip:EnableMouse(true)
    potionGrip:RegisterForDrag("LeftButton")
    potionGrip.bg = potionGrip:CreateTexture(nil, "BACKGROUND")
    potionGrip.bg:SetAllPoints()
    potionGrip.bg:SetColorTexture(0.1, 0.4, 0.15, 0.9)
    potionGrip.t = potionGrip:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    potionGrip.t:SetPoint("CENTER")
    potionGrip.t:SetText("Leiste ziehen")
    potionGrip:SetScript("OnDragStart", function()
        if InCombatLockdown() then return end
        potionBar:StartMoving()
    end)
    potionGrip:SetScript("OnDragStop", function()
        potionBar:StopMovingOrSizing()
        local p, _, rp, x, y = potionBar:GetPoint()
        db.potionPos = { p, "UIParent", rp, x, y }
    end)
    potionGrip:Hide()
end

---------------------------------------------------------------------------
-- Minikarten-Symbol
---------------------------------------------------------------------------
local atan2 = math.atan2 or function(y, x) return math.atan(y, x) end

local function PlaceMinimapButton()
    local a = math.rad(db.minimapAngle or 220)
    local r = (Minimap:GetWidth() / 2) + 10
    minimapBtn:ClearAllPoints()
    minimapBtn:SetPoint("CENTER", Minimap, "CENTER", math.cos(a) * r, math.sin(a) * r)
end

function ns.UpdateMinimapButton()
    if not minimapBtn then return end
    minimapBtn:SetShown(db.minimapShow)
    PlaceMinimapButton()
end

local function CreateMinimapButton()
    if not Minimap then return end
    minimapBtn = CreateFrame("Button", "LeinhealnMinimapButton", Minimap)
    minimapBtn:SetSize(31, 31)
    minimapBtn:SetFrameStrata("MEDIUM")
    minimapBtn:SetFrameLevel(8)
    minimapBtn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    minimapBtn:RegisterForDrag("LeftButton")
    local bg = minimapBtn:CreateTexture(nil, "BACKGROUND")
    bg:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
    bg:SetSize(20, 20)
    bg:SetPoint("CENTER")
    local icon = minimapBtn:CreateTexture(nil, "ARTWORK")
    icon:SetTexture("Interface\\Icons\\Spell_Holy_FlashHeal")
    icon:SetSize(18, 18)
    icon:SetPoint("CENTER")
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    local border = minimapBtn:CreateTexture(nil, "OVERLAY")
    border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
    border:SetSize(53, 53)
    border:SetPoint("TOPLEFT")
    minimapBtn:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
    minimapBtn:SetScript("OnClick", function() ns.ToggleOptions() end)
    minimapBtn:SetScript("OnDragStart", function(self)
        self:SetScript("OnUpdate", function()
            local mx, my = Minimap:GetCenter()
            local px, py = GetCursorPosition()
            local sc = Minimap:GetEffectiveScale()
            db.minimapAngle = math.deg(atan2(py / sc - my, px / sc - mx))
            PlaceMinimapButton()
        end)
    end)
    minimapBtn:SetScript("OnDragStop", function(self) self:SetScript("OnUpdate", nil) end)
    minimapBtn:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:SetText("Leinheal'n")
        GameTooltip:AddLine("Klick: Optionen öffnen/schließen", 1, 1, 1)
        GameTooltip:AddLine("Ziehen: Symbol verschieben", 1, 1, 1)
        GameTooltip:Show()
    end)
    minimapBtn:SetScript("OnLeave", GameTooltip_Hide)
    ns.UpdateMinimapButton()
end

local function CreateUI()
    keyHeader = CreateFrame("Frame", "LeinhealnKeyHeader", UIParent, "SecureHandlerBaseTemplate")
    for i, k in ipairs(HOVER_KEYS) do keyHeader:SetAttribute("lh-key" .. i, k) end

    main = CreateFrame("Frame", "LeinhealnFrame", UIParent)
    main:SetMovable(true)
    main:SetClampedToScreen(true)
    main.bg = main:CreateTexture(nil, "BACKGROUND")
    main.bg:SetAllPoints()

    -- kleiner Reiter oben links
    tab = CreateFrame("Frame", nil, main)
    tab:SetPoint("BOTTOMLEFT", main, "TOPLEFT", 0, 1)
    tab:SetHeight(14)
    tab:EnableMouse(true)
    tab:EnableMouseWheel(true)
    tab:RegisterForDrag("LeftButton")
    tab.bg = tab:CreateTexture(nil, "BACKGROUND")
    tab.bg:SetAllPoints()
    tab.bg:SetColorTexture(0, 0, 0, 0.75)
    tab.title = tab:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    tab.title:SetPoint("LEFT", 4, 0)
    tab.title:SetText("Leinheal'n")
    local gear = CreateFrame("Button", nil, tab)
    gear:SetSize(14, 14)
    gear:SetPoint("LEFT", tab.title, "RIGHT", 3, 0)
    gear.t = gear:CreateTexture(nil, "ARTWORK")
    gear.t:SetAllPoints()
    gear.t:SetTexture("Interface\\Icons\\INV_Misc_Gear_01")
    gear.t:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    gear:SetScript("OnClick", function() ns.ToggleOptions() end)
    tab:SetWidth(tab.title:GetStringWidth() + 26)
    local function tabEnter() tab:SetAlpha(1) end
    local function tabLeave() UpdateTab() end
    tab:SetScript("OnEnter", tabEnter)
    tab:SetScript("OnLeave", tabLeave)
    gear:SetScript("OnEnter", function(self)
        tabEnter()
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText("Optionen")
        GameTooltip:AddLine("Reiter ziehen: verschieben · Strg+Mausrad: Größe", 1, 1, 1)
        GameTooltip:Show()
    end)
    gear:SetScript("OnLeave", function() GameTooltip:Hide(); tabLeave() end)
    tab:SetScript("OnDragStart", function()
        if db.locked or InCombatLockdown() then return end
        main:StartMoving()
    end)
    tab:SetScript("OnDragStop", function()
        main:StopMovingOrSizing()
        local p, _, rp, x, y = main:GetPoint()
        db.point = { p, "UIParent", rp, x, y }
    end)
    tab:SetScript("OnMouseWheel", function(_, delta)
        if InCombatLockdown() or db.locked or not IsControlKeyDown() then return end
        db.scale = clamp(db.scale + delta * 0.05, 0.4, 3)
        ns.ApplySettings()
    end)

    CreatePotionBar()
    CreateMinimapButton()

    -- Mana
    manaBlock = CreateFrame("Frame", nil, main)
    manaBlock.bg = manaBlock:CreateTexture(nil, "BACKGROUND")
    manaBlock.bg:SetAllPoints()
    manaBlock.bg:SetColorTexture(0, 0, 0, 0.8)
    manaBar = NewBar(manaBlock, 0.2, 0.4, 1)
    manaBar:SetPoint("TOPLEFT", 1, -1)
    manaBar:SetPoint("BOTTOMRIGHT", -1, 1)
    fsrBar = NewBar(manaBar, 1, 0.6, 0.1)
    fsrBar:SetMinMaxValues(0, 5)
    fsrBar:SetPoint("BOTTOMLEFT")
    fsrBar:SetPoint("BOTTOMRIGHT")
    fsrBar:SetHeight(3)
    fsrBar:Hide()
    local tf = CreateFrame("Frame", nil, manaBar)
    tf:SetAllPoints()
    tf:SetFrameLevel(manaBar:GetFrameLevel() + 5)
    manaPctText = tf:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    manaPctText:SetPoint("LEFT", 4, 0)
    manaFsrText = tf:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    manaFsrText:SetPoint("CENTER")
    manaFsrText:SetTextColor(1, 0.75, 0.3)
    manaBlock:SetScript("OnUpdate", OnManaTick)

    -- Container mit sicherer Sichtbarkeit (Gruppe vs. Schlachtzug)
    partyC = CreateFrame("Frame", "LeinhealnPartyContainer", main, "SecureHandlerStateTemplate")
    partyC:SetAllPoints(main)
    raidC = CreateFrame("Frame", "LeinhealnRaidContainer", main, "SecureHandlerStateTemplate")
    raidC:SetAllPoints(main)
    RegisterStateDriver(partyC, "visibility", PARTY_VIS)
    RegisterStateDriver(raidC, "visibility", RAID_VIS)

    for i, u in ipairs(PARTY_UNITS) do
        partyRows[i] = CreateRow(u, partyC, "LeinhealnParty" .. i, false)
    end
    petHolder = CreateFrame("Frame", "LeinhealnPets", partyC)
    petHolder:SetSize(10, 10)
    petHolder:SetMovable(true)
    petHolder:SetClampedToScreen(true)
    petGrip = CreateFrame("Frame", nil, petHolder)
    petGrip:SetPoint("BOTTOMLEFT", petHolder, "TOPLEFT", 0, 1)
    petGrip:SetSize(90, 12)
    petGrip:EnableMouse(true)
    petGrip:RegisterForDrag("LeftButton")
    petGrip.bg = petGrip:CreateTexture(nil, "BACKGROUND")
    petGrip.bg:SetAllPoints()
    petGrip.bg:SetColorTexture(0.1, 0.4, 0.15, 0.9)
    petGrip.t = petGrip:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    petGrip.t:SetPoint("CENTER")
    petGrip.t:SetText("Begleiter ziehen")
    petGrip:SetScript("OnDragStart", function()
        if InCombatLockdown() then return end
        petHolder:StartMoving()
    end)
    petGrip:SetScript("OnDragStop", function()
        petHolder:StopMovingOrSizing()
        local l, t = petHolder:GetLeft(), petHolder:GetTop()
        if l and t then
            l, t = Snap(l), Snap(t)
            petHolder:ClearAllPoints()
            petHolder:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", l, t)
            db.petFreePos = { l, t }
        end
    end)
    petGrip:Hide()
    for i, u in ipairs(PET_UNITS) do
        petRows[i] = CreateRow(u, petHolder, "LeinhealnPet" .. i, false)
        petRows[i].isPet = true
    end
    selfRow = CreateRow("player", UIParent, "LeinhealnSelf", false)
    selfRow.isSelf = true
    selfRow:SetFrameStrata("MEDIUM")
    rowByUnit["player"] = partyRows[1]

    for g = 1, 8 do
        local B = { rows = {} }
        B.frame = CreateFrame("Frame", "LeinhealnGroup" .. g, raidC)
        B.frame:SetMovable(true)
        B.frame:SetClampedToScreen(true)
        B.tab = CreateFrame("Frame", nil, B.frame)
        B.tab:SetPoint("BOTTOMLEFT", B.frame, "TOPLEFT", 0, 1)
        B.tab:SetSize(70, 12)
        B.tab:EnableMouse(true)
        B.tab:RegisterForDrag("LeftButton")
        B.tab.bg = B.tab:CreateTexture(nil, "BACKGROUND")
        B.tab.bg:SetAllPoints()
        B.tab.bg:SetColorTexture(0, 0, 0, 0.75)
        B.tab.t = B.tab:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        B.tab.t:SetPoint("CENTER")
        B.tab.t:SetText("Gruppe " .. g)
        B.tab:SetScript("OnDragStart", function()
            if InCombatLockdown() or not ns.activeRaidL or ns.activeRaidL.raidLayout ~= "free" then return end
            B.frame:StartMoving()
        end)
        B.tab:SetScript("OnDragStop", function()
            B.frame:StopMovingOrSizing()
            SaveBlockPos(B.frame)
        end)
        B.tab:SetScript("OnMouseUp", function(_, button)
            if button == "RightButton" then ns.ToggleGroupOrient(g) end
        end)
        B.tab:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:SetText("Gruppe " .. g)
            GameTooltip:AddLine("Ziehen: verschieben (bei „frei verschiebbar“)", 1, 1, 1)
            GameTooltip:AddLine("Rechtsklick: untereinander / nebeneinander", 1, 1, 1)
            GameTooltip:Show()
        end)
        B.tab:SetScript("OnLeave", GameTooltip_Hide)
        B.tab:Hide()
        for k = 1, 5 do
            local idx = (g - 1) * 5 + k
            B.rows[k] = CreateRow("raid" .. idx, B.frame, "LeinhealnG" .. g .. "R" .. k, true)
        end
        blocks[g] = B
    end
end

---------------------------------------------------------------------------
-- Diagnose Reinigen
---------------------------------------------------------------------------
function ns.DiagInfo()
    return { cleanse = cleanse.name, cleanseID = cleanse.id, res = res.name, char = charKey }
end

function ns.DispelReport()
    PickCleanse()
    local lines = {}
    local r, how = HasDispellable("player")
    lines[#lines + 1] = "Erkannt bei dir: " .. (r and ("JA über " .. how) or "nein")
    local get = C_UnitAuras and C_UnitAuras.GetAuraDataByIndex
    if get then
        for _, f in ipairs({ "HARMFUL|RAID_PLAYER_DISPELLABLE", "HARMFUL|RAID", "HARMFUL" }) do
            local ok, a = pcall(get, "player", 1, f)
            local state
            if not ok then state = "Fehler"
            elseif issecret(a) then state = "versteckt"
            elseif a == nil then state = "nichts"
            else state = "Treffer (Typ: " .. (issecret(a.dispelName) and "versteckt" or tostring(a.dispelName)) .. ")" end
            lines[#lines + 1] = "  " .. f .. ": " .. state
        end
    end
    lines[#lines + 1] = "Im Kampf: " .. (InCombatLockdown() and "ja" or "nein")
    return table.concat(lines, "\n")
end

local function DispelDiag()
    PickCleanse()
    Print("Reinigungszauber: " .. (cleanse.name or "keiner gefunden") .. (cleanse.id and (" (ID " .. cleanse.id .. ")") or ""))
    local res, how = HasDispellable("player")
    Print("Erkannt bei dir: " .. (res and ("JA über " .. how) or "nein"))
    local get = C_UnitAuras and C_UnitAuras.GetAuraDataByIndex
    if not get then Print("C_UnitAuras.GetAuraDataByIndex fehlt"); return end
    for _, f in ipairs({ "HARMFUL|RAID_PLAYER_DISPELLABLE", "HARMFUL|RAID", "HARMFUL" }) do
        local ok, a = pcall(get, "player", 1, f)
        local state
        if not ok then state = "Fehler: " .. tostring(a)
        elseif issecret(a) then state = "versteckt (secret)"
        elseif a == nil then state = "nichts"
        else
            local t = a.dispelName
            state = "Treffer – " .. (issecret(a.name) and "?" or tostring(a.name)) .. ", Typ: " .. (issecret(t) and "versteckt" or tostring(t))
        end
        print("  " .. f .. ": " .. state)
    end
end

---------------------------------------------------------------------------
-- Slash-Befehle
---------------------------------------------------------------------------
SLASH_LEINHEALN1 = "/lh"
SLASH_LEINHEALN2 = "/leinhealn"
SlashCmdList.LEINHEALN = function(msg)
    local cmd = ((msg or ""):match("^(%S*)") or ""):lower()
    if cmd == "lock" then
        db.locked = true; Print("gesperrt."); ns.ApplySettings()
    elseif cmd == "unlock" then
        db.locked = false; db.showTitle = true; Print("entsperrt."); ns.ApplySettings()
    elseif cmd == "reset" then
        db.point = CopyTable(ns.DEFAULTS.point); db.scale = 1; db.showTitle = true
        for _, L in pairs(db.layouts) do L.blockPos = {} end
        db.potionPos = nil; db.selfPos = nil; db.petFreePos = nil
        ns.ApplySettings(); Print("Position zurückgesetzt.")
    elseif cmd == "dispel" then
        DispelDiag()
    elseif cmd == "check" then
        if ns.Alerts_BuffCheck then ns.Alerts_BuffCheck() end
    elseif cmd == "einrichten" or cmd == "setup" then
        if ns.ShowSetup then ns.ShowSetup() end
    else
        ns.ToggleOptions()
    end
end

function Leinhealn_ToggleOptions() ns.ToggleOptions() end
ns.ForEachRow = ForEachRow
ns.Exists = Exists

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------
local ev = CreateFrame("Frame")
ev:RegisterEvent("ADDON_LOADED")
ev:RegisterEvent("PLAYER_LOGIN")
ev:SetScript("OnEvent", function(self, event, arg1, arg2, arg3, arg4)
    if event == "ADDON_LOADED" then return end
    if event == "PLAYER_LOGIN" then
        LeinhealnDB = LeinhealnDB or {}
        if LeinhealnDB.profiles == nil then -- Umstieg von v0.2/v0.3
            local old = LeinhealnDB
            LeinhealnDB = { profiles = { Standard = old }, chars = {} }
        end
        root = LeinhealnDB
        root.chars = root.chars or {}
        charKey = (UnitName("player") or "?") .. "-" .. (GetRealmName() or "?")
        ns.isNewChar = root.chars[charKey] == nil
        local pname = root.chars[charKey] or "Standard"
        root.profiles[pname] = root.profiles[pname] or {}
        db = root.profiles[pname]
        FillDefaults(db)
        ns.db = db
        ns.SetupCharData()

        CreateUI()
        if ns.CreateAlerts then ns.CreateAlerts() end
        AssignRaid()
        Layout()
        RefreshAll()
        HideBlizzardFrames()
        for _, e in ipairs({
            "PLAYER_ENTERING_WORLD", "GROUP_ROSTER_UPDATE", "UNIT_HEALTH", "UNIT_MAXHEALTH",
            "UNIT_NAME_UPDATE", "UNIT_AURA", "UNIT_HEAL_PREDICTION", "UNIT_ABSORB_AMOUNT_CHANGED",
            "UNIT_CONNECTION", "PLAYER_REGEN_ENABLED", "PLAYER_REGEN_DISABLED",
            "SPELL_UPDATE_COOLDOWN", "BAG_UPDATE_COOLDOWN", "BAG_UPDATE_DELAYED",
            "UNIT_POWER_FREQUENT", "UNIT_MAXPOWER", "UNIT_DISPLAYPOWER",
            "UNIT_SPELLCAST_SUCCEEDED", "UNIT_SPELLCAST_SENT", "UPDATE_MACROS", "SPELL_UPDATE_USABLE", "SPELLS_CHANGED",
            "PLAYER_ROLES_ASSIGNED", "PLAYER_TARGET_CHANGED", "UNIT_THREAT_SITUATION_UPDATE",
            "INCOMING_RESURRECT_CHANGED", "READY_CHECK", "READY_CHECK_CONFIRM", "READY_CHECK_FINISHED",
            "RAID_TARGET_UPDATE", "ACTIVE_TALENT_GROUP_CHANGED", "PLAYER_TALENT_UPDATE",
            "CHARACTER_POINTS_CHANGED", "TRAIT_CONFIG_UPDATED", "PLAYER_SPECIALIZATION_CHANGED",
            "UNIT_PET", "BAG_UPDATE",
        }) do pcall(self.RegisterEvent, self, e) end
        C_Timer.After(3, CheckSpec)
        -- Sicherheitsnetz, falls Forever beim Talentwechsel kein Ereignis schickt
        C_Timer.NewTicker(2, function()
            if InCombatLockdown() or not lastSpecKey then return end
            if SpecKey() ~= lastSpecKey then CheckSpec() end
        end)
        C_Timer.NewTicker(1, function()
            ForEachRow(function(r) if r:IsVisible() then UpdateBuffs(r) end end)
        end)
        C_Timer.NewTicker(0.2, function()
            if preview > 0 then return end
            local n = 0
            ForEachRow(function(r) if UpdateCleanse(r) then n = n + 1 end end)
            if ns.Alerts_Dispel then ns.Alerts_Dispel(n, ns.CurrentLayout()) end
        end)
        C_Timer.NewTicker(0.5, function() ForEachRow(UpdateRange) end)
        C_Timer.NewTicker(0.25, function()
            if usableDirty then usableDirty = false; ForEachVisibleButton(UpdateUsable) end
        end)
        return
    end

    if event == "UNIT_HEALTH" or event == "UNIT_MAXHEALTH" or event == "UNIT_NAME_UPDATE"
        or event == "UNIT_HEAL_PREDICTION" or event == "UNIT_ABSORB_AMOUNT_CHANGED" or event == "UNIT_CONNECTION" then
        local r = rowByUnit[arg1]
        if r then UpdateRow(r) end
    elseif event == "UNIT_PET" then
        for _, pr in ipairs(petRows) do UpdateRow(pr); UpdateBuffs(pr); UpdateCleanse(pr) end
    elseif event == "BAG_UPDATE" then
        local pr = rowByUnit["player"]
        if pr then UpdateCounter(pr) end
    elseif event == "UNIT_AURA" then
        ForRowsOfUnit(arg1, function(r) UpdateBuffs(r); UpdateCleanse(r) end)
    elseif event == "UNIT_THREAT_SITUATION_UPDATE" then
        local r = rowByUnit[arg1]
        if r then UpdateAggro(r) end
    elseif event == "INCOMING_RESURRECT_CHANGED" then
        local r = rowByUnit[arg1]
        if r then UpdateRes(r) end
    elseif event == "PLAYER_TARGET_CHANGED" then
        ForEachRow(UpdateTarget)
    elseif event == "GROUP_ROSTER_UPDATE" or event == "PLAYER_ENTERING_WORLD" then
        if not InCombatLockdown() then AssignRaid(); Layout() end
        ForEachRow(function(r) UpdateRow(r); UpdateBuffs(r); UpdateCleanse(r) end)
        UpdateCooldowns()
        OnManaUpdate()
        if event == "PLAYER_ENTERING_WORLD" then HideBlizzardFrames() end
    elseif event == "PLAYER_REGEN_DISABLED" then
        if ns.optionsFrame and ns.optionsFrame:IsShown() then ns.optionsFrame:Hide() end
        ForEachRow(UpdateBuffs)
    elseif event == "PLAYER_REGEN_ENABLED" then
        if assignPending then AssignRaid() end
        if layoutPending or assignPending then Layout() end
        if refreshPending then RefreshAll() end
        ForEachRow(function(r) UpdateRow(r); UpdateBuffs(r) end)
        ns.CheckSpecPending()
    elseif event == "SPELL_UPDATE_COOLDOWN" or event == "BAG_UPDATE_COOLDOWN" or event == "BAG_UPDATE_DELAYED" then
        UpdateCooldowns()
    elseif event == "SPELL_UPDATE_USABLE" then
        usableDirty = true
    elseif event == "ACTIVE_TALENT_GROUP_CHANGED" or event == "PLAYER_TALENT_UPDATE"
        or event == "CHARACTER_POINTS_CHANGED" or event == "TRAIT_CONFIG_UPDATED" or event == "PLAYER_SPECIALIZATION_CHANGED" then
        QueueSpecCheck()
    elseif event == "SPELLS_CHANGED" then
        usableDirty = true
        ForEachButton(function(b) if b.rank then SetRankText(b.rank, b.info, b.group) end end)
        if not InCombatLockdown() then
            local relayout = PickCleanse()
            PickRes()
            ForEachRow(function(r) ApplyCleanse(r.cleanse); ApplyClicks(r); UpdateCleanse(r) end)
            if relayout then Layout() end
        else
            refreshPending = true
        end
    elseif event == "PLAYER_ROLES_ASSIGNED" then
        if preview == 0 then ForEachRow(UpdateRole) end
    elseif event == "UNIT_POWER_FREQUENT" or event == "UNIT_MAXPOWER" or event == "UNIT_DISPLAYPOWER" then
        if arg1 == "player" then OnManaUpdate(); usableDirty = true end
        local r = rowByUnit[arg1]
        if r and preview == 0 then UpdateRowMana(r) end
    elseif event == "UNIT_SPELLCAST_SENT" then
        -- (unit, Zielname, castGUID, spellID): Ziel merken fuer die eigene Buff-Uhr
        if arg1 == "player" and type(arg3) == "string" and not issecret(arg3) then
            local now = GetTime()
            for k, v in pairs(sentCasts) do if now - v.t > 10 then sentCasts[k] = nil end end
            sentCasts[arg3] = { target = arg2, spell = arg4, t = now }
        end
    elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
        -- 5-Sekunden-Regel: startet bei jedem Zauber, der Mana kostet (Mana selbst ist versteckt)
        if arg1 == "player" then
            local okC, costs = pcall(C_Spell.GetSpellPowerCost, arg3)
            if okC and type(costs) == "table" and not issecret(costs) then
                for _, c in ipairs(costs) do
                    if c.type == Enum.PowerType.Mana and not issecret(c.cost) and c.cost and c.cost > 0 then
                        mana.fsrStart = GetTime()
                        break
                    end
                end
            end
            -- eigene Buff-Uhr: Ziel aus UNIT_SPELLCAST_SENT
            local sc = type(arg2) == "string" and not issecret(arg2) and sentCasts[arg2]
            if sc then
                sentCasts[arg2] = nil
                local tname = sc.target
                local sname = sc.spell and C_Spell.GetSpellName(sc.spell)
                if sname and type(tname) == "string" and not issecret(tname) and tname ~= "" then
                    tname = tname:gsub("%-.*$", "")
                    ForEachRow(function(x)
                        if x:IsVisible() and Exists(x.unit) then
                            local okN, n = pcall(UnitName, x.unit)
                            if okN and not issecret(n) and n == tname then
                                castTrack[x.unit] = castTrack[x.unit] or {}
                                castTrack[x.unit][sname] = GetTime()
                            end
                        end
                    end)
                end
            end
        end
        if arg1 == "player" and pendingBuff and pendingBuff.unit and pendingBuff.name and GetTime() - pendingBuff.t < 3 then
            castTrack[pendingBuff.unit] = castTrack[pendingBuff.unit] or {}
            castTrack[pendingBuff.unit][pendingBuff.name] = GetTime()
            pendingBuff = nil
        end
    elseif event == "READY_CHECK" then
        readyActive = true
        ForEachRow(UpdateReady)
        if ns.Alerts_BuffCheck and db.buffCheckOnReady then ns.Alerts_BuffCheck() end
    elseif event == "READY_CHECK_CONFIRM" then
        ForRowsOfUnit(arg1, UpdateReady)
    elseif event == "READY_CHECK_FINISHED" then
        ForEachRow(UpdateReady)
        C_Timer.After(6, function() readyActive = false; ForEachRow(UpdateReady) end)
    elseif event == "RAID_TARGET_UPDATE" then
        ForEachRow(UpdateRaidIcon)
    elseif event == "UPDATE_MACROS" then
        if not InCombatLockdown() then RefreshAll() end
    end
end)
