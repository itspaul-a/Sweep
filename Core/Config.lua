local ADDON_NAME, ns = ...
ns.Config = ns.Config or {}
local C = ns.Config
local U = ns.Util

local DEFAULT_DB = {
    version = 1,
    modes = {
        autoScan = true,
        suggest = false,     -- auto-scan + auto-apply ROI-driven maxPct suggestions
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
        restorePopouts = false,
        showSMA = true,
        showExecMarkers = true,
        showBuyPopup = true,
        buyPopupPoint = "CENTER",
        buyPopupRelPoint = "CENTER",
        buyPopupX = 0,
        buyPopupY = 160,
        watchlistSort = "manual",
        minimapAngle = 220,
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
        goldReserve = 0,     -- never spend below this copper balance (0 = disabled)
        sessionSpendCap = 0, -- max copper to spend per session (0 = unlimited)
        adaptiveScan = true, -- prioritize active/hot items and back off on 0-supply items
        floorDriftPct = 25,  -- warn when recent market drifts >X% from manual Floor
        targetMinROI = 20,   -- desired net ROI % (after 5% AH cut) for Suggest mode
        suggestMinPct = 40,  -- lower bound for suggested maxPct
        suggestHardMaxPct = 85, -- upper safety cap for suggested maxPct
        suggestMinChecks = 50,  -- scans required before hit-rate nudges
        postDuration = 2,    -- 1=12h, 2=24h, 3=48h
        postUndercut = 0,    -- copper undercut when posting
        soundOnHit = true,
        soundOnBuy = true,
        muteOtherAudio = false, -- mute music/ambience/SFX/dialog while AH is open (keeps Master dings)
        alertVolume = 0.7,      -- Master volume while muting other audio (0.1 - 1.0)
    },
    watchlist = {},
    ledger = {},
    hourlyStats = {},   -- [0..23] = { checks, hits, nears, buys, boughtQty, spent, estProfit }
    dailyStats = {},    -- ["YYYY-MM-DD"] = { checks, hits, buys, boughtQty, spent, estProfit, posts }
    goldChars = {},     -- ["Realm-Name"] = last known copper
    dailyGold = {},     -- ["YYYY-MM-DD"] = { open, close, high, low, earned, spent }
    goldBaseline = nil, -- initial tracked account copper total
    priceCandles = {},  -- [itemID] = { m15 = {...}, d1 = {...} }
    sellStats = {},     -- [itemID] = { qty, total, posts, lastUnit, lastTs }
    buyStats = {},      -- [itemID] = { qty, total, buys, lastUnit, lastTs }
    knownItems = {},    -- [itemID] = { name = "...", icon = ..., ts = epoch }
    chartPopouts = {},  -- saved popout layouts when ui.restorePopouts is enabled
    maxLedger = 500,
    maxDailyDays = 365,
    maxCandles15m = 192, -- ~48h of 15-minute candles per watched item
    maxCandles1d = 90,   -- ~90 days of daily candles per watched item
    maxKnownItems = 1500,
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
    C.db = SweepDB
    C.char = SweepCharDB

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
    if type(C.db.priceCandles) ~= "table" then
        C.db.priceCandles = {}
    end
    if type(C.db.sellStats) ~= "table" then
        C.db.sellStats = {}
    end
    if type(C.db.buyStats) ~= "table" then
        C.db.buyStats = {}
    end
    if type(C.db.knownItems) ~= "table" then
        C.db.knownItems = {}
    end

    -- One-time backfill of per-item average sell/post & buy prices from existing ledger entries
    if not C.db.sellStatsBackfilled then
        C.db.sellStatsBackfilled = true
        for _, r in ipairs(C.db.ledger or {}) do
            if r.kind == "POST" and r.itemID and (r.qty or 0) > 0 and (r.unitPrice or 0) > 0 then
                C.RecordSellStat(r.itemID, r.qty, r.unitPrice, r.ts)
            end
        end
    end
    if not C.db.buyStatsBackfilled then
        C.db.buyStatsBackfilled = true
        for _, r in ipairs(C.db.ledger or {}) do
            if r.kind == "BUY" and r.itemID and (r.qty or 0) > 0 and (r.unitPrice or 0) > 0 then
                C.RecordBuyStat(r.itemID, r.qty, r.unitPrice, r.ts)
            end
        end
    end

    -- Seed knownItems from existing watchlist & ledger so autocomplete works immediately
    for _, e in ipairs(C.db.watchlist or {}) do
        if e.itemID and e.name then
            C.LearnKnownItem(e.itemID, e.name, e.icon)
        end
    end
    for _, r in ipairs(C.db.ledger or {}) do
        if r.itemID and r.name then
            C.LearnKnownItem(r.itemID, r.name, nil)
        end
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
        group = U.Trim(tostring(opts.group or "")),
        lastExtFloor = extFloor or 0,
        postFloorPct = tonumber(opts.postFloorPct) or 100,
    }

    table.insert(C.db.watchlist, entry)
    if not C.db.selectedItemID then
        C.db.selectedItemID = itemID
    end
    C.LearnKnownItem(entry.itemID, entry.name, entry.icon)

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

