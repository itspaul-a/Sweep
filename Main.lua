local ADDON_NAME, ns = ...
local U = ns.Util
local C = ns.Config
local E = ns.Engine
local Con = ns.Console
local T = ns.Theme

-- Binding header labels for Blizzard Keybindings UI
BINDING_HEADER_SWEEP = "Sweep"
BINDING_NAME_SWEEP_ACTION = "Action (Get Price / Confirm Buy)"
BINDING_NAME_SWEEP_RELEASE = "Release Lock / Cancel Purchase"
BINDING_NAME_SWEEP_TOGGLE = "Toggle Sniper Console"
BINDING_NAME_SWEEP_MAIL = "Mailbox Helper (Track & Soft-Interact)"

function Sweep_ActionClick()
    E.ActionClick()
end

function Sweep_ReleaseClick()
    E.Release()
end

function Sweep_ToggleConsole()
    Con.Toggle()
end

function Sweep_MailClick()
    E.MailHelperClick()
end

-- Small button attached to AuctionHouseFrame so you can always re-open Sweep
local ahToggleBtn
local function EnsureAHToggleButton()
    if ahToggleBtn or not AuctionHouseFrame then return end
    local btn = T.CreateButton(AuctionHouseFrame, "SWEEP", 72, 22, "purple")
    btn:SetPoint("TOPRIGHT", AuctionHouseFrame, "TOPRIGHT", -34, -4)
    btn:SetFrameLevel((AuctionHouseFrame:GetFrameLevel() or 1) + 10)
    btn:SetScript("OnClick", function() Con.Toggle() end)
    ahToggleBtn = btn
end

local eventFrame = CreateFrame("Frame", "SweepEventFrame")
local EVENTS = {
    "ADDON_LOADED",
    "AUCTION_HOUSE_SHOW",
    "AUCTION_HOUSE_CLOSED",
    "AUCTION_HOUSE_THROTTLED_SYSTEM_READY",
    "AUCTION_HOUSE_THROTTLED_MESSAGE_SENT",
    "AUCTION_HOUSE_THROTTLED_MESSAGE_QUEUED",
    "AUCTION_HOUSE_THROTTLED_MESSAGE_RESPONSE_RECEIVED",
    "AUCTION_HOUSE_THROTTLED_MESSAGE_DROPPED",
    "COMMODITY_SEARCH_RESULTS_UPDATED",
    "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED",
    "AUCTION_HOUSE_BROWSE_RESULTS_ADDED",
    "COMMODITY_PRICE_UPDATED",
    "COMMODITY_PRICE_UNAVAILABLE",
    "COMMODITY_PURCHASE_SUCCEEDED",
    "COMMODITY_PURCHASE_FAILED",
    "AUCTION_HOUSE_AUCTION_CREATED",
    "AUCTION_HOUSE_SHOW_ERROR",
    "UI_ERROR_MESSAGE",
    "OWNED_AUCTIONS_UPDATED",
    "BAG_UPDATE_DELAYED",
    "PLAYER_SOFT_INTERACT_CHANGED",
    "PLAYER_ENTERING_WORLD",
    "PLAYER_MONEY",
    "PLAYER_LOGOUT",
    "GET_ITEM_INFO_RECEIVED",
}

for _, ev in ipairs(EVENTS) do
    pcall(eventFrame.RegisterEvent, eventFrame, ev)
end

