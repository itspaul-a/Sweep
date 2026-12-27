local ADDON_NAME, ns = ...
ns.Theme = ns.Theme or {}
local T = ns.Theme
local U = ns.Util

-- Classic Warcraft ornate dialog & bronze-trimmed panel backdrops
T.OUTER_BACKDROP = {
    bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background-Dark",
    edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Gold-Border",
    tile = true,
    tileSize = 32,
    edgeSize = 24,
    insets = { left = 6, right = 6, top = 6, bottom = 6 },
}

T.PANEL_BACKDROP = {
    bgFile = "Interface\\Buttons\\WHITE8X8",
    edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
    edgeSize = 12,
    insets = { left = 3, right = 3, top = 3, bottom = 3 },
}

T.ROW_BACKDROP = {
    bgFile = "Interface\\Buttons\\WHITE8X8",
    edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
    edgeSize = 8,
    insets = { left = 2, right = 2, top = 2, bottom = 2 },
}

-- Backwards-compatible alias
T.BACKDROP = T.ROW_BACKDROP

T.FONT = STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"

function T.ApplyOuterFrame(frame)
    if not frame.SetBackdrop then return end
    frame:SetBackdrop(T.OUTER_BACKDROP)
    frame:SetBackdropColor(0.11, 0.08, 0.055, 0.97)
    frame:SetBackdropBorderColor(0.95, 0.82, 0.52, 1)

    if not frame._sweepMarble then
        local marble = frame:CreateTexture(nil, "BACKGROUND", nil, -6)
        marble:SetTexture("Interface\\FrameGeneral\\UI-Background-Marble")
        marble:SetPoint("TOPLEFT", 7, -7)
        marble:SetPoint("BOTTOMRIGHT", -7, 7)
        marble:SetVertexColor(0.32, 0.24, 0.17, 0.28)
        frame._sweepMarble = marble

        -- Subtle top golden wash inside the window header
        local glow = frame:CreateTexture(nil, "BACKGROUND", nil, -5)
        glow:SetTexture("Interface\\Buttons\\WHITE8X8")
        glow:SetPoint("TOPLEFT", 7, -7)
        glow:SetPoint("TOPRIGHT", -7, -7)
        glow:SetHeight(40)
        if glow.SetGradient then
            glow:SetGradient("VERTICAL", CreateColor(0.18, 0.12, 0.05, 0.0), CreateColor(0.46, 0.30, 0.12, 0.34))
        else
            glow:SetVertexColor(0.35, 0.23, 0.10, 0.22)
        end
        frame._sweepHeaderGlow = glow
    end
end

function T.ApplyBox(frame, bgColor, borderColor, backdrop)
    if not frame.SetBackdrop then return end
    local bdTable = backdrop or T.ROW_BACKDROP
    if frame._sweepBackdrop ~= bdTable then
        frame:SetBackdrop(bdTable)
        frame._sweepBackdrop = bdTable
    end
    local bg = bgColor or U.Colors.panel
    local bd = borderColor or U.Colors.border
    frame:SetBackdropColor(bg[1], bg[2], bg[3], bg[4] or 1)
    frame:SetBackdropBorderColor(bd[1], bd[2], bd[3], bd[4] or 1)
end

function T.ApplyPanel(frame, bgColor, borderColor)
    T.ApplyBox(frame, bgColor or U.Colors.panel, borderColor or U.Colors.border, T.PANEL_BACKDROP)
end

function T.CreateDivider(parent, isVertical, thickness)
    local line = parent:CreateTexture(nil, "ARTWORK")
    line:SetTexture("Interface\\Buttons\\WHITE8X8")
    line:SetVertexColor(0.68, 0.52, 0.24, 0.65)
    if isVertical then
        line:SetWidth(thickness or 1)
    else
        line:SetHeight(thickness or 1)
    end
    return line
end

function T.CreateText(parent, size, color, justifyH, justifyV, flags)
    local fs = parent:CreateFontString(nil, "OVERLAY")
    fs:SetFont(T.FONT, size or 11, flags or "")
    if color then
        fs:SetTextColor(color[1], color[2], color[3], color[4] or 1)
    else
        fs:SetTextColor(0.96, 0.92, 0.84, 1)
    end
    fs:SetJustifyH(justifyH or "LEFT")
    fs:SetJustifyV(justifyV or "MIDDLE")
    fs:SetShadowOffset(1, -1)
    fs:SetShadowColor(0.05, 0.03, 0.01, 0.85)
    return fs
