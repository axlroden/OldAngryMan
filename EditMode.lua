-------------------------------------------------------------------------------
--  Old Angry Man - Edit Mode
--  In Blizzard's Edit Mode the bar gets its own blue box like Blizzard's
--  frames. Drag it to give the bar a spot of its own, away from the Personal
--  Resource Display's power bar; click it for a small panel (follow the
--  display again, width, height, swing timers on their own, health bar on /
--  off). With the swing timers on their own they get a second box to drag.
--  Out of Edit Mode nothing here runs.
--
--  On EllesmereUI's power bar none of this applies: the bar always covers
--  Ellesmere's (moved in Ellesmere's own unlock mode), so no box shows and the
--  saved spot is kept for when the display is the base again.
--
--  The bar stays parented where it was, so it still shows and hides with the
--  bar it sits on; the swing timers stay our bar's children. Spots and sizes
--  are saved in UIParent units, so the display's own size (its scale) doesn't
--  move or stretch them.
-------------------------------------------------------------------------------
local ADDON, ns = ...

local mover, swingMover, popup
local editing = false
local SWING_GAP = 2

-- UIParent units -> a frame's own units (it may carry the display's scale).
local function K(f) return UIParent:GetEffectiveScale() / f:GetEffectiveScale() end

-- The display's health bar and class resource (combo points) come along when
-- the bar has its own spot: health right under it, combo points under that,
-- both as wide as the bar. Their own anchors and size are kept and put back
-- when the bar follows the display again (or sits on EllesmereUI's bar). If
-- Blizzard re-anchors one while it's moved (an Edit Mode change), it's moved
-- back.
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
    local own = db.detached and db.width and db.height and F.baseKind == "prd"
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

local function ApplySwingPosition()
    local F, db = ns.frames, ns.db
    local sh = F.swingHolder
    if not sh then return end
    sh:ClearAllPoints()
    if db.swingDetached and db.swingWidth then
        local k = K(sh)
        sh:SetWidth(db.swingWidth * k)
        sh:SetPoint("BOTTOM", UIParent, "CENTER", db.swingX * k, db.swingY * k)
    else
        sh:SetPoint("BOTTOMLEFT", F.powerBox, "TOPLEFT", 0, SWING_GAP)
        sh:SetPoint("BOTTOMRIGHT", F.powerBox, "TOPRIGHT", 0, SWING_GAP)
    end
end

function ns.ApplyPosition()
    local F, db = ns.frames, ns.db
    if not F then return end
    local h = F.holder
    h:ClearAllPoints()
    if F.baseKind ~= "ellesmere" and db.detached and db.width and db.height then
        local k = K(h)
        h:SetSize(db.width * k, db.height * k)
        h:SetPoint("CENTER", UIParent, "CENTER", db.posX * k, db.posY * k)
    elseif F.base then
        h:SetAllPoints(F.base)
    end
    ApplySwingPosition()
    if ns.PlaceTotems then ns.PlaceTotems() end
    Follow()
    if ns.RefreshMover then ns.RefreshMover() end
end

-- Where a frame is now, in UIParent units from the screen center: x of its
-- center, y of its center (or of its bottom edge).
local function Offset(f, bottom)
    local k = K(f)
    local cx, cy = f:GetCenter()
    if bottom then cy = f:GetBottom() end
    local ux, uy = UIParent:GetCenter()
    return math.floor(cx / k - ux + 0.5), math.floor(cy / k - uy + 0.5)
end

-- Swing timers get a spot of their own right where they are now.
local function DetachSwingsInPlace()
    local db, sh = ns.db, ns.frames.swingHolder
    db.swingWidth = sh:GetWidth() / K(sh)
    db.swingX, db.swingY = Offset(sh, true)
    db.swingDetached = true
end
ns.DetachSwingsInPlace = DetachSwingsInPlace

---------------------------------- the boxes ----------------------------------
local BLUE = { 0.20, 0.55, 1.00 }

local function Paint(m, hot)
    local a = hot and 0.45 or 0.25
    m.fill:SetColorTexture(BLUE[1], BLUE[2], BLUE[3], a)
    for _, e in ipairs(m.edges) do e:SetColorTexture(BLUE[1], BLUE[2], BLUE[3], hot and 1 or 0.8) end
end

local function SwingsShown()
    local F = ns.frames
    return F.swings[0] and F.swings[0].box:IsShown()
end

-- The bar's box covers the bar, plus the swing bars while they ride on top;
-- the swing box covers the swing bars while they have a spot of their own.
function ns.RefreshMover()
    if not (mover and editing) then return end
    local F, db = ns.frames, ns.db
    local h = F and F.holder
    if not (h and h:IsVisible()) or F.baseKind == "ellesmere" then
        if popup then popup:Hide() end
        mover:Hide()
        if swingMover then swingMover:Hide() end
        return
    end
    local top = h
    if not db.swingDetached then
        for _, s in ipairs({ F.swings[0], F.swings[1] }) do
            if s and s.box:IsShown() then top = s.box end
        end
    end
    mover:ClearAllPoints()
    mover:SetPoint("BOTTOMLEFT", h, "BOTTOMLEFT", -2, -2)
    mover:SetPoint("RIGHT", h, "RIGHT", 2, 0)
    mover:SetPoint("TOP", top, "TOP", 0, 2)
    mover:Show()
    if swingMover then
        if db.swingDetached and SwingsShown() then
            local sh = F.swingHolder
            swingMover:ClearAllPoints()
            swingMover:SetPoint("TOPLEFT", sh, "TOPLEFT", -2, 2)
            swingMover:SetPoint("BOTTOMRIGHT", sh, "BOTTOMRIGHT", 2, -2)
            swingMover:Show()
        else
            swingMover:Hide()
        end
    end
end

-- Pin a frame where it is now, then let it follow the mouse.
local function Pickup(f)
    local cx, cy = f:GetCenter()
    local w, hh = f:GetSize()
    f:ClearAllPoints()
    f:SetSize(w, hh)
    f:SetPoint("CENTER", UIParent, "BOTTOMLEFT", cx, cy)   -- both in f's own units
    f:SetMovable(true)
    f:SetClampedToScreen(true)
    if f.SetDontSavePosition then f:SetDontSavePosition(true) end
    f:StartMoving()
end

local function Drop(f)
    f:StopMovingOrSizing()
    if f.SetUserPlaced then f:SetUserPlaced(false) end
end

local function StartDrag()
    local F, db = ns.frames, ns.db
    local h = F.holder
    if not db.detached then
        local k = K(h)
        db.width, db.height = h:GetWidth() / k, h:GetHeight() / k
    end
    Pickup(h)
    mover.dragging = true
end

local function StopDrag()
    local F, db = ns.frames, ns.db
    local h = F.holder
    Drop(h)
    db.posX, db.posY = Offset(h)
    db.detached = true
    ns.ApplyPosition()
    if popup and popup:IsShown() then popup.Refresh() end
end

local function StartSwingDrag()
    Pickup(ns.frames.swingHolder)
    swingMover.dragging = true
end

local function StopSwingDrag()
    local db, sh = ns.db, ns.frames.swingHolder
    Drop(sh)
    db.swingX, db.swingY = Offset(sh, true)
    db.swingDetached = true
    ns.ApplyPosition()
end

---------------------------------- the panel ----------------------------------
local function Slider(parent, y, label, minV, maxV, key, enabledKey, apply)
    local fs = parent:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    fs:SetPoint("TOPLEFT", 14, y - 3)
    fs:SetText(label)
    local s = CreateFrame("Frame", nil, parent, "MinimalSliderWithSteppersTemplate")
    s:SetPoint("TOPLEFT", 110, y)
    s:SetWidth(150)
    s:Init(ns.db[key] or minV, minV, maxV, maxV - minV, {
        [MinimalSliderWithSteppersMixin.Label.Right] =
            CreateMinimalSliderFormatter(MinimalSliderWithSteppersMixin.Label.Right, function(v) return math.floor(v + 0.5) end),
    })
    s:RegisterCallback(MinimalSliderWithSteppersMixin.Event.OnValueChanged, function(_, v)
        v = math.floor(v + 0.5)
        if ns.db[enabledKey] and v ~= ns.db[key] then ns.db[key] = v; (apply or ns.ApplyPosition)() end
    end, s)
    s.label, s.key, s.enabledKey = fs, key, enabledKey
    return s
end

local function Check(parent, y, onClick)
    local cb = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
    cb:SetPoint("TOPLEFT", 8, y)
    cb:SetSize(26, 26)
    cb.text = cb:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    cb.text:SetPoint("LEFT", cb, "RIGHT", 4, 0)
    cb:SetScript("OnClick", onClick)
    function cb.SetLabel(text)
        cb.text:SetText(text)
        cb:SetHitRectInsets(0, -cb.text:GetStringWidth() - 8, 0, 0)
    end
    return cb
end

local function BuildPopup()
    popup = CreateFrame("Frame", "OldAngryManEditModePanel", UIParent, "BackdropTemplate")
    popup:SetSize(320, 270)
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

    local follow = Check(popup, -32, function(self)
        local db = ns.db
        if self:GetChecked() then
            db.detached = false
        else
            -- Detach where it is now, at its current size.
            local h = ns.frames.holder
            local k = K(h)
            db.width, db.height = h:GetWidth() / k, h:GetHeight() / k
            db.posX, db.posY = Offset(h)
            db.detached = true
        end
        ns.ApplyPosition()
        popup.Refresh()
    end)

    local width = Slider(popup, -66, "Width", 40, 600, "width", "detached")
    local height = Slider(popup, -96, "Height", 6, 80, "height", "detached")

    local swingOwn = Check(popup, -124, function(self)
        if self:GetChecked() then DetachSwingsInPlace() else ns.db.swingDetached = false end
        ns.ApplyPosition()
        popup.Refresh()
    end)
    swingOwn.SetLabel("Swing timers on their own")

    local swingWidth = Slider(popup, -158, "Swing width", 40, 600, "swingWidth", "swingDetached")

    local health = Check(popup, -186, function(self)
        ns.db.showHealth = self:GetChecked() and true or false
        ns.ApplyAll()
    end)
    health.SetLabel("Show Blizzard's health bar")

    local hint = popup:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
    hint:SetPoint("BOTTOMLEFT", 14, 12)
    hint:SetPoint("RIGHT", -12, 0)
    hint:SetJustifyH("LEFT")

    function popup.Refresh()
        local db = ns.db
        follow.SetLabel("Follow " .. ns.BaseName())
        follow:SetChecked(not db.detached)
        swingOwn:SetChecked(db.swingDetached)
        health:SetChecked(db.showHealth)
        local onDisplay = ns.frames.baseKind == "prd"
        for _, s in ipairs({ width, height, swingWidth }) do
            local on = db[s.enabledKey] and true or false
            if db[s.key] then s:SetValue(math.floor(db[s.key] + 0.5)) end
            if s.SetEnabled then s:SetEnabled(on) end
            s.label:SetAlpha(on and 1 or 0.4)
        end
        local lines = {}
        lines[1] = db.detached and "Drag the blue box to move the bar."
            or "Spot and size come from " .. ns.BaseName() .. ". Drag the box to place the bar on its own."
        if db.swingDetached then lines[2] = "Drag the swing timers' own box to move them." end
        if db.detached and onDisplay then lines[#lines + 1] = "Health and combo points come along." end
        hint:SetText(table.concat(lines, " "))
    end
end

local function TogglePopup(anchor)
    if not popup then BuildPopup() end
    if popup:IsShown() then popup:Hide(); return end
    popup:ClearAllPoints()
    popup:SetPoint("LEFT", anchor, "RIGHT", 12, 0)
    popup.Refresh()
    popup:Show()
end

local function BuildBox(name, text, onStart, onStop)
    local m = CreateFrame("Frame", name, UIParent)
    m:SetFrameStrata("HIGH")
    m:EnableMouse(true)
    m:RegisterForDrag("LeftButton")
    m:Hide()
    m.dragging = false
    m.fill = m:CreateTexture(nil, "BACKGROUND")
    m.fill:SetAllPoints()
    m.edges = {}
    for i = 1, 4 do m.edges[i] = m:CreateTexture(nil, "BORDER") end
    local e = m.edges
    e[1]:SetPoint("TOPLEFT"); e[1]:SetPoint("TOPRIGHT"); e[1]:SetHeight(1)
    e[2]:SetPoint("BOTTOMLEFT"); e[2]:SetPoint("BOTTOMRIGHT"); e[2]:SetHeight(1)
    e[3]:SetPoint("TOPLEFT"); e[3]:SetPoint("BOTTOMLEFT"); e[3]:SetWidth(1)
    e[4]:SetPoint("TOPRIGHT"); e[4]:SetPoint("BOTTOMRIGHT"); e[4]:SetWidth(1)
    local label = m:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    label:SetPoint("CENTER")
    label:SetText(text)
    Paint(m, false)
    m:SetScript("OnEnter", function() Paint(m, true) end)
    m:SetScript("OnLeave", function() Paint(m, false) end)
    m:SetScript("OnDragStart", onStart)
    m:SetScript("OnDragStop", onStop)
    m:SetScript("OnMouseUp", function(self, button)
        if self.dragging then self.dragging = false; return end
        if button == "LeftButton" then TogglePopup(self) end
    end)
    return m
end

---------------------------------- enter / exit -------------------------------
local function Enter()
    if editing or not ns.frames then return end
    editing = true
    if not mover then
        mover = BuildBox("OldAngryManEditModeBox", "Old Angry Man", StartDrag, StopDrag)
        swingMover = BuildBox("OldAngryManSwingEditModeBox", "Swing timers", StartSwingDrag, StopSwingDrag)
    end
    ns.RefreshMover()
end

local function Exit()
    if not editing then return end
    editing = false
    for _, m in ipairs({ mover, swingMover }) do
        if m then
            if m.dragging then
                if m == mover then StopDrag() else StopSwingDrag() end
                m.dragging = false
            end
            m:Hide()
        end
    end
    if popup then popup:Hide() end
end

if EventRegistry and EventRegistry.RegisterCallback then
    EventRegistry:RegisterCallback("EditMode.Enter", Enter, ns)
    EventRegistry:RegisterCallback("EditMode.Exit", Exit, ns)
end
-- Fallback for clients without those callbacks.
local emHooked = false
function ns.HookEditMode()
    local em = _G.EditModeManagerFrame
    if emHooked or not em then return end
    emHooked = true
    em:HookScript("OnShow", Enter)
    em:HookScript("OnHide", Exit)
    if em:IsShown() then Enter() end
end

function ns.PositionStatus()
    local db = ns.db
    if ns.frames and ns.frames.baseKind == "ellesmere" then
        return "on EllesmereUI's power bar (Ellesmere places it)"
    end
    local s
    if db.detached and db.width then
        s = ("own spot (%d, %d), %dx%d"):format(db.posX, db.posY, db.width, db.height)
    else
        s = "following " .. ns.BaseName()
    end
    if db.swingDetached and db.swingWidth then
        s = s .. ("; swing timers own spot (%d, %d), width %d"):format(db.swingX, db.swingY, db.swingWidth)
    end
    return s
end
