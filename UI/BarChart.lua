local ADDON_NAME, ns = ...
ns.BarChart = ns.BarChart or {}
local BC = ns.BarChart
local U = ns.Util
local T = ns.Theme

-- Creates a crisp vertical bar chart with optional gold top caps
-- matching both the active item panel and mini watchlist sparklines.
function BC.Create(parent, numBars, width, height, showBorder)
    local f = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    f:SetSize(width, height)
    if showBorder then
        T.ApplyBox(f, { 0.055, 0.042, 0.028, 0.96 }, U.Colors.borderSoft, T.ROW_BACKDROP)
    end

    f.numBars = numBars or 24
    f.bars = {}
    f.caps = {}

    local pad = showBorder and 4 or 0
    local innerW = width - pad * 2
    local innerH = height - pad * 2
    local gap = 1
    local barW = math.max(2, math.floor((innerW - gap * (f.numBars - 1)) / f.numBars))
    local totalUsedW = barW * f.numBars + gap * (f.numBars - 1)
    local startX = pad + math.floor((innerW - totalUsedW) / 2)

    if showBorder then
        local baseline = f:CreateTexture(nil, "BACKGROUND")
        baseline:SetTexture("Interface\\Buttons\\WHITE8X8")
        baseline:SetVertexColor(0.58, 0.44, 0.22, 0.35)
        baseline:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", pad, pad)
        baseline:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -pad, pad)
        baseline:SetHeight(1)
    end

    for i = 1, f.numBars do
        local x = startX + (i - 1) * (barW + gap)

        local bar = f:CreateTexture(nil, "ARTWORK")
        bar:SetTexture("Interface\\Buttons\\WHITE8X8")
        bar:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", x, pad)
        bar:SetSize(barW, math.max(2, math.floor(innerH * 0.45)))
        bar:SetVertexColor(U.RGB.grayOff[1], U.RGB.grayOff[2], U.RGB.grayOff[3], 0.9)
        f.bars[i] = bar

        local cap = f:CreateTexture(nil, "OVERLAY")
        cap:SetTexture("Interface\\Buttons\\WHITE8X8")
        cap:SetPoint("BOTTOMLEFT", bar, "TOPLEFT", 0, 1)
        cap:SetSize(barW, math.max(3, math.floor(innerH * 0.34)))
        cap:SetVertexColor(U.RGB.cap[1], U.RGB.cap[2], U.RGB.cap[3], 0.95)
        cap:Hide()
        f.caps[i] = cap
    end

    f._innerH = innerH
    f._pad = pad
    f._barW = barW

    function f:SetHistory(history, dim)
        history = history or {}
        local n = #history
        local innerH = self._innerH
        local offset = self.numBars - n

        for i = 1, self.numBars do
            local idx = i - offset
            local bar = self.bars[i]
            local cap = self.caps[i]
            if idx >= 1 and idx <= n then
                local pt = history[idx]
                local rgb = U.RGB.gray
                local hFrac = pt.height or 0.50
                if pt.kind == "hit" then
                    rgb = U.RGB.hit
                    hFrac = math.max(0.45, math.min(0.62, hFrac))
                elseif pt.kind == "near" then
                    rgb = U.RGB.near
                    hFrac = 0.56
                elseif pt.kind == "close" then
                    rgb = U.RGB.close
                    hFrac = 0.62
                elseif pt.kind == "lost" then
                    rgb = U.RGB.lost
                    hFrac = 0.55
                else
                    rgb = dim and U.RGB.grayOff or U.RGB.gray
                    hFrac = 0.50
                end

                local h = math.max(3, math.floor(innerH * (pt.cap and 0.44 or hFrac)))
                bar:SetHeight(h)
                bar:SetVertexColor(rgb[1], rgb[2], rgb[3], dim and 0.55 or 0.95)

                if pt.cap and not dim then
                    local capH = math.max(3, math.min(innerH - h - 1, math.floor(innerH * 0.42)))
                    cap:SetHeight(math.max(2, capH))
                    if pt.capKind == "buy" then
                        cap:SetVertexColor(U.RGB.buy[1], U.RGB.buy[2], U.RGB.buy[3], 0.95)
                    elseif pt.capKind == "lost" then
                        cap:SetVertexColor(U.RGB.lost[1], U.RGB.lost[2], U.RGB.lost[3], 0.95)
                    else
                        cap:SetVertexColor(U.RGB.cap[1], U.RGB.cap[2], U.RGB.cap[3], 0.95)
                    end
                    cap:Show()
                else
                    cap:Hide()
                end
            else
                local h = math.max(3, math.floor(innerH * 0.42))
                bar:SetHeight(h)
                bar:SetVertexColor(U.RGB.grayOff[1], U.RGB.grayOff[2], U.RGB.grayOff[3], dim and 0.35 or 0.55)
                cap:Hide()
            end
        end
    end

    f:SetHistory({}, false)
    return f
end