end

-- Wraps an item icon in a classic recessed brass-trimmed WoW slot
function T.CreateIconSlot(parent, size)
    local slot = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    slot:SetSize(size, size)
    T.ApplyBox(slot, { 0.04, 0.03, 0.02, 0.98 }, { 0.72, 0.56, 0.28, 0.95 }, T.ROW_BACKDROP)

    local tex = slot:CreateTexture(nil, "ARTWORK")
    tex:SetPoint("TOPLEFT", 2, -2)
    tex:SetPoint("BOTTOMRIGHT", -2, 2)
    tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    slot.icon = tex
    return slot, tex
end

local function ApplyButtonSheen(btn)
    local sheen = btn:CreateTexture(nil, "ARTWORK", nil, 0)
    sheen:SetTexture("Interface\\Buttons\\WHITE8X8")
    sheen:SetPoint("TOPLEFT", 2, -2)
    sheen:SetPoint("TOPRIGHT", -2, -2)
    sheen:SetHeight(math.max(4, math.floor((btn:GetHeight() or 22) * 0.42)))
    if sheen.SetGradient then
        sheen:SetGradient("VERTICAL", CreateColor(1, 0.92, 0.70, 0.0), CreateColor(1, 0.92, 0.70, 0.14))
    else
        sheen:SetVertexColor(1, 0.92, 0.70, 0.08)
    end
    btn._sheen = sheen

    local hl = btn:CreateTexture(nil, "HIGHLIGHT")
    hl:SetTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight")
    hl:SetPoint("TOPLEFT", 2, -2)
    hl:SetPoint("BOTTOMRIGHT", -2, 2)
    hl:SetBlendMode("ADD")
    hl:SetAlpha(0.28)
end

function T.CreateButton(parent, label, width, height, style)
    local btn = CreateFrame("Button", nil, parent, "BackdropTemplate")
    btn:SetSize(width or 80, height or 22)
    style = style or "default"

    local bg, bd, hoverBg, textCol
    if style == "red" then
        -- Crimson sealing-wax button
        bg      = { 0.36, 0.08, 0.06, 0.98 }
        bd      = { 0.82, 0.56, 0.24, 1.00 }
        hoverBg = { 0.50, 0.12, 0.08, 0.98 }
        textCol = { 1.00, 0.88, 0.56, 1.00 }
    elseif style == "gold" then
        -- Burnished royal gold button
        bg      = { 0.24, 0.17, 0.06, 0.98 }
        bd      = U.Colors.borderGold
        hoverBg = { 0.36, 0.26, 0.09, 0.98 }
        textCol = { 1.00, 0.86, 0.42, 1.00 }
    elseif style == "green" then
        -- Emerald enchant button
        bg      = { 0.08, 0.29, 0.14, 0.98 }
        bd      = { 0.48, 0.78, 0.42, 1.00 }
        hoverBg = { 0.12, 0.40, 0.19, 0.98 }
        textCol = { 0.88, 1.00, 0.84, 1.00 }
    elseif style == "purple" then
        -- Gilded auctioneer badge (used on AH toggle button too)
        bg      = { 0.30, 0.11, 0.08, 0.98 }
        bd      = U.Colors.borderGold
        hoverBg = { 0.44, 0.16, 0.10, 0.98 }
        textCol = { 1.00, 0.84, 0.38, 1.00 }
    elseif style == "busy" then
        -- Weathered iron/stone button
        bg      = { 0.16, 0.14, 0.12, 0.96 }
        bd      = { 0.42, 0.36, 0.26, 0.95 }
        hoverBg = bg
        textCol = { 0.64, 0.58, 0.48, 1.00 }
    else
        -- Dark hammered bronze button
        bg      = { 0.15, 0.11, 0.07, 0.96 }
        bd      = { 0.56, 0.44, 0.25, 0.95 }
        hoverBg = { 0.24, 0.18, 0.11, 0.98 }
        textCol = { 0.88, 0.80, 0.64, 1.00 }
    end

    btn._baseBg = bg
    btn._hoverBg = hoverBg
    btn._baseBd = bd
    btn._textCol = textCol
    T.ApplyBox(btn, bg, bd, T.ROW_BACKDROP)
    ApplyButtonSheen(btn)

    local fs = T.CreateText(btn, 10, textCol, "CENTER", "MIDDLE")
    fs:SetPoint("CENTER", 0, 0)
    fs:SetText(label or "")
    btn.label = fs

    btn:SetScript("OnEnter", function(self)
        if self:IsEnabled() then
            self:SetBackdropColor(self._hoverBg[1], self._hoverBg[2], self._hoverBg[3], self._hoverBg[4] or 1)
        end
    end)
    btn:SetScript("OnLeave", function(self)
        self:SetBackdropColor(self._baseBg[1], self._baseBg[2], self._baseBg[3], self._baseBg[4] or 1)
    end)

    function btn:SetStyle(bgC, bdC, hoverC, txtC)
        self._baseBg = bgC
        self._baseBd = bdC
        self._hoverBg = hoverC or bgC
        self._textCol = txtC
        self:SetBackdropColor(bgC[1], bgC[2], bgC[3], bgC[4] or 1)
        self:SetBackdropBorderColor(bdC[1], bdC[2], bdC[3], bdC[4] or 1)
        self.label:SetTextColor(txtC[1], txtC[2], txtC[3], txtC[4] or 1)
    end

    return btn
