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
    maxLedger = 500,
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