eventFrame:SetScript("OnEvent", function(_, event, arg1, arg2, ...)
    if event == "ADDON_LOADED" and arg1 == ADDON_NAME then
        C.Init()
        E.Init()
        Con.Build():Hide()
        U.Print("loaded. Type " .. U.Colors.gold .. "/sweep" .. U.Colors.endc .. " or open the Auction House.")

    elseif event == "AUCTION_HOUSE_SHOW" then
        EnsureAHToggleButton()
        E.OnAuctionHouseShow()
        if C.db and C.db.ui.autoShowWithAH then
            Con.Show()
        end

    elseif event == "AUCTION_HOUSE_CLOSED" then
        E.OnAuctionHouseClosed()
        if C.db and C.db.ui.autoShowWithAH then
            Con.Hide()
        end

    elseif event == "AUCTION_HOUSE_THROTTLED_SYSTEM_READY"
        or event == "AUCTION_HOUSE_THROTTLED_MESSAGE_SENT"
        or event == "AUCTION_HOUSE_THROTTLED_MESSAGE_QUEUED"
        or event == "AUCTION_HOUSE_THROTTLED_MESSAGE_RESPONSE_RECEIVED"
        or event == "AUCTION_HOUSE_THROTTLED_MESSAGE_DROPPED" then
        E.OnThrottleUpdate()

    elseif event == "COMMODITY_SEARCH_RESULTS_UPDATED" then
        E.OnCommoditySearchResultsUpdated(arg1)

    elseif event == "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED" then
        E.OnBrowseResultsUpdated()

    elseif event == "AUCTION_HOUSE_BROWSE_RESULTS_ADDED" then
        E.OnBrowseResultsAdded(arg1)

    elseif event == "COMMODITY_PRICE_UPDATED" then
        E.OnCommodityPriceUpdated(arg1, arg2)

    elseif event == "COMMODITY_PRICE_UNAVAILABLE" then
        E.OnCommodityPriceUnavailable()

    elseif event == "COMMODITY_PURCHASE_SUCCEEDED" then
        E.OnCommodityPurchaseSucceeded()

    elseif event == "COMMODITY_PURCHASE_FAILED" then
        E.OnCommodityPurchaseFailed()

    elseif event == "AUCTION_HOUSE_AUCTION_CREATED" then
        E.OnAuctionCreated()

    elseif event == "AUCTION_HOUSE_SHOW_ERROR" then
        E.OnAuctionHouseError()

    elseif event == "UI_ERROR_MESSAGE" then
        E.OnUIErrorMessage(arg1, arg2)

    elseif event == "OWNED_AUCTIONS_UPDATED" then
        E.OnOwnedAuctionsUpdated()

    elseif event == "BAG_UPDATE_DELAYED" then
        E.MarkBagsDirty()

    elseif event == "PLAYER_SOFT_INTERACT_CHANGED" then
        E.OnSoftInteractChanged(arg1, arg2)

    elseif event == "PLAYER_MONEY" or event == "PLAYER_ENTERING_WORLD" then
        if C.db and C.RecordGoldSample() then
            E.Notify()
        end
        if event == "PLAYER_ENTERING_WORLD" and C.db and ns.Popups and ns.Popups.RestorePopouts then
            ns.Popups.RestorePopouts()
        end

    elseif event == "PLAYER_LOGOUT" then
        if E.audioMuted then
            E.SetMuteOtherAudio(false)
        end

    elseif event == "GET_ITEM_INFO_RECEIVED" then
        if arg1 and arg2 and C.db then
            local entry = C.GetItemEntry(arg1)
            if entry then
                local info = U.GetItemInfoSafe(arg1)
                if info then
                    entry.name = info.name
                    entry.icon = info.texture
                    C.LearnKnownItem(arg1, info.name, info.texture)
                    E.Notify()
                end
            else
                local info = U.GetItemInfoSafe(arg1)
                if info and info.name then
                    C.LearnKnownItem(arg1, info.name, info.texture)
                end
            end
        end
    end
end)

