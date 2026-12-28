local ADDON_NAME, ns = ...
ns.Engine = ns.Engine or {}
local E = ns.Engine
local U = ns.Util
local C = ns.Config

local HISTORY_MAX = 36
local FEED_MAX = 60

-- Engine states
E.STATE_IDLE          = "IDLE"
E.STATE_SCANNING      = "SCANNING"
E.STATE_HIT_READY     = "HIT_READY"
E.STATE_GETTING_PRICE = "GETTING_PRICE"
E.STATE_CONFIRM_READY = "CONFIRM_READY"
E.STATE_BUYING        = "BUYING"

E.state = E.STATE_IDLE
E.ahOpen = false
E.throttleReady = true
E.pending = nil          -- { itemID, name, qty, unitPrice, avgPrice, totalPrice, maxUnitPrice, floor, tag, isSkipScan, confirmedUnit, confirmedTotal, priceIncreased }
E.lastTimedOutPending = nil -- { pending, at } briefly retained in case a lagged purchase still succeeds
E.pendingPost = nil      -- { itemID, name, qty, unitPrice, totalPrice, floor, tag, sentAt, needsConfirm }
E.pendingBrowseQuery = nil
E.deferAutoScanUntil = 0
E.browseListeners = {}
E.ownedAuctions = {}
E.ownedByItem = {}
E.ownedScannedAt = nil
E.bagsDirty = true
E.bagPostCache = nil
E.mailboxInRange = false
E.lockItemID = nil
E.lockAttempts = 0
E.scanIndex = 0
E.activeItemID = nil
E.lastScanSentAt = 0
E.stateEnteredAt = 0
E.searchStartedAt = nil
E.priceStartedAt = nil
E.buyStartedAt = nil
E.searchItemID = nil
E.statusText = "Open the Auction House to start scanning."

E.session = {
    startedAt = 0,
    checks = 0,
    hits = 0,
    nears = 0,
    closes = 0,
    losts = 0,
    boughtQty = 0,
    spent = 0,
    estProfit = 0,
    searchMs = 0,
    priceMs = 0,
    buyMs = 0,
    searchCount = 0,
    priceCount = 0,
    buyCount = 0,
}

E.itemStates = {}   -- [itemID] = runtime stats & history ring buffer
E.feed = {}         -- newest first: { ts, kind, text }
E.listeners = {}    -- callbacks invoked on UI-relevant updates
E.dirty = true

local function FireUpdate()
    E.dirty = true
    for _, cb in ipairs(E.listeners) do
        cb()
    end
end

function E.Subscribe(cb)
    if type(cb) == "function" then
        table.insert(E.listeners, cb)
    end
end

function E.Notify()
    E.bagsDirty = true
    FireUpdate()
end

function E.MarkBagsDirty()
    E.bagsDirty = true
    if C.db and C.db.modes and C.db.modes.post then
        E.dirty = true
    end
end

function E.GetItemState(itemID)
    local st = E.itemStates[itemID]
    if not st then
        st = {
            itemID = itemID,
            lastLow = 0,
            lastCheckAt = nil,
            lastStatus = nil,   -- "HIT" | "NEAR" | "CLOSE" | "LOST" | "GONE" | "BUY" | "NONE"
            lastStatusAt = nil,
            lastHitAt = nil,
            lastNearAt = nil,
            lastCloseAt = nil,
            lastBuyAt = nil,
            lastLostAt = nil,
            underMaxQty = 0,
            within5Qty = 0,
            within10Qty = 0,
            totalQty = 0,
            observedFloor = 0,
            lastResults = nil,
            emptyStreak = 0,
            skipCycles = 0,
            hitCount = 0,
            checkCount = 0,
            buyCount = 0,
            lostCount = 0,
            tuneChecks = 0,
            tuneHits = 0,
            tuneBuys = 0,
            tuneLosts = 0,
            lastAutoTuneAt = 0,
            history = {},       -- array of { kind = "none"|"hit"|"near"|"close", cap = bool, height = 0..1 }
        }
        E.itemStates[itemID] = st
    end
    return st
end

local function PushHistory(st, kind, cap, height)
    table.insert(st.history, {
        kind = kind or "none",
        cap = cap and true or false,
        height = height or 0.55,
    })
    while #st.history > HISTORY_MAX do
        table.remove(st.history, 1)
    end
end

