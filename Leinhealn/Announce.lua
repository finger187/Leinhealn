-- Leinheal'n – Ansagen: beim Tastendruck auf einen Zauber eine (zufaellige) eigene Nachricht senden
-- Forever laesst Chat nur waehrend deines eigenen Tastendrucks zu: deshalb haengt das Modul am Zaubern selbst,
-- nicht am Ende des Zaubers. Gilt fuer Aktionsleisten, Makros (/cast) und die Leinheal'n-Felder.
local ADDON, ns = ...

local issecret = issecretvalue or function() return false end

local DEFAULT_TEXTS = {
    { "herstellen", "Stelle {zauber} her." },
    { "Create ", "Stelle {zauber} her." },
    { "Beschwörung", "Beschwöre {ziel} – bitte aufs Portal klicken!" },
    { "Summoning", "Beschwöre {ziel} – bitte aufs Portal klicken!" },
    { "herbeizaubern", "Zaubere {zauber} – meldet euch, wer etwas braucht." },
    { "Conjure", "Zaubere {zauber} – meldet euch, wer etwas braucht." },
    { "Seelenstein", "Seelenstein liegt auf {ziel}." },
    { "Soulstone", "Seelenstein liegt auf {ziel}." },
    { "Wiederbelebung", "Belebe {ziel} wieder." },
    { "Erlösung", "Belebe {ziel} wieder." },
    { "Auferstehung", "Belebe {ziel} wieder." },
}

local function BaseName(name)
    if not name or issecret(name) then return nil end
    return (name:gsub("%s*%(.-%)%s*$", ""))
end

local function A()
    local cd = ns.cdb
    if not cd then return nil end
    cd.announce = cd.announce or { enabled = true, list = {} }
    cd.announce.list = cd.announce.list or {}
    if cd.announce.enabled == nil then cd.announce.enabled = true end
    return cd.announce
end
ns.AnnData = A

local function DefaultText(name)
    for _, d in ipairs(DEFAULT_TEXTS) do
        if name:find(d[1], 1, true) then return d[2] end
    end
    return "{zauber} auf {ziel}."
end

-- Eintrag anlegen (ausgeschaltet, mit neutraler Standard-Nachricht)
function ns.AnnAdd(info)
    local a = A()
    if not a or not info then return nil end
    local name
    if info.kind == "spell" then
        name = BaseName(C_Spell.GetSpellName(info.id))
    elseif info.kind == "item" then
        local ok, n = pcall(C_Item.GetItemNameByID, info.id)
        name = ok and BaseName(n) or nil
    end
    if not name then return nil end
    if not a.list[name] then
        local water = name:find("herbeizaubern", 1, true) or name:find("Conjure", 1, true)
        a.list[name] = {
            kind = info.kind, id = info.id, on = false,
            texts = { { t = DefaultText(name), on = true }, { t = "", on = false }, { t = "", on = false },
                      { t = "", on = false }, { t = "", on = false }, { t = "", on = false } },
            order = "random",
            ch = { party = true, raid = true, say = false, whisper = false },
            cd = water and 60 or 10, groupOnly = true, noCombat = false,
            idx = 0,
        }
    end
    return name
end

function ns.AnnRemove(name)
    local a = A()
    if a then a.list[name] = nil end
end

