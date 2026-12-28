local ADDON_NAME, ns = ...
ns.Console = ns.Console or {}
local Con = ns.Console
local U = ns.Util
local C = ns.Config
local T = ns.Theme
local BC = ns.BarChart
local E = ns.Engine
local P = ns.Popups

local FRAME_W = 840
local FRAME_H = 436
local WATCHLIST_ROWS = 6
local FEED_ROWS = 6
local POST_ROWS = 10

local mainFrame

local function SetStatusDotColor(dot, active)
    if active then
        dot:SetVertexColor(0.28, 0.90, 0.40, 1)
    else
        dot:SetVertexColor(0.56, 0.46, 0.34, 1)
    end
end

local function FeedKindColor(kind)
    if kind == "HIT"  then return U.Colors.hit  end
    if kind == "LOST" then return U.Colors.lost end
    if kind == "GONE" then return U.Colors.gone end
    if kind == "BUY"  then return U.Colors.buy  end
    if kind == "POST" then return U.Colors.post end
    if kind == "NEAR" then return U.Colors.near end
    if kind == "TUNE" then return U.Colors.gold end
    return U.Colors.textDim
end

local function StatusBadge(st, entry, now)
    if not entry.enabled then
        return U.Colors.textMute .. "off" .. U.Colors.endc
    end
    local s = st and st.lastStatus or nil
    local age = (st and st.lastStatusAt) and U.FormatAge(now - st.lastStatusAt) or ""
    if s == "HIT" then
        return U.Colors.hit .. "HIT " .. U.Colors.textDim .. age .. U.Colors.endc
    elseif s == "BUY" then
        return U.Colors.buy .. "BUY " .. U.Colors.textDim .. age .. U.Colors.endc
    elseif s == "LOST" or s == "GONE" then
        return U.Colors.lost .. "LOST " .. U.Colors.textDim .. age .. U.Colors.endc
    elseif s == "NEAR" then
        return U.Colors.near .. "NEAR " .. U.Colors.textDim .. age .. U.Colors.endc
    elseif s == "CLOSE" then
        return U.Colors.close .. "CLOSE " .. U.Colors.textDim .. age .. U.Colors.endc
    end
    if st and st.lastCheckAt then
        return U.Colors.textDim .. "ok " .. U.FormatAge(now - st.lastCheckAt) .. U.Colors.endc
    end
    return U.Colors.textMute .. "wait" .. U.Colors.endc
end

