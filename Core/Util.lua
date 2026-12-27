local ADDON_NAME, ns = ...
ns.Util = ns.Util or {}
local U = ns.Util

-- Warm Warcraft fantasy color palette (burnished gold, bronze, mahogany, parchment)
U.Colors = {
    bg          = { 0.085, 0.062, 0.042, 0.96 },
    panel       = { 0.115, 0.086, 0.058, 0.92 },
    panelAlt    = { 0.095, 0.070, 0.048, 0.94 },
    panelHit    = { 0.220, 0.135, 0.065, 0.95 },
    border      = { 0.620, 0.485, 0.255, 0.95 },
    borderSoft  = { 0.420, 0.330, 0.195, 0.85 },
    borderGold  = { 0.880, 0.690, 0.260, 1.00 },
    borderPurp  = { 0.780, 0.560, 0.220, 1.00 },
    borderRed   = { 0.780, 0.240, 0.180, 1.00 },
    borderGreen = { 0.260, 0.720, 0.380, 1.00 },

    text        = "|cfff5ebd6",
    textDim     = "|cffb8aa8f",
    textMute    = "|cff80735f",
    title       = "|cffffd24d",
    gold        = "|cffffd100",
    tag         = "|cffd9b36c",
    hit         = "|cff4ade80",
    near        = "|cfffacc15",
    close       = "|cfff59e0b",
    lost        = "|cffef5350",
    gone        = "|cffd96b6b",
    buy         = "|cff5eead4",
    post        = "|cffc4a1ff",
    endc        = "|r",
}

-- RGB triplets for bar charts and textures
U.RGB = {
    gray    = { 0.44, 0.38, 0.30 },
    grayOff = { 0.24, 0.20, 0.16 },
    hit     = { 0.29, 0.85, 0.48 },
    near    = { 0.96, 0.78, 0.18 },
    close   = { 0.94, 0.56, 0.16 },
    lost    = { 0.92, 0.33, 0.30 },
    cap     = { 0.95, 0.76, 0.22 },
    buy     = { 0.37, 0.92, 0.83 },
}

