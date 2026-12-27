local ADDON_NAME, ns = ...
ns.Config = ns.Config or {}
local C = ns.Config
local U = ns.Util

local DEFAULT_DB = {
    version = 1,
    modes = {
        autoScan = true,
        skipScan = false,
        lockOn = true,
        post = false,
    },
    ui = {
        hideOff = false,
        autoShowWithAH = true,
        point = "CENTER",
        relPoint = "CENTER",
        x = 260,
        y = 40,
        scale = 1.0,
    },
    defaults = {
        maxPct = 75,         -- max buy price as % of floor
        minQty = 1,          -- minimum under-max qty to trigger hit (display denominator: threshold/10)
        targetQty = 10,      -- displayed "Under max X/target" threshold
        maxBuyQty = 200,     -- cap per sweep purchase
        nearPct = 5,         -- within X% above max -> NEAR
        closePct = 10,       -- within X% above max -> CLOSE
        lockMaxAttempts = 8, -- LOCKED x/N
        scanInterval = 0.25, -- minimum seconds between scan attempts once AH ready
        hitTimeout = 20,     -- seconds before an unclicked HIT auto-releases (0 = never)
        confirmTimeout = 20, -- seconds before an unclicked CONFIRM auto-cancels (0 = never)
        postDuration = 2,    -- 1=12h, 2=24h, 3=48h
        postUndercut = 0,    -- copper undercut when posting
        soundOnHit = true,
        soundOnBuy = true,
    },
    watchlist = {},
    ledger = {},
    hourlyStats = {},   -- [0..23] = { checks, hits, nears, buys, boughtQty, spent, estProfit }
    dailyStats = {},    -- ["YYYY-MM-DD"] = { checks, hits, buys, boughtQty, spent, estProfit, posts }
    goldChars = {},     -- ["Realm-Name"] = last known copper
    dailyGold = {},     -- ["YYYY-MM-DD"] = { open, close, high, low, earned, spent }
    goldBaseline = nil, -- initial tracked account copper total
    maxLedger = 500,
    maxDailyDays = 365,
    selectedItemID = nil,
}

-- Seed examples inspired by the screenshot if user starts completely fresh
local DEFAULT_WATCHLIST_SEEDS = {
    { itemID = 14047, name = "Runecloth",            enabled = true,  maxPct = 75, tag = "bank", targetQty = 10, floor = 0 },
    { itemID = 4338,  name = "Mageweave Cloth",      enabled = true,  maxPct = 75, tag = "",     targetQty = 10, floor = 0 },
    { itemID = 13463, name = "Dreamfoil",            enabled = true,  maxPct = 88, tag = "",     targetQty = 5,  floor = 0 },
    { itemID = 13468, name = "Gromsblood",           enabled = true,  maxPct = 81, tag = "",     targetQty = 5,  floor = 0 },
    { itemID = 13443, name = "Superior Mana Potion", enabled = false, maxPct = 50, tag = "",     targetQty = 5,  floor = 0 },
    { itemID = 8845,  name = "Ghost Mushroom",       enabled = false, maxPct = 50, tag = "",     targetQty = 5,  floor = 0 },
}

local function DeepCopyDefaults(src, dst)
    for k, v in pairs(src) do
        if type(v) == "table" then
            if type(dst[k]) ~= "table" then
                dst[k] = {}
            end
            DeepCopyDefaults(v, dst[k])
        elseif dst[k] == nil then
            dst[k] = v
        end
    end
end

