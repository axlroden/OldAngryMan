-------------------------------------------------------------------------------
--  Old Angry Man - core
--  Restyles the default Blizzard Personal Resource Display rage or energy bar:
--    * flat bar with the rage / energy number centered
--    * colored by % (three zones, thresholds and colors configurable)
--    * thin main-hand swing timer above it, time remaining on the right,
--      and an off-hand one above that while you dual wield
--
--  Our bars sit exactly over PersonalResourceDisplayFrame.PowerBar (same size
--  and position, set in Edit Mode) and are parented to the display, so they
--  show and hide with it. Dragging the bar in Edit Mode gives it a spot of its
--  own (EditMode.lua). Blizzard's power bar is faded out only while it
--  shows rage or energy; mana looks normal.
--
--  Power can be "secret" on this client, so the bar value and number are passed
--  straight to the widgets (allowed for secrets) and the color comes from a
--  ColorCurve evaluated C-side by UnitPowerPercent.
--
--  Settings: Options > AddOns > Old Angry Man, or /angryman.
-------------------------------------------------------------------------------
local ADDON, ns = ...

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
    -- Position: on the display's power bar unless dragged in Edit Mode. Then
    -- posX / posY (center offset from the screen center) and width / height,
    -- all in UIParent units.
    detached = false,
    posX = 0,
    posY = -150,
}

local SWING_GAP = 2
local RAGE = (Enum and Enum.PowerType and Enum.PowerType.Rage) or 1
local ENERGY = (Enum and Enum.PowerType and Enum.PowerType.Energy) or 3
local SWING = Enum and Enum.PlayerSwingType
local MAIN_HAND = (SWING and SWING.MainHand) or 0
local OFF_HAND = (SWING and SWING.OffHand) or 1
-- Used when the power type reads secret: what the class shows by default.
local CLASS_POWER = { WARRIOR = RAGE, ROGUE = ENERGY }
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

function ns.FontPath(name)
    for _, f in ipairs(ns.GetFonts()) do
        if f[1] == name then return f[2] end
    end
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
local prd, blizzBar          -- PersonalResourceDisplayFrame and its PowerBar
local holder, powerBox, powerBar, powerText
local swings = {}            -- [swing type] = { box, bar, text, endT, dur }
local hasOffhand = false     -- last plain answer: an off-hand weapon that swings
local lastReason = "not set up yet"

-- Rage or Energy while the display shows one of them, else nil.
local function ShownPower()
    local p = prd and prd.powerType
    if p == nil or issecret(p) then p = UnitPowerType("player") end
    if p ~= nil and not issecret(p) then
        if p == RAGE or p == ENERGY then return p end
        return nil
    end
    return CLASS_POWER[select(2, UnitClass("player"))]
end

-- The Personal Resource Display's own on/off setting (per character).
local function PRDEnabled()
    local v = GetCVar and GetCVar("nameplateShowSelf")
    return v == nil or v ~= "0"
end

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
    local hide = power == ENERGY and not ns.db.showComboPoints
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
    if not ns.db.showHealth then
        hb:SetAlpha(0)
        healthHidden = true
    elseif healthHidden then
        hb:SetAlpha(1)
        healthHidden = false
    end
end

---------------------------------- rage / energy ------------------------------
local function UpdatePower()
    if not holder then return end
    local power = ShownPower()
    ApplyComboPoints(power)
    holder:SetShown(power ~= nil and blizzBar:IsShown())
    -- Fade Blizzard's own bar only while ours replaces it.
    blizzBar:SetAlpha(power and 0 or 1)
    if not power then lastReason = "not showing rage or energy"; return end
    local name = power == RAGE and "rage" or "energy"

    local cur, max = UnitPower("player", power), UnitPowerMax("player", power)
    powerBar:SetMinMaxValues(0, max)
    powerBar:SetValue(cur)
    powerText:SetFormattedText("%d", cur)

    local tex = powerBar:GetStatusBarTexture()
    local c = GetCurve()
    if c and UnitPowerPercent then
        local ok, col = pcall(UnitPowerPercent, "player", power, false, c)
        if ok and col and col.GetRGBA then
            tex:SetVertexColor(col:GetRGBA())
            lastReason = name .. " colored via curve"
            return
        end
        lastReason = "curve call failed: " .. tostring(col)
    end
    if not issecret(cur) and not issecret(max) and max and max > 0 then
        local col = ns.ColorFor(cur / max)
        tex:SetVertexColor(col[1], col[2], col[3], 1)
        lastReason = name .. " colored via plain math"
    end
end

------------------------------------ swing ------------------------------------
local function StopSwing(s)
    s.endT, s.dur = nil, nil
    s.bar:SetValue(0)
    s.text:SetText("")
    s.bar:SetScript("OnUpdate", nil)
end

local function SwingOnUpdate(bar)
    local s = bar.swing
    local remaining = s.endT - GetTime()
    if remaining <= 0 then StopSwing(s); return end
    s.bar:SetValue((s.dur - remaining) / s.dur)
    s.text:SetFormattedText("%.1f", remaining)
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
-- plain answer stands, and an off-hand swing proves it too.
local function ReadOffhand()
    local _, oh = UnitAttackSpeed("player")
    if issecret(oh) then return end
    hasOffhand = type(oh) == "number" and oh > 0
end