function Con.Build()
    if mainFrame then return mainFrame end

    local f = CreateFrame("Frame", "SweepConsoleFrame", UIParent, "BackdropTemplate")
    f:SetSize(FRAME_W, FRAME_H)
    f:SetFrameStrata("HIGH")
    f:SetMovable(true)
    f:EnableMouse(true)
    f:SetClampedToScreen(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        if C.db then
            local pt, _, relPt, x, y = self:GetPoint(1)
            C.db.ui.point = pt
            C.db.ui.relPoint = relPt
            C.db.ui.x = x
            C.db.ui.y = y
        end
    end)
    T.ApplyOuterFrame(f)

    -- Restore saved position
    if C.db and C.db.ui then
        f:ClearAllPoints()
        f:SetPoint(C.db.ui.point or "CENTER", UIParent, C.db.ui.relPoint or "CENTER", C.db.ui.x or 260, C.db.ui.y or 40)
        if C.db.ui.scale then
            f:SetScale(C.db.ui.scale)
        end
    else
        f:SetPoint("CENTER", UIParent, "CENTER", 260, 40)
    end

    -- ========================================================================
    -- HEADER BAR (coin crest, title, status gem, keybind hint, ledger, close)
    -- ========================================================================
    local crestSlot, crestTex = T.CreateIconSlot(f, 22)
    crestSlot:SetPoint("TOPLEFT", 14, -12)
    crestTex:SetTexture("Interface\\Icons\\INV_Misc_Coin_02")

    local title = T.CreateText(f, 16, { 1.00, 0.84, 0.36, 1 }, "LEFT", "MIDDLE")
    title:SetPoint("LEFT", crestSlot, "RIGHT", 8, 0)
    title:SetText("SWEEP")

    local subtitle = T.CreateText(f, 10, { 0.72, 0.64, 0.50, 1 }, "LEFT", "MIDDLE")
    subtitle:SetPoint("LEFT", title, "RIGHT", 8, -1)
    subtitle:SetText("sniper console")

    local dotFrame = CreateFrame("Frame", nil, f, "BackdropTemplate")
    dotFrame:SetSize(11, 11)
    dotFrame:SetPoint("LEFT", subtitle, "RIGHT", 8, 0)
    T.ApplyBox(dotFrame, { 0.05, 0.04, 0.03, 0.95 }, { 0.68, 0.54, 0.28, 0.95 }, T.ROW_BACKDROP)
    local dot = dotFrame:CreateTexture(nil, "OVERLAY")
    dot:SetTexture("Interface\\Buttons\\WHITE8X8")
    dot:SetSize(5, 5)
    dot:SetPoint("CENTER", 0, 0)
    SetStatusDotColor(dot, false)
    f.statusDot = dot

    local closeBtn = T.CreateButton(f, "X", 22, 20, "default")
    closeBtn:SetPoint("TOPRIGHT", -14, -13)
    closeBtn:SetScript("OnClick", function() f:Hide() end)

    local ledgerBtn = T.CreateButton(f, "LEDGER", 70, 20, "gold")
    ledgerBtn:SetPoint("RIGHT", closeBtn, "LEFT", -6, 0)
    ledgerBtn:SetScript("OnClick", function() P.ToggleLedger(f) end)

    local mailBtn = T.CreateButton(f, "MAIL", 74, 20, "default")
    mailBtn:SetPoint("RIGHT", ledgerBtn, "LEFT", -6, 0)
    mailBtn:SetScript("OnClick", function() E.MailHelperClick() end)
    mailBtn:SetScript("OnEnter", function(self)
        if self:IsEnabled() then
            self:SetBackdropColor(self._hoverBg[1], self._hoverBg[2], self._hoverBg[3], self._hoverBg[4] or 1)
        end
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        local mailKey = U.GetKeybindLabel("SWEEP_MAIL")
        local intKey = U.GetKeybindLabel("INTERACTTARGET")
        GameTooltip:AddLine("Mailbox Helper", 1.00, 0.84, 0.36)
        GameTooltip:AddLine("Enables minimap mailbox tracking and soft-target interact.", 0.92, 0.88, 0.78, true)
        if E.mailboxInRange then
            GameTooltip:AddLine("Mailbox detected in front of you!", 0.35, 0.92, 0.50)
        end
        if intKey then
            GameTooltip:AddLine("Interact key: [" .. intKey .. "] (opens nearest faced mailbox)", 0.35, 0.92, 0.50)
        else
            GameTooltip:AddLine("Bind Interact With Target in Options > Keybindings.", 0.95, 0.82, 0.40, true)
        end
        if mailKey then
            GameTooltip:AddLine("Button keybind: [" .. mailKey .. "]", 0.82, 0.76, 0.62)
        else
            GameTooltip:AddLine("Tip: bind Mailbox Helper in Options > Keybindings > Sweep.", 0.72, 0.66, 0.54, true)
        end
        GameTooltip:Show()
    end)
    mailBtn:SetScript("OnLeave", function(self)
        self:SetBackdropColor(self._baseBg[1], self._baseBg[2], self._baseBg[3], self._baseBg[4] or 1)
        GameTooltip:Hide()
    end)
    f.mailBtn = mailBtn

    local toolsBtn = T.CreateButton(f, "TOOLS", 56, 20, "default")
    toolsBtn:SetPoint("RIGHT", mailBtn, "LEFT", -6, 0)
    toolsBtn:SetScript("OnClick", function() P.ToggleTools(f) end)

    local bindHint = T.CreateText(f, 9, { 0.84, 0.74, 0.52, 1 }, "RIGHT", "MIDDLE")
    bindHint:SetPoint("RIGHT", toolsBtn, "LEFT", -10, 0)
    f.bindHint = bindHint

    local headerSep = T.CreateDivider(f, false, 1)
    headerSep:SetPoint("TOPLEFT", 14, -39)
    headerSep:SetPoint("TOPRIGHT", -14, -39)

    -- ========================================================================
    -- ACTION + MODE TOGGLE ROW (horizontal toolbar)
    -- ========================================================================
    local actionBtn = T.CreateButton(f, "Open Auction House", 310, 32, "busy")
    actionBtn:SetPoint("TOPLEFT", 14, -45)
    actionBtn.label:SetFont(T.FONT, 12, "")
    actionBtn:SetScript("OnClick", function() E.ActionClick() end)
    actionBtn:SetScript("OnEnter", function(self)
        if self:IsEnabled() then
            self:SetBackdropColor(self._hoverBg[1], self._hoverBg[2], self._hoverBg[3], self._hoverBg[4] or 1)
        end
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        local key = U.GetKeybindLabel("SWEEP_ACTION")
        GameTooltip:AddLine("Sweep Action", 1.00, 0.84, 0.36)
        GameTooltip:AddLine("Click to get price / confirm purchase.", 0.92, 0.88, 0.78)
        if key then
            GameTooltip:AddLine("Bound key: " .. key, 0.35, 0.92, 0.50)
        else
            GameTooltip:AddLine("Faster: bind a key in Options > Keybindings > Sweep.", 0.95, 0.82, 0.40, true)
        end
        GameTooltip:Show()
    end)
    actionBtn:SetScript("OnLeave", function(self)
        self:SetBackdropColor(self._baseBg[1], self._baseBg[2], self._baseBg[3], self._baseBg[4] or 1)
        GameTooltip:Hide()
    end)
    f.actionBtn = actionBtn

    local releaseBtn = T.CreateButton(f, "Release", 68, 32, "red")
    releaseBtn:SetPoint("LEFT", actionBtn, "RIGHT", 6, 0)
    releaseBtn.label:SetFont(T.FONT, 11, "")
    releaseBtn:SetScript("OnClick", function() E.Release() end)
    f.releaseBtn = releaseBtn

    local actionSep = T.CreateDivider(f, true, 1)
    actionSep:SetPoint("TOPLEFT", f, "TOPLEFT", 404, -47)
    actionSep:SetHeight(28)

    local modeW = 80
    local modeGap = 4
    f.btnAutoScan = T.CreateToggleButton(f, "AUTO-SCAN", modeW, 26)
    f.btnAutoScan:SetPoint("TOPLEFT", 410, -48)
    f.btnAutoScan:SetScript("OnClick", function() E.ToggleMode("autoScan") end)

    f.btnSuggest = T.CreateToggleButton(f, "SUGGEST", modeW, 26)
    f.btnSuggest:SetPoint("LEFT", f.btnAutoScan, "RIGHT", modeGap, 0)
    f.btnSuggest:SetScript("OnClick", function() E.ToggleMode("suggest") end)
    f.btnSuggest:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:AddLine("Suggest Mode (Auto-Scan + Auto-Tune)", 1.00, 0.84, 0.36)
        GameTooltip:AddLine("Continuously scans and auto-applies ROI-driven maxPct suggestions.", 0.92, 0.88, 0.78, true)
        GameTooltip:AddLine("Respects Target ROI %, hard cap (85%), and never overwrites fixed max prices.", 0.76, 0.70, 0.58, true)
        GameTooltip:Show()
    end)
    f.btnSuggest:SetScript("OnLeave", function() GameTooltip:Hide() end)

    f.btnSkipScan = T.CreateToggleButton(f, "SKIP SCAN", modeW, 26)
    f.btnSkipScan:SetPoint("LEFT", f.btnSuggest, "RIGHT", modeGap, 0)
    f.btnSkipScan:SetScript("OnClick", function() E.ToggleMode("skipScan") end)

    f.btnLockOn = T.CreateToggleButton(f, "LOCK ON", modeW, 26)
    f.btnLockOn:SetPoint("LEFT", f.btnSkipScan, "RIGHT", modeGap, 0)
    f.btnLockOn:SetScript("OnClick", function() E.ToggleMode("lockOn") end)

    f.btnPost = T.CreateToggleButton(f, "POST", modeW, 26)
    f.btnPost:SetPoint("LEFT", f.btnLockOn, "RIGHT", modeGap, 0)
    f.btnPost:SetScript("OnClick", function() E.ToggleMode("post") end)

    -- Full-width recessed status bar
    local statusBar = CreateFrame("Frame", nil, f, "BackdropTemplate")
    statusBar:SetPoint("TOPLEFT", 14, -81)
    statusBar:SetSize(FRAME_W - 28, 20)
    T.ApplyBox(statusBar, { 0.06, 0.044, 0.030, 0.92 }, U.Colors.borderSoft, T.ROW_BACKDROP)

    local statusLine = T.CreateText(statusBar, 10, { 0.92, 0.86, 0.72, 1 }, "LEFT", "MIDDLE")
    statusLine:SetPoint("LEFT", 8, 0)
    statusLine:SetWidth(FRAME_W - 44)
    statusLine:SetText("Open the Auction House to start scanning.")
    f.statusLine = statusLine

    -- ========================================================================
    -- SNIPER BODY (Two-column horizontal dashboard)
    -- ========================================================================
    local sniperBody = CreateFrame("Frame", nil, f)
    sniperBody:SetPoint("TOPLEFT", 14, -106)
    sniperBody:SetSize(FRAME_W - 28, 284)
    f.sniperBody = sniperBody

    local LEFT_W = 398
    local RIGHT_X = 410
    local RIGHT_W = 402

    -- ------------------------------------------------------------------------
    -- LEFT COLUMN: Active Target | Session Stats | Live Feed
    -- ------------------------------------------------------------------------
    local targetPanel = CreateFrame("Frame", nil, sniperBody, "BackdropTemplate")
    targetPanel:SetPoint("TOPLEFT", 0, 0)
    targetPanel:SetSize(LEFT_W, 134)
    T.ApplyPanel(targetPanel, U.Colors.panel, U.Colors.border)

    local tpSlot, tpIcon = T.CreateIconSlot(targetPanel, 36)
    tpSlot:SetPoint("TOPLEFT", 10, -9)
    tpIcon:SetTexture("Interface\\Icons\\INV_Misc_QuestionMark")
    f.tpIcon = tpIcon

    local tpName = T.CreateText(targetPanel, 14, { 1.00, 0.92, 0.74, 1 }, "LEFT", "MIDDLE")
    tpName:SetPoint("LEFT", tpSlot, "RIGHT", 10, 0)
    tpName:SetWidth(232)
    tpName:SetText("Select an item")
    f.tpName = tpName

    local tpLock = T.CreateText(targetPanel, 10, { 0.98, 0.44, 0.34, 1 }, "RIGHT", "MIDDLE")
    tpLock:SetPoint("TOPRIGHT", -10, -14)
    tpLock:SetText("")
    f.tpLock = tpLock

    local tpPrices = T.CreateText(targetPanel, 10, nil, "LEFT", "MIDDLE")
    tpPrices:SetPoint("TOPLEFT", 10, -49)
    tpPrices:SetWidth(LEFT_W - 20)
    f.tpPrices = tpPrices

    local tpDepth = T.CreateText(targetPanel, 10, nil, "LEFT", "MIDDLE")
    tpDepth:SetPoint("TOPLEFT", 10, -64)
    tpDepth:SetWidth(LEFT_W - 20)
    f.tpDepth = tpDepth

    local tpTimers = T.CreateText(targetPanel, 10, nil, "LEFT", "MIDDLE")
    tpTimers:SetPoint("TOPLEFT", 10, -79)
    tpTimers:SetWidth(LEFT_W - 20)
    f.tpTimers = tpTimers

    local bigChart = BC.Create(targetPanel, 36, LEFT_W - 20, 32, true)
    bigChart:SetPoint("BOTTOMLEFT", 10, 7)
    f.bigChart = bigChart

    -- Session Stats Strip
    local statsBar = CreateFrame("Frame", nil, sniperBody, "BackdropTemplate")
    statsBar:SetPoint("TOPLEFT", 0, -140)
    statsBar:SetSize(LEFT_W, 38)
    T.ApplyBox(statsBar, U.Colors.panelAlt, U.Colors.borderSoft, T.ROW_BACKDROP)

    local statsTop = T.CreateText(statsBar, 9, { 0.90, 0.84, 0.72, 1 }, "LEFT", "MIDDLE")
    statsTop:SetPoint("TOPLEFT", 8, -6)
    statsTop:SetWidth(LEFT_W - 16)
    f.statsTop = statsTop

    local statsBot = T.CreateText(statsBar, 9, { 0.90, 0.84, 0.72, 1 }, "LEFT", "MIDDLE")
    statsBot:SetPoint("TOPLEFT", 8, -20)
    statsBot:SetWidth(LEFT_W - 16)
    f.statsBot = statsBot

    -- Live Feed Panel
    local feedHdr = T.CreateText(sniperBody, 10, { 0.94, 0.78, 0.38, 1 }, "LEFT", "MIDDLE")
    feedHdr:SetPoint("TOPLEFT", 2, -183)
    feedHdr:SetText("LIVE FEED")

    local clearFeedBtn = CreateFrame("Button", nil, sniperBody)
    clearFeedBtn:SetSize(36, 14)
    clearFeedBtn:SetPoint("TOPLEFT", LEFT_W - 38, -182)
    local clearFeedTxt = T.CreateText(clearFeedBtn, 9, { 0.72, 0.64, 0.50, 1 }, "RIGHT", "MIDDLE")
    clearFeedTxt:SetAllPoints()
    clearFeedTxt:SetText("clear")
    clearFeedBtn:SetScript("OnClick", function() E.ClearFeed() end)

    local feedPanel = CreateFrame("Frame", nil, sniperBody, "BackdropTemplate")
    feedPanel:SetPoint("TOPLEFT", 0, -198)
    feedPanel:SetSize(LEFT_W, 86)
    T.ApplyBox(feedPanel, { 0.055, 0.042, 0.028, 0.96 }, U.Colors.borderSoft, T.ROW_BACKDROP)
    f.feedOffset = 0
    f.feedRows = {}
    for i = 1, FEED_ROWS do
        local fs = T.CreateText(feedPanel, 9, nil, "LEFT", "MIDDLE")
        fs:SetPoint("TOPLEFT", 8, -5 - (i - 1) * 13)
        fs:SetWidth(LEFT_W - 16)
        f.feedRows[i] = fs
    end
    feedPanel:EnableMouseWheel(true)
    feedPanel:SetScript("OnMouseWheel", function(_, delta)
        local maxOff = math.max(0, #E.feed - FEED_ROWS)
        f.feedOffset = math.max(0, math.min(maxOff, f.feedOffset - delta))
        Con.Refresh()
    end)

    -- ------------------------------------------------------------------------
    -- RIGHT COLUMN: Watchlist (full height, roomy rows)
    -- ------------------------------------------------------------------------
    local wlHdr = T.CreateText(sniperBody, 10, { 0.94, 0.78, 0.38, 1 }, "LEFT", "MIDDLE")
    wlHdr:SetPoint("TOPLEFT", RIGHT_X + 2, -1)
    wlHdr:SetText("WATCHLIST")

    local wlCount = T.CreateText(sniperBody, 9, { 0.80, 0.72, 0.58, 1 }, "LEFT", "MIDDLE")
    wlCount:SetPoint("LEFT", wlHdr, "RIGHT", 8, 0)
    f.wlCount = wlCount

    local hideOffBtn = CreateFrame("Button", nil, sniperBody)
    hideOffBtn:SetSize(56, 14)
    hideOffBtn:SetPoint("LEFT", wlCount, "RIGHT", 10, 0)
    local hideOffTxt = T.CreateText(hideOffBtn, 9, { 0.48, 0.78, 0.96, 1 }, "LEFT", "MIDDLE")
    hideOffTxt:SetAllPoints()
    hideOffTxt:SetText("hide off")
    hideOffBtn:SetScript("OnClick", function()
        if C.db then
            C.db.ui.hideOff = not C.db.ui.hideOff
            f.wlOffset = 0
            Con.Refresh()
        end
    end)
    f.hideOffTxt = hideOffTxt

    local wlHint = T.CreateText(sniperBody, 9, { 0.68, 0.60, 0.48, 1 }, "RIGHT", "MIDDLE")
    wlHint:SetPoint("TOPRIGHT", -2, -1)
    wlHint:SetText("right-click: actions")

    local sortBtn = CreateFrame("Button", nil, sniperBody)
    sortBtn:SetSize(74, 14)
    sortBtn:SetPoint("LEFT", hideOffBtn, "RIGHT", 6, 0)
    local sortTxt = T.CreateText(sortBtn, 9, { 0.92, 0.78, 0.42, 1 }, "LEFT", "MIDDLE")
    sortTxt:SetAllPoints()
    local SORT_MODES = { "manual", "discount", "hit", "name" }
    sortBtn:SetScript("OnClick", function()
        if not C.db then return end
        local cur = C.db.ui.watchlistSort or "manual"
        local idx = 1
        for i, m in ipairs(SORT_MODES) do
            if m == cur then idx = i; break end
        end
        C.db.ui.watchlistSort = SORT_MODES[(idx % #SORT_MODES) + 1]
        Con.Refresh()
    end)
    f.sortTxt = sortTxt

    local wlPanel = CreateFrame("Frame", nil, sniperBody, "BackdropTemplate")
    wlPanel:SetPoint("TOPLEFT", RIGHT_X, -15)
    wlPanel:SetSize(RIGHT_W, 269)
    T.ApplyPanel(wlPanel, { 0.06, 0.045, 0.032, 0.95 }, U.Colors.borderSoft)
    f.wlOffset = 0
    f.wlRows = {}

    local rowH = 43
    for i = 1, WATCHLIST_ROWS do
        local row = CreateFrame("Button", nil, wlPanel, "BackdropTemplate")
        row:SetPoint("TOPLEFT", 4, -5 - (i - 1) * rowH)
        row:SetSize(RIGHT_W - 8, 41)
        row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        T.ApplyBox(row, U.Colors.panel, U.Colors.borderSoft, T.ROW_BACKDROP)

        local rHl = row:CreateTexture(nil, "HIGHLIGHT")
        rHl:SetTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight")
        rHl:SetPoint("TOPLEFT", 2, -2)
        rHl:SetPoint("BOTTOMRIGHT", -2, 2)
        rHl:SetBlendMode("ADD")
        rHl:SetAlpha(0.18)

        local cb = T.CreateCheckbox(row, 14)
        cb:SetPoint("LEFT", 6, 0)
        cb:SetScript("OnClick", function(self)
            local entry = row.entry
            if entry then
                entry.enabled = self:GetChecked() and true or false
                if not entry.enabled and E.lockItemID == entry.itemID then
                    E.lockItemID = nil
                    E.lockAttempts = 0
                end
                E.Notify()
            end
        end)
        row.cb = cb

        local iconSlot, icon = T.CreateIconSlot(row, 28)
        iconSlot:SetPoint("LEFT", cb, "RIGHT", 6, 0)
        row.icon = icon

        local nameTxt = T.CreateText(row, 11, nil, "LEFT", "MIDDLE")
        nameTxt:SetPoint("TOPLEFT", iconSlot, "TOPRIGHT", 8, -2)
        nameTxt:SetWidth(205)
        row.nameTxt = nameTxt

        local subTxt = T.CreateText(row, 9, nil, "LEFT", "MIDDLE")
        subTxt:SetPoint("BOTTOMLEFT", iconSlot, "BOTTOMRIGHT", 8, 2)
        subTxt:SetWidth(205)
        row.subTxt = subTxt

        local badge = T.CreateText(row, 9, nil, "RIGHT", "MIDDLE")
        badge:SetPoint("TOPRIGHT", -26, -6)
        badge:SetWidth(94)
        row.badge = badge

        local miniChart = BC.Create(row, 22, 92, 16, false)
        miniChart:SetPoint("BOTTOMRIGHT", -26, 4)
        row.miniChart = miniChart

        local gearBtn = CreateFrame("Button", nil, row)
        gearBtn:SetSize(18, 18)
        gearBtn:SetPoint("RIGHT", -5, 0)
        local gearTex = gearBtn:CreateTexture(nil, "ARTWORK")
        gearTex:SetTexture("Interface\\Buttons\\UI-OptionsButton")
        gearTex:SetVertexColor(0.96, 0.80, 0.34, 0.92)
        gearTex:SetAllPoints()
        gearBtn:SetScript("OnClick", function()
            if row.entry then
                P.ShowItemSettings(row.entry.itemID, f)
            end
        end)

        row:SetScript("OnClick", function(self, button)
            if not self.entry then return end
            if button == "RightButton" then
                P.ShowWatchlistMenu(self.entry, f)
            else
                E.SelectItem(self.entry.itemID)
            end
        end)

        f.wlRows[i] = row
    end

    wlPanel:EnableMouseWheel(true)
    wlPanel:SetScript("OnMouseWheel", function(_, delta)
        local filtered = Con.GetVisibleWatchlist()
        local maxOff = math.max(0, #filtered - WATCHLIST_ROWS)
        f.wlOffset = math.max(0, math.min(maxOff, f.wlOffset - delta))
        Con.Refresh()
    end)

    -- ========================================================================
    -- POST MODE PANEL (horizontal 2-column grid replacing sniper body)
    -- ========================================================================
    local postBody = CreateFrame("Frame", nil, f, "BackdropTemplate")
    postBody:SetPoint("TOPLEFT", 14, -106)
    postBody:SetSize(FRAME_W - 28, 284)
    T.ApplyPanel(postBody, U.Colors.panel, U.Colors.border)
    postBody:Hide()
    f.postBody = postBody

    local postTitle = T.CreateText(postBody, 12, { 1.00, 0.84, 0.38, 1 }, "LEFT", "MIDDLE")
    postTitle:SetPoint("TOPLEFT", 12, -10)
    postTitle:SetText("POST WATCHED COMMODITIES FROM BAGS")

    local postSub = T.CreateText(postBody, 9, { 0.74, 0.66, 0.54, 1 }, "LEFT", "MIDDLE")
    postSub:SetPoint("TOPLEFT", 12, -26)
    postSub:SetWidth(445)
    postSub:SetText("Copper precision. Scroll wheel to view more items.")
    f.postSub = postSub

    local DURATION_LABELS = { [1] = "12h", [2] = "24h", [3] = "48h" }

    local refreshPostBtn = T.CreateButton(postBody, "Refresh", 60, 22, "gold")
    refreshPostBtn:SetPoint("TOPRIGHT", -12, -10)
    refreshPostBtn:SetScript("OnClick", function() Con.RefreshPostPanel(true) end)

    local durBtn = T.CreateButton(postBody, DURATION_LABELS[2], 38, 22, "default")
    durBtn:SetPoint("RIGHT", refreshPostBtn, "LEFT", -5, 0)
    durBtn:SetScript("OnClick", function()
        if not C.db then return end
        local d = (tonumber(C.db.defaults.postDuration) or 2)
        d = (d % 3) + 1
        C.db.defaults.postDuration = d
        durBtn.label:SetText(DURATION_LABELS[d] or "24h")
    end)
    f.postDurBtn = durBtn

    local undercutBox = T.CreateInput(postBody, 48, 22, "0c")
    undercutBox:SetPoint("RIGHT", durBtn, "LEFT", -5, 0)
    local function SaveUndercut()
        if not C.db then return end
        local val = U.ParseMoneyInput(undercutBox:GetText())
        C.db.defaults.postUndercut = (val and val >= 0) and val or 0
        undercutBox:SetText(C.db.defaults.postUndercut > 0 and U.FormatMoneyShort(C.db.defaults.postUndercut) or "")
        E.bagsDirty = true
        Con.RefreshPostPanel(true)
    end
    undercutBox:SetScript("OnEnterPressed", function(self) SaveUndercut(); self:ClearFocus() end)
    undercutBox:SetScript("OnEditFocusLost", SaveUndercut)
    f.postUndercutBox = undercutBox

    local undercutLbl = T.CreateText(postBody, 9, { 0.80, 0.72, 0.58, 1 }, "RIGHT", "MIDDLE")
    undercutLbl:SetPoint("RIGHT", undercutBox, "LEFT", -4, 0)
    undercutLbl:SetText("Cut:")

    local undercutScanBtn = T.CreateButton(postBody, "Undercuts", 68, 22, "default")
    undercutScanBtn:SetPoint("RIGHT", undercutLbl, "LEFT", -6, 0)
    undercutScanBtn:SetScript("OnClick", function() E.QueryOwnedAuctions() end)
    f.undercutScanBtn = undercutScanBtn

    local postNextBtn = T.CreateButton(postBody, "Post Next", 68, 22, "green")
    postNextBtn:SetPoint("RIGHT", undercutScanBtn, "LEFT", -5, 0)
    postNextBtn:SetScript("OnClick", function() E.PostNextCandidate() end)
    f.postNextBtn = postNextBtn

    f.postOffset = 0
    postBody:EnableMouseWheel(true)
    postBody:SetScript("OnMouseWheel", function(_, delta)
        local cands = E.GetBagPostCandidates()
        local maxRow = math.max(0, math.ceil((#cands - POST_ROWS) / 2))
        f.postOffset = math.max(0, math.min(maxRow, (f.postOffset or 0) - delta))
        Con.RefreshPostPanel()
    end)

    f.postRows = {}
    for i = 1, POST_ROWS do
        local col = (i > 5) and 1 or 0
        local r = (i - 1) % 5
        local rowX = 10 + col * 402
        local rowY = -48 - r * 46

        local row = CreateFrame("Frame", nil, postBody, "BackdropTemplate")
        row:SetPoint("TOPLEFT", rowX, rowY)
        row:SetSize(390, 42)
        T.ApplyBox(row, U.Colors.panelAlt, U.Colors.borderSoft, T.ROW_BACKDROP)

        local iconSlot, icon = T.CreateIconSlot(row, 30)
        iconSlot:SetPoint("LEFT", 6, 0)
        row.icon = icon

        local name = T.CreateText(row, 11, nil, "LEFT", "MIDDLE")
        name:SetPoint("TOPLEFT", iconSlot, "TOPRIGHT", 8, -2)
        name:SetWidth(224)
        row.name = name

        local info = T.CreateText(row, 9, { 0.80, 0.72, 0.58, 1 }, "LEFT", "MIDDLE")
        info:SetPoint("BOTTOMLEFT", iconSlot, "BOTTOMRIGHT", 8, 2)
        info:SetWidth(224)
        row.info = info

        local postBtn = T.CreateButton(row, "Post", 58, 24, "green")
        postBtn:SetPoint("RIGHT", -6, 0)
        postBtn:SetScript("OnClick", function()
            if row.candidate then
                E.PostCommodity(row.candidate)
            end
        end)
        row.postBtn = postBtn

        local scanBtn = T.CreateButton(row, "Scan", 46, 24, "default")
        scanBtn:SetPoint("RIGHT", postBtn, "LEFT", -4, 0)
        scanBtn:SetScript("OnClick", function()
            if row.candidate then
                E.SendNextScan(row.candidate.itemID)
            end
        end)
        row.scanBtn = scanBtn

        local cancelBtn = T.CreateButton(row, "Cxl", 34, 24, "red")
        cancelBtn:SetPoint("RIGHT", scanBtn, "LEFT", -4, 0)
        cancelBtn:SetScript("OnClick", function()
            if row.undercutID then
                E.CancelOwnedAuction(row.undercutID)
            end
        end)
        cancelBtn:Hide()
        row.cancelBtn = cancelBtn

        row:Hide()
        f.postRows[i] = row
    end

    local postEmpty = T.CreateText(postBody, 10, { 0.70, 0.62, 0.50, 1 }, "CENTER", "MIDDLE")
    postEmpty:SetPoint("CENTER", 0, -10)
    postEmpty:SetText("No watched items found in your bags.")
    f.postEmpty = postEmpty

    -- ========================================================================
    -- BOTTOM ADD ITEM BAR
    -- ========================================================================
    local botSep = T.CreateDivider(f, false, 1)
    botSep:SetPoint("BOTTOMLEFT", 14, 41)
    botSep:SetPoint("BOTTOMRIGHT", -14, 41)

    local addLabel = T.CreateText(f, 10, { 0.96, 0.80, 0.36, 1 }, "LEFT", "MIDDLE")
    addLabel:SetPoint("BOTTOMLEFT", 16, 17)
    addLabel:SetText("Add item")

    local addInput = T.CreateInput(f, 626, 22, "name, itemID, or Shift-click")
    addInput:SetPoint("LEFT", addLabel, "RIGHT", 8, 0)
    f.addInput = addInput

    -- Autocomplete dropdown (opens upward above addInput so it never clips off-screen)
    local DROP_ROWS = 8
    local DROP_ROW_H = 22
    local dropFrame = CreateFrame("Frame", nil, f, "BackdropTemplate")
    dropFrame:SetPoint("BOTTOMLEFT", addInput, "TOPLEFT", 0, 3)
    dropFrame:SetSize(626, DROP_ROWS * DROP_ROW_H + 8)
    dropFrame:SetFrameLevel(f:GetFrameLevel() + 25)
    T.ApplyPanel(dropFrame, { 0.065, 0.048, 0.032, 0.98 }, U.Colors.borderGold)
    dropFrame:Hide()
    f.addDropdown = dropFrame

    local dropMatches = {}
    local dropIndex = 0
    local dropRows = {}
    local browseTimer = nil
    local lastQueuedQuery = nil

    local function HighlightMatch(name, matchStart, matchLen)
        if matchStart and matchLen and matchLen > 0 then
            local pre = name:sub(1, matchStart - 1)
            local mid = name:sub(matchStart, matchStart + matchLen - 1)
            local post = name:sub(matchStart + matchLen)
            return U.Colors.text .. pre .. U.Colors.gold .. mid .. U.Colors.text .. post .. U.Colors.endc
        end
        return U.Colors.text .. name .. U.Colors.endc
    end

    local function HideDropdown()
        dropFrame:Hide()
        dropIndex = 0
        dropMatches = {}
    end

    local function UpdateDropdownSelection()
        for i = 1, DROP_ROWS do
            local r = dropRows[i]
            if r and r:IsShown() then
                if i == dropIndex then
                    T.ApplyBox(r, { 0.28, 0.19, 0.07, 0.98 }, U.Colors.borderGold, T.ROW_BACKDROP)
                else
                    T.ApplyBox(r, { 0.085, 0.062, 0.042, 0.92 }, { 0.28, 0.22, 0.14, 0.45 }, T.ROW_BACKDROP)
                end
            end
        end
    end

    local function AddByIDOrInput(itemIDOrRaw)
        if itemIDOrRaw == nil then return end
        local entry, status = C.AddItem(itemIDOrRaw)
        if entry then
            addInput:SetText("")
            HideDropdown()
            addInput:ClearFocus()
            lastQueuedQuery = nil
            E.SelectItem(entry.itemID)
            if status == "added" and C_Item and C_Item.RequestLoadItemDataByID then
                pcall(C_Item.RequestLoadItemDataByID, entry.itemID)
            end
        end
    end

    for i = 1, DROP_ROWS do
        local row = CreateFrame("Button", nil, dropFrame, "BackdropTemplate")
        row:SetPoint("TOPLEFT", 4, -4 - (i - 1) * DROP_ROW_H)
        row:SetSize(618, DROP_ROW_H - 1)
        row:SetFrameLevel(dropFrame:GetFrameLevel() + 2)
        T.ApplyBox(row, { 0.085, 0.062, 0.042, 0.92 }, { 0.28, 0.22, 0.14, 0.45 }, T.ROW_BACKDROP)

        local icon = row:CreateTexture(nil, "ARTWORK")
        icon:SetSize(16, 16)
        icon:SetPoint("LEFT", 6, 0)
        icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        row.icon = icon

        local nameTxt = T.CreateText(row, 10, nil, "LEFT", "MIDDLE")
        nameTxt:SetPoint("LEFT", icon, "RIGHT", 6, 0)
        nameTxt:SetWidth(490)
        row.nameTxt = nameTxt

        local tagTxt = T.CreateText(row, 8, nil, "RIGHT", "MIDDLE")
        tagTxt:SetPoint("RIGHT", -8, 0)
        tagTxt:SetWidth(90)
        row.tagTxt = tagTxt

        row:SetScript("OnEnter", function()
            dropIndex = i
            UpdateDropdownSelection()
        end)
        row:SetScript("OnMouseDown", function()
            if row.match then
                AddByIDOrInput(row.match.itemID)
            end
        end)
        row:Hide()
        dropRows[i] = row
    end

    local function RefreshAddDropdown()
        if not addInput:HasFocus() then
            HideDropdown()
            return
        end
        local raw = U.Trim(addInput:GetText() or "")
        if raw == "" or raw:find("item:%d+") then
            HideDropdown()
            return
        end

        dropMatches = C.SearchKnownItems(raw, DROP_ROWS)
        if #dropMatches == 0 then
            HideDropdown()
            return
        end

        if dropIndex > #dropMatches then
            dropIndex = #dropMatches
        elseif dropIndex < 1 then
            dropIndex = 1
        end

        for i = 1, DROP_ROWS do
            local r = dropRows[i]
            local m = dropMatches[i]
            if m then
                r.match = m
                local iconTex = m.icon
                if not iconTex then
                    local meta = U.GetItemInfoSafe(m.itemID)
                    iconTex = meta and meta.texture
                    if meta and meta.name then
                        C.LearnKnownItem(m.itemID, meta.name, iconTex)
                    end
                end
                r.icon:SetTexture(iconTex or "Interface\\Icons\\INV_Misc_QuestionMark")
                r.nameTxt:SetText(HighlightMatch(m.name, m.matchStart, m.matchLen))
                if m.inWatchlist then
                    r.tagTxt:SetText(U.Colors.gold .. "watching" .. U.Colors.endc)
                elseif m.inBag then
                    r.tagTxt:SetText(U.Colors.buy .. "in bags" .. U.Colors.endc)
                else
                    r.tagTxt:SetText(U.Colors.textMute .. "#" .. m.itemID .. U.Colors.endc)
                end
                r:Show()
            else
                r.match = nil
                r:Hide()
            end
        end

        dropFrame:SetHeight(#dropMatches * DROP_ROW_H + 8)
        dropFrame:Show()
        UpdateDropdownSelection()
    end

    local function ScheduleBrowseQuery(raw)
        if browseTimer and browseTimer.Cancel then
            browseTimer:Cancel()
            browseTimer = nil
        end
        raw = U.Trim(raw or "")
        if not E.ahOpen or #raw < 2 or raw:match("^%d+$") or raw:find("item:%d+") or raw == lastQueuedQuery then
            return
        end
        if C_Timer and C_Timer.NewTimer then
            browseTimer = C_Timer.NewTimer(0.35, function()
                browseTimer = nil
                if addInput:HasFocus() and U.Trim(addInput:GetText() or "") == raw then
                    lastQueuedQuery = raw
                    E.QueueBrowseSearch(raw)
                end
            end)
        end
    end

    -- Support Shift-clicking items from bags/chat into the Add box
    hooksecurefunc("ChatEdit_InsertLink", function(text)
        if addInput:HasFocus() and text then
            addInput:SetText(text)
            HideDropdown()
        end
    end)

    local function DoAddItem()
        if dropFrame:IsShown() and dropIndex >= 1 and dropMatches[dropIndex] then
            AddByIDOrInput(dropMatches[dropIndex].itemID)
            return
        end
        local raw = addInput:GetText()
        if U.Trim(raw) == "" then return end
        AddByIDOrInput(raw)
    end

    addInput:HookScript("OnTextChanged", function(self, userInput)
        dropIndex = 0
        RefreshAddDropdown()
        if userInput then
            ScheduleBrowseQuery(self:GetText())
        end
    end)
    addInput:SetScript("OnEnterPressed", DoAddItem)
    addInput:SetScript("OnEscapePressed", function(self)
        if dropFrame:IsShown() then
            HideDropdown()
        else
            self:ClearFocus()
        end
    end)
    addInput:SetScript("OnTabPressed", function()
        if dropFrame:IsShown() and #dropMatches > 0 then
            local pick = dropMatches[math.max(1, dropIndex)]
            if pick then
                addInput:SetText(pick.name)
                addInput:SetCursorPosition(#pick.name)
                RefreshAddDropdown()
            end
        end
    end)
    addInput:SetScript("OnKeyDown", function(_, key)
        if not dropFrame:IsShown() or #dropMatches == 0 then return end
        if key == "DOWN" then
            dropIndex = (dropIndex % #dropMatches) + 1
            UpdateDropdownSelection()
        elseif key == "UP" then
            dropIndex = ((dropIndex - 2) % #dropMatches) + 1
            UpdateDropdownSelection()
        end
    end)
    addInput:SetScript("OnEditFocusLost", function()
        if C_Timer and C_Timer.After then
            C_Timer.After(0.12, function()
                if not dropFrame:IsMouseOver() and not addInput:HasFocus() then
                    HideDropdown()
                end
            end)
        else
            HideDropdown()
        end
    end)
    addInput:SetScript("OnEditFocusGained", function()
        RefreshAddDropdown()
    end)

    E.SubscribeBrowse(function()
        if addInput:HasFocus() then
            RefreshAddDropdown()
        end
    end)

    local addBtn = T.CreateButton(f, "Add", 110, 22, "red")
    addBtn:SetPoint("LEFT", addInput, "RIGHT", 8, 0)
    addBtn:SetScript("OnClick", DoAddItem)

    -- Refresh timers while shown
    local elapsed = 0
    f:SetScript("OnUpdate", function(_, dt)
        E.Tick()
        elapsed = elapsed + dt
        if elapsed >= 0.25 or E.dirty then
            elapsed = 0
            E.dirty = false
            Con.Refresh()
        end
    end)

    mainFrame = f
    E.Subscribe(function()
        E.dirty = true
        if P.RefreshLedger then P.RefreshLedger() end
        if P.RefreshTools then P.RefreshTools() end
    end)

    Con.CreateMinimapButton()
    Con.Refresh()
    return f
end

-- Draggable minimap button (left-click: console, right-click: ledger)
local minimapBtn
local function UpdateMinimapButtonPos()
    if not minimapBtn or not Minimap then return end
    local angle = math.rad((C.db and C.db.ui and C.db.ui.minimapAngle) or 220)
    local r = 80
    minimapBtn:ClearAllPoints()
    minimapBtn:SetPoint("CENTER", Minimap, "CENTER", math.cos(angle) * r, math.sin(angle) * r)
end

function Con.CreateMinimapButton()
    if minimapBtn or not Minimap then return minimapBtn end
    local b = CreateFrame("Button", "SweepMinimapButton", Minimap)
    b:SetSize(31, 31)
    b:SetFrameStrata("MEDIUM")
    b:SetFrameLevel(8)
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b:RegisterForDrag("LeftButton")

    local bg = b:CreateTexture(nil, "BACKGROUND")
    bg:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
    bg:SetSize(20, 20)
    bg:SetPoint("CENTER", 0, 0)

    local icon = b:CreateTexture(nil, "ARTWORK")
    icon:SetTexture("Interface\\Icons\\INV_Misc_Coin_02")
    icon:SetSize(18, 18)
    icon:SetPoint("CENTER", 0, 0)
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)

    local border = b:CreateTexture(nil, "OVERLAY")
    border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
    border:SetSize(52, 52)
    border:SetPoint("TOPLEFT", 0, 0)

    b:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")

    b:SetScript("OnClick", function(_, button)
        if button == "RightButton" then
            Con.Show()
            P.ToggleLedger(SweepConsoleFrame)
        else
            Con.Toggle()
        end
    end)
    b:SetScript("OnDragStart", function(self)
        self:SetScript("OnUpdate", function()
            local mx, my = Minimap:GetCenter()
            local cx, cy = GetCursorPosition()
            local s = Minimap:GetEffectiveScale() or 1
            cx, cy = cx / s, cy / s
            local deg = math.deg(math.atan2(cy - my, cx - mx))
            if C.db and C.db.ui then
                C.db.ui.minimapAngle = deg
            end
            UpdateMinimapButtonPos()
        end)
    end)
    b:SetScript("OnDragStop", function(self)
        self:SetScript("OnUpdate", nil)
    end)
    b:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:AddLine("SWEEP", 1.00, 0.84, 0.36)
        GameTooltip:AddLine("Left-click: Toggle console", 0.90, 0.84, 0.72)
        GameTooltip:AddLine("Right-click: Toggle Ledger", 0.90, 0.84, 0.72)
        GameTooltip:AddLine("Drag: Move around minimap", 0.72, 0.66, 0.54)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)

    minimapBtn = b
    UpdateMinimapButtonPos()
    return b
end

function Con.GetVisibleWatchlist()
    local out = {}
    if not C.db then return out end
    local hideOff = C.db.ui.hideOff
    for _, entry in ipairs(C.db.watchlist) do
        if not hideOff or entry.enabled then
            out[#out + 1] = entry
        end
    end
    if C.GetSortedWatchlistCopy then
        return C.GetSortedWatchlistCopy(out, C.db.ui.watchlistSort or "manual", E.itemStates, function(e, st)
            return (C.ComputeMaxPrice(e, st))
        end)
    end
    return out
end

function Con.RefreshPostPanel(forceBags)
    local f = mainFrame
    if not f or not f.postBody:IsShown() or not C.db then return end
    local now = U.Now()

    local durLabels = { [1] = "12h", [2] = "24h", [3] = "48h" }
    local d = tonumber(C.db.defaults.postDuration) or 2
    if f.postDurBtn then
        f.postDurBtn.label:SetText(durLabels[d] or "24h")
    end
    if f.postUndercutBox and not f.postUndercutBox:HasFocus() then
        local uc = tonumber(C.db.defaults.postUndercut) or 0
        f.postUndercutBox:SetText(uc > 0 and U.FormatMoneyShort(uc) or "")
    end

    local candidates = E.GetBagPostCandidates(forceBags)
    f.postEmpty:SetShown(#candidates == 0)

    if f.postSub then
        if E.ownedScannedAt then
            local ac, tv, uc = E.GetOwnedSummary()
            local ucCol = uc > 0 and U.Colors.lost or U.Colors.hit
            f.postSub:SetText(string.format("Active: %d (%s)  ·  %s%d undercut%s  ·  %d in bags",
                ac, U.FormatMoneyShort(tv), ucCol, uc, U.Colors.endc, #candidates))
        else
            f.postSub:SetText(string.format("Copper precision. %d item%s in bags (scroll for more).",
                #candidates, #candidates == 1 and "" or "s"))
        end
    end

    local maxOff = math.max(0, math.ceil((#candidates - POST_ROWS) / 2))
    f.postOffset = math.max(0, math.min(maxOff, f.postOffset or 0))
    local startIdx = (f.postOffset * 2) + 1

    local busyPosting = E.pendingPost ~= nil
    if f.postNextBtn then
        f.postNextBtn:SetEnabled(E.ahOpen and not busyPosting and #candidates > 0)
    end
    for i = 1, POST_ROWS do
        local row = f.postRows[i]
        local cand = candidates[startIdx + i - 1]
        if cand then
            row.candidate = cand
            local owned = E.ownedByItem and E.ownedByItem[cand.itemID] or nil
            local showCxl = owned and owned.canCancel and owned.undercutID ~= nil
            row.undercutID = showCxl and owned.undercutID or nil
            row.cancelBtn:SetShown(showCxl and true or false)
            row.name:SetWidth(showCxl and 184 or 224)
            row.info:SetWidth(showCxl and 184 or 224)

            row.icon:SetTexture(cand.icon or "Interface\\Icons\\INV_Misc_QuestionMark")
            local nm = cand.name or ("#" .. cand.itemID)
            if cand.tag and cand.tag ~= "" then
                nm = nm .. " " .. U.Colors.tag .. cand.tag .. U.Colors.endc
            end
            if owned and owned.isUndercut then
                nm = nm .. " " .. U.Colors.lost .. "[UC]" .. U.Colors.endc
            end
            row.name:SetText(nm .. U.Colors.textDim .. "  x" .. cand.qty .. U.Colors.endc)
            if cand.postPrice and cand.postPrice > 0 then
                local srcText
                if cand.priceSource == "low" then
                    local age = cand.lastCheckAt and (now - cand.lastCheckAt) or nil
                    if age and age > 120 then
                        srcText = U.Colors.near .. "low " .. U.FormatAge(age) .. U.Colors.endc
                    elseif age then
                        srcText = U.Colors.hit .. "low " .. U.FormatAge(age) .. U.Colors.endc
                    else
                        srcText = U.Colors.textDim .. "low" .. U.Colors.endc
                    end
                elseif cand.clampedToFloor then
                    srcText = U.Colors.near .. "floor cap" .. U.Colors.endc
                else
                    srcText = U.Colors.textMute .. (cand.priceSource or "floor") .. U.Colors.endc
                end
                row.info:SetText(string.format("%s@%s %s(%s)%s  %s",
                    U.Colors.textDim, U.Colors.endc .. U.FormatMoneyShort(cand.postPrice),
                    U.Colors.textMute, srcText, U.Colors.endc,
                    U.FormatMoneyShort(cand.postPrice * cand.qty)))
                if busyPosting then
                    row.postBtn:Disable()
                else
                    row.postBtn:Enable()
                end
            else
                row.info:SetText(U.Colors.lost .. "Scan or set Floor in settings" .. U.Colors.endc)
                row.postBtn:Disable()
            end
            row.scanBtn:SetEnabled(E.ahOpen and E.state == E.STATE_IDLE)
            row:Show()
        else
            row.candidate = nil
            row:Hide()
        end
    end
end

function Con.Refresh()
    local f = mainFrame
    if not f or not f:IsShown() or not C.db then return end
    local now = U.Now()

    -- Status dot & bind hint
    SetStatusDotColor(f.statusDot, E.ahOpen and (C.db.modes.autoScan or C.db.modes.suggest))
    local key = U.GetKeybindLabel("SWEEP_ACTION")
    f.bindHint:SetText(key and ("[" .. key .. "]") or "")

    -- Mailbox helper button state
    if f.mailBtn then
        if E.mailboxInRange then
            local intKey = U.GetKeybindLabel("INTERACTTARGET")
            f.mailBtn.label:SetText(intKey and ("MAIL [" .. intKey .. "]") or "MAIL!")
            f.mailBtn:SetStyle(
                { 0.08, 0.30, 0.14, 0.98 },
                { 0.44, 0.86, 0.48, 1.00 },
                { 0.12, 0.40, 0.20, 0.98 },
                { 0.88, 1.00, 0.86, 1.00 }
            )
        else
            f.mailBtn.label:SetText("MAIL")
            f.mailBtn:SetStyle(
                { 0.15, 0.11, 0.07, 0.96 },
                { 0.56, 0.44, 0.25, 0.95 },
                { 0.24, 0.18, 0.11, 0.98 },
                { 0.88, 0.80, 0.64, 1.00 }
            )
        end
    end

    -- Big Action Button (warm Warcraft state colors)
    local btnLabel, btnEnabled, btnKind = E.GetButtonInfo()
    f.actionBtn.label:SetText(btnLabel)
    f.actionBtn:SetEnabled(btnEnabled)
    if btnKind == "confirm" then
        f.actionBtn:SetStyle({ 0.08, 0.34, 0.16, 0.98 }, { 0.42, 0.88, 0.48, 1.00 }, { 0.12, 0.44, 0.22, 0.98 }, { 0.90, 1.00, 0.88, 1 })
    elseif btnKind == "hit" then
        f.actionBtn:SetStyle({ 0.38, 0.18, 0.06, 0.98 }, U.Colors.borderGold, { 0.48, 0.24, 0.08, 0.98 }, { 1.00, 0.92, 0.62, 1 })
    elseif btnKind == "skip" then
        f.actionBtn:SetStyle({ 0.28, 0.20, 0.06, 0.98 }, U.Colors.borderGold, { 0.38, 0.27, 0.09, 0.98 }, { 1.00, 0.88, 0.50, 1 })
    elseif btnKind == "scanning" then
        f.actionBtn:SetStyle({ 0.18, 0.14, 0.09, 0.98 }, U.Colors.border, { 0.26, 0.20, 0.13, 0.98 }, { 0.90, 0.82, 0.66, 1 })
    elseif btnKind == "busy" then
        f.actionBtn:SetStyle({ 0.16, 0.14, 0.12, 0.96 }, { 0.42, 0.36, 0.26, 1 }, { 0.16, 0.14, 0.12, 0.96 }, { 0.64, 0.58, 0.48, 1 })
    else
        f.actionBtn:SetStyle({ 0.15, 0.11, 0.07, 0.96 }, U.Colors.border, { 0.24, 0.18, 0.11, 0.98 }, { 0.90, 0.82, 0.66, 1 })
    end

    f.statusLine:SetText(E.statusText or "")

    -- Mode buttons
    f.btnAutoScan:SetActive(C.db.modes.autoScan)
    if f.btnSuggest then f.btnSuggest:SetActive(C.db.modes.suggest) end
    f.btnSkipScan:SetActive(C.db.modes.skipScan)
    f.btnLockOn:SetActive(C.db.modes.lockOn)
    f.btnPost:SetActive(C.db.modes.post)

    -- Toggle between sniper body and POST panel
    local isPost = C.db.modes.post
    f.sniperBody:SetShown(not isPost)
    f.postBody:SetShown(isPost)
    if isPost then
        Con.RefreshPostPanel()
        return
    end

    -- Active Target Panel
    local dispID = E.GetDisplayItemID()
    local dispEntry = dispID and C.GetItemEntry(dispID) or nil
    if dispEntry then
        local st = E.GetItemState(dispEntry.itemID)
        local maxPrice, floor, floorSrc = C.ComputeMaxPrice(dispEntry, st)
        local info = not dispEntry.icon and U.GetItemInfoSafe(dispEntry.itemID) or nil
        if info then
            dispEntry.icon = info.texture
            if not dispEntry.name or dispEntry.name:match("^Item #") then
                dispEntry.name = info.name
            end
        end
        f.tpIcon:SetTexture(dispEntry.icon or "Interface\\Icons\\INV_Misc_QuestionMark")
        f.tpName:SetText(dispEntry.name or ("Item #" .. dispEntry.itemID))

        if E.lockItemID == dispEntry.itemID then
            f.tpLock:SetText(string.format("LOCKED %d/%d", E.lockAttempts, C.db.defaults.lockMaxAttempts or 8))
        else
            f.tpLock:SetText("")
        end

        local pctStr = (dispEntry.maxPriceOverride and dispEntry.maxPriceOverride > 0)
            and "fixed"
            or (tostring(dispEntry.maxPct or C.db.defaults.maxPct) .. "%")
        local lowStr
        if st.lastLow and st.lastLow > 0 then
            local diffPct = maxPrice > 0 and ((st.lastLow - maxPrice) / maxPrice) or 0
            local col = (maxPrice > 0 and st.lastLow <= maxPrice) and U.Colors.hit or U.Colors.close
            lowStr = string.format("%sLow%s %s %s%s%s",
                U.Colors.textDim, U.Colors.endc,
                U.FormatMoney(st.lastLow),
                col, U.FormatPct(diffPct, true), U.Colors.endc)
        else
            lowStr = U.Colors.textDim .. "Low " .. U.Colors.textMute .. "-" .. U.Colors.endc
        end

        local srcTag = ""
        if floorSrc == "Auctionator" or floorSrc == "TSM" or floorSrc == "seen" or floorSrc == "cached" then
            srcTag = U.Colors.textMute .. " (" .. floorSrc .. ")" .. U.Colors.endc
        end
        f.tpPrices:SetText(string.format("%sMax%s %s %s%s%s   %sFloor%s %s%s   %s",
            U.Colors.textDim, U.Colors.endc, maxPrice > 0 and U.FormatMoney(maxPrice) or (U.Colors.textMute .. "-" .. U.Colors.endc),
            U.Colors.textDim, pctStr, U.Colors.endc,
            U.Colors.textDim, U.Colors.endc, floor > 0 and U.FormatMoney(floor) or (U.Colors.textMute .. "unset" .. U.Colors.endc),
            srcTag,
            lowStr))

        local agoStr = st.lastCheckAt and (U.FormatAge(now - st.lastCheckAt) .. " ago") or "never"
        f.tpDepth:SetText(string.format(
            "%sUnder max%s %s%d%s/%d  %swithin %d%%%s %s%d%s  %swithin %d%%%s %s%d%s   %s%s%s",
            U.Colors.textDim, U.Colors.endc,
            st.underMaxQty > 0 and U.Colors.hit or U.Colors.text, st.underMaxQty or 0, U.Colors.endc, dispEntry.targetQty or 10,
            U.Colors.textDim, C.db.defaults.nearPct or 5, U.Colors.endc, U.Colors.near, st.within5Qty or 0, U.Colors.endc,
            U.Colors.textDim, C.db.defaults.closePct or 10, U.Colors.endc, U.Colors.close, st.within10Qty or 0, U.Colors.endc,
            U.Colors.textMute, agoStr, U.Colors.endc))

        f.tpTimers:SetText(string.format(
            "%sHit%s %s   %sNear%s %s   %sClose%s %s   %sBuy%s %s",
            U.Colors.hit, U.Colors.endc, st.lastHitAt and U.FormatAge(now - st.lastHitAt) or "-",
            U.Colors.near, U.Colors.endc, st.lastNearAt and U.FormatAge(now - st.lastNearAt) or "-",
            U.Colors.close, U.Colors.endc, st.lastCloseAt and U.FormatAge(now - st.lastCloseAt) or "-",
            U.Colors.buy, U.Colors.endc, st.lastBuyAt and U.FormatAge(now - st.lastBuyAt) or "-"))

        f.bigChart:SetHistory(st.history, false)
    else
        f.tpIcon:SetTexture("Interface\\Icons\\INV_Misc_QuestionMark")
        f.tpName:SetText("Add an item below")
        f.tpLock:SetText("")
        f.tpPrices:SetText("")
        f.tpDepth:SetText("")
        f.tpTimers:SetText("")
        f.bigChart:SetHistory({}, true)
    end

    -- Session Stats Bar
    local uptime, perMin, roi = E.GetSessionStats()
    local s = E.session
    f.statsTop:SetText(string.format(
        "%sup%s %s   %d %schecks%s  %d/min   %ssearch%s %d  %sprice%s %d  %sbuy%s %d %sms%s",
        U.Colors.textDim, U.Colors.endc, U.FormatUptime(uptime),
        s.checks, U.Colors.textDim, U.Colors.endc, perMin,
        U.Colors.textDim, U.Colors.endc, math.floor(s.searchMs + 0.5),
        U.Colors.textDim, U.Colors.endc, math.floor(s.priceMs + 0.5),
        U.Colors.textDim, U.Colors.endc, math.floor(s.buyMs + 0.5), U.Colors.textDim, U.Colors.endc))

    local profCol = s.estProfit >= 0 and U.Colors.hit or U.Colors.lost
    f.statsBot:SetText(string.format(
        "%sHit %d%s  %sNear %d%s  %sClose %d%s  %sLost %d%s  %sBought %d%s  %s  %sest %s%s %s%s",
        U.Colors.hit, s.hits, U.Colors.endc,
        U.Colors.near, s.nears, U.Colors.endc,
        U.Colors.close, s.closes, U.Colors.endc,
        U.Colors.lost, s.losts, U.Colors.endc,
        U.Colors.buy, s.boughtQty, U.Colors.endc,
        U.FormatMoneyShort(s.spent),
        profCol, s.estProfit >= 0 and "+" or "", U.FormatMoneyShort(s.estProfit),
        U.FormatPct(roi, true), U.Colors.endc))

    -- Live Feed
    for i = 1, FEED_ROWS do
        local fs = f.feedRows[i]
        local item = E.feed[i + f.feedOffset]
        if item then
            fs:SetText(string.format("%s%s%s %s%s%s  %s",
                U.Colors.textMute, U.FormatAge(now - item.ts), U.Colors.endc,
                FeedKindColor(item.kind), item.kind, U.Colors.endc,
                item.text))
        else
            fs:SetText("")
        end
    end

    -- Watchlist
    local onCount, totalCount = C.CountEnabled()
    f.wlCount:SetText(string.format("%d/%d on", onCount, totalCount))
    f.hideOffTxt:SetText(C.db.ui.hideOff and "show off" or "hide off")
    if f.sortTxt then
        f.sortTxt:SetText("sort:" .. (C.db.ui.watchlistSort or "manual"))
    end

    local visible = Con.GetVisibleWatchlist()
    local selectedID = E.GetDisplayItemID()
    for i = 1, WATCHLIST_ROWS do
        local row = f.wlRows[i]
        local entry = visible[i + f.wlOffset]
        if entry then
            row.entry = entry
            local st = E.GetItemState(entry.itemID)
            local maxPrice = C.ComputeMaxPrice(entry, st)

            local info = not entry.icon and U.GetItemInfoSafe(entry.itemID) or nil
            if info then
                entry.icon = info.texture
                if not entry.name or entry.name:match("^Item #") then
                    entry.name = info.name
                end
            end

            row.cb:SetChecked(entry.enabled and true or false)
            row.icon:SetTexture(entry.icon or "Interface\\Icons\\INV_Misc_QuestionMark")
            row.icon:SetDesaturated(not entry.enabled)

            local titleCol = entry.enabled and U.Colors.text or U.Colors.textMute
            local nameStr = titleCol .. (entry.name or ("Item #" .. entry.itemID)) .. U.Colors.endc
            if entry.tag and entry.tag ~= "" then
                nameStr = nameStr .. " " .. U.Colors.tag .. entry.tag .. U.Colors.endc
            end
            if entry.enabled and E.GetFloorDrift then
                local _, drifting = E.GetFloorDrift(entry)
                if drifting then
                    nameStr = nameStr .. " " .. U.Colors.close .. "[!]" .. U.Colors.endc
                end
            end
            row.nameTxt:SetText(nameStr)

            local pctStr = (entry.maxPriceOverride and entry.maxPriceOverride > 0)
                and "fix"
                or (tostring(entry.maxPct or C.db.defaults.maxPct) .. "%")
            local lowPart
            if st.lastLow and st.lastLow > 0 then
                local diffPct = maxPrice > 0 and ((st.lastLow - maxPrice) / maxPrice) or 0
                local lc = (maxPrice > 0 and st.lastLow <= maxPrice) and U.Colors.hit or (entry.enabled and U.Colors.close or U.Colors.textMute)
                lowPart = string.format("%slow%s %s %s%s%s",
                    U.Colors.textMute, U.Colors.endc,
                    U.FormatMoneyShort(st.lastLow),
                    lc, U.FormatPct(diffPct, true), U.Colors.endc)
            else
                lowPart = U.Colors.textMute .. "low -" .. U.Colors.endc
            end

            row.subTxt:SetText(string.format("%smax%s %s %s%s%s  %s",
                U.Colors.textMute, U.Colors.endc,
                maxPrice > 0 and U.FormatMoneyShort(maxPrice) or "-",
                U.Colors.textMute, pctStr, U.Colors.endc,
                lowPart))

            row.badge:SetText(StatusBadge(st, entry, now))
            row.miniChart:SetHistory(st.history, not entry.enabled)

            if entry.itemID == selectedID and entry.enabled then
                T.ApplyBox(row, U.Colors.panelHit, { 0.88, 0.66, 0.24, 0.95 }, T.ROW_BACKDROP)
            elseif not entry.enabled then
                T.ApplyBox(row, { 0.068, 0.052, 0.038, 0.82 }, { 0.28, 0.22, 0.14, 0.55 }, T.ROW_BACKDROP)
            else
                T.ApplyBox(row, U.Colors.panel, U.Colors.borderSoft, T.ROW_BACKDROP)
            end

            row:Show()
        else
            row.entry = nil
            row:Hide()
        end
    end
end

function Con.Show()
    local f = Con.Build()
    f:Show()
    Con.Refresh()
end

function Con.Hide()
    if mainFrame then
        mainFrame:Hide()
    end
end

function Con.Toggle()
    local f = Con.Build()
    if f:IsShown() then
        f:Hide()
    else
        f:Show()
        Con.Refresh()
    end
end

function Con.IsShown()
    return mainFrame and mainFrame:IsShown() or false
end
