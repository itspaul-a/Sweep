local ADDON_NAME, ns = ...
ns.Popups = ns.Popups or {}
local P = ns.Popups
local U = ns.Util
local C = ns.Config
local T = ns.Theme
local E = ns.Engine

-- ============================================================================
-- Per-Item Settings Popup (Horizontal 2-Column Fantasy Layout)
-- ============================================================================

local settingsFrame

local function CreateField(parent, x, y, labelText, placeholder)
    local lbl = T.CreateText(parent, 10, { 0.82, 0.74, 0.58, 1 }, "LEFT", "MIDDLE")
    lbl:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    lbl:SetWidth(98)
    lbl:SetText(labelText)

    local box = T.CreateInput(parent, 108, 22, placeholder)
    box:SetPoint("LEFT", lbl, "RIGHT", 4, 0)
    return box
end

function P.ShowItemSettings(itemID, anchor)
    local entry = C.GetItemEntry(itemID)
    if not entry then return end

    if not settingsFrame then
        local f = CreateFrame("Frame", "SweepItemSettingsFrame", UIParent, "BackdropTemplate")
        f:SetSize(464, 294)
        f:SetFrameStrata("DIALOG")
        f:SetMovable(true)
        f:EnableMouse(true)
        f:RegisterForDrag("LeftButton")
        f:SetScript("OnDragStart", f.StartMoving)
        f:SetScript("OnDragStop", f.StopMovingOrSizing)
        f:SetClampedToScreen(true)
        T.ApplyOuterFrame(f)

        local title = T.CreateText(f, 13, { 1.00, 0.84, 0.36, 1 }, "LEFT", "MIDDLE")
        title:SetPoint("TOPLEFT", 16, -15)
        title:SetWidth(380)
        f.title = title

        local closeBtn = T.CreateButton(f, "X", 22, 20, "default")
        closeBtn:SetPoint("TOPRIGHT", -12, -12)
        closeBtn:SetScript("OnClick", function() f:Hide() end)

        local div = T.CreateDivider(f, false, 1)
        div:SetPoint("TOPLEFT", 14, -38)
        div:SetPoint("TOPRIGHT", -14, -38)

        local hint = T.CreateText(f, 9, { 0.72, 0.65, 0.52, 1 }, "LEFT", "MIDDLE")
        hint:SetPoint("TOPLEFT", 16, -45)
        hint:SetWidth(432)
        hint:SetText("Money format: 4s96c, 1g25s, or 0 for auto floor")

        -- Column 1 (left)
        f.floorBox    = CreateField(f, 16,  -66,  "Floor override:", "auto")
        f.maxPctBox   = CreateField(f, 16,  -95,  "Max % of floor:", "75")
        f.maxFixedBox = CreateField(f, 16,  -124, "Fixed Max price:", "0 (use %)")
        f.targetBox   = CreateField(f, 16,  -153, "Target qty (X/N):", "10")

        -- Column 2 (right)
        f.minQtyBox   = CreateField(f, 238, -66,  "Min trigger qty:", "1")
        f.maxBuyBox   = CreateField(f, 238, -95,  "Max sweep qty:", "200")
        f.tagBox      = CreateField(f, 238, -124, "Tag (e.g. bank):", "")
        f.postPctBox  = CreateField(f, 238, -153, "Post floor %:", "100")
        f.groupBox    = CreateField(f, 16,  -182, "Group (profile):", "e.g. Herbs")

        -- Suggest Mode strip (read-only recommendation + one-click Apply)
        local sugBox = CreateFrame("Frame", nil, f, "BackdropTemplate")
        sugBox:SetPoint("TOPLEFT", 16, -212)
        sugBox:SetSize(432, 30)
        T.ApplyBox(sugBox, { 0.085, 0.064, 0.042, 0.96 }, U.Colors.borderSoft, T.ROW_BACKDROP)

        local sugTxt = T.CreateText(sugBox, 9, { 0.88, 0.82, 0.68, 1 }, "LEFT", "MIDDLE")
        sugTxt:SetPoint("LEFT", 8, 0)
        sugTxt:SetWidth(346)
        f.sugTxt = sugTxt

        local sugApply = T.CreateButton(sugBox, "Apply", 64, 20, "gold")
        sugApply:SetPoint("RIGHT", -6, 0)
        sugApply:SetScript("OnClick", function()
            if f._suggestedPct then
                f.maxPctBox:SetText(tostring(f._suggestedPct))
                f.maxFixedBox:SetText("")
                U.Print(string.format("Applied suggested %d%% (click Save to confirm).", f._suggestedPct))
            end
        end)
        f.sugApply = sugApply

        local bDiv = T.CreateDivider(f, false, 1)
        bDiv:SetPoint("BOTTOMLEFT", 14, 46)
        bDiv:SetPoint("BOTTOMRIGHT", -14, 46)

        local saveBtn = T.CreateButton(f, "Save", 136, 24, "green")
        saveBtn:SetPoint("BOTTOMLEFT", 16, 14)

        local removeBtn = T.CreateButton(f, "Remove", 136, 24, "red")
        removeBtn:SetPoint("BOTTOMRIGHT", -16, 14)

        saveBtn:SetScript("OnClick", function()
            local e = C.GetItemEntry(f.itemID)
            if not e then f:Hide(); return end

            local floorVal = U.ParseMoneyInput(f.floorBox:GetText())
            e.manualFloor = (floorVal and floorVal > 0) and floorVal or 0

            local maxPct = tonumber(f.maxPctBox:GetText())
            if maxPct and maxPct > 0 and maxPct <= 500 then
                e.maxPct = maxPct
            end

            local fixedVal = U.ParseMoneyInput(f.maxFixedBox:GetText())
            e.maxPriceOverride = (fixedVal and fixedVal > 0) and fixedVal or 0

            local tq = tonumber(f.targetBox:GetText())
            if tq and tq >= 1 then e.targetQty = math.floor(tq) end

            local mq = tonumber(f.minQtyBox:GetText())
            if mq and mq >= 1 then e.minQty = math.floor(mq) end

            local mb = tonumber(f.maxBuyBox:GetText())
            if mb and mb >= 1 then e.maxBuyQty = math.floor(mb) end

            e.tag = U.Trim(f.tagBox:GetText() or "")
            e.group = U.Trim(f.groupBox:GetText() or "")

            local pp = tonumber(f.postPctBox:GetText())
            if pp and pp > 0 and pp <= 500 then e.postFloorPct = pp end

            E.Notify()
            f:Hide()
        end)

        removeBtn:SetScript("OnClick", function()
            if f.itemID then
                C.RemoveItem(f.itemID)
                E.Notify()
            end
            f:Hide()
        end)

        f:Hide()
        settingsFrame = f
    end

    settingsFrame.itemID = itemID
    settingsFrame.title:SetText(entry.name or ("Item #" .. itemID))
    settingsFrame.floorBox:SetText((entry.manualFloor and entry.manualFloor > 0) and U.FormatMoneyShort(entry.manualFloor) or "")
    settingsFrame.maxPctBox:SetText(tostring(entry.maxPct or C.db.defaults.maxPct))
    settingsFrame.maxFixedBox:SetText((entry.maxPriceOverride and entry.maxPriceOverride > 0) and U.FormatMoneyShort(entry.maxPriceOverride) or "")
    settingsFrame.targetBox:SetText(tostring(entry.targetQty or C.db.defaults.targetQty))
    settingsFrame.minQtyBox:SetText(tostring(entry.minQty or C.db.defaults.minQty))
    settingsFrame.maxBuyBox:SetText(tostring(entry.maxBuyQty or C.db.defaults.maxBuyQty))
    settingsFrame.tagBox:SetText(entry.tag or "")
    settingsFrame.groupBox:SetText(entry.group or "")
    settingsFrame.postPctBox:SetText(tostring(entry.postFloorPct or 100))

    local sug = C.ComputeSuggestedMaxPct(entry, E.GetItemState(itemID))
    if sug then
        settingsFrame._suggestedPct = sug.suggestedPct
        local dCol = sug.deltaPct == 0 and U.Colors.hit or (sug.deltaPct > 0 and U.Colors.buy or U.Colors.near)
        local dStr = sug.deltaPct == 0 and "match" or ((sug.deltaPct > 0 and "+" or "") .. sug.deltaPct .. "%")
        settingsFrame.sugTxt:SetText(string.format(
            "%sSuggest %d%%%s (%s) · %s · %s net ROI · ref %s · %s",
            U.Colors.gold, sug.suggestedPct, U.Colors.endc,
            U.FormatMoneyShort(sug.suggestedMax),
            dCol .. dStr .. U.Colors.endc,
            U.Colors.hit .. U.FormatPct(sug.estROI, true) .. U.Colors.endc,
            sug.refSource, sug.confidence))
        settingsFrame.sugApply:Enable()
    else
        settingsFrame._suggestedPct = nil
        settingsFrame.sugTxt:SetText(U.Colors.textMute .. "Suggest: set a Floor or scan to gather 4H candle data." .. U.Colors.endc)
        settingsFrame.sugApply:Disable()
    end

    settingsFrame:ClearAllPoints()
    if anchor then
        settingsFrame:SetPoint("CENTER", anchor, "CENTER", 0, 0)
    else
        settingsFrame:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
    end
    settingsFrame:Show()
end

-- ============================================================================
-- Ledger Window (History, Progress Over Time, Best Times to Scan)
-- ============================================================================

local ledgerFrame
local LEDGER_ROWS = 16
local MAX_DAILY_BARS = 30
local MAX_CANDLES = 32
local RECENT_DAY_ROWS = 4
local TOP_HOUR_ROWS = 3

local function AttachBarHover(barFrame, tooltipFn)
    barFrame:EnableMouse(true)
    barFrame:SetScript("OnEnter", function(self)
        if self._hl then self._hl:Show() end
        if self._data and tooltipFn then
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            tooltipFn(self._data)
            GameTooltip:Show()
        end
    end)
    barFrame:SetScript("OnLeave", function(self)
        if self._hl then self._hl:Hide() end
        GameTooltip:Hide()
    end)
end

local function DisarmClearConfirm(btn)
    if not btn then return end
    btn._confirmArmed = false
    if btn._baseLabel then
        btn.label:SetText(btn._baseLabel)
    end
end

local function ArmOrRunClear(btn, actionFn)
    if not btn._confirmArmed then
        btn._confirmArmed = true
        btn._baseLabel = btn.label:GetText()
        btn.label:SetText("Confirm?")
        if C_Timer and C_Timer.After then
            local stamp = U.Now()
            btn._confirmStamp = stamp
            C_Timer.After(3.0, function()
                if btn._confirmArmed and btn._confirmStamp == stamp then
                    DisarmClearConfirm(btn)
                end
            end)
        end
        return
    end
    DisarmClearConfirm(btn)
    actionFn()
end

local function SetActiveTab(f, tabKey)
    f.activeTab = tabKey
    DisarmClearConfirm(f.clearBtn)
    f.tabHistory:SetActive(tabKey == "history")
    f.tabProgress:SetActive(tabKey == "progress")
    f.tabBest:SetActive(tabKey == "best")
    f.tabGold:SetActive(tabKey == "gold")
    f.tabChart:SetActive(tabKey == "chart")

    f.historyPanel:SetShown(tabKey == "history")
    f.progressPanel:SetShown(tabKey == "progress" and not f.showLeaderboard)
    if f.leaderboardPanel then
        f.leaderboardPanel:SetShown(tabKey == "progress" and f.showLeaderboard == true)
    end
    f.bestPanel:SetShown(tabKey == "best")
    f.goldPanel:SetShown(tabKey == "gold")
    f.chartPanel:SetShown(tabKey == "chart")

    local showRange = ((tabKey == "progress" and not f.showLeaderboard) or tabKey == "gold")
    for _, btn in pairs(f.rangeBtns) do
        btn:SetShown(showRange)
    end
    for _, btn in pairs(f.metricBtns) do
        btn:SetShown(tabKey == "best")
    end
    for _, btn in pairs(f.tfBtns) do
        btn:SetShown(tabKey == "chart")
    end

    if f.botDiv then f.botDiv:Show() end
    if f.leaderboardBtn then
        f.leaderboardBtn:SetShown(tabKey == "progress")
        f.leaderboardBtn:SetActive(f.showLeaderboard == true)
    end
    if f.exportCsvBtn then
        f.exportCsvBtn:SetShown(tabKey == "history" or tabKey == "progress" or tabKey == "gold")
    end

    if tabKey == "history" then
        f.clearBtn.label:SetText("Clear Log")
        f.clearBtn:Show()
    elseif tabKey == "best" then
        f.clearBtn.label:SetText("Reset Stats")
        f.clearBtn:Show()
    elseif tabKey == "gold" then
        f.clearBtn.label:SetText("Reset Gold")
        f.clearBtn:Show()
    elseif tabKey == "chart" then
        f.clearBtn.label:SetText("Clear Chart")
        f.clearBtn:Show()
    else
        f.clearBtn:Hide()
    end

    P.RefreshLedger()
end

