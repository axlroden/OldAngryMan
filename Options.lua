-------------------------------------------------------------------------------
--  Old Angry Man - settings panel
--  Options > AddOns > Old Angry Man  (or /angryman)
--  Every control applies live; the preview at the top mirrors the real bar.
-------------------------------------------------------------------------------
local ADDON, ns = ...

local TITLE = "Old Angry Man"
local panel, category
local controls = {}          -- each has :Refresh() to re-read the db
-- Widgets that don't apply on EllesmereUI's power bar (swing timers, the
-- display's parts): greyed out while it's the base.
local displayOnly, grouping = {}, nil
local function Group(w)
    if grouping then grouping[#grouping + 1] = w end
    return w
end

local LEFT_X, RIGHT_X = 16, 340
local SLIDER_W = 190
local PAGE_W, PAGE_H = 640, 730
-- Left column: narrower, so the value label right of the slider stays clear
-- of the right column.
local LEFT_SLIDER_X, LEFT_SLIDER_W = 110, 150

-------------------------------- small helpers --------------------------------
local function Header(parent, text, x, y)
    local fs = parent:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    fs:SetPoint("TOPLEFT", x, y)
    fs:SetText(text)
    local line = parent:CreateTexture(nil, "ARTWORK")
    line:SetColorTexture(1, 0.82, 0, 0.25)
    line:SetHeight(1)
    line:SetPoint("TOPLEFT", fs, "BOTTOMLEFT", 0, -4)
    line:SetWidth(290)
    return fs
end

local function Label(parent, text, x, y, template)
    local fs = parent:CreateFontString(nil, "ARTWORK", template or "GameFontHighlight")
    fs:SetPoint("TOPLEFT", x, y)
    fs:SetText(text)
    return Group(fs)
end

local function Slider(parent, x, y, minV, maxV, step, fmt, get, set, width)
    local s = CreateFrame("Frame", nil, parent, "MinimalSliderWithSteppersTemplate")
    s:SetPoint("TOPLEFT", x, y)
    s:SetWidth(width or SLIDER_W)
    local formatters = {
        [MinimalSliderWithSteppersMixin.Label.Right] =
            CreateMinimalSliderFormatter(MinimalSliderWithSteppersMixin.Label.Right, fmt),
    }
    s:Init(get(), minV, maxV, (maxV - minV) / step, formatters)
    s:RegisterCallback(MinimalSliderWithSteppersMixin.Event.OnValueChanged, function(_, value)
        value = math.floor(value / step + 0.5) * step
        if value ~= get() then set(value, s) end
    end, s)
    s.Refresh = function() s:SetValue(get()) end
    controls[#controls + 1] = s
    return Group(s)
end

local function Checkbox(parent, x, y, text, get, set)
    local cb = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
    cb:SetPoint("TOPLEFT", x - 4, y + 4)
    cb:SetSize(26, 26)
    local fs = cb:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    fs:SetPoint("LEFT", cb, "RIGHT", 4, 0)
    fs:SetText(text)
    cb:SetHitRectInsets(0, -fs:GetStringWidth() - 8, 0, 0)
    cb:SetScript("OnClick", function(self)
        set(self:GetChecked() and true or false)
        PlaySound(self:GetChecked() and SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON
            or SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_OFF)
    end)
    cb.Refresh = function() cb:SetChecked(get()) end
    controls[#controls + 1] = cb
    return Group(cb)
end

local function Swatch(parent, x, y, getColor, setColor)
    local btn = CreateFrame("Button", nil, parent)
    btn:SetPoint("TOPLEFT", x, y)
    btn:SetSize(24, 24)
    local ring = btn:CreateTexture(nil, "BACKGROUND")
    ring:SetAllPoints()
    ring:SetColorTexture(0.75, 0.75, 0.75, 1)
    local inner = btn:CreateTexture(nil, "BORDER")
    inner:SetPoint("TOPLEFT", 1, -1)
    inner:SetPoint("BOTTOMRIGHT", -1, 1)
    inner:SetColorTexture(0, 0, 0, 1)
    local fill = btn:CreateTexture(nil, "ARTWORK")
    fill:SetPoint("TOPLEFT", 2, -2)
    fill:SetPoint("BOTTOMRIGHT", -2, 2)
    local hl = btn:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    hl:SetColorTexture(1, 1, 1, 0.2)

    btn.Refresh = function()
        local c = getColor()
        fill:SetColorTexture(c[1], c[2], c[3], 1)
    end
    btn:SetScript("OnClick", function()
        local c = getColor()
        local old = { c[1], c[2], c[3] }
        ColorPickerFrame:SetupColorPickerAndShow({
            r = c[1], g = c[2], b = c[3],
            hasOpacity = false,
            swatchFunc = function()
                local r, g, b = ColorPickerFrame:GetColorRGB()
                setColor(r, g, b)
                btn.Refresh()
            end,
            cancelFunc = function()
                setColor(old[1], old[2], old[3])
                btn.Refresh()
            end,
        })
    end)
    controls[#controls + 1] = btn
    return Group(btn)
end

local function Dropdown(parent, x, y, width, getOptions, get, set)
    local ok, dd = pcall(CreateFrame, "DropdownButton", nil, parent, "WowStyle1DropdownTemplate")
    if not ok then dd = CreateFrame("DropdownButton", nil, parent, "WowStyle2DropdownTemplate") end
    dd:SetPoint("TOPLEFT", x, y)
    dd:SetWidth(width)
    dd:SetupMenu(function(_, root)
        root:SetScrollMode(300)
        for _, opt in ipairs(getOptions()) do
            local value, text = opt[1], opt[2] or opt[1]
            root:CreateRadio(text,
                function() return get() == value end,
                function() set(value) end)
        end
    end)
    dd.Refresh = function() dd:GenerateMenu() end
    controls[#controls + 1] = dd
    return dd
end

local function Changed()
    ns.ApplyAll()
end

local ellesmereNote
function ns.RefreshOptions()
    if not panel then return end
    local onE = ns.OnEllesmere and ns.OnEllesmere()
    for _, w in ipairs(displayOnly) do
        if w.SetEnabled then w:SetEnabled(not onE) end
        w:SetAlpha(onE and 0.4 or 1)
    end
    if ellesmereNote then
        if onE then
            ellesmereNote:SetText("|cff66ff66On:|r only colors Ellesmere's power bar. Ellesmere moves it"
                .. " and has the swing timer (Resource Bars > Swing Timer).")
        elseif not ns.db.useEllesmere then
            ellesmereNote:SetText("Off: using the Personal Resource Display.")
        else
            ellesmereNote:SetText("EllesmereUI's power bar isn't on, so the Personal Resource Display is used.")
        end
    end
end

-------------------------------- preview --------------------------------------
local preview = {}

function ns.RefreshPreview()
    if not preview.rageBar then return end
    local db = ns.db
    local font, outline = ns.FontPath(db.font), db.outline or ""
    local tc = db.textColor

    local pct = preview.pct or 83
    local col = ns.ColorFor(pct / 100)
    preview.rageBar:SetValue(pct)
    preview.rageBar:GetStatusBarTexture():SetVertexColor(col[1], col[2], col[3], 1)
    preview.rageText:SetFont(font, db.rageFontSize, outline)
    preview.rageText:SetTextColor(tc[1], tc[2], tc[3])
    preview.rageText:SetText(pct)

    preview.swingBox:SetHeight(db.swingHeight)
    local swingOn = db.showSwing and not (ns.OnEllesmere and ns.OnEllesmere())
    preview.swingBox:SetShown(swingOn)
    local sc = db.swingColor
    preview.swingBar:GetStatusBarTexture():SetVertexColor(sc[1], sc[2], sc[3], 1)
    preview.swingText:SetFont(font, db.swingFontSize, outline)
    preview.swingText:SetTextColor(tc[1], tc[2], tc[3])
    preview.swingText:SetShown(db.showSwingText)

    preview.ohBox:SetHeight(db.swingHeight)
    preview.ohBox:SetShown(swingOn and db.showOffhand)
    local oc = db.offhandColor
    preview.ohBar:GetStatusBarTexture():SetVertexColor(oc[1], oc[2], oc[3], 1)
    preview.ohText:SetFont(font, db.swingFontSize, outline)
    preview.ohText:SetTextColor(tc[1], tc[2], tc[3])
    preview.ohText:SetShown(db.showSwingText)

    -- Totem icons on the topmost bar (no bigger than the box has room for).
    local under = (swingOn and db.showOffhand and preview.ohBox) or (swingOn and preview.swingBox) or preview.rageBox
    local size = math.min(db.totemSize, 22)
    for i, icon in ipairs(preview.totems) do
        icon:SetShown(db.showTotems)
        icon:SetSize(size, size)
        icon:ClearAllPoints()
        icon:SetPoint("BOTTOM", under, "TOP", (i - 2) * (size + 2), 3)
    end

    if preview.zoneText then
        local function hex(c)
            return ("%02x%02x%02x"):format(math.floor(c[1] * 255 + 0.5), math.floor(c[2] * 255 + 0.5), math.floor(c[3] * 255 + 0.5))
        end
        preview.zoneText:SetText(("|cff%sLow|r < %d%%    |cff%sMid|r %d-%d%%    |cff%sHigh|r %d%%+")
            :format(hex(db.lowColor), db.midPct, hex(db.midColor), db.midPct, db.highPct - 1, hex(db.highColor), db.highPct))
    end
end

local function BuildPreview(parent, y)
    local box = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    box:SetPoint("TOPLEFT", LEFT_X, y)
    box:SetPoint("TOPRIGHT", -LEFT_X, y)
    box:SetHeight(96)
    box:SetBackdrop({ bgFile = ns.FLAT, edgeFile = ns.FLAT, edgeSize = 1 })
    box:SetBackdropColor(0.05, 0.05, 0.05, 0.6)
    box:SetBackdropBorderColor(1, 1, 1, 0.12)

    local lbl = box:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
    lbl:SetPoint("TOPLEFT", 10, -8)
    lbl:SetText("PREVIEW")

    local rageBox
    rageBox, preview.rageBar = ns.MakeBox(box)
    rageBox:SetSize(240, 24)
    rageBox:SetPoint("BOTTOMLEFT", 24, 18)
    preview.rageBar:SetMinMaxValues(0, 100)
    preview.rageText = preview.rageBar:CreateFontString(nil, "OVERLAY")
    preview.rageText:SetPoint("CENTER")

    preview.swingBox, preview.swingBar = ns.MakeBox(box)
    preview.swingBox:SetPoint("BOTTOMLEFT", rageBox, "TOPLEFT", 0, 2)
    preview.swingBox:SetPoint("BOTTOMRIGHT", rageBox, "TOPRIGHT", 0, 2)
    preview.swingText = preview.swingBar:CreateFontString(nil, "OVERLAY")
    preview.swingText:SetPoint("RIGHT", -1, 0)

    preview.ohBox, preview.ohBar = ns.MakeBox(box)
    preview.ohBox:SetPoint("BOTTOMLEFT", preview.swingBox, "TOPLEFT", 0, 2)
    preview.ohBox:SetPoint("BOTTOMRIGHT", preview.swingBox, "TOPRIGHT", 0, 2)
    preview.ohText = preview.ohBar:CreateFontString(nil, "OVERLAY")
    preview.ohText:SetPoint("RIGHT", -1, 0)

    preview.rageBox, preview.totems = rageBox, {}
    for i, id in ipairs(ns.TOTEM_SAMPLES or {}) do
        local icon = box:CreateTexture(nil, "ARTWORK")
        icon:SetTexture(id)
        icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
        preview.totems[i] = icon
    end

    -- Fake swing loops while the panel is open: 2.6s main hand, 1.9s off hand.
    local MH, OH = 2.6, 1.9
    local t, u = 0, 0.7
    box:SetScript("OnUpdate", function(_, elapsed)
        t = (t + elapsed) % MH
        u = (u + elapsed) % OH
        preview.swingBar:SetValue(t / MH)
        preview.swingText:SetFormattedText("%.1f", MH - t)
        preview.ohBar:SetValue(u / OH)
        preview.ohText:SetFormattedText("%.1f", OH - u)
    end)

    Label(box, "Preview rage / energy", 300, -24, "GameFontNormalSmall")
    preview.pct = 83
    local s = CreateFrame("Frame", nil, box, "MinimalSliderWithSteppersTemplate")
    s:SetPoint("TOPLEFT", 296, -40)
    s:SetWidth(SLIDER_W + 40)
    s:Init(preview.pct, 0, 100, 100, {
        [MinimalSliderWithSteppersMixin.Label.Right] =
            CreateMinimalSliderFormatter(MinimalSliderWithSteppersMixin.Label.Right, function(v) return math.floor(v + 0.5) .. "%" end),
    })
    s:RegisterCallback(MinimalSliderWithSteppersMixin.Event.OnValueChanged, function(_, v)
        preview.pct = math.floor(v + 0.5)
        ns.RefreshPreview()
    end, s)

    preview.zoneText = box:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    preview.zoneText:SetPoint("TOPLEFT", 300, -72)
end

---------------------------------- panel --------------------------------------
local OUTLINES = {
    { "",             "None" },
    { "OUTLINE",      "Outline" },
    { "THICKOUTLINE", "Thick outline" },
}

local function BuildPanel()
    -- The page scrolls: "outer" is what the game's options show, the widgets
    -- sit on "panel" inside it.
    -- Made hidden: the options window shows it when the page is opened, but
    -- registering it doesn't hide it, and a frame without a parent counts as
    -- shown, so the preview's OnUpdate would run every frame from login until
    -- the page was first opened.
    local outer = CreateFrame("Frame")
    outer:Hide()
    outer.name = TITLE
    local scroll = CreateFrame("ScrollFrame", nil, outer, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 0, -4)
    scroll:SetPoint("BOTTOMRIGHT", -28, 4)
    panel = CreateFrame("Frame", nil, scroll)
    panel:SetSize(PAGE_W, PAGE_H)
    scroll:SetScrollChild(panel)
    scroll:SetScript("OnSizeChanged", function(_, w) if w and w > 0 then panel:SetWidth(w) end end)

    local title = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlightHuge")
    title:SetPoint("TOPLEFT", LEFT_X, -16)
    title:SetText(TITLE)
    local sub = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    sub:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -6)
    sub:SetTextColor(0.7, 0.7, 0.7)
    sub:SetText("Colors EllesmereUI's rage / energy bar, or restyles the Personal Resource Display's (move it in Edit Mode).")

    BuildPreview(panel, -66)

    local db = function() return ns.db end

    ------------------------------ left: colors -------------------------------
    local y = -180
    Header(panel, "Rage / energy colors", LEFT_X, y)

    -- High zone
    y = y - 32
    Swatch(panel, LEFT_X, y, function() return db().highColor end,
        function(r, g, b) db().highColor = { r, g, b }; Changed() end)
    Label(panel, "High, from", LEFT_X + 34, y - 5)
    local highSlider, midSlider
    highSlider = Slider(panel, LEFT_X + LEFT_SLIDER_X, y - 2, 2, 100, 1,
        function(v) return math.floor(v + 0.5) .. "%" end,
        function() return db().highPct end,
        function(v)
            db().highPct = v
            if db().midPct >= v then db().midPct = v - 1; midSlider:SetValue(v - 1) end
            Changed()
        end, LEFT_SLIDER_W)

    -- Mid zone
    y = y - 36
    Swatch(panel, LEFT_X, y, function() return db().midColor end,
        function(r, g, b) db().midColor = { r, g, b }; Changed() end)
    Label(panel, "Mid, from", LEFT_X + 34, y - 5)
    midSlider = Slider(panel, LEFT_X + LEFT_SLIDER_X, y - 2, 1, 99, 1,
        function(v) return math.floor(v + 0.5) .. "%" end,
        function() return db().midPct end,
        function(v)
            db().midPct = v
            if db().highPct <= v then db().highPct = v + 1; highSlider:SetValue(v + 1) end
            Changed()
        end, LEFT_SLIDER_W)

    -- Low zone
    y = y - 36
    Swatch(panel, LEFT_X, y, function() return db().lowColor end,
        function(r, g, b) db().lowColor = { r, g, b }; Changed() end)
    Label(panel, "Low, below mid", LEFT_X + 34, y - 5)

    ------------------------------ left: swing --------------------------------
    y = y - 52
    grouping = displayOnly
    Header(panel, "Swing timer", LEFT_X, y)
    y = y - 30
    Checkbox(panel, LEFT_X, y, "Show swing timer above the bar",
        function() return db().showSwing end,
        function(v) db().showSwing = v; Changed() end)
    y = y - 28
    Checkbox(panel, LEFT_X, y, "Off-hand swing too (when dual wielding)",
        function() return db().showOffhand end,
        function(v) db().showOffhand = v; Changed() end)
    y = y - 32
    Swatch(panel, LEFT_X, y, function() return db().swingColor end,
        function(r, g, b) db().swingColor = { r, g, b }; Changed() end)
    Label(panel, "Main hand", LEFT_X + 34, y - 5)
    Swatch(panel, LEFT_X + 150, y, function() return db().offhandColor end,
        function(r, g, b) db().offhandColor = { r, g, b }; Changed() end)
    Label(panel, "Off hand", LEFT_X + 184, y - 5)
    y = y - 36
    Label(panel, "Height", LEFT_X, y - 3)
    Slider(panel, LEFT_X + LEFT_SLIDER_X, y, 2, 20, 1,
        function(v) return math.floor(v + 0.5) .. " px" end,
        function() return db().swingHeight end,
        function(v) db().swingHeight = v; Changed() end, LEFT_SLIDER_W)
    y = y - 32
    Checkbox(panel, LEFT_X, y, "Show time remaining",
        function() return db().showSwingText end,
        function(v) db().showSwingText = v; Changed() end)
    y = y - 28
    Checkbox(panel, LEFT_X, y, "Hide Blizzard's swing bars",
        function() return db().hideBlizzardSwing end,
        function(v) db().hideBlizzardSwing = v; Changed() end)
    y = y - 28
    Checkbox(panel, LEFT_X, y, "On their own spot (drag them in Edit Mode)",
        function() return db().swingDetached end,
        function(v)
            if v and ns.frames and ns.DetachSwingsInPlace then ns.DetachSwingsInPlace() else db().swingDetached = v end
            Changed()
        end)
    grouping = nil

    ------------------------------ left: totems -------------------------------
    y = y - 48
    Header(panel, "Totems", LEFT_X, y)
    y = y - 30
    Checkbox(panel, LEFT_X, y, "Show the totems on you above the bar",
        function() return db().showTotems end,
        function(v) db().showTotems = v; Changed() end)
    y = y - 34
    Label(panel, "Icon size", LEFT_X, y - 3)
    Slider(panel, LEFT_X + LEFT_SLIDER_X, y, 12, 40, 1,
        function(v) return math.floor(v + 0.5) .. " px" end,
        function() return db().totemSize end,
        function(v) db().totemSize = v; Changed() end, LEFT_SLIDER_W)
    y = y - 32
    Label(panel, "Space to bar", LEFT_X, y - 3)
    Slider(panel, LEFT_X + LEFT_SLIDER_X, y, 0, 80, 1,
        function(v) return math.floor(v + 0.5) .. " px" end,
        function() return db().totemGap end,
        function(v) db().totemGap = v; Changed() end, LEFT_SLIDER_W)

    ------------------------------ right: text --------------------------------
    y = -180
    Header(panel, "Text", RIGHT_X, y)
    y = y - 30
    Label(panel, "Font", RIGHT_X, y - 5)
    Dropdown(panel, RIGHT_X + 110, y, 180,
        function()
            local opts = {}
            for _, f in ipairs(ns.GetFonts()) do opts[#opts + 1] = { f[1] } end
            return opts
        end,
        function() return db().font end,
        function(v) db().font = v; Changed() end)
    y = y - 36
    Label(panel, "Outline", RIGHT_X, y - 5)
    Dropdown(panel, RIGHT_X + 110, y, 180,
        function() return OUTLINES end,
        function() return db().outline end,
        function(v) db().outline = v; Changed() end)
    y = y - 38
    Label(panel, "Number size", RIGHT_X, y - 3)
    Slider(panel, RIGHT_X + 110, y, 8, 32, 1,
        function(v) return math.floor(v + 0.5) end,
        function() return db().rageFontSize end,
        function(v) db().rageFontSize = v; Changed() end)
    y = y - 32
    Label(panel, "Swing size", RIGHT_X, y - 3)
    Slider(panel, RIGHT_X + 110, y, 6, 24, 1,
        function(v) return math.floor(v + 0.5) end,
        function() return db().swingFontSize end,
        function(v) db().swingFontSize = v; Changed() end)
    y = y - 34
    Swatch(panel, RIGHT_X, y, function() return db().textColor end,
        function(r, g, b) db().textColor = { r, g, b }; Changed() end)
    Label(panel, "Text color", RIGHT_X + 34, y - 5)

    ------------------------------ right: EllesmereUI -------------------------
    y = y - 46
    Header(panel, "EllesmereUI", RIGHT_X, y)
    y = y - 30
    Checkbox(panel, RIGHT_X, y, "Use EllesmereUI's power bar when it's on",
        function() return db().useEllesmere end,
        function(v) db().useEllesmere = v; Changed() end)
    ellesmereNote = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    ellesmereNote:SetPoint("TOPLEFT", RIGHT_X, y - 26)
    ellesmereNote:SetWidth(300)
    ellesmereNote:SetJustifyH("LEFT")
    ellesmereNote:SetTextColor(0.75, 0.75, 0.75)

    ------------------------------ right: combo points ------------------------
    y = y - 62
    grouping = displayOnly
    Header(panel, "Personal Resource Display", RIGHT_X, y)
    y = y - 30
    Checkbox(panel, RIGHT_X, y, "Show Blizzard's health bar",
        function() return db().showHealth end,
        function(v) db().showHealth = v; Changed() end)
    y = y - 28
    Checkbox(panel, RIGHT_X, y, "Show Blizzard's combo points",
        function() return db().showComboPoints end,
        function(v) db().showComboPoints = v; Changed() end)
    grouping = nil

    ------------------------------ reset --------------------------------------
    local reset = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    reset:SetSize(150, 24)
    reset:SetPoint("TOPLEFT", RIGHT_X, y - 52)
    reset:SetText("Reset to defaults")
    reset:SetScript("OnClick", function()
        ns.ResetDB()
        for _, c in ipairs(controls) do c.Refresh() end
        ns.RefreshOptions()
    end)

    local status = panel:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
    status:SetPoint("TOPLEFT", reset, "BOTTOMLEFT", 0, -10)
    status:SetText("/angryman opens this panel\n/angryman status prints diagnostics")
    status:SetJustifyH("LEFT")

    outer:SetScript("OnShow", function()
        for _, c in ipairs(controls) do c.Refresh() end
        ns.RefreshPreview()
        ns.RefreshOptions()
    end)

    category = Settings.RegisterCanvasLayoutCategory(outer, TITLE)
    Settings.RegisterAddOnCategory(category)
end

function ns.InitOptions()
    if panel then return end
    local ok, err = pcall(BuildPanel)
    if not ok then
        print("|cffd9381eOld Angry Man|r settings panel failed to build: " .. tostring(err))
    end
end

function ns.OpenOptions()
    if category and Settings and Settings.OpenToCategory then
        Settings.OpenToCategory(category:GetID())
    else
        print("|cffd9381eOld Angry Man|r settings panel unavailable - /angryman status for diagnostics")
    end
end