-- Conservative ROI-driven maxPct suggestion (never modifies entry automatically)
function C.ComputeSuggestedMaxPct(entry, runtimeState)
    if not entry or not C.db then return nil end
    local d = C.db.defaults or {}
    local targetMinROI = tonumber(d.targetMinROI) or 20
    local minPct = tonumber(d.suggestMinPct) or 40
    local hardMaxPct = tonumber(d.suggestHardMaxPct) or 85
    local minChecks = tonumber(d.suggestMinChecks) or 50

    local floor = C.ComputeFloor(entry, runtimeState)
    local avgSell, soldQty = C.GetAvgSellPrice(entry.itemID)
    local med4h = 0
    if C.GetPriceCandles then
        local series = C.GetPriceCandles(entry.itemID, "4H", 12)
        if series and #series.candles >= 3 then
            local closes = {}
            for _, c in ipairs(series.candles) do
                if c.c and c.c > 0 then closes[#closes + 1] = c.c end
            end
            if #closes >= 3 then
                table.sort(closes)
                med4h = closes[math.ceil(#closes / 2)]
            end
        end
    end

    local refPrice, refSource = 0, "none"
    if floor > 0 and med4h > 0 then
        if med4h < floor then
            refPrice, refSource = med4h, "4H med"
        else
            refPrice, refSource = floor, "Floor"
        end
    elseif floor > 0 then
        refPrice, refSource = floor, "Floor"
    elseif med4h > 0 then
        refPrice, refSource = med4h, "4H med"
    elseif avgSell > 0 and soldQty >= 5 then
        refPrice, refSource = avgSell, "Avg Sell"
    end

    -- Cap resale assumption by your actual posted average if you've sold >= 10 units below refPrice
    if refPrice > 0 and avgSell > 0 and soldQty >= 10 and avgSell < refPrice then
        refPrice, refSource = avgSell, "Avg Sell"
    end

    if refPrice <= 0 then
        return nil
    end

    local breakeven = math.floor(refPrice * 0.95)
    local roiRatio = math.max(0.01, targetMinROI / 100)
    local roiMaxPrice = math.floor(breakeven / (1 + roiRatio))
    local baseDenom = (floor > 0) and floor or refPrice
    local roiCeilingPct = math.floor((roiMaxPrice / baseDenom) * 100)
    local capPct = math.min(roiCeilingPct, hardMaxPct)

    local curPct = math.floor((tonumber(entry.maxPct) or d.maxPct or 75) + 0.5)
    -- Prefer per-tuning-window counters so nudges never ratchet on stale outcomes
    local checks = (runtimeState and (runtimeState.tuneChecks ~= nil and runtimeState.tuneChecks or runtimeState.checkCount)) or 0
    local hits = (runtimeState and (runtimeState.tuneHits ~= nil and runtimeState.tuneHits or runtimeState.hitCount)) or 0
    local buys = (runtimeState and (runtimeState.tuneBuys ~= nil and runtimeState.tuneBuys or runtimeState.buyCount)) or 0
    local losts = (runtimeState and (runtimeState.tuneLosts ~= nil and runtimeState.tuneLosts or runtimeState.lostCount)) or 0
    local totalChecks = (runtimeState and runtimeState.checkCount) or checks
    local hitRate = checks > 0 and (hits / checks) or 0
    local outcomes = buys + losts
    local lostRatio = outcomes > 0 and (losts / outcomes) or 0

    -- Safe cold-start: never jump above curPct before gathering minChecks scans
    local targetPct = math.min(curPct, capPct)
    local reason
    if checks < minChecks then
        if curPct > capPct then
            reason = string.format("capped to %d%% ROI", targetMinROI)
        else
            reason = string.format("gathering data (%d/%d)", checks, minChecks)
        end
    else
        reason = string.format("%d%% ROI target", targetMinROI)
        if hits == 0 then
            targetPct = math.min(capPct, curPct + 2)
            if targetPct > curPct then
                reason = "0 hits — nudge +2%"
            else
                reason = string.format("0 hits (at %d%% ROI cap)", targetMinROI)
            end
        elseif lostRatio >= 0.60 and outcomes >= 3 then
            targetPct = math.max(minPct, curPct - 2)
            reason = "high lost rate — tighten -2%"
        elseif hitRate >= 0.15 and lostRatio <= 0.20 and buys >= 2 then
            targetPct = math.max(minPct, curPct - 2)
            reason = "easy fills — tighten -2%"
        end
    end

    -- Safety clamp: never recommend above break-even/ROI ceiling
    local suggestedPct
    if capPct < minPct then
        suggestedPct = math.max(10, capPct)
    else
        suggestedPct = math.max(minPct, math.min(capPct, targetPct))
    end

    local suggestedMax = math.floor(baseDenom * (suggestedPct / 100))
    local estROI = suggestedMax > 0 and ((breakeven - suggestedMax) / suggestedMax) or 0
    local conf = (totalChecks >= 150 and med4h > 0) and "high"
        or ((totalChecks >= minChecks or med4h > 0) and "med" or "low")

    return {
        suggestedPct = suggestedPct,
        suggestedMax = suggestedMax,
        refPrice = refPrice,
        refSource = refSource,
        breakeven = breakeven,
        roiCeilingPct = roiCeilingPct,
        estROI = estROI,
        reason = reason,
        deltaPct = suggestedPct - curPct,
        confidence = conf,
        checks = checks,
    }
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

local function UpdateCandleRing(ring, bucketEpoch, price, totalQty, underMaxQty, cap)
    local last = ring[#ring]
    if last and last.t == bucketEpoch then
        if price > (last.h or price) then last.h = price end
        if price < (last.l or price) then last.l = price end
        last.c = price
        last.v = (last.v or 0) + 1
        last.q = totalQty or last.q or 0
        if (underMaxQty or 0) > (last.u or 0) then
            last.u = underMaxQty
        end
    elseif last and bucketEpoch < last.t then
        -- Out-of-order sample: ignore to keep series monotonic
        return
    else
        ring[#ring + 1] = {
            t = bucketEpoch,
            o = price,
            h = price,
            l = price,
            c = price,
            v = 1,
            q = totalQty or 0,
            u = underMaxQty or 0,
        }
        while #ring > cap do
            table.remove(ring, 1)
        end
    end
end

function C.RecordPriceSample(itemID, price, totalQty, underMaxQty, ts)
    if not C.db or not itemID then return end
    price = math.floor((tonumber(price) or 0) + 0.5)
    if price <= 0 then return end
    ts = math.floor(tonumber(ts) or U.Epoch())

    if type(C.db.priceCandles) ~= "table" then
        C.db.priceCandles = {}
    end
    local store = C.db.priceCandles[itemID]
    if type(store) ~= "table" then
        store = { m15 = {}, d1 = {} }
        C.db.priceCandles[itemID] = store
    end
    if type(store.m15) ~= "table" then store.m15 = {} end
    if type(store.d1) ~= "table" then store.d1 = {} end

    -- 15-minute base bucket (rolls up into 15M / 1H / 4H)
    local b15 = math.floor(ts / 900) * 900
    UpdateCandleRing(store.m15, b15, price, tonumber(totalQty) or 0, tonumber(underMaxQty) or 0, C.db.maxCandles15m or 192)

    -- Daily bucket (for 1D view spanning up to 90 days)
    local bd1 = math.floor(ts / 86400) * 86400
    UpdateCandleRing(store.d1, bd1, price, tonumber(totalQty) or 0, tonumber(underMaxQty) or 0, C.db.maxCandles1d or 90)
end

function C.ClearPriceCandles(itemID)
    if not C.db or type(C.db.priceCandles) ~= "table" then return end
    if itemID then
        C.db.priceCandles[itemID] = { m15 = {}, d1 = {} }
    else
        C.db.priceCandles = {}
    end
end

function C.RecordSellStat(itemID, qty, unitPrice, ts)
    if not C.db or not itemID then return end
    qty = math.floor((tonumber(qty) or 0) + 0.5)
    unitPrice = math.floor((tonumber(unitPrice) or 0) + 0.5)
    if qty <= 0 or unitPrice <= 0 then return end
    if type(C.db.sellStats) ~= "table" then
        C.db.sellStats = {}
    end
    local s = C.db.sellStats[itemID]
    if type(s) ~= "table" then
        s = { qty = 0, total = 0, posts = 0, lastUnit = 0, lastTs = 0 }
        C.db.sellStats[itemID] = s
    end
    s.qty = (s.qty or 0) + qty
    s.total = (s.total or 0) + (qty * unitPrice)
    s.posts = (s.posts or 0) + 1
    s.lastUnit = unitPrice
    s.lastTs = ts or U.Epoch()
end

function C.GetAvgSellPrice(itemID)
    if not C.db or not itemID or type(C.db.sellStats) ~= "table" then
        return 0, 0, 0, 0
    end
    local s = C.db.sellStats[itemID]
    if not s or (s.qty or 0) <= 0 then
        return 0, 0, 0, 0
    end
    local avg = math.floor((s.total or 0) / s.qty + 0.5)
    return avg, s.qty or 0, s.posts or 0, s.lastUnit or 0
end

function C.ClearSellStats(itemID)
    if not C.db or type(C.db.sellStats) ~= "table" then return end
    if itemID then
        C.db.sellStats[itemID] = nil
    else
        C.db.sellStats = {}
    end
end

function C.RecordBuyStat(itemID, qty, unitPrice, ts)
    if not C.db or not itemID then return end
    qty = math.floor((tonumber(qty) or 0) + 0.5)
    unitPrice = math.floor((tonumber(unitPrice) or 0) + 0.5)
    if qty <= 0 or unitPrice <= 0 then return end
    if type(C.db.buyStats) ~= "table" then
        C.db.buyStats = {}
    end
    local s = C.db.buyStats[itemID]
    if type(s) ~= "table" then
        s = { qty = 0, total = 0, buys = 0, lastUnit = 0, lastTs = 0 }
        C.db.buyStats[itemID] = s
    end
    s.qty = (s.qty or 0) + qty
    s.total = (s.total or 0) + (qty * unitPrice)
    s.buys = (s.buys or 0) + 1
    s.lastUnit = unitPrice
    s.lastTs = ts or U.Epoch()
end

function C.GetAvgBuyPrice(itemID)
    if not C.db or not itemID or type(C.db.buyStats) ~= "table" then
        return 0, 0, 0, 0
    end
    local s = C.db.buyStats[itemID]
    if not s or (s.qty or 0) <= 0 then
        return 0, 0, 0, 0
    end
    local avg = math.floor((s.total or 0) / s.qty + 0.5)
    return avg, s.qty or 0, s.buys or 0, s.lastUnit or 0
end

function C.ClearBuyStats(itemID)
    if not C.db or type(C.db.buyStats) ~= "table" then return end
    if itemID then
        C.db.buyStats[itemID] = nil
    else
        C.db.buyStats = {}
    end
end

function C.GetExecutionsForCandles(itemID, tf)
    local out = {}
    if not C.db or not itemID or type(C.db.ledger) ~= "table" then return out end
    local bucketSize = 900
    if tf == "1D" then
        bucketSize = 86400
    elseif tf == "4H" then
        bucketSize = 14400
    elseif tf == "1H" then
        bucketSize = 3600
    end
    for _, r in ipairs(C.db.ledger) do
        if r.itemID == itemID and r.ts then
            local key = math.floor(r.ts / bucketSize) * bucketSize
            local rec = out[key]
            if not rec then
                rec = { buys = 0, sells = 0 }
                out[key] = rec
            end
            if r.kind == "BUY" then
                rec.buys = rec.buys + 1
            elseif r.kind == "POST" then
                rec.sells = rec.sells + 1
            end
        end
    end
    return out
end

function C.SavePopoutLayouts(layouts)
    if not C.db then return end
    C.db.chartPopouts = layouts or {}
end

function C.GetPopoutLayouts()
    if not C.db or type(C.db.chartPopouts) ~= "table" then return {} end
    return C.db.chartPopouts
end

-- ============================================================================
-- Per-Item Profit Leaderboard & CSV Export Helpers
-- ============================================================================

function C.GetItemLeaderboard(sortBy)
    sortBy = sortBy or "profit" -- "profit" | "roi" | "qty" | "spread"
    if not C.db then return {} end

    local map = {}
    local function Ensure(id, name)
        local r = map[id]
        if not r then
            local entry = C.GetItemEntry(id)
            local known = C.db.knownItems and C.db.knownItems[id]
            r = {
                itemID = id,
                name = name or (entry and entry.name) or (known and known.name) or ("Item #" .. id),
                boughtQty = 0,
                soldQty = 0,
                spent = 0,
                estProfit = 0,
                buys = 0,
                posts = 0,
                avgBuy = 0,
                avgSell = 0,
                netSpread = 0,
                roi = 0,
            }
            map[id] = r
        elseif name and r.name:match("^Item #") then
            r.name = name
        end
        return r
    end

    for _, rec in ipairs(C.db.ledger or {}) do
        if rec.itemID then
            local r = Ensure(rec.itemID, rec.name)
            if rec.kind == "BUY" then
                r.boughtQty = r.boughtQty + (rec.qty or 0)
                r.spent = r.spent + (rec.totalPrice or 0)
                r.estProfit = r.estProfit + (rec.estProfit or 0)
                r.buys = r.buys + 1
            elseif rec.kind == "POST" then
                r.soldQty = r.soldQty + (rec.qty or 0)
                r.posts = r.posts + 1
            end
        end
    end

    for id in pairs(C.db.buyStats or {}) do Ensure(id) end
    for id in pairs(C.db.sellStats or {}) do Ensure(id) end

    local list = {}
    for id, r in pairs(map) do
        local bAvg, bQty = C.GetAvgBuyPrice(id)
        local sAvg, sQty = C.GetAvgSellPrice(id)
        r.avgBuy = bAvg
        r.avgSell = sAvg
        if bQty > r.boughtQty then r.boughtQty = bQty end
        if sQty > r.soldQty then r.soldQty = sQty end
        r.roi = r.spent > 0 and (r.estProfit / r.spent) or 0
        r.netSpread = (bAvg > 0 and sAvg > 0) and (math.floor(sAvg * 0.95 + 0.5) - bAvg) or 0
        if r.boughtQty > 0 or r.soldQty > 0 or r.buys > 0 or r.posts > 0 then
            list[#list + 1] = r
        end
    end

    table.sort(list, function(a, b)
        if sortBy == "roi" then
            if a.roi ~= b.roi then return a.roi > b.roi end
        elseif sortBy == "qty" then
            if a.boughtQty ~= b.boughtQty then return a.boughtQty > b.boughtQty end
        elseif sortBy == "spread" then
            if a.netSpread ~= b.netSpread then return a.netSpread > b.netSpread end
        else
            if a.estProfit ~= b.estProfit then return a.estProfit > b.estProfit end
        end
        return a.name:lower() < b.name:lower()
    end)

    return list
end

local function CsvEscape(s)
    s = tostring(s or "")
    if s:find("[\",%\n]") then
        return "\"" .. s:gsub("\"", "\"\"") .. "\""
    end
    return s
end

function C.ExportLedgerCSV()
    local lines = { "timestamp,date,kind,itemID,name,qty,unitPrice,totalPrice,floor,estProfit,tag" }
    for _, r in ipairs((C.db and C.db.ledger) or {}) do
        local ts = r.ts or 0
        lines[#lines + 1] = table.concat({
            tostring(ts),
            U.DateKey(ts),
            CsvEscape(r.kind),
            tostring(r.itemID or ""),
            CsvEscape(r.name),
            tostring(r.qty or 0),
            tostring(r.unitPrice or 0),
            tostring(r.totalPrice or 0),
            tostring(r.floor or 0),
            tostring(r.estProfit or 0),
            CsvEscape(r.tag),
        }, ",")
    end
    return table.concat(lines, "\n")
end

function C.ExportGoldCSV()
    local gp = C.GetGoldProgress(0)
    local lines = { "date,open,close,high,low,earned,spent,net" }
    for _, d in ipairs(gp.days or {}) do
        lines[#lines + 1] = table.concat({
            d.dateKey,
            tostring(d.open or 0),
            tostring(d.close or 0),
            tostring(d.high or 0),
            tostring(d.low or 0),
            tostring(d.earned or 0),
            tostring(d.spent or 0),
            tostring(d.net or 0),
        }, ",")
    end
    return table.concat(lines, "\n")
end

function C.ExportLeaderboardCSV()
    local list = C.GetItemLeaderboard("profit")
    local lines = { "itemID,name,boughtQty,soldQty,spent,estProfit,roiPct,avgBuy,avgSell,netSpread" }
    for _, r in ipairs(list) do
        lines[#lines + 1] = table.concat({
            tostring(r.itemID),
            CsvEscape(r.name),
            tostring(r.boughtQty),
            tostring(r.soldQty),
            tostring(r.spent),
            tostring(r.estProfit),
            string.format("%.1f", r.roi * 100),
            tostring(r.avgBuy),
            tostring(r.avgSell),
            tostring(r.netSpread),
        }, ",")
    end
    return table.concat(lines, "\n")
end

-- ============================================================================
-- Watchlist Groups, Sorting & Import/Export (Sweep + Auctionator formats)
-- ============================================================================

function C.GetGroups()
    local map = {}
    for _, e in ipairs((C.db and C.db.watchlist) or {}) do
        local g = U.Trim(tostring(e.group or ""))
        if g ~= "" then
            local rec = map[g]
            if not rec then
                rec = { name = g, on = 0, total = 0 }
                map[g] = rec
            end
            rec.total = rec.total + 1
            if e.enabled then rec.on = rec.on + 1 end
        end
    end
    local out = {}
    for _, rec in pairs(map) do out[#out + 1] = rec end
    table.sort(out, function(a, b) return a.name:lower() < b.name:lower() end)
    return out
end

function C.SetGroupEnabled(groupName, enabled)
    groupName = U.Trim(tostring(groupName or "")):lower()
    if groupName == "" or not C.db then return 0 end
    local changed = 0
    for _, e in ipairs(C.db.watchlist) do
        if U.Trim(tostring(e.group or "")):lower() == groupName then
            e.enabled = enabled and true or false
            changed = changed + 1
        end
    end
    return changed
end

function C.GetSortedWatchlistCopy(visibleList, sortMode, itemStates, computeMaxFn)
    local list = {}
    for i, e in ipairs(visibleList or {}) do list[i] = e end
    if not sortMode or sortMode == "manual" then
        return list
    end
    table.sort(list, function(a, b)
        if sortMode == "name" then
            return (a.name or ""):lower() < (b.name or ""):lower()
        elseif sortMode == "hit" then
            local sa = itemStates and itemStates[a.itemID]
            local sb = itemStates and itemStates[b.itemID]
            local ta = (sa and sa.lastHitAt) or 0
            local tb = (sb and sb.lastHitAt) or 0
            if ta ~= tb then return ta > tb end
            return (a.name or ""):lower() < (b.name or ""):lower()
        elseif sortMode == "discount" then
            local sa = itemStates and itemStates[a.itemID]
            local sb = itemStates and itemStates[b.itemID]
            local ma = computeMaxFn and computeMaxFn(a, sa) or 0
            local mb = computeMaxFn and computeMaxFn(b, sb) or 0
            local da = (sa and sa.lastLow and sa.lastLow > 0 and ma > 0) and ((sa.lastLow - ma) / ma) or 999
            local db = (sb and sb.lastLow and sb.lastLow > 0 and mb > 0) and ((sb.lastLow - mb) / mb) or 999
            if da ~= db then return da < db end
            return (a.name or ""):lower() < (b.name or ""):lower()
        end
        return false
    end)
    return list
end

local function CleanPipe(s)
    return (tostring(s or ""):gsub("[|\n\r]", " "))
end

function C.ExportWatchlist()
    local lines = { "SWEEP1" }
    for _, e in ipairs((C.db and C.db.watchlist) or {}) do
        lines[#lines + 1] = table.concat({
            tostring(e.itemID),
            CleanPipe(e.name),
            e.enabled and "1" or "0",
            tostring(e.maxPct or C.db.defaults.maxPct),
            tostring(e.manualFloor or 0),
            tostring(e.maxPriceOverride or 0),
            tostring(e.targetQty or C.db.defaults.targetQty),
            tostring(e.minQty or C.db.defaults.minQty),
            tostring(e.maxBuyQty or C.db.defaults.maxBuyQty),
            CleanPipe(e.tag),
            tostring(e.postFloorPct or 100),
            CleanPipe(e.group),
        }, "|")
    end
    return table.concat(lines, "\n")
end

function C.ImportWatchlist(rawStr)
    if not C.db then C.Init() end
    rawStr = U.Trim(tostring(rawStr or ""))
    if rawStr == "" then return 0, 0 end

    local added, skipped = 0, 0

    -- Auctionator shopping list import: ListName^"Item 1";;...^"Item 2";;...
    if rawStr:find("%^") and not rawStr:match("^SWEEP1") then
        local first = true
        for part in rawStr:gmatch("[^%^]+") do
            if first then
                first = false -- skip list name
            else
                local term = part:match("^\"([^\"]+)\"") or part:match("^([^;]+)")
                term = U.Trim(term or "")
                if term ~= "" then
                    local _, status = C.AddItem(term, {}, true)
                    if status == "added" then added = added + 1 else skipped = skipped + 1 end
                end
            end
        end
        return added, skipped
    end

    -- Sweep1 pipe-delimited format OR plain newline/comma-separated items
    for line in rawStr:gmatch("[^\r\n]+") do
        local t = U.Trim(line)
        if t ~= "" and t ~= "SWEEP1" then
            if t:find("|", 1, true) then
                local f = {}
                local pos = 1
                while true do
                    local sep = t:find("|", pos, true)
                    if not sep then
                        f[#f + 1] = t:sub(pos)
                        break
                    end
                    f[#f + 1] = t:sub(pos, sep - 1)
                    pos = sep + 1
                end
                local id = tonumber(f[1])
                if id and id > 0 then
                    local _, status = C.AddItem(id, {
                        name = (f[2] and f[2] ~= "") and f[2] or nil,
                        enabled = (f[3] ~= "0"),
                        maxPct = tonumber(f[4]),
                        manualFloor = tonumber(f[5]),
                        maxPriceOverride = tonumber(f[6]),
                        targetQty = tonumber(f[7]),
                        minQty = tonumber(f[8]),
                        maxBuyQty = tonumber(f[9]),
                        tag = f[10] or "",
                        postFloorPct = tonumber(f[11]),
                        group = f[12] or "",
                    }, true)
                    if status == "added" then added = added + 1 else skipped = skipped + 1 end
                else
                    skipped = skipped + 1
                end
            else
                for token in t:gmatch("[^,]+") do
                    local clean = U.Trim(token)
                    if clean ~= "" then
                        local _, status = C.AddItem(clean, {}, true)
                        if status == "added" then added = added + 1 else skipped = skipped + 1 end
                    end
                end
            end
        end
    end

    return added, skipped
end

function C.GetPriceCandles(itemID, tf, maxCount)
    tf = tf or "15M"
    maxCount = maxCount or 32
    local store = (C.db and C.db.priceCandles and itemID and C.db.priceCandles[itemID]) or nil
    if not store then
        return { candles = {}, minL = 0, maxH = 0, changeAbs = 0, changePct = 0, avgClose = 0, buyZoneCount = 0, last = nil, tf = tf }
    end

    local source
    local bucketSize = 900
    if tf == "1D" then
        source = store.d1 or {}
        bucketSize = 86400
    elseif tf == "4H" then
        source = store.m15 or {}
        bucketSize = 14400
    elseif tf == "1H" then
        source = store.m15 or {}
        bucketSize = 3600
    else
        source = store.m15 or {}
        bucketSize = 900
    end

    local candles = {}
    if tf == "15M" or tf == "1D" then
        for _, c in ipairs(source) do
            candles[#candles + 1] = {
                t = c.t, o = c.o, h = c.h, l = c.l, c = c.c,
                v = c.v or 0, q = c.q or 0, u = c.u or 0,
            }
        end
    else
        -- Roll up 15m base candles into 1H or 4H OHLC bars
        local cur = nil
        for _, c in ipairs(source) do
            local key = math.floor(c.t / bucketSize) * bucketSize
            if not cur or cur.t ~= key then
                cur = {
                    t = key, o = c.o, h = c.h, l = c.l, c = c.c,
                    v = c.v or 0, q = c.q or 0, u = c.u or 0,
                }
                candles[#candles + 1] = cur
            else
                if c.h > cur.h then cur.h = c.h end
                if c.l < cur.l then cur.l = c.l end
                cur.c = c.c
                cur.v = cur.v + (c.v or 0)
                cur.q = c.q or cur.q
                if (c.u or 0) > cur.u then cur.u = c.u end
            end
        end
    end

    -- Slice to the most recent maxCount candles
    if #candles > maxCount then
        local trimmed = {}
        local startIdx = #candles - maxCount + 1
        for i = startIdx, #candles do
            trimmed[#trimmed + 1] = candles[i]
        end
        candles = trimmed
    end

    local minL, maxH, sumClose, buyZoneCount = nil, nil, 0, 0
    for _, c in ipairs(candles) do
        if minL == nil or c.l < minL then minL = c.l end
        if maxH == nil or c.h > maxH then maxH = c.h end
        sumClose = sumClose + c.c
        if (c.u or 0) > 0 then buyZoneCount = buyZoneCount + 1 end
    end

    local first = candles[1]
    local last = candles[#candles]
    local changeAbs = (first and last) and (last.c - first.o) or 0
    local changePct = (first and first.o and first.o > 0 and last) and ((last.c - first.o) / first.o) or 0
    local avgClose = (#candles > 0) and math.floor(sumClose / #candles + 0.5) or 0

    return {
        candles = candles,
        minL = minL or 0,
        maxH = maxH or 0,
        changeAbs = changeAbs,
        changePct = changePct,
        avgClose = avgClose,
        buyZoneCount = buyZoneCount,
        first = first,
        last = last,
        tf = tf,
    }
end

-- ============================================================================
-- Known-item autocomplete index (watchlist + ledger + bags + AH browse results)
-- ============================================================================

local knownItemCount = nil

function C.LearnKnownItem(itemID, name, icon)
    if not C.db or not itemID then return false end
    itemID = tonumber(itemID)
    if not itemID or itemID <= 0 then return false end
    name = U.Trim(tostring(name or ""))
    if name == "" or name:match("^Item #%d+$") then
        return false
    end

    if type(C.db.knownItems) ~= "table" then
        C.db.knownItems = {}
        knownItemCount = 0
    end

    local existing = C.db.knownItems[itemID]
    local now = U.Epoch()
    if existing then
        local changed = false
        if existing.name ~= name then
            existing.name = name
            changed = true
        end
        if icon and existing.icon ~= icon then
            existing.icon = icon
            changed = true
        end
        existing.ts = now
        return changed
    end

    if knownItemCount == nil then
        knownItemCount = 0
        for _ in pairs(C.db.knownItems) do
            knownItemCount = knownItemCount + 1
        end
    end

    local cap = C.db.maxKnownItems or 1500
    if knownItemCount >= cap then
        -- Evict oldest non-watchlisted entry
        local oldestID, oldestTs = nil, math.huge
        for id, rec in pairs(C.db.knownItems) do
            if not C.GetItemEntry(id) and (rec.ts or 0) < oldestTs then
                oldestID = id
                oldestTs = rec.ts or 0
            end
        end
        if oldestID then
            C.db.knownItems[oldestID] = nil
            knownItemCount = knownItemCount - 1
        end
    end

    C.db.knownItems[itemID] = {
        name = name,
        icon = icon,
        ts = now,
    }
    knownItemCount = knownItemCount + 1
    return true
end

function C.HarvestBagKnownItems()
    local getNumSlots = (C_Container and C_Container.GetContainerNumSlots) or GetContainerNumSlots
    local getItemInfo = (C_Container and C_Container.GetContainerItemInfo) or nil
    if not getNumSlots then return {} end

    local inBags = {}
    for bag = 0, 4 do
        local numSlots = getNumSlots(bag) or 0
        for slot = 1, numSlots do
            local itemID
            if getItemInfo then
                local info = getItemInfo(bag, slot)
                itemID = info and info.itemID
            elseif GetContainerItemInfo then
                local _, _, _, _, _, _, _, _, _, id = GetContainerItemInfo(bag, slot)
                itemID = id
            end
            if itemID then
                inBags[itemID] = true
                local meta = U.GetItemInfoSafe(itemID)
                if meta and meta.name then
                    C.LearnKnownItem(itemID, meta.name, meta.texture)
                end
            end
        end
    end
    return inBags
end

function C.SearchKnownItems(query, limit)
    limit = limit or 8
    query = U.Trim(tostring(query or "")):lower()
    if query == "" or not C.db then
        return {}
    end

    local inBags = C.HarvestBagKnownItems()
    local isNumeric = query:match("^%d+$") ~= nil
    local escapedQuery = query:gsub("([%(%)%.%%%+%-%*%?%[%]%^%$])", "%%%1")
    local matches = {}

    local function ScoreItem(id, name, icon)
        local lower = name:lower()
        local score = 0
        local matchStart = nil
        if lower == query then
            score = 100
            matchStart = 1
        elseif lower:sub(1, #query) == query then
            score = 80
            matchStart = 1
        else
            local ws = lower:find("%f[%w]" .. escapedQuery, 1)
            if ws then
                score = 60
                matchStart = ws
            else
                local sub = lower:find(query, 1, true)
                if sub then
                    score = 40
                    matchStart = sub
                elseif isNumeric and tostring(id):find(query, 1, true) == 1 then
                    score = 50
                end
            end
        end
        if score > 0 then
            matches[#matches + 1] = {
                itemID = id,
                name = name,
                icon = icon,
                score = score,
                matchStart = matchStart,
                matchLen = matchStart and #query or 0,
                inWatchlist = C.GetItemEntry(id) ~= nil,
                inBag = inBags[id] == true,
            }
        end
    end

    local seen = {}
    for id, rec in pairs(C.db.knownItems or {}) do
        if rec and rec.name then
            seen[id] = true
            ScoreItem(id, rec.name, rec.icon)
        end
    end
    for _, e in ipairs(C.db.watchlist or {}) do
        if e.itemID and e.name and not seen[e.itemID] then
            seen[e.itemID] = true
            ScoreItem(e.itemID, e.name, e.icon)
        end
    end

    table.sort(matches, function(a, b)
        if a.score ~= b.score then return a.score > b.score end
        if #a.name ~= #b.name then return #a.name < #b.name end
        return a.name:lower() < b.name:lower()
    end)

    if #matches > limit then
        local out = {}
        for i = 1, limit do out[i] = matches[i] end
        return out
    end
    return matches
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