local function BuildHistoryPanel(parent)
    local p = CreateFrame("Frame", nil, parent)
    p:SetPoint("TOPLEFT", 14, -72)
    p:SetSize(532, 326)

    local summary = T.CreateText(p, 10, { 0.90, 0.84, 0.72, 1 }, "LEFT", "MIDDLE")
    summary:SetPoint("TOPLEFT", 2, -2)
    summary:SetWidth(528)
    p.summary = summary

    local header = CreateFrame("Frame", nil, p, "BackdropTemplate")
    header:SetPoint("TOPLEFT", 0, -20)
    header:SetSize(532, 20)
    T.ApplyBox(header, { 0.16, 0.115, 0.072, 0.96 }, U.Colors.border, T.ROW_BACKDROP)

    local h1 = T.CreateText(header, 9, { 0.92, 0.76, 0.42, 1 }, "LEFT")
    h1:SetPoint("LEFT", 8, 0); h1:SetWidth(46); h1:SetText("TYPE")
    local h2 = T.CreateText(header, 9, { 0.92, 0.76, 0.42, 1 }, "LEFT")
    h2:SetPoint("LEFT", 56, 0); h2:SetWidth(214); h2:SetText("ITEM")
    local h3 = T.CreateText(header, 9, { 0.92, 0.76, 0.42, 1 }, "RIGHT")
    h3:SetPoint("LEFT", 274, 0); h3:SetWidth(44); h3:SetText("QTY")
    local h4 = T.CreateText(header, 9, { 0.92, 0.76, 0.42, 1 }, "RIGHT")
    h4:SetPoint("LEFT", 322, 0); h4:SetWidth(98); h4:SetText("TOTAL")
    local h5 = T.CreateText(header, 9, { 0.92, 0.76, 0.42, 1 }, "RIGHT")
    h5:SetPoint("LEFT", 424, 0); h5:SetWidth(96); h5:SetText("NET EST")

    p.rows = {}
    p.offset = 0
    for i = 1, LEDGER_ROWS do
        local row = CreateFrame("Frame", nil, p, "BackdropTemplate")
        row:SetPoint("TOPLEFT", 0, -42 - (i - 1) * 17)
        row:SetSize(532, 16)
        if i % 2 == 0 then
            T.ApplyBox(row, { 0.125, 0.092, 0.060, 0.88 }, { 0.34, 0.26, 0.15, 0.55 }, T.ROW_BACKDROP)
        else
            T.ApplyBox(row, { 0.092, 0.068, 0.044, 0.88 }, { 0.34, 0.26, 0.15, 0.55 }, T.ROW_BACKDROP)
        end

        row.kind  = T.CreateText(row, 9, nil, "LEFT");  row.kind:SetPoint("LEFT", 8, 0);    row.kind:SetWidth(46)
        row.item  = T.CreateText(row, 9, nil, "LEFT");  row.item:SetPoint("LEFT", 56, 0);   row.item:SetWidth(214)
        row.qty   = T.CreateText(row, 9, nil, "RIGHT"); row.qty:SetPoint("LEFT", 274, 0);   row.qty:SetWidth(44)
        row.total = T.CreateText(row, 9, nil, "RIGHT"); row.total:SetPoint("LEFT", 322, 0); row.total:SetWidth(98)
        row.prof  = T.CreateText(row, 9, nil, "RIGHT"); row.prof:SetPoint("LEFT", 424, 0);  row.prof:SetWidth(96)
        p.rows[i] = row
    end

    p.empty = T.CreateText(p, 10, { 0.72, 0.65, 0.52, 1 }, "CENTER", "MIDDLE")
    p.empty:SetPoint("CENTER", 0, -20)
    p.empty:SetText("No buys or posts recorded yet.")

    p:EnableMouseWheel(true)
    p:SetScript("OnMouseWheel", function(_, delta)
        local total = (C.db and #C.db.ledger) or 0
        local maxOff = math.max(0, total - LEDGER_ROWS)
        p.offset = math.max(0, math.min(maxOff, p.offset - delta * 2))
        P.RefreshLedger()
    end)

    return p
end

local function BuildProgressPanel(parent)
    local p = CreateFrame("Frame", nil, parent)
    p:SetPoint("TOPLEFT", 14, -72)
    p:SetSize(532, 326)
    p:Hide()

    -- Summary strip
    local sumCard = CreateFrame("Frame", nil, p, "BackdropTemplate")
    sumCard:SetPoint("TOPLEFT", 0, 0)
    sumCard:SetSize(532, 38)
    T.ApplyBox(sumCard, U.Colors.panelAlt, U.Colors.borderSoft, T.ROW_BACKDROP)

    p.sumTop = T.CreateText(sumCard, 9, { 0.92, 0.86, 0.72, 1 }, "LEFT", "MIDDLE")
    p.sumTop:SetPoint("TOPLEFT", 10, -7)
    p.sumTop:SetWidth(512)

    p.sumBot = T.CreateText(sumCard, 9, { 0.84, 0.76, 0.62, 1 }, "LEFT", "MIDDLE")
    p.sumBot:SetPoint("TOPLEFT", 10, -21)
    p.sumBot:SetWidth(512)

    -- Daily profit chart
    local dailyCard = CreateFrame("Frame", nil, p, "BackdropTemplate")
    dailyCard:SetPoint("TOPLEFT", 0, -45)
    dailyCard:SetSize(532, 94)
    T.ApplyBox(dailyCard, { 0.055, 0.042, 0.028, 0.96 }, U.Colors.borderSoft, T.ROW_BACKDROP)

    local dailyTitle = T.CreateText(dailyCard, 9, { 0.94, 0.78, 0.38, 1 }, "LEFT", "MIDDLE")
    dailyTitle:SetPoint("TOPLEFT", 10, -6)
    dailyTitle:SetText("DAILY EST. PROFIT (NET AFTER 5% AH CUT)")
    p.dailyTitle = dailyTitle

    p.dailyRightLbl = T.CreateText(dailyCard, 9, { 0.76, 0.68, 0.54, 1 }, "RIGHT", "MIDDLE")
    p.dailyRightLbl:SetPoint("TOPRIGHT", -10, -6)

    p.dailyZeroLine = dailyCard:CreateTexture(nil, "BACKGROUND")
    p.dailyZeroLine:SetTexture("Interface\\Buttons\\WHITE8X8")
    p.dailyZeroLine:SetVertexColor(0.68, 0.52, 0.24, 0.45)
    p.dailyZeroLine:SetHeight(1)

    p.dailyBars = {}
    for i = 1, MAX_DAILY_BARS do
        local hit = CreateFrame("Frame", nil, dailyCard)
        local tex = hit:CreateTexture(nil, "ARTWORK")
        tex:SetTexture("Interface\\Buttons\\WHITE8X8")
        hit.tex = tex

        local hl = hit:CreateTexture(nil, "OVERLAY")
        hl:SetTexture("Interface\\Buttons\\WHITE8X8")
        hl:SetVertexColor(1, 0.92, 0.66, 0.16)
        hl:SetAllPoints()
        hl:Hide()
        hit._hl = hl

        AttachBarHover(hit, function(d)
            GameTooltip:AddLine(d.dateKey, 1.00, 0.84, 0.36)
            local pc = d.profit >= 0 and U.Colors.hit or U.Colors.lost
            GameTooltip:AddLine(string.format("Net Est: %s%s%s%s", pc, d.profit >= 0 and "+" or "", U.FormatMoneyShort(d.profit), U.Colors.endc))
            GameTooltip:AddLine(string.format("Spent: %s   Buys: %d (x%d)", U.FormatMoneyShort(d.spent), d.buys, d.qty), 0.90, 0.84, 0.72)
            if d.checks > 0 then
                GameTooltip:AddLine(string.format("Scans: %d   Hits: %d", d.checks, d.hits), 0.76, 0.70, 0.58)
            end
            if d.spent > 0 then
                GameTooltip:AddLine("ROI: " .. U.FormatPct(d.roi, true), 0.76, 0.90, 0.72)
            end
        end)
        hit:Hide()
        p.dailyBars[i] = hit
    end

    p.dailyStartLbl = T.CreateText(dailyCard, 8, { 0.68, 0.60, 0.48, 1 }, "LEFT", "MIDDLE")
    p.dailyStartLbl:SetPoint("BOTTOMLEFT", 10, 4)
    p.dailyEndLbl = T.CreateText(dailyCard, 8, { 0.68, 0.60, 0.48, 1 }, "RIGHT", "MIDDLE")
    p.dailyEndLbl:SetPoint("BOTTOMRIGHT", -10, 4)

    p.dailyEmpty = T.CreateText(dailyCard, 9, { 0.68, 0.60, 0.48, 1 }, "CENTER", "MIDDLE")
    p.dailyEmpty:SetPoint("CENTER", 0, -4)
    p.dailyEmpty:SetText("No daily profit data yet.")

    -- Cumulative profit chart
    local cumCard = CreateFrame("Frame", nil, p, "BackdropTemplate")
    cumCard:SetPoint("TOPLEFT", 0, -146)
    cumCard:SetSize(532, 90)
    T.ApplyBox(cumCard, { 0.055, 0.042, 0.028, 0.96 }, U.Colors.borderSoft, T.ROW_BACKDROP)

    local cumTitle = T.CreateText(cumCard, 9, { 0.94, 0.78, 0.38, 1 }, "LEFT", "MIDDLE")
    cumTitle:SetPoint("TOPLEFT", 10, -6)
    cumTitle:SetText("CUMULATIVE EST. PROFIT")

    p.cumRightLbl = T.CreateText(cumCard, 9, { 0.76, 0.68, 0.54, 1 }, "RIGHT", "MIDDLE")
    p.cumRightLbl:SetPoint("TOPRIGHT", -10, -6)

    p.cumBars = {}
    for i = 1, MAX_DAILY_BARS do
        local hit = CreateFrame("Frame", nil, cumCard)
        local tex = hit:CreateTexture(nil, "ARTWORK")
        tex:SetTexture("Interface\\Buttons\\WHITE8X8")
        hit.tex = tex

        local cap = hit:CreateTexture(nil, "OVERLAY")
        cap:SetTexture("Interface\\Buttons\\WHITE8X8")
        cap:SetHeight(2)
        hit.cap = cap

        local hl = hit:CreateTexture(nil, "OVERLAY")
        hl:SetTexture("Interface\\Buttons\\WHITE8X8")
        hl:SetVertexColor(1, 0.92, 0.66, 0.16)
        hl:SetAllPoints()
        hl:Hide()
        hit._hl = hl

        AttachBarHover(hit, function(d)
            GameTooltip:AddLine(d.dateKey, 1.00, 0.84, 0.36)
            local cc = d.cumProfit >= 0 and U.Colors.hit or U.Colors.lost
            GameTooltip:AddLine(string.format("Cumulative: %s%s%s%s", cc, d.cumProfit >= 0 and "+" or "", U.FormatMoneyShort(d.cumProfit), U.Colors.endc))
            local pc = d.profit >= 0 and U.Colors.hit or U.Colors.lost
            GameTooltip:AddLine(string.format("Day Net: %s%s%s%s", pc, d.profit >= 0 and "+" or "", U.FormatMoneyShort(d.profit), U.Colors.endc))
        end)
        hit:Hide()
        p.cumBars[i] = hit
    end

    p.cumStartLbl = T.CreateText(cumCard, 8, { 0.68, 0.60, 0.48, 1 }, "LEFT", "MIDDLE")
    p.cumStartLbl:SetPoint("BOTTOMLEFT", 10, 4)
    p.cumEndLbl = T.CreateText(cumCard, 8, { 0.68, 0.60, 0.48, 1 }, "RIGHT", "MIDDLE")
    p.cumEndLbl:SetPoint("BOTTOMRIGHT", -10, 4)

    p.cumEmpty = T.CreateText(cumCard, 9, { 0.68, 0.60, 0.48, 1 }, "CENTER", "MIDDLE")
    p.cumEmpty:SetPoint("CENTER", 0, -4)
    p.cumEmpty:SetText("Buy items at the AH to track cumulative profit over time.")

    -- Recent days mini table
    local rdHdr = CreateFrame("Frame", nil, p, "BackdropTemplate")
    rdHdr:SetPoint("TOPLEFT", 0, -242)
    rdHdr:SetSize(532, 18)
    T.ApplyBox(rdHdr, { 0.16, 0.115, 0.072, 0.96 }, U.Colors.border, T.ROW_BACKDROP)

    local c1 = T.CreateText(rdHdr, 8, { 0.92, 0.76, 0.42, 1 }, "LEFT");  c1:SetPoint("LEFT", 8, 0);   c1:SetWidth(86); c1:SetText("RECENT DAY")
    local c2 = T.CreateText(rdHdr, 8, { 0.92, 0.76, 0.42, 1 }, "RIGHT"); c2:SetPoint("LEFT", 98, 0);  c2:SetWidth(74); c2:SetText("SCANS / HITS")
    local c3 = T.CreateText(rdHdr, 8, { 0.92, 0.76, 0.42, 1 }, "RIGHT"); c3:SetPoint("LEFT", 178, 0); c3:SetWidth(64); c3:SetText("BUYS")
    local c4 = T.CreateText(rdHdr, 8, { 0.92, 0.76, 0.42, 1 }, "RIGHT"); c4:SetPoint("LEFT", 248, 0); c4:SetWidth(94); c4:SetText("SPENT")
    local c5 = T.CreateText(rdHdr, 8, { 0.92, 0.76, 0.42, 1 }, "RIGHT"); c5:SetPoint("LEFT", 348, 0); c5:SetWidth(98); c5:SetText("NET EST")
    local c6 = T.CreateText(rdHdr, 8, { 0.92, 0.76, 0.42, 1 }, "RIGHT"); c6:SetPoint("LEFT", 452, 0); c6:SetWidth(70); c6:SetText("ROI")

    p.recentRows = {}
    for i = 1, RECENT_DAY_ROWS do
        local row = CreateFrame("Frame", nil, p, "BackdropTemplate")
        row:SetPoint("TOPLEFT", 0, -261 - (i - 1) * 16)
        row:SetSize(532, 15)
        if i % 2 == 0 then
            T.ApplyBox(row, { 0.125, 0.092, 0.060, 0.88 }, { 0.34, 0.26, 0.15, 0.55 }, T.ROW_BACKDROP)
        else
            T.ApplyBox(row, { 0.092, 0.068, 0.044, 0.88 }, { 0.34, 0.26, 0.15, 0.55 }, T.ROW_BACKDROP)
        end
        row.date   = T.CreateText(row, 9, nil, "LEFT");  row.date:SetPoint("LEFT", 8, 0);    row.date:SetWidth(86)
        row.scans  = T.CreateText(row, 9, nil, "RIGHT"); row.scans:SetPoint("LEFT", 98, 0);  row.scans:SetWidth(74)
        row.buys   = T.CreateText(row, 9, nil, "RIGHT"); row.buys:SetPoint("LEFT", 178, 0);  row.buys:SetWidth(64)
        row.spent  = T.CreateText(row, 9, nil, "RIGHT"); row.spent:SetPoint("LEFT", 248, 0); row.spent:SetWidth(94)
        row.profit = T.CreateText(row, 9, nil, "RIGHT"); row.profit:SetPoint("LEFT", 348, 0); row.profit:SetWidth(98)
        row.roi    = T.CreateText(row, 9, nil, "RIGHT"); row.roi:SetPoint("LEFT", 452, 0);   row.roi:SetWidth(70)
        p.recentRows[i] = row
    end

    return p
end

local function BuildBestTimesPanel(parent)
    local p = CreateFrame("Frame", nil, parent)
    p:SetPoint("TOPLEFT", 14, -72)
    p:SetSize(532, 326)
    p:Hide()

    -- Top highlight banner (3 mini cards)
    local cards = {
        { x = 0,   w = 172, key = "bestHourCard",   title = "BEST HOUR" },
        { x = 180, w = 172, key = "bestWinCard",    title = "BEST 2H WINDOW" },
        { x = 360, w = 172, key = "currentHrCard",  title = "CURRENT HOUR" },
    }
    for _, def in ipairs(cards) do
        local c = CreateFrame("Frame", nil, p, "BackdropTemplate")
        c:SetPoint("TOPLEFT", def.x, 0)
        c:SetSize(def.w, 50)
        T.ApplyBox(c, U.Colors.panelAlt, U.Colors.borderSoft, T.ROW_BACKDROP)

        local t = T.CreateText(c, 8, { 0.88, 0.74, 0.42, 1 }, "LEFT", "MIDDLE")
        t:SetPoint("TOPLEFT", 10, -7)
        t:SetText(def.title)
        c.title = t

        local val = T.CreateText(c, 14, { 1.00, 0.90, 0.56, 1 }, "LEFT", "MIDDLE")
        val:SetPoint("TOPLEFT", 10, -18)
        val:SetWidth(def.w - 20)
        c.val = val

        local sub = T.CreateText(c, 8, { 0.78, 0.72, 0.60, 1 }, "LEFT", "MIDDLE")
        sub:SetPoint("TOPLEFT", 10, -35)
        sub:SetWidth(def.w - 20)
        c.sub = sub

        p[def.key] = c
    end

    -- 24-hour performance chart
    local chart = CreateFrame("Frame", nil, p, "BackdropTemplate")
    chart:SetPoint("TOPLEFT", 0, -58)
    chart:SetSize(532, 162)
    T.ApplyBox(chart, { 0.055, 0.042, 0.028, 0.96 }, U.Colors.borderSoft, T.ROW_BACKDROP)

    local chartTitle = T.CreateText(chart, 9, { 0.94, 0.78, 0.38, 1 }, "LEFT", "MIDDLE")
    chartTitle:SetPoint("TOPLEFT", 10, -7)
    chartTitle:SetText("24-HOUR SCAN PERFORMANCE (LOCAL TIME)")
    p.hrChartTitle = chartTitle

    p.hrCoverage = T.CreateText(chart, 8, { 0.74, 0.68, 0.56, 1 }, "RIGHT", "MIDDLE")
    p.hrCoverage:SetPoint("TOPRIGHT", -10, -7)

    p.hrAvgLine = chart:CreateTexture(nil, "BACKGROUND")
    p.hrAvgLine:SetTexture("Interface\\Buttons\\WHITE8X8")
    p.hrAvgLine:SetVertexColor(0.88, 0.72, 0.34, 0.40)
    p.hrAvgLine:SetHeight(1)
    p.hrAvgLine:Hide()

    local baseline = chart:CreateTexture(nil, "BACKGROUND")
    baseline:SetTexture("Interface\\Buttons\\WHITE8X8")
    baseline:SetVertexColor(0.62, 0.48, 0.24, 0.55)
    baseline:SetPoint("BOTTOMLEFT", chart, "BOTTOMLEFT", 12, 22)
    baseline:SetPoint("BOTTOMRIGHT", chart, "BOTTOMRIGHT", -12, 22)
    baseline:SetHeight(1)

    p.hrBars = {}
    local barW = 18
    local gap = 3
    local totalW = 24 * barW + 23 * gap -- 501
    local startX = math.floor((532 - totalW) / 2)

    for h = 0, 23 do
        local x = startX + h * (barW + gap)
        local hit = CreateFrame("Frame", nil, chart)
        hit:SetPoint("BOTTOMLEFT", chart, "BOTTOMLEFT", x, 22)
        hit:SetSize(barW, 118)

        local tex = hit:CreateTexture(nil, "ARTWORK")
        tex:SetTexture("Interface\\Buttons\\WHITE8X8")
        tex:SetPoint("BOTTOMLEFT", hit, "BOTTOMLEFT", 0, 1)
        tex:SetSize(barW, 4)
        hit.tex = tex

        local cap = hit:CreateTexture(nil, "OVERLAY")
        cap:SetTexture("Interface\\Buttons\\WHITE8X8")
        cap:SetPoint("BOTTOMLEFT", tex, "TOPLEFT", 0, 0)
        cap:SetSize(barW, 2)
        cap:Hide()
        hit.cap = cap

        local nowTick = hit:CreateTexture(nil, "OVERLAY")
        nowTick:SetTexture("Interface\\Buttons\\WHITE8X8")
        nowTick:SetVertexColor(1.00, 0.86, 0.32, 0.95)
        nowTick:SetPoint("TOP", hit, "BOTTOM", 0, -2)
        nowTick:SetSize(barW, 2)
        nowTick:Hide()
        hit.nowTick = nowTick

        local hl = hit:CreateTexture(nil, "OVERLAY")
        hl:SetTexture("Interface\\Buttons\\WHITE8X8")
        hl:SetVertexColor(1, 0.92, 0.66, 0.16)
        hl:SetAllPoints()
        hl:Hide()
        hit._hl = hl

        local lbl = T.CreateText(chart, 8, { 0.66, 0.58, 0.46, 1 }, "CENTER", "MIDDLE")
        lbl:SetPoint("TOP", hit, "BOTTOM", 0, -9)
        lbl:SetWidth(24)
        if h % 3 == 0 then
            lbl:SetText(U.FormatHourShort(h))
        else
            lbl:SetText("")
        end
        hit.lbl = lbl

        AttachBarHover(hit, function(d)
            GameTooltip:AddLine(d.range .. (d.isNow and "  (Now)" or ""), 1.00, 0.84, 0.36)
            local pctStr = d.checks > 0 and string.format("%.1f%%", d.hitRate * 100) or "-"
            GameTooltip:AddLine(string.format("Checks: %d   Hits: %d   Nears: %d", d.checks, d.hits, d.nears), 0.90, 0.84, 0.72)
            GameTooltip:AddLine("Hit Rate: " .. pctStr, 0.35, 0.92, 0.50)
            GameTooltip:AddLine(string.format("Buys: %d (x%d)   Spent: %s", d.buys, d.boughtQty, U.FormatMoneyShort(d.spent)), 0.84, 0.78, 0.66)
            local pc = d.estProfit >= 0 and U.Colors.hit or U.Colors.lost
            GameTooltip:AddLine(string.format("Est. Net: %s%s%s%s", pc, d.estProfit >= 0 and "+" or "", U.FormatMoneyShort(d.estProfit), U.Colors.endc))
            if d.buys > 0 then
                GameTooltip:AddLine("Avg / Buy: " .. U.FormatMoneyShort(math.floor(d.estProfit / d.buys + 0.5)), 0.76, 0.70, 0.58)
            end
            if d.checks > 0 and d.checks < 25 then
                GameTooltip:AddLine("Low sample size — keep scanning for accuracy.", 0.95, 0.78, 0.32)
            end
        end)

        p.hrBars[h] = hit
    end

    p.hrEmpty = T.CreateText(chart, 9, { 0.68, 0.60, 0.48, 1 }, "CENTER", "MIDDLE")
    p.hrEmpty:SetPoint("CENTER", 0, 6)
    p.hrEmpty:SetText("Keep scanning at different hours to discover the best times.")

    -- Top 3 hours table
    local topHdr = CreateFrame("Frame", nil, p, "BackdropTemplate")
    topHdr:SetPoint("TOPLEFT", 0, -228)
    topHdr:SetSize(532, 18)
    T.ApplyBox(topHdr, { 0.16, 0.115, 0.072, 0.96 }, U.Colors.border, T.ROW_BACKDROP)

    local tTitle = T.CreateText(topHdr, 8, { 0.92, 0.76, 0.42, 1 }, "LEFT", "MIDDLE")
    tTitle:SetPoint("LEFT", 8, 0); tTitle:SetText("TOP HOURS TO SCAN")

    local legend = T.CreateText(topHdr, 8, { 0.76, 0.70, 0.58, 1 }, "RIGHT", "MIDDLE")
    legend:SetPoint("RIGHT", -8, 0)
    legend:SetText("|cffffd24dBest|r   |cff4ade80Above avg|r   |cfff59e0bAvg|r   |cff80735fLow/few|r")

    p.topRows = {}
    for i = 1, TOP_HOUR_ROWS do
        local row = CreateFrame("Frame", nil, p, "BackdropTemplate")
        row:SetPoint("TOPLEFT", 0, -248 - (i - 1) * 20)
        row:SetSize(532, 19)
        if i % 2 == 0 then
            T.ApplyBox(row, { 0.125, 0.092, 0.060, 0.88 }, { 0.34, 0.26, 0.15, 0.55 }, T.ROW_BACKDROP)
        else
            T.ApplyBox(row, { 0.092, 0.068, 0.044, 0.88 }, { 0.34, 0.26, 0.15, 0.55 }, T.ROW_BACKDROP)
        end

        row.rank   = T.CreateText(row, 9, { 1.00, 0.84, 0.36, 1 }, "LEFT");  row.rank:SetPoint("LEFT", 8, 0);     row.rank:SetWidth(28)
        row.range  = T.CreateText(row, 9, nil, "LEFT");                       row.range:SetPoint("LEFT", 38, 0);   row.range:SetWidth(78)
        row.rate   = T.CreateText(row, 9, nil, "RIGHT");                      row.rate:SetPoint("LEFT", 120, 0);   row.rate:SetWidth(120)
        row.buys   = T.CreateText(row, 9, nil, "RIGHT");                      row.buys:SetPoint("LEFT", 246, 0);   row.buys:SetWidth(74)
        row.profit = T.CreateText(row, 9, nil, "RIGHT");                      row.profit:SetPoint("LEFT", 326, 0); row.profit:SetWidth(104)
        row.conf   = T.CreateText(row, 8, { 0.72, 0.64, 0.52, 1 }, "RIGHT");  row.conf:SetPoint("LEFT", 436, 0);   row.conf:SetWidth(86)
        p.topRows[i] = row
    end

    local note = T.CreateText(p, 8, { 0.68, 0.60, 0.48, 1 }, "LEFT", "MIDDLE")
    note:SetPoint("BOTTOMLEFT", 4, 2)
    note:SetWidth(524)
    note:SetText("Updates automatically as you scan & buy. Hit Rate uses smoothing so tiny samples don't skew rankings.")

    return p
end

local function BuildGoldPanel(parent)
    local p = CreateFrame("Frame", nil, parent)
    p:SetPoint("TOPLEFT", 14, -72)
    p:SetSize(532, 326)
    p:Hide()

    -- Top 3 KPI cards
    local cards = {
        { x = 0,   w = 172, key = "totalCard",  title = "TOTAL GOLD" },
        { x = 180, w = 172, key = "earnedCard", title = "GOLD EARNED" },
        { x = 360, w = 172, key = "avgCard",    title = "AVG EARNED / DAY" },
    }
    for _, def in ipairs(cards) do
        local c = CreateFrame("Frame", nil, p, "BackdropTemplate")
        c:SetPoint("TOPLEFT", def.x, 0)
        c:SetSize(def.w, 50)
        T.ApplyBox(c, U.Colors.panelAlt, U.Colors.borderSoft, T.ROW_BACKDROP)

        local t = T.CreateText(c, 8, { 0.88, 0.74, 0.42, 1 }, "LEFT", "MIDDLE")
        t:SetPoint("TOPLEFT", 10, -7)
        t:SetText(def.title)
        c.title = t

        local val = T.CreateText(c, 13, { 1.00, 0.88, 0.42, 1 }, "LEFT", "MIDDLE")
        val:SetPoint("TOPLEFT", 10, -18)
        val:SetWidth(def.w - 20)
        c.val = val

        local sub = T.CreateText(c, 8, { 0.78, 0.72, 0.60, 1 }, "LEFT", "MIDDLE")
        sub:SetPoint("TOPLEFT", 10, -35)
        sub:SetWidth(def.w - 20)
        c.sub = sub

        p[def.key] = c
    end

    -- Main Gold Balance Area + Line Graph
    local balCard = CreateFrame("Frame", nil, p, "BackdropTemplate")
    balCard:SetPoint("TOPLEFT", 0, -58)
    balCard:SetSize(532, 154)
    T.ApplyBox(balCard, { 0.055, 0.042, 0.028, 0.96 }, U.Colors.borderSoft, T.ROW_BACKDROP)
    p.balCard = balCard

    local balTitle = T.CreateText(balCard, 9, { 0.94, 0.78, 0.38, 1 }, "LEFT", "MIDDLE")
    balTitle:SetPoint("TOPLEFT", 10, -7)
    balTitle:SetText("TOTAL GOLD OVER TIME")

    p.balRightLbl = T.CreateText(balCard, 8, { 0.76, 0.68, 0.54, 1 }, "RIGHT", "MIDDLE")
    p.balRightLbl:SetPoint("TOPRIGHT", -10, -7)

    -- Y-axis labels & horizontal gridlines (plot area: x=56..518, y=22..126, h=104)
    p.balGrid = {}
    p.balYLbl = {}
    for i = 1, 3 do
        local frac = (i - 1) * 0.5 -- 0, 0.5, 1.0
        local gy = 22 + math.floor(frac * 104)
        local line = balCard:CreateTexture(nil, "BACKGROUND")
        line:SetTexture("Interface\\Buttons\\WHITE8X8")
        line:SetVertexColor(0.62, 0.48, 0.24, i == 1 and 0.48 or 0.22)
        line:SetPoint("BOTTOMLEFT", balCard, "BOTTOMLEFT", 56, gy)
        line:SetSize(462, 1)
        p.balGrid[i] = line

        local lbl = T.CreateText(balCard, 8, { 0.68, 0.60, 0.48, 1 }, "RIGHT", "MIDDLE")
        lbl:SetPoint("RIGHT", line, "LEFT", -6, 0)
        lbl:SetWidth(46)
        p.balYLbl[i] = lbl
    end

    p.balCols = {}
    p.balLines = {}
    p.balDots = {}
    for i = 1, MAX_DAILY_BARS do
        local hit = CreateFrame("Frame", nil, balCard)
        local area = hit:CreateTexture(nil, "ARTWORK")
        area:SetTexture("Interface\\Buttons\\WHITE8X8")
        if area.SetGradient then
            area:SetGradient("VERTICAL", CreateColor(0.16, 0.36, 0.20, 0.08), CreateColor(0.88, 0.68, 0.24, 0.40))
        else
            area:SetVertexColor(0.72, 0.56, 0.22, 0.26)
        end
        hit.area = area

        local hl = hit:CreateTexture(nil, "OVERLAY")
        hl:SetTexture("Interface\\Buttons\\WHITE8X8")
        hl:SetVertexColor(1, 0.92, 0.66, 0.14)
        hl:SetAllPoints()
        hl:Hide()
        hit._hl = hl

        local dot = balCard:CreateTexture(nil, "OVERLAY", nil, 2)
        dot:SetTexture("Interface\\Buttons\\WHITE8X8")
        dot:SetSize(5, 5)
        dot:SetVertexColor(1.00, 0.86, 0.36, 1.00)
        dot:Hide()
        p.balDots[i] = dot

        if i < MAX_DAILY_BARS and balCard.CreateLine then
            local ln = balCard:CreateLine(nil, "OVERLAY", nil, 1)
            ln:SetThickness(2)
            ln:SetColorTexture(1.00, 0.82, 0.30, 0.95)
            ln:Hide()
            p.balLines[i] = ln
        end

        AttachBarHover(hit, function(d)
            GameTooltip:AddLine(d.dateKey, 1.00, 0.84, 0.36)
            GameTooltip:AddLine("Balance: " .. U.FormatMoneyShort(d.close), 1.00, 0.90, 0.52)
            if d.earned > 0 then
                GameTooltip:AddLine("Earned: " .. U.Colors.hit .. "+" .. U.FormatMoneyShort(d.earned) .. U.Colors.endc)
            end
            if d.spent > 0 then
                GameTooltip:AddLine("Spent: " .. U.Colors.lost .. "-" .. U.FormatMoneyShort(d.spent) .. U.Colors.endc)
            end
            local nc = d.net >= 0 and U.Colors.hit or U.Colors.lost
            GameTooltip:AddLine(string.format("Day Net: %s%s%s%s", nc, d.net >= 0 and "+" or "", U.FormatMoneyShort(d.net), U.Colors.endc))
            if d.high > d.low then
                GameTooltip:AddLine(string.format("Range: %s - %s", U.FormatMoneyShort(d.low), U.FormatMoneyShort(d.high)), 0.76, 0.70, 0.58)
            end
        end)
        hit:Hide()
        p.balCols[i] = hit
    end

    p.balStartLbl = T.CreateText(balCard, 8, { 0.68, 0.60, 0.48, 1 }, "LEFT", "MIDDLE")
    p.balStartLbl:SetPoint("BOTTOMLEFT", 56, 5)
    p.balMidLbl = T.CreateText(balCard, 8, { 0.68, 0.60, 0.48, 1 }, "CENTER", "MIDDLE")
    p.balMidLbl:SetPoint("BOTTOM", balCard, "BOTTOMLEFT", 287, 5)
    p.balEndLbl = T.CreateText(balCard, 8, { 0.68, 0.60, 0.48, 1 }, "RIGHT", "MIDDLE")
    p.balEndLbl:SetPoint("BOTTOMRIGHT", -14, 5)

    p.balEmpty = T.CreateText(balCard, 9, { 0.68, 0.60, 0.48, 1 }, "CENTER", "MIDDLE")
    p.balEmpty:SetPoint("CENTER", 20, -2)
    p.balEmpty:SetText("Earn or spend gold to build your balance graph.")

    -- Bottom chart: Daily Gold Earned bars
    local earnCard = CreateFrame("Frame", nil, p, "BackdropTemplate")
    earnCard:SetPoint("TOPLEFT", 0, -220)
    earnCard:SetSize(532, 106)
    T.ApplyBox(earnCard, { 0.055, 0.042, 0.028, 0.96 }, U.Colors.borderSoft, T.ROW_BACKDROP)
    p.earnCard = earnCard

    local earnTitle = T.CreateText(earnCard, 9, { 0.94, 0.78, 0.38, 1 }, "LEFT", "MIDDLE")
    earnTitle:SetPoint("TOPLEFT", 10, -7)
    earnTitle:SetText("DAILY GOLD EARNED")

    p.earnRightLbl = T.CreateText(earnCard, 8, { 0.76, 0.68, 0.54, 1 }, "RIGHT", "MIDDLE")
    p.earnRightLbl:SetPoint("TOPRIGHT", -10, -7)

    local earnBase = earnCard:CreateTexture(nil, "BACKGROUND")
    earnBase:SetTexture("Interface\\Buttons\\WHITE8X8")
    earnBase:SetVertexColor(0.62, 0.48, 0.24, 0.48)
    earnBase:SetPoint("BOTTOMLEFT", earnCard, "BOTTOMLEFT", 56, 20)
    earnBase:SetSize(462, 1)

    p.earnMaxLbl = T.CreateText(earnCard, 8, { 0.68, 0.60, 0.48, 1 }, "RIGHT", "MIDDLE")
    p.earnMaxLbl:SetPoint("TOPRIGHT", earnCard, "TOPLEFT", 50, -26)
    p.earnMaxLbl:SetWidth(46)

    p.earnBars = {}
    for i = 1, MAX_DAILY_BARS do
        local hit = CreateFrame("Frame", nil, earnCard)
        local tex = hit:CreateTexture(nil, "ARTWORK")
        tex:SetTexture("Interface\\Buttons\\WHITE8X8")
        hit.tex = tex

        local cap = hit:CreateTexture(nil, "OVERLAY")
        cap:SetTexture("Interface\\Buttons\\WHITE8X8")
        cap:SetHeight(2)
        hit.cap = cap

        local hl = hit:CreateTexture(nil, "OVERLAY")
        hl:SetTexture("Interface\\Buttons\\WHITE8X8")
        hl:SetVertexColor(1, 0.92, 0.66, 0.14)
        hl:SetAllPoints()
        hl:Hide()
        hit._hl = hl

        AttachBarHover(hit, function(d)
            GameTooltip:AddLine(d.dateKey, 1.00, 0.84, 0.36)
            GameTooltip:AddLine("Earned: " .. U.Colors.hit .. "+" .. U.FormatMoneyShort(d.earned) .. U.Colors.endc)
            GameTooltip:AddLine("Spent: " .. U.Colors.lost .. "-" .. U.FormatMoneyShort(d.spent) .. U.Colors.endc)
            local nc = d.net >= 0 and U.Colors.hit or U.Colors.lost
            GameTooltip:AddLine(string.format("Net: %s%s%s%s", nc, d.net >= 0 and "+" or "", U.FormatMoneyShort(d.net), U.Colors.endc))
        end)
        hit:Hide()
        p.earnBars[i] = hit
    end

    p.earnStartLbl = T.CreateText(earnCard, 8, { 0.68, 0.60, 0.48, 1 }, "LEFT", "MIDDLE")
    p.earnStartLbl:SetPoint("BOTTOMLEFT", 56, 5)
    p.earnEndLbl = T.CreateText(earnCard, 8, { 0.68, 0.60, 0.48, 1 }, "RIGHT", "MIDDLE")
    p.earnEndLbl:SetPoint("BOTTOMRIGHT", -14, 5)

    p.earnEmpty = T.CreateText(earnCard, 9, { 0.68, 0.60, 0.48, 1 }, "CENTER", "MIDDLE")
    p.earnEmpty:SetPoint("CENTER", 20, -4)
    p.earnEmpty:SetText("No gold gains recorded yet in this range.")

    return p
end

local function CycleChartItem(hostState, dir, onChanged)
    if not C.db or #C.db.watchlist == 0 then return end
    local wl = C.db.watchlist
    local curID = hostState.chartItemID or E.GetDisplayItemID() or wl[1].itemID
    local idx = 1
    for i, e in ipairs(wl) do
        if e.itemID == curID then
            idx = i
            break
        end
    end
    idx = ((idx - 1 + dir) % #wl) + 1
    hostState.chartItemID = wl[idx].itemID
    if not hostState.isPopout then
        E.SelectItem(hostState.chartItemID)
    end
    if onChanged then onChanged() end
end

local popoutWindows = {}
local popoutCounter = 0
local popoutsRestored = false

local function SaveCurrentPopouts()
    if not C.db or not C.db.ui then return end
    if not C.db.ui.restorePopouts then
        C.SavePopoutLayouts({})
        return
    end
    local layouts = {}
    for _, w in ipairs(popoutWindows) do
        if w and w:IsShown() and w.chartItemID then
            local pt, _, relPt, x, y = w:GetPoint(1)
            layouts[#layouts + 1] = {
                itemID = w.chartItemID,
                tf = w.chartTF or "15M",
                point = pt or "CENTER",
                relPoint = relPt or "CENTER",
                x = x or 0,
                y = y or 0,
            }
        end
    end
    C.SavePopoutLayouts(layouts)
end

local function RefreshPopoutWindow(w)
    if not w or not w:IsShown() or not w.chartPanel then return end
    for k, btn in pairs(w.tfBtns) do
        btn:SetActive(w.chartTF == k)
    end
    local entry = w.chartItemID and C.GetItemEntry(w.chartItemID) or nil
    w.title:SetText(entry and (entry.name or ("Item #" .. entry.itemID)) or "SWEEP CHART")
    if w.renderChart then
        w.renderChart()
    end
end

function P.RefreshPopouts()
    for _, w in ipairs(popoutWindows) do
        if w and w:IsShown() then
            RefreshPopoutWindow(w)
        end
    end
end

local function NextTimeframe(tf)
    if tf == "15M" then return "1H" end
    if tf == "1H" then return "4H" end
    if tf == "4H" then return "1D" end
    return "15M"
end

local function BuildChartPanel(parent, hostState, opts)
    opts = opts or {}
    local p = CreateFrame("Frame", nil, parent)
    p:SetPoint("TOPLEFT", opts.offsetX or 14, opts.offsetY or -72)
    p:SetSize(532, 326)
    if opts.startHidden ~= false then
        p:Hide()
    end

    local function TriggerRefresh()
        if hostState.isPopout then
            RefreshPopoutWindow(hostState)
        else
            P.RefreshLedger()
        end
    end

    -- Top item switcher & last price header
    local prevBtn = T.CreateButton(p, "<", 22, 22, "default")
    prevBtn:SetPoint("TOPLEFT", 0, -2)
    prevBtn:SetScript("OnClick", function() CycleChartItem(hostState, -1, TriggerRefresh) end)

    local pill = CreateFrame("Button", nil, p, "BackdropTemplate")
    pill:SetSize(232, 24)
    pill:SetPoint("LEFT", prevBtn, "RIGHT", 4, 0)
    pill:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    T.ApplyBox(pill, U.Colors.panelAlt, U.Colors.borderSoft, T.ROW_BACKDROP)
    pill:SetScript("OnClick", function(_, button)
        if button == "RightButton" then
            local id = hostState.chartItemID or E.GetDisplayItemID()
            if id then P.ShowItemSettings(id, hostState) end
        else
            CycleChartItem(hostState, 1, TriggerRefresh)
        end
    end)

    local pSlot, pIcon = T.CreateIconSlot(pill, 18)
    pSlot:SetPoint("LEFT", 4, 0)
    p.itemIcon = pIcon

    local pName = T.CreateText(pill, 10, { 1.00, 0.92, 0.74, 1 }, "LEFT", "MIDDLE")
    pName:SetPoint("LEFT", pSlot, "RIGHT", 6, 0)
    pName:SetWidth(196)
    p.itemName = pName

    local nextBtn = T.CreateButton(p, ">", 22, 22, "default")
    nextBtn:SetPoint("LEFT", pill, "RIGHT", 4, 0)
    nextBtn:SetScript("OnClick", function() CycleChartItem(hostState, 1, TriggerRefresh) end)

    local headerStats = T.CreateText(p, 10, { 0.90, 0.84, 0.72, 1 }, "RIGHT", "MIDDLE")
    headerStats:SetPoint("TOPRIGHT", -2, -6)
    headerStats:SetWidth(124)
    p.headerStats = headerStats

    -- Compact chart overlay toggles (SMA, Mkrs, Keep popouts)
    local keepBtn = T.CreateToggleButton(p, "Keep", 38, 18)
    keepBtn:SetPoint("RIGHT", headerStats, "LEFT", -6, 0)
    keepBtn:SetScript("OnClick", function()
        if not C.db then return end
        C.db.ui.restorePopouts = not C.db.ui.restorePopouts
        SaveCurrentPopouts()
        P.RefreshLedger()
    end)
    keepBtn:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:AddLine("Remember Pop-Out Windows", 1.00, 0.84, 0.36)
        GameTooltip:AddLine("Re-open your pop-out charts after /reload or login.", 0.90, 0.84, 0.72, true)
        GameTooltip:Show()
    end)
    keepBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)
    p.keepBtn = keepBtn

    local mkrBtn = T.CreateToggleButton(p, "Mkrs", 38, 18)
    mkrBtn:SetPoint("RIGHT", keepBtn, "LEFT", -3, 0)
    mkrBtn:SetScript("OnClick", function()
        if not C.db then return end
        C.db.ui.showExecMarkers = not C.db.ui.showExecMarkers
        P.RefreshLedger()
    end)
    p.mkrBtn = mkrBtn

    local smaBtn = T.CreateToggleButton(p, "SMA", 34, 18)
    smaBtn:SetPoint("RIGHT", mkrBtn, "LEFT", -3, 0)
    smaBtn:SetScript("OnClick", function()
        if not C.db then return end
        C.db.ui.showSMA = not C.db.ui.showSMA
        P.RefreshLedger()
    end)
    p.smaBtn = smaBtn

    -- Main Candlestick Chart Canvas
    local canvas = CreateFrame("Frame", nil, p, "BackdropTemplate")
    canvas:SetPoint("TOPLEFT", 0, -32)
    canvas:SetSize(532, 204)
    T.ApplyBox(canvas, { 0.045, 0.035, 0.025, 0.98 }, U.Colors.borderSoft, T.ROW_BACKDROP)
    p.canvas = canvas

    -- OHLC live readout inside top-left of canvas
    p.ohlcText = T.CreateText(canvas, 8, { 0.84, 0.78, 0.66, 1 }, "LEFT", "MIDDLE")
    p.ohlcText:SetPoint("TOPLEFT", 10, -6)
    p.ohlcText:SetWidth(452)

    -- Buy-zone translucent green band under Max line
    local buyZone = canvas:CreateTexture(nil, "BACKGROUND", nil, 0)
    buyZone:SetTexture("Interface\\Buttons\\WHITE8X8")
    buyZone:SetVertexColor(0.20, 0.78, 0.42, 0.07)
    buyZone:Hide()
    p.buyZone = buyZone

    -- Right Y-axis gridlines & labels (plot area: x=10..462, y=22..180, h=158)
    p.gridLines = {}
    p.yLabels = {}
    for i = 1, 4 do
        local frac = (i - 1) / 3
        local gy = 22 + math.floor(frac * 158)
        local line = canvas:CreateTexture(nil, "BACKGROUND", nil, 1)
        line:SetTexture("Interface\\Buttons\\WHITE8X8")
        line:SetVertexColor(0.56, 0.44, 0.24, i == 1 and 0.42 or 0.18)
        line:SetPoint("BOTTOMLEFT", canvas, "BOTTOMLEFT", 10, gy)
        line:SetSize(452, 1)
        p.gridLines[i] = line

        local lbl = T.CreateText(canvas, 8, { 0.68, 0.60, 0.48, 1 }, "LEFT", "MIDDLE")
        lbl:SetPoint("LEFT", line, "RIGHT", 6, 0)
        lbl:SetWidth(58)
        p.yLabels[i] = lbl
    end

    -- Floor reference line & pill tag (gold)
    local floorLine = canvas:CreateTexture(nil, "OVERLAY", nil, 1)
    floorLine:SetTexture("Interface\\Buttons\\WHITE8X8")
    floorLine:SetVertexColor(1.00, 0.84, 0.28, 0.90)
    floorLine:SetHeight(1)
    floorLine:Hide()
    p.floorLine = floorLine

    local floorTag = CreateFrame("Frame", nil, canvas, "BackdropTemplate")
    floorTag:SetSize(60, 14)
    floorTag:SetFrameLevel(canvas:GetFrameLevel() + 4)
    T.ApplyBox(floorTag, { 0.34, 0.24, 0.06, 0.98 }, U.Colors.borderGold, T.ROW_BACKDROP)
    floorTag.txt = T.CreateText(floorTag, 7, { 1.00, 0.88, 0.42, 1 }, "CENTER", "MIDDLE")
    floorTag.txt:SetAllPoints()
    floorTag:Hide()
    p.floorTag = floorTag

    -- Max Buy reference line & pill tag (teal/cyan)
    local maxLine = canvas:CreateTexture(nil, "OVERLAY", nil, 1)
    maxLine:SetTexture("Interface\\Buttons\\WHITE8X8")
    maxLine:SetVertexColor(0.32, 0.88, 0.78, 0.86)
    maxLine:SetHeight(1)
    maxLine:Hide()
    p.maxLine = maxLine

    local maxTag = CreateFrame("Frame", nil, canvas, "BackdropTemplate")
    maxTag:SetSize(60, 14)
    maxTag:SetFrameLevel(canvas:GetFrameLevel() + 4)
    T.ApplyBox(maxTag, { 0.06, 0.22, 0.20, 0.98 }, { 0.34, 0.86, 0.76, 0.95 }, T.ROW_BACKDROP)
    maxTag.txt = T.CreateText(maxTag, 7, { 0.56, 0.98, 0.90, 1 }, "CENTER", "MIDDLE")
    maxTag.txt:SetAllPoints()
    maxTag:Hide()
    p.maxTag = maxTag

    -- Avg Sell reference line & pill tag (amethyst/violet matching POST color)
    local sellLine = canvas:CreateTexture(nil, "OVERLAY", nil, 1)
    sellLine:SetTexture("Interface\\Buttons\\WHITE8X8")
    sellLine:SetVertexColor(0.77, 0.63, 1.00, 0.88)
    sellLine:SetHeight(1)
    sellLine:Hide()
    p.sellLine = sellLine

    local sellTag = CreateFrame("Frame", nil, canvas, "BackdropTemplate")
    sellTag:SetSize(60, 14)
    sellTag:SetFrameLevel(canvas:GetFrameLevel() + 4)
    T.ApplyBox(sellTag, { 0.22, 0.14, 0.34, 0.98 }, { 0.77, 0.63, 1.00, 0.95 }, T.ROW_BACKDROP)
    sellTag.txt = T.CreateText(sellTag, 7, { 0.88, 0.78, 1.00, 1 }, "CENTER", "MIDDLE")
    sellTag.txt:SetAllPoints()
    sellTag:Hide()
    p.sellTag = sellTag

    -- Avg Buy reference line & pill tag (sky-blue)
    local buyLine = canvas:CreateTexture(nil, "OVERLAY", nil, 1)
    buyLine:SetTexture("Interface\\Buttons\\WHITE8X8")
    buyLine:SetVertexColor(0.36, 0.72, 1.00, 0.88)
    buyLine:SetHeight(1)
    buyLine:Hide()
    p.buyLine = buyLine

    local buyTag = CreateFrame("Frame", nil, canvas, "BackdropTemplate")
    buyTag:SetSize(60, 14)
    buyTag:SetFrameLevel(canvas:GetFrameLevel() + 4)
    T.ApplyBox(buyTag, { 0.08, 0.18, 0.34, 0.98 }, { 0.36, 0.72, 1.00, 0.95 }, T.ROW_BACKDROP)
    buyTag.txt = T.CreateText(buyTag, 7, { 0.62, 0.86, 1.00, 1 }, "CENTER", "MIDDLE")
    buyTag.txt:SetAllPoints()
    buyTag:Hide()
    p.buyTag = buyTag

    -- SMA(5) trend line segments
    p.smaLines = {}
    if canvas.CreateLine then
        for i = 1, MAX_CANDLES - 1 do
            local ln = canvas:CreateLine(nil, "OVERLAY", nil, 2)
            ln:SetThickness(1.5)
            ln:SetColorTexture(1.00, 0.95, 0.82, 0.68)
            ln:Hide()
            p.smaLines[i] = ln
        end
    end

    -- Candlestick columns
    p.candles = {}
    for i = 1, MAX_CANDLES do
        local hit = CreateFrame("Frame", nil, canvas)
        hit:SetFrameLevel(canvas:GetFrameLevel() + 2)

        local wick = hit:CreateTexture(nil, "ARTWORK", nil, 1)
        wick:SetTexture("Interface\\Buttons\\WHITE8X8")
        hit.wick = wick

        local body = hit:CreateTexture(nil, "ARTWORK", nil, 2)
        body:SetTexture("Interface\\Buttons\\WHITE8X8")
        hit.body = body

        local dipDot = hit:CreateTexture(nil, "OVERLAY", nil, 3)
        dipDot:SetTexture("Interface\\Buttons\\WHITE8X8")
        dipDot:SetVertexColor(1.00, 0.84, 0.32, 0.98)
        dipDot:Hide()
        hit.dipDot = dipDot

        local execBuy = T.CreateText(hit, 7, { 0.45, 0.82, 1.00, 1 }, "CENTER", "MIDDLE", "OUTLINE")
        execBuy:SetText("B")
        execBuy:Hide()
        hit.execBuy = execBuy

        local execSell = T.CreateText(hit, 7, { 0.84, 0.68, 1.00, 1 }, "CENTER", "MIDDLE", "OUTLINE")
        execSell:SetText("S")
        execSell:Hide()
        hit.execSell = execSell

        local hl = hit:CreateTexture(nil, "OVERLAY", nil, 0)
        hl:SetTexture("Interface\\Buttons\\WHITE8X8")
        hl:SetVertexColor(1, 0.92, 0.66, 0.12)
        hl:SetAllPoints()
        hl:Hide()
        hit._hl = hl

        AttachBarHover(hit, function(meta)
            local c = meta.candle
            GameTooltip:AddLine(U.FormatCandleTimestamp(c.t, meta.tf), 1.00, 0.84, 0.36)
            GameTooltip:AddLine("Open:  " .. U.FormatMoney(c.o), 0.92, 0.88, 0.78)
            GameTooltip:AddLine("High:  " .. U.FormatMoney(c.h), 0.92, 0.88, 0.78)
            GameTooltip:AddLine("Low:   " .. U.FormatMoney(c.l), 0.92, 0.88, 0.78)
            local cc = (c.c >= c.o) and U.Colors.hit or U.Colors.lost
            GameTooltip:AddLine("Close: " .. cc .. U.FormatMoney(c.c) .. U.Colors.endc)
            if meta.floor > 0 then
                local fp = (c.c - meta.floor) / meta.floor
                local fc = c.c <= meta.floor and U.Colors.hit or U.Colors.close
                GameTooltip:AddLine("vs Floor: " .. fc .. U.FormatPct(fp, true) .. U.Colors.endc .. "  (" .. U.FormatMoneyShort(meta.floor) .. ")")
            end
            if meta.maxPrice > 0 then
                local mp = (c.l - meta.maxPrice) / meta.maxPrice
                local mc = c.l <= meta.maxPrice and U.Colors.hit or U.Colors.textDim
                GameTooltip:AddLine("Low vs Max: " .. mc .. U.FormatPct(mp, true) .. U.Colors.endc .. "  (" .. U.FormatMoneyShort(meta.maxPrice) .. ")")
            end
            if meta.avgSell and meta.avgSell > 0 then
                local sp = (c.c - meta.avgSell) / meta.avgSell
                local sc = c.c >= meta.avgSell and U.Colors.post or U.Colors.textDim
                GameTooltip:AddLine("vs Avg Sell: " .. sc .. U.FormatPct(sp, true) .. U.Colors.endc .. "  (" .. U.FormatMoneyShort(meta.avgSell) .. ")")
            end
            if meta.avgBuy and meta.avgBuy > 0 then
                local bp = (c.c - meta.avgBuy) / meta.avgBuy
                local bc = c.c <= meta.avgBuy and "|cff5bbcff" or U.Colors.textDim
                GameTooltip:AddLine("vs Avg Buy: " .. bc .. U.FormatPct(bp, true) .. U.Colors.endc .. "  (" .. U.FormatMoneyShort(meta.avgBuy) .. ")")
            end
            if meta.exec and (meta.exec.buys > 0 or meta.exec.sells > 0) then
                GameTooltip:AddLine(string.format("Trades: %d buy, %d post", meta.exec.buys or 0, meta.exec.sells or 0), 0.72, 0.88, 1.00)
            end
            GameTooltip:AddLine(string.format("Scans: %d   Supply: %d", c.v or 0, c.q or 0), 0.76, 0.70, 0.58)
            if (c.u or 0) > 0 then
                GameTooltip:AddLine(string.format("Buy-zone peak: %d under Max", c.u), 0.35, 0.92, 0.50)
            end
        end)

        hit:Hide()
        p.candles[i] = hit
    end

    p.xStartLbl = T.CreateText(canvas, 8, { 0.68, 0.60, 0.48, 1 }, "LEFT", "MIDDLE")
    p.xStartLbl:SetPoint("BOTTOMLEFT", 10, 5)
    p.xMidLbl = T.CreateText(canvas, 8, { 0.68, 0.60, 0.48, 1 }, "CENTER", "MIDDLE")
    p.xMidLbl:SetPoint("BOTTOM", canvas, "BOTTOMLEFT", 236, 5)
    p.xEndLbl = T.CreateText(canvas, 8, { 0.68, 0.60, 0.48, 1 }, "RIGHT", "MIDDLE")
    p.xEndLbl:SetPoint("BOTTOMRIGHT", -72, 5)

    p.chartEmpty = T.CreateText(canvas, 9, { 0.68, 0.60, 0.48, 1 }, "CENTER", "MIDDLE")
    p.chartEmpty:SetPoint("CENTER", -28, 0)
    p.chartEmpty:SetText("No candles recorded for this item yet — scan at the AH.")

    -- Sub-chart: Scan Activity / Buy-Zone Dips
    local volCard = CreateFrame("Frame", nil, p, "BackdropTemplate")
    volCard:SetPoint("TOPLEFT", 0, -242)
    volCard:SetSize(532, 60)
    T.ApplyBox(volCard, { 0.052, 0.040, 0.028, 0.96 }, U.Colors.borderSoft, T.ROW_BACKDROP)
    p.volCard = volCard

    local volTitle = T.CreateText(volCard, 8, { 0.92, 0.76, 0.42, 1 }, "LEFT", "MIDDLE")
    volTitle:SetPoint("TOPLEFT", 10, -5)
    volTitle:SetText("SCAN ACTIVITY & BUY-ZONE DIPS")

    local volLegend = T.CreateText(volCard, 8, { 0.76, 0.70, 0.58, 1 }, "RIGHT", "MIDDLE")
    volLegend:SetPoint("TOPRIGHT", -10, -5)
    volLegend:SetText("|cff4ade80Bull|r |cffef5350Bear|r |cffffd24dFlr|r |cff5eead4Max|r |cff5bbcffBuy|r |cffc4a1ffSell|r")

    p.volBars = {}
    for i = 1, MAX_CANDLES do
        local bar = volCard:CreateTexture(nil, "ARTWORK")
        bar:SetTexture("Interface\\Buttons\\WHITE8X8")
        bar:Hide()
        p.volBars[i] = bar

        local cap = volCard:CreateTexture(nil, "OVERLAY")
        cap:SetTexture("Interface\\Buttons\\WHITE8X8")
        cap:SetVertexColor(1.00, 0.84, 0.30, 0.98)
        cap:Hide()
        p.volBars[i .. "_cap"] = cap
    end

    -- Bottom summary strip + Scan & Pop Out / Clone buttons
    p.footStats = T.CreateText(p, 8, { 0.82, 0.76, 0.64, 1 }, "LEFT", "MIDDLE")
    p.footStats:SetPoint("TOPLEFT", 4, -310)
    p.footStats:SetWidth(404)

    local popOutBtn = T.CreateButton(p, opts.isPopout and "Clone" or "Pop Out", 62, 20, "default")
    popOutBtn:SetPoint("TOPRIGHT", 0, -306)
    popOutBtn:SetScript("OnClick", function()
        local id = hostState.chartItemID or E.GetDisplayItemID()
        local tf = opts.isPopout and NextTimeframe(hostState.chartTF or "15M") or (hostState.chartTF or "15M")
        P.PopOutChart(id, tf, hostState)
    end)
    popOutBtn:SetScript("OnEnter", function(self)
        if self:IsEnabled() then
            self:SetBackdropColor(self._hoverBg[1], self._hoverBg[2], self._hoverBg[3], self._hoverBg[4] or 1)
        end
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        if opts.isPopout then
            GameTooltip:AddLine("Clone Chart Window", 1.00, 0.84, 0.36)
            GameTooltip:AddLine("Opens another live window on the next timeframe.", 0.90, 0.84, 0.72)
        else
            GameTooltip:AddLine("Pop Out Live Chart", 1.00, 0.84, 0.36)
            GameTooltip:AddLine("Detach this graph into its own movable window.", 0.90, 0.84, 0.72)
            GameTooltip:AddLine("Open multiple windows to watch several items or timeframes at once.", 0.76, 0.70, 0.58, true)
        end
        GameTooltip:Show()
    end)
    popOutBtn:SetScript("OnLeave", function(self)
        self:SetBackdropColor(self._baseBg[1], self._baseBg[2], self._baseBg[3], self._baseBg[4] or 1)
        GameTooltip:Hide()
    end)
    p.popOutBtn = popOutBtn

    local scanNowBtn = T.CreateButton(p, "Scan", 52, 20, "gold")
    scanNowBtn:SetPoint("RIGHT", popOutBtn, "LEFT", -4, 0)
    scanNowBtn:SetScript("OnClick", function()
        local id = hostState.chartItemID or E.GetDisplayItemID()
        if id then
            E.SendNextScan(id)
        end
    end)
    p.scanNowBtn = scanNowBtn

    return p