function C.Init()
    if type(SweepDB) ~= "table" then
        SweepDB = {}
    end
    if type(SweepCharDB) ~= "table" then
        SweepCharDB = {}
    end
    DeepCopyDefaults(DEFAULT_DB, SweepDB)

    if #SweepDB.watchlist == 0 and not SweepDB.seeded then
        SweepDB.seeded = true
        for _, seed in ipairs(DEFAULT_WATCHLIST_SEEDS) do
            C.AddItem(seed.itemID, {
                name = seed.name,
                enabled = seed.enabled,
                maxPct = seed.maxPct,
                tag = seed.tag,
                targetQty = seed.targetQty,
                manualFloor = seed.floor,
            }, true)
        end
        SweepDB.selectedItemID = DEFAULT_WATCHLIST_SEEDS[1].itemID
    end

    C.db = SweepDB
    C.char = SweepCharDB

    -- Ensure all 24 hour buckets exist
    if type(C.db.hourlyStats) ~= "table" then
        C.db.hourlyStats = {}
    end
    for h = 0, 23 do
        if type(C.db.hourlyStats[h]) ~= "table" then
            C.db.hourlyStats[h] = {
                checks = 0,
                hits = 0,
                nears = 0,
                buys = 0,
                boughtQty = 0,
                spent = 0,
                estProfit = 0,
            }
        end
    end

    if type(C.db.dailyStats) ~= "table" then
        C.db.dailyStats = {}
    end
    if type(C.db.goldChars) ~= "table" then
        C.db.goldChars = {}
    end
    if type(C.db.dailyGold) ~= "table" then
        C.db.dailyGold = {}
    end

    -- One-time backfill from existing ledger entries so progress & best-time views aren't empty
    if not C.db.statsBackfilled then
        C.db.statsBackfilled = true
        for _, rec in ipairs(C.db.ledger or {}) do
            local ts = rec.ts or U.Epoch()
            local h = U.LocalHour(ts)
            local dk = U.DateKey(ts)
            local hb = C.EnsureHourBucket(h)
            local dbk = C.EnsureDayBucket(dk)
            if rec.kind == "BUY" then
                hb.buys = (hb.buys or 0) + 1
                hb.boughtQty = (hb.boughtQty or 0) + (rec.qty or 0)
                hb.spent = (hb.spent or 0) + (rec.totalPrice or 0)
                hb.estProfit = (hb.estProfit or 0) + (rec.estProfit or 0)

                dbk.buys = (dbk.buys or 0) + 1
                dbk.boughtQty = (dbk.boughtQty or 0) + (rec.qty or 0)
                dbk.spent = (dbk.spent or 0) + (rec.totalPrice or 0)
                dbk.estProfit = (dbk.estProfit or 0) + (rec.estProfit or 0)
            elseif rec.kind == "POST" then
                dbk.posts = (dbk.posts or 0) + 1
            end
        end
    end

    return C.db
end

function C.GetItemEntry(itemID)
    if not C.db or not itemID then return nil end
    for i, entry in ipairs(C.db.watchlist) do
        if entry.itemID == itemID then
            return entry, i
        end
    end
    return nil, nil
end

function C.AddItem(itemInput, opts, silent)
    if not C.db then C.Init() end
    opts = opts or {}
    local itemID = U.ResolveItemID(itemInput)
    if not itemID then
        if not silent then
            U.Print(U.Colors.lost .. "Could not resolve item:|r " .. tostring(itemInput))
        end
        return nil, "invalid"
    end

    local existing = C.GetItemEntry(itemID)
    if existing then
        if not silent then
            U.Print(U.Colors.near .. "Already watching:|r " .. (existing.name or itemID))
        end
        return existing, "exists"
    end

    local info = U.GetItemInfoSafe(itemID)
    local extFloor = U.GetExternalMarketPrice(itemID)
    local entry = {
        itemID = itemID,
        name = opts.name or (info and info.name) or ("Item #" .. itemID),
        icon = (info and info.texture) or nil,
        enabled = opts.enabled ~= false,
        maxPct = tonumber(opts.maxPct) or C.db.defaults.maxPct,
        manualFloor = tonumber(opts.manualFloor) or 0, -- 0 = auto (external DB or observed floor)
        maxPriceOverride = tonumber(opts.maxPriceOverride) or 0, -- 0 = compute from floor * maxPct
        targetQty = tonumber(opts.targetQty) or C.db.defaults.targetQty,
        minQty = tonumber(opts.minQty) or C.db.defaults.minQty,
        maxBuyQty = tonumber(opts.maxBuyQty) or C.db.defaults.maxBuyQty,
        tag = opts.tag or "",
        lastExtFloor = extFloor or 0,
        postFloorPct = tonumber(opts.postFloorPct) or 100,
    }

    table.insert(C.db.watchlist, entry)
    if not C.db.selectedItemID then
        C.db.selectedItemID = itemID
    end

    if not silent then
        U.Print(U.Colors.hit .. "Added:|r " .. entry.name .. " (" .. itemID .. ")")
    end
    return entry, "added"
end

