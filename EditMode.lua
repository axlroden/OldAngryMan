-------------------------------------------------------------------------------
--  Old Angry Man - Edit Mode
--  In Blizzard's Edit Mode the bar gets its own blue box like Blizzard's
--  frames. Drag it to give the bar a spot of its own, away from the Personal
--  Resource Display; click it for a small panel (follow the display again,
--  width, height, health bar on / off). Out of Edit Mode nothing here runs.
--
--  The bar stays parented to the display, so it still shows and hides with it.
--  Its spot and size are saved in UIParent units, so the display's own size
--  (its scale) doesn't move or stretch it.
-------------------------------------------------------------------------------
local ADDON, ns = ...

local TAG = "|cffd9381eOld Angry Man|r"
local mover, popup
local editing = false

-- UIParent units -> the bar's own units (it carries the display's scale).
local function K(f) return UIParent:GetEffectiveScale() / f:GetEffectiveScale() end

-- The display's health bar and class resource (combo points) come along when
-- the bar has its own spot: health right under it, combo points under that,
-- both as wide as the bar. Their own anchors and size are kept and put back
-- when the bar follows the display again. If Blizzard re-anchors one while
-- it's moved (an Edit Mode change), it's moved back.
local GAP = 2
local moved = {}       -- [frame] = { points = {...}, w, h }
local placing = false

local function CanMove(f)
    return not (InCombatLockdown() and f.IsProtected and f:IsProtected())
end

local function Remember(f)
    if moved[f] then return end
    local points = {}
    for i = 1, f:GetNumPoints() or 0 do points[i] = { f:GetPoint(i) } end
    moved[f] = { points = points, w = f:GetWidth(), h = f:GetHeight() }
end

local function Restore(f)
    local saved = moved[f]
    if not saved or not CanMove(f) then return end
    placing = true
    f:ClearAllPoints()
    for _, p in ipairs(saved.points) do f:SetPoint(unpack(p)) end
    f:SetSize(saved.w, saved.h)
    placing = false
    moved[f] = nil
end

local function PlaceUnder(f, above)
    if not CanMove(f) then return end
    Remember(f)
    local h = f:GetHeight()
    placing = true
    f:ClearAllPoints()
    f:SetPoint("TOP", above, "BOTTOM", 0, -GAP)
    f:SetSize(ns.frames.holder:GetWidth(), h)
    placing = false
end

local Follow
local hooked = {}
local function Hook(f)
    if hooked[f] then return end
    hooked[f] = true
    hooksecurefunc(f, "SetPoint", function() if not placing and moved[f] then Follow() end end)
end

function Follow()
    local F, db = ns.frames, ns.db
    local prd = F and F.prd
    if not prd then return end
    local health, class = prd.HealthBarsContainer, prd.ClassFrameContainer
    local own = db.detached and db.width and db.height
    if not own then
        if health then Restore(health) end
        if class then Restore(class) end
        return
    end
    local above = F.holder
    if health then
        Hook(health)
        PlaceUnder(health, above)
        if db.showHealth then above = health end
    end
    if class then
        Hook(class)
        PlaceUnder(class, above)
    end
end

function ns.ApplyPosition()
    local F, db = ns.frames, ns.db
    if not F then return end
    local h = F.holder
    h:ClearAllPoints()
    if db.detached and db.width and db.height then
        local k = K(h)
        h:SetSize(db.width * k, db.height * k)
        h:SetPoint("CENTER", UIParent, "CENTER", db.posX * k, db.posY * k)
    else
        h:SetAllPoints(F.blizzBar)
    end
    Follow()
    if ns.RefreshMover then ns.RefreshMover() end
end

---------------------------------- the box ------------------------------------
local BLUE = { 0.20, 0.55, 1.00 }

local function Paint(hot)
    local a = hot and 0.45 or 0.25
    mover.fill:SetColorTexture(BLUE[1], BLUE[2], BLUE[3], a)
    for _, e in ipairs(mover.edges) do e:SetColorTexture(BLUE[1], BLUE[2], BLUE[3], hot and 1 or 0.8) end
end

-- Covers the bar and the swing bars that show.
function ns.RefreshMover()
    if not (mover and editing) then return end
    local F = ns.frames
    local h = F and F.holder
    if not (h and h:IsVisible()) then mover:Hide(); return end
    local top = h
    for _, s in ipairs({ F.swings[0], F.swings[1] }) do
        if s and s.box:IsShown() then top = s.box end
    end
    mover:ClearAllPoints()
    mover:SetPoint("BOTTOMLEFT", h, "BOTTOMLEFT", -2, -2)
    mover:SetPoint("RIGHT", h, "RIGHT", 2, 0)
    mover:SetPoint("TOP", top, "TOP", 0, 2)
    mover:Show()
