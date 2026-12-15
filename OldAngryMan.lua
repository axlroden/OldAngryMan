-------------------------------------------------------------------------------
--  Old Angry Man - core
--  Restyles the default Blizzard Personal Resource Display rage or energy bar:
--    * flat bar with the rage / energy number centered
--    * colored by % (three zones, thresholds and colors configurable)
--    * thin main-hand swing timer above it, time remaining on the right,
--      and an off-hand one above that while you dual wield
--
--  Our bars sit exactly over a power bar we take the spot and size from (the
--  "base"), and show and hide with it:
--    * EllesmereUI Resource Bars' power bar (ERB_PrimaryBar) while that addon
--      is loaded with its power bar turned on, so the display isn't needed;
--    * else PersonalResourceDisplayFrame.PowerBar (spot and size set in Edit
--      Mode), parented to the display.
--  The base is faded out only while we show rage or energy; mana looks
--  normal. On the display, dragging the bar in Edit Mode gives it a spot of
--  its own, and the swing timers can have one of their own too (EditMode.lua).
--
--  On EllesmereUI that one toggle is all: we only color its power bar (and
--  put the totem icons above it, Totems.lua).
--  Ellesmere places and sizes it (its own unlock mode) and has its own swing
--  timer, so ours stay hidden, Blizzard's swing bars and the display are left
--  alone, and Edit Mode shows no box.
--
--  Power can be "secret" on this client, so the bar value and number are passed
--  straight to the widgets (allowed for secrets) and the color comes from a
--  ColorCurve evaluated C-side by UnitPowerPercent.
--
--  Settings: Options > AddOns > Old Angry Man, or /angryman.
-------------------------------------------------------------------------------
local ADDON, ns = ...

-- Locals instead of globals: these are called on every power event, haste
-- change or swing frame.
local GetTime, UnitPower, UnitPowerMax, UnitPowerType = GetTime, UnitPower, UnitPowerMax, UnitPowerType
local UnitPowerPercent, UnitAttackSpeed = UnitPowerPercent, UnitAttackSpeed
local pcall, floor = pcall, math.floor

ns.DEFAULTS = {
    highPct = 65,
    midPct  = 40,
    highColor = { 0.18, 0.60, 0.22 },
    midColor  = { 0.15, 0.45, 1.00 },
    lowColor  = { 0.90, 0.10, 0.10 },
    textColor = { 1, 1, 1 },
    font      = "DorisPP",
    rageFontSize  = 15,
    swingFontSize = 10,
    outline   = "OUTLINE",        -- "", "OUTLINE", "THICKOUTLINE"
    showSwing = true,
    swingColor  = { 0.85, 0.10, 0.10 },
    swingHeight = 7,
    showSwingText = true,
    hideBlizzardSwing = true,
    showOffhand = true,
    offhandColor = { 0.95, 0.55, 0.10 },
    showComboPoints = true,       -- Blizzard's combo points on the display (rogue, cat form)
    showHealth = true,            -- Blizzard's health bar on the display
    showTotems = true,            -- the totem buffs on you, above the bar (Totems.lua)
    totemSize = 20,
    totemGap  = 4,
    -- Position: on the display's power bar unless dragged in Edit Mode. Then
    -- posX / posY (center offset from the screen center) and width / height,
    -- all in UIParent units.
    detached = false,
    posX = 0,
    posY = -150,
    -- Swing timers: above the bar, or (swingDetached) a spot of their own:
    -- swingX / swingY = bottom-center offset from the screen center, swingWidth,
    -- UIParent units.
    swingDetached = false,
    swingX = 0,
    swingY = -110,
    useEllesmere = true,          -- color EllesmereUI's power bar when it's on (and nothing else)
}

local SWING_GAP = 2
local RAGE = (Enum and Enum.PowerType and Enum.PowerType.Rage) or 1
local ENERGY = (Enum and Enum.PowerType and Enum.PowerType.Energy) or 3
local SWING = Enum and Enum.PlayerSwingType
local MAIN_HAND = (SWING and SWING.MainHand) or 0
local OFF_HAND = (SWING and SWING.OffHand) or 1
-- Used when the power type reads secret: what the class shows by default.
local CLASS_POWER = { WARRIOR = RAGE, ROGUE = ENERGY }
local REASON_CURVE = { [RAGE] = "rage colored via curve", [ENERGY] = "energy colored via curve" }
local REASON_MATH = { [RAGE] = "rage colored via plain math", [ENERGY] = "energy colored via plain math" }
local issecret = issecretvalue or function() return false end
local FLAT = "Interface\\Buttons\\WHITE8x8"
ns.FLAT = FLAT