end

-- Reusable multi-line copy/paste modal (CSV export & watchlist import/export)
local textModal
function P.ShowTextModal(titleText, bodyText, anchor, applyLabel, onApply)
    if not textModal then
        local f = CreateFrame("Frame", "SweepTextModalFrame", UIParent, "BackdropTemplate")
        f:SetSize(480, 296)
        f:SetFrameStrata("FULLSCREEN_DIALOG")
        f:SetMovable(true)
        f:EnableMouse(true)
        f:RegisterForDrag("LeftButton")
        f:SetScript("OnDragStart", f.StartMoving)
        f:SetScript("OnDragStop", f.StopMovingOrSizing)
        f:SetClampedToScreen(true)
        T.ApplyOuterFrame(f)

        f.title = T.CreateText(f, 13, { 1.00, 0.84, 0.36, 1 }, "LEFT", "MIDDLE")
        f.title:SetPoint("TOPLEFT", 16, -14)
        f.title:SetWidth(410)

        local closeBtn = T.CreateButton(f, "X", 22, 20, "default")
        closeBtn:SetPoint("TOPRIGHT", -12, -12)
        closeBtn:SetScript("OnClick", function() f:Hide() end)

        local hint = T.CreateText(f, 9, { 0.76, 0.70, 0.58, 1 }, "LEFT", "MIDDLE")
        hint:SetPoint("TOPLEFT", 16, -38)
        hint:SetWidth(448)
        f.hint = hint

        local boxFrame = CreateFrame("Frame", nil, f, "BackdropTemplate")
        boxFrame:SetPoint("TOPLEFT", 14, -56)
        boxFrame:SetSize(452, 194)
        T.ApplyBox(boxFrame, { 0.05, 0.038, 0.025, 0.98 }, U.Colors.borderSoft, T.ROW_BACKDROP)

        local scroll = CreateFrame("ScrollFrame", "SweepTextModalScroll", boxFrame, "UIPanelScrollFrameTemplate")
        scroll:SetPoint("TOPLEFT", 6, -6)
        scroll:SetPoint("BOTTOMRIGHT", -24, 6)

        local edit = CreateFrame("EditBox", nil, scroll)
        edit:SetMultiLine(true)
        edit:SetAutoFocus(false)
        edit:SetFont(T.FONT, 9, "")
        edit:SetTextColor(0.95, 0.90, 0.78, 1)
        edit:SetWidth(416)
        edit:SetScript("OnEscapePressed", function() f:Hide() end)
        scroll:SetScrollChild(edit)
        f.edit = edit

        local selectBtn = T.CreateButton(f, "Select All", 90, 22, "gold")
        selectBtn:SetPoint("BOTTOMLEFT", 14, 12)
        selectBtn:SetScript("OnClick", function()
            f.edit:SetFocus()
            f.edit:HighlightText()
        end)

        local applyBtn = T.CreateButton(f, "Import", 96, 22, "green")
        applyBtn:SetPoint("BOTTOMRIGHT", -14, 12)
        applyBtn:SetScript("OnClick", function()
            if f._onApply then
                f._onApply(f.edit:GetText() or "")
            end
            f:Hide()
        end)
        f.applyBtn = applyBtn

        f:Hide()
        textModal = f
    end

    textModal.title:SetText(titleText or "SWEEP")
    textModal.edit:SetText(bodyText or "")
    textModal._onApply = onApply
    if applyLabel and onApply then
        textModal.hint:SetText("Paste data below and click " .. applyLabel .. ".")
        textModal.applyBtn.label:SetText(applyLabel)
        textModal.applyBtn:Show()
    else
        textModal.hint:SetText("Press Ctrl+C / Cmd+C to copy.")
        textModal.applyBtn:Hide()
    end

    textModal:ClearAllPoints()
    if anchor then
        textModal:SetPoint("CENTER", anchor, "CENTER", 0, 0)
    else
        textModal:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
    end
    textModal:Show()
    textModal:Raise()
    textModal.edit:SetFocus()
    textModal.edit:HighlightText()