function U.FormatMoney(copper, colored)
    copper = math.floor((tonumber(copper) or 0) + 0.5)
    local neg = copper < 0
    if neg then copper = -copper end

    local g = math.floor(copper / 10000)
    local s = math.floor((copper % 10000) / 100)
    local c = copper % 100

    local parts = {}
    if colored ~= false then
        if g > 0 then
            parts[#parts + 1] = "|cffffffff" .. g .. "|r|cffffd100g|r"
        end
        if s > 0 or g > 0 then
            parts[#parts + 1] = "|cffffffff" .. s .. "|r|cffc7c7cfs|r"
        end
        if c > 0 or (g == 0 and s == 0) then
            parts[#parts + 1] = "|cffffffff" .. c .. "|r|cffeda55fc|r"
        end
    else
        if g > 0 then parts[#parts + 1] = g .. "g" end
        if s > 0 or g > 0 then parts[#parts + 1] = s .. "s" end
        if c > 0 or (g == 0 and s == 0) then parts[#parts + 1] = c .. "c" end
    end

    local str = table.concat(parts, "")
    return neg and ("-" .. str) or str
end

function U.FormatMoneyShort(copper)
    copper = math.floor((tonumber(copper) or 0) + 0.5)
    local neg = copper < 0
    if neg then copper = -copper end

    local g = math.floor(copper / 10000)
    local s = math.floor((copper % 10000) / 100)
    local c = copper % 100

    local out
    if g >= 10 then
        out = string.format("%dg%02ds", g, s)
    elseif g > 0 then
        out = string.format("%dg%02ds", g, s)
    elseif s > 0 then
        out = string.format("%ds%02dc", s, c)
    else
        out = string.format("%dc", c)
    end
    return neg and ("-" .. out) or out
end

function U.FormatAge(seconds)
    if not seconds or seconds < 0 then return "-" end
    if seconds < 60 then
        return string.format("%ds", math.floor(seconds))
    elseif seconds < 3600 then
        return string.format("%dm", math.floor(seconds / 60))
    else
        return string.format("%dh", math.floor(seconds / 3600))
    end
end

function U.FormatUptime(seconds)
    seconds = math.max(0, math.floor(seconds or 0))
    if seconds < 60 then
        return seconds .. "s"
    elseif seconds < 3600 then
        return math.floor(seconds / 60) .. "m"
    else
        local h = math.floor(seconds / 3600)
        local m = math.floor((seconds % 3600) / 60)
        if m == 0 or h >= 3 then
            return h .. "h"
        end
        return h .. "h" .. m .. "m"
    end
end

function U.FormatPct(ratio, signed)
    if not ratio then return "" end
    local pct = math.floor(ratio * 100 + 0.5)
    if signed then
        if pct > 0 then
            return "+" .. pct .. "%"
        end
        return pct .. "%"
    end
    return pct .. "%"
end

function U.Now()
    if GetTime then return GetTime() end
    return os.time()
end

function U.Epoch()
    if time then return time() end
    return os.time()
end

function U.LocalHour(ts)
    ts = ts or U.Epoch()
    if date then
        local ok, t = pcall(date, "*t", ts)
        if ok and type(t) == "table" and type(t.hour) == "number" then
            return t.hour
        end
    end
    return math.floor((ts % 86400) / 3600)
end

function U.DateKey(ts)
    ts = ts or U.Epoch()
    if date then
        local ok, s = pcall(date, "%Y-%m-%d", ts)
        if ok and type(s) == "string" and s ~= "" then
            return s
        end
    end
    return os.date("%Y-%m-%d", ts)
end

function U.FormatHourShort(h)
    h = math.floor(tonumber(h) or 0) % 24
    if h == 0 then return "12a" end
    if h < 12 then return h .. "a" end
    if h == 12 then return "12p" end
    return (h - 12) .. "p"
end

function U.FormatHourRange(h)
    h = math.floor(tonumber(h) or 0) % 24
    local h2 = (h + 1) % 24
    return U.FormatHourShort(h) .. "-" .. U.FormatHourShort(h2)
end

function U.FormatDateShort(dateKey)
    local _, m, d = tostring(dateKey or ""):match("^(%d+)%-(%d+)%-(%d+)$")
    if m and d then
        return tonumber(m) .. "/" .. tonumber(d)
    end
    return tostring(dateKey or "")
end

function U.FormatCandleTime(ts, tf)
    ts = math.floor(tonumber(ts) or U.Epoch())
    if date then
        local fmt = (tf == "1D") and "%m/%d" or "%H:%M"
        local ok, s = pcall(date, fmt, ts)
        if ok and type(s) == "string" and s ~= "" then
            return s
        end
    end
    if tf == "1D" then
        return U.FormatDateShort(U.DateKey(ts))
    end
    local sec = ts % 86400
    return string.format("%02d:%02d", math.floor(sec / 3600), math.floor((sec % 3600) / 60))
end

function U.FormatCandleTimestamp(ts, tf)
    ts = math.floor(tonumber(ts) or U.Epoch())
    if date then
        local fmt = (tf == "1D") and "%Y-%m-%d" or "%m/%d %H:%M"
        local ok, s = pcall(date, fmt, ts)
        if ok and type(s) == "string" and s ~= "" then
            return s
        end
    end
    return U.DateKey(ts) .. ((tf == "1D") and "" or (" " .. U.FormatCandleTime(ts, tf)))
end

function U.FormatGoldAxis(copper)
    copper = math.floor((tonumber(copper) or 0) + 0.5)
    local neg = copper < 0
    if neg then copper = -copper end
    local g = copper / 10000
    local out
    if g >= 1000 then
        out = string.format("%.1fkg", g / 1000)
    elseif g >= 10 then
        out = string.format("%dg", math.floor(g + 0.5))
    elseif g >= 1 then
        out = string.format("%.1fg", g)
    elseif copper >= 100 then
        out = string.format("%ds", math.floor(copper / 100 + 0.5))
    else
        out = copper .. "c"
    end
    return neg and ("-" .. out) or out
end

function U.GetCharacterKey()
    local name = (UnitName and UnitName("player")) or "Unknown"
    local realm = (GetRealmName and GetRealmName()) or "Realm"
    return tostring(realm) .. "-" .. tostring(name)
end

function U.Trim(s)
    if type(s) ~= "string" then return "" end
    return (s:gsub("^%s+", ""):gsub("%s+$", ""))
end

function U.ParseMoneyInput(str)
    str = U.Trim(tostring(str or "")):lower()
    if str == "" then return nil end

    -- Plain number treated as copper
    local plain = tonumber(str)
    if plain and plain >= 0 then
        return math.floor(plain + 0.5)
    end

    local total = 0
    local matched = false
    local g = str:match("([%d%.]+)%s*g")
    local s = str:match("([%d%.]+)%s*s")
    local c = str:match("([%d%.]+)%s*c")
    if g then total = total + tonumber(g) * 10000; matched = true end
    if s then total = total + tonumber(s) * 100; matched = true end
    if c then total = total + tonumber(c); matched = true end
    if matched then
        return math.floor(total + 0.5)
    end
    return nil
end

function U.GetExternalMarketPrice(itemID)
    -- Optional soft integration with Auctionator and TradeSkillMaster
    if Auctionator and Auctionator.API and Auctionator.API.v1 and Auctionator.API.v1.GetAuctionPriceByItemID then
        local ok, price = pcall(Auctionator.API.v1.GetAuctionPriceByItemID, "Sweep", itemID)
        if ok and type(price) == "number" and price > 0 then
            return price, "Auctionator"
        end
    end
    if TSM_API and TSM_API.GetCustomPriceValue and TSM_API.ToItemString then
        local ok, itemString = pcall(TSM_API.ToItemString, "item:" .. tostring(itemID))
        if ok and itemString then
            local ok2, price = pcall(TSM_API.GetCustomPriceValue, "DBMarket", itemString)
            if ok2 and type(price) == "number" and price > 0 then
                return price, "TSM"
            end
        end
    end
    return nil, nil
end

function U.GetItemInfoSafe(itemIDOrLinkOrName)
    if not itemIDOrLinkOrName then return nil end
    local name, link, quality, itemLevel, minLevel, itemType, itemSubType,
          stackCount, equipLoc, texture, sellPrice, classID, subClassID
    if C_Item and C_Item.GetItemInfo then
        name, link, quality, itemLevel, minLevel, itemType, itemSubType,
        stackCount, equipLoc, texture, sellPrice, classID, subClassID =
            C_Item.GetItemInfo(itemIDOrLinkOrName)
    elseif GetItemInfo then
        name, link, quality, itemLevel, minLevel, itemType, itemSubType,
        stackCount, equipLoc, texture, sellPrice, classID, subClassID =
            GetItemInfo(itemIDOrLinkOrName)
    end
    if not name then return nil end
    local id = tonumber(link and link:match("item:(%d+)")) or tonumber(itemIDOrLinkOrName)
    local isCommodity = (stackCount and stackCount > 1) or false
    if C_AuctionHouse and C_AuctionHouse.GetItemKeyInfo and id then
        -- stackCount > 1 is reliable for consumables/trade goods; keep fallback true for mats
    end
    return {
        itemID = id,
        name = name,
        link = link,
        quality = quality or 1,
        stackCount = stackCount or 1,
        texture = texture or "Interface\\Icons\\INV_Misc_QuestionMark",
        sellPrice = sellPrice or 0,
        classID = classID,
        isCommodity = isCommodity,
    }
end

function U.ResolveItemID(input)
    if type(input) == "number" then
        return math.floor(input)
    end
    local s = U.Trim(tostring(input or ""))
    if s == "" then return nil end
    local fromLink = s:match("item:(%d+)")
    if fromLink then return tonumber(fromLink) end
    local asNum = tonumber(s)
    if asNum and asNum > 0 then return math.floor(asNum) end
    if C_Item and C_Item.GetItemInfoInstant then
        local id = C_Item.GetItemInfoInstant(s)
        if id and id > 0 then return id end
    elseif GetItemInfoInstant then
        local id = GetItemInfoInstant(s)
        if id and id > 0 then return id end
    end
    local info = U.GetItemInfoSafe(s)
    if info and info.itemID then return info.itemID end
    return nil
end

function U.GetKeybindLabel(bindingName)
    if not GetBindingKey then return nil end
    local k1 = GetBindingKey(bindingName)
    if k1 and k1 ~= "" then
        return k1
    end
    return nil
end

function U.Print(msg)
    if DEFAULT_CHAT_FRAME and DEFAULT_CHAT_FRAME.AddMessage then
        DEFAULT_CHAT_FRAME:AddMessage(U.Colors.title .. "SWEEP" .. U.Colors.endc .. " " .. tostring(msg))
    end
end