------------------------------------ fonts ------------------------------------
local BUILTIN_FONTS = {
    { "DorisPP",        "Interface\\AddOns\\" .. ADDON .. "\\DorisPP.ttf" },
    { "Friz Quadrata",  "Fonts\\FRIZQT__.TTF" },
    { "Arial Narrow",   "Fonts\\ARIALN.TTF" },
    { "Skurri",         "Fonts\\SKURRI.TTF" },
    { "Morpheus",       "Fonts\\MORPHEUS.TTF" },
}

-- Ordered list of { name, path }: built-ins, then any LibSharedMedia fonts.
function ns.GetFonts()
    local list, seen = {}, {}
    for _, f in ipairs(BUILTIN_FONTS) do
        list[#list + 1] = f
        seen[f[1]] = true
    end
    local LSM = LibStub and LibStub("LibSharedMedia-3.0", true)
    if LSM then
        local names = LSM:List("font")
        for _, name in ipairs(names) do
            if not seen[name] then
                list[#list + 1] = { name, LSM:Fetch("font", name) }
                seen[name] = true
            end
        end
    end
    return list
end

-- Same answer as looking the name up in GetFonts, without building the list
-- (this runs on every settings change, slider drags included).
function ns.FontPath(name)
    for _, f in ipairs(BUILTIN_FONTS) do
        if f[1] == name then return f[2] end
    end
    local LSM = LibStub and LibStub("LibSharedMedia-3.0", true)
    if LSM and LSM:IsValid("font", name) then return LSM:Fetch("font", name) end
    return BUILTIN_FONTS[1][2]
end

------------------------------------- db --------------------------------------
local function CopyDefault(v)
    if type(v) == "table" then return { v[1], v[2], v[3] } end
    return v
end

-- The saved variable keeps its old name from when the folder was called
-- OldAngryManRageBar: with an old copy still installed, both share it, so its
-- settings carry over (see OldCopy).
local function InitDB()
    OldAngryManRageBarDB = OldAngryManRageBarDB or {}
    for k, v in pairs(ns.DEFAULTS) do
        if OldAngryManRageBarDB[k] == nil then OldAngryManRageBarDB[k] = CopyDefault(v) end
    end
    ns.db = OldAngryManRageBarDB
end

function ns.ResetDB()
    for k in pairs(OldAngryManRageBarDB) do OldAngryManRageBarDB[k] = nil end
    InitDB()
    ns.ApplyAll()
end

-- Plain-Lua zone color for a 0..1 fraction (preview, non-secret fallback).
function ns.ColorFor(frac)
    local db = ns.db
    if frac >= db.highPct / 100 then return db.highColor end
    if frac >= db.midPct / 100 then return db.midColor end
    return db.lowColor
end

------------------------------- color curve -----------------------------------
local curve, curveDirty = nil, true
local function GetCurve()
    if not curveDirty then return curve end
    curveDirty = false
    curve = nil
    if not (C_CurveUtil and C_CurveUtil.CreateColorCurve and CreateColor) then return nil end
    local db = ns.db
    local hi, mid = db.highPct / 100, db.midPct / 100
    local EPS = 0.0001
    local c = C_CurveUtil.CreateColorCurve()
    local function pt(x, col) c:AddPoint(x, CreateColor(col[1], col[2], col[3], 1)) end
    pt(0.0, db.lowColor)
    if mid > EPS then pt(mid - EPS, db.lowColor) end
    pt(mid, db.midColor)
    if hi - EPS > mid then pt(hi - EPS, db.midColor) end
    pt(hi, db.highColor)
    if hi < 1 then pt(1.0, db.highColor) end
    curve = c
    return c
end

------------------------------------ state ------------------------------------
local prd                    -- PersonalResourceDisplayFrame (may be absent)
local base, baseKind         -- the bar we sit on; "prd" or "ellesmere"
local holder, powerBox, powerBar, powerText
local swingHolder            -- holds the swing bars: above the bar or on its own
local powerTex               -- powerBar's status bar texture
local swings = {}            -- [swing type] = { box, bar, text, endT, dur, tenths, showText }
local hasOffhand = false     -- last plain answer: an off-hand weapon that swings
local lastReason = "not set up yet"

-- Rage or Energy while the display shows one of them, else nil.
local classPower             -- CLASS_POWER for the player's class, false if none
local function ShownPower()
    local p = prd and prd.powerType
    if p == nil or issecret(p) then p = UnitPowerType("player") end
    if p ~= nil and not issecret(p) then
        if p == RAGE or p == ENERGY then return p end
        return nil
    end
    if classPower == nil then classPower = CLASS_POWER[select(2, UnitClass("player"))] or false end
    return classPower or nil
end

-- The Personal Resource Display's own on/off setting (per character).
local function PRDEnabled()
    local v = GetCVar and GetCVar("nameplateShowSelf")
    return v == nil or v ~= "0"
end

------------------------------------ base -------------------------------------
-- EllesmereUI Resource Bars' power bar, while that addon has it turned on.
-- It always exists once built (at zero alpha when off or spec-disabled), so
-- its own setting is what tells "on" apart.
local function EllesmereBar()
    local bar, cfgFn = _G.ERB_PrimaryBar, _G._ERB_ResolvePowerCfg
    if not (bar and type(cfgFn) == "function") then return nil end
    local ok, cfg = pcall(cfgFn)
    if not ok or type(cfg) ~= "table" or cfg.enabled == false then return nil end
    return bar
end

local function ChooseBase()
    local eb = ns.db.useEllesmere and EllesmereBar()
    if eb then return eb, "ellesmere" end
    prd = prd or _G.PersonalResourceDisplayFrame
    if prd and prd.PowerBar then return prd.PowerBar, "prd" end
end

-- Fading the base while ours shows. Blizzard's bar: just its alpha. Ellesmere
-- sets its bar's alpha itself (visibility options, spec disabled, hidden
-- while a class resource shows): we keep the alpha it asks for on our bar and
-- hold its own at 0 while ours replaces it.
local faded = {}             -- [base] = true while we hold it at 0
local wanted = {}            -- [Ellesmere bar] = the alpha Ellesmere asked for
local settingAlpha = false
local alphaHooked = {}

local function SetBaseAlpha(b, a)
    settingAlpha = true
    b:SetAlpha(a)
    settingAlpha = false
end

local function HookEllesmere(b)
    if alphaHooked[b] then return end
    alphaHooked[b] = true
    wanted[b] = b:GetAlpha()
    hooksecurefunc(b, "SetAlpha", function(self, a)
        if settingAlpha then return end
        wanted[self] = a
        if base == self and holder then holder:SetAlpha(a) end
        if faded[self] then SetBaseAlpha(self, 0) end
    end)
end

local function Fade(b, on)
    if not b or (faded[b] or false) == on then return end
    faded[b] = on or nil
    if wanted[b] ~= nil then
        SetBaseAlpha(b, on and 0 or wanted[b])
    else
        b:SetAlpha(on and 0 or 1)
    end
end

local UpdatePower, Build
-- Power updates come in bursts: on one UNIT_POWER_FREQUENT our own event and
-- the display's UpdatePower (hooked) both fire, its UpdatePowerBar calls
-- UpdatePower again, and its spellcast start / stop / fail events call it too.
-- Each of those only queues a redraw; the next OnUpdate does it once for all.
local redraw = CreateFrame("Frame")
redraw:Hide()
redraw:SetScript("OnUpdate", function(self)
    self:Hide()
    Build()
    UpdatePower()
end)
local function QueueUpdate() redraw:Show() end

local shownHooked = {}
-- Pick the base again (Ellesmere's power bar turned on / off, addon loaded
-- late) and move onto it. Cheap when nothing changed.
local function Rebase()
    if not holder then return end
    local b, kind = ChooseBase()
    if b == base then return end
    Fade(base, false)
    base, baseKind = b, kind
    ns.frames.base, ns.frames.baseKind, ns.frames.prd = b, kind, prd
    if not b then holder:Hide(); return end
    if kind == "ellesmere" then HookEllesmere(b) end
    if not shownHooked[b] then
        shownHooked[b] = true
        b:HookScript("OnShow", function() if UpdatePower then UpdatePower() end end)
        b:HookScript("OnHide", function() if UpdatePower then UpdatePower() end end)
    end
    -- On the display we're its child (show / hide with it); on Ellesmere we
    -- join its bar's parent, as the bar itself gets faded.
    holder:SetParent(kind == "prd" and prd or b:GetParent() or UIParent)
    holder:SetFrameStrata(b:GetFrameStrata())
    holder:SetFrameLevel(b:GetFrameLevel() + 5)
    holder:SetAlpha(kind == "ellesmere" and (wanted[b] or 1) or 1)
    if ns.OnBaseChanged then ns.OnBaseChanged() end
end

function ns.BaseName()
    if baseKind == "ellesmere" then return "EllesmereUI's power bar" end
    return "the Personal Resource Display"
end

-- On EllesmereUI's bar we only color it; everything else is Ellesmere's.
function ns.OnEllesmere() return baseKind == "ellesmere" end

function ns.MakeBox(parent)
    local f = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    f:SetBackdrop({ bgFile = FLAT, edgeFile = FLAT, edgeSize = 1 })
    f:SetBackdropColor(0, 0, 0, 0.6)
    f:SetBackdropBorderColor(0, 0, 0, 1)
    local bar = CreateFrame("StatusBar", nil, f)
    bar:SetPoint("TOPLEFT", 1, -1)
    bar:SetPoint("BOTTOMRIGHT", -1, 1)
    bar:SetStatusBarTexture(FLAT)
    bar:SetMinMaxValues(0, 1)
    bar:SetValue(0)
    return f, bar
end

-- Combo points sit in the display's class resource slot. Faded only while it
-- shows energy (rogue, cat form), so other classes' resources there are left
-- alone; put back as soon as that stops or the option is turned on again.
local comboHidden = false
local function ApplyComboPoints(power)
    local cf = prd and prd.ClassFrameContainer
    if not cf then return end
    local hide = power == ENERGY and not ns.db.showComboPoints and baseKind ~= "ellesmere"
    if hide then
        cf:SetAlpha(0)
        comboHidden = true
    elseif comboHidden then
        cf:SetAlpha(1)
        comboHidden = false
    end
end

-- The display's health bar: faded out when turned off (any class).
local healthHidden = false
local function ApplyHealth()
    local hb = prd and prd.HealthBarsContainer
    if not hb then return end
    if not ns.db.showHealth and baseKind ~= "ellesmere" then
        hb:SetAlpha(0)
        healthHidden = true
    elseif healthHidden then
        hb:SetAlpha(1)
        healthHidden = false
    end
end

---------------------------------- rage / energy ------------------------------
function UpdatePower()
    if not holder then return end
    Rebase()
    local power = ShownPower()
    ApplyComboPoints(power)
    if not base then holder:Hide(); lastReason = "no power bar to sit on"; return end
    holder:SetShown(power ~= nil and base:IsShown())
    -- Fade the base only while ours replaces it.
    Fade(base, power ~= nil)
    if not power then lastReason = "not showing rage or energy"; return end

    local cur, max = UnitPower("player", power), UnitPowerMax("player", power)
    powerBar:SetMinMaxValues(0, max)
    powerBar:SetValue(cur)
    powerText:SetFormattedText("%d", cur)

    local c = GetCurve()
    if c and UnitPowerPercent then
        local ok, col = pcall(UnitPowerPercent, "player", power, false, c)
        if ok and col and col.GetRGBA then
            powerTex:SetVertexColor(col:GetRGBA())
            lastReason = REASON_CURVE[power]
            return
        end
        lastReason = "curve call failed: " .. tostring(col)
    end
    if not issecret(cur) and not issecret(max) and max and max > 0 then
        local col = ns.ColorFor(cur / max)
        powerTex:SetVertexColor(col[1], col[2], col[3], 1)
        lastReason = REASON_MATH[power]
    end
end

------------------------------------ swing ------------------------------------
local function StopSwing(s)
    s.endT, s.dur, s.tenths = nil, nil, nil
    s.bar:SetValue(0)
    s.text:SetText("")
    s.bar:SetScript("OnUpdate", nil)
end

-- Every frame while a swing runs: the bar moves every frame, the time left is
-- only rewritten when the tenth of a second it shows changes (and not while
-- it's hidden). s.tenths is what the text shows now; nil makes the next frame
-- write it.
local function SwingOnUpdate(bar)
    local s = bar.swing
    local remaining = s.endT - GetTime()
    if remaining <= 0 then StopSwing(s); return end
    bar:SetValue((s.dur - remaining) / s.dur)
    if s.showText then
        local tenths = floor(remaining * 10 + 0.5)
        if tenths ~= s.tenths then
            s.tenths = tenths
            s.text:SetFormattedText("%.1f", tenths / 10)
        end
    end
end

local function StartSwing(s, duration)
    if not s or issecret(duration) or type(duration) ~= "number" or duration <= 0 then return end
    s.dur = duration
    s.endT = GetTime() + duration
    s.bar:SetValue(0)
    s.bar:SetScript("OnUpdate", SwingOnUpdate)
end

-- An off hand swings while UnitAttackSpeed gives it a speed (a shield or a
-- two-hander gives none). The speed can read secret in combat; then the last
-- plain answer stands, and an off-hand swing proves it too. True when the
-- answer changed.
local function ReadOffhand()
    local _, oh = UnitAttackSpeed("player")
    if issecret(oh) then return false end
    local had = hasOffhand
    hasOffhand = type(oh) == "number" and oh > 0
    return hasOffhand ~= had
end

local function LayoutSwings()
    local mh, oh = swings[MAIN_HAND], swings[OFF_HAND]
    if not mh then return end
    local db = ns.db
    local on = db.showSwing and baseKind ~= "ellesmere"
    mh.box:SetShown(on)
    if not on and mh.endT then StopSwing(mh) end
    local ohOn = on and db.showOffhand and hasOffhand
    oh.box:SetShown(ohOn)
    if not ohOn and oh.endT then StopSwing(oh) end
    -- Main hand at the bottom, off hand above it: the holder grows upward.
    swingHolder:SetHeight(db.swingHeight + (ohOn and (SWING_GAP + db.swingHeight) or 0))
    if ns.PlaceTotems then ns.PlaceTotems() end
    if ns.RefreshMover then ns.RefreshMover() end
end

-- Blizzard's own swing bars (Blizzard_SwingTimer); only the ones that exist.
-- Faded while ours replace them, so not on EllesmereUI; put back only if we
-- faded them.
local BLIZZ_SWING = { "SwingTimerMainHandFrame", "SwingTimerOffHandFrame" }
local blizzHidden = {}
local function ApplyBlizzardSwing()
    local hide = ns.db.hideBlizzardSwing and baseKind ~= "ellesmere"
    for _, name in ipairs(BLIZZ_SWING) do
        local f = _G[name]
        if f then
            if hide then
                f:SetAlpha(0)
                blizzHidden[f] = true
            elseif blizzHidden[f] then
                f:SetAlpha(1)
                blizzHidden[f] = nil
            end
        end
    end
end

-- The base switched (EllesmereUI's power bar turned on / off, addon loaded
-- late): spot, swing timers, Blizzard's swing bars and the display's parts
-- all depend on which one it is.
function ns.OnBaseChanged()
    if ns.ApplyPosition then ns.ApplyPosition() end
    ApplyHealth()
    LayoutSwings()
    ApplyBlizzardSwing()
    if ns.RefreshOptions then ns.RefreshOptions() end
end

------------------------------------ build ------------------------------------
local function MakeSwing(anchor, swingType)
    local box, bar = ns.MakeBox(swingHolder)
    if anchor then
        box:SetPoint("BOTTOMLEFT", anchor, "TOPLEFT", 0, SWING_GAP)
        box:SetPoint("BOTTOMRIGHT", anchor, "TOPRIGHT", 0, SWING_GAP)
    else
        box:SetPoint("BOTTOMLEFT", swingHolder, "BOTTOMLEFT", 0, 0)
        box:SetPoint("BOTTOMRIGHT", swingHolder, "BOTTOMRIGHT", 0, 0)
    end
    local text = bar:CreateFontString(nil, "OVERLAY")
    text:SetPoint("RIGHT", bar, "RIGHT", -1, 0)
    local s = { box = box, bar = bar, text = text }
    bar.swing = s
    swings[swingType] = s
    return s
end

-- Keep in step with Blizzard's display when it's there: its power updates and
-- power-type changes, as queued redraws. (Its bar being shown / hidden is
-- hooked in Rebase.)
local displayHooked = false
local function HookDisplay()
    prd = prd or _G.PersonalResourceDisplayFrame
    if displayHooked or not prd then return end
    displayHooked = true
    if prd.UpdatePower then hooksecurefunc(prd, "UpdatePower", QueueUpdate) end
    if prd.UpdatePowerBar then hooksecurefunc(prd, "UpdatePowerBar", QueueUpdate) end
end

function Build()
    if holder then
        HookDisplay()
        return true
    end
    if not ChooseBase() then lastReason = "no power bar found (Personal Resource Display or EllesmereUI)"; return false end

    holder = CreateFrame("Frame", "OldAngryManBarFrame", UIParent)
    ns.frames = { holder = holder, swings = swings }

    powerBox, powerBar = ns.MakeBox(holder)
    powerBox:SetAllPoints(holder)
    powerTex = powerBar:GetStatusBarTexture()
    powerText = powerBar:CreateFontString(nil, "OVERLAY")
    powerText:SetPoint("CENTER", powerBar, "CENTER", 0, 0)

    -- Swing bars: main hand at the bottom of their holder, off hand above it.
    -- The holder sits right above the bar unless moved on its own; it's our
    -- bar's child either way, so it shows and hides with it.
    swingHolder = CreateFrame("Frame", "OldAngryManSwingFrame", holder)
    ns.frames.swingHolder, ns.frames.powerBox = swingHolder, powerBox
    local mh = MakeSwing(nil, MAIN_HAND)
    MakeSwing(mh.box, OFF_HAND)
    ReadOffhand()

    HookDisplay()
    if ns.HookEditMode then ns.HookEditMode() end

    Rebase()
    ns.ApplyAll()
    return true
end

-- Re-apply every setting (called on load and on every options change).
function ns.ApplyAll()
    curveDirty = true
    local db = ns.db
    if holder then
        local font, outline = ns.FontPath(db.font), db.outline or ""
        local tc = db.textColor
        powerText:SetFont(font, db.rageFontSize, outline)
        powerText:SetTextColor(tc[1], tc[2], tc[3])
        for swingType, s in pairs(swings) do
            s.text:SetFont(font, db.swingFontSize, outline)
            s.text:SetTextColor(tc[1], tc[2], tc[3])
            s.text:SetShown(db.showSwingText)
            s.showText = db.showSwingText
            s.box:SetHeight(db.swingHeight)
            local sc = swingType == OFF_HAND and db.offhandColor or db.swingColor
            s.bar:GetStatusBarTexture():SetVertexColor(sc[1], sc[2], sc[3], 1)
        end
        ApplyHealth()
        if ns.ApplyPosition then ns.ApplyPosition() end
        LayoutSwings()
        if ns.ApplyTotems then ns.ApplyTotems() end
        UpdatePower()
    end
    ApplyBlizzardSwing()
    if ns.RefreshPreview then ns.RefreshPreview() end
    if ns.RefreshOptions then ns.RefreshOptions() end
end

function ns.PrintStatus()
    Build()
    ReadOffhand()
    LayoutSwings()
    UpdatePower()
    local tag = "|cffd9381eOld Angry Man|r"
    local pt = prd and prd.powerType
    local ut = UnitPowerType("player")
    print(tag, "attached:", tostring(holder ~= nil) .. (base and (" to " .. ns.BaseName()) or ""),
        "| shown:", tostring(holder and holder:IsVisible()),
        "| prd.powerType:", issecret(pt) and "secret" or tostring(pt),
        "| UnitPowerType:", issecret(ut) and "secret" or tostring(ut))
    local blizz = {}
    for _, name in ipairs(BLIZZ_SWING) do
        if _G[name] then blizz[#blizz + 1] = name end
    end
    print(tag, "Personal Resource Display:", PRDEnabled() and "on" or "OFF (Options > Combat)",
        "| display shown:", tostring(prd and prd:IsShown()),
        "| EllesmereUI power bar:", EllesmereBar() and "on" or "off / not loaded",
        "| position:", ns.PositionStatus and ns.PositionStatus() or "?")
    print(tag, lastReason, "| off hand weapon:", tostring(hasOffhand),
        "| Blizzard swing bars found:", #blizz > 0 and table.concat(blizz, ", ") or "none",
        "| totems on you:", ns.TotemStatus and ns.TotemStatus() or "?")
end

------------------------------------ old copy ---------------------------------
-- Until 4.2.0 the folder was OldAngryManRageBar. A copy of it left next to this
-- one would draw a second bar: take its settings (the saved variable is shared,
-- so they're already loaded) and switch it off for the next login.
local OLD_FOLDER = "OldAngryManRageBar"
local function OldCopy()
    local A = C_AddOns
    if not (A and A.IsAddOnLoaded and A.IsAddOnLoaded(OLD_FOLDER)) then return end
    if type(OldAngryManRageBarDB) == "table" and OldAngryManRageBarDB ~= ns.db then
        InitDB()
        ns.ApplyAll()
    end
    if A.DisableAddOn then A.DisableAddOn(OLD_FOLDER) end
    print("|cffd9381eOld Angry Man|r found the old " .. OLD_FOLDER .. " folder too and switched it off."
        .. " Your settings were kept. /reload, then delete Interface\\AddOns\\" .. OLD_FOLDER .. ".")
end

------------------------------------ events -----------------------------------
local announced = false
local ev = CreateFrame("Frame")
ev:RegisterEvent("ADDON_LOADED")
ev:RegisterEvent("PLAYER_ENTERING_WORLD")
ev:RegisterEvent("UPDATE_SHAPESHIFT_FORM")
ev:RegisterEvent("PLAYER_SWING")
ev:RegisterEvent("PLAYER_EQUIPMENT_CHANGED")
ev:RegisterUnitEvent("UNIT_ATTACK_SPEED", "player")
ev:RegisterUnitEvent("UNIT_POWER_FREQUENT", "player")
ev:RegisterUnitEvent("UNIT_MAXPOWER", "player")
ev:RegisterUnitEvent("UNIT_DISPLAYPOWER", "player")
ev:SetScript("OnEvent", function(_, event, a1, a2)
    if event == "ADDON_LOADED" then
        if a1 == ADDON then
            InitDB()
            if ns.InitOptions then ns.InitOptions() end
        elseif a1 ~= "Blizzard_PersonalResourceDisplay" then
            if a1 == "Blizzard_SwingTimer" and ns.db then ApplyBlizzardSwing() end
            return
        end
    end
    if not ns.db then return end
    if event == "PLAYER_SWING" then
        -- a1 = swing duration, a2 = swing type (main hand / off hand / ranged)
        if issecret(a1) or issecret(a2) or not ns.db.showSwing or baseKind == "ellesmere" then return end
        if a2 == OFF_HAND then
            if not ns.db.showOffhand then return end
            if not hasOffhand then hasOffhand = true; LayoutSwings() end
        end
        StartSwing(swings[a2], a1)
        return
    end
    -- UNIT_ATTACK_SPEED comes with every haste change; only an off hand
    -- appearing or going changes the layout.
    if event == "PLAYER_EQUIPMENT_CHANGED" or event == "UNIT_ATTACK_SPEED" then
        if ReadOffhand() then LayoutSwings() end
        return
    end
    -- Power, max power, power type and form changes: one queued redraw. Load and
    -- entering the world build at once (the login message below names the base).
    if event ~= "ADDON_LOADED" and event ~= "PLAYER_ENTERING_WORLD" then
        QueueUpdate()
        return
    end
    Build()
    UpdatePower()
    if event == "PLAYER_ENTERING_WORLD" then
        ReadOffhand()
        LayoutSwings()
        ApplyBlizzardSwing()
        if not announced then
            announced = true
            OldCopy()
            print("|cffd9381eOld Angry Man|r loaded - "
                .. (base and ("attached to " .. ns.BaseName()) or "no power bar found to attach to")
                .. ". /angryman for settings.")
            -- The bar lives on the display: with it switched off nothing shows.
            -- The setting is per character, so a new character can start with it off.
            if baseKind == "prd" and ShownPower() and not PRDEnabled() then
                print("|cffd9381eOld Angry Man|r the Personal Resource Display is turned off on this character,"
                    .. " so the bar can't show. Turn it on in Options > Combat > Personal Resource Display.")
            end
        end
    end
end)

SLASH_OLDANGRYMAN1 = "/angryman"
SlashCmdList.OLDANGRYMAN = function(msg)
    msg = (msg or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
    if msg == "status" then
        ns.PrintStatus()
    elseif msg == "reset" then
        ns.ResetDB()
        print("|cffd9381eOld Angry Man|r settings reset to defaults.")
    elseif ns.OpenOptions then
        ns.OpenOptions()
    end
end