-- Slash commands: /sweep and /sw
SLASH_SWEEP1 = "/sweep"
SLASH_SWEEP2 = "/sw"
SlashCmdList["SWEEP"] = function(msg)
    msg = U.Trim(tostring(msg or ""))
    local cmd, rest = msg:match("^(%S+)%s*(.*)$")
    cmd = (cmd or ""):lower()

    if cmd == "" or cmd == "toggle" then
        Con.Toggle()
    elseif cmd == "show" then
        Con.Show()
    elseif cmd == "hide" then
        Con.Hide()
    elseif cmd == "add" and rest ~= "" then
        local entry = C.AddItem(rest)
        if entry then
            E.SelectItem(entry.itemID)
            if C_Item and C_Item.RequestLoadItemDataByID then
                pcall(C_Item.RequestLoadItemDataByID, entry.itemID)
            end
        end
    elseif cmd == "release" then
        E.Release()
    elseif cmd == "ledger" then
        Con.Show()
        ns.Popups.ToggleLedger(SweepConsoleFrame)
    elseif cmd == "chart" then
        Con.Show()
        ns.Popups.ShowLedgerTab(SweepConsoleFrame, "chart")
    elseif cmd == "tools" then
        Con.Show()
        ns.Popups.ToggleTools(SweepConsoleFrame)
    elseif cmd == "export" then
        Con.Show()
        ns.Popups.ShowTextModal("Export Watchlist", C.ExportWatchlist(), SweepConsoleFrame)
    elseif cmd == "import" then
        Con.Show()
        ns.Popups.ShowTextModal("Import Watchlist / Auctionator", "", SweepConsoleFrame, "Import", function(txt)
            local a, sk = C.ImportWatchlist(txt)
            U.Print(string.format("Imported %d item%s (%d skipped).", a, a == 1 and "" or "s", sk))
            E.Notify()
        end)
    elseif cmd == "scale" and rest ~= "" then
        local sc = tonumber(rest)
        if sc and sc >= 0.7 and sc <= 1.4 then
            C.db.ui.scale = sc
            if SweepConsoleFrame then SweepConsoleFrame:SetScale(sc) end
            U.Print("UI scale set to " .. string.format("%.2f", sc))
        else
            U.Print("Usage: /sweep scale <0.7-1.4>")
        end
    elseif cmd == "reserve" then
        local val = U.ParseMoneyInput(rest)
        if val and val >= 0 then
            C.db.defaults.goldReserve = val
            U.Print("Gold reserve set to " .. U.FormatMoneyShort(val))
        else
            U.Print("Gold reserve: " .. U.FormatMoneyShort(C.db.defaults.goldReserve or 0))
        end
    elseif cmd == "cap" then
        local val = U.ParseMoneyInput(rest)
        if val and val >= 0 then
            C.db.defaults.sessionSpendCap = val
            U.Print("Session spend cap set to " .. (val > 0 and U.FormatMoneyShort(val) or "unlimited"))
        else
            local cur = C.db.defaults.sessionSpendCap or 0
            U.Print("Session spend cap: " .. (cur > 0 and U.FormatMoneyShort(cur) or "unlimited"))
        end
    elseif cmd == "group" and rest ~= "" then
        local gname, toggle = rest:match("^(%S+)%s*(.*)$")
        toggle = (toggle or ""):lower()
        local on = (toggle ~= "off" and toggle ~= "0" and toggle ~= "false")
        local n = C.SetGroupEnabled(gname, on)
        E.Notify()
        U.Print(string.format("Group '%s': %s (%d items)", gname or "", on and "ON" or "OFF", n))
    elseif cmd == "reset" then
        E.ResetSession()
        U.Print("Session stats reset.")
    elseif cmd == "autoshow" then
        C.db.ui.autoShowWithAH = not C.db.ui.autoShowWithAH
        U.Print("Auto-show with AH: " .. (C.db.ui.autoShowWithAH and (U.Colors.hit .. "ON") or (U.Colors.lost .. "OFF")) .. U.Colors.endc)
    elseif cmd == "sound" then
        local on = not C.db.defaults.soundOnHit
        C.db.defaults.soundOnHit = on
        C.db.defaults.soundOnBuy = on
        U.Print("Alert sounds: " .. (on and (U.Colors.hit .. "ON") or (U.Colors.lost .. "OFF")) .. U.Colors.endc)
    elseif cmd == "mute" then
        local on = not C.db.defaults.muteOtherAudio
        C.db.defaults.muteOtherAudio = on
        if E.ahOpen then
            E.SetMuteOtherAudio(on)
        elseif not on and E.audioMuted then
            E.SetMuteOtherAudio(false)
        end
        U.Print("Mute other audio at AH: " .. (on and (U.Colors.hit .. "ON") or (U.Colors.lost .. "OFF")) .. U.Colors.endc)
    elseif cmd == "roi" then
        local v = tonumber(rest)
        if v and v >= 1 and v <= 200 then
            C.db.defaults.targetMinROI = math.floor(v + 0.5)
            U.Print("Suggest target min ROI set to " .. C.db.defaults.targetMinROI .. "%")
        else
            U.Print("Suggest target min ROI: " .. tostring(C.db.defaults.targetMinROI or 20) .. "%")
        end
    elseif cmd == "suggest" then
        local shown = 0
        for _, e in ipairs(C.db.watchlist or {}) do
            if e.enabled then
                local sug = C.ComputeSuggestedMaxPct(e, E.GetItemState(e.itemID))
                if sug then
                    shown = shown + 1
                    U.Print(string.format("%s: cur %d%% -> %ssug %d%%%s (%s) · %s net ROI · %s [%s]",
                        e.name, e.maxPct or 75, U.Colors.gold, sug.suggestedPct, U.Colors.endc,
                        U.FormatMoneyShort(sug.suggestedMax), U.FormatPct(sug.estROI, true),
                        sug.reason, sug.confidence))
                end
            end
        end
        if shown == 0 then
            U.Print("No suggestions ready yet — set Floors or scan at the AH first.")
        end
    else
        U.Print("Commands: /sweep [show|hide|add <item>|ledger|chart|tools|export|import|scale <n>|reserve <g>|cap <g>|roi <pct>|suggest|group <name> <on|off>|sound|mute|release|reset|autoshow]")
    end
end