function ns.AnnNames()
    local a = A()
    local t = {}
    if a then for n in pairs(a.list) do t[#t + 1] = n end end
    table.sort(t)
    return t
end

local function Fill(text, spell, target)
    local me = UnitName("player") or ""
    target = target or ""
    return (text:gsub("{ziel}", target):gsub("{target}", target)
                :gsub("{zauber}", spell):gsub("{spell}", spell)
                :gsub("{ich}", me):gsub("{me}", me))
end

local function PickText(e)
    local pool = {}
    for _, t in ipairs(e.texts) do
        if t.on and t.t and t.t ~= "" then pool[#pool + 1] = t.t end
    end
    if #pool == 0 then return nil end
    if e.order == "seq" then
        e.idx = (e.idx or 0) % #pool + 1
        return pool[e.idx]
    end
    return pool[math.random(#pool)]
end

local function Send(msg, chan, who)
    local f = (C_ChatInfo and C_ChatInfo.SendChatMessage) or SendChatMessage
    if f then pcall(f, msg, chan, nil, who) end
end

local function TargetName(unit)
    unit = unit or "target"
    local ok, n = pcall(GetUnitName, unit, true)
    if not ok or issecret(n) or not n then return nil end
    return n
end

local function IsPlayerTarget(unit)
    local ok, p = pcall(UnitIsPlayer, unit or "target")
    return ok and not issecret(p) and p
end

-- Zeitstempel nur fuer diese Sitzung (GetTime beginnt nach jedem Rechnerstart wieder bei null –
-- gespeichert wuerde der Spam-Schutz nach einem Neustart alles blockieren)
local rt = {}

-- Nachrichten, die erst beim naechsten Tasten-/Mausdruck raus duerfen (Zauber aus der Tasche)
local pending = {}
local function Flush()
    if #pending == 0 then return end
    local now = GetTime()
    for _, p in ipairs(pending) do
        if now - p.t < 15 then Send(p.msg, p.chan, p.who) end
    end
    wipe(pending)
end

-- Herzstueck: wird bei jedem Zauber-Tastendruck aufgerufen
local function Fire(name, unit, preview, tname, deferred)
    local a = A()
    name = BaseName(name)
    if not a or not name then return end
    local e = a.list[name]
    if not e then return end
    if not preview then
        -- ein Tastendruck kann mehrere Haken ausloesen: kurz hintereinander nur einmal
        local t0 = GetTime()
        local r = rt[name] or {}
        rt[name] = r
        e.last, e.lastPress = nil, nil -- alte, gespeicherte Werte aus frueheren Versionen weg
        if r.press and t0 - r.press >= 0 and t0 - r.press < (deferred and 1.5 or 0.4) then return end
        r.press = t0
        if not a.enabled or not e.on then return end
        if e.noCombat and InCombatLockdown() then return end
        local inGroup = IsInGroup()
        if e.groupOnly and not inGroup then return end
        local now = GetTime()
        if (e.cd or 0) > 0 and r.last and now - r.last >= 0 and now - r.last < e.cd then return end
        r.last = now
    end
    local text = PickText(e)
    if not text then return end
    local target = tname or TargetName(unit)
    local msg = Fill(text, name, target or "?")
    if preview then
        ns.Print("Vorschau: " .. msg)
        return
    end
    local out = deferred and function(m, c, w) pending[#pending + 1] = { msg = m, chan = c, who = w, t = GetTime() } end or Send
    if IsInGroup(LE_PARTY_CATEGORY_INSTANCE) and (e.ch.party or e.ch.raid) then
        out(msg, "INSTANCE_CHAT")
    elseif IsInRaid() and e.ch.raid then
        out(msg, "RAID")
    elseif IsInGroup() and e.ch.party then
        out(msg, "PARTY")
    end
    if e.ch.say then out(msg, "SAY") end
    if e.ch.whisper and target and target ~= "?" then
        local me = UnitName("player")
        local isMe = tname and (tname == me or tname:match("^([^%-]+)") == me)
        if tname then
            if not isMe then out(msg, "WHISPER", target) end
        elseif IsPlayerTarget(unit) then
            local ok, self = pcall(UnitIsUnit, unit or "target", "player")
            if not (ok and not issecret(self) and self) then out(msg, "WHISPER", target) end
        end
    end
end
ns.AnnFire = Fire

function ns.AnnPreview(name) Fire(name, "target", true) end

-- Haken: Aktionsleisten, Makros, Leinheal'n-Felder (Zauber und Gegenstaende)
local hooked = false
local function Hook()
    if hooked then return end
    hooked = true
    if UseAction then
        hooksecurefunc("UseAction", function(slot, unit)
            local ok, kind, id = pcall(GetActionInfo, slot)
            if not ok or issecret(kind) then return end
            if kind == "spell" and id and not issecret(id) then
                Fire(C_Spell.GetSpellName(id), unit)
            elseif kind == "item" and id and not issecret(id) then
                local okN, n = pcall(C_Item.GetItemNameByID, id)
                if okN then Fire(n, unit) end
            end
            -- Makros laufen ueber /cast -> CastSpellByName (eigener Haken)
        end)
    end
    if CastSpellByName then
        hooksecurefunc("CastSpellByName", function(name, unit) Fire(name, unit) end)
    end
    if CastSpellByID then
        hooksecurefunc("CastSpellByID", function(id, unit)
            if id and not issecret(id) then Fire(C_Spell.GetSpellName(id), unit) end
        end)
    end
    if C_Spell and C_Spell.CastSpell then
        pcall(hooksecurefunc, C_Spell, "CastSpell", function(id, unit)
            if type(id) == "number" then Fire(C_Spell.GetSpellName(id), unit)
            elseif type(id) == "string" then Fire(id, unit) end
        end)
    end
    -- Gegenstand aus der Tasche benutzen (Rechtsklick)
    if C_Container and C_Container.UseContainerItem then
        pcall(hooksecurefunc, C_Container, "UseContainerItem", function(bag, slot, unit)
            local okI, id = pcall(C_Container.GetContainerItemID, bag, slot)
            if okI and id and not issecret(id) then
                local okN, n = pcall(C_Item.GetItemNameByID, id)
                if okN then Fire(n, unit) end
            end
        end)
    end
    if UseItemByName then
        hooksecurefunc("UseItemByName", function(item, unit)
            local n = item
            if type(item) == "number" or (type(item) == "string" and item:match("^item:")) then
                local okN, nn = pcall(C_Item.GetItemNameByID, item)
                n = okN and nn or nil
            end
            Fire(n, unit)
        end)
    end
end

-- Welcher Eintrag gehoert zu einer Zauber-ID? (Gegenstaende ueber ihren Benutzen-Zauber)
local function EntryForSpell(spellID)
    local a = A()
    if not a then return nil end
    local sname = BaseName(C_Spell.GetSpellName(spellID))
    if sname and a.list[sname] and a.list[sname].kind == "spell" then return sname end
    for n, e in pairs(a.list) do
        if e.kind == "item" then
            local ok, _, sid = pcall(C_Item.GetItemSpell, e.id)
            if ok and sid == spellID then return n end
        end
    end
end

-- Auffangnetz fuer Wege ohne Haken (z. B. Taschen-Addons): das Spiel meldet jeden Zauberbeginn mit Ziel
local catcher = CreateFrame("Frame", "LeinhealnAnnounceKeys", UIParent)
catcher:SetScript("OnKeyDown", function() Flush() end)

local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_LOGIN")
ev:RegisterEvent("UNIT_SPELLCAST_SENT")
ev:SetScript("OnEvent", function(_, event, unit, tname, _, spellID)
    if event == "PLAYER_LOGIN" then
        Hook()
        catcher:EnableKeyboard(true)
        catcher:SetPropagateKeyboardInput(true)
        if WorldFrame then WorldFrame:HookScript("OnMouseDown", Flush) end
        return
    end
    if unit ~= "player" or not spellID or issecret(spellID) then return end
    local name = EntryForSpell(spellID)
    if not name then return end
    if issecret(tname) or tname == "" then tname = nil end
    Fire(name, nil, false, tname or UnitName("player"), true)
end)