local function MarkLastBarCap(st, kind)
    if #st.history > 0 then
        st.history[#st.history].cap = true
        if kind then
            st.history[#st.history].capKind = kind
        end
    else
        PushHistory(st, "none", true, 0.55)
    end
end

function E.AddFeed(kind, text)
    table.insert(E.feed, 1, {
        ts = U.Now(),
        kind = kind,
        text = text,
    })
    while #E.feed > FEED_MAX do
        table.remove(E.feed)
    end
end

function E.ClearFeed()
    E.feed = {}
    FireUpdate()
end

local function SetState(newState, statusText)
    E.state = newState
    E.stateEnteredAt = U.Now()
    if statusText then
        E.statusText = statusText
    end
end

local function RollAvg(cur, count, sample)
    count = count + 1
    if count <= 1 or cur == 0 then
        return sample, count
    end
    -- Weighted moving average favoring responsiveness
    local alpha = math.max(0.2, 1 / math.min(count, 8))
    return cur * (1 - alpha) + sample * alpha, count
end

local function PlayFeedbackSound(kind)
    if not C.db or not PlaySound then return end
    local sk = SOUNDKIT
    if kind == "hit" and C.db.defaults.soundOnHit then
        pcall(PlaySound, (sk and sk.READY_CHECK) or 8960, "Master")
    elseif kind == "ready" and C.db.defaults.soundOnHit then
        pcall(PlaySound, (sk and sk.TELL_MESSAGE) or 3081, "Master")
    elseif kind == "buy" and C.db.defaults.soundOnBuy then
        pcall(PlaySound, (sk and sk.LOOT_WINDOW_COIN_SOUND) or 120, "Master")
    end
end

local function BuildPriceSorts()
    if Enum and Enum.AuctionHouseSortOrder and Enum.AuctionHouseSortOrder.Price ~= nil then
        return { { sortOrder = Enum.AuctionHouseSortOrder.Price, reverseSort = false } }
    end
    return {}
end

local function BuildItemKey(itemID)
    if C_AuctionHouse and C_AuctionHouse.MakeItemKey then
        local key = C_AuctionHouse.MakeItemKey(itemID)
        if key then
            key.itemLevel = 0
            return key
        end
    end
    return { itemID = itemID, itemLevel = 0, itemSuffix = 0, battlePetSpeciesID = 0 }
end

local function GetEnabledItems()
    local list = {}
    if not C.db then return list end
    for _, entry in ipairs(C.db.watchlist) do
        if entry.enabled then
            list[#list + 1] = entry
        end
    end
    return list
end

function E.GetDisplayItemID()
    if E.pending and E.pending.itemID then return E.pending.itemID end
    if E.lockItemID then return E.lockItemID end
    if C.db and C.db.selectedItemID then
        local entry = C.GetItemEntry(C.db.selectedItemID)
        if entry then return entry.itemID end
    end
    if E.activeItemID then return E.activeItemID end
    if C.db and C.db.watchlist[1] then return C.db.watchlist[1].itemID end
    return nil
end

function E.SelectItem(itemID)
    if not C.db then return end
    C.db.selectedItemID = itemID
    FireUpdate()
end

function E.ResetSession()
    E.session = {
        startedAt = U.Now(),
        checks = 0,
        hits = 0,
        nears = 0,
        closes = 0,
        losts = 0,
        boughtQty = 0,
        spent = 0,
        estProfit = 0,
        searchMs = 0,
        priceMs = 0,
        buyMs = 0,
        searchCount = 0,
        priceCount = 0,
        buyCount = 0,
    }
    FireUpdate()
end

function E.Init()
    E.session.startedAt = U.Now()
    if C_AuctionHouse and C_AuctionHouse.IsThrottledMessageSystemReady then
        E.throttleReady = C_AuctionHouse.IsThrottledMessageSystemReady() and true or false
    end
    -- Crash recovery: restore audio CVars if a previous session exited while muted
    if C.db and type(C.db.savedAudioCVars) == "table" and next(C.db.savedAudioCVars) ~= nil then
        E.SetMuteOtherAudio(false)
    end
end

local AUDIO_CVARS = {
    "Sound_MasterVolume",
    "Sound_SFXVolume",
    "Sound_MusicVolume",
    "Sound_AmbienceVolume",
    "Sound_DialogVolume",
    "Sound_EnableAmbience",
    "Sound_EnableMusic",
    "Sound_EnablePetSounds",
    "Sound_EnableSoundWhenGameIsInBG",
    "Sound_EnableAllSound",
    "Sound_EnableSFX",
}

E.audioMuted = false

function E.SetMuteOtherAudio(enable)
    if not SetCVar or not GetCVar or not C.db then return false end
    if enable then
        if E.audioMuted then return true end
        local cache = {}
        for _, name in ipairs(AUDIO_CVARS) do
            local ok, val = pcall(GetCVar, name)
            if ok and val ~= nil then
                cache[name] = val
            end
        end
        C.db.savedAudioCVars = cache
        E.audioMuted = true

        -- Mute all background game audio while keeping Master channel alive for Sweep dings
        pcall(SetCVar, "Sound_EnableAmbience", 0)
        pcall(SetCVar, "Sound_AmbienceVolume", 0)
        pcall(SetCVar, "Sound_EnableMusic", 0)
        pcall(SetCVar, "Sound_MusicVolume", 0)
        pcall(SetCVar, "Sound_DialogVolume", 0)
        pcall(SetCVar, "Sound_EnablePetSounds", 0)
        pcall(SetCVar, "Sound_EnableSFX", 0)
        pcall(SetCVar, "Sound_SFXVolume", 0)

        pcall(SetCVar, "Sound_EnableAllSound", 1)
        pcall(SetCVar, "Sound_EnableSoundWhenGameIsInBG", 1)
        local vol = tonumber(C.db.defaults and C.db.defaults.alertVolume) or 0.7
        vol = math.max(0.1, math.min(1.0, vol))
        pcall(SetCVar, "Sound_MasterVolume", vol)
        return true
    else
        local cache = C.db.savedAudioCVars
        if type(cache) == "table" then
            for name, val in pairs(cache) do
                pcall(SetCVar, name, val)
            end
        end
        C.db.savedAudioCVars = nil
        E.audioMuted = false
        return true
    end
end

function E.OnAuctionHouseShow()
    E.ahOpen = true
    E.bagsDirty = true
    if C.db and C.db.defaults and C.db.defaults.muteOtherAudio then
        E.SetMuteOtherAudio(true)
    end
    if C_AuctionHouse and C_AuctionHouse.IsThrottledMessageSystemReady then
        E.throttleReady = C_AuctionHouse.IsThrottledMessageSystemReady() and true or false
    else
        E.throttleReady = true
    end
    if E.session.startedAt == 0 then
        E.session.startedAt = U.Now()
    end
    SetState(E.STATE_IDLE, C.db.modes.autoScan and "Auction House open — starting scan..." or "Auction House open — AUTO-SCAN paused.")
    FireUpdate()
end

function E.OnAuctionHouseClosed()
    if E.state == E.STATE_GETTING_PRICE or E.state == E.STATE_CONFIRM_READY then
        if C_AuctionHouse and C_AuctionHouse.CancelCommoditiesPurchase then
            pcall(C_AuctionHouse.CancelCommoditiesPurchase)
        end
    end
    E.ahOpen = false
    E.pending = nil
    E.lastTimedOutPending = nil
    E.pendingPost = nil
    E.searchItemID = nil
    E.searchStartedAt = nil
    E.priceStartedAt = nil
    E.buyStartedAt = nil
    E.lockItemID = nil
    E.lockAttempts = 0
    if E.audioMuted then
        E.SetMuteOtherAudio(false)
    end
    SetState(E.STATE_IDLE, "Auction House closed.")
    FireUpdate()
end

-- Soft-interact mailbox detection & tracking helper (WoW Forever 16001)
local function IsMailboxName(name)
    if type(issecretvalue) == "function" and issecretvalue(name) then
        return false
    end
    if type(name) ~= "string" or name == "" then
        return false
    end
    local lower = name:lower()
    if lower:find("mailbox", 1, true) then
        return true
    end
    if type(MINIMAP_TRACKING_MAILBOX) == "string" and MINIMAP_TRACKING_MAILBOX ~= "" then
        if lower:find(MINIMAP_TRACKING_MAILBOX:lower(), 1, true) then
            return true
        end
    end
    return false
end

function E.RefreshSoftInteractState()
    local inRange = false
    if UnitName then
        local ok, name = pcall(UnitName, "softinteract")
        if ok and IsMailboxName(name) then
            inRange = true
        end
    end
    local changed = (inRange ~= E.mailboxInRange)
    E.mailboxInRange = inRange
    return changed
end

function E.OnSoftInteractChanged()
    if E.RefreshSoftInteractState() then
        FireUpdate()
    end
end

function E.EnableMailboxTracking()
    local tracked = false
    local softOk = false
    local inCombat = (InCombatLockdown and InCombatLockdown()) and true or false

    -- Turn on Minimap Mailbox tracking so the nearest mailbox lights up
    if C_Minimap and C_Minimap.GetNumTrackingTypes and C_Minimap.GetTrackingInfo and C_Minimap.SetTracking then
        local okCount, num = pcall(C_Minimap.GetNumTrackingTypes)
        if okCount and type(num) == "number" then
            for i = 1, num do
                local okInfo, info = pcall(C_Minimap.GetTrackingInfo, i)
                if okInfo and type(info) == "table" and IsMailboxName(info.name) then
                    if not info.active then
                        pcall(C_Minimap.SetTracking, i, true)
                    end
                    tracked = true
                    break
                end
            end
        end
    end

    -- Enable Soft-Target Interact for game objects so Interact Key opens the mailbox
    if not inCombat and SetCVar then
        local ok1 = pcall(SetCVar, "SoftTargetInteract", 3)
        pcall(SetCVar, "SoftTargetInteractArc", 2)
        pcall(SetCVar, "SoftTargetIconGameObject", 1)
        pcall(SetCVar, "SoftTargetIconInteract", 1)
        if GetCVar then
            local curRange = tonumber((select(2, pcall(GetCVar, "SoftTargetInteractRange")))) or 0
            if curRange < 30 then
                pcall(SetCVar, "SoftTargetInteractRange", 30)
            end
        end
        softOk = ok1 and true or false
    end

    return tracked, softOk, inCombat
end

function E.MailHelperClick()
    local _, _, inCombat = E.EnableMailboxTracking()
    E.RefreshSoftInteractState()
    local interactKey = U.GetKeybindLabel("INTERACTTARGET")

    local msg
    if inCombat then
        msg = "Leave combat to enable mailbox soft-interact."
    elseif E.mailboxInRange and interactKey then
        msg = "Mailbox in range — press [" .. interactKey .. "] to open."
    elseif E.mailboxInRange then
        msg = "Mailbox in range! Bind Interact With Target in Options > Keybindings."
    elseif interactKey then
        msg = "Mailbox tracking + soft-interact ON — face a mailbox and press [" .. interactKey .. "]."
    else
        msg = "Mailbox tracking + soft-interact ON. Bind Interact With Target in Options > Keybindings."
    end

    E.statusText = msg
    U.Print(msg)
    FireUpdate()
end

function E.SubscribeBrowse(cb)
    if type(cb) == "function" then
        table.insert(E.browseListeners, cb)
    end
end

local function FireBrowseUpdate()
    for _, cb in ipairs(E.browseListeners) do
        cb()
    end
end

function E.QueueBrowseSearch(query)
    if not E.ahOpen or not C_AuctionHouse or not C_AuctionHouse.SendBrowseQuery then
        return false
    end
    query = U.Trim(tostring(query or ""))
    if #query < 2 or query:match("^%d+$") or query:find("item:%d+") then
        return false
    end
    E.pendingBrowseQuery = query
    -- Give the user's autocomplete query priority over background auto-scan briefly
    E.deferAutoScanUntil = U.Now() + 1.25
    return true
end

local function HarvestBrowseList(list)
    if type(list) ~= "table" or not C_AuctionHouse then return 0 end
    local learned = 0
    for _, r in ipairs(list) do
        local key = r and r.itemKey
        local id = key and key.itemID
        if id and id > 0 then
            local name, icon
            if C_AuctionHouse.GetItemKeyInfo then
                local ok, info = pcall(C_AuctionHouse.GetItemKeyInfo, key)
                if ok and type(info) == "table" and info.itemName and info.itemName ~= "" then
                    name = info.itemName
                    icon = info.iconFileID
                end
            end
            if not name then
                local meta = U.GetItemInfoSafe(id)
                if meta then
                    name = meta.name
                    icon = meta.texture
                end
            end
            if name and C.LearnKnownItem(id, name, icon) then
                learned = learned + 1
            end
        end
    end
    return learned
end

function E.OnBrowseResultsUpdated()
    if not C_AuctionHouse or not C_AuctionHouse.GetBrowseResults then return end
    local ok, list = pcall(C_AuctionHouse.GetBrowseResults)
    if ok and HarvestBrowseList(list) > 0 then
        FireBrowseUpdate()
    else
        FireBrowseUpdate()
    end
end

function E.OnBrowseResultsAdded(added)
    if HarvestBrowseList(added) > 0 then
        FireBrowseUpdate()
    end
end

function E.OnThrottleUpdate()
    if C_AuctionHouse and C_AuctionHouse.IsThrottledMessageSystemReady then
        E.throttleReady = C_AuctionHouse.IsThrottledMessageSystemReady() and true or false
    else
        E.throttleReady = true
    end
end

function E.ApplySuggestionToItem(entry, st, force)
    if not entry or not entry.enabled then return false end
    -- Never overwrite an explicit Fixed Max price override
    if entry.maxPriceOverride and entry.maxPriceOverride > 0 then return false end
    st = st or E.GetItemState(entry.itemID)
    local now = U.Now()
    if not force and st.lastAutoTuneAt and (now - st.lastAutoTuneAt) < 60 then
        return false
    end
    local sug = C.ComputeSuggestedMaxPct(entry, st)
    if not sug then return false end
    local curPct = math.floor((tonumber(entry.maxPct) or C.db.defaults.maxPct or 75) + 0.5)
    st.lastAutoTuneAt = now
    if sug.suggestedPct ~= curPct then
        entry.maxPct = sug.suggestedPct
        -- Reset tuning window so the next nudge requires fresh scans/outcomes
        st.tuneChecks = 0
        st.tuneHits = 0
        st.tuneBuys = 0
        st.tuneLosts = 0
        E.AddFeed("TUNE", string.format("%s maxPct %d%% -> %d%% (%s)",
            entry.name, curPct, sug.suggestedPct, sug.reason))
        return true
    end
    return false
end

function E.RunSuggestPass(force)
    local changed = 0
    for _, entry in ipairs((C.db and C.db.watchlist) or {}) do
        if entry.enabled and E.ApplySuggestionToItem(entry, E.GetItemState(entry.itemID), force) then
            changed = changed + 1
        end
    end
    if changed > 0 then
        FireUpdate()
    end
    return changed
end

function E.SetMode(modeKey, value)
    if not C.db then return end
    value = value and true or false
    C.db.modes[modeKey] = value
    if modeKey == "suggest" then
        if value then
            -- Suggest mode also turns on auto-scan and runs an immediate tune pass
            C.db.modes.autoScan = true
            local n = E.RunSuggestPass(true)
            E.statusText = n > 0
                and string.format("SUGGEST ON — auto-scanning & tuned %d item%s.", n, n == 1 and "" or "s")
                or "SUGGEST ON — auto-scanning & tuning maxPct."
        else
            E.statusText = "SUGGEST paused."
        end
    elseif modeKey == "lockOn" and not value then
        E.lockItemID = nil
        E.lockAttempts = 0
    elseif modeKey == "post" and value then
        E.bagsDirty = true
    elseif modeKey == "autoScan" and value and E.ahOpen and E.state == E.STATE_IDLE then
        E.statusText = "Auto-scanning watchlist..."
    elseif modeKey == "autoScan" and not value then
        C.db.modes.suggest = false
        if E.state == E.STATE_IDLE then
            E.statusText = "AUTO-SCAN paused."
        end
    end
    FireUpdate()
end

function E.ToggleMode(modeKey)
    if not C.db then return end
    E.SetMode(modeKey, not C.db.modes[modeKey])
end

function E.Release()
    if E.state == E.STATE_GETTING_PRICE or E.state == E.STATE_CONFIRM_READY then
        if C_AuctionHouse and C_AuctionHouse.CancelCommoditiesPurchase then
            pcall(C_AuctionHouse.CancelCommoditiesPurchase)
        end
    end
    local prevName = E.pending and E.pending.name or (E.pendingPost and E.pendingPost.name) or nil
    E.pending = nil
    E.pendingPost = nil
    E.lockItemID = nil
    E.lockAttempts = 0
    E.searchItemID = nil
    E.searchStartedAt = nil
    E.priceStartedAt = nil
    E.buyStartedAt = nil
    SetState(E.STATE_IDLE, prevName and ("Released " .. prevName .. ".") or "Released.")
    FireUpdate()
end

function E.GetSpendableGold(rawMoney)
    local money = rawMoney
    if money == nil then
        money = (GetMoney and GetMoney()) or math.huge
    end
    if money == math.huge then return math.huge end
    local reserve = (C.db and C.db.defaults and tonumber(C.db.defaults.goldReserve)) or 0
    local spendable = math.max(0, money - math.max(0, reserve))
    local cap = (C.db and C.db.defaults and tonumber(C.db.defaults.sessionSpendCap)) or 0
    if cap > 0 then
        local capLeft = math.max(0, cap - (E.session.spent or 0))
        if capLeft < spendable then
            spendable = capLeft
        end
    end
    return spendable
end

function E.GetFloorDrift(entry)
    if not entry or not entry.manualFloor or entry.manualFloor <= 0 then
        return nil, false
    end
    local threshold = ((C.db and C.db.defaults and tonumber(C.db.defaults.floorDriftPct)) or 25) / 100
    if threshold <= 0 then return nil, false end
    local st = E.GetItemState(entry.itemID)
    local market = 0
    if C.GetPriceCandles then
        local series = C.GetPriceCandles(entry.itemID, "1H", 6)
        if series and #series.candles >= 2 and series.avgClose > 0 then
            market = series.avgClose
        end
    end
    if market <= 0 and st and st.lastLow and st.lastLow > 0 then
        market = st.lastLow
    end
    if market <= 0 then return nil, false end
    local ratio = (market - entry.manualFloor) / entry.manualFloor
    return ratio, (math.abs(ratio) >= threshold)
end

-- Computes sweep buy quantity & average/total cost across sorted commodity tiers
function E.EvaluateCommodityResults(entry, results, maxPrice, playerMoney)
    local underMaxQty = 0
    local within5Qty = 0
    local within10Qty = 0
    local totalQty = 0
    local lowestPrice = 0
    local sweepQty = 0
    local sweepCost = 0
    local nearLimit = maxPrice > 0 and math.floor(maxPrice * (1 + (C.db.defaults.nearPct / 100)) + 0.5) or 0
    local closeLimit = maxPrice > 0 and math.floor(maxPrice * (1 + (C.db.defaults.closePct / 100)) + 0.5) or 0
    local maxBuyCap = math.max(1, tonumber(entry.maxBuyQty) or C.db.defaults.maxBuyQty or 200)
    local moneyLeft = E.GetSpendableGold(playerMoney)

    for _, r in ipairs(results) do
        local price = tonumber(r.unitPrice or r.price) or 0
        local qty = tonumber(r.quantity) or 0
        if price > 0 and qty > 0 then
            totalQty = totalQty + qty
            if lowestPrice == 0 or price < lowestPrice then
                lowestPrice = price
            end
            if maxPrice > 0 then
                if price <= maxPrice then
                    underMaxQty = underMaxQty + qty
                    if sweepQty < maxBuyCap and moneyLeft >= price then
                        local remainingCap = maxBuyCap - sweepQty
                        local canAfford = math.floor(moneyLeft / price)
                        local take = math.min(qty, remainingCap, canAfford)
                        if take > 0 then
                            sweepQty = sweepQty + take
                            sweepCost = sweepCost + (take * price)
                            moneyLeft = moneyLeft - (take * price)
                        end
                    end
                end
                if price <= nearLimit then
                    within5Qty = within5Qty + qty
                end
                if price <= closeLimit then
                    within10Qty = within10Qty + qty
                end
            end
        end
    end

    local sweepAvg = sweepQty > 0 and math.ceil(sweepCost / sweepQty) or 0
    return {
        lowestPrice = lowestPrice,
        totalQty = totalQty,
        underMaxQty = underMaxQty,
        within5Qty = within5Qty,
        within10Qty = within10Qty,
        sweepQty = sweepQty,
        sweepCost = sweepCost,
        sweepAvg = sweepAvg,
    }
end

function E.ProcessSearchResults(itemID, results)
    local entry = C.GetItemEntry(itemID)
    if not entry then return end
    local st = E.GetItemState(itemID)
    local now = U.Now()

    if E.searchStartedAt and E.searchItemID == itemID then
        local elapsedMs = math.max(1, math.floor((now - E.searchStartedAt) * 1000 + 0.5))
        E.session.searchMs, E.session.searchCount = RollAvg(E.session.searchMs, E.session.searchCount, elapsedMs)
    end
    E.searchStartedAt = nil
    E.searchItemID = nil

    -- Guarantee ascending price order even if Enum.AuctionHouseSortOrder.Price was unavailable
    if #results > 1 then
        local sorted = {}
        for i = 1, #results do sorted[i] = results[i] end
        table.sort(sorted, function(a, b)
            return (tonumber(a.unitPrice or a.price) or 0) < (tonumber(b.unitPrice or b.price) or 0)
        end)
        results = sorted
    end

    -- Update observed floor if no manual/external floor is set (smoothed median, outlier-clamped)
    local floor, floorSrc = C.ComputeFloor(entry, st)
    if (#results > 0) and (floorSrc == "none" or floorSrc == "seen") then
        local totalUnits, running, samplePrice = 0, 0, 0
        for _, r in ipairs(results) do totalUnits = totalUnits + (tonumber(r.quantity) or 0) end
        local target = math.max(1, math.floor(totalUnits * 0.50))
        for _, r in ipairs(results) do
            running = running + (tonumber(r.quantity) or 0)
            local p = tonumber(r.unitPrice or r.price) or 0
            if running >= target and p > 0 then
                samplePrice = p
                break
            end
        end
        if samplePrice > 0 then
            if st.observedFloor and st.observedFloor > 0 then
                local clamped = math.max(st.observedFloor * 0.5, math.min(st.observedFloor * 2.0, samplePrice))
                st.observedFloor = math.floor(st.observedFloor * 0.75 + clamped * 0.25 + 0.5)
            else
                st.observedFloor = samplePrice
            end
        end
    end

    local maxPrice, activeFloor = C.ComputeMaxPrice(entry, st)
    local eval = E.EvaluateCommodityResults(entry, results, maxPrice)

    E.session.checks = E.session.checks + 1
    st.checkCount = (st.checkCount or 0) + 1
    st.tuneChecks = (st.tuneChecks or 0) + 1
    C.RecordHourlyCheck()
    st.lastCheckAt = now
    st.lastLow = eval.lowestPrice
    st.underMaxQty = eval.underMaxQty
    st.within5Qty = eval.within5Qty
    st.within10Qty = eval.within10Qty
    st.totalQty = eval.totalQty
    st.lastResults = results
    E.activeItemID = itemID

    -- Adaptive scan backoff: deprioritize empty items slightly so active items scan faster
    if eval.totalQty == 0 then
        st.emptyStreak = math.min(6, (st.emptyStreak or 0) + 1)
        st.skipCycles = math.min(3, math.floor(st.emptyStreak / 2))
    else
        st.emptyStreak = 0
        st.skipCycles = 0
    end

    if eval.lowestPrice > 0 then
        C.RecordPriceSample(itemID, eval.lowestPrice, eval.totalQty, eval.underMaxQty)
    end

    -- Suggest mode: safely auto-apply ROI-driven maxPct after scans
    if C.db and C.db.modes and C.db.modes.suggest and not C.db.modes.post then
        E.ApplySuggestionToItem(entry, st, false)
    end

    local minQty = math.max(1, tonumber(entry.minQty) or C.db.defaults.minQty or 1)
    local nearLimit = maxPrice > 0 and math.floor(maxPrice * (1 + (C.db.defaults.nearPct / 100)) + 0.5) or 0
    local closeLimit = maxPrice > 0 and math.floor(maxPrice * (1 + (C.db.defaults.closePct / 100)) + 0.5) or 0

    if C.db.modes.post then
        -- In POST mode, refresh pricing data silently without triggering a buy HIT
        st.lastStatus = st.lastStatus or "NONE"
        PushHistory(st, (maxPrice > 0 and eval.underMaxQty >= minQty) and "hit" or "none", false, 0.50)
        E.bagsDirty = true
        SetState(E.STATE_IDLE, string.format("Refreshed %s: %s",
            entry.name, eval.lowestPrice > 0 and U.FormatMoneyShort(eval.lowestPrice) or "none"))
    elseif maxPrice > 0 and eval.underMaxQty >= minQty and eval.sweepQty > 0 then
        -- HIT!
        E.session.hits = E.session.hits + 1
        st.hitCount = (st.hitCount or 0) + 1
        st.tuneHits = (st.tuneHits or 0) + 1
        C.RecordHourlyEvent("hits")
        st.lastHitAt = now
        st.lastStatus = "HIT"
        st.lastStatusAt = now
        local ratio = math.min(1, eval.underMaxQty / math.max(1, entry.targetQty or 10))
        PushHistory(st, "hit", true, 0.45 + 0.5 * ratio)

        local msg = string.format("sweep: %s %d under max from %s",
            entry.name, eval.sweepQty, U.FormatMoneyShort(eval.lowestPrice))
        E.AddFeed("HIT", msg)

        if C.db.modes.lockOn then
            if E.lockItemID ~= itemID then
                E.lockItemID = itemID
                E.lockAttempts = 0
            end
        end
        C.db.selectedItemID = itemID

        E.pending = {
            itemID = itemID,
            name = entry.name,
            qty = eval.sweepQty,
            unitPrice = eval.lowestPrice,
            avgPrice = eval.sweepAvg,
            totalPrice = eval.sweepCost,
            maxUnitPrice = maxPrice,
            floor = activeFloor,
            tag = entry.tag or "",
            isSkipScan = false,
        }
        SetState(E.STATE_HIT_READY,
            string.format("HIT: %d x %s from %s (click or press keybind)",
                eval.sweepQty, entry.name, U.FormatMoneyShort(eval.lowestPrice)))
        PlayFeedbackSound("hit")

    elseif maxPrice > 0 and eval.lowestPrice > 0 and eval.lowestPrice <= nearLimit then
        E.session.nears = E.session.nears + 1
        C.RecordHourlyEvent("nears")
        st.lastNearAt = now
        st.lastStatus = "NEAR"
        st.lastStatusAt = now
        PushHistory(st, "near", false, 0.65)
        if E.state == E.STATE_SCANNING then
            SetState(E.STATE_IDLE, string.format("Near on %s (%s)", entry.name, U.FormatMoneyShort(eval.lowestPrice)))
        end

    elseif maxPrice > 0 and eval.lowestPrice > 0 and eval.lowestPrice <= closeLimit then
        E.session.closes = E.session.closes + 1
        st.lastCloseAt = now
        st.lastStatus = "CLOSE"
        st.lastStatusAt = now
        PushHistory(st, "close", false, 0.55)
        if E.state == E.STATE_SCANNING then
            SetState(E.STATE_IDLE, string.format("Close on %s (%s)", entry.name, U.FormatMoneyShort(eval.lowestPrice)))
        end

    else
        st.lastStatus = st.lastStatus or "NONE"
        PushHistory(st, "none", false, 0.45)
        if E.state == E.STATE_SCANNING then
            SetState(E.STATE_IDLE, string.format("Scanning... (%s: %s)", entry.name,
                eval.lowestPrice > 0 and U.FormatMoneyShort(eval.lowestPrice) or "none"))
        end
    end

    -- Release lock if we were locked and the item is no longer a hit
    if E.lockItemID == itemID and (E.state == E.STATE_IDLE) then
        if E.lockAttempts >= (C.db.defaults.lockMaxAttempts or 8) or eval.underMaxQty == 0 then
            E.lockItemID = nil
            E.lockAttempts = 0
        end
    end

    FireUpdate()
end

function E.OnCommoditySearchResultsUpdated(itemID)
    if not itemID or not C_AuctionHouse then return end
    -- Strictly require an active scan for this exact item so late/manual AH browse
    -- results can never hijack an in-progress HIT or purchase confirmation.
    if E.state ~= E.STATE_SCANNING or E.searchItemID ~= itemID then
        return
    end
    local entry = C.GetItemEntry(itemID)
    if not entry then return end

    local results = {}
    local num = C_AuctionHouse.GetNumCommoditySearchResults and C_AuctionHouse.GetNumCommoditySearchResults(itemID) or 0
    for i = 1, num do
        local info = C_AuctionHouse.GetCommoditySearchResultInfo(itemID, i)
        if info then
            -- Skip player's own auctions if separateOwnerItems=true marks them
            local isOwn = info.containsOwnerItem or (info.owners and info.owners[1] == "player")
            if not isOwn then
                results[#results + 1] = {
                    unitPrice = info.unitPrice,
                    quantity = info.quantity,
                    owners = info.owners,
                }
            end
        end
    end
    E.ProcessSearchResults(itemID, results)
end

function E.OnCommodityPriceUpdated(unitPrice, totalPrice)
    if E.state ~= E.STATE_GETTING_PRICE or not E.pending then return end
    local now = U.Now()
    if E.priceStartedAt then
        local elapsedMs = math.max(1, math.floor((now - E.priceStartedAt) * 1000 + 0.5))
        E.session.priceMs, E.session.priceCount = RollAvg(E.session.priceMs, E.session.priceCount, elapsedMs)
    end
    E.priceStartedAt = nil

    local p = E.pending
    local entry = C.GetItemEntry(p.itemID)
    local st = E.GetItemState(p.itemID)

    -- WoW Forever uses copper precision (no rounding to 100c)
    local rawUnit = tonumber(unitPrice) or 0
    local rawTotal = tonumber(totalPrice) or 0
    local effectiveTotal = rawTotal > 0 and rawTotal or (rawUnit * p.qty)
    local effectiveUnit = (effectiveTotal > 0 and p.qty > 0) and math.ceil(effectiveTotal / p.qty) or rawUnit
    local money = E.GetSpendableGold()

    local validQuote = effectiveUnit > 0 and effectiveTotal > 0
    local unitWithinMax = effectiveUnit <= p.maxUnitPrice and (rawUnit <= 0 or rawUnit <= p.maxUnitPrice)
    local totalWithinMax = effectiveTotal <= (p.maxUnitPrice * p.qty)

    if validQuote and unitWithinMax and totalWithinMax and effectiveTotal <= money then
        p.confirmedUnit = effectiveUnit
        p.confirmedTotal = effectiveTotal
        p.priceIncreased = (not p.isSkipScan and p.totalPrice and p.totalPrice > 0 and effectiveTotal > p.totalPrice) or false
        if p.isSkipScan then
            E.AddFeed("HIT", string.format("%s %d at avg %s (no scan)",
                p.name, p.qty, U.FormatMoneyShort(effectiveUnit)))
        end
        local deltaWarn = ""
        if p.priceIncreased then
            deltaWarn = string.format(" [+%s vs scan]", U.FormatMoneyShort(effectiveTotal - p.totalPrice))
        end
        SetState(E.STATE_CONFIRM_READY,
            string.format("CONFIRM %d x %s — %s (%s ea)%s",
                p.qty, p.name, U.FormatMoneyShort(effectiveTotal), U.FormatMoneyShort(effectiveUnit), deltaWarn))
        PlayFeedbackSound("ready")
    else
        -- Price moved above max, invalid quote, or we can't afford it: cancel immediately
        if C_AuctionHouse and C_AuctionHouse.CancelCommoditiesPurchase then
            pcall(C_AuctionHouse.CancelCommoditiesPurchase)
        end
        local reason
        if not validQuote then
            reason = "invalid price quote"
        elseif effectiveTotal > money then
            local cap = (C.db and C.db.defaults and tonumber(C.db.defaults.sessionSpendCap)) or 0
            if cap > 0 and (E.session.spent or 0) + effectiveTotal > cap then
                reason = "session spend cap reached"
            else
                reason = "reserve/gold limit"
            end
        else
            local badUnit = (rawUnit > p.maxUnitPrice) and rawUnit or effectiveUnit
            reason = "price jumped to " .. U.FormatMoneyShort(badUnit)
        end
        E.session.losts = E.session.losts + 1
        st.lostCount = (st.lostCount or 0) + 1
        st.tuneLosts = (st.tuneLosts or 0) + 1
        st.lastLostAt = now
        st.lastStatus = "LOST"
        st.lastStatusAt = now
        MarkLastBarCap(st, "lost")
        E.AddFeed("GONE", string.format("%s gone before the price came back (%s)",
            p.name, U.FormatMoneyShort(effectiveUnit > 0 and effectiveUnit or (entry and st.lastLow or 0))))
        if C.db.modes.lockOn and E.lockItemID == p.itemID then
            E.lockAttempts = E.lockAttempts + 1
            if E.lockAttempts >= (C.db.defaults.lockMaxAttempts or 8) then
                E.lockItemID = nil
                E.lockAttempts = 0
            end
        end
        E.pending = nil
        SetState(E.STATE_IDLE, "Skipped — " .. reason .. ".")
    end
    FireUpdate()
end

function E.OnCommodityPriceUnavailable()
    if E.state ~= E.STATE_GETTING_PRICE or not E.pending then return end
    local now = U.Now()
    local p = E.pending
    local st = E.GetItemState(p.itemID)
    if C_AuctionHouse and C_AuctionHouse.CancelCommoditiesPurchase then
        pcall(C_AuctionHouse.CancelCommoditiesPurchase)
    end
    E.session.losts = E.session.losts + 1
    st.lostCount = (st.lostCount or 0) + 1
    st.tuneLosts = (st.tuneLosts or 0) + 1
    st.lastLostAt = now
    st.lastStatus = "LOST"
    st.lastStatusAt = now
    MarkLastBarCap(st, "lost")
    E.AddFeed("GONE", string.format("%s gone before the price came back (%s)",
        p.name, U.FormatMoneyShort(st.lastLow or p.unitPrice or 0)))
    if C.db.modes.lockOn and E.lockItemID == p.itemID then
        E.lockAttempts = E.lockAttempts + 1
        if E.lockAttempts >= (C.db.defaults.lockMaxAttempts or 8) then
            E.lockItemID = nil
            E.lockAttempts = 0
        end
    end
    E.priceStartedAt = nil
    E.pending = nil
    SetState(E.STATE_IDLE, p.name .. " unavailable — resuming scan.")
    FireUpdate()
end

function E.OnCommodityPurchaseSucceeded()
    local now = U.Now()
    local p = E.pending
    if not p and E.lastTimedOutPending and (now - E.lastTimedOutPending.at) <= 15 then
        p = E.lastTimedOutPending.pending
    end
    E.lastTimedOutPending = nil

    if not p then
        if E.state == E.STATE_BUYING then
            SetState(E.STATE_IDLE, "Purchase succeeded.")
            FireUpdate()
        end
        return
    end
    if E.buyStartedAt then
        local elapsedMs = math.max(1, math.floor((now - E.buyStartedAt) * 1000 + 0.5))
        E.session.buyMs, E.session.buyCount = RollAvg(E.session.buyMs, E.session.buyCount, elapsedMs)
    end
    E.buyStartedAt = nil

    local st = E.GetItemState(p.itemID)
    local paid = p.confirmedTotal or p.totalPrice or 0
    local unit = p.confirmedUnit or (p.qty > 0 and math.ceil(paid / p.qty) or 0)
    local floor = p.floor or 0
    -- Account for standard 5% AH cut when estimating resale profit against Floor
    local estVal = floor > 0 and math.floor(floor * p.qty * 0.95 + 0.5) or paid
    local profit = estVal - paid

    E.session.boughtQty = E.session.boughtQty + p.qty
    E.session.spent = E.session.spent + paid
    E.session.estProfit = E.session.estProfit + profit
    C.RecordHourlyBuy(p.qty, paid, profit)

    st.lastBuyAt = now
    st.buyCount = (st.buyCount or 0) + 1
    st.tuneBuys = (st.tuneBuys or 0) + 1
    st.lastStatus = "BUY"
    st.lastStatusAt = now
    MarkLastBarCap(st, "buy")

    local tagSuffix = (p.tag and p.tag ~= "") and (" for the " .. p.tag) or ""
    E.AddFeed("BUY", string.format("%d %s for %s%s",
        p.qty, p.name, U.FormatMoneyShort(paid), tagSuffix))

    C.RecordLedger({
        kind = "BUY",
        itemID = p.itemID,
        name = p.name,
        qty = p.qty,
        unitPrice = unit,
        totalPrice = paid,
        floor = floor,
        estProfit = profit,
        tag = p.tag or "",
    })
    C.RecordBuyStat(p.itemID, p.qty, unit)

    if C.db.modes.lockOn then
        E.lockItemID = p.itemID
        E.lockAttempts = E.lockAttempts + 1
        if E.lockAttempts >= (C.db.defaults.lockMaxAttempts or 8) then
            E.lockItemID = nil
            E.lockAttempts = 0
        end
    end

    E.bagsDirty = true
    E.pending = nil
    SetState(E.STATE_IDLE, string.format("Bought %d x %s for %s!", p.qty, p.name, U.FormatMoneyShort(paid)))
    PlayFeedbackSound("buy")
    FireUpdate()
end

function E.OnCommodityPurchaseFailed()
    if not E.pending then
        if E.state == E.STATE_BUYING then
            SetState(E.STATE_IDLE, "Purchase failed.")
            FireUpdate()
        end
        return
    end
    local now = U.Now()
    local p = E.pending
    local st = E.GetItemState(p.itemID)
    E.session.losts = E.session.losts + 1
    st.lostCount = (st.lostCount or 0) + 1
    st.tuneLosts = (st.tuneLosts or 0) + 1
    st.lastLostAt = now
    st.lastStatus = "LOST"
    st.lastStatusAt = now
    MarkLastBarCap(st, "lost")
    E.AddFeed("LOST", string.format("%s beaten to %d", p.name, p.qty))
    if C.db.modes.lockOn and E.lockItemID == p.itemID then
        E.lockAttempts = E.lockAttempts + 1
        if E.lockAttempts >= (C.db.defaults.lockMaxAttempts or 8) then
            E.lockItemID = nil
            E.lockAttempts = 0
        end
    end
    E.buyStartedAt = nil
    E.pending = nil
    SetState(E.STATE_IDLE, string.format("Beaten to %d x %s.", p.qty, p.name))
    FireUpdate()
end

function E.SendNextScan(forceItemID)
    if not E.ahOpen or not C_AuctionHouse or not C_AuctionHouse.SendSearchQuery then
        return false
    end
    if not E.throttleReady then
        if C_AuctionHouse.IsThrottledMessageSystemReady then
            E.throttleReady = C_AuctionHouse.IsThrottledMessageSystemReady() and true or false
        end
        if not E.throttleReady then return false end
    end

    local targetEntry
    if forceItemID then
        targetEntry = C.GetItemEntry(forceItemID)
    elseif C.db.modes.lockOn and E.lockItemID then
        local locked = C.GetItemEntry(E.lockItemID)
        if locked and locked.enabled then
            targetEntry = locked
        else
            E.lockItemID = nil
            E.lockAttempts = 0
        end
    end

    if not targetEntry then
        local enabled = GetEnabledItems()
        if #enabled == 0 then
            E.statusText = "No watchlist items enabled."
            return false
        end
        local adaptive = C.db and C.db.defaults and C.db.defaults.adaptiveScan ~= false
        if adaptive and #enabled > 1 then
            local picked = nil
            for _ = 1, #enabled do
                E.scanIndex = (E.scanIndex % #enabled) + 1
                local cand = enabled[E.scanIndex]
                local cst = E.GetItemState(cand.itemID)
                if (cst.skipCycles or 0) > 0 then
                    cst.skipCycles = cst.skipCycles - 1
                else
                    picked = cand
                    break
                end
            end
            targetEntry = picked or enabled[E.scanIndex]
        else
            E.scanIndex = (E.scanIndex % #enabled) + 1
            targetEntry = enabled[E.scanIndex]
        end
    end

    local now = U.Now()
    E.lastScanSentAt = now
    E.searchStartedAt = now
    E.searchItemID = targetEntry.itemID
    E.activeItemID = targetEntry.itemID

    local itemKey = BuildItemKey(targetEntry.itemID)
    local sorts = BuildPriceSorts()
    SetState(E.STATE_SCANNING, "Scanning " .. targetEntry.name .. "...")
    C_AuctionHouse.SendSearchQuery(itemKey, sorts, true)
    FireUpdate()
    return true
end

-- Hardware-event-driven action button / keybind handler
function E.ActionClick()
    if not E.ahOpen then
        U.Print("Open the Auction House first.")
        return
    end

    -- Stage 2: Confirm quoted commodity purchase
    if E.state == E.STATE_CONFIRM_READY and E.pending then
        local p = E.pending
        E.buyStartedAt = U.Now()
        SetState(E.STATE_BUYING, string.format("Buying %d x %s...", p.qty, p.name))
        FireUpdate()
        if C_AuctionHouse and C_AuctionHouse.ConfirmCommoditiesPurchase then
            C_AuctionHouse.ConfirmCommoditiesPurchase(p.itemID, p.qty)
        end
        return
    end

    -- Stage 1: Request price quote for a detected HIT
    if E.state == E.STATE_HIT_READY and E.pending then
        local p = E.pending
        E.priceStartedAt = U.Now()
        SetState(E.STATE_GETTING_PRICE, string.format("Getting price for %d x %s...", p.qty, p.name))
        FireUpdate()
        if C_AuctionHouse and C_AuctionHouse.StartCommoditiesPurchase then
            C_AuctionHouse.StartCommoditiesPurchase(p.itemID, p.qty)
        end
        return
    end

    -- Skip-scan quick quote for currently selected/displayed item
    if E.state == E.STATE_IDLE and C.db.modes.skipScan then
        local itemID = E.GetDisplayItemID()
        local entry = C.GetItemEntry(itemID)
        if entry then
            local st = E.GetItemState(itemID)
            local maxPrice, activeFloor = C.ComputeMaxPrice(entry, st)
            if maxPrice > 0 then
                local qty = math.max(1, math.min(entry.targetQty or 10, entry.maxBuyQty or 200))
                E.pending = {
                    itemID = entry.itemID,
                    name = entry.name,
                    qty = qty,
                    unitPrice = maxPrice,
                    avgPrice = maxPrice,
                    totalPrice = maxPrice * qty,
                    maxUnitPrice = maxPrice,
                    floor = activeFloor,
                    tag = entry.tag or "",
                    isSkipScan = true,
                }
                E.priceStartedAt = U.Now()
                SetState(E.STATE_GETTING_PRICE, string.format("Getting price for %d x %s...", qty, entry.name))
                FireUpdate()
                if C_AuctionHouse and C_AuctionHouse.StartCommoditiesPurchase then
                    C_AuctionHouse.StartCommoditiesPurchase(entry.itemID, qty)
                end
                return
            end
        end
    end

    -- Otherwise trigger an immediate scan if idle
    if E.state == E.STATE_IDLE then
        E.SendNextScan(E.lockItemID)
    end
end

-- Periodic tick called from OnUpdate
function E.Tick()
    if not E.ahOpen or not C.db then return end
    local now = U.Now()

    -- Expire retained timed-out purchase context after 15s
    if E.lastTimedOutPending and (now - E.lastTimedOutPending.at) > 15 then
        E.lastTimedOutPending = nil
    end

    -- Clear pendingPost if server never responds (or user dismissed a confirm dialog)
    if E.pendingPost then
        local postTimeout = E.pendingPost.needsConfirm and 30.0 or 8.0
        if (now - E.pendingPost.sentAt) > postTimeout then
            local name = E.pendingPost.name or ("Item #" .. tostring(E.pendingPost.itemID))
            E.pendingPost = nil
            E.bagsDirty = true
            SetState(E.state, "Post timed out for " .. name .. " — check Auctions tab.")
            FireUpdate()
        end
    end

    -- Safety timeouts so state machine never wedges on dropped events or AFK hits
    local hitTimeout = tonumber(C.db.defaults.hitTimeout) or 20
    local confirmTimeout = tonumber(C.db.defaults.confirmTimeout) or 20
    if E.state == E.STATE_SCANNING and (now - E.stateEnteredAt) > 5.0 then
        E.searchItemID = nil
        E.searchStartedAt = nil
        SetState(E.STATE_IDLE, "Scan timed out — retrying...")
        FireUpdate()
        return
    elseif E.state == E.STATE_GETTING_PRICE and (now - E.stateEnteredAt) > 6.0 then
        E.OnCommodityPriceUnavailable()
        return
    elseif E.state == E.STATE_BUYING and (now - E.stateEnteredAt) > 8.0 then
        -- Retain pending briefly in case a lagged purchase succeeds right after timeout
        local p = E.pending
        if p then
            E.lastTimedOutPending = { pending = p, at = now }
            E.AddFeed("GONE", string.format("%s buy timed out — check bags/mail", p.name))
        end
        E.buyStartedAt = nil
        E.pending = nil
        SetState(E.STATE_IDLE, "Purchase timed out — check bags/mail.")
        FireUpdate()
        return
    elseif E.state == E.STATE_HIT_READY and hitTimeout > 0 and (now - E.stateEnteredAt) > hitTimeout then
        local p = E.pending
        E.pending = nil
        SetState(E.STATE_IDLE, (p and p.name or "HIT") .. " expired — resuming scan.")
        FireUpdate()
        return
    elseif E.state == E.STATE_CONFIRM_READY and confirmTimeout > 0 and (now - E.stateEnteredAt) > confirmTimeout then
        if C_AuctionHouse and C_AuctionHouse.CancelCommoditiesPurchase then
            pcall(C_AuctionHouse.CancelCommoditiesPurchase)
        end
        local p = E.pending
        E.pending = nil
        SetState(E.STATE_IDLE, (p and p.name or "Quote") .. " expired — resuming scan.")
        FireUpdate()
        return
    end

    if E.state == E.STATE_IDLE and E.pendingBrowseQuery and C_AuctionHouse and C_AuctionHouse.SendBrowseQuery then
        if C_AuctionHouse.IsThrottledMessageSystemReady then
            E.throttleReady = C_AuctionHouse.IsThrottledMessageSystemReady() and true or false
        end
        if E.throttleReady then
            local q = E.pendingBrowseQuery
            E.pendingBrowseQuery = nil
            pcall(C_AuctionHouse.SendBrowseQuery, {
                searchString = q,
                filters = {},
                itemClassFilters = {},
                sorts = {},
            })
            return
        end
    end

    if E.state == E.STATE_IDLE and (C.db.modes.autoScan or C.db.modes.suggest) and not C.db.modes.post and now >= (E.deferAutoScanUntil or 0) then
        local interval = tonumber(C.db.defaults.scanInterval) or 0.25
        if (now - E.lastScanSentAt) >= interval then
            E.SendNextScan()
        end
    end
end

-- Bag scanner for POST tab (cached; refreshed when E.bagsDirty is set)
function E.GetBagPostCandidates(forceRefresh)
    if not forceRefresh and not E.bagsDirty and E.bagPostCache then
        return E.bagPostCache
    end

    local items = {}
    local byID = {}
    if not C.db then return items end

    local getNumSlots = (C_Container and C_Container.GetContainerNumSlots) or GetContainerNumSlots
    local getItemInfo = (C_Container and C_Container.GetContainerItemInfo) or nil
    if not getNumSlots then return items end

    for bag = 0, 4 do
        local numSlots = getNumSlots(bag) or 0
        for slot = 1, numSlots do
            local itemID, stackCount, isBound, isLocked
            if getItemInfo then
                local info = getItemInfo(bag, slot)
                if info then
                    itemID = info.itemID
                    stackCount = info.stackCount or 1
                    isBound = info.isBound
                    isLocked = info.isLocked
                end
            elseif GetContainerItemInfo then
                local _, count, locked, _, _, _, _, _, _, id = GetContainerItemInfo(bag, slot)
                itemID = id
                stackCount = count or 1
                isLocked = locked
            end
            if itemID and not isBound and not isLocked then
                local entry = C.GetItemEntry(itemID)
                if entry then
                    local itemMeta = U.GetItemInfoSafe(itemID)
                    local isCommodity = (not itemMeta) or itemMeta.isCommodity
                    local boundByLoc = false
                    if ItemLocation and ItemLocation.CreateFromBagAndSlot then
                        local loc = ItemLocation:CreateFromBagAndSlot(bag, slot)
                        if loc then
                            if C_Item and C_Item.IsBound then
                                local okBound, b = pcall(C_Item.IsBound, loc)
                                if okBound and b then
                                    boundByLoc = true
                                end
                            end
                            if C_AuctionHouse and C_AuctionHouse.GetItemCommodityStatus and Enum and Enum.ItemCommodityStatus then
                                local okSt, status = pcall(C_AuctionHouse.GetItemCommodityStatus, loc)
                                if okSt and status ~= nil and status ~= Enum.ItemCommodityStatus.Unknown then
                                    isCommodity = (status == Enum.ItemCommodityStatus.Commodity)
                                end
                            end
                        end
                    end
                    if isCommodity and not boundByLoc then
                        local rec = byID[itemID]
                        if not rec then
                            local st = E.GetItemState(itemID)
                            local maxPrice, floor, floorSrc = C.ComputeMaxPrice(entry, st)
                            local postPrice = floor
                            local priceSource = floor > 0 and ("floor" .. (floorSrc ~= "manual" and floorSrc ~= "none" and ("/" .. floorSrc) or "")) or "none"
                            local clampedToFloor = false
                            if st.lastLow and st.lastLow > 0 then
                                local undercut = tonumber(C.db.defaults.postUndercut) or 0
                                postPrice = math.max(1, st.lastLow - undercut)
                                priceSource = "low"
                                if floor > 0 then
                                    local minFloor = math.floor(floor * ((entry.postFloorPct or 100) / 100) + 0.5)
                                    if postPrice < minFloor then
                                        postPrice = minFloor
                                        priceSource = "floor"
                                        clampedToFloor = true
                                    end
                                end
                            end
                            rec = {
                                itemID = itemID,
                                name = entry.name,
                                icon = entry.icon or (itemMeta and itemMeta.texture),
                                tag = entry.tag,
                                qty = 0,
                                bag = bag,
                                slot = slot,
                                postPrice = postPrice,
                                floor = floor,
                                maxPrice = maxPrice,
                                priceSource = priceSource,
                                clampedToFloor = clampedToFloor,
                                lastCheckAt = st.lastCheckAt,
                            }
                            byID[itemID] = rec
                            items[#items + 1] = rec
                        end
                        rec.qty = rec.qty + stackCount
                    end
                end
            end
        end
    end

    E.bagPostCache = items
    E.bagsDirty = false
    return items
end

function E.PostCommodity(candidate)
    if not E.ahOpen or not candidate or not C_AuctionHouse or not C_AuctionHouse.PostCommodity then
        U.Print(U.Colors.lost .. "Cannot post right now — open the Auction House.|r")
        return false
    end
    if E.pendingPost then
        U.Print(U.Colors.near .. "A post is already pending — wait for confirmation.|r")
        return false
    end
    if C_AuctionHouse.IsThrottledMessageSystemReady then
        E.throttleReady = C_AuctionHouse.IsThrottledMessageSystemReady() and true or false
    end
    if not E.throttleReady then
        U.Print(U.Colors.near .. "Auction House is throttled — wait a moment and try again.|r")
        return false
    end
    if not candidate.postPrice or candidate.postPrice <= 0 then
        U.Print(U.Colors.lost .. "Set a Floor price before posting " .. tostring(candidate.name) .. ".|r")
        return false
    end
    local loc
    if ItemLocation and ItemLocation.CreateFromBagAndSlot then
        loc = ItemLocation:CreateFromBagAndSlot(candidate.bag, candidate.slot)
    end
    if not loc then return false end
    local duration = C.db.defaults.postDuration or 2
    local unitPrice = math.floor(candidate.postPrice)
    local ok, needsConfirm = pcall(C_AuctionHouse.PostCommodity, loc, duration, candidate.qty, unitPrice)
    if ok then
        if needsConfirm and AuctionHouseFrame and AuctionHouseFrame.CommoditiesSellFrame
            and AuctionHouseFrame.CommoditiesSellFrame.CachePendingPost then
            pcall(AuctionHouseFrame.CommoditiesSellFrame.CachePendingPost,
                AuctionHouseFrame.CommoditiesSellFrame, loc, duration, candidate.qty, unitPrice)
        end
        E.pendingPost = {
            itemID = candidate.itemID,
            name = candidate.name,
            qty = candidate.qty,
            unitPrice = unitPrice,
            totalPrice = unitPrice * candidate.qty,
            floor = candidate.floor or 0,
            tag = candidate.tag or "",
            sentAt = U.Now(),
            needsConfirm = needsConfirm and true or false,
        }
        if needsConfirm then
            E.statusText = "Confirm posting " .. candidate.name .. " in Blizzard's dialog."
        else
            E.statusText = string.format("Posting %d x %s @ %s ea...",
                candidate.qty, candidate.name, U.FormatMoneyShort(unitPrice))
        end
        FireUpdate()
        return true
    end
    U.Print(U.Colors.lost .. "Post failed:|r " .. tostring(needsConfirm))
    return false
end

function E.OnAuctionCreated()
    local pp = E.pendingPost
    E.pendingPost = nil
    E.bagsDirty = true
    if not pp then return end
    E.AddFeed("POST", string.format("Listed %d %s @ %s ea",
        pp.qty, pp.name, U.FormatMoneyShort(pp.unitPrice)))
    C.RecordLedger({
        kind = "POST",
        itemID = pp.itemID,
        name = pp.name,
        qty = pp.qty,
        unitPrice = pp.unitPrice,
        totalPrice = pp.totalPrice,
        floor = pp.floor,
        estProfit = 0,
        tag = pp.tag,
    })
    C.RecordSellStat(pp.itemID, pp.qty, pp.unitPrice)
    C.RecordDailyPost()
    E.statusText = string.format("Posted %d x %s @ %s ea.",
        pp.qty, pp.name, U.FormatMoneyShort(pp.unitPrice))
    FireUpdate()
end

function E.OnAuctionHouseError(errMsg)
    if E.pendingPost then
        local name = E.pendingPost.name or "item"
        E.pendingPost = nil
        E.bagsDirty = true
        local suffix = (type(errMsg) == "string" and errMsg ~= "") and (": " .. errMsg) or "."
        E.statusText = "Post failed for " .. name .. suffix
        U.Print(U.Colors.lost .. "Post failed for " .. name .. suffix .. "|r")
        FireUpdate()
    end
end

function E.OnUIErrorMessage(_, errMsg)
    if not E.pendingPost then return end
    if type(issecretvalue) == "function" and issecretvalue(errMsg) then
        errMsg = nil
    end
    E.OnAuctionHouseError(errMsg)
end

function E.PostNextCandidate()
    local cands = E.GetBagPostCandidates()
    for _, cand in ipairs(cands) do
        if cand and cand.postPrice and cand.postPrice > 0 then
            return E.PostCommodity(cand)
        end
    end
    U.Print(U.Colors.near .. "No postable watched commodities ready — scan or set a Floor first.|r")
    return false
end

function E.QueryOwnedAuctions()
    if not E.ahOpen or not C_AuctionHouse or not C_AuctionHouse.QueryOwnedAuctions then
        U.Print(U.Colors.lost .. "Open the Auction House to check undercuts.|r")
        return false
    end
    if C_AuctionHouse.IsThrottledMessageSystemReady then
        E.throttleReady = C_AuctionHouse.IsThrottledMessageSystemReady() and true or false
    end
    if not E.throttleReady then
        U.Print(U.Colors.near .. "Auction House is throttled — wait a moment and try again.|r")
        return false
    end
    local ok = pcall(C_AuctionHouse.QueryOwnedAuctions, {})
    if ok then
        E.statusText = "Checking owned auctions for undercuts..."
        FireUpdate()
    end
    return ok
end

function E.OnOwnedAuctionsUpdated()
    if not C_AuctionHouse or not C_AuctionHouse.GetNumOwnedAuctions then return end
    local num = C_AuctionHouse.GetNumOwnedAuctions() or 0
    local byItem = {}
    local list = {}
    local soldStatus = (Enum and Enum.AuctionStatus and Enum.AuctionStatus.Sold) or 1

    for i = 1, num do
        local info = C_AuctionHouse.GetOwnedAuctionInfo(i)
        if info and info.itemKey and info.itemKey.itemID and info.status ~= soldStatus then
            local id = info.itemKey.itemID
            local qty = tonumber(info.quantity) or 0
            local unit = tonumber(info.buyoutAmount) or 0
            local canCancel = (C_AuctionHouse.CanCancelAuction and info.auctionID)
                and (select(2, pcall(C_AuctionHouse.CanCancelAuction, info.auctionID)) and true or false)
                or false
            list[#list + 1] = info
            local rec = byItem[id]
            if not rec then
                rec = { count = 0, qty = 0, totalVal = 0, lowestOwned = 0, undercutID = nil, canCancel = false }
                byItem[id] = rec
            end
            rec.count = rec.count + 1
            rec.qty = rec.qty + qty
            rec.totalVal = rec.totalVal + (unit * qty)
            if unit > 0 and (rec.lowestOwned == 0 or unit < rec.lowestOwned) then
                rec.lowestOwned = unit
            end
            local st = E.GetItemState(id)
            if st.lastLow and st.lastLow > 0 and unit > st.lastLow then
                if canCancel and not rec.undercutID then
                    rec.undercutID = info.auctionID
                    rec.canCancel = true
                end
                rec.isUndercut = true
            end
        end
    end

    E.ownedAuctions = list
    E.ownedByItem = byItem
    E.ownedScannedAt = U.Now()
    local activeCount, totalVal, undercutCount = E.GetOwnedSummary()
    E.statusText = string.format("Owned: %d active (%s) — %d undercut.",
        activeCount, U.FormatMoneyShort(totalVal), undercutCount)
    FireUpdate()
end

function E.GetOwnedSummary()
    local activeCount, totalVal, undercutCount = 0, 0, 0
    for _, rec in pairs(E.ownedByItem or {}) do
        activeCount = activeCount + (rec.count or 0)
        totalVal = totalVal + (rec.totalVal or 0)
        if rec.isUndercut then
            undercutCount = undercutCount + 1
        end
    end
    return activeCount, totalVal, undercutCount
end

function E.CancelOwnedAuction(auctionID)
    if not E.ahOpen or not auctionID or not C_AuctionHouse or not C_AuctionHouse.CancelAuction then
        return false
    end
    if C_AuctionHouse.IsThrottledMessageSystemReady then
        E.throttleReady = C_AuctionHouse.IsThrottledMessageSystemReady() and true or false
    end
    if not E.throttleReady then
        U.Print(U.Colors.near .. "Auction House is throttled — wait a moment.|r")
        return false
    end
    local ok = pcall(C_AuctionHouse.CancelAuction, auctionID)
    if ok then
        E.statusText = "Canceling undercut auction..."
        E.bagsDirty = true
        FireUpdate()
    end
    return ok
end

function E.GetButtonInfo()
    if not E.ahOpen then
        return "Open Auction House", false, "idle"
    elseif E.state == E.STATE_GETTING_PRICE then
        return "Getting price...", false, "busy"
    elseif E.state == E.STATE_BUYING then
        return "Buying...", false, "busy"
    elseif E.state == E.STATE_CONFIRM_READY and E.pending then
        local warn = E.pending.priceIncreased and " [!]" or ""
        return string.format("BUY %d x %s — %s%s",
            E.pending.qty, E.pending.name, U.FormatMoneyShort(E.pending.confirmedTotal or E.pending.totalPrice), warn),
            true, "confirm"
    elseif E.state == E.STATE_HIT_READY and E.pending then
        return string.format("GET PRICE: %d x %s (%s)",
            E.pending.qty, E.pending.name, U.FormatMoneyShort(E.pending.unitPrice)),
            true, "hit"
    elseif C.db and C.db.modes.skipScan then
        local entry = C.GetItemEntry(E.GetDisplayItemID())
        if entry then
            return "QUICK QUOTE: " .. entry.name, true, "skip"
        end
    elseif E.state == E.STATE_SCANNING then
        return "Scanning...", true, "scanning"
    end
    return "Scan Now", true, "idle"
end

function E.GetSessionStats()
    local now = U.Now()
    local uptime = math.max(1, now - (E.session.startedAt > 0 and E.session.startedAt or now))
    local perMin = math.floor((E.session.checks / (uptime / 60)) + 0.5)
    local roi = E.session.spent > 0 and (E.session.estProfit / E.session.spent) or 0
    return uptime, perMin, roi
end
