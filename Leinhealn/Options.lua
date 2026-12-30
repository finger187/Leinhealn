-- Leinheal'n – Einstellungsfenster mit Reitern
local ADDON, ns = ...

local f
local controls = {}
local pages, tabButtons = {}, {}
local editSize = "5"
local sizeButtons = {}
local previewButtons = {}
local diagText, profileText, sizeHints = nil, nil, {}
local listRefreshers = {}
local searchIndex = {}   -- { page, text, y }
local curPage = 0        -- Seite, die gerade aufgebaut wird
local GOLD = { 0.96, 0.78, 0.3 }

local function Index(text, y)
    if curPage > 0 and text and text ~= "" then
        searchIndex[#searchIndex + 1] = { page = curPage, text = text, y = y }
    end
end

---------------------------------------------------------------------------
-- Zugriff: "L:key" = gewaehlte Gruppengroesse, "W:key" = Buff-Waechter, sonst Profil
---------------------------------------------------------------------------
local function Get(key)
    local p = key:sub(1, 2)
    if p == "L:" then return ns.db.layouts[editSize][key:sub(3)] end
    if p == "5:" then return ns.db.layouts["5"][key:sub(3)] end
    if p == "A:" then local e = ns.AnnEntry and ns.AnnEntry(); return e and e[key:sub(3)] end
    if p == "W:" then return ns.cdb.watch[key:sub(3)] end
    return ns.db[key]
end
local function Set(key, v)
    local p = key:sub(1, 2)
    if p == "L:" then ns.db.layouts[editSize][key:sub(3)] = v
    elseif p == "5:" then ns.db.layouts["5"][key:sub(3)] = v
    elseif p == "A:" then local e = ns.AnnEntry and ns.AnnEntry(); if e then e[key:sub(3)] = v end
    elseif p == "W:" then ns.cdb.watch[key:sub(3)] = v
    else ns.db[key] = v end
end

local function RefreshAllControls()
    for _, ctl in ipairs(controls) do ctl:Refresh() end
    for _, fn in ipairs(listRefreshers) do fn() end
end

---------------------------------------------------------------------------
-- Bausteine
---------------------------------------------------------------------------
local function Header(parent, y, text)
    y = y - 4
    local fs = parent:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    fs:SetPoint("TOPLEFT", 10, y)
    fs:SetText(text)
    fs:SetTextColor(GOLD[1], GOLD[2], GOLD[3])
    local line = parent:CreateTexture(nil, "ARTWORK")
    line:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 0.3)
    line:SetPoint("TOPLEFT", fs, "BOTTOMLEFT", 0, -3)
    line:SetSize(430, 1)
    Index(text, y)
    return y - 28
end

local function Note(parent, y, text, lines)
    local fs = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    fs:SetPoint("TOPLEFT", 14, y)
    fs:SetWidth(420)
    fs:SetJustifyH("LEFT")
    fs:SetText(text)
    return y - 14 * (lines or 1) - 6, fs
end

local function Button(parent, x, y, w, text, onClick)
    local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    b:SetSize(w, 22)
    b:SetPoint("TOPLEFT", x, y)
    b:SetText(text)
    b:SetScript("OnClick", onClick)
    return b
end

