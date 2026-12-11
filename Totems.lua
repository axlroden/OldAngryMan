-------------------------------------------------------------------------------
--  Old Angry Man - totems on you
--  A row of icons above the bar (above the swing timers while those ride on
--  it): the totem buffs you're getting right now, so an icon that goes away
--  means you walked out of range or the totem is gone.
--
--  Forever hides buffs from addon code in combat, so the icons are the game's
--  own aura container, narrowed to the totem buffs' spell ids. The engine
--  shows and hides them; its buttons may only be touched while they're made.
--  The row is the bar's child: it shows, hides and fades with it.
-------------------------------------------------------------------------------
local ADDON, ns = ...

-- What each rank of each totem puts on you (Forever 1.60.1, ForeverDB).
local BUFFS = {
    8076, 8162, 8163, 10441, 25362,             -- Strength of Earth
    8072, 8156, 8157, 10403, 10404, 10405,      -- Stoneskin
    8230, 8250, 10521, 15036,                   -- Flametongue
    8182, 10476, 10477,                         -- Frost Resistance
    5672, 6371, 6372, 10460, 10461,             -- Healing Stream
    5677, 10491, 10493, 10494,                  -- Mana Spring
    16191, 17355, 17360, 1325257,               -- Mana Tide
    8185, 10534, 10535,                         -- Fire Resistance
    8515, 10609, 10612,                         -- Windfury
    8836, 10626, 25360,                         -- Grace of Air
    8178,                                       -- Grounding
    10596, 10598, 10599,                        -- Nature Resistance
    15108, 15109, 15110,                        -- Windwall
}
-- Icons for the settings preview: Strength of Earth, Windfury, Grace of Air.
ns.TOTEM_SAMPLES = { 136023, 136114, 136046 }

local SIZE = 20          -- built at this size; the size setting scales the row
local SPACING = 2
local MAX_ICONS = 8

local row, container
local status = "off"
local pending = false

local function InitButton(button)
    button:SetSize(SIZE, SIZE)
    -- Clicks go through to whatever is behind.
    if button.EnableMouse then pcall(button.EnableMouse, button, false) end
    local bg = button:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints(button)
    bg:SetColorTexture(0, 0, 0, 1)
    local icon = button:CreateTexture(nil, "ARTWORK")
    icon:SetPoint("TOPLEFT", 1, -1)
    icon:SetPoint("BOTTOMRIGHT", -1, 1)
    icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    button:SetIcon(icon)
end

local function MakeContainer()
    if C_AddOns and C_AddOns.IsAddOnLoaded and not C_AddOns.IsAddOnLoaded("Blizzard_AuraContainer") then
        pcall(C_AddOns.LoadAddOn, "Blizzard_AuraContainer")
    end
    local c = CreateFrame("AuraContainer", nil, row, "CustomAuraContainerTemplate")
    c:SetPoint("BOTTOM", row, "BOTTOM")
    c:SetSize(1, 1)      -- the engine sizes it to its icons, which centers them
    local dir, axis = AnchorUtil and AnchorUtil.FlowDirection, AnchorUtil and AnchorUtil.FlowLayoutAxis
    if c.SetFlowLayoutAxis and axis then c:SetFlowLayoutAxis(axis.Horizontal) end
    local grow = c.SetFlowLayoutGrowthDirection or c.SetAuraLayoutGrowthDirection
    if grow and dir then grow(c, dir.Right, dir.Down) end
    local anchor = c.SetFlowLayoutAnchorPoint or c.SetAuraLayoutAnchorPoint
    if anchor then anchor(c, "TOPLEFT") end

    local ids = {}
    for _, id in ipairs(BUFFS) do ids[id] = true end
    local failed
    c:AddAuraGroup("totems", "HELPFUL", {
        maxFrameCount = MAX_ICONS,
        candidateFilters = { includeSpellIDs = ids },
        layout = { elementWidth = SIZE, elementHeight = SIZE, elementSpacing = SPACING, lineSpacing = SPACING },
        initializeFrame = function(button)
            local ok, err = pcall(InitButton, button)
            if not ok then failed = failed or err end
        end,
    })
    if failed then error(failed, 0) end
    c:SetUnit("player")
    if c.UpdateAllAuras then c:UpdateAllAuras() end
    return c
end

-- Made once, the first time the row is on and you're out of combat.
local function Build()
    if container or status == "failed" then return end
    if InCombatLockdown() then pending = true; return end
    pending = false
    local ok, c = pcall(MakeContainer)
    if ok then
        container = c
    else
        status = "failed"
        ns.totemError = tostring(c)
    end
end

-- Right above the bar, or above the swing timers while they sit on the bar.
function ns.PlaceTotems()
    if not row then return end
    local F, db = ns.frames, ns.db
    local swingsOnBar = db.showSwing and not (db.swingDetached and db.swingWidth) and not ns.OnEllesmere()
    local scale = db.totemSize / SIZE
    row:SetScale(scale)
    row:ClearAllPoints()
    row:SetPoint("BOTTOM", swingsOnBar and F.swingHolder or F.powerBox, "TOP", 0, db.totemGap / scale)
end

function ns.ApplyTotems()
    local F, db = ns.frames, ns.db
    if not (F and F.holder) then return end
    if not row then
        if not db.showTotems then return end
        row = CreateFrame("Frame", "OldAngryManTotemFrame", F.holder)
        row:SetSize(SIZE, SIZE)
        F.totems = row
    end
    row:SetShown(db.showTotems)
    if not db.showTotems then return end
    Build()
    ns.PlaceTotems()
end

function ns.TotemStatus()
    if not ns.db.showTotems then return "off" end
    if container then return "on" end
    if status == "failed" then return "can't be shown (" .. tostring(ns.totemError) .. ")" end
    return pending and "after combat" or "waiting for the bar"
end

local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_REGEN_ENABLED")
ev:SetScript("OnEvent", function()
    if pending and ns.db then ns.ApplyTotems() end
end)