end

local function StartDrag()
    local F, db = ns.frames, ns.db
    local h = F.holder
    local k = K(h)
    if not db.detached then
        db.width, db.height = h:GetWidth() / k, h:GetHeight() / k
    end
    -- Pin it where it is now, then let it follow the mouse.
    local cx, cy = h:GetCenter()
    local w, hh = h:GetSize()
    h:ClearAllPoints()
    h:SetSize(w, hh)
    h:SetPoint("CENTER", UIParent, "BOTTOMLEFT", cx, cy)
    h:SetMovable(true)
    h:SetClampedToScreen(true)
    if h.SetDontSavePosition then h:SetDontSavePosition(true) end
    h:StartMoving()
    mover.dragging = true
end

local function StopDrag()
    local F, db = ns.frames, ns.db
    local h = F.holder
    h:StopMovingOrSizing()
    if h.SetUserPlaced then h:SetUserPlaced(false) end
    local k = K(h)
    local cx, cy = h:GetCenter()
    local ux, uy = UIParent:GetCenter()
    db.posX = math.floor(cx / k - ux + 0.5)
    db.posY = math.floor(cy / k - uy + 0.5)
    db.detached = true
    ns.ApplyPosition()
    if popup and popup:IsShown() then popup.Refresh() end
end

---------------------------------- the panel ----------------------------------
local function Slider(parent, y, label, minV, maxV, key)
    local fs = parent:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    fs:SetPoint("TOPLEFT", 14, y - 3)
    fs:SetText(label)
    local s = CreateFrame("Frame", nil, parent, "MinimalSliderWithSteppersTemplate")
    s:SetPoint("TOPLEFT", 70, y)
    s:SetWidth(170)
    s:Init(ns.db[key] or minV, minV, maxV, maxV - minV, {
        [MinimalSliderWithSteppersMixin.Label.Right] =
            CreateMinimalSliderFormatter(MinimalSliderWithSteppersMixin.Label.Right, function(v) return math.floor(v + 0.5) end),
    })
    s:RegisterCallback(MinimalSliderWithSteppersMixin.Event.OnValueChanged, function(_, v)
        v = math.floor(v + 0.5)
        if ns.db.detached and v ~= ns.db[key] then ns.db[key] = v; ns.ApplyPosition() end
    end, s)
    s.label = fs
    return s
end