local function Slider(parent, y, label, key, minv, maxv, step, fmt)
    fmt = fmt or function(v) return tostring(v) end
    local s = CreateFrame("Slider", nil, parent, "BackdropTemplate")
    s:SetPoint("TOPLEFT", 16, y - 16)
    s:SetSize(250, 16)
    s:SetOrientation("HORIZONTAL")
    s:SetBackdrop({
        bgFile = "Interface\\Buttons\\UI-SliderBar-Background",
        edgeFile = "Interface\\Buttons\\UI-SliderBar-Border",
        tile = true, tileSize = 8, edgeSize = 8,
        insets = { left = 3, right = 3, top = 6, bottom = 6 },
    })
    s:SetThumbTexture("Interface\\Buttons\\UI-SliderBar-Button-Horizontal")
    s:SetMinMaxValues(minv, maxv)
    s:SetValueStep(step)
    s:SetObeyStepOnDrag(true)
    s:EnableMouseWheel(true)
    s.label = s:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    s.label:SetPoint("BOTTOMLEFT", s, "TOPLEFT", 0, 2)
    s.label:SetText(label)
    s.val = s:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    s.val:SetPoint("LEFT", s, "RIGHT", 12, 0)
    s:SetScript("OnValueChanged", function(self, v)
        v = math.floor(v / step + 0.5) * step
        self.val:SetText(fmt(v))
        if self.busy then return end
        if Get(key) ~= v then
            Set(key, v)
            ns.ApplySettings()
        end
    end)
    s:SetScript("OnMouseWheel", function(self, delta)
        self:SetValue(math.min(maxv, math.max(minv, self:GetValue() + delta * step)))
    end)
    s.Refresh = function(self)
        self.busy = true
        self:SetValue(Get(key))
        self.val:SetText(fmt(Get(key)))
        self.busy = false
    end
    controls[#controls + 1] = s
    Index(label, y)
    return y - 42
end

-- Schalter (Pille mit Knopf) statt Standard-Haekchen
local function Check(parent, y, label, key, after, x)
    local cb = CreateFrame("Button", nil, parent)
    cb:SetPoint("TOPLEFT", (x or 12) + 2, y - 4)
    cb:SetSize(30, 16)
    cb.track = cb:CreateTexture(nil, "BACKGROUND")
    cb.track:SetAllPoints()
    cb.knob = cb:CreateTexture(nil, "ARTWORK")
    cb.knob:SetSize(12, 12)
    cb.knob:SetColorTexture(1, 1, 1, 1)
    cb.lbl = cb:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    cb.lbl:SetPoint("LEFT", cb, "RIGHT", 8, 0)
    cb.lbl:SetText(label)
    -- ganze Zeile klickbar
    cb:SetHitRectInsets(0, -((cb.lbl:GetStringWidth() or 200) + 10), -4, -4)
    local getf = type(key) == "table" and key.get or function() return Get(key) end
    local setf = type(key) == "table" and key.set or function(v) Set(key, v) end
    local function draw(on)
        cb.checked = on
        cb.knob:ClearAllPoints()
        if on then
            cb.track:SetColorTexture(GOLD[1] * 0.85, GOLD[2] * 0.85, GOLD[3] * 0.85, 1)
            cb.knob:SetPoint("RIGHT", -2, 0)
        else
            cb.track:SetColorTexture(0.25, 0.25, 0.28, 1)
            cb.knob:SetPoint("LEFT", 2, 0)
        end
    end
    cb.GetChecked = function(self) return self.checked end
    cb:SetScript("OnClick", function(self)
        draw(not self.checked)
        setf(self.checked and true or false)
        ns.ApplySettings()
        if after then after() end
    end)
    cb:SetScript("OnEnter", function(self) self.lbl:SetTextColor(GOLD[1], GOLD[2], GOLD[3]) end)
    cb:SetScript("OnLeave", function(self) self.lbl:SetTextColor(1, 1, 1) end)
    cb.Refresh = function(self) draw(getf() and true or false) end
    draw(false)
    controls[#controls + 1] = cb
    Index(label, y)
    return y - 26
end

local function Cycle(parent, y, label, key, values)
    local fs = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    fs:SetPoint("TOPLEFT", 16, y - 5)
    fs:SetText(label)
    local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    b:SetSize(190, 22)
    b:SetPoint("TOPLEFT", 220, y)
    b.Refresh = function(self)
        for _, v in ipairs(values) do
            if v[1] == Get(key) then self:SetText(v[2]) end
        end
    end
    b:SetScript("OnClick", function(self)
        local idx = 1
        for i, v in ipairs(values) do if v[1] == Get(key) then idx = i end end
        idx = idx % #values + 1
        Set(key, values[idx][1])
        self:Refresh()
        ns.ApplySettings()
    end)
    controls[#controls + 1] = b
    Index(label, y)
    return y - 28
end

local function ModKey(m)
    return { get = function() return ns.db.mod[m] ~= false end, set = function(v) ns.db.mod[m] = v end }
end

local function TextInput(parent, y, label, key, width)
    local fs = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    fs:SetPoint("TOPLEFT", 16, y - 4)
    fs:SetText(label)
    local eb = CreateFrame("EditBox", nil, parent, "InputBoxTemplate")
    eb:SetSize(width or 200, 20)
    eb:SetPoint("TOPLEFT", 222, y)
    eb:SetAutoFocus(false)
    local function save(self)
        Set(key, self:GetText())
        self:ClearFocus()
        ns.ApplySettings()
    end
    eb:SetScript("OnEnterPressed", save)
    eb:SetScript("OnEditFocusLost", function(self) Set(key, self:GetText()); ns.ApplySettings() end)
    eb:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    eb.Refresh = function(self) self:SetText(Get(key) or "") end
    controls[#controls + 1] = eb
    Index(label, y)
    return y - 28
end

-- Ablagefeld (ungesichert, zaubert nie)
local function DropSlot(parent, x, y, label, getInfo, onDrop, onClear)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(28, 28)
    b:SetPoint("TOPLEFT", x, y)
    b.bg = b:CreateTexture(nil, "BACKGROUND")
    b.bg:SetPoint("TOPLEFT", -1, 1)
    b.bg:SetPoint("BOTTOMRIGHT", 1, -1)
    b.bg:SetColorTexture(0, 0, 0, 1)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetAllPoints()
    b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    b:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
    b.lbl = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    b.lbl:SetPoint("LEFT", b, "RIGHT", 6, 0)
    b.lbl:SetText(label)
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    local function drop()
        local info = ns.CursorToInfo()
        if not info then return end
        ClearCursor()
        onDrop(info)
        b:Refresh()
        ns.ApplySettings()
    end
    b:SetScript("OnReceiveDrag", drop)
    b.rank = b:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall")
    b.rank:SetPoint("TOPLEFT", 1, -1)
    b.rank:SetTextColor(1, 0.82, 0)
    b:SetScript("OnClick", function(_, button)
        local cur = getInfo()
        if button == "LeftButton" and IsAltKeyDown() and cur and cur.kind == "spell" then
            cur.lock = not cur.lock or nil
            b:Refresh()
            ns.ApplySettings()
            return
        end
        if button == "RightButton" and onClear then
            onClear()
            b:Refresh()
            ns.ApplySettings()
        elseif GetCursorInfo() then
            drop()
        end
    end)
    b:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(label)
        GameTooltip:AddLine("Hierher ziehen" .. (onClear and " · Rechtsklick = leeren" or ""), 1, 1, 1)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", GameTooltip_Hide)
    b.Refresh = function(self)
        local info = getInfo()
        self.icon:SetTexture(ns.GetActionIcon(info) or 134400)
        self.icon:SetAlpha(info and 1 or 0.25)
        ns.SetRankText(self.rank, info, "clicks", true)
    end
    controls[#controls + 1] = b
    Index(label, y)
    return b
end

-- Zeilen-Pool fuer dynamische Listen
local function NewList(parent, anchorY)
    local holder = CreateFrame("Frame", nil, parent)
    holder:SetPoint("TOPLEFT", 10, anchorY)
    holder:SetSize(430, 1)
    holder.rows = {}
    return holder
end

local function ListRow(holder, i)
    local r = holder.rows[i]
    if r then return r end
    r = CreateFrame("Frame", nil, holder)
    r:SetSize(430, 22)
    r:SetPoint("TOPLEFT", 0, -(i - 1) * 24)
    r.text = r:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    r.text:SetPoint("LEFT", 30, 0)
    r.text:SetWidth(240)
    r.text:SetJustifyH("LEFT")
    r.check = CreateFrame("CheckButton", nil, r, "UICheckButtonTemplate")
    r.check:SetSize(22, 22)
    r.check:SetPoint("LEFT", 2, 0)
    r.del = CreateFrame("Button", nil, r, "UIPanelButtonTemplate")
    r.del:SetSize(26, 20)
    r.del:SetPoint("RIGHT", -4, 0)
    r.del:SetText("X")
    r.minus = CreateFrame("Button", nil, r, "UIPanelButtonTemplate")
    r.minus:SetSize(22, 20)
    r.minus:SetPoint("RIGHT", r.del, "LEFT", -40, 0)
    r.minus:SetText("-")
    r.plus = CreateFrame("Button", nil, r, "UIPanelButtonTemplate")
    r.plus:SetSize(22, 20)
    r.plus:SetPoint("LEFT", r.minus, "RIGHT", 2, 0)
    r.plus:SetText("+")
    r.num = r:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    r.num:SetPoint("RIGHT", r.minus, "LEFT", -6, 0)
    holder.rows[i] = r
    return r
end

local function HideRowsFrom(holder, n)
    for i = n, #holder.rows do holder.rows[i]:Hide() end
end

---------------------------------------------------------------------------
-- Seiten
---------------------------------------------------------------------------
local function NewPage(name)
    local sf = CreateFrame("ScrollFrame", nil, f, "UIPanelScrollFrameTemplate")
    sf:SetPoint("TOPLEFT", 178, -76)
    sf:SetPoint("BOTTOMRIGHT", -30, 14)
    local c = CreateFrame("Frame", nil, sf)
    c:SetSize(460, 100)
    sf:SetScrollChild(c)
    sf:Hide()
    pages[#pages + 1] = { name = name, sf = sf, c = c }
    curPage = #pages
    Index(name, 0)
    return c
end

local pageTitle
local function ShowPage(i)
    for j, p in ipairs(pages) do
        p.sf:SetShown(i == j)
        local b = tabButtons[j]
        if b then b:SetActive(i == j) end
    end
    if pageTitle and pages[i] then pageTitle:SetText(pages[i].name) end
    ns.db.optionsTab = i
end

-- Treffer aus der Suche: Seite zeigen, hinscrollen, Stelle kurz aufleuchten lassen
local flash
local function JumpTo(entry)
    ShowPage(entry.page)
    local p = pages[entry.page]
    local function scroll()
        if p.sf.UpdateScrollChildRect then p.sf:UpdateScrollChildRect() end
        local target = math.max(0, -entry.y - 30)
        local maxS = p.sf:GetVerticalScrollRange() or 0
        p.sf:SetVerticalScroll(math.min(target, maxS))
    end
    scroll()
    C_Timer.After(0, scroll)
    C_Timer.After(0.05, scroll)
    if not flash then
        flash = CreateFrame("Frame", nil, f)
        flash.tex = flash:CreateTexture(nil, "OVERLAY")
        flash.tex:SetAllPoints()
        flash.tex:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 0.35)
        flash.ag = flash:CreateAnimationGroup()
        local a = flash.ag:CreateAnimation("Alpha")
        a:SetFromAlpha(1); a:SetToAlpha(0); a:SetDuration(1.6); a:SetStartDelay(0.4)
        flash.ag:SetScript("OnFinished", function() flash:Hide() end)
    end
    flash:SetParent(p.c)
    flash:SetFrameLevel(p.c:GetFrameLevel() + 20)
    flash:ClearAllPoints()
    flash:SetPoint("TOPLEFT", p.c, "TOPLEFT", 4, entry.y + 2)
    flash:SetSize(450, 26)
    flash:Show()
    flash.ag:Stop(); flash.ag:Play()
end

local TEXT_MODES = {
    { "none", "nichts" }, { "name", "Name" }, { "percent", "Leben in %" },
    { "current", "Leben (Zahl)" }, { "deficit", "fehlendes Leben" },
}

local function RefreshSizeButtons()
    for _, b in ipairs(sizeButtons) do
        if b.size == editSize then b:LockHighlight() else b:UnlockHighlight() end
    end
    for _, fs in ipairs(sizeHints) do
        fs:SetText("Du bearbeitest gerade: |cffffffff" .. editSize .. "er|r – die Vorschau zeigt diese Größe.")
    end
end

local function RefreshPreviewButtons()
    local cur = ns.GetPreview()
    for _, b in ipairs(previewButtons) do
        if b.n == cur then b:LockHighlight() else b:UnlockHighlight() end
    end
end
ns.OnPreviewChanged = RefreshPreviewButtons

function ns.SelectSize(size)
    editSize = size
    RefreshSizeButtons()
    RefreshAllControls()
    ns.SetPreview(tonumber(size))
end

local function SizeButtons(c, y, sizes)
    for i, size in ipairs(sizes) do
        local b = Button(c, 14 + (i - 1) * 86, y, 80, size .. "er", function() ns.SelectSize(size) end)
        b.size = size
        sizeButtons[#sizeButtons + 1] = b
    end
    local pb = Button(c, 14 + #sizes * 86, y, 90, "Vorschau aus", function() ns.SetPreview(0) end)
    pb.n = 0
    previewButtons[#previewButtons + 1] = pb
    y = y - 26
    local fs
    y, fs = Note(c, y, "", 1)
    sizeHints[#sizeHints + 1] = fs
    return y
end

local function UpdateDiag()
    if not diagText then return end
    local m = ns.mana
    if m.secret == nil then
        diagText:SetText("Manawerte: noch nicht geprüft")
    elseif m.secret then
        diagText:SetText("Manawerte: |cffff6060vom Spiel versteckt|r – 5s-Regel läuft über deine Zauber")
    else
        diagText:SetText("Manawerte: |cff60ff60lesbar|r")
    end
end

---------------------------------------------------------------------------
-- Export / Import
---------------------------------------------------------------------------
local function Ser(v)
    local t = type(v)
    if t == "number" then return string.format("%.10g", v)
    elseif t == "boolean" then return tostring(v)
    elseif t == "string" then return string.format("%q", v)
    elseif t == "table" then
        local parts = {}
        for k, val in pairs(v) do
            local key
            if type(k) == "number" then key = "[" .. string.format("%.10g", k) .. "]"
            elseif type(k) == "string" then key = "[" .. string.format("%q", k) .. "]" end
            local sv = Ser(val)
            if key and sv then parts[#parts + 1] = key .. "=" .. sv end
        end
        return "{" .. table.concat(parts, ",") .. "}"
    end
    return nil
end

local function DoImport(text)
    local body = text and text:match("^%s*LH1:(.+)$")
    if not body then ns.Print("Import: Text beginnt nicht mit „LH1:“."); return end
    local fn = loadstring("return " .. body)
    if not fn then ns.Print("Import: Text ist beschädigt."); return end
    setfenv(fn, {})
    local ok, t = pcall(fn)
    if not ok or type(t) ~= "table" then ns.Print("Import: Text ist beschädigt."); return end
    ns.ImportProfile(t)
    RefreshAllControls()
    ns.Print("Import erfolgreich ins Profil „" .. ns.CurrentProfile() .. "“.")
end

---------------------------------------------------------------------------
-- Fenster
---------------------------------------------------------------------------
local function FlatBackdrop(fr, r, g, b, a, er, eg, eb, ea)
    fr:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
    fr:SetBackdropColor(r, g, b, a)
    fr:SetBackdropBorderColor(er or 0, eg or 0, eb or 0, ea or 1)
end

local function SavePos()
    local p, _, rp, x, y = f:GetPoint()
    ns.db.optionsPos = { p, "UIParent", rp, x, y }
end

function ns.CreateOptions()
    f = CreateFrame("Frame", "LeinhealnOptions", UIParent, "BackdropTemplate")
    f:Hide()
    f:SetSize(700, 600)
    f:SetPoint("CENTER")
    f:SetFrameStrata("DIALOG")
    f:SetMovable(true)
    f:SetResizable(true)
    if f.SetResizeBounds then f:SetResizeBounds(620, 420, 1600, 1300)
    elseif f.SetMinResize then f:SetMinResize(620, 420) end
    f:EnableMouse(true)
    f:SetClampedToScreen(true)
    FlatBackdrop(f, 0.06, 0.06, 0.08, 0.97, 0.22, 0.22, 0.26, 1)
    tinsert(UISpecialFrames, "LeinhealnOptions")

    -- Titelleiste (zum Verschieben)
    local bar = CreateFrame("Frame", nil, f, "BackdropTemplate")
    bar:SetPoint("TOPLEFT", 1, -1)
    bar:SetPoint("TOPRIGHT", -1, -1)
    bar:SetHeight(30)
    FlatBackdrop(bar, 0.10, 0.10, 0.13, 1, 0, 0, 0, 0)
    bar:EnableMouse(true)
    bar:RegisterForDrag("LeftButton")
    bar:SetScript("OnDragStart", function() f:StartMoving() end)
    bar:SetScript("OnDragStop", function() f:StopMovingOrSizing(); SavePos() end)
    local accent = bar:CreateTexture(nil, "ARTWORK")
    accent:SetPoint("BOTTOMLEFT"); accent:SetPoint("BOTTOMRIGHT")
    accent:SetHeight(2)
    accent:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 0.8)
    local title = bar:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("LEFT", 12, 0)
    title:SetText("Leinheal'n")
    title:SetTextColor(GOLD[1], GOLD[2], GOLD[3])
    local ver = bar:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    ver:SetPoint("LEFT", title, "RIGHT", 8, -1)
    ver:SetText("Einstellungen")
    local close = CreateFrame("Button", nil, bar, "UIPanelCloseButton")
    close:SetPoint("RIGHT", -2, 0)
    close:SetScript("OnClick", function() f:Hide() end)

    -- Groesse ziehen (Ecke unten rechts)
    local grip = CreateFrame("Button", nil, f)
    grip:SetSize(16, 16)
    grip:SetPoint("BOTTOMRIGHT", -3, 3)
    grip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
    grip:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
    grip:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
    grip:SetScript("OnMouseDown", function() f:StartSizing("BOTTOMRIGHT") end)
    grip:SetScript("OnMouseUp", function()
        f:StopMovingOrSizing()
        ns.db.optionsSize = { math.floor(f:GetWidth()), math.floor(f:GetHeight()) }
        SavePos()
    end)

    -- linke Leiste
    local side = CreateFrame("Frame", nil, f, "BackdropTemplate")
    side:SetPoint("TOPLEFT", 1, -31)
    side:SetPoint("BOTTOMLEFT", 1, 1)
    side:SetWidth(166)
    FlatBackdrop(side, 0.08, 0.08, 0.10, 1, 0, 0, 0, 0)
    f.side = side

    -- Seitentitel
    pageTitle = f:CreateFontString(nil, "OVERLAY", "GameFontNormalHuge")
    pageTitle:SetPoint("TOPLEFT", 186, -44)
    pageTitle:SetTextColor(1, 1, 1)

    local hint = side:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    hint:SetPoint("BOTTOMLEFT", 10, 10)
    hint:SetWidth(148)
    hint:SetJustifyH("LEFT")
    hint:SetText("|cff60ff60Bearbeiten aktiv:|r Felder ziehen, Balken greifen = verschieben, Rechtsklick = leeren, Feld erst ablegen, dann Alt+Klick = Rang festhalten")

    local c, y

    -- 0 Module -----------------------------------------------------------------
    -- Ansagen -------------------------------------------------------------------
    c = NewPage("Ansagen"); y = -6
    local annSel
    local function E()
        local a = ns.AnnData and ns.AnnData()
        if not a then return nil end
        if not (annSel and a.list[annSel]) then annSel = ns.AnnNames()[1] end
        return annSel and a.list[annSel] or nil
    end
    ns.AnnEntry = E
    local function EK(field, sub)
        return {
            get = function() local e = E(); if not e then return false end; if sub then return e[sub][field] end; return e[field] end,
            set = function(v) local e = E(); if not e then return end; if sub then e[sub][field] = v else e[field] = v end end,
        }
    end
    y = Header(c, y, "Ansagen beim Zaubern")
    y = Note(c, y, "Drückst du einen Zauber (Aktionsleiste, Makro oder Leinheal'n-Feld), geht im selben Moment eine Nachricht raus – zufällig oder der Reihe nach aus deinen Texten. Platzhalter: {ziel} = Name, {zauber} = Zauber, {ich} = du.", 3)
    y = Check(c, y, "Ansagen aktiv (für diesen Charakter)", {
        get = function() local a = ns.AnnData and ns.AnnData(); return a and a.enabled end,
        set = function(v) local a = ns.AnnData and ns.AnnData(); if a then a.enabled = v end end })
    DropSlot(c, 16, y, "Zauber oder Gegenstand hierher ziehen = hinzufügen",
        function() return nil end,
        function(info)
            local n = ns.AnnAdd(info)
            if n then annSel = n; RefreshAllControls() else ns.Print("Das geht nur mit Zaubern und Gegenständen.") end
        end,
        function() end)
    y = y - 38
    local annRows = {}
    local listTop = y
    for i = 1, 10 do
        local b = CreateFrame("Button", nil, c, "BackdropTemplate")
        b:SetSize(330, 20)
        b:SetPoint("TOPLEFT", 16, listTop - (i - 1) * 22)
        FlatBackdrop(b, 0.12, 0.12, 0.15, 1, 0.3, 0.3, 0.34, 1)
        b.t = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        b.t:SetPoint("LEFT", 8, 0)
        b.st = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        b.st:SetPoint("RIGHT", -8, 0)
        b:SetScript("OnClick", function(self) annSel = self.name; RefreshAllControls() end)
        b.x = CreateFrame("Button", nil, c, "UIPanelButtonTemplate")
        b.x:SetSize(22, 20)
        b.x:SetPoint("LEFT", b, "RIGHT", 4, 0)
        b.x:SetText("X")
        b.x:SetScript("OnClick", function()
            if not IsShiftKeyDown() then ns.Print("Zum Entfernen Shift gedrückt halten und auf X klicken."); return end
            ns.AnnRemove(b.name)
            if annSel == b.name then annSel = nil end
            RefreshAllControls()
        end)
        annRows[i] = b
    end
    y = listTop - 10 * 22 - 4
    local emptyNote = c:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    emptyNote:SetPoint("TOPLEFT", 20, listTop - 4)
    emptyNote:SetText("Noch keine Zauber – zieh oben einen hinein.")
    local editTitle = c:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    editTitle:SetPoint("TOPLEFT", 16, y - 4)
    y = y - 24
    listRefreshers[#listRefreshers + 1] = function()
        local names = ns.AnnNames and ns.AnnNames() or {}
        local a = ns.AnnData and ns.AnnData()
        E()
        for i, b in ipairs(annRows) do
            local n = names[i]
            if n then
                local e = a.list[n]
                b.name = n
                b.t:SetText(n)
                b.st:SetText(e.on and "|cff33ff99an|r" or "|cff888888aus|r")
                b:SetBackdropBorderColor(n == annSel and GOLD[1] or 0.3, n == annSel and GOLD[2] or 0.3, n == annSel and GOLD[3] or 0.34, 1)
                b:Show(); b.x:Show()
            else
                b:Hide(); b.x:Hide()
            end
        end
        emptyNote:SetShown(#names == 0)
        editTitle:SetText(annSel and ("Einstellungen für: |cffffffff" .. annSel .. "|r") or "Kein Zauber gewählt")
    end
    y = Check(c, y, "Ansage für diesen Zauber an", EK("on"))
    y = Header(c, y, "Wohin senden")
    y = Check(c, y, "Gruppe", EK("party", "ch"))
    y = Check(c, y, "Schlachtzug", EK("raid", "ch"))
    y = Check(c, y, "Sagen (/s)", EK("say", "ch"))
    y = Check(c, y, "Flüstern an das Ziel", EK("whisper", "ch"))
    y = Note(c, y, "In Gruppen aus dem Dungeon-Finder gehen Gruppe/Schlachtzug in den Instanz-Chat.", 1)
    y = Header(c, y, "Wann")
    y = Cycle(c, y, "Reihenfolge der Texte", "A:order", { { "random", "zufällig" }, { "seq", "der Reihe nach" } })
    y = Slider(c, y, "Spam-Schutz (Sekunden, 0 = aus)", "A:cd", 0, 300, 5)
    y = Check(c, y, "Nur wenn ich in einer Gruppe bin", EK("groupOnly"))
    y = Check(c, y, "Nicht im Kampf", EK("noCombat"))
    y = Header(c, y, "Texte (Schalter = darf gewählt werden)")
    for i = 1, 6 do
        local rowY = y
        Check(c, rowY, "", {
            get = function() local e = E(); return e and e.texts[i] and e.texts[i].on end,
            set = function(v) local e = E(); if e and e.texts[i] then e.texts[i].on = v end end }, nil, 12)
        local eb = CreateFrame("EditBox", nil, c, "InputBoxTemplate")
        eb:SetSize(390, 20)
        eb:SetPoint("TOPLEFT", 60, rowY - 2)
        eb:SetAutoFocus(false)
        eb:SetMaxLetters(240)
        local function save(self)
            local e = E()
            if e and e.texts[i] then
                e.texts[i].t = self:GetText()
                if self:GetText() ~= "" and not e.texts[i].on then e.texts[i].on = true; RefreshAllControls() end
            end
        end
        eb:SetScript("OnEnterPressed", function(self) save(self); self:ClearFocus() end)
        eb:SetScript("OnEditFocusLost", save)
        eb:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
        eb.Refresh = function(self) local e = E(); self:SetText(e and e.texts[i] and e.texts[i].t or "") end
        controls[#controls + 1] = eb
        y = rowY - 26
    end
    Button(c, 16, y, 200, "Vorschau (nur für dich)", function() if annSel then ns.AnnPreview(annSel) end end)
    y = y - 30
    y = Note(c, y, "Die Vorschau nimmt dein aktuelles Ziel als {ziel}. Ein Text, den du einträgst, wird automatisch eingeschaltet.", 2)
    c:SetHeight(-y + 20)

    c = NewPage("Module"); y = -6
    y = Header(c, y, "Module ein- und ausschalten")
    y = Note(c, y, "Macht ein Teil Ärger, schalte nur diesen ab. Alles andere läuft weiter.", 1)
    y = Check(c, y, "Reinigen-Feld", ModKey("cleanseField"))
    y = Check(c, y, "Reinigen-Meldung + Ton", ModKey("cleanseMsg"))
    y = Check(c, y, "Reinigen-Rahmen über Blizzards Aura-Container (auch im Kampf)", ModKey("dispelContainer"), function() ns.Print("Wird nach /reload wirksam.") end)
    y = Check(c, y, "Buff-Felder", ModKey("buffFields"))
    y = Check(c, y, "Buff-Wächter", ModKey("watch"))
    y = Check(c, y, "Reagenzien-Zähler", ModKey("reagents"))
    y = Check(c, y, "Buff-Check vor dem Pull", ModKey("buffCheck"))
    y = Check(c, y, "Obere Leiste (Tränke / Makros)", ModKey("potionBar"))
    y = Check(c, y, "Manaleiste", ModKey("manaBar"))
    y = Check(c, y, "Klick-Belegung auf dem Balken", "clickCast")
    y = Check(c, y, "Tot-Klick (Linksklick auf Tote = Wiederbelebung)", "deadClick")
    y = Check(c, y, "Maus-Tasten 1–=", "hoverKeys")
    c:SetHeight(-y + 20)

    -- 1 Allgemein ----------------------------------------------------------
    c = NewPage("Allgemein"); y = -6
    y = Header(c, y, "Allgemein")
    y = Check(c, y, "Fenster sperren (Reiter erscheint nur bei Mausberührung)", "locked")
    y = Check(c, y, "Reiter „Leinheal'n“ oben anzeigen", "showTitle")
    y = Check(c, y, "Minikarten-Symbol anzeigen", "minimapShow")
    y = Check(c, y, "Blizzard-Gruppen-/Raidfenster ausblenden", "hideBlizzard", function()
        if ns.db.hideBlizzard then ns.HideBlizzardFrames() else ns.Print("Zum Wiederherstellen bitte /reload eingeben.") end
    end)
    y = Slider(c, y, "Gesamtgröße", "scale", 0.4, 3, 0.05, function(v) return string.format("%.2f", v) end)
    y = Slider(c, y, "Menü-Skalierung (dieses Fenster)", "optionsScale", 0.7, 1.6, 0.05, function(v) return string.format("%d%%", v * 100 + 0.5) end)
    y = Slider(c, y, "Hintergrund hinter allem (0 = unsichtbar)", "bgAlpha", 0, 1, 0.05, function(v) return string.format("%d%%", v * 100) end)
    y = Slider(c, y, "Zeilenhintergrund", "rowBgAlpha", 0, 1, 0.05, function(v) return string.format("%d%%", v * 100) end)
    Button(c, 14, y, 220, "Alle Positionen zurücksetzen", function()
        ns.db.point = CopyTable(ns.DEFAULTS.point)
        ns.db.potionPos, ns.db.cleanseMsgPos, ns.db.alertPos = nil, nil, nil
        for _, L in pairs(ns.db.layouts) do L.blockPos = {} end
        ns.ApplySettings()
    end)
    y = y - 32
    c:SetHeight(-y + 20)

    -- 2 Aussehen -----------------------------------------------------------
    c = NewPage("Aussehen"); y = -6
    y = Header(c, y, "Balken")
    y = Check(c, y, "Klassenfarben", "classColors")
    y = Check(c, y, "Rolle anzeigen (Schild / Plus / Schwert)", "showRole")
    y = Slider(c, y, "Größe Rollensymbol (0 = automatisch)", "roleSize", 0, 30, 1)
    y = Cycle(c, y, "Position Rollensymbol", "rolePos", { { "inline", "vor dem Namen" }, { "topleft", "Ecke oben links" },
                                                          { "topright", "Ecke oben rechts" }, { "bottomright", "Ecke unten rechts" } })
    y = Note(c, y, "Ein Symbol gibt es nur, wenn die Rolle zugewiesen ist (Gruppenfinder oder Rechtsklick aufs Porträt → Rolle festlegen).", 2)
    y = Check(c, y, "Erwartete Heilung (grün)", "showHealPred")
    y = Check(c, y, "Schilde / Absorption (hellblau)", "showAbsorb")
    y = Header(c, y, "Markierungen")
    y = Check(c, y, "Aktuelles Ziel (weißer Rahmen)", "showTarget")
    y = Check(c, y, "Aggro (roter Rahmen)", "showAggro")
    y = Check(c, y, "Wird gerade wiederbelebt (Symbol)", "showRes")
    y = Check(c, y, "Außer Reichweite blass", "showRange")
    y = Check(c, y, "Zielmarkierungen (Totenkopf, Kreuz …)", "showRaidIcon")
    y = Check(c, y, "Bereitschaftscheck auf den Zeilen (Haken / Kreuz / ?)", "showReady")
    c:SetHeight(-y + 20)

    -- 3 Gruppengroessen ----------------------------------------------------
    c = NewPage("Gruppengrößen"); y = -6
    y = Header(c, y, "Einstellungen je Gruppengröße")
    y = SizeButtons(c, y, ns.LAYOUT_SIZES)
    do
        local fs = c:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        fs:SetPoint("TOPLEFT", 14, y - 5)
        fs:SetText("Übernehmen von:")
        for i, size in ipairs(ns.LAYOUT_SIZES) do
            Button(c, 120 + (i - 1) * 62, y, 56, size .. "er", function()
                if size == editSize then return end
                if ns.CopyLayout(size, editSize) then
                    RefreshAllControls()
                    print("|cff33ff99Leinheal'n:|r Einstellungen vom " .. size .. "er auf den " .. editSize .. "er übertragen.")
                else
                    print("|cff33ff99Leinheal'n:|r Geht nicht im Kampf.")
                end
            end)
        end
        y = y - 26
        y = Note(c, y, "Kopiert das Aussehen in die Größe, die du gerade bearbeitest. Raid-Anordnung (Gruppen, Ausrichtung, Positionen) bleibt.", 1)
    end
    y = Slider(c, y, "Balkenbreite", "L:width", 60, 400, 5)
    y = Slider(c, y, "Balkenhöhe (wächst automatisch mit den Feldern)", "L:height", 12, 80, 1)
    y = Slider(c, y, "Abstand zwischen Zeilen", "L:spacing", 0, 12, 1)
    y = Check(c, y, "Manabalken in jeder Zeile", "L:showRowMana")
    y = Header(c, y, "Text auf dem Balken")
    y = Cycle(c, y, "Text 1", "L:textLeft", TEXT_MODES)
    y = Cycle(c, y, "Text 2", "L:textRight", TEXT_MODES)
    y = Cycle(c, y, "Anordnung", "L:textPos", { { "sides", "1 links · 2 rechts" }, { "center", "beide mittig untereinander" },
                                                { "stacked", "1 oben links · 2 unten rechts" } })
    y = Slider(c, y, "Schriftgröße Name (0 = automatisch)", "L:nameSize", 0, 24, 1)
    y = Slider(c, y, "Schriftgröße Werte (0 = automatisch)", "L:valueSize", 0, 24, 1)
    y = Slider(c, y, "Name kürzen auf … Zeichen (0 = nicht kürzen)", "L:nameMax", 0, 16, 1)
    y = Cycle(c, y, "Namensfarbe", "L:nameColor", { { "white", "weiß" }, { "class", "Klassenfarbe" } })
    y = Cycle(c, y, "Schriftrand", "L:textOutline", { { "OUTLINE", "dünner Rand" }, { "THICKOUTLINE", "dicker Rand" }, { "shadow", "nur Schatten" } })
    y = Note(c, y, "Zu langer Text wird zusätzlich automatisch abgeschnitten, damit er nicht in die Felder ragt.", 1)
    y = Header(c, y, "Felder")
    y = Slider(c, y, "Felder rechts (Zauber/Makros)", "L:numSlots", 0, ns.MAX_SLOTS, 1)
    y = Cycle(c, y, "Feldreihen", "L:slotRows", { { 1, "einreihig" }, { 2, "zweireihig" } })
    y = Slider(c, y, "Feldgröße", "L:slotSize", 10, 60, 1)
    y = Note(c, y, "Rötlich = zu wenig Mana · dunkelrot und grau = Zauber nicht bekannt bzw. Gegenstand nicht da", 2)
    y = Header(c, y, "Buffs")
    y = Slider(c, y, "Buff-Felder", "L:numBuffs", 0, ns.MAX_BUFFS, 1)
    y = Cycle(c, y, "Buffs anzeigen", "L:buffMode", { { "side", "links neben dem Balken" }, { "inbar", "klein im Balken" }, { "off", "aus" } })
    y = Note(c, y, "Buff-Felder zeigen DEINEN Buff mit Restzeit – auch im Kampf. Roter Rand = dein Buff fehlt. Auch Gegenstände gehen: Tränke, Fläschchen, Essen (Satt-Buff nur außerhalb des Kampfes).", 3)
    y = Slider(c, y, "Buffgröße im Balken (0 = automatisch)", "L:buffSize", 0, 40, 1)
    y = Check(c, y, "Buff-Marker (goldene Ecke, wenn Buffs aus sind und einer fehlt)", "L:buffMarker")
    y = Header(c, y, "Reinigen")
    y = Cycle(c, y, "Reinigen-Anzeige", "L:cleanseMode", { { "field", "Feld links" }, { "frame", "Rahmen um den Balken" },
                                                          { "both", "Feld + Rahmen" }, { "off", "aus" } })
    y = Note(c, y, "Rahmen: dicker roter Rand außen um die Zeile (Aggro ist der dünne Rand innen). Reinigen dann per Klick-Belegung, z. B. Reinigung auf Shift + Rechtsklick legen.", 2)
    y = Check(c, y, "Reinigen-Meldung auf dem Bildschirm", "L:cleanseMsg")
    c:SetHeight(-y + 20)

    -- Meine Zeile & Begleiter ---------------------------------------------------
    c = NewPage("Meine Zeile & Begleiter"); y = -6
    y = Header(c, y, "Meine Zeile")
    y = Check(c, y, "Felder nur bei mir (Mitspieler nur Lebensbalken)", "fieldsSelfOnly")
    y = Note(c, y, "Zauber- und Buff-Felder erscheinen nur in deiner eigenen Zeile – praktisch für Klassen, die nur sich selbst buffen. Gilt auch im Schlachtzug.", 2)
    y = Check(c, y, "Meine Zeile von der Gruppe lösen (frei verschiebbar)", "selfRow")
    y = Note(c, y, "Bei offenen Optionen die Zeile greifen und hinziehen. Sie bleibt auch allein und im Schlachtzug sichtbar.", 2)
    y = Slider(c, y, "Breite meiner Zeile (0 = wie Gruppe 5er)", "selfWidth", 0, 400, 5)
    y = Slider(c, y, "Höhe meiner Zeile (0 = wie Gruppe 5er)", "selfHeight", 0, 80, 1)
    Button(c, 16, y, 180, "Position zurücksetzen", function()
        ns.db.selfPos = nil
        ns.ApplySettings()
    end)
    y = y - 30
    y = Header(c, y, "Mitspieler")
    y = SizeButtons(c, y, ns.LAYOUT_SIZES)
    y = Cycle(c, y, "Anordnung / Größe", "L:othersMode", { { "list", "Liste (wie bisher)" }, { "grid2", "Gitter – 2 nebeneinander" },
                                                 { "grid3", "Gitter – 3 nebeneinander" }, { "grid4", "Gitter – 4 nebeneinander" },
                                                 { "compact", "Kompakt (flach, untereinander)" } })
    y = Slider(c, y, "Breite der Kästen (0 = automatisch)", "L:othersWidth", 0, 400, 5)
    y = Slider(c, y, "Höhe der Kästen (0 = automatisch)", "L:othersHeight", 0, 80, 1)
    y = Note(c, y, "Gilt für die oben gewählte Gruppengröße und wird mit „Übernehmen von“ mitkopiert. Gitter und Kompakt: Mitspieler ohne Felder, ein Reinigen-Feld wird beim Gitter zum roten Rahmen.", 3)
    y = Note(c, y, "Im Schlachtzug sind alle Kästen gleich groß – deine große Zeile bekommst du dort über „Meine Zeile lösen“. Im Raid bestimmt die Gitter-Zahl nur die Breite, die Gruppen bleiben wie unter „Schlachtzug“ angeordnet.", 3)
    y = Header(c, y, "Begleiter")
    y = Check(c, y, "Begleiter anzeigen (Dämonen, Tiere …)", "showPets")
    y = Cycle(c, y, "Position", "petPos", { { "group", "unter der Gruppe" }, { "self", "direkt unter meiner Zeile" },
                                          { "free", "frei verschiebbar" } })
    y = Note(c, y, "Frei: bei offenen Optionen am grünen Griff „Begleiter ziehen“ verschieben.", 1)
    y = Slider(c, y, "Breite (0 = wie Mitspieler)", "petWidth", 0, 400, 5)
    y = Slider(c, y, "Höhe (0 = automatisch)", "petHeight", 0, 60, 1)
    y = Slider(c, y, "Nebeneinander (0 = automatisch)", "petCols", 0, 5, 1)
    y = Slider(c, y, "Abstand", "petGap", 0, 12, 1)
    y = Note(c, y, "Eigene kleine Balken unter der Gruppe – für Hexer und Jäger, aber auch für Heiler, wenn das Tier tankt. Klick-Belegung gilt auch hier. Nur in Gruppe und allein, nicht im Schlachtzug.", 3)
    y = Header(c, y, "Zähler auf meiner Zeile")
    y = Check(c, y, "Zähler anzeigen (kleine Zahl unten rechts)", "counterOn")
    DropSlot(c, 16, y, "Gegenstand zum Zählen (leer = Seelensplitter beim Hexer)",
        function() return ns.db.counterItem and { kind = "item", id = ns.db.counterItem } or nil end,
        function(info) if info.kind == "item" then ns.db.counterItem = info.id end end,
        function() ns.db.counterItem = nil end)
    y = y - 38
    y = Header(c, y, "Einrichtung")
    Button(c, 16, y, 220, "Einrichtungs-Dialog starten", function()
        if ns.ShowSetup then f:Hide(); ns.ShowSetup() end
    end)
    y = y - 30
    c:SetHeight(-y + 20)

    -- 4 Schlachtzug ------------------------------------------------------------
    c = NewPage("Schlachtzug"); y = -6
    y = Header(c, y, "Anordnung im Schlachtzug")
    y = SizeButtons(c, y, { "10", "25", "40" })
    y = Cycle(c, y, "Anordnung", "L:raidLayout", { { "auto", "Raster (automatisch)" }, { "free", "Gruppen frei verschiebbar" } })
    y = Cycle(c, y, "Gruppen innen (Standard)", "L:raidOrient", { { "vertical", "untereinander" }, { "horizontal", "nebeneinander" } })
    y = Slider(c, y, "Gruppen pro Reihe (Raster)", "L:raidGroupsPerRow", 1, 8, 1)
    y = Slider(c, y, "Angezeigte Gruppen (1–8)", "L:raidGroups", 1, 8, 1)
    y = Slider(c, y, "Einrasten beim Verschieben (Pixel, 0 = aus)", "snapSize", 0, 40, 1)
    Button(c, 14, y, 200, "Startaufstellung setzen", function() ns.RaidStartLayout(); RefreshAllControls() end)
    Button(c, 220, y, 200, "Ausrichtungen zurücksetzen", function()
        ns.db.layouts[editSize].groupOrient = {}
        ns.ApplySettings()
    end)
    y = y - 30
    y = Note(c, y, "Startaufstellung: stellt die Gruppen ordentlich als Raster hin und schaltet auf „frei verschiebbar“. Dann jede Gruppe am Reiter oder am Balken ziehen. |cffffd100Rechtsklick auf einen Gruppen-Reiter|r schaltet diese Gruppe zwischen untereinander und nebeneinander um. Wer im Kampf die Gruppe wechselt, wird nach dem Kampf einsortiert.", 5)
    c:SetHeight(-y + 20)

    -- 5 Obere Leiste -----------------------------------------------------------
    c = NewPage("Obere Leiste"); y = -6
    y = Header(c, y, "Obere Leiste (Tränke / Makros)")
    y = Note(c, y, "Feste Position am Bildschirm, egal wie groß die Gruppe ist. Verschieben am grünen Reiter „Leiste ziehen“.", 2)
    y = Slider(c, y, "Anzahl Felder", "numPotions", 0, ns.MAX_POTIONS, 1)
    y = Slider(c, y, "Feldgröße", "potionSize", 12, 60, 1)
    y = Cycle(c, y, "Reihen", "potionRows", { { 1, "einreihig" }, { 2, "zweireihig" } })
    Button(c, 14, y, 240, "Leiste zurück über die Balken", function()
        ns.db.potionPos = nil
        ns.ApplySettings()
    end)
    y = y - 32
    c:SetHeight(-y + 20)

    -- 6 Reinigen ---------------------------------------------------------------
    c = NewPage("Reinigen"); y = -6
    y = Header(c, y, "Reinigen-Meldung")
    y = Note(c, y, "Erscheint, sobald jemand etwas hat, das du reinigen kannst. Verschieben am grünen Reiter über der Meldung.", 2)
    y = Note(c, y, "An/aus je Gruppengröße:", 1)
    for i, size in ipairs(ns.LAYOUT_SIZES) do
        Check(c, y, size .. "er", { get = function() return ns.db.layouts[size].cleanseMsg end,
                                     set = function(v) ns.db.layouts[size].cleanseMsg = v end }, nil, 12 + (i - 1) * 90)
    end
    y = y - 30
    y = TextInput(c, y, "Text (%anzahl = Anzahl)", "cleanseText", 200)
    y = Slider(c, y, "Schriftgröße", "cleanseFont", 10, 60, 1)
    y = Cycle(c, y, "Farbe", "cleanseColor", ns.COLOR_LIST)
    y = Header(c, y, "Warnton")
    y = Cycle(c, y, "Ton", "cleanseSound", { { "off", "aus" }, { "raid", "Raid-Warnung" } })
    Button(c, 14, y, 140, "Ton testen", function() ns.Alerts_PlaySound(true) end)
    y = y - 30
    y = Header(c, y, "Rahmen im Kampf")
    y = Note(c, y, "Im Kampf darf das Addon nichts über Debuffs wissen. Den Rahmen zeichnet dann Blizzards Aura-Container. Meldung und Ton gibt es deshalb nur außerhalb vom Kampf.", 3)
    y = Cycle(c, y, "Filter (wirkt nach /reload)", "dispelFilter", { { "HARMFUL|RAID_PLAYER_DISPELLABLE", "lösbar (neu)" }, { "HARMFUL|RAID", "lösbar (klassisch)" } })
    y = Note(c, y, "Leuchtet der Rahmen im Kampf nicht: auf den anderen Filter umstellen und erneut testen. Der Diagnose-Reiter zeigt, ob der Container etwas findet.", 2)
    y = Note(c, y, "Leuchtet das Feld nicht, obwohl Decursive etwas anzeigt: im selben Moment |cffffd100/lh dispel|r eingeben.", 2)
    c:SetHeight(-y + 20)

    -- 7 Buff-Waechter ----------------------------------------------------------
    c = NewPage("Buff-Wächter"); y = -6
    y = Header(c, y, "Buff-Wächter (gehört zu diesem Charakter)")
    y = Check(c, y, "Buff-Wächter aktiv", ModKey("watch"))
    y = Check(c, y, "Im Kampf schweigen", "W:silentCombat")
    y = Slider(c, y, "Vorwarnung (Sekunden vor Ablauf)", "W:warnBefore", 3, 60, 1)
    y = Slider(c, y, "Erinnerung „fehlt“ alle … Sekunden", "W:repeatEvery", 5, 120, 5)
    y = Check(c, y, "Waffenöl / Stein Haupthand überwachen", "W:mainHand")
    y = Check(c, y, "Waffenöl / Stein Nebenhand überwachen", "W:offHand")
    y = Slider(c, y, "Schriftgröße Meldungen", "alertFont", 10, 40, 1)
    y = Cycle(c, y, "Farbe Meldungen", "alertColor", ns.COLOR_LIST)

    y = Header(c, y, "Von anderem Charakter übernehmen")
    local copyFrom = nil
    local copyBtn = Button(c, 14, y, 260, "Charakter wählen", function(self)
        local list = ns.OtherChars()
        if #list == 0 then ns.Print("Noch kein anderer Charakter mit Leinheal'n eingeloggt."); return end
        local idx = 0
        for i, k in ipairs(list) do if k == copyFrom then idx = i end end
        copyFrom = list[idx % #list + 1]
        self:SetText(copyFrom)
    end)
    Button(c, 280, y, 130, "Übernehmen", function()
        if not copyFrom then ns.Print("Erst einen Charakter wählen."); return end
        ns.CopyCharData(copyFrom)
        RefreshAllControls()
    end)
    y = y - 28
    y = Note(c, y, "Überschreibt Buff-Liste, Waffenöl-Einstellungen und Reagenzien dieses Charakters.", 1)

    y = Header(c, y, "Überwachte Buffs und Gruppen")
    y = Note(c, y, "Gruppe = erfüllt, sobald einer ihrer Buffs aktiv ist (nur von dir gewirkte), z. B. alle Auren oder alle Segen.", 2)
    local wInput = CreateFrame("EditBox", nil, c, "InputBoxTemplate")
    wInput:SetSize(190, 20)
    wInput:SetPoint("TOPLEFT", 20, y)
    wInput:SetAutoFocus(false)
    wInput:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    local addTarget = nil -- nil = einzelner Buff, sonst Gruppenname
    local targetBtn
    local function addFromInput()
        ns.WatchAdd(wInput:GetText(), addTarget)
        wInput:SetText("")
        wInput:ClearFocus()
        RefreshAllControls()
    end
    wInput:SetScript("OnEnterPressed", addFromInput)
    Button(c, 216, y, 100, "Hinzufügen", addFromInput)
    Button(c, 320, y, 120, "Neue Gruppe", function()
        local g = ns.WatchAddGroup(wInput:GetText())
        if not g then ns.Print("Erst einen Gruppennamen eintippen, z. B. „Aura“."); return end
        addTarget = g
        wInput:SetText("")
        RefreshAllControls()
    end)
    y = y - 26
    local tLabel = c:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    tLabel:SetPoint("TOPLEFT", 20, y - 4)
    tLabel:SetText("Hinzufügen zu:")
    targetBtn = Button(c, 130, y, 200, "Einzelner Buff", function(self)
        local groups = ns.WatchGroups()
        local names = { false }
        for _, g in ipairs(groups) do names[#names + 1] = g.name end
        local idx = 1
        for i, n in ipairs(names) do if (n or nil) == addTarget then idx = i end end
        local nxt = names[idx % #names + 1]
        addTarget = nxt or nil
        RefreshAllControls()
    end)
    local showActive = false
    Button(c, 336, y, 104, "Aktive Buffs", function() showActive = not showActive; RefreshAllControls() end)
    y = y - 30
    local watchList = NewList(c, y)
    local memberList = CreateFrame("Frame", nil, c)
    memberList:SetSize(430, 1)
    memberList.rows = {}
    local memberHead = memberList:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    memberHead:SetPoint("TOPLEFT", 4, 0)
    local activeList = CreateFrame("Frame", nil, c)
    activeList:SetSize(430, 1)
    activeList.rows = {}
    local activeHead = activeList:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    activeHead:SetPoint("TOPLEFT", 4, 0)
    activeHead:SetText("Deine aktiven Buffs – zum Hinzufügen anklicken:")
    local watchPage, watchBaseY = c, y
    listRefreshers[#listRefreshers + 1] = function()
        if not ns.cdb then return end
        -- Ziel pruefen (Gruppe koennte geloescht sein)
        local targetGroup
        for _, g in ipairs(ns.WatchGroups()) do if g.name == addTarget then targetGroup = g end end
        if not targetGroup then addTarget = nil end
        targetBtn:SetText(addTarget and ("Gruppe: " .. addTarget) or "Einzelner Buff")

        local list = ns.cdb.watch.list
        for i, e in ipairs(list) do
            local r = ListRow(watchList, i)
            if e.members then
                r.text:SetText("|cffffd100Gruppe|r " .. e.name .. " (" .. #e.members .. ")")
            else
                r.text:SetText(e.name)
            end
            r.check:Show()
            r.check:SetChecked(e.on ~= false)
            r.check:SetScript("OnClick", function(self) e.on = self:GetChecked() and true or false end)
            r.del:SetScript("OnClick", function() ns.WatchRemove(i); RefreshAllControls() end)
            r.minus:Hide(); r.plus:Hide(); r.num:SetText("")
            r:Show()
        end
        HideRowsFrom(watchList, #list + 1)
        local listH = math.max(#list, 1) * 24

        -- Mitglieder der gewaehlten Gruppe
        local mH = 0
        memberList:ClearAllPoints()
        memberList:SetPoint("TOPLEFT", watchPage, "TOPLEFT", 10, watchBaseY - listH - 8)
        memberList:SetShown(targetGroup ~= nil)
        local members = targetGroup and targetGroup.members or {}
        memberHead:SetText(targetGroup and ("Buffs in der Gruppe „" .. targetGroup.name .. "“:") or "")
        for i, m in ipairs(members) do
            local r = memberList.rows[i]
            if not r then
                r = CreateFrame("Frame", nil, memberList)
                r:SetSize(430, 20)
                r.text = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
                r.text:SetPoint("LEFT", 20, 0)
                r.del = CreateFrame("Button", nil, r, "UIPanelButtonTemplate")
                r.del:SetSize(24, 18)
                r.del:SetPoint("RIGHT", -4, 0)
                r.del:SetText("X")
                memberList.rows[i] = r
            end
            r:ClearAllPoints()
            r:SetPoint("TOPLEFT", 0, -16 - (i - 1) * 21)
            r.text:SetText(m)
            r.del:SetScript("OnClick", function() table.remove(members, i); RefreshAllControls() end)
            r:Show()
        end
        for i = #members + 1, #memberList.rows do memberList.rows[i]:Hide() end
        if targetGroup then mH = 20 + math.max(#members, 1) * 21 end

        activeList:ClearAllPoints()
        activeList:SetPoint("TOPLEFT", watchPage, "TOPLEFT", 10, watchBaseY - listH - mH - 14)
        local names = showActive and ns.ActivePlayerBuffs() or {}
        activeList:SetShown(showActive)
        for i, n in ipairs(names) do
            local b = activeList.rows[i]
            if not b then
                b = CreateFrame("Button", nil, activeList, "UIPanelButtonTemplate")
                b:SetSize(200, 20)
                activeList.rows[i] = b
            end
            b:ClearAllPoints()
            b:SetPoint("TOPLEFT", ((i - 1) % 2) * 210, -18 - math.floor((i - 1) / 2) * 22)
            b:SetText(n)
            b:SetScript("OnClick", function() ns.WatchAdd(n, addTarget); RefreshAllControls() end)
            b:Show()
        end
        for i = #names + 1, #activeList.rows do activeList.rows[i]:Hide() end
        local activeH = showActive and (22 + math.ceil(#names / 2) * 22) or 0
        watchPage:SetHeight(-watchBaseY + listH + mH + activeH + 50)
    end

    -- 8 Reagenzien & Buff-Check ------------------------------------------------
    c = NewPage("Reagenzien & Check"); y = -6
    y = Header(c, y, "Buff-Check vor dem Pull")
    y = Note(c, y, "Prüft, wie vielen Leuten deine Buffs aus den Buff-Feldern fehlen. Ergebnis erscheint 8 Sekunden bei den Buff-Meldungen. Auch per |cffffd100/lh check|r.", 3)
    y = Check(c, y, "Buff-Check aktiv", ModKey("buffCheck"))
    y = Check(c, y, "Automatisch beim Bereitschaftscheck", "buffCheckOnReady")
    Button(c, 14, y, 160, "Jetzt prüfen", function() ns.Alerts_BuffCheck() end)
    y = y - 32
    y = Header(c, y, "Reagenzien-Zähler (gehört zu diesem Charakter)")
    y = Check(c, y, "Reagenzien-Zähler aktiv", ModKey("reagents"))
    y = Note(c, y, "Gegenstand aus der Tasche auf das Feld ziehen. Unter der Grenze kommt eine Erinnerung (gleicher Takt wie beim Buff-Wächter).", 2)
    DropSlot(c, 16, y, "Gegenstand hierher ziehen", function() return nil end, function(info)
        if info.kind == "item" then ns.ReagentAdd(info.id) else ns.Print("Bitte einen Gegenstand aus der Tasche ziehen.") end
        RefreshAllControls()
    end, nil)
    y = y - 36
    local regList = NewList(c, y)
    local regPage, regBaseY = c, y
    listRefreshers[#listRefreshers + 1] = function()
        if not ns.cdb then return end
        local list = ns.cdb.reagents
        for i, rg in ipairs(list) do
            local r = ListRow(regList, i)
            r.check:Hide()
            r.text:SetText(rg.name or ("Gegenstand " .. rg.id))
            r.num:SetText("min. " .. rg.min)
            r.minus:Show(); r.plus:Show()
            r.minus:SetScript("OnClick", function() rg.min = math.max(1, rg.min - (IsShiftKeyDown() and 10 or 1)); RefreshAllControls() end)
            r.plus:SetScript("OnClick", function() rg.min = rg.min + (IsShiftKeyDown() and 10 or 1); RefreshAllControls() end)
            r.del:SetScript("OnClick", function() ns.ReagentRemove(i); RefreshAllControls() end)
            r:Show()
        end
        HideRowsFrom(regList, #list + 1)
        regPage:SetHeight(-regBaseY + math.max(#list, 1) * 24 + 40)
    end

    -- 9 Mana -------------------------------------------------------------------
    c = NewPage("Mana"); y = -6
    y = Header(c, y, "Mana & 5-Sekunden-Regel")
    y = Cycle(c, y, "Position Manaleiste", "manaPos", { { "top", "über den Zeilen" }, { "bottom", "unter den Zeilen" }, { "off", "aus" } })
    y = Slider(c, y, "Höhe Manaleiste", "manaHeight", 8, 30, 1)
    y = Check(c, y, "Mana in % (links)", "manaPct")
    y = Check(c, y, "5-Sekunden-Regel (Mitte + oranger Balken)", "manaFsr")
    y = Check(c, y, "5-Sekunden-Streifen oben im eigenen Lebensbalken", "fsrStripe")
    y, diagText = Note(c, y, "", 1)
    c:SetHeight(-y + 20)

    -- 10 Klicks & Tasten -------------------------------------------------------
    c = NewPage("Klicks & Tasten"); y = -6
    y = Header(c, y, "Klick-Belegung auf dem Balken")
    y = Check(c, y, "Klick-Belegung aktiv (wie Clique)", "clickCast")
    y = Check(c, y, "Tot-Klick: Linksklick auf Tote = Wiederbelebung", "deadClick")
    y = Check(c, y, "Druide: auch Wiedergeburt (Kampf-Wiederbelebung) per Tot-Klick", "deadClickRebirth", function() ns.PickRes() end)
    for i, k in ipairs(ns.CLICK_KEYS) do
        local col, row = (i - 1) % 2, math.floor((i - 1) / 2)
        local combo = k[1] .. k[2]
        DropSlot(c, 16 + col * 215, y - row * 34, k[3],
            function() return ns.db.clicks[combo] end,
            function(info) ns.db.clicks[combo] = info end,
            function() ns.db.clicks[combo] = nil end)
    end
    y = y - math.ceil(#ns.CLICK_KEYS / 2) * 34 - 6
    local SPECIAL_KEYS = { { "off", "aus" } }
    for _, k in ipairs(ns.CLICK_KEYS) do SPECIAL_KEYS[#SPECIAL_KEYS + 1] = { k[1] .. k[2], (k[3]:gsub(" %(leer = Ziel%)", "")) } end
    y = Header(c, y, "Sonderaktionen (gehen vor die Felder oben)")
    y = Cycle(c, y, "Menü öffnen", "specialMenu", SPECIAL_KEYS)
    y = Cycle(c, y, "Nur Ziel wählen", "specialTarget", SPECIAL_KEYS)
    y = Note(c, y, "Menü = Rechtsklick-Menü der Person (Flüstern, Betrachten, Handeln …). Funktionieren auch ohne „Klick-Belegung aktiv“. Betrachten klappt nur, wenn die Person nah genug ist; Flüstern immer.", 3)
    y = Note(c, y, "Ist „Linksklick“ leer, wählt ein Linksklick die Person als Ziel aus. Der Tot-Klick funktioniert auch ohne Klick-Belegung. Fester Rang: Zauber erst ins Feld ziehen, danach Alt+Klick aufs Feld.", 3)
    y = Header(c, y, "Zauberränge")
    y = Check(c, y, "Felder rechts, Klicks und obere Leiste: immer höchster Rang", "autoRankSlots", function() ns.RefreshActions() end)
    y = Check(c, y, "Buffs links: immer höchster Rang", "autoRankBuffs", function() ns.RefreshActions() end)
    y = Cycle(c, y, "Rangzahl auf den Feldern", "rankShow", { { "edit", "nur bei offenen Optionen" }, { "always", "immer" }, { "off", "aus" } })
    y = Note(c, y, "Kleine Zahl oben links im Feld: |cffbfbfbfgrau R7|r = höchster Rang automatisch, |cffffd100gold R4|r = fester Rang. Ist ein Haken aus, bleibt jedes Feld dieser Seite bei genau dem Rang, den du hineingezogen hast.", 3)
    y = Header(c, y, "Maus-Tasten")
    y = Check(c, y, "Maus-Tasten: über einer Zeile 1–0, -, = drücken", "hoverKeys")
    y = Note(c, y, "Taste 1 wirkt Feld 1 auf die Person unter der Maus usw. Nur solange die Maus über einer Zeile ist.", 2)
    c:SetHeight(-y + 20)

    -- 11 Profile & Export ------------------------------------------------------
    c = NewPage("Profile & Export"); y = -6
    y = Header(c, y, "Profile")
    y, profileText = Note(c, y, "", 1)
    y = Note(c, y, "Ein Profil enthält alles: Felder, Buffs, Klicks, Leiste, Aussehen. Beim Umskillen lädt Leinheal'n automatisch das Profil, das zuletzt zu dieser Spezialisierung gehörte.", 3)
    y = Check(c, y, "Beim Umskillen immer nachfragen (statt automatisch laden)", { get = function() return ns.cdb and ns.cdb.specAsk end,
                                                                                set = function(v) if ns.cdb then ns.cdb.specAsk = v end end })
    local nameBox = CreateFrame("EditBox", nil, c, "InputBoxTemplate")
    nameBox:SetSize(200, 20)
    nameBox:SetPoint("TOPLEFT", 20, y)
    nameBox:SetAutoFocus(false)
    nameBox:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    local function saveAs()
        ns.SaveProfileAs(nameBox:GetText())
        nameBox:SetText(""); nameBox:ClearFocus()
        RefreshAllControls()
    end
    nameBox:SetScript("OnEnterPressed", saveAs)
    Button(c, 228, y, 210, "Aktuelle Belegung speichern als", saveAs)
    Index("Profil speichern als", y)
    y = y - 30
    local profList = CreateFrame("Frame", nil, c)
    profList:SetPoint("TOPLEFT", 10, y)
    profList:SetSize(440, 1)
    profList.rows = {}
    local profPage, profBaseY = c, y
    local exportHeader -- wird unten gesetzt
    listRefreshers[#listRefreshers + 1] = function()
        local list, cur = ns.ProfileList(), ns.CurrentProfile()
        for i, name in ipairs(list) do
            local r = profList.rows[i]
            if not r then
                r = CreateFrame("Frame", nil, profList, "BackdropTemplate")
                r:SetSize(440, 26)
                FlatBackdrop(r, 0.11, 0.11, 0.14, 1, 0.2, 0.2, 0.24, 1)
                r.text = r:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
                r.text:SetPoint("LEFT", 8, 0)
                r.text:SetWidth(170)
                r.text:SetJustifyH("LEFT")
                r.load = CreateFrame("Button", nil, r, "UIPanelButtonTemplate"); r.load:SetSize(56, 20); r.load:SetText("Laden")
                r.over = CreateFrame("Button", nil, r, "UIPanelButtonTemplate"); r.over:SetSize(86, 20); r.over:SetText("Überschreiben")
                r.ren = CreateFrame("Button", nil, r, "UIPanelButtonTemplate"); r.ren:SetSize(86, 20); r.ren:SetText("Umbenennen")
                r.del = CreateFrame("Button", nil, r, "UIPanelButtonTemplate"); r.del:SetSize(24, 20); r.del:SetText("X")
                r.del:SetPoint("RIGHT", -4, 0)
                r.ren:SetPoint("RIGHT", r.del, "LEFT", -2, 0)
                r.over:SetPoint("RIGHT", r.ren, "LEFT", -2, 0)
                r.load:SetPoint("RIGHT", r.over, "LEFT", -2, 0)
                r.over:SetScript("OnEnter", function(self)
                    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                    GameTooltip:SetText("Aktuelle Belegung in dieses Profil schreiben")
                    GameTooltip:Show()
                end)
                r.over:SetScript("OnLeave", GameTooltip_Hide)
                r.ren:SetScript("OnEnter", function(self)
                    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                    GameTooltip:SetText("Neuen Namen oben ins Feld tippen, dann hier klicken")
                    GameTooltip:Show()
                end)
                r.ren:SetScript("OnLeave", GameTooltip_Hide)
                profList.rows[i] = r
            end
            r:ClearAllPoints()
            r:SetPoint("TOPLEFT", 0, -(i - 1) * 28)
            local specs = ns.ProfileSpecs(name)
            local label = (name == cur) and ("|cffffd100" .. name .. "|r") or name
            if #specs > 0 then label = label .. " |cff8f8f8f(" .. table.concat(specs, ", ") .. ")|r" end
            r.text:SetText(label)
            r:SetBackdropBorderColor(name == cur and GOLD[1] or 0.2, name == cur and GOLD[2] or 0.2, name == cur and GOLD[3] or 0.24, 1)
            r.load:SetEnabled(name ~= cur)
            r.over:SetEnabled(name ~= cur)
            r.load:SetScript("OnClick", function() ns.SetProfile(name); RefreshAllControls() end)
            r.over:SetScript("OnClick", function() ns.OverwriteProfile(name); RefreshAllControls() end)
            r.ren:SetScript("OnClick", function()
                ns.RenameProfile(name, nameBox:GetText())
                nameBox:SetText("")
                RefreshAllControls()
            end)
            r.del:SetScript("OnClick", function()
                if IsShiftKeyDown() then ns.DeleteProfile(name); RefreshAllControls()
                else ns.Print("Zum Löschen Shift gedrückt halten und auf X klicken.") end
            end)
            r:Show()
        end
        for i = #list + 1, #profList.rows do profList.rows[i]:Hide() end
        local h = #list * 28 + 10
        if exportHeader then exportHeader(profBaseY - h) end
    end
    y = y - 4 * 28 - 10
    local ex = CreateFrame("Frame", nil, c)
    ex:SetSize(460, 260)
    ex:SetPoint("TOPLEFT", 0, y)
    exportHeader = function(yy)
        ex:ClearAllPoints()
        ex:SetPoint("TOPLEFT", 0, yy)
        profPage:SetHeight(-yy + 270)
    end
    local ey = 0
    ey = Header(ex, ey, "Export / Import")
    ey = Note(ex, ey, "Exportieren: Text erscheint markiert, mit Strg+C kopieren. Importieren: Text mit Strg+V einfügen und „Importieren“ drücken – überschreibt das aktuelle Profil.", 3)
    local box = CreateFrame("ScrollFrame", nil, ex, "UIPanelScrollFrameTemplate")
    box:SetPoint("TOPLEFT", 16, ey)
    box:SetSize(390, 120)
    box.bg = box:CreateTexture(nil, "BACKGROUND")
    box.bg:SetPoint("TOPLEFT", -4, 4)
    box.bg:SetPoint("BOTTOMRIGHT", 24, -4)
    box.bg:SetColorTexture(0, 0, 0, 0.6)
    local eb = CreateFrame("EditBox", nil, box)
    eb:SetMultiLine(true)
    eb:SetFontObject(ChatFontNormal)
    eb:SetWidth(380)
    eb:SetAutoFocus(false)
    eb:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    box:SetScrollChild(eb)
    ey = ey - 130
    Button(ex, 14, ey, 140, "Exportieren", function()
        eb:SetText("LH1:" .. (Ser(ns.db) or "{}"))
        eb:SetFocus()
        eb:HighlightText()
    end)
    Button(ex, 160, ey, 140, "Importieren", function() DoImport(eb:GetText()) end)
    c:SetHeight(-y + 280)

    -- 12 Diagnose ---------------------------------------------------------------
    c = NewPage("Diagnose"); y = -6
    y = Header(c, y, "Was Leinheal'n gerade sieht")
    y = Note(c, y, "Bei Problemen: Screenshot von diesem Reiter schicken.", 1)
    local diagBox = c:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    diagBox:SetPoint("TOPLEFT", 14, y)
    diagBox:SetWidth(420)
    diagBox:SetJustifyH("LEFT")
    diagBox:SetJustifyV("TOP")
    local dispelText = c:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    dispelText:SetWidth(420)
    dispelText:SetJustifyH("LEFT")
    dispelText:SetJustifyV("TOP")
    local dispelBtn
    local function yesno(v) return v and "|cff60ff60ja|r" or "|cffff6060nein|r" end
    local function BuildDiag()
        local ci = ns.containerInfo or {}
        local di = ns.DiagInfo and ns.DiagInfo() or {}
        local m = ns.mana
        local L = {}
        local okB, build = pcall(function() return select(4, GetBuildInfo()) end)
        L[#L + 1] = "|cffffd100Spiel|r"
        L[#L + 1] = "  Interface-Version: " .. tostring(okB and build or "?")
        L[#L + 1] = "  Charakter: " .. tostring(di.char) .. " · Profil: " .. ns.CurrentProfile()
        L[#L + 1] = "  Im Kampf: " .. yesno(InCombatLockdown())
        L[#L + 1] = " "
        L[#L + 1] = "|cffffd100Zauber|r"
        L[#L + 1] = "  Reinigung: " .. (di.cleanse and (di.cleanse .. " (ID " .. tostring(di.cleanseID) .. ")") or "|cffff6060keiner erkannt|r")
        L[#L + 1] = "  Wiederbelebung (Tot-Klick): " .. (di.res or "|cffff6060keiner erkannt|r")
        L[#L + 1] = " "
        L[#L + 1] = "|cffffd100Aura-Container (Reinigen-Rahmen im Kampf)|r"
        L[#L + 1] = "  Modul an: " .. yesno(ns.ModOn("dispelContainer")) .. " · erzeugt: " .. yesno(ci.created) .. " · eingerichtet: " .. yesno(ci.ok) .. (ci.how and (" über " .. ci.how) or "")
        if ci.err then L[#L + 1] = "  Fehler: |cffff9060" .. tostring(ci.err):gsub("|", "||") .. "|r" end
        if ci.unitErr then L[#L + 1] = "  Fehler: |cffff9060" .. tostring(ci.unitErr):gsub("|", "||") .. "|r" end
        L[#L + 1] = "  Filter: " .. tostring(ns.db.dispelFilter):gsub("|", "||")
        L[#L + 1] = "  Buff-Felder über die Engine: " .. tostring(ci.buffOk or 0) .. " · Zeit: " .. tostring(ci.fmt or "-") .. (ci.buffErr and (" · |cffff9060Fehler: " .. tostring(ci.buffErr):gsub("|", "||") .. "|r") or "")
        local fc = ns.DispelFrameCount and ns.DispelFrameCount("player")
        L[#L + 1] = "  Zeigt bei dir gerade: " .. (fc == nil and "keine Zeile für dich" or (fc .. " Feld(er)"))
        L[#L + 1] = " "
        L[#L + 1] = "|cffffd100Mana|r"
        L[#L + 1] = "  Manawerte: " .. ((m.secret == nil) and "noch nicht geprüft" or (m.secret and "|cffff6060vom Spiel versteckt|r" or "|cff60ff60lesbar|r"))
        return table.concat(L, "\n")
    end
    ns.RefreshDiag = function()
        diagBox:SetText(BuildDiag())
        local h = diagBox:GetStringHeight() or 200
        dispelBtn:ClearAllPoints()
        dispelBtn:SetPoint("TOPLEFT", diagBox, "BOTTOMLEFT", 0, -12)
        dispelText:ClearAllPoints()
        dispelText:SetPoint("TOPLEFT", dispelBtn, "BOTTOMLEFT", 0, -8)
        diagBox:GetParent():SetHeight(h + 200)
    end
    dispelBtn = CreateFrame("Button", nil, c, "UIPanelButtonTemplate")
    dispelBtn:SetSize(220, 22)
    dispelBtn:SetText("Reinigen jetzt prüfen")
    dispelBtn:SetScript("OnClick", function() dispelText:SetText(ns.DispelReport()) end)
    c:SetHeight(500)

    curPage = 0

    -- Navigation links, in Gruppen --------------------------------------------
    local GROUPS = {
        { "Anzeige", { "Allgemein", "Aussehen", "Gruppengrößen", "Meine Zeile & Begleiter", "Schlachtzug" } },
        { "Heilen", { "Reinigen", "Mana" } },
        { "Buffs", { "Buff-Wächter", "Reagenzien & Check" } },
        { "Bedienung", { "Klicks & Tasten", "Obere Leiste", "Ansagen" } },
        { "Verwaltung", { "Profile & Export", "Module", "Diagnose" } },
    }
    local byName = {}
    for i, p in ipairs(pages) do byName[p.name] = i end
    local ny = -44
    for _, grp in ipairs(GROUPS) do
        local h = side:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        h:SetPoint("TOPLEFT", 12, ny)
        h:SetText(grp[1]:upper())
        ny = ny - 16
        for _, pname in ipairs(grp[2]) do
            local i = byName[pname]
            if i then
                local b = CreateFrame("Button", nil, side)
                b:SetSize(158, 22)
                b:SetPoint("TOPLEFT", 4, ny)
                b.bg = b:CreateTexture(nil, "BACKGROUND")
                b.bg:SetAllPoints()
                b.bg:SetColorTexture(1, 1, 1, 0)
                b.bar = b:CreateTexture(nil, "ARTWORK")
                b.bar:SetPoint("TOPLEFT"); b.bar:SetPoint("BOTTOMLEFT")
                b.bar:SetWidth(3)
                b.bar:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 1)
                b.txt = b:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
                b.txt:SetPoint("LEFT", 14, 0)
                b.txt:SetText(pname)
                b.SetActive = function(self, on)
                    self.active = on
                    self.bar:SetShown(on)
                    self.bg:SetColorTexture(1, 1, 1, on and 0.08 or 0)
                    if on then self.txt:SetTextColor(GOLD[1], GOLD[2], GOLD[3]) else self.txt:SetTextColor(0.85, 0.85, 0.85) end
                end
                b:SetScript("OnEnter", function(self) if not self.active then self.bg:SetColorTexture(1, 1, 1, 0.04) end end)
                b:SetScript("OnLeave", function(self) if not self.active then self.bg:SetColorTexture(1, 1, 1, 0) end end)
                b:SetScript("OnClick", function() ShowPage(i) end)
                b:SetActive(false)
                tabButtons[i] = b
                ny = ny - 23
            end
        end
        ny = ny - 8
    end
    -- Seiten ohne Gruppe (falls neu dazukommen) unten anhaengen
    for i, p in ipairs(pages) do
        if not tabButtons[i] then
            local b = CreateFrame("Button", nil, side, "UIPanelButtonTemplate")
            b:SetSize(150, 20); b:SetPoint("TOPLEFT", 8, ny); b:SetText(p.name)
            b.SetActive = function() end
            b:SetScript("OnClick", function() ShowPage(i) end)
            tabButtons[i] = b
            ny = ny - 22
        end
    end

    -- Suche -------------------------------------------------------------------
    local search = CreateFrame("EditBox", nil, bar, "InputBoxTemplate")
    search:SetSize(220, 20)
    search:SetPoint("RIGHT", close, "LEFT", -10, 0)
    search:SetAutoFocus(false)
    search.ph = search:CreateFontString(nil, "OVERLAY", "GameFontDisable")
    search.ph:SetPoint("LEFT", 4, 0)
    search.ph:SetText("Optionen suchen …")
    local results = CreateFrame("Frame", nil, f, "BackdropTemplate")
    results:SetPoint("TOPRIGHT", search, "BOTTOMRIGHT", 4, -4)
    results:SetWidth(320)
    results:SetFrameStrata("FULLSCREEN_DIALOG")
    FlatBackdrop(results, 0.09, 0.09, 0.12, 0.98, GOLD[1], GOLD[2], GOLD[3], 0.7)
    results:Hide()
    results.rows = {}
    local function low(t) return (t or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):lower() end
    local function runSearch()
        local q = low(search:GetText())
        search.ph:SetShown(search:GetText() == "")
        if #q < 2 then results:Hide(); return end
        local hits, seen = {}, {}
        for _, e in ipairs(searchIndex) do
            local key = e.page .. ":" .. e.text
            if not seen[key] and low(e.text):find(q, 1, true) then
                seen[key] = true
                hits[#hits + 1] = e
                if #hits >= 12 then break end
            end
        end
        results.sel = 1
        results.n = #hits
        for i, e in ipairs(hits) do
            local r = results.rows[i]
            if not r then
                r = CreateFrame("Button", nil, results)
                r:SetSize(312, 20)
                r.hl = r:CreateTexture(nil, "BACKGROUND")
                r.hl:SetAllPoints(); r.hl:SetColorTexture(1, 1, 1, 0)
                r.txt = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
                r.txt:SetPoint("LEFT", 6, 0); r.txt:SetWidth(300); r.txt:SetJustifyH("LEFT")
                r:SetScript("OnEnter", function(self) self.hl:SetColorTexture(1, 1, 1, 0.08) end)
                r:SetScript("OnLeave", function(self) self.hl:SetColorTexture(1, 1, 1, self.sel and 0.12 or 0) end)
                results.rows[i] = r
            end
            r:ClearAllPoints()
            r:SetPoint("TOPLEFT", 4, -4 - (i - 1) * 20)
            r.txt:SetText(e.text .. "  |cff8f8f8f· " .. pages[e.page].name .. "|r")
            r:SetScript("OnClick", function()
                results:Hide()
                search:ClearFocus()
                JumpTo(e)
            end)
            r:Show()
        end
        for i = #hits + 1, #results.rows do results.rows[i]:Hide() end
        results.Mark()
        if #hits == 0 then
            local r = results.rows[1]
            if r then r.txt:SetText("|cff8f8f8fNichts gefunden|r"); r:SetScript("OnClick", nil); r:Show() end
            results:SetHeight(28)
        else
            results:SetHeight(#hits * 20 + 8)
        end
        results:Show()
    end
    results.Mark = function()
        for i, r in ipairs(results.rows) do
            r.sel = (i == results.sel) and (results.n or 0) > 0
            r.hl:SetColorTexture(1, 1, 1, r.sel and 0.12 or 0)
        end
    end
    search:SetAltArrowKeyMode(false)
    search:SetScript("OnArrowPressed", function(_, key)
        if not results:IsShown() or (results.n or 0) == 0 then return end
        if key == "DOWN" then results.sel = results.sel % results.n + 1
        elseif key == "UP" then results.sel = (results.sel - 2) % results.n + 1 end
        results.Mark()
    end)
    search:SetScript("OnTextChanged", runSearch)
    search:SetScript("OnEscapePressed", function(self) self:SetText(""); self:ClearFocus(); results:Hide() end)
    search:SetScript("OnEnterPressed", function(self)
        local first = results.rows[results.sel or 1]
        if results:IsShown() and first and first:IsShown() and first:GetScript("OnClick") then first:Click() end
        self:ClearFocus()
    end)
    search:SetScript("OnEditFocusLost", function(self) self.ph:SetShown(self:GetText() == "") end)
    f.search = search

    -- Menue-Skalierung folgt der Einstellung
    hooksecurefunc(ns, "ApplySettings", function()
        if f and ns.db then f:SetScale(ns.db.optionsScale or 1) end
    end)

    f:SetScript("OnShow", function()
        f:SetScale(ns.db.optionsScale or 1)
        local sz = ns.db.optionsSize
        if sz then f:SetSize(sz[1], sz[2]) end
        local op = ns.db.optionsPos
        if op then
            f:ClearAllPoints()
            f:SetPoint(op[1], UIParent, op[3], op[4], op[5])
        end
        editSize = IsInRaid() and ns.ActiveRaidSize() or "5"
        RefreshSizeButtons()
        RefreshPreviewButtons()
        RefreshAllControls()
        UpdateDiag()
        if ns.RefreshDiag then ns.RefreshDiag() end
        ShowPage(math.min(ns.db.optionsTab or 2, #pages))
        ns.SetEditMode(true)
    end)
    f:SetScript("OnHide", function()
        ns.SetEditMode(false)
        if ns.GetPreview() > 0 then ns.SetPreview(0) end
        ns.UpdateTab()
    end)
    local acc = 0
    f:SetScript("OnUpdate", function(_, e)
        acc = acc + e
        if acc > 1 then
            acc = 0
            UpdateDiag()
            if ns.RefreshDiag then ns.RefreshDiag() end
            if profileText then
                local sk = ns.SpecKey and ns.SpecKey()
                profileText:SetText("Aktiv: |cffffffff" .. ns.CurrentProfile() .. "|r" .. (sk and ("  ·  Spezialisierung: |cffffffff" .. sk .. "|r") or ""))
            end
        end
    end)
    ns.optionsFrame = f
end

ns.OnProfileChanged = function() if f and f:IsShown() then RefreshAllControls() end end

function ns.ToggleOptions()
    if InCombatLockdown() then ns.Print("Die Optionen sind im Kampf gesperrt."); return end
    if not f then ns.CreateOptions() end
    f:SetShown(not f:IsShown())
end
