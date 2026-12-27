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
        f:SetSize(464, 226)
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
    settingsFrame.postPctBox:SetText(tostring(entry.postFloorPct or 100))

    settingsFrame:ClearAllPoints()
    if anchor then
        settingsFrame:SetPoint("CENTER", anchor, "CENTER", 0, 0)
    else
        settingsFrame:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
    end
    settingsFrame:Show()
end

-- ============================================================================
-- Ledger Window
-- ============================================================================

local ledgerFrame
local LEDGER_ROWS = 14

function P.ToggleLedger(anchor)
    if ledgerFrame and ledgerFrame:IsShown() then
        ledgerFrame:Hide()
        return
    end

    if not ledgerFrame then
        local f = CreateFrame("Frame", "SweepLedgerFrame", UIParent, "BackdropTemplate")
        f:SetSize(500, 344)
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

        local closeBtn = T.CreateButton(f, "X", 22, 20, "default")
        closeBtn:SetPoint("TOPRIGHT", -12, -12)
        closeBtn:SetScript("OnClick", function() f:Hide() end)

        local clearBtn = T.CreateButton(f, "Clear", 56, 20, "red")
        clearBtn:SetPoint("RIGHT", closeBtn, "LEFT", -6, 0)
        clearBtn:SetScript("OnClick", function()
            C.ClearLedger()
            P.RefreshLedger()
        end)

        local div = T.CreateDivider(f, false, 1)
        div:SetPoint("TOPLEFT", 14, -38)
        div:SetPoint("TOPRIGHT", -14, -38)

        local summary = T.CreateText(f, 10, { 0.90, 0.84, 0.72, 1 }, "LEFT", "MIDDLE")
        summary:SetPoint("TOPLEFT", 16, -45)
        summary:SetWidth(468)
        f.summary = summary

        local header = CreateFrame("Frame", nil, f, "BackdropTemplate")
        header:SetPoint("TOPLEFT", 14, -64)
        header:SetSize(472, 20)
        T.ApplyBox(header, { 0.16, 0.115, 0.072, 0.96 }, U.Colors.border, T.ROW_BACKDROP)

        local h1 = T.CreateText(header, 9, { 0.92, 0.76, 0.42, 1 }, "LEFT")
        h1:SetPoint("LEFT", 8, 0); h1:SetWidth(44); h1:SetText("TYPE")
        local h2 = T.CreateText(header, 9, { 0.92, 0.76, 0.42, 1 }, "LEFT")
        h2:SetPoint("LEFT", 54, 0); h2:SetWidth(186); h2:SetText("ITEM")
        local h3 = T.CreateText(header, 9, { 0.92, 0.76, 0.42, 1 }, "RIGHT")
        h3:SetPoint("LEFT", 244, 0); h3:SetWidth(44); h3:SetText("QTY")
        local h4 = T.CreateText(header, 9, { 0.92, 0.76, 0.42, 1 }, "RIGHT")
        h4:SetPoint("LEFT", 292, 0); h4:SetWidth(86); h4:SetText("TOTAL")
        local h5 = T.CreateText(header, 9, { 0.92, 0.76, 0.42, 1 }, "RIGHT")
        h5:SetPoint("LEFT", 382, 0); h5:SetWidth(80); h5:SetText("EST +/-")

        f.rows = {}
        f.offset = 0
        for i = 1, LEDGER_ROWS do
            local row = CreateFrame("Frame", nil, f, "BackdropTemplate")
            row:SetPoint("TOPLEFT", 14, -85 - (i - 1) * 17)
            row:SetSize(472, 16)
            if i % 2 == 0 then
                T.ApplyBox(row, { 0.125, 0.092, 0.060, 0.88 }, { 0.34, 0.26, 0.15, 0.55 }, T.ROW_BACKDROP)
            else
                T.ApplyBox(row, { 0.092, 0.068, 0.044, 0.88 }, { 0.34, 0.26, 0.15, 0.55 }, T.ROW_BACKDROP)
            end

            row.kind  = T.CreateText(row, 9, nil, "LEFT");  row.kind:SetPoint("LEFT", 8, 0);    row.kind:SetWidth(44)
            row.item  = T.CreateText(row, 9, nil, "LEFT");  row.item:SetPoint("LEFT", 54, 0);   row.item:SetWidth(186)
            row.qty   = T.CreateText(row, 9, nil, "RIGHT"); row.qty:SetPoint("LEFT", 244, 0);   row.qty:SetWidth(44)
            row.total = T.CreateText(row, 9, nil, "RIGHT"); row.total:SetPoint("LEFT", 292, 0); row.total:SetWidth(86)
            row.prof  = T.CreateText(row, 9, nil, "RIGHT"); row.prof:SetPoint("LEFT", 382, 0);  row.prof:SetWidth(80)
            f.rows[i] = row
        end

        f:EnableMouseWheel(true)
        f:SetScript("OnMouseWheel", function(self, delta)
            local total = (C.db and #C.db.ledger) or 0
            local maxOff = math.max(0, total - LEDGER_ROWS)
            self.offset = math.max(0, math.min(maxOff, self.offset - delta * 2))
            P.RefreshLedger()
        end)

        ledgerFrame = f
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

function P.RefreshLedger()
    if not ledgerFrame or not ledgerFrame:IsShown() or not C.db then return end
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

    ledgerFrame.summary:SetText(string.format(
        "%sEntries:%s %d   %sBought:%s %d (%s)   %sEst:%s %s%s%s   %sPosted:%s %d",
        U.Colors.textDim, U.Colors.endc, #ledger,
        U.Colors.buy, U.Colors.endc, boughtQty, U.FormatMoneyShort(spent),
        U.Colors.hit, U.Colors.endc,
        estProfit >= 0 and U.Colors.hit or U.Colors.lost,
        estProfit >= 0 and "+" or "", U.FormatMoneyShort(estProfit),
        U.Colors.post, U.Colors.endc, postedQty
    ))

    for i = 1, LEDGER_ROWS do
        local row = ledgerFrame.rows[i]
        local rec = ledger[i + ledgerFrame.offset]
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