local function BuildPopup()
    popup = CreateFrame("Frame", "OldAngryManEditModePanel", UIParent, "BackdropTemplate")
    popup:SetSize(300, 184)
    popup:SetFrameStrata("DIALOG")
    popup:SetClampedToScreen(true)
    popup:EnableMouse(true)
    popup:SetBackdrop({ bgFile = ns.FLAT, edgeFile = ns.FLAT, edgeSize = 1 })
    popup:SetBackdropColor(0.05, 0.05, 0.07, 0.95)
    popup:SetBackdropBorderColor(BLUE[1], BLUE[2], BLUE[3], 0.9)
    popup:Hide()

    local title = popup:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    title:SetPoint("TOPLEFT", 12, -10)
    title:SetText("Old Angry Man")
    local close = CreateFrame("Button", nil, popup, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", 2, 2)

    local follow = CreateFrame("CheckButton", nil, popup, "UICheckButtonTemplate")
    follow:SetPoint("TOPLEFT", 8, -32)
    follow:SetSize(26, 26)
    local ftext = follow:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    ftext:SetPoint("LEFT", follow, "RIGHT", 4, 0)
    ftext:SetText("Follow the Personal Resource Display")
    follow:SetHitRectInsets(0, -ftext:GetStringWidth() - 8, 0, 0)
    follow:SetScript("OnClick", function(self)
        local db = ns.db
        if self:GetChecked() then
            db.detached = false
        else
            -- Detach where it is now, at its current size.
            local h = ns.frames.holder
            local k = K(h)
            local cx, cy = h:GetCenter()
            local ux, uy = UIParent:GetCenter()
            db.width, db.height = h:GetWidth() / k, h:GetHeight() / k
            db.posX, db.posY = math.floor(cx / k - ux + 0.5), math.floor(cy / k - uy + 0.5)
            db.detached = true
        end
        ns.ApplyPosition()
        popup.Refresh()
    end)

    local width = Slider(popup, -68, "Width", 40, 600, "width")
    local height = Slider(popup, -98, "Height", 6, 80, "height")

    local health = CreateFrame("CheckButton", nil, popup, "UICheckButtonTemplate")
    health:SetPoint("TOPLEFT", 8, -122)
    health:SetSize(26, 26)
    local htext = health:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    htext:SetPoint("LEFT", health, "RIGHT", 4, 0)
    htext:SetText("Show Blizzard's health bar")
    health:SetHitRectInsets(0, -htext:GetStringWidth() - 8, 0, 0)
    health:SetScript("OnClick", function(self)
        ns.db.showHealth = self:GetChecked() and true or false
        ns.ApplyAll()
    end)

    local hint = popup:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
    hint:SetPoint("BOTTOMLEFT", 14, 12)
    hint:SetPoint("RIGHT", -12, 0)
    hint:SetJustifyH("LEFT")

    function popup.Refresh()
        local db = ns.db
        follow:SetChecked(not db.detached)
        health:SetChecked(db.showHealth)
        for _, s in ipairs({ width, height }) do
            local key = s == width and "width" or "height"
            if db[key] then s:SetValue(math.floor(db[key] + 0.5)) end
            if s.SetEnabled then s:SetEnabled(db.detached) end
            s.label:SetAlpha(db.detached and 1 or 0.4)
        end
        hint:SetText(db.detached and "Drag the blue box to move it. Health and combo points come along."
            or "Size and spot come from the display. Drag the box to place the bar on its own.")
    end
end

local function TogglePopup()
    if not popup then BuildPopup() end
    if popup:IsShown() then popup:Hide(); return end
    popup:ClearAllPoints()
    popup:SetPoint("LEFT", mover, "RIGHT", 12, 0)
    popup.Refresh()
    popup:Show()
end

local function BuildMover()
    mover = CreateFrame("Frame", "OldAngryManEditModeBox", UIParent)
    mover:SetFrameStrata("HIGH")
    mover:EnableMouse(true)
    mover:RegisterForDrag("LeftButton")
    mover:Hide()
    mover.dragging = false
    mover.fill = mover:CreateTexture(nil, "BACKGROUND")
    mover.fill:SetAllPoints()
    mover.edges = {}
    for i = 1, 4 do mover.edges[i] = mover:CreateTexture(nil, "BORDER") end
    local e = mover.edges
    e[1]:SetPoint("TOPLEFT"); e[1]:SetPoint("TOPRIGHT"); e[1]:SetHeight(1)
    e[2]:SetPoint("BOTTOMLEFT"); e[2]:SetPoint("BOTTOMRIGHT"); e[2]:SetHeight(1)
    e[3]:SetPoint("TOPLEFT"); e[3]:SetPoint("BOTTOMLEFT"); e[3]:SetWidth(1)
    e[4]:SetPoint("TOPRIGHT"); e[4]:SetPoint("BOTTOMRIGHT"); e[4]:SetWidth(1)
    local label = mover:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    label:SetPoint("CENTER")
    label:SetText("Old Angry Man")
    Paint(false)
    mover:SetScript("OnEnter", function() Paint(true) end)
    mover:SetScript("OnLeave", function() Paint(false) end)
    mover:SetScript("OnDragStart", StartDrag)
    mover:SetScript("OnDragStop", StopDrag)
    mover:SetScript("OnMouseUp", function(self, button)
        if self.dragging then self.dragging = false; return end
        if button == "LeftButton" then TogglePopup() end
    end)
end

---------------------------------- enter / exit -------------------------------
local function Enter()
    if editing or not ns.frames then return end
    editing = true
    if not mover then BuildMover() end
    ns.RefreshMover()
end

local function Exit()
    if not editing then return end
    editing = false
    if mover then
        if mover.dragging then StopDrag(); mover.dragging = false end
        mover:Hide()
    end
    if popup then popup:Hide() end
end

if EventRegistry and EventRegistry.RegisterCallback then
    EventRegistry:RegisterCallback("EditMode.Enter", Enter, ns)
    EventRegistry:RegisterCallback("EditMode.Exit", Exit, ns)
end
-- Fallback for clients without those callbacks.
local hooked = false
function ns.HookEditMode()
    local em = _G.EditModeManagerFrame
    if hooked or not em then return end
    hooked = true
    em:HookScript("OnShow", Enter)
    em:HookScript("OnHide", Exit)
    if em:IsShown() then Enter() end
end

function ns.PositionStatus()
    local db = ns.db
    if db.detached and db.width then
        return ("own spot (%d, %d), %dx%d"):format(db.posX, db.posY, db.width, db.height)
    end
    return "following the display"
end