function C.RemoveItem(itemID)
    if not C.db then return false end
    local _, idx = C.GetItemEntry(itemID)
    if not idx then return false end
    table.remove(C.db.watchlist, idx)
    if C.db.selectedItemID == itemID then
        C.db.selectedItemID = C.db.watchlist[1] and C.db.watchlist[1].itemID or nil
    end
    return true
end

function C.CountEnabled()
    local on, total = 0, 0
    if not C.db then return 0, 0 end
    total = #C.db.watchlist
    for _, e in ipairs(C.db.watchlist) do
        if e.enabled then on = on + 1 end
    end
    return on, total
end

function C.ComputeFloor(entry, runtimeState)
    if not entry then return 0, "none" end
    if entry.manualFloor and entry.manualFloor > 0 then
        return math.floor(entry.manualFloor + 0.5), "manual"
    end
    local ext, src = U.GetExternalMarketPrice(entry.itemID)
    if ext and ext > 0 then
        entry.lastExtFloor = ext
        return math.floor(ext + 0.5), src or "db"
    end
    if entry.lastExtFloor and entry.lastExtFloor > 0 then
        return math.floor(entry.lastExtFloor + 0.5), "cached"
    end
    if runtimeState and runtimeState.observedFloor and runtimeState.observedFloor > 0 then
        return math.floor(runtimeState.observedFloor + 0.5), "seen"
    end
    return 0, "none"
end

function C.ComputeMaxPrice(entry, runtimeState)
    if not entry then return 0, 0, "none" end
    local floor, src = C.ComputeFloor(entry, runtimeState)
    if entry.maxPriceOverride and entry.maxPriceOverride > 0 then
        return math.floor(entry.maxPriceOverride + 0.5), floor, "fixed"
    end
    if floor <= 0 then
        return 0, 0, src
    end
    local pct = (tonumber(entry.maxPct) or C.db.defaults.maxPct) / 100
    return math.floor(floor * pct + 0.5), floor, src
end

function C.RecordLedger(record)
    if not C.db then return end
    record.ts = record.ts or U.Epoch()
    table.insert(C.db.ledger, 1, record)
    local cap = C.db.maxLedger or 500
    while #C.db.ledger > cap do
        table.remove(C.db.ledger)
    end
end

function C.ClearLedger()
    if C.db then
        wipe(C.db.ledger)
    end
end

function C.EnsureHourBucket(hour)
    if not C.db then return nil end
    if type(C.db.hourlyStats) ~= "table" then
        C.db.hourlyStats = {}
    end
    local h = math.floor(tonumber(hour) or U.LocalHour()) % 24
    local b = C.db.hourlyStats[h]
    if type(b) ~= "table" then
        b = { checks = 0, hits = 0, nears = 0, buys = 0, boughtQty = 0, spent = 0, estProfit = 0 }
        C.db.hourlyStats[h] = b
    end
    return b, h
end