end

function T.CreateInput(parent, width, height, placeholder)
    local box = CreateFrame("EditBox", nil, parent, "BackdropTemplate")
    box:SetSize(width or 140, height or 22)
    box:SetAutoFocus(false)
    box:SetTextInsets(7, 7, 0, 0)
    box:SetFont(T.FONT, 10, "")
    box:SetTextColor(0.96, 0.92, 0.82, 1)
    T.ApplyBox(box, { 0.055, 0.040, 0.028, 0.98 }, { 0.56, 0.44, 0.24, 0.95 }, T.ROW_BACKDROP)

    if placeholder then
        local ph = T.CreateText(box, 10, { 0.54, 0.47, 0.36, 1 }, "LEFT", "MIDDLE")
        ph:SetPoint("LEFT", 7, 0)
        ph:SetText(placeholder)
        box.placeholder = ph
        box:SetScript("OnTextChanged", function(self)
            ph:SetShown((self:GetText() or "") == "")
        end)
    end

    box:SetScript("OnEscapePressed", function(self)
        self:ClearFocus()
    end)

    return box
end

function T.CreateCheckbox(parent, size)
    size = size or 14
    local cb = CreateFrame("CheckButton", nil, parent, "BackdropTemplate")
    cb:SetSize(size, size)
    T.ApplyBox(cb, { 0.06, 0.045, 0.03, 0.98 }, { 0.66, 0.52, 0.28, 1 }, T.ROW_BACKDROP)

    local tick = cb:CreateTexture(nil, "OVERLAY")
    tick:SetTexture("Interface\\Buttons\\UI-CheckBox-Check")
    tick:SetVertexColor(1.00, 0.82, 0.28, 1)
    tick:SetPoint("TOPLEFT", -2, 2)
    tick:SetPoint("BOTTOMRIGHT", 2, -2)
    cb:SetCheckedTexture(tick)
    return cb
end

function T.CreateToggleButton(parent, label, width, height)
    local btn = T.CreateButton(parent, label, width, height, "default")
    btn.active = false

    function btn:SetActive(on)
        self.active = on and true or false
        if self.active then
            self:SetStyle(
                { 0.32, 0.20, 0.06, 0.98 },
                U.Colors.borderGold,
                { 0.42, 0.27, 0.08, 0.98 },
                { 1.00, 0.88, 0.48, 1.00 }
            )
        else
            self:SetStyle(
                { 0.11, 0.085, 0.06, 0.95 },
                { 0.38, 0.31, 0.20, 0.90 },
                { 0.18, 0.14, 0.09, 0.98 },
                { 0.66, 0.58, 0.46, 1.00 }
            )
        end
    end

    btn:SetActive(false)
    return btn
end