local function LayoutSwings()
    local mh, oh = swings[MAIN_HAND], swings[OFF_HAND]
    if not mh then return end
    local db = ns.db
    mh.box:SetShown(db.showSwing)
    local ohOn = db.showSwing and db.showOffhand and hasOffhand
    oh.box:SetShown(ohOn)
    if not ohOn and oh.endT then StopSwing(oh) end
    if ns.RefreshMover then ns.RefreshMover() end
end

-- Blizzard's own swing bars (Blizzard_SwingTimer); only the ones that exist.
local BLIZZ_SWING = { "SwingTimerMainHandFrame", "SwingTimerOffHandFrame" }
local function ApplyBlizzardSwing()
    for _, name in ipairs(BLIZZ_SWING) do
        local f = _G[name]
        if f then f:SetAlpha(ns.db.hideBlizzardSwing and 0 or 1) end
    end
end

------------------------------------ build ------------------------------------
local function MakeSwing(anchor, swingType)
    local box, bar = ns.MakeBox(holder)
    box:SetPoint("BOTTOMLEFT", anchor, "TOPLEFT", 0, SWING_GAP)
    box:SetPoint("BOTTOMRIGHT", anchor, "TOPRIGHT", 0, SWING_GAP)
    local text = bar:CreateFontString(nil, "OVERLAY")
    text:SetPoint("RIGHT", bar, "RIGHT", -1, 0)
    local s = { box = box, bar = bar, text = text }
    bar.swing = s
    swings[swingType] = s
    return s
end

local function Build()
    if holder then return true end
    prd = _G.PersonalResourceDisplayFrame
    blizzBar = prd and prd.PowerBar
    if not blizzBar then lastReason = "PersonalResourceDisplayFrame.PowerBar not found"; return false end

    holder = CreateFrame("Frame", "OldAngryManBarFrame", prd)
    holder:SetAllPoints(blizzBar)
    holder:SetFrameLevel(blizzBar:GetFrameLevel() + 5)
    ns.frames = { holder = holder, blizzBar = blizzBar, swings = swings, prd = prd }

    powerBox, powerBar = ns.MakeBox(holder)
    powerBox:SetAllPoints(holder)
    powerText = powerBar:CreateFontString(nil, "OVERLAY")
    powerText:SetPoint("CENTER", powerBar, "CENTER", 0, 0)

    -- Main hand right above the bar, off hand above that.
    local mh = MakeSwing(powerBox, MAIN_HAND)
    MakeSwing(mh.box, OFF_HAND)
    ReadOffhand()

    -- Keep in step with Blizzard: its power updates, power-type changes and
    -- the power bar being shown/hidden (Edit Mode "Hide Power").
    if prd.UpdatePower then hooksecurefunc(prd, "UpdatePower", UpdatePower) end
    if prd.UpdatePowerBar then hooksecurefunc(prd, "UpdatePowerBar", UpdatePower) end
    blizzBar:HookScript("OnShow", UpdatePower)
    blizzBar:HookScript("OnHide", UpdatePower)
    if ns.HookEditMode then ns.HookEditMode() end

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
            s.box:SetHeight(db.swingHeight)
            local sc = swingType == OFF_HAND and db.offhandColor or db.swingColor
            s.bar:GetStatusBarTexture():SetVertexColor(sc[1], sc[2], sc[3], 1)
        end
        ApplyHealth()
        if ns.ApplyPosition then ns.ApplyPosition() end
        LayoutSwings()
        UpdatePower()
    end
    ApplyBlizzardSwing()
    if ns.RefreshPreview then ns.RefreshPreview() end
end

function ns.PrintStatus()
    Build()
    ReadOffhand()
    LayoutSwings()
    UpdatePower()
    local tag = "|cffd9381eOld Angry Man|r"
    local pt = prd and prd.powerType
    local ut = UnitPowerType("player")
    print(tag, "attached:", tostring(holder ~= nil),
        "| shown:", tostring(holder and holder:IsVisible()),
        "| prd.powerType:", issecret(pt) and "secret" or tostring(pt),
        "| UnitPowerType:", issecret(ut) and "secret" or tostring(ut))
    local blizz = {}
    for _, name in ipairs(BLIZZ_SWING) do
        if _G[name] then blizz[#blizz + 1] = name end
    end
    print(tag, "Personal Resource Display:", PRDEnabled() and "on" or "OFF (Options > Combat)",
        "| display shown:", tostring(prd and prd:IsShown()),
        "| position:", ns.PositionStatus and ns.PositionStatus() or "?")
    print(tag, lastReason, "| off hand weapon:", tostring(hasOffhand),
        "| Blizzard swing bars found:", #blizz > 0 and table.concat(blizz, ", ") or "none")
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
        if issecret(a1) or issecret(a2) or not ns.db.showSwing then return end
        if a2 == OFF_HAND then
            if not ns.db.showOffhand then return end
            if not hasOffhand then hasOffhand = true; LayoutSwings() end
        end
        StartSwing(swings[a2], a1)
        return
    end
    if event == "PLAYER_EQUIPMENT_CHANGED" or event == "UNIT_ATTACK_SPEED" then
        ReadOffhand()
        LayoutSwings()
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
                .. (holder and "attached to the Personal Resource Display" or "Personal Resource Display NOT found")
                .. ". /angryman for settings.")
            -- The bar lives on the display: with it switched off nothing shows.
            -- The setting is per character, so a new character can start with it off.
            if holder and ShownPower() and not PRDEnabled() then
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