end

-- Per-Item Profit Leaderboard sub-panel inside PROGRESS tab
local LB_ROWS = 15
local function BuildLeaderboardPanel(parent)
    local p = CreateFrame("Frame", nil, parent)
    p:SetPoint("TOPLEFT", 14, -72)
    p:SetSize(532, 326)
    p:Hide()

    p.sortBy = "profit"
    p.offset = 0

    local sortHdr = T.CreateText(p, 9, { 0.88, 0.76, 0.44, 1 }, "LEFT", "MIDDLE")
    sortHdr:SetPoint("TOPLEFT", 2, -3)
    sortHdr:SetText("PER-ITEM PROFIT LEADERBOARD")

    p.sortBtns = {}
    local sorts = {
        { key = "spread", label = "Spread", w = 52 },
        { key = "qty",    label = "Qty",    w = 38 },
        { key = "roi",    label = "ROI",    w = 38 },
        { key = "profit", label = "Profit", w = 48 },
    }
    local prev = nil
    for _, s in ipairs(sorts) do
        local b = T.CreateToggleButton(p, s.label, s.w, 18)
        if not prev then
            b:SetPoint("TOPRIGHT", 0, 0)
        else
            b:SetPoint("RIGHT", prev, "LEFT", -3, 0)
        end
        b:SetScript("OnClick", function()
            p.sortBy = s.key
            p.offset = 0
            P.RefreshLedger()
        end)
        p.sortBtns[s.key] = b
        prev = b
    end

    local hdr = CreateFrame("Frame", nil, p, "BackdropTemplate")
    hdr:SetPoint("TOPLEFT", 0, -22)
    hdr:SetSize(532, 20)
    T.ApplyBox(hdr, { 0.16, 0.115, 0.072, 0.96 }, U.Colors.border, T.ROW_BACKDROP)

    local c1 = T.CreateText(hdr, 8, { 0.92, 0.76, 0.42, 1 }, "LEFT");  c1:SetPoint("LEFT", 8, 0);   c1:SetWidth(166); c1:SetText("ITEM")
    local c2 = T.CreateText(hdr, 8, { 0.92, 0.76, 0.42, 1 }, "RIGHT"); c2:SetPoint("LEFT", 176, 0); c2:SetWidth(54);  c2:SetText("BOUGHT")
    local c3 = T.CreateText(hdr, 8, { 0.92, 0.76, 0.42, 1 }, "RIGHT"); c3:SetPoint("LEFT", 232, 0); c3:SetWidth(66);  c3:SetText("AVG BUY")
    local c4 = T.CreateText(hdr, 8, { 0.92, 0.76, 0.42, 1 }, "RIGHT"); c4:SetPoint("LEFT", 300, 0); c4:SetWidth(66);  c4:SetText("AVG SELL")
    local c5 = T.CreateText(hdr, 8, { 0.92, 0.76, 0.42, 1 }, "RIGHT"); c5:SetPoint("LEFT", 368, 0); c5:SetWidth(52);  c5:SetText("ROI")
    local c6 = T.CreateText(hdr, 8, { 0.92, 0.76, 0.42, 1 }, "RIGHT"); c6:SetPoint("LEFT", 422, 0); c6:SetWidth(100); c6:SetText("NET PROFIT")

    p.rows = {}
    for i = 1, LB_ROWS do
        local row = CreateFrame("Frame", nil, p, "BackdropTemplate")
        row:SetPoint("TOPLEFT", 0, -44 - (i - 1) * 18)
        row:SetSize(532, 17)
        if i % 2 == 0 then
            T.ApplyBox(row, { 0.125, 0.092, 0.060, 0.88 }, { 0.34, 0.26, 0.15, 0.55 }, T.ROW_BACKDROP)
        else
            T.ApplyBox(row, { 0.092, 0.068, 0.044, 0.88 }, { 0.34, 0.26, 0.15, 0.55 }, T.ROW_BACKDROP)
        end
        row.item   = T.CreateText(row, 9, nil, "LEFT");  row.item:SetPoint("LEFT", 8, 0);    row.item:SetWidth(166)
        row.qty    = T.CreateText(row, 9, nil, "RIGHT"); row.qty:SetPoint("LEFT", 176, 0);   row.qty:SetWidth(54)
        row.buy    = T.CreateText(row, 9, nil, "RIGHT"); row.buy:SetPoint("LEFT", 232, 0);   row.buy:SetWidth(66)
        row.sell   = T.CreateText(row, 9, nil, "RIGHT"); row.sell:SetPoint("LEFT", 300, 0);  row.sell:SetWidth(66)
        row.roi    = T.CreateText(row, 9, nil, "RIGHT"); row.roi:SetPoint("LEFT", 368, 0);   row.roi:SetWidth(52)
        row.profit = T.CreateText(row, 9, nil, "RIGHT"); row.profit:SetPoint("LEFT", 422, 0); row.profit:SetWidth(100)
        p.rows[i] = row
    end

    p.empty = T.CreateText(p, 10, { 0.72, 0.65, 0.52, 1 }, "CENTER", "MIDDLE")
    p.empty:SetPoint("CENTER", 0, -10)
    p.empty:SetText("Buy or post items to rank profitability.")

    p:EnableMouseWheel(true)
    p:SetScript("OnMouseWheel", function(_, delta)
        local list = C.GetItemLeaderboard(p.sortBy)
        local maxOff = math.max(0, #list - LB_ROWS)
        p.offset = math.max(0, math.min(maxOff, p.offset - delta * 2))
        P.RefreshLedger()
    end)

    return p
end

local function RefreshLeaderboardTab(f)
    local p = f.leaderboardPanel
    if not p then return end
    for k, btn in pairs(p.sortBtns) do
        btn:SetActive(p.sortBy == k)
    end
    local list = C.GetItemLeaderboard(p.sortBy)
    p.empty:SetShown(#list == 0)

    for i = 1, LB_ROWS do
        local row = p.rows[i]
        local r = list[i + p.offset]
        if r then
            row.item:SetText(U.Colors.text .. r.name .. U.Colors.endc)
            row.qty:SetText(tostring(r.boughtQty))
            row.buy:SetText(r.avgBuy > 0 and ("|cff5bbcff" .. U.FormatMoneyShort(r.avgBuy) .. "|r") or (U.Colors.textMute .. "-" .. U.Colors.endc))
            row.sell:SetText(r.avgSell > 0 and (U.Colors.post .. U.FormatMoneyShort(r.avgSell) .. U.Colors.endc) or (U.Colors.textMute .. "-" .. U.Colors.endc))
            local pc = r.estProfit >= 0 and U.Colors.hit or U.Colors.lost
            row.roi:SetText(r.spent > 0 and (pc .. U.FormatPct(r.roi, true) .. U.Colors.endc) or (U.Colors.textMute .. "-" .. U.Colors.endc))
            row.profit:SetText(pc .. (r.estProfit >= 0 and "+" or "") .. U.FormatMoneyShort(r.estProfit) .. U.Colors.endc)
            row:Show()
        else
            row:Hide()
        end
    end
end

function P.ShowLedgerTab(anchor, tabKey)
    if not ledgerFrame then
        P.ToggleLedger(anchor)
    else
        ledgerFrame:ClearAllPoints()
        if anchor then
            ledgerFrame:SetPoint("CENTER", anchor, "CENTER", 0, 0)
        else
            ledgerFrame:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
        end
        ledgerFrame:Show()
    end
    if ledgerFrame and tabKey then
        SetActiveTab(ledgerFrame, tabKey)
    end
end

function P.ToggleLedger(anchor)
    if ledgerFrame and ledgerFrame:IsShown() then
        ledgerFrame:Hide()
        return
    end

    if not ledgerFrame then
        local f = CreateFrame("Frame", "SweepLedgerFrame", UIParent, "BackdropTemplate")
        f:SetSize(560, 440)
        f:SetFrameStrata("DIALOG")
        f:SetMovable(true)
        f:EnableMouse(true)
        f:RegisterForDrag("LeftButton")
        f:SetScript("OnDragStart", f.StartMoving)
        f:SetScript("OnDragStop", f.StopMovingOrSizing)
        f:SetClampedToScreen(true)
        T.ApplyOuterFrame(f)

        local title = T.CreateText(f, 14, { 1.00, 0.84, 0.36, 1 }, "LEFT", "MIDDLE")
        title:SetPoint("TOPLEFT", 16, -15)
        title:SetText("SWEEP LEDGER")

        local hdrBest = T.CreateText(f, 9, { 0.48, 0.88, 0.56, 1 }, "LEFT", "MIDDLE")
        hdrBest:SetPoint("LEFT", title, "RIGHT", 12, -1)
        hdrBest:SetWidth(220)
        f.hdrBest = hdrBest

        local closeBtn = T.CreateButton(f, "X", 22, 20, "default")
        closeBtn:SetPoint("TOPRIGHT", -12, -12)
        closeBtn:SetScript("OnClick", function() f:Hide() end)

        local botDiv = T.CreateDivider(f, false, 1)
        botDiv:SetPoint("BOTTOMLEFT", 14, 38)
        botDiv:SetPoint("BOTTOMRIGHT", -14, 38)
        f.botDiv = botDiv

        local clearBtn = T.CreateButton(f, "Clear Log", 80, 20, "red")
        clearBtn:SetPoint("BOTTOMLEFT", 14, 12)
        clearBtn:SetScript("OnClick", function(self)
            ArmOrRunClear(self, function()
                if f.activeTab == "best" then
                    C.ClearTimeStats()
                elseif f.activeTab == "gold" then
                    C.ClearGoldHistory()
                elseif f.activeTab == "chart" then
                    local id = f.chartItemID or E.GetDisplayItemID()
                    if id then C.ClearPriceCandles(id) end
                else
                    C.ClearLedger()
                end
                P.RefreshLedger()
            end)
        end)
        f.clearBtn = clearBtn

        local exportCsvBtn = T.CreateButton(f, "Export CSV", 78, 20, "default")
        exportCsvBtn:SetPoint("BOTTOMRIGHT", -14, 12)
        exportCsvBtn:SetScript("OnClick", function()
            if f.activeTab == "gold" then
                P.ShowTextModal("Export Gold CSV", C.ExportGoldCSV(), f)
            elseif f.activeTab == "progress" and f.showLeaderboard then
                P.ShowTextModal("Export Leaderboard CSV", C.ExportLeaderboardCSV(), f)
            else
                P.ShowTextModal("Export Ledger CSV", C.ExportLedgerCSV(), f)
            end
        end)
        f.exportCsvBtn = exportCsvBtn

        local lbBtn = T.CreateToggleButton(f, "Items", 56, 20)
        lbBtn:SetPoint("BOTTOMLEFT", 14, 12)
        lbBtn:SetScript("OnClick", function()
            f.showLeaderboard = not f.showLeaderboard
            SetActiveTab(f, "progress")
        end)
        lbBtn:Hide()
        f.leaderboardBtn = lbBtn

        local div = T.CreateDivider(f, false, 1)
        div:SetPoint("TOPLEFT", 14, -38)
        div:SetPoint("TOPRIGHT", -14, -38)

        -- Tab buttons
        f.tabHistory = T.CreateToggleButton(f, "HISTORY", 66, 22)
        f.tabHistory:SetPoint("TOPLEFT", 14, -44)
        f.tabHistory:SetScript("OnClick", function() SetActiveTab(f, "history") end)

        f.tabProgress = T.CreateToggleButton(f, "PROGRESS", 72, 22)
        f.tabProgress:SetPoint("LEFT", f.tabHistory, "RIGHT", 4, 0)
        f.tabProgress:SetScript("OnClick", function() SetActiveTab(f, "progress") end)

        f.tabBest = T.CreateToggleButton(f, "BEST TIMES", 80, 22)
        f.tabBest:SetPoint("LEFT", f.tabProgress, "RIGHT", 4, 0)
        f.tabBest:SetScript("OnClick", function() SetActiveTab(f, "best") end)

        f.tabGold = T.CreateToggleButton(f, "GOLD", 52, 22)
        f.tabGold:SetPoint("LEFT", f.tabBest, "RIGHT", 4, 0)
        f.tabGold:SetScript("OnClick", function() SetActiveTab(f, "gold") end)

        f.tabChart = T.CreateToggleButton(f, "CHART", 58, 22)
        f.tabChart:SetPoint("LEFT", f.tabGold, "RIGHT", 4, 0)
        f.tabChart:SetScript("OnClick", function() SetActiveTab(f, "chart") end)

        -- Timeframe buttons (Progress tab)
        f.progressRange = 14
        f.rangeBtns = {}
        local ranges = {
            { key = 7,   label = "7D" },
            { key = 14,  label = "14D" },
            { key = 30,  label = "30D" },
            { key = 0,   label = "ALL" },
        }
        local prevRight = nil
        for i = #ranges, 1, -1 do
            local r = ranges[i]
            local b = T.CreateToggleButton(f, r.label, 36, 20)
            if not prevRight then
                b:SetPoint("TOPRIGHT", -14, -45)
            else
                b:SetPoint("RIGHT", prevRight, "LEFT", -4, 0)
            end
            b:SetScript("OnClick", function()
                f.progressRange = r.key
                P.RefreshLedger()
            end)
            f.rangeBtns[r.key] = b
            prevRight = b
        end

        -- Metric toggle buttons (Best Times tab)
        f.bestMetric = "hitRate"
        f.metricBtns = {}
        local btnProfit = T.CreateToggleButton(f, "Profit", 52, 20)
        btnProfit:SetPoint("TOPRIGHT", -14, -45)
        btnProfit:SetScript("OnClick", function()
            f.bestMetric = "profit"
            P.RefreshLedger()
        end)
        f.metricBtns.profit = btnProfit

        local btnRate = T.CreateToggleButton(f, "Hit Rate", 64, 20)
        btnRate:SetPoint("RIGHT", btnProfit, "LEFT", -4, 0)
        btnRate:SetScript("OnClick", function()
            f.bestMetric = "hitRate"
            P.RefreshLedger()
        end)
        f.metricBtns.hitRate = btnRate

        -- Candle timeframe buttons (Chart tab)
        f.chartTF = "15M"
        f.tfBtns = {}
        local tfs = { "15M", "1H", "4H", "1D" }
        local prevTf = nil
        for i = #tfs, 1, -1 do
            local tf = tfs[i]
            local b = T.CreateToggleButton(f, tf, 36, 20)
            if not prevTf then
                b:SetPoint("TOPRIGHT", -14, -45)
            else
                b:SetPoint("RIGHT", prevTf, "LEFT", -4, 0)
            end
            b:SetScript("OnClick", function()
                f.chartTF = tf
                P.RefreshLedger()
            end)
            f.tfBtns[tf] = b
            prevTf = b
        end

        -- Sub-panels
        f.historyPanel = BuildHistoryPanel(f)
        f.progressPanel = BuildProgressPanel(f)
        f.leaderboardPanel = BuildLeaderboardPanel(f)
        f.bestPanel = BuildBestTimesPanel(f)
        f.goldPanel = BuildGoldPanel(f)
        f.chartPanel = BuildChartPanel(f, f)

        ledgerFrame = f
        SetActiveTab(f, "history")
    end

    ledgerFrame:ClearAllPoints()
    if anchor then
        ledgerFrame:SetPoint("CENTER", anchor, "CENTER", 0, 0)
    else
        ledgerFrame:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
    end
    ledgerFrame:Show()
    P.RefreshLedger()
end

local function RefreshHistoryTab(f)
    local p = f.historyPanel
    local ledger = C.db.ledger or {}

    local boughtQty, spent, estProfit, postedQty = 0, 0, 0, 0
    for _, r in ipairs(ledger) do
        if r.kind == "BUY" then
            boughtQty = boughtQty + (r.qty or 0)
            spent = spent + (r.totalPrice or 0)
            estProfit = estProfit + (r.estProfit or 0)
        elseif r.kind == "POST" then
            postedQty = postedQty + (r.qty or 0)
        end
    end

    local roi = spent > 0 and (estProfit / spent) or 0
    p.summary:SetText(string.format(
        "%sEntries:%s %d   %sBought:%s %d (%s)   %sNet Est:%s %s%s%s %s(%s)%s   %sPosted:%s %d",
        U.Colors.textDim, U.Colors.endc, #ledger,
        U.Colors.buy, U.Colors.endc, boughtQty, U.FormatMoneyShort(spent),
        U.Colors.hit, U.Colors.endc,
        estProfit >= 0 and U.Colors.hit or U.Colors.lost,
        estProfit >= 0 and "+" or "", U.FormatMoneyShort(estProfit),
        U.Colors.textDim, U.FormatPct(roi, true), U.Colors.endc,
        U.Colors.post, U.Colors.endc, postedQty
    ))

    p.empty:SetShown(#ledger == 0)

    for i = 1, LEDGER_ROWS do
        local row = p.rows[i]
        local rec = ledger[i + p.offset]
        if rec then
            local kc = rec.kind == "BUY" and U.Colors.buy or U.Colors.post
            row.kind:SetText(kc .. (rec.kind or "?") .. U.Colors.endc)
            local label = rec.name or ("#" .. tostring(rec.itemID))
            if rec.tag and rec.tag ~= "" then
                label = label .. " " .. U.Colors.tag .. rec.tag .. U.Colors.endc
            end
            row.item:SetText(label)
            row.qty:SetText(tostring(rec.qty or 0))
            row.total:SetText(U.FormatMoney(rec.totalPrice or 0))
            if rec.kind == "BUY" then
                local pr = rec.estProfit or 0
                local pc = pr >= 0 and U.Colors.hit or U.Colors.lost
                row.prof:SetText(pc .. (pr >= 0 and "+" or "") .. U.FormatMoneyShort(pr) .. U.Colors.endc)
            else
                row.prof:SetText(U.Colors.textMute .. U.FormatMoneyShort(rec.unitPrice or 0) .. " ea" .. U.Colors.endc)
            end
            row:Show()
        else
            row:Hide()
        end
    end
end

local function RefreshProgressTab(f)
    local p = f.progressPanel
    for k, btn in pairs(f.rangeBtns) do
        btn:SetActive(f.progressRange == k)
    end

    local data = C.GetDailyProgress(f.progressRange)
    local profCol = data.totalProfit >= 0 and U.Colors.hit or U.Colors.lost
    p.sumTop:SetText(string.format(
        "%sNet Est:%s %s%s%s%s   %sAvg/Active Day:%s %s%s%s%s   %sSpent:%s %s   %sROI:%s %s",
        U.Colors.textDim, U.Colors.endc, profCol, data.totalProfit >= 0 and "+" or "", U.FormatMoneyShort(data.totalProfit), U.Colors.endc,
        U.Colors.textDim, U.Colors.endc, data.avgPerDay >= 0 and U.Colors.hit or U.Colors.lost, data.avgPerDay >= 0 and "+" or "", U.FormatMoneyShort(data.avgPerDay), U.Colors.endc,
        U.Colors.textDim, U.Colors.endc, U.FormatMoneyShort(data.totalSpent),
        U.Colors.textDim, U.Colors.endc, U.FormatPct(data.roi, true)
    ))

    local bestDayStr = data.bestDay
        and string.format("%s (%s+%s%s)", data.bestDay.label, U.Colors.hit, U.FormatMoneyShort(data.bestDay.profit), U.Colors.endc)
        or (U.Colors.textMute .. "-" .. U.Colors.endc)
    p.sumBot:SetText(string.format(
        "%sBuys:%s %d (x%d)   %sScans:%s %d   %sHits:%s %d   %sActive Days:%s %d   %sBest Day:%s %s",
        U.Colors.buy, U.Colors.endc, data.totalBuys, data.totalQty,
        U.Colors.textDim, U.Colors.endc, data.totalChecks,
        U.Colors.hit, U.Colors.endc, data.totalHits,
        U.Colors.textDim, U.Colors.endc, data.activeDays,
        U.Colors.gold, U.Colors.endc, bestDayStr
    ))

    -- Pick up to last MAX_DAILY_BARS days for crisp bars
    local days = data.days
    local startIdx = math.max(1, #days - MAX_DAILY_BARS + 1)
    local slice = {}
    for i = startIdx, #days do
        slice[#slice + 1] = days[i]
    end
    local n = #slice
    local hasAny = (data.totalBuys > 0 or data.totalChecks > 0)
    p.dailyTitle:SetText(#days > MAX_DAILY_BARS
        and ("DAILY EST. PROFIT (LAST " .. MAX_DAILY_BARS .. " DAYS)")
        or "DAILY EST. PROFIT (NET AFTER 5% AH CUT)")

    p.dailyEmpty:SetShown(not hasAny)
    p.cumEmpty:SetShown(data.totalBuys == 0)

    if n == 0 or not hasAny then
        for i = 1, MAX_DAILY_BARS do
            p.dailyBars[i]:Hide()
            p.cumBars[i]:Hide()
        end
        p.dailyZeroLine:Hide()
        p.dailyStartLbl:SetText("")
        p.dailyEndLbl:SetText("")
        p.dailyRightLbl:SetText("")
        p.cumStartLbl:SetText("")
        p.cumEndLbl:SetText("")
        p.cumRightLbl:SetText("")
    else
        local innerW = 508
        local gap = n > 18 and 2 or 4
        local barW = math.max(4, math.floor((innerW - gap * (n - 1)) / n))
        local usedW = barW * n + gap * (n - 1)
        local leftX = math.floor((532 - usedW) / 2)

        -- Daily scale
        local maxPos, maxNeg = 0, 0
        local maxCum, minCum = 0, 0
        for _, d in ipairs(slice) do
            if d.profit > maxPos then maxPos = d.profit end
            if d.profit < maxNeg then maxNeg = d.profit end
            if d.cumProfit > maxCum then maxCum = d.cumProfit end
            if d.cumProfit < minCum then minCum = d.cumProfit end
        end

        local dailyH = 56
        local dailyTopY = 18 -- below title from bottom coords inside 94px frame: bottom=16, top=72
        local hasNeg = maxNeg < 0
        local zeroY
        if hasNeg and maxPos > 0 then
            local span = maxPos - maxNeg
            zeroY = dailyTopY + math.floor(((-maxNeg) / span) * dailyH)
        elseif hasNeg then
            zeroY = dailyTopY + dailyH
        else
            zeroY = dailyTopY
        end
        p.dailyZeroLine:ClearAllPoints()
        p.dailyZeroLine:SetPoint("BOTTOMLEFT", leftX, zeroY)
        p.dailyZeroLine:SetWidth(usedW)
        p.dailyZeroLine:Show()

        p.dailyRightLbl:SetText(maxPos > 0 and ("Peak +" .. U.FormatMoneyShort(maxPos)) or "")
        p.dailyStartLbl:SetText(slice[1].label)
        p.dailyEndLbl:SetText(slice[n].label)

        local spanDaily = math.max(1, maxPos - maxNeg)
        for i = 1, MAX_DAILY_BARS do
            local bf = p.dailyBars[i]
            local d = slice[i]
            if d then
                bf._data = d
                local x = leftX + (i - 1) * (barW + gap)
                bf:ClearAllPoints()
                bf:SetPoint("BOTTOMLEFT", x, dailyTopY)
                bf:SetSize(barW, dailyH)
                bf.tex:ClearAllPoints()
                if d.profit > 0 then
                    local h = math.max(3, math.floor((d.profit / spanDaily) * dailyH))
                    bf.tex:SetPoint("BOTTOMLEFT", bf:GetParent(), "BOTTOMLEFT", x, zeroY)
                    bf.tex:SetSize(barW, h)
                    bf.tex:SetVertexColor(U.RGB.hit[1], U.RGB.hit[2], U.RGB.hit[3], 0.92)
                elseif d.profit < 0 then
                    local h = math.max(3, math.floor(((-d.profit) / spanDaily) * dailyH))
                    bf.tex:SetPoint("TOPLEFT", bf:GetParent(), "BOTTOMLEFT", x, zeroY)
                    bf.tex:SetSize(barW, h)
                    bf.tex:SetVertexColor(U.RGB.lost[1], U.RGB.lost[2], U.RGB.lost[3], 0.92)
                else
                    bf.tex:SetPoint("BOTTOMLEFT", bf:GetParent(), "BOTTOMLEFT", x, zeroY)
                    bf.tex:SetSize(barW, d.checks > 0 and 2 or 1)
                    bf.tex:SetVertexColor(0.42, 0.36, 0.28, d.checks > 0 and 0.65 or 0.30)
                end
                bf:Show()
            else
                bf:Hide()
            end
        end

        -- Cumulative chart
        local cumH = 52
        local cumBaseY = 18
        local cumSpan = math.max(1, maxCum - math.min(0, minCum))
        local cumFloor = math.min(0, minCum)
        p.cumRightLbl:SetText(data.totalBuys > 0 and ((data.totalProfit >= 0 and "+" or "") .. U.FormatMoneyShort(slice[n].cumProfit)) or "")
        p.cumStartLbl:SetText(slice[1].label)
        p.cumEndLbl:SetText(slice[n].label)

        for i = 1, MAX_DAILY_BARS do
            local cf = p.cumBars[i]
            local d = slice[i]
            if d and data.totalBuys > 0 then
                cf._data = d
                local x = leftX + (i - 1) * (barW + gap)
                cf:ClearAllPoints()
                cf:SetPoint("BOTTOMLEFT", x, cumBaseY)
                cf:SetSize(barW, cumH)
                local norm = (d.cumProfit - cumFloor) / cumSpan
                local h = math.max(2, math.floor(norm * cumH))
                cf.tex:ClearAllPoints()
                cf.tex:SetPoint("BOTTOMLEFT", cf:GetParent(), "BOTTOMLEFT", x, cumBaseY)
                cf.tex:SetSize(barW, h)
                cf.cap:ClearAllPoints()
                cf.cap:SetPoint("BOTTOMLEFT", cf.tex, "TOPLEFT", 0, 0)
                cf.cap:SetSize(barW, 2)
                if d.cumProfit >= 0 then
                    cf.tex:SetVertexColor(0.22, 0.56, 0.34, 0.72)
                    cf.cap:SetVertexColor(1.00, 0.84, 0.36, 0.98)
                else
                    cf.tex:SetVertexColor(0.58, 0.20, 0.18, 0.78)
                    cf.cap:SetVertexColor(0.96, 0.42, 0.36, 0.98)
                end
                cf:Show()
            else
                cf:Hide()
            end
        end
    end

    -- Recent active days (newest first)
    local active = {}
    for i = #days, 1, -1 do
        local d = days[i]
        if d.buys > 0 or d.checks > 0 or d.posts > 0 then
            active[#active + 1] = d
            if #active >= RECENT_DAY_ROWS then break end
        end
    end
    for i = 1, RECENT_DAY_ROWS do
        local row = p.recentRows[i]
        local d = active[i]
        if d then
            row.date:SetText(U.Colors.text .. d.dateKey .. U.Colors.endc)
            row.scans:SetText(U.Colors.textDim .. d.checks .. " / " .. U.Colors.hit .. d.hits .. U.Colors.endc)
            row.buys:SetText(d.buys > 0 and (U.Colors.buy .. d.buys .. " (x" .. d.qty .. ")" .. U.Colors.endc) or (U.Colors.textMute .. "-" .. U.Colors.endc))
            row.spent:SetText(d.spent > 0 and U.FormatMoneyShort(d.spent) or (U.Colors.textMute .. "-" .. U.Colors.endc))
            if d.buys > 0 then
                local pc = d.profit >= 0 and U.Colors.hit or U.Colors.lost
                row.profit:SetText(pc .. (d.profit >= 0 and "+" or "") .. U.FormatMoneyShort(d.profit) .. U.Colors.endc)
                row.roi:SetText(pc .. U.FormatPct(d.roi, true) .. U.Colors.endc)
            else
                row.profit:SetText(U.Colors.textMute .. "-" .. U.Colors.endc)
                row.roi:SetText(U.Colors.textMute .. "-" .. U.Colors.endc)
            end
            row:Show()
        else
            row:Hide()
        end
    end
end

local function RefreshBestTimesTab(f)
    local p = f.bestPanel
    for k, btn in pairs(f.metricBtns) do
        btn:SetActive(f.bestMetric == k)
    end

    local info = C.GetBestScanTimes(f.bestMetric)
    local isProfit = (info.metric == "profit")

    -- Top highlight cards
    if info.bestHour then
        local bh = info.bestHour
        p.bestHourCard.val:SetText(bh.range)
        if isProfit then
            p.bestHourCard.sub:SetText(string.format("%s+%s%s  ·  %d buys", U.Colors.hit, U.FormatMoneyShort(bh.estProfit), U.Colors.endc, bh.buys))
        else
            local rateTxt = bh.checks > 0 and string.format("%.1f%% hit", bh.hitRate * 100) or "no checks"
            p.bestHourCard.sub:SetText(string.format("%s  ·  %d/%d", rateTxt, bh.hits, bh.checks))
        end
    else
        p.bestHourCard.val:SetText(U.Colors.textMute .. "--" .. U.Colors.endc)
        p.bestHourCard.sub:SetText("Keep scanning to learn")
    end

    if info.bestWindow then
        local bw = info.bestWindow
        p.bestWinCard.val:SetText(U.Colors.hit .. bw.label .. U.Colors.endc)
        if isProfit then
            p.bestWinCard.sub:SetText(string.format("%s+%s%s  ·  %d buys", U.Colors.hit, U.FormatMoneyShort(bw.estProfit), U.Colors.endc, bw.buys))
        else
            p.bestWinCard.sub:SetText(string.format("%.1f%% hit  ·  %d checks", bw.hitRate * 100, bw.checks))
        end
    else
        p.bestWinCard.val:SetText(U.Colors.textMute .. "--" .. U.Colors.endc)
        p.bestWinCard.sub:SetText("Need 10+ checks in 2h")
    end

    local cur = info.hours[info.currentHour]
    p.currentHrCard.val:SetText(U.Colors.text .. cur.range .. U.Colors.endc)
    if cur.checks < 10 then
        p.currentHrCard.sub:SetText(string.format("Warming up (%d/10 checks)", cur.checks))
    elseif isProfit then
        local avgProfit = info.activeHours > 0 and (info.totalProfit / info.activeHours) or 0
        local verdict = cur.estProfit >= avgProfit and (U.Colors.hit .. "Above avg" .. U.Colors.endc) or (U.Colors.textDim .. "Below avg" .. U.Colors.endc)
        p.currentHrCard.sub:SetText(string.format("%s  ·  +%s", verdict, U.FormatMoneyShort(cur.estProfit)))
    else
        local verdict = cur.smoothedRate >= info.priorHitRate and (U.Colors.hit .. "Above avg" .. U.Colors.endc) or (U.Colors.textDim .. "Below avg" .. U.Colors.endc)
        p.currentHrCard.sub:SetText(string.format("%s  ·  %.1f%% hit", verdict, cur.hitRate * 100))
    end

    p.hrChartTitle:SetText(isProfit
        and "24-HOUR EST. PROFIT (LOCAL TIME)"
        or "24-HOUR HIT RATE (LOCAL TIME)")
    p.hrCoverage:SetText(string.format("%d checks  ·  %d hits  ·  %d/24 hrs", info.totalChecks, info.totalHits, info.activeHours))

    local hasData = (info.totalChecks > 0 or info.totalBuys > 0)
    p.hrEmpty:SetShown(not hasData)

    -- Compute bar scale
    local maxVal = 0
    for h = 0, 23 do
        local d = info.hours[h]
        local v = isProfit and d.estProfit or (d.hasEnough and d.smoothedRate or 0)
        if not isProfit and v == 0 and d.checks > 0 then
            v = d.hitRate * 0.5
        end
        if v > maxVal then maxVal = v end
    end
    if maxVal <= 0 then maxVal = 1 end

    local bestH = info.bestHour and info.bestHour.hour or nil
    local maxBarH = 110

    -- Average line for Hit Rate view
    if not isProfit and info.totalChecks >= 10 and info.priorHitRate > 0 then
        local avgY = 23 + math.min(maxBarH, math.max(3, math.floor((info.priorHitRate / maxVal) * maxBarH)))
        p.hrAvgLine:ClearAllPoints()
        p.hrAvgLine:SetPoint("BOTTOMLEFT", 14, avgY)
        p.hrAvgLine:SetPoint("BOTTOMRIGHT", -14, avgY)
        p.hrAvgLine:Show()
    else
        p.hrAvgLine:Hide()
    end

    for h = 0, 23 do
        local bar = p.hrBars[h]
        local d = info.hours[h]
        d.isNow = (h == info.currentHour)
        bar._data = d
        bar.nowTick:SetShown(d.isNow)

        if d.isNow then
            bar.lbl:SetText(U.FormatHourShort(h))
            bar.lbl:SetTextColor(1.00, 0.86, 0.34, 1)
        elseif h % 3 == 0 then
            bar.lbl:SetText(U.FormatHourShort(h))
            bar.lbl:SetTextColor(0.66, 0.58, 0.46, 1)
        else
            bar.lbl:SetText("")
        end

        local val = isProfit and math.max(0, d.estProfit) or (d.checks > 0 and d.smoothedRate or 0)
        local hasActivity = isProfit and (d.estProfit > 0 or d.buys > 0) or (d.checks > 0 or d.buys > 0)

        if hasActivity and val > 0 then
            local bh = math.max(5, math.floor((val / maxVal) * maxBarH))
            if not isProfit and not d.hasEnough then
                bh = math.min(bh, math.floor(maxBarH * 0.55))
            end
            bar.tex:SetHeight(bh)
            if bestH == h then
                bar.tex:SetVertexColor(0.96, 0.78, 0.22, 0.96)
                bar.cap:SetVertexColor(1.00, 0.92, 0.58, 1.00)
                bar.cap:Show()
            elseif (not isProfit and d.hasEnough and d.smoothedRate >= info.priorHitRate * 1.15)
                or (isProfit and info.activeHours > 0 and d.estProfit >= (info.totalProfit / info.activeHours) * 1.15) then
                bar.tex:SetVertexColor(U.RGB.hit[1], U.RGB.hit[2], U.RGB.hit[3], 0.92)
                bar.cap:SetVertexColor(0.60, 0.98, 0.72, 0.95)
                bar.cap:Show()
            elseif (not isProfit and not d.hasEnough) then
                bar.tex:SetVertexColor(0.46, 0.40, 0.32, 0.65)
                bar.cap:Hide()
            elseif (not isProfit and d.smoothedRate >= info.priorHitRate * 0.8)
                or (isProfit and info.activeHours > 0 and d.estProfit >= (info.totalProfit / info.activeHours) * 0.6) then
                bar.tex:SetVertexColor(U.RGB.close[1], U.RGB.close[2], U.RGB.close[3], 0.85)
                bar.cap:Hide()
            else
                bar.tex:SetVertexColor(0.46, 0.38, 0.30, 0.78)
                bar.cap:Hide()
            end
        else
            bar.tex:SetHeight(hasActivity and 4 or 2)
            bar.tex:SetVertexColor(U.RGB.grayOff[1], U.RGB.grayOff[2], U.RGB.grayOff[3], hasActivity and 0.65 or 0.30)
            bar.cap:Hide()
        end
    end

    -- Top 3 hours list
    for i = 1, TOP_HOUR_ROWS do
        local row = p.topRows[i]
        local r = info.topHours[i]
        if r then
            row.rank:SetText("#" .. i)
            row.range:SetText(U.Colors.text .. r.range .. U.Colors.endc)
            if r.checks > 0 then
                row.rate:SetText(string.format("%s%.1f%%%s (%d/%d)",
                    U.Colors.hit, r.hitRate * 100, U.Colors.endc, r.hits, r.checks))
            else
                row.rate:SetText(U.Colors.textMute .. "no scans" .. U.Colors.endc)
            end
            row.buys:SetText(r.buys > 0 and (U.Colors.buy .. r.buys .. " buys" .. U.Colors.endc) or (U.Colors.textMute .. "-" .. U.Colors.endc))
            if r.estProfit ~= 0 then
                local pc = r.estProfit >= 0 and U.Colors.hit or U.Colors.lost
                row.profit:SetText(pc .. (r.estProfit >= 0 and "+" or "") .. U.FormatMoneyShort(r.estProfit) .. U.Colors.endc)
            else
                row.profit:SetText(U.Colors.textMute .. "-" .. U.Colors.endc)
            end
            if r.checks >= 100 then
                row.conf:SetText(U.Colors.hit .. "high conf" .. U.Colors.endc)
            elseif r.checks >= 25 then
                row.conf:SetText(U.Colors.textDim .. "good data" .. U.Colors.endc)
            elseif r.checks >= 10 then
                row.conf:SetText(U.Colors.near .. "low data" .. U.Colors.endc)
            else
                row.conf:SetText(U.Colors.textMute .. "warming up" .. U.Colors.endc)
            end
            row:Show()
        else
            row:Hide()
        end
    end
end

local function RefreshGoldTab(f)
    local p = f.goldPanel
    for k, btn in pairs(f.rangeBtns) do
        btn:SetActive(f.progressRange == k)
    end

    if C.db and GetMoney and not C.db.goldChars[U.GetCharacterKey()] then
        C.RecordGoldSample()
    end

    local data = C.GetGoldProgress(f.progressRange)

    -- KPI cards
    p.totalCard.val:SetText(U.FormatMoneyShort(data.currentTotal))
    if data.charCount > 1 then
        p.totalCard.sub:SetText(string.format("Char: %s  ·  %d chars", U.FormatMoneyShort(data.currentChar), data.charCount))
    else
        p.totalCard.sub:SetText(string.format("All-time net: %s%s%s",
            data.allTimeNet >= 0 and U.Colors.hit or U.Colors.lost,
            data.allTimeNet >= 0 and "+" or "", U.FormatMoneyShort(data.allTimeNet)))
    end

    p.earnedCard.val:SetText(U.Colors.hit .. "+" .. U.FormatMoneyShort(data.periodEarned) .. U.Colors.endc)
    local nc = data.periodNet >= 0 and U.Colors.hit or U.Colors.lost
    p.earnedCard.sub:SetText(string.format("Net %s%s%s%s  ·  Spent %s",
        nc, data.periodNet >= 0 and "+" or "", U.FormatMoneyShort(data.periodNet), U.Colors.endc,
        U.FormatMoneyShort(data.periodSpent)))

    p.avgCard.val:SetText(U.Colors.gold .. "+" .. U.FormatMoneyShort(data.avgEarnedPerDay) .. U.Colors.endc)
    if data.bestDay then
        p.avgCard.sub:SetText(string.format("Best: %s (+%s)", data.bestDay.label, U.FormatMoneyShort(data.bestDay.earned)))
    else
        p.avgCard.sub:SetText(string.format("%d active day%s", data.activeDays, data.activeDays == 1 and "" or "s"))
    end

    -- Slice to last MAX_DAILY_BARS points
    local days = data.days
    local startIdx = math.max(1, #days - MAX_DAILY_BARS + 1)
    local slice = {}
    for i = startIdx, #days do
        slice[#slice + 1] = days[i]
    end
    local n = #slice
    p.balEmpty:SetShown(n == 0)
    p.earnEmpty:SetShown(data.periodEarned == 0)

    -- Hide all lines & dots initially
    for i = 1, MAX_DAILY_BARS do
        p.balCols[i]:Hide()
        p.balDots[i]:Hide()
        p.earnBars[i]:Hide()
        if p.balLines[i] then p.balLines[i]:Hide() end
    end

    if n == 0 then
        p.balRightLbl:SetText("")
        p.balStartLbl:SetText("")
        p.balMidLbl:SetText("")
        p.balEndLbl:SetText("")
        p.earnRightLbl:SetText("")
        p.earnMaxLbl:SetText("")
        p.earnStartLbl:SetText("")
        p.earnEndLbl:SetText("")
        for i = 1, 3 do p.balYLbl[i]:SetText("") end
        return
    end

    local plotX = 56
    local plotW = 462
    local balBaseY = 22
    local balH = 104

    -- Scale tightly around observed balance range (with small padding) so climbs are clearly visible
    local minB, maxB = slice[1].close, slice[1].close
    local maxEarn = 0
    for _, d in ipairs(slice) do
        if d.close < minB then minB = d.close end
        if d.close > maxB then maxB = d.close end
        if d.earned > maxEarn then maxEarn = d.earned end
    end
    if maxB == minB then
        local pad = math.max(10000, math.floor(maxB * 0.10))
        minB = math.max(0, minB - pad)
        maxB = maxB + pad
    else
        local pad = math.max(100, math.floor((maxB - minB) * 0.12))
        minB = math.max(0, minB - pad)
        maxB = maxB + pad
    end
    local spanB = math.max(1, maxB - minB)

    p.balYLbl[1]:SetText(U.FormatGoldAxis(minB))
    p.balYLbl[2]:SetText(U.FormatGoldAxis(minB + spanB * 0.5))
    p.balYLbl[3]:SetText(U.FormatGoldAxis(maxB))
    p.balRightLbl:SetText(string.format("%s%s%s vs start",
        data.periodNet >= 0 and U.Colors.hit or U.Colors.lost,
        (data.periodNet >= 0 and "+" or "") .. U.FormatMoneyShort(data.periodNet),
        U.Colors.endc))

    p.balStartLbl:SetText(slice[1].label)
    p.balMidLbl:SetText(n >= 3 and slice[math.ceil(n / 2)].label or "")
    p.balEndLbl:SetText(slice[n].label)

    local colW = math.max(6, math.floor(plotW / n))
    local gap = n > 18 and 2 or 4
    local barW = math.max(4, math.floor((plotW - gap * (n - 1)) / n))
    local usedW = barW * n + gap * (n - 1)
    local startBarX = plotX + math.floor((plotW - usedW) / 2)

    local points = {}
    for i = 1, n do
        local d = slice[i]
        local norm = math.max(0, math.min(1, (d.close - minB) / spanB))
        local cx = startBarX + (i - 1) * (barW + gap) + barW * 0.5
        local cy = balBaseY + math.max(2, math.floor(norm * balH))
        points[i] = { x = cx, y = cy }

        local col = p.balCols[i]
        col._data = d
        col:ClearAllPoints()
        col:SetPoint("BOTTOMLEFT", startBarX + (i - 1) * (barW + gap), balBaseY)
        col:SetSize(barW, balH)
        col.area:ClearAllPoints()
        col.area:SetPoint("BOTTOMLEFT", p.balCard, "BOTTOMLEFT", startBarX + (i - 1) * (barW + gap), balBaseY)
        col.area:SetSize(barW, math.max(2, cy - balBaseY))
        col:Show()

        local dot = p.balDots[i]
        local dotSize = (i == n) and 6 or (n > 20 and 3 or 4)
        dot:SetSize(dotSize, dotSize)
        dot:ClearAllPoints()
        dot:SetPoint("CENTER", p.balCard, "BOTTOMLEFT", cx, cy)
        if i == n then
            dot:SetVertexColor(0.37, 0.94, 0.56, 1.00)
        elseif d.earned > 0 then
            dot:SetVertexColor(1.00, 0.86, 0.36, 1.00)
        else
            dot:SetVertexColor(0.84, 0.72, 0.42, 0.90)
        end
        dot:Show()
    end

    for i = 1, n - 1 do
        local ln = p.balLines[i]
        if ln then
            ln:SetStartPoint("BOTTOMLEFT", p.balCard, points[i].x, points[i].y)
            ln:SetEndPoint("BOTTOMLEFT", p.balCard, points[i + 1].x, points[i + 1].y)
            ln:Show()
        end
    end

    -- Daily earned bar chart
    local earnBaseY = 20
    local earnH = 60
    local earnSpan = math.max(1, maxEarn)
    p.earnRightLbl:SetText(maxEarn > 0 and ("Peak +" .. U.FormatMoneyShort(maxEarn)) or "")
    p.earnMaxLbl:SetText(maxEarn > 0 and U.FormatGoldAxis(maxEarn) or "")
    p.earnStartLbl:SetText(slice[1].label)
    p.earnEndLbl:SetText(slice[n].label)

    for i = 1, n do
        local d = slice[i]
        local bf = p.earnBars[i]
        bf._data = d
        local x = startBarX + (i - 1) * (barW + gap)
        bf:ClearAllPoints()
        bf:SetPoint("BOTTOMLEFT", x, earnBaseY)
        bf:SetSize(barW, earnH)
        bf.tex:ClearAllPoints()
        bf.cap:ClearAllPoints()
        if d.earned > 0 then
            local h = math.max(3, math.floor((d.earned / earnSpan) * earnH))
            bf.tex:SetPoint("BOTTOMLEFT", p.earnCard, "BOTTOMLEFT", x, earnBaseY + 1)
            bf.tex:SetSize(barW, h)
            bf.tex:SetVertexColor(U.RGB.hit[1], U.RGB.hit[2], U.RGB.hit[3], 0.88)
            bf.cap:SetPoint("BOTTOMLEFT", bf.tex, "TOPLEFT", 0, 0)
            bf.cap:SetSize(barW, 2)
            bf.cap:SetVertexColor(1.00, 0.84, 0.36, 0.96)
            bf.cap:Show()
        else
            bf.tex:SetPoint("BOTTOMLEFT", p.earnCard, "BOTTOMLEFT", x, earnBaseY + 1)
            bf.tex:SetSize(barW, 1)
            bf.tex:SetVertexColor(0.42, 0.36, 0.28, 0.30)
            bf.cap:Hide()
        end
        bf:Show()
    end
end

local function RenderChartPanel(p, hostState)
    local wl = C.db and C.db.watchlist or {}
    local itemID = hostState.chartItemID
    if not itemID or not C.GetItemEntry(itemID) then
        itemID = E.GetDisplayItemID() or (wl[1] and wl[1].itemID)
        hostState.chartItemID = itemID
    end

    local tf = hostState.chartTF or "15M"
    local entry = itemID and C.GetItemEntry(itemID) or nil
    p.scanNowBtn:SetEnabled(entry ~= nil and E.ahOpen and E.state == E.STATE_IDLE)

    -- Reset drawables
    for i = 1, MAX_CANDLES do
        p.candles[i]:Hide()
        p.volBars[i]:Hide()
        p.volBars[i .. "_cap"]:Hide()
    end
    p.floorLine:Hide()
    p.floorTag:Hide()
    p.maxLine:Hide()
    p.maxTag:Hide()
    p.sellLine:Hide()
    p.sellTag:Hide()
    p.buyLine:Hide()
    p.buyTag:Hide()
    p.buyZone:Hide()
    for i = 1, MAX_CANDLES - 1 do
        if p.smaLines[i] then p.smaLines[i]:Hide() end
    end
    for i = 1, MAX_CANDLES do
        if p.candles[i].execBuy then p.candles[i].execBuy:Hide() end
        if p.candles[i].execSell then p.candles[i].execSell:Hide() end
    end

    if C.db and C.db.ui then
        if p.smaBtn then p.smaBtn:SetActive(C.db.ui.showSMA ~= false) end
        if p.mkrBtn then p.mkrBtn:SetActive(C.db.ui.showExecMarkers ~= false) end
        if p.keepBtn then p.keepBtn:SetActive(C.db.ui.restorePopouts == true) end
    end

    if not entry then
        p.itemIcon:SetTexture("Interface\\Icons\\INV_Misc_QuestionMark")
        p.itemName:SetText("Watchlist empty")
        p.headerStats:SetText("")
        p.ohlcText:SetText("")
        p.footStats:SetText("")
        p.xStartLbl:SetText("")
        p.xMidLbl:SetText("")
        p.xEndLbl:SetText("")
        for i = 1, 4 do p.yLabels[i]:SetText("") end
        p.chartEmpty:Show()
        return
    end

    local st = E.GetItemState(entry.itemID)
    local maxPrice, floor, floorSrc = C.ComputeMaxPrice(entry, st)
    local avgSell, soldQty = C.GetAvgSellPrice(entry.itemID)
    local avgBuy, boughtQty = C.GetAvgBuyPrice(entry.itemID)
    local execMap = C.GetExecutionsForCandles(entry.itemID, tf)
    local showSMA = not (C.db and C.db.ui and C.db.ui.showSMA == false)
    local showMkrs = not (C.db and C.db.ui and C.db.ui.showExecMarkers == false)
    p.itemIcon:SetTexture(entry.icon or "Interface\\Icons\\INV_Misc_QuestionMark")
    local nameStr = entry.name or ("Item #" .. entry.itemID)
    if entry.tag and entry.tag ~= "" then
        nameStr = nameStr .. " " .. U.Colors.tag .. entry.tag .. U.Colors.endc
    end
    p.itemName:SetText(nameStr)

    local series = C.GetPriceCandles(entry.itemID, tf, MAX_CANDLES)
    local candles = series.candles
    local n = #candles
    p.chartEmpty:SetShown(n == 0)

    if n == 0 then
        p.headerStats:SetText(string.format("%sFloor%s %s",
            U.Colors.textDim, U.Colors.endc,
            floor > 0 and U.FormatMoneyShort(floor) or (U.Colors.textMute .. "unset" .. U.Colors.endc)))
        p.ohlcText:SetText(U.Colors.textMute .. "Waiting for AH scan samples (" .. tf .. ")..." .. U.Colors.endc)
        p.footStats:SetText(string.format("%sFloor:%s %s (%s)   %sMax:%s %s",
            U.Colors.textDim, U.Colors.endc, floor > 0 and U.FormatMoneyShort(floor) or "unset", floorSrc,
            U.Colors.textDim, U.Colors.endc, maxPrice > 0 and U.FormatMoneyShort(maxPrice) or "-"))
        p.xStartLbl:SetText("")
        p.xMidLbl:SetText("")
        p.xEndLbl:SetText("")
        for i = 1, 4 do p.yLabels[i]:SetText("") end
        return
    end

    local lastC = series.last
    local chgCol = series.changeAbs >= 0 and U.Colors.hit or U.Colors.lost
    p.headerStats:SetText(string.format("%s%s%s  %s%s%s",
        U.Colors.text, U.FormatMoneyShort(lastC.c), U.Colors.endc,
        chgCol, U.FormatPct(series.changePct, true), U.Colors.endc))

    p.ohlcText:SetText(string.format(
        "%sO%s %s   %sH%s %s   %sL%s %s   %sC%s %s%s%s   %s(%s)%s",
        U.Colors.textMute, U.Colors.endc, U.FormatMoneyShort(lastC.o),
        U.Colors.textMute, U.Colors.endc, U.FormatMoneyShort(lastC.h),
        U.Colors.textMute, U.Colors.endc, U.FormatMoneyShort(lastC.l),
        U.Colors.textMute, U.Colors.endc, (lastC.c >= lastC.o) and U.Colors.hit or U.Colors.lost, U.FormatMoneyShort(lastC.c), U.Colors.endc,
        U.Colors.textMute, tf, U.Colors.endc))

    -- Auto-scale Y axis to include all candles plus Floor, Max Buy, and Avg Sell lines
    local minP, maxP = series.minL, series.maxH
    if floor > 0 then
        if floor < minP then minP = floor end
        if floor > maxP then maxP = floor end
    end
    if maxPrice > 0 then
        if maxPrice < minP then minP = maxPrice end
        if maxPrice > maxP then maxP = maxPrice end
    end
    if avgSell > 0 then
        if avgSell < minP then minP = avgSell end
        if avgSell > maxP then maxP = avgSell end
    end
    if avgBuy > 0 then
        if avgBuy < minP then minP = avgBuy end
        if avgBuy > maxP then maxP = avgBuy end
    end
    if maxP <= minP then
        local pad = math.max(10, math.floor(maxP * 0.12))
        minP = math.max(0, minP - pad)
        maxP = maxP + pad
    else
        local pad = math.max(5, math.floor((maxP - minP) * 0.10))
        minP = math.max(0, minP - pad)
        maxP = maxP + pad
    end
    local spanP = math.max(1, maxP - minP)

    local plotX = 10
    local plotW = 452
    local plotBaseY = 22
    local plotH = 158

    local function PriceToY(price)
        local norm = math.max(0, math.min(1, (price - minP) / spanP))
        return plotBaseY + math.floor(norm * plotH + 0.5)
    end

    for i = 1, 4 do
        local frac = (i - 1) / 3
        p.yLabels[i]:SetText(U.FormatMoneyShort(minP + spanP * frac))
    end

    -- Reference lines (Floor, Max Buy, Avg Sell) with 3-tag vertical anti-overlap
    local activeTags = {}

    if maxPrice > 0 then
        local maxY = PriceToY(maxPrice)
        if maxY > plotBaseY then
            p.buyZone:ClearAllPoints()
            p.buyZone:SetPoint("BOTTOMLEFT", p.canvas, "BOTTOMLEFT", plotX, plotBaseY)
            p.buyZone:SetSize(plotW, maxY - plotBaseY)
            p.buyZone:Show()
        end
        p.maxLine:ClearAllPoints()
        p.maxLine:SetPoint("BOTTOMLEFT", p.canvas, "BOTTOMLEFT", plotX, maxY)
        p.maxLine:SetWidth(plotW)
        p.maxLine:Show()
        p.maxTag.txt:SetText("M " .. U.FormatMoneyShort(maxPrice))
        activeTags[#activeTags + 1] = { frame = p.maxTag, y = maxY }
    end

    if floor > 0 then
        local floorY = PriceToY(floor)
        p.floorLine:ClearAllPoints()
        p.floorLine:SetPoint("BOTTOMLEFT", p.canvas, "BOTTOMLEFT", plotX, floorY)
        p.floorLine:SetWidth(plotW)
        p.floorLine:Show()
        p.floorTag.txt:SetText("F " .. U.FormatMoneyShort(floor))
        activeTags[#activeTags + 1] = { frame = p.floorTag, y = floorY }
    end

    if avgSell > 0 then
        local sellY = PriceToY(avgSell)
        p.sellLine:ClearAllPoints()
        p.sellLine:SetPoint("BOTTOMLEFT", p.canvas, "BOTTOMLEFT", plotX, sellY)
        p.sellLine:SetWidth(plotW)
        p.sellLine:Show()
        p.sellTag.txt:SetText("S " .. U.FormatMoneyShort(avgSell))
        activeTags[#activeTags + 1] = { frame = p.sellTag, y = sellY }
    end

    if avgBuy > 0 then
        local buyY = PriceToY(avgBuy)
        p.buyLine:ClearAllPoints()
        p.buyLine:SetPoint("BOTTOMLEFT", p.canvas, "BOTTOMLEFT", plotX, buyY)
        p.buyLine:SetWidth(plotW)
        p.buyLine:Show()
        p.buyTag.txt:SetText("B " .. U.FormatMoneyShort(avgBuy))
        activeTags[#activeTags + 1] = { frame = p.buyTag, y = buyY }
    end

    if #activeTags > 0 then
        table.sort(activeTags, function(a, b) return a.y < b.y end)
        local minGap = 15
        local loY, hiY = plotBaseY, plotBaseY + plotH
        for i = 2, #activeTags do
            if activeTags[i].y < activeTags[i - 1].y + minGap then
                activeTags[i].y = activeTags[i - 1].y + minGap
            end
        end
        if activeTags[#activeTags].y > hiY then
            activeTags[#activeTags].y = hiY
            for i = #activeTags - 1, 1, -1 do
                if activeTags[i].y > activeTags[i + 1].y - minGap then
                    activeTags[i].y = math.max(loY, activeTags[i + 1].y - minGap)
                end
            end
        end
        for _, t in ipairs(activeTags) do
            t.frame:ClearAllPoints()
            t.frame:SetPoint("LEFT", p.canvas, "BOTTOMLEFT", plotX + plotW + 3, t.y)
            t.frame:Show()
        end
    end

    -- Draw candlesticks & aligned volume bars
    local maxVol = 1
    for _, c in ipairs(candles) do
        if (c.v or 0) > maxVol then maxVol = c.v end
    end

    local gap = n > 20 and 2 or 4
    local slotW = math.max(5, math.floor((plotW - gap * (n - 1)) / n))
    local bodyW = math.max(4, math.min(18, slotW))
    local usedW = slotW * n + gap * (n - 1)
    local startX = plotX + math.floor((plotW - usedW) / 2)

    local smaPoints = {}
    for i = 1, n do
        local c = candles[i]
        local exec = execMap[c.t]
        local x = startX + (i - 1) * (slotW + gap)
        local isBull = (c.c >= c.o)
        local col = isBull and U.RGB.hit or U.RGB.lost

        local yHigh = PriceToY(c.h)
        local yLow = PriceToY(c.l)
        local yOpen = PriceToY(c.o)
        local yClose = PriceToY(c.c)
        local bodyTop = math.max(yOpen, yClose)
        local bodyBot = math.min(yOpen, yClose)
        local bodyH = math.max(2, bodyTop - bodyBot)
        local wickH = math.max(2, yHigh - yLow)
        local centerX = x + math.floor(slotW * 0.5)

        if showSMA and i >= 2 then
            local winStart = math.max(1, i - 4)
            local sum, cnt = 0, 0
            for j = winStart, i do
                sum = sum + candles[j].c
                cnt = cnt + 1
            end
            smaPoints[i] = { x = centerX, y = PriceToY(sum / cnt) }
        elseif showSMA then
            smaPoints[i] = { x = centerX, y = yClose }
        end

        local cf = p.candles[i]
        cf._data = { candle = c, tf = tf, floor = floor, maxPrice = maxPrice, avgSell = avgSell, avgBuy = avgBuy, exec = exec }
        cf:ClearAllPoints()
        cf:SetPoint("BOTTOMLEFT", x, plotBaseY)
        cf:SetSize(slotW, plotH)

        cf.wick:ClearAllPoints()
        cf.wick:SetPoint("BOTTOM", p.canvas, "BOTTOMLEFT", centerX, yLow)
        cf.wick:SetSize(bodyW >= 10 and 2 or 1, wickH)
        cf.wick:SetVertexColor(col[1], col[2], col[3], 0.90)

        cf.body:ClearAllPoints()
        cf.body:SetPoint("BOTTOMLEFT", p.canvas, "BOTTOMLEFT", centerX - math.floor(bodyW * 0.5), bodyBot)
        cf.body:SetSize(bodyW, bodyH)
        cf.body:SetVertexColor(col[1], col[2], col[3], isBull and 0.95 or 0.92)

        if (c.u or 0) > 0 then
            cf.dipDot:ClearAllPoints()
            cf.dipDot:SetPoint("TOP", p.canvas, "BOTTOMLEFT", centerX, math.max(plotBaseY + 2, yLow - 1))
            cf.dipDot:SetSize(math.min(bodyW, 6), 2)
            cf.dipDot:Show()
        else
            cf.dipDot:Hide()
        end

        if showMkrs and exec and exec.buys > 0 then
            cf.execBuy:ClearAllPoints()
            cf.execBuy:SetPoint("TOP", p.canvas, "BOTTOMLEFT", centerX, math.max(plotBaseY + 10, yLow - 3))
            cf.execBuy:Show()
        else
            cf.execBuy:Hide()
        end
        if showMkrs and exec and exec.sells > 0 then
            cf.execSell:ClearAllPoints()
            cf.execSell:SetPoint("BOTTOM", p.canvas, "BOTTOMLEFT", centerX, math.min(plotBaseY + plotH - 8, yHigh + 3))
            cf.execSell:Show()
        else
            cf.execSell:Hide()
        end
        cf:Show()

        -- Aligned scan-activity volume bar
        local vh = math.max(2, math.floor(((c.v or 0) / maxVol) * 34))
        local vb = p.volBars[i]
        vb:ClearAllPoints()
        vb:SetPoint("BOTTOMLEFT", p.volCard, "BOTTOMLEFT", centerX - math.floor(bodyW * 0.5), 6)
        vb:SetSize(bodyW, vh)
        vb:SetVertexColor(col[1], col[2], col[3], 0.58)
        vb:Show()

        if (c.u or 0) > 0 then
            local vc = p.volBars[i .. "_cap"]
            vc:ClearAllPoints()
            vc:SetPoint("BOTTOMLEFT", vb, "TOPLEFT", 0, 0)
            vc:SetSize(bodyW, 2)
            vc:Show()
        end
    end

    if showSMA then
        for i = 1, n - 1 do
            local ln = p.smaLines[i]
            if ln and smaPoints[i] and smaPoints[i + 1] then
                ln:SetStartPoint("BOTTOMLEFT", p.canvas, smaPoints[i].x, smaPoints[i].y)
                ln:SetEndPoint("BOTTOMLEFT", p.canvas, smaPoints[i + 1].x, smaPoints[i + 1].y)
                ln:Show()
            end
        end
    end

    p.xStartLbl:SetText(U.FormatCandleTime(candles[1].t, tf))
    p.xMidLbl:SetText(n >= 3 and U.FormatCandleTime(candles[math.ceil(n / 2)].t, tf) or "")
    p.xEndLbl:SetText(U.FormatCandleTime(candles[n].t, tf))

    local buyPart = (avgBuy > 0) and string.format("|cff5bbcffB:|r%s ", U.FormatMoneyShort(avgBuy)) or ""
    local sellPart = (avgSell > 0) and string.format("%sS:%s%s ", U.Colors.post, U.Colors.endc, U.FormatMoneyShort(avgSell)) or ""
    local spreadPart = ""
    if avgBuy > 0 and avgSell > 0 then
        local sp = math.floor(avgSell * 0.95 + 0.5) - avgBuy
        local spCol = sp >= 0 and U.Colors.hit or U.Colors.lost
        spreadPart = string.format("%sNet %s%s%s ", spCol, sp >= 0 and "+" or "", U.FormatMoneyShort(sp), U.Colors.endc)
    end
    p.footStats:SetText(string.format(
        "%sH:%s%s %sL:%s%s  %s%s%s%sDips:%s%d/%d",
        U.Colors.textDim, U.Colors.endc, U.FormatMoneyShort(series.maxH),
        U.Colors.textDim, U.Colors.endc, U.FormatMoneyShort(series.minL),
        buyPart, sellPart, spreadPart,
        U.Colors.buy, U.Colors.endc, series.buyZoneCount, n))
end

local function RefreshChartTab(f)
    for k, btn in pairs(f.tfBtns) do
        btn:SetActive(f.chartTF == k)
    end
    RenderChartPanel(f.chartPanel, f)
end

local function AcquirePopoutWindow()
    -- Reuse a hidden window from the pool first
    for _, w in ipairs(popoutWindows) do
        if not w:IsShown() then
            return w
        end
    end
    if #popoutWindows >= 12 then
        -- Recycle oldest visible window if cap reached
        return popoutWindows[1]
    end

    popoutCounter = popoutCounter + 1
    local w = CreateFrame("Frame", "SweepChartPopout" .. popoutCounter, UIParent, "BackdropTemplate")
    w:SetSize(556, 406)
    w:SetFrameStrata("DIALOG")
    w:SetMovable(true)
    w:EnableMouse(true)
    w:SetClampedToScreen(true)
    w:RegisterForDrag("LeftButton")
    w:SetScript("OnDragStart", function(self)
        self:Raise()
        self:StartMoving()
    end)
    w:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        SaveCurrentPopouts()
    end)
    w:SetScript("OnMouseDown", function(self) self:Raise() end)
    T.ApplyOuterFrame(w)
    w.isPopout = true
    w.chartTF = "15M"

    local title = T.CreateText(w, 12, { 1.00, 0.84, 0.36, 1 }, "LEFT", "MIDDLE")
    title:SetPoint("TOPLEFT", 16, -15)
    title:SetWidth(320)
    w.title = title

    local closeBtn = T.CreateButton(w, "X", 22, 20, "default")
    closeBtn:SetPoint("TOPRIGHT", -12, -12)
    closeBtn:SetScript("OnClick", function()
        w:Hide()
        SaveCurrentPopouts()
    end)

    w.tfBtns = {}
    local tfs = { "15M", "1H", "4H", "1D" }
    local prevTf = nil
    for i = #tfs, 1, -1 do
        local tf = tfs[i]
        local b = T.CreateToggleButton(w, tf, 34, 20)
        if not prevTf then
            b:SetPoint("RIGHT", closeBtn, "LEFT", -12, 0)
        else
            b:SetPoint("RIGHT", prevTf, "LEFT", -3, 0)
        end
        b:SetScript("OnClick", function()
            w.chartTF = tf
            RefreshPopoutWindow(w)
        end)
        w.tfBtns[tf] = b
        prevTf = b
    end

    local div = T.CreateDivider(w, false, 1)
    div:SetPoint("TOPLEFT", 14, -38)
    div:SetPoint("TOPRIGHT", -14, -38)

    w.chartPanel = BuildChartPanel(w, w, { offsetX = 12, offsetY = -42, startHidden = false, isPopout = true })
    w.renderChart = function()
        RenderChartPanel(w.chartPanel, w)
    end

    local botDiv = T.CreateDivider(w, false, 1)
    botDiv:SetPoint("BOTTOMLEFT", 14, 38)
    botDiv:SetPoint("BOTTOMRIGHT", -14, 38)

    local clearBtn = T.CreateButton(w, "Clear Chart", 74, 20, "red")
    clearBtn:SetPoint("BOTTOMLEFT", 12, 12)
    clearBtn:SetScript("OnClick", function(self)
        ArmOrRunClear(self, function()
            if w.chartItemID then
                C.ClearPriceCandles(w.chartItemID)
                P.RefreshLedger()
            end
        end)
    end)

    popoutWindows[#popoutWindows + 1] = w
    return w
end

function P.PopOutChart(itemID, tf, anchor)
    local wl = C.db and C.db.watchlist or {}
    itemID = itemID or E.GetDisplayItemID() or (wl[1] and wl[1].itemID)
    tf = tf or "15M"

    local w = AcquirePopoutWindow()
    w.chartItemID = itemID
    w.chartTF = tf

    -- Cascade open popouts diagonally so multiple charts stay visible
    local openCount = 0
    for _, pw in ipairs(popoutWindows) do
        if pw ~= w and pw:IsShown() then
            openCount = openCount + 1
        end
    end
    local step = openCount % 6
    w:ClearAllPoints()
    if anchor then
        w:SetPoint("CENTER", anchor, "CENTER", 24 + step * 26, -24 - step * 26)
    else
        w:SetPoint("CENTER", UIParent, "CENTER", -180 + step * 28, 80 - step * 28)
    end
    w:Show()
    w:Raise()
    RefreshPopoutWindow(w)
    SaveCurrentPopouts()
    return w
end

function P.RestorePopouts()
    if popoutsRestored or not C.db or not C.db.ui or not C.db.ui.restorePopouts then
        return
    end
    popoutsRestored = true
    local layouts = C.GetPopoutLayouts()
    for _, lay in ipairs(layouts) do
        if lay and lay.itemID and C.GetItemEntry(lay.itemID) then
            local w = AcquirePopoutWindow()
            w.chartItemID = lay.itemID
            w.chartTF = lay.tf or "15M"
            w:ClearAllPoints()
            w:SetPoint(lay.point or "CENTER", UIParent, lay.relPoint or "CENTER", lay.x or 0, lay.y or 0)
            w:Show()
            RefreshPopoutWindow(w)
        end
    end
end

function P.CloseAllPopouts()
    for _, w in ipairs(popoutWindows) do
        if w and w:IsShown() then
            w:Hide()
        end
    end
    SaveCurrentPopouts()
end

-- ============================================================================
-- Floating Fantasy Buy-Alert Popup (unmistakable 2-tap snipe prompt)
-- ============================================================================

local buyPopup
local function BuildBuyPopup()
    if buyPopup then return buyPopup end

    local f = CreateFrame("Frame", "SweepBuyPopup", UIParent, "BackdropTemplate")
    f:SetSize(376, 128)
    f:SetFrameStrata("FULLSCREEN_DIALOG")
    f:SetMovable(true)
    f:EnableMouse(true)
    f:SetClampedToScreen(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        if C.db and C.db.ui then
            local pt, _, relPt, x, y = self:GetPoint(1)
            C.db.ui.buyPopupPoint = pt
            C.db.ui.buyPopupRelPoint = relPt
            C.db.ui.buyPopupX = x
            C.db.ui.buyPopupY = y
        end
    end)
    T.ApplyOuterFrame(f)

    if C.db and C.db.ui then
        f:ClearAllPoints()
        f:SetPoint(
            C.db.ui.buyPopupPoint or "CENTER",
            UIParent,
            C.db.ui.buyPopupRelPoint or "CENTER",
            C.db.ui.buyPopupX or 0,
            C.db.ui.buyPopupY or 160
        )
    else
        f:SetPoint("CENTER", UIParent, "CENTER", 0, 160)
    end

    -- Pulsing outer arcane/gold glow rim
    local pulseRim = CreateFrame("Frame", nil, f, "BackdropTemplate")
    pulseRim:SetPoint("TOPLEFT", -3, 3)
    pulseRim:SetPoint("BOTTOMRIGHT", 3, -3)
    pulseRim:SetFrameLevel(math.max(0, f:GetFrameLevel() - 1))
    pulseRim:SetBackdrop({
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        edgeSize = 14,
    })
    pulseRim:SetBackdropBorderColor(1.00, 0.84, 0.28, 0.85)
    f.pulseRim = pulseRim

    -- Item icon crest
    local iconSlot, iconTex = T.CreateIconSlot(f, 40)
    iconSlot:SetPoint("TOPLEFT", 14, -14)
    iconTex:SetTexture("Interface\\Icons\\INV_Misc_Coin_02")
    f.icon = iconTex

    -- Step heading ("STRIKE NOW — TAP 1 OF 2" / "BUY NOW — TAP 2 OF 2")
    local stepHdr = T.CreateText(f, 10, { 1.00, 0.84, 0.36, 1 }, "LEFT", "MIDDLE")
    stepHdr:SetPoint("TOPLEFT", iconSlot, "TOPRIGHT", 10, 0)
    stepHdr:SetWidth(232)
    f.stepHdr = stepHdr

    -- 2-step rune gem indicators (top-right)
    local gem2 = CreateFrame("Frame", nil, f, "BackdropTemplate")
    gem2:SetSize(16, 16)
    gem2:SetPoint("TOPRIGHT", -14, -13)
    T.ApplyBox(gem2, { 0.08, 0.06, 0.04, 0.95 }, { 0.48, 0.38, 0.22, 0.90 }, T.ROW_BACKDROP)
    gem2.lbl = T.CreateText(gem2, 8, { 0.60, 0.52, 0.40, 1 }, "CENTER", "MIDDLE")
    gem2.lbl:SetAllPoints()
    gem2.lbl:SetText("2")
    f.gem2 = gem2

    local gem1 = CreateFrame("Frame", nil, f, "BackdropTemplate")
    gem1:SetSize(16, 16)
    gem1:SetPoint("RIGHT", gem2, "LEFT", -4, 0)
    T.ApplyBox(gem1, { 0.08, 0.06, 0.04, 0.95 }, { 0.48, 0.38, 0.22, 0.90 }, T.ROW_BACKDROP)
    gem1.lbl = T.CreateText(gem1, 8, { 0.60, 0.52, 0.40, 1 }, "CENTER", "MIDDLE")
    gem1.lbl:SetAllPoints()
    gem1.lbl:SetText("1")
    f.gem1 = gem1

    -- Main deal line ("14 x Rugged Leather — 88s62c")
    local dealText = T.CreateText(f, 13, { 1.00, 0.95, 0.82, 1 }, "LEFT", "MIDDLE")
    dealText:SetPoint("TOPLEFT", stepHdr, "BOTTOMLEFT", 0, -2)
    dealText:SetWidth(298)
    f.dealText = dealText

    -- Profit / price details line
    local subText = T.CreateText(f, 9, { 0.84, 0.78, 0.64, 1 }, "LEFT", "MIDDLE")
    subText:SetPoint("TOPLEFT", dealText, "BOTTOMLEFT", 0, -2)
    subText:SetWidth(298)
    f.subText = subText

    -- Big unmistakable action button
    local actBtn = T.CreateButton(f, "GET PRICE", 252, 32, "gold")
    actBtn:SetPoint("BOTTOMLEFT", 14, 19)
    actBtn.label:SetFont(T.FONT, 12, "")
    actBtn:SetScript("OnClick", function() E.ActionClick() end)
    f.actBtn = actBtn

    -- Release / Cancel button
    local cxlBtn = T.CreateButton(f, "Cancel", 90, 32, "red")
    cxlBtn:SetPoint("LEFT", actBtn, "RIGHT", 6, 0)
    cxlBtn.label:SetFont(T.FONT, 10, "")
    cxlBtn:SetScript("OnClick", function() E.Release() end)
    f.cxlBtn = cxlBtn

    -- Timeout countdown bar along bottom inside frame
    local barBg = f:CreateTexture(nil, "BACKGROUND", nil, 1)
    barBg:SetTexture("Interface\\Buttons\\WHITE8X8")
    barBg:SetVertexColor(0.06, 0.04, 0.02, 0.90)
    barBg:SetPoint("BOTTOMLEFT", 14, 9)
    barBg:SetSize(348, 5)

    local barFill = f:CreateTexture(nil, "ARTWORK")
    barFill:SetTexture("Interface\\Buttons\\WHITE8X8")
    barFill:SetVertexColor(1.00, 0.82, 0.28, 0.95)
    barFill:SetPoint("BOTTOMLEFT", barBg, "BOTTOMLEFT", 0, 0)
    barFill:SetSize(348, 5)
    f.barFill = barFill

    f._pulseT = 0
    f:SetScript("OnUpdate", function(self, dt)
        self._pulseT = (self._pulseT or 0) + dt
        local speed = (E.state == E.STATE_CONFIRM_READY) and 6.5 or 3.6
        local alpha = 0.35 + 0.65 * (0.5 + 0.5 * math.sin(self._pulseT * speed))
        self.pulseRim:SetAlpha(alpha)

        local dur = 0
        if E.state == E.STATE_HIT_READY then
            dur = (C.db and C.db.defaults and tonumber(C.db.defaults.hitTimeout)) or 20
        elseif E.state == E.STATE_CONFIRM_READY then
            dur = (C.db and C.db.defaults and tonumber(C.db.defaults.confirmTimeout)) or 20
        elseif E.state == E.STATE_GETTING_PRICE then
            dur = 6
        elseif E.state == E.STATE_BUYING then
            dur = 8
        end
        if dur > 0 then
            local rem = math.max(0, 1 - ((U.Now() - (E.stateEnteredAt or U.Now())) / dur))
            self.barFill:SetWidth(math.max(1, math.floor(348 * rem)))
            self.barFill:Show()
        else
            self.barFill:Hide()
        end
    end)

    f:Hide()
    buyPopup = f
    return f
end

function P.UpdateBuyPopup()
    if not C.db or not C.db.ui or C.db.ui.showBuyPopup == false then
        if buyPopup then buyPopup:Hide() end
        return
    end

    local st = E.state
    local p = E.pending
    local show = (E.ahOpen and p and (
        st == E.STATE_HIT_READY
        or st == E.STATE_GETTING_PRICE
        or st == E.STATE_CONFIRM_READY
        or st == E.STATE_BUYING
    ))

    if not show then
        if buyPopup then buyPopup:Hide() end
        return
    end

    local f = BuildBuyPopup()
    local entry = C.GetItemEntry(p.itemID)
    local icon = (entry and entry.icon) or "Interface\\Icons\\INV_Misc_Coin_02"
    f.icon:SetTexture(icon)

    local key = U.GetKeybindLabel("SWEEP_ACTION")
    local keyTag = key and ("  [" .. key .. "]") or ""

    local estNet = 0
    if (p.floor or 0) > 0 and (p.qty or 0) > 0 then
        local totalCost = p.confirmedTotal or p.totalPrice or 0
        estNet = math.floor(p.floor * p.qty * 0.95 + 0.5) - totalCost
    end
    local profitStr = ""
    if (p.floor or 0) > 0 then
        local pc = estNet >= 0 and U.Colors.hit or U.Colors.lost
        profitStr = string.format("  ·  Est %s%s%s%s", pc, estNet >= 0 and "+" or "", U.FormatMoneyShort(estNet), U.Colors.endc)
    end

    if st == E.STATE_HIT_READY then
        f.pulseRim:SetBackdropBorderColor(1.00, 0.80, 0.24, 0.95)
        f.barFill:SetVertexColor(1.00, 0.80, 0.24, 0.95)
        f.stepHdr:SetText(U.Colors.title .. "DEAL SPOTTED  —  TAP 1 OF 2" .. U.Colors.endc)
        f.dealText:SetText(string.format("%d x %s", p.qty or 0, p.name or "Item"))
        f.subText:SetText(string.format("From %s ea  ·  Max %s%s",
            U.FormatMoneyShort(p.unitPrice or 0),
            U.FormatMoneyShort(p.maxUnitPrice or 0),
            profitStr))
        T.ApplyBox(f.gem1, { 0.34, 0.24, 0.06, 0.98 }, U.Colors.borderGold, T.ROW_BACKDROP)
        f.gem1.lbl:SetTextColor(1.00, 0.90, 0.48, 1)
        T.ApplyBox(f.gem2, { 0.08, 0.06, 0.04, 0.95 }, { 0.44, 0.35, 0.20, 0.85 }, T.ROW_BACKDROP)
        f.gem2.lbl:SetTextColor(0.56, 0.48, 0.36, 1)

        f.actBtn.label:SetText("GET PRICE" .. keyTag)
        f.actBtn:SetEnabled(true)
        f.actBtn:SetStyle({ 0.38, 0.20, 0.06, 0.98 }, U.Colors.borderGold, { 0.50, 0.27, 0.08, 0.98 }, { 1.00, 0.92, 0.62, 1 })
        f.cxlBtn.label:SetText("Skip")

    elseif st == E.STATE_GETTING_PRICE then
        f.pulseRim:SetBackdropBorderColor(0.86, 0.72, 0.38, 0.70)
        f.barFill:SetVertexColor(0.86, 0.72, 0.38, 0.85)
        f.stepHdr:SetText(U.Colors.textDim .. "VERIFYING PRICE..." .. U.Colors.endc)
        f.dealText:SetText(string.format("%d x %s", p.qty or 0, p.name or "Item"))
        f.subText:SetText("Checking live copper total with Auction House...")
        T.ApplyBox(f.gem1, { 0.26, 0.20, 0.07, 0.95 }, U.Colors.borderGold, T.ROW_BACKDROP)
        f.gem1.lbl:SetTextColor(1.00, 0.88, 0.48, 1)
        T.ApplyBox(f.gem2, { 0.08, 0.06, 0.04, 0.95 }, { 0.44, 0.35, 0.20, 0.85 }, T.ROW_BACKDROP)
        f.gem2.lbl:SetTextColor(0.56, 0.48, 0.36, 1)

        f.actBtn.label:SetText("Getting Quote...")
        f.actBtn:SetEnabled(false)
        f.actBtn:SetStyle({ 0.16, 0.14, 0.12, 0.96 }, { 0.44, 0.38, 0.26, 1 }, { 0.16, 0.14, 0.12, 0.96 }, { 0.72, 0.66, 0.56, 1 })
        f.cxlBtn.label:SetText("Cancel")

    elseif st == E.STATE_CONFIRM_READY then
        if p.priceIncreased then
            f.pulseRim:SetBackdropBorderColor(0.98, 0.62, 0.16, 1.00)
            f.barFill:SetVertexColor(0.98, 0.62, 0.16, 0.98)
            f.stepHdr:SetText(U.Colors.close .. "PRICE ROSE [!]  —  TAP 2 OF 2" .. U.Colors.endc)
        else
            f.pulseRim:SetBackdropBorderColor(0.28, 0.92, 0.48, 1.00)
            f.barFill:SetVertexColor(0.28, 0.92, 0.48, 0.98)
            f.stepHdr:SetText(U.Colors.hit .. "QUOTE LOCKED  —  TAP 2 OF 2" .. U.Colors.endc)
        end
        local tot = p.confirmedTotal or p.totalPrice or 0
        local unit = p.confirmedUnit or p.unitPrice or 0
        f.dealText:SetText(string.format("%d x %s — %s", p.qty or 0, p.name or "Item", U.FormatMoneyShort(tot)))
        f.subText:SetText(string.format("%s ea  ·  Max %s%s",
            U.FormatMoneyShort(unit),
            U.FormatMoneyShort(p.maxUnitPrice or 0),
            profitStr))
        T.ApplyBox(f.gem1, { 0.08, 0.32, 0.16, 0.98 }, { 0.40, 0.90, 0.50, 1 }, T.ROW_BACKDROP)
        f.gem1.lbl:SetTextColor(0.88, 1.00, 0.88, 1)
        T.ApplyBox(f.gem2, { 0.08, 0.32, 0.16, 0.98 }, { 0.40, 0.90, 0.50, 1 }, T.ROW_BACKDROP)
        f.gem2.lbl:SetTextColor(0.88, 1.00, 0.88, 1)

        f.actBtn.label:SetText("BUY NOW" .. keyTag)
        f.actBtn:SetEnabled(true)
        f.actBtn:SetStyle({ 0.08, 0.36, 0.17, 0.98 }, { 0.44, 0.92, 0.50, 1.00 }, { 0.12, 0.46, 0.22, 0.98 }, { 0.92, 1.00, 0.90, 1 })
        f.cxlBtn.label:SetText("Cancel")

    elseif st == E.STATE_BUYING then
        f.pulseRim:SetBackdropBorderColor(0.36, 0.90, 0.82, 0.85)
        f.barFill:SetVertexColor(0.36, 0.90, 0.82, 0.92)
        f.stepHdr:SetText(U.Colors.buy .. "SEALING PURCHASE..." .. U.Colors.endc)
        f.dealText:SetText(string.format("%d x %s", p.qty or 0, p.name or "Item"))
        f.subText:SetText("Waiting for Auction House confirmation...")
        f.actBtn.label:SetText("Buying...")
        f.actBtn:SetEnabled(false)
        f.actBtn:SetStyle({ 0.10, 0.26, 0.24, 0.96 }, { 0.38, 0.84, 0.78, 1 }, { 0.10, 0.26, 0.24, 0.96 }, { 0.78, 0.96, 0.92, 1 })
        f.cxlBtn.label:SetText("Cancel")
    end

    f:Show()
    f:Raise()
end

-- ============================================================================
-- Right-click quick actions menu for Watchlist rows
-- ============================================================================

local wlMenu
function P.ShowWatchlistMenu(entry, anchor)
    if not entry then return end
    if not wlMenu then
        local m = CreateFrame("Frame", "SweepWatchlistMenu", UIParent, "BackdropTemplate")
        m:SetSize(134, 122)
        m:SetFrameStrata("FULLSCREEN_DIALOG")
        m:SetClampedToScreen(true)
        T.ApplyOuterFrame(m)
        m.buttons = {}

        local items = {
            { label = "Settings...",   fn = function() P.ShowItemSettings(m.itemID, anchor) end },
            { label = "Open Chart",    fn = function() P.ShowLedgerTab(anchor, "chart"); if ledgerFrame then ledgerFrame.chartItemID = m.itemID; P.RefreshLedger() end end },
            { label = "Pop Out Chart", fn = function() P.PopOutChart(m.itemID, "15M", anchor) end },
            { label = "Toggle On/Off", fn = function() local e = C.GetItemEntry(m.itemID); if e then e.enabled = not e.enabled; E.Notify() end end },
            { label = "Remove",        style = "red", fn = function() if m.itemID then C.RemoveItem(m.itemID); E.Notify() end end },
        }
        for i, it in ipairs(items) do
            local b = T.CreateButton(m, it.label, 114, 20, it.style or "default")
            b:SetPoint("TOPLEFT", 10, -10 - (i - 1) * 21)
            b:SetScript("OnClick", function()
                m:Hide()
                it.fn()
            end)
            m.buttons[i] = b
        end

        m:SetScript("OnUpdate", function(self, dt)
            self._hideTimer = (self._hideTimer or 0) + dt
            if not self:IsMouseOver() and self._hideTimer > 2.5 then
                self:Hide()
            elseif self:IsMouseOver() then
                self._hideTimer = 0
            end
        end)
        m:Hide()
        wlMenu = m
    end

    wlMenu.itemID = entry.itemID
    wlMenu._hideTimer = 0
    wlMenu.buttons[4].label:SetText(entry.enabled and "Pause Item" or "Enable Item")
    local x, y = GetCursorPosition()
    local scale = UIParent:GetEffectiveScale() or 1
    wlMenu:ClearAllPoints()
    wlMenu:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", x / scale + 2, y / scale + 2)
    wlMenu:Show()
    wlMenu:Raise()
end

-- ============================================================================
-- Tools Popup (Safety Caps, Adaptive Scan, Groups, Scale, Watchlist I/O)
-- ============================================================================

local toolsFrame
function P.ToggleTools(anchor)
    if toolsFrame and toolsFrame:IsShown() then
        toolsFrame:Hide()
        return
    end
    if not toolsFrame then
        local f = CreateFrame("Frame", "SweepToolsFrame", UIParent, "BackdropTemplate")
        f:SetSize(440, 334)
        f:SetFrameStrata("DIALOG")
        f:SetMovable(true)
        f:EnableMouse(true)
        f:RegisterForDrag("LeftButton")
        f:SetScript("OnDragStart", f.StartMoving)
        f:SetScript("OnDragStop", f.StopMovingOrSizing)
        f:SetClampedToScreen(true)
        T.ApplyOuterFrame(f)

        local title = T.CreateText(f, 13, { 1.00, 0.84, 0.36, 1 }, "LEFT", "MIDDLE")
        title:SetPoint("TOPLEFT", 16, -14)
        title:SetText("SWEEP TOOLS & SAFETY")

        local closeBtn = T.CreateButton(f, "X", 22, 20, "default")
        closeBtn:SetPoint("TOPRIGHT", -12, -12)
        closeBtn:SetScript("OnClick", function() f:Hide() end)

        local div = T.CreateDivider(f, false, 1)
        div:SetPoint("TOPLEFT", 14, -38)
        div:SetPoint("TOPRIGHT", -14, -38)

        f.reserveBox = CreateField(f, 16, -50, "Gold Reserve:", "0g")
        f.capBox     = CreateField(f, 16, -78, "Session Cap:", "0g")
        f.driftBox   = CreateField(f, 16, -106, "Floor Drift %:", "25")
        f.scaleBox   = CreateField(f, 16, -134, "UI Scale:", "1.0")
        f.roiBox     = CreateField(f, 16, -162, "Target ROI %:", "20")

        local adaptCB = T.CreateCheckbox(f, 14)
        adaptCB:SetPoint("TOPLEFT", 242, -53)
        local adaptLbl = T.CreateText(f, 10, { 0.86, 0.78, 0.62, 1 }, "LEFT", "MIDDLE")
        adaptLbl:SetPoint("LEFT", adaptCB, "RIGHT", 6, 0)
        adaptLbl:SetText("Adaptive Priority Scan")
        f.adaptCB = adaptCB

        local buyPopCB = T.CreateCheckbox(f, 14)
        buyPopCB:SetPoint("TOPLEFT", 242, -73)
        local buyPopLbl = T.CreateText(f, 10, { 0.86, 0.78, 0.62, 1 }, "LEFT", "MIDDLE")
        buyPopLbl:SetPoint("LEFT", buyPopCB, "RIGHT", 6, 0)
        buyPopLbl:SetText("Buy Alert Popup")
        f.buyPopCB = buyPopCB

        local muteCB = T.CreateCheckbox(f, 14)
        muteCB:SetPoint("TOPLEFT", 242, -93)
        local muteLbl = T.CreateText(f, 10, { 0.86, 0.78, 0.62, 1 }, "LEFT", "MIDDLE")
        muteLbl:SetPoint("LEFT", muteCB, "RIGHT", 6, 0)
        muteLbl:SetText("Mute Other Audio at AH")
        f.muteCB = muteCB

        local saveBtn = T.CreateButton(f, "Apply Settings", 168, 22, "green")
        saveBtn:SetPoint("TOPLEFT", 242, -118)
        saveBtn:SetScript("OnClick", function()
            local r = U.ParseMoneyInput(f.reserveBox:GetText())
            C.db.defaults.goldReserve = (r and r >= 0) and r or 0
            local cap = U.ParseMoneyInput(f.capBox:GetText())
            C.db.defaults.sessionSpendCap = (cap and cap >= 0) and cap or 0
            local dr = tonumber(f.driftBox:GetText())
            if dr and dr >= 5 and dr <= 200 then C.db.defaults.floorDriftPct = dr end
            local roi = tonumber(f.roiBox:GetText())
            if roi and roi >= 1 and roi <= 200 then C.db.defaults.targetMinROI = math.floor(roi + 0.5) end
            local sc = tonumber(f.scaleBox:GetText())
            if sc and sc >= 0.7 and sc <= 1.4 then
                C.db.ui.scale = sc
                if SweepConsoleFrame then SweepConsoleFrame:SetScale(sc) end
            end
            C.db.defaults.adaptiveScan = adaptCB:GetChecked() and true or false
            C.db.ui.showBuyPopup = buyPopCB:GetChecked() and true or false
            local wantMute = muteCB:GetChecked() and true or false
            C.db.defaults.muteOtherAudio = wantMute
            if E.ahOpen then
                E.SetMuteOtherAudio(wantMute)
            elseif not wantMute and E.audioMuted then
                E.SetMuteOtherAudio(false)
            end
            P.UpdateBuyPopup()
            U.Print("Tools settings applied.")
            E.Notify()
        end)

        local exportWL = T.CreateButton(f, "Export Watchlist", 168, 22, "gold")
        exportWL:SetPoint("TOPLEFT", 242, -144)
        exportWL:SetScript("OnClick", function()
            P.ShowTextModal("Export Watchlist", C.ExportWatchlist(), f)
        end)

        local importWL = T.CreateButton(f, "Import List", 168, 22, "default")
        importWL:SetPoint("TOPLEFT", 242, -170)
        importWL:SetScript("OnClick", function()
            P.ShowTextModal("Import Watchlist / Auctionator", "", f, "Import", function(txt)
                local a, sk = C.ImportWatchlist(txt)
                U.Print(string.format("Imported %d item%s (%d skipped).", a, a == 1 and "" or "s", sk))
                E.Notify()
            end)
        end)

        local gDiv = T.CreateDivider(f, false, 1)
        gDiv:SetPoint("TOPLEFT", 14, -196)
        gDiv:SetPoint("TOPRIGHT", -14, -196)

        local gHdr = T.CreateText(f, 9, { 0.94, 0.78, 0.38, 1 }, "LEFT", "MIDDLE")
        gHdr:SetPoint("TOPLEFT", 16, -204)
        gHdr:SetText("WATCHLIST GROUPS (click to toggle group)")

        f.groupBtns = {}
        for i = 1, 8 do
            local col = (i - 1) % 2
            local row = math.floor((i - 1) / 2)
            local gb = T.CreateToggleButton(f, "", 198, 22)
            gb:SetPoint("TOPLEFT", 16 + col * 206, -222 - row * 25)
            gb:SetScript("OnClick", function()
                if gb._group then
                    C.SetGroupEnabled(gb._group, not gb._turnOff)
                    E.Notify()
                    P.RefreshTools()
                end
            end)
            gb:Hide()
            f.groupBtns[i] = gb
        end

        f.groupEmpty = T.CreateText(f, 9, { 0.68, 0.60, 0.48, 1 }, "LEFT", "MIDDLE")
        f.groupEmpty:SetPoint("TOPLEFT", 16, -230)
        f.groupEmpty:SetText("No groups yet. Right-click an item > Settings to set a Group.")

        toolsFrame = f
    end

    toolsFrame:ClearAllPoints()
    if anchor then
        toolsFrame:SetPoint("CENTER", anchor, "CENTER", 0, 0)
    else
        toolsFrame:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
    end
    toolsFrame:Show()
    toolsFrame:Raise()
    P.RefreshTools()
end

function P.RefreshTools()
    if not toolsFrame or not toolsFrame:IsShown() or not C.db then return end
    local f = toolsFrame
    f.reserveBox:SetText((C.db.defaults.goldReserve or 0) > 0 and U.FormatMoneyShort(C.db.defaults.goldReserve) or "0")
    f.capBox:SetText((C.db.defaults.sessionSpendCap or 0) > 0 and U.FormatMoneyShort(C.db.defaults.sessionSpendCap) or "0")
    f.driftBox:SetText(tostring(C.db.defaults.floorDriftPct or 25))
    f.roiBox:SetText(tostring(C.db.defaults.targetMinROI or 20))
    f.scaleBox:SetText(string.format("%.2f", C.db.ui.scale or 1.0))
    f.adaptCB:SetChecked(C.db.defaults.adaptiveScan ~= false)
    if f.buyPopCB then f.buyPopCB:SetChecked(C.db.ui.showBuyPopup ~= false) end
    if f.muteCB then f.muteCB:SetChecked(C.db.defaults.muteOtherAudio == true) end

    local groups = C.GetGroups()
    f.groupEmpty:SetShown(#groups == 0)
    for i = 1, 8 do
        local gb = f.groupBtns[i]
        local g = groups[i]
        if g then
            gb._group = g.name
            gb._turnOff = (g.on > 0)
            gb.label:SetText(string.format("%s (%d/%d)", g.name, g.on, g.total))
            gb:SetActive(g.on > 0)
            gb:Show()
        else
            gb._group = nil
            gb:Hide()
        end
    end
end

function P.RefreshLedger()
    P.UpdateBuyPopup()
    P.RefreshPopouts()
    if not ledgerFrame or not ledgerFrame:IsShown() or not C.db then return end
    local f = ledgerFrame

    -- Update compact Best Time badge in window header
    local bt = C.GetBestScanTimes("hitRate")
    if bt.bestWindow then
        f.hdrBest:SetText("Best: " .. bt.bestWindow.label)
    elseif bt.bestHour then
        f.hdrBest:SetText("Best: " .. bt.bestHour.range)
    else
        f.hdrBest:SetText("")
    end

    if f.activeTab == "progress" then
        if f.showLeaderboard and f.leaderboardPanel then
            RefreshLeaderboardTab(f)
        else
            RefreshProgressTab(f)
        end
    elseif f.activeTab == "best" then
        RefreshBestTimesTab(f)
    elseif f.activeTab == "gold" then
        RefreshGoldTab(f)
    elseif f.activeTab == "chart" then
        RefreshChartTab(f)
    else
        RefreshHistoryTab(f)
    end
end