function C.EnsureDayBucket(dateKey)
    if not C.db then return nil end
    if type(C.db.dailyStats) ~= "table" then
        C.db.dailyStats = {}
    end
    if type(C.db.goldChars) ~= "table" then
        C.db.goldChars = {}
    end
    if type(C.db.dailyGold) ~= "table" then
        C.db.dailyGold = {}
    end
    local dk = dateKey or U.DateKey()
    local b = C.db.dailyStats[dk]
    if type(b) ~= "table" then
        b = { checks = 0, hits = 0, buys = 0, boughtQty = 0, spent = 0, estProfit = 0, posts = 0 }
        C.db.dailyStats[dk] = b
        -- Trim oldest day keys if exceeding cap
        local keys = {}
        for k in pairs(C.db.dailyStats) do keys[#keys + 1] = k end
        local cap = C.db.maxDailyDays or 365
        if #keys > cap then
            table.sort(keys)
            for i = 1, (#keys - cap) do
                C.db.dailyStats[keys[i]] = nil
            end
        end
    end
    return b, dk
end

function C.RecordHourlyCheck(hour, dateKey)
    local hb = C.EnsureHourBucket(hour)
    if hb then hb.checks = (hb.checks or 0) + 1 end
    local dbk = C.EnsureDayBucket(dateKey)
    if dbk then dbk.checks = (dbk.checks or 0) + 1 end
end

function C.RecordHourlyEvent(field, hour, dateKey)
    local hb = C.EnsureHourBucket(hour)
    if hb and (field == "hits" or field == "nears") then
        hb[field] = (hb[field] or 0) + 1
    end
    if field == "hits" then
        local dbk = C.EnsureDayBucket(dateKey)
        if dbk then dbk.hits = (dbk.hits or 0) + 1 end
    end
end

function C.RecordHourlyBuy(qty, spent, estProfit, hour, dateKey)
    local hb = C.EnsureHourBucket(hour)
    if hb then
        hb.buys = (hb.buys or 0) + 1
        hb.boughtQty = (hb.boughtQty or 0) + (qty or 0)
        hb.spent = (hb.spent or 0) + (spent or 0)
        hb.estProfit = (hb.estProfit or 0) + (estProfit or 0)
    end
    local dbk = C.EnsureDayBucket(dateKey)
    if dbk then
        dbk.buys = (dbk.buys or 0) + 1
        dbk.boughtQty = (dbk.boughtQty or 0) + (qty or 0)
        dbk.spent = (dbk.spent or 0) + (spent or 0)
        dbk.estProfit = (dbk.estProfit or 0) + (estProfit or 0)
    end
end

function C.RecordDailyPost(dateKey)
    local dbk = C.EnsureDayBucket(dateKey)
    if dbk then dbk.posts = (dbk.posts or 0) + 1 end
end

function C.ClearTimeStats()
    if not C.db then return end
    C.db.hourlyStats = {}
    for h = 0, 23 do
        C.db.hourlyStats[h] = { checks = 0, hits = 0, nears = 0, buys = 0, boughtQty = 0, spent = 0, estProfit = 0 }
    end
    C.db.dailyStats = {}
end

local function SumGoldChars()
    local total, count = 0, 0
    if not C.db or type(C.db.goldChars) ~= "table" then return 0, 0 end
    for _, copper in pairs(C.db.goldChars) do
        if type(copper) == "number" then
            total = total + copper
            count = count + 1
        end
    end
    return total, count
end

function C.RecordGoldSample(copper, charKey, dateKey)
    if not C.db then return false end
    local money = copper
    if money == nil then
        if not GetMoney then return false end
        money = GetMoney()
    end
    money = math.max(0, math.floor((tonumber(money) or 0) + 0.5))

    if type(C.db.goldChars) ~= "table" then C.db.goldChars = {} end
    if type(C.db.dailyGold) ~= "table" then C.db.dailyGold = {} end

    charKey = charKey or U.GetCharacterKey()
    dateKey = dateKey or U.DateKey()

    local prevChar = C.db.goldChars[charKey]
    local isNewChar = (prevChar == nil)
    local delta = isNewChar and 0 or (money - prevChar)
    C.db.goldChars[charKey] = money

    local total = SumGoldChars()
    if C.db.goldBaseline == nil then
        C.db.goldBaseline = total
    elseif isNewChar then
        -- Adding an alt for the first time shouldn't look like newly earned gold
        C.db.goldBaseline = C.db.goldBaseline + money
    end

    local b = C.db.dailyGold[dateKey]
    if type(b) ~= "table" then
        local openBal = isNewChar and total or (total - delta)
        b = {
            open = openBal,
            close = total,
            high = math.max(openBal, total),
            low = math.min(openBal, total),
            earned = 0,
            spent = 0,
        }
        C.db.dailyGold[dateKey] = b
        -- Trim oldest day keys if exceeding cap
        local keys = {}
        for k in pairs(C.db.dailyGold) do keys[#keys + 1] = k end
        local cap = C.db.maxDailyDays or 365
        if #keys > cap then
            table.sort(keys)
            for i = 1, (#keys - cap) do
                C.db.dailyGold[keys[i]] = nil
            end
        end
    else
        if isNewChar then
            -- Adjust day baseline/extrema for newly discovered alt balance
            b.open = (b.open or 0) + money
            b.high = math.max((b.high or 0) + money, total)
            b.low = math.min((b.low or 0) + money, total)
        end
        b.close = total
        if total > (b.high or total) then b.high = total end
        if total < (b.low or total) then b.low = total end
    end

    if delta > 0 then
        b.earned = (b.earned or 0) + delta
    elseif delta < 0 then
        b.spent = (b.spent or 0) + (-delta)
    end

    return delta ~= 0 or isNewChar
end

function C.ClearGoldHistory()
    if not C.db then return end
    C.db.dailyGold = {}
    C.db.goldChars = {}
    C.db.goldBaseline = nil
    if GetMoney then
        C.RecordGoldSample(GetMoney())
    end
end

function C.GetGoldProgress(maxDays)
    local daily = (C.db and C.db.dailyGold) or {}
    local allKeys = {}
    for k in pairs(daily) do
        allKeys[#allKeys + 1] = k
    end
    table.sort(allKeys)

    local currentTotal, charCount = SumGoldChars()
    local charKey = U.GetCharacterKey()
    local currentChar = (C.db and C.db.goldChars and C.db.goldChars[charKey]) or (GetMoney and GetMoney() or 0)
    local allTimeEarned = 0
    for _, k in ipairs(allKeys) do
        local b = daily[k]
        allTimeEarned = allTimeEarned + (b and (b.earned or 0) or 0)
    end
    local allTimeNet = currentTotal - (C.db and C.db.goldBaseline or currentTotal)

    local days = {}
    local periodEarned, periodSpent, activeDays = 0, 0, 0
    local bestDay = nil
    local minBal, maxBal = nil, nil

    local function PushDay(dk, b, carryBal)
        local closeBal = b and (b.close or carryBal) or carryBal
        local openBal = b and (b.open or closeBal) or closeBal
        local highBal = b and (b.high or math.max(openBal, closeBal)) or closeBal
        local lowBal = b and (b.low or math.min(openBal, closeBal)) or closeBal
        local earned = b and (b.earned or 0) or 0
        local spent = b and (b.spent or 0) or 0
        local net = closeBal - openBal
        periodEarned = periodEarned + earned
        periodSpent = periodSpent + spent
        if earned > 0 or spent > 0 then
            activeDays = activeDays + 1
        end
        if minBal == nil or closeBal < minBal then minBal = closeBal end
        if maxBal == nil or closeBal > maxBal then maxBal = closeBal end
        local rec = {
            dateKey = dk,
            label = U.FormatDateShort(dk),
            open = openBal,
            close = closeBal,
            high = highBal,
            low = lowBal,
            earned = earned,
            spent = spent,
            net = net,
            hasData = b ~= nil,
        }
        days[#days + 1] = rec
        if earned > 0 and (not bestDay or earned > bestDay.earned) then
            bestDay = rec
        end
        return closeBal
    end

    if maxDays and maxDays > 0 then
        local nowEpoch = U.Epoch()
        local startKey = U.DateKey(nowEpoch - (maxDays - 1) * 86400)
        -- Find last known closing balance before startKey so quiet days carry flat
        local carry = nil
        for _, k in ipairs(allKeys) do
            if k < startKey then
                carry = daily[k] and daily[k].close or carry
            else
                break
            end
        end
        if carry == nil then
            -- Fall back to earliest available opening balance in range, or currentTotal
            for _, k in ipairs(allKeys) do
                if k >= startKey then
                    carry = daily[k] and (daily[k].open or daily[k].close) or currentTotal
                    break
                end
            end
            if carry == nil then carry = currentTotal end
        end
        for i = maxDays - 1, 0, -1 do
            local dk = U.DateKey(nowEpoch - i * 86400)
            carry = PushDay(dk, daily[dk], carry)
        end
    else
        local carry = (allKeys[1] and daily[allKeys[1]] and daily[allKeys[1]].open) or currentTotal
        for _, dk in ipairs(allKeys) do
            carry = PushDay(dk, daily[dk], carry)
        end
    end

    local periodNet = (#days > 0) and (days[#days].close - days[1].open) or 0
    local avgEarnedPerDay = activeDays > 0 and math.floor(periodEarned / activeDays + 0.5) or 0
    return {
        days = days,
        currentTotal = currentTotal,
        currentChar = currentChar,
        charCount = charCount,
        periodEarned = periodEarned,
        periodSpent = periodSpent,
        periodNet = periodNet,
        allTimeEarned = allTimeEarned,
        allTimeNet = allTimeNet,
        activeDays = activeDays,
        avgEarnedPerDay = avgEarnedPerDay,
        bestDay = bestDay,
        minBal = minBal or currentTotal,
        maxBal = maxBal or currentTotal,
    }
end

function C.GetDailyProgress(maxDays)
    local daily = (C.db and C.db.dailyStats) or {}
    local allKeys = {}
    for k in pairs(daily) do
        allKeys[#allKeys + 1] = k
    end
    table.sort(allKeys)

    local days = {}
    local runningCum = 0
    local totalProfit, totalSpent, totalBuys, totalQty, totalChecks, totalHits = 0, 0, 0, 0, 0, 0
    local activeDays = 0
    local bestDay = nil

    if maxDays and maxDays > 0 then
        local nowEpoch = U.Epoch()
        for i = maxDays - 1, 0, -1 do
            local dk = U.DateKey(nowEpoch - i * 86400)
            local b = daily[dk]
            local profit = b and (b.estProfit or 0) or 0
            local spent = b and (b.spent or 0) or 0
            local buys = b and (b.buys or 0) or 0
            local qty = b and (b.boughtQty or 0) or 0
            local checks = b and (b.checks or 0) or 0
            local hits = b and (b.hits or 0) or 0
            local posts = b and (b.posts or 0) or 0
            runningCum = runningCum + profit
            totalProfit = totalProfit + profit
            totalSpent = totalSpent + spent
            totalBuys = totalBuys + buys
            totalQty = totalQty + qty
            totalChecks = totalChecks + checks
            totalHits = totalHits + hits
            if buys > 0 or checks > 0 or posts > 0 then
                activeDays = activeDays + 1
            end
            local rec = {
                dateKey = dk,
                label = U.FormatDateShort(dk),
                profit = profit,
                cumProfit = runningCum,
                spent = spent,
                buys = buys,
                qty = qty,
                checks = checks,
                hits = hits,
                posts = posts,
                roi = spent > 0 and (profit / spent) or 0,
            }
            days[#days + 1] = rec
            if buys > 0 and (not bestDay or profit > bestDay.profit) then
                bestDay = rec
            end
        end
    else
        for _, dk in ipairs(allKeys) do
            local b = daily[dk]
            local profit = b and (b.estProfit or 0) or 0
            local spent = b and (b.spent or 0) or 0
            local buys = b and (b.buys or 0) or 0
            local qty = b and (b.boughtQty or 0) or 0
            local checks = b and (b.checks or 0) or 0
            local hits = b and (b.hits or 0) or 0
            local posts = b and (b.posts or 0) or 0
            runningCum = runningCum + profit
            totalProfit = totalProfit + profit
            totalSpent = totalSpent + spent
            totalBuys = totalBuys + buys
            totalQty = totalQty + qty
            totalChecks = totalChecks + checks
            totalHits = totalHits + hits
            if buys > 0 or checks > 0 or posts > 0 then
                activeDays = activeDays + 1
            end
            local rec = {
                dateKey = dk,
                label = U.FormatDateShort(dk),
                profit = profit,
                cumProfit = runningCum,
                spent = spent,
                buys = buys,
                qty = qty,
                checks = checks,
                hits = hits,
                posts = posts,
                roi = spent > 0 and (profit / spent) or 0,
            }
            days[#days + 1] = rec
            if buys > 0 and (not bestDay or profit > bestDay.profit) then
                bestDay = rec
            end
        end
    end

    local avgPerDay = activeDays > 0 and math.floor(totalProfit / activeDays + 0.5) or 0
    local roi = totalSpent > 0 and (totalProfit / totalSpent) or 0
    return {
        days = days,
        totalProfit = totalProfit,
        totalSpent = totalSpent,
        totalBuys = totalBuys,
        totalQty = totalQty,
        totalChecks = totalChecks,
        totalHits = totalHits,
        activeDays = activeDays,
        avgPerDay = avgPerDay,
        roi = roi,
        bestDay = bestDay,
        allTimeDayCount = #allKeys,
    }
end

function C.GetBestScanTimes(metric)
    metric = metric or "hitRate" -- "hitRate" | "profit"
    local stats = (C.db and C.db.hourlyStats) or {}
    local totalChecks, totalHits, totalProfit, totalBuys, activeHours = 0, 0, 0, 0, 0

    for h = 0, 23 do
        local b = stats[h]
        if b then
            local c = b.checks or 0
            local ht = b.hits or 0
            local pf = b.estProfit or 0
            local by = b.buys or 0
            totalChecks = totalChecks + c
            totalHits = totalHits + ht
            totalProfit = totalProfit + pf
            totalBuys = totalBuys + by
            if c > 0 or by > 0 then
                activeHours = activeHours + 1
            end
        end
    end

    local priorHitRate = totalChecks > 0 and (totalHits / totalChecks) or 0.02
    local hours = {}
    for h = 0, 23 do
        local b = stats[h] or {}
        local checks = b.checks or 0
        local hits = b.hits or 0
        local nears = b.nears or 0
        local buys = b.buys or 0
        local boughtQty = b.boughtQty or 0
        local spent = b.spent or 0
        local estProfit = b.estProfit or 0
        local hitRate = checks > 0 and (hits / checks) or 0
        -- Empirical-Bayes smoothing prevents 1/1 = 100% from outranking strong samples
        local smoothedRate = (hits + 10 * priorHitRate) / (checks + 10)
        local profitPerCheck = checks > 0 and (estProfit / checks) or 0
        local hasEnough = checks >= 10

        local rec = {
            hour = h,
            label = U.FormatHourShort(h),
            range = U.FormatHourRange(h),
            checks = checks,
            hits = hits,
            nears = nears,
            buys = buys,
            boughtQty = boughtQty,
            spent = spent,
            estProfit = estProfit,
            hitRate = hitRate,
            smoothedRate = smoothedRate,
            profitPerCheck = profitPerCheck,
            hasEnough = hasEnough,
            score = (metric == "profit") and estProfit or smoothedRate,
        }
        hours[h] = rec
    end

    -- Rank hours for Best Hour & Top 3 (prefer hours with checks >= 10 when using hitRate)
    local ranked = {}
    for h = 0, 23 do
        local r = hours[h]
        local include = false
        if metric == "profit" then
            include = (r.estProfit > 0 or r.buys > 0)
        else
            include = (r.checks > 0 or r.hits > 0 or r.buys > 0)
        end
        if include then
            ranked[#ranked + 1] = r
        end
    end

    table.sort(ranked, function(a, b)
        if metric == "profit" then
            if a.estProfit ~= b.estProfit then return a.estProfit > b.estProfit end
            if a.buys ~= b.buys then return a.buys > b.buys end
        else
            if a.hasEnough ~= b.hasEnough then return a.hasEnough end
            if a.smoothedRate ~= b.smoothedRate then return a.smoothedRate > b.smoothedRate end
            if a.hits ~= b.hits then return a.hits > b.hits end
            if a.estProfit ~= b.estProfit then return a.estProfit > b.estProfit end
        end
        return a.checks > b.checks
    end)

    local bestHour = ranked[1]
    local topHours = {}
    for i = 1, math.min(3, #ranked) do
        topHours[i] = ranked[i]
    end

    -- Rolling 2-hour window (wrapping 23 -> 0; prefer pairs where both hours have data)
    local bestWindow, bestWindowFallback = nil, nil
    for h = 0, 23 do
        local h1 = hours[h]
        local h2 = hours[(h + 1) % 24]
        local wc = h1.checks + h2.checks
        local wh = h1.hits + h2.hits
        local wp = h1.estProfit + h2.estProfit
        local wb = h1.buys + h2.buys
        local wScore
        local valid = false
        local bothSeen = false
        if metric == "profit" then
            wScore = wp
            valid = (wp > 0 or wb > 0)
            bothSeen = (h1.buys > 0 and h2.buys > 0)
        else
            wScore = (wh + 15 * priorHitRate) / (wc + 15)
            valid = (wc >= 10)
            bothSeen = (h1.checks >= 5 and h2.checks >= 5)
        end
        if valid then
            local cand = {
                startHour = h,
                endHour = (h + 2) % 24,
                label = U.FormatHourShort(h) .. "-" .. U.FormatHourShort((h + 2) % 24),
                checks = wc,
                hits = wh,
                buys = wb,
                estProfit = wp,
                hitRate = wc > 0 and (wh / wc) or 0,
                score = wScore,
            }
            if bothSeen and (not bestWindow or wScore > bestWindow.score) then
                bestWindow = cand
            end
            if not bestWindowFallback or wScore > bestWindowFallback.score then
                bestWindowFallback = cand
            end
        end
    end
    bestWindow = bestWindow or bestWindowFallback

    return {
        hours = hours,
        ranked = ranked,
        topHours = topHours,
        bestHour = bestHour,
        bestWindow = bestWindow,
        currentHour = U.LocalHour(),
        priorHitRate = priorHitRate,
        totalChecks = totalChecks,
        totalHits = totalHits,
        totalProfit = totalProfit,
        totalBuys = totalBuys,
        activeHours = activeHours,
        metric = metric,
    }
end
