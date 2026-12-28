# Sweep — Patch Notes

All notable updates to the **Sweep** commodity sniper console for World of Warcraft Forever (`Interface: 16001`).

---

## 2026-12-27 — `SUGGEST` Mode Toolbar Toggle (Auto-Scan + Auto-Apply)
- Added a **`SUGGEST`** mode toggle button directly next to **`AUTO-SCAN`** in the main console toolbar.
- Enabling **`SUGGEST`** automatically turns on **`AUTO-SCAN`**, runs an immediate suggestion pass on enabled items, and safely auto-applies ROI-driven `maxPct` updates after scans (rate-limited to once every `60s` per item, logging `TUNE` entries in the Live Feed).
- Hard guardrails remain enforced: respects **Target Min ROI %**, `suggestMinPct` (`40%`), `suggestHardMaxPct` (`85%`), and never overwrites items with an explicit Fixed Max price override.
- **Suggest math fixes:**
  - Uses dedicated per-tuning-window counters (`tuneChecks`, `tuneHits`, `tuneBuys`, `tuneLosts`) reset after every applied adjustment, preventing runaway `±2%` ratcheting on stale outcomes.
  - Switched `breakeven`, `roiMaxPrice`, `roiCeilingPct`, and `suggestedMax` to strict `math.floor(...)` (round down) so net ROI never dips slightly below `targetMinROI`.
  - Cold-start safety: before `suggestMinChecks` (`50`) scans are collected, `SUGGEST` only caps down if above your ROI ceiling instead of jumping straight up to the ceiling.

---

## 2026-12-27 — Suggest Mode (Conservative ROI-Driven `maxPct`)

*Rollback tag created prior to this change: `v1.1.0-pre-suggest` (`a2559b5`).*

### New Features
- **ROI-driven `maxPct` recommendations (`Core/Config.lua`, `Core/Engine.lua`):**
  - Calculates a conservative reference resale price using `min(Floor, 4H median)` (also capped by your actual `Avg Sell` when you've posted `>= 10` units below it), subtracts the 5% AH cut to find true break-even, and enforces your **Target Min ROI %** (`targetMinROI = 20%`).
  - Once an item hits `suggestMinChecks` (`50` scans), applies bounded `±2%` nudges for 0-hit items (up to ROI/hard cap), easy fills, or high lost rates (`>= 60%`).
  - Tracks per-item runtime `checkCount`, `buyCount`, and `lostCount` alongside `hitCount`.
  - Never modifies your prices automatically — strictly recommend + one-click **Apply**.
- **UI & Slash Commands (`UI/Popups.lua`, `Main.lua`):**
  - Added a **`SUGGESTION`** strip with one-click **`Apply`** inside the Item Settings popup (fills `Max % of floor` and clears fixed override; you still click `Save` to confirm).
  - Added **`Target ROI %`** input to **`TOOLS`**.
  - Added **`/sweep roi <pct>`** and **`/sweep suggest`** (prints recommendations for all enabled watchlist items).

---

## 2026-12-27 — Floating Fantasy Buy-Alert Popup

### New Features
- **Floating Buy-Alert Popup (`SweepBuyPopup` in `UI/Popups.lua`, `Core/Config.lua`):**
  - Automatically pops up in a draggable Warcraft gold-framed banner during the 2-tap snipe loop so you never miss when to buy.
  - **Tap 1 (`DEAL SPOTTED — TAP 1 OF 2`):** Pulsing burnished gold glow, gem `[1]` lit gold, deal qty/price/est. net profit, clickable **`GET PRICE [KEY]`** button, and **`Skip`** button.
  - **Tap 2 (`QUOTE LOCKED — TAP 2 OF 2`):** Faster pulsing emerald enchant glow (shifts amber with **`PRICE ROSE [!]`** if quote rose above scan total), both gems `[1][2]` lit emerald, confirmed total, clickable **`BUY NOW [KEY]`** button, and **`Cancel`** button.
  - Stays smoothly visible during `Verifying Price...` and `Sealing Purchase...`, with a draining countdown bar along the bottom tied to `hitTimeout` / `confirmTimeout`.
  - Saves dragged position in `SweepDB.ui` and can be toggled on/off via **`Buy Alert Popup`** in **`TOOLS`**.
- **Alert ding sounds (`Core/Engine.lua`, `Main.lua`):** Plays crisp Warcraft dings on the `"Master"` channel — `READY_CHECK` (`8960`) when the popup appears (`Tap 1`), `TELL_MESSAGE` (`3081`) when the quote locks (`Tap 2`), and `LOOT_WINDOW_COIN_SOUND` (`120`) on purchase. Toggle anytime with `/sweep sound`.
- **Mute other audio at AH (`Core/Engine.lua`, `Main.lua`, `UI/Popups.lua`):** Like BetterFishing, caches and mutes `Music`, `Ambience`, `Dialog`, `PetSounds`, and `SFX` while the AH is open, keeping only the `"Master"` channel active (including `Sound_EnableSoundWhenGameIsInBG = 1`) so only Sweep's alert dings come through — even when alt-tabbed. Automatically restores all CVars on `AUCTION_HOUSE_CLOSED`, `PLAYER_LOGOUT`, and crash recovery on next load. Toggle via **`Mute Other Audio at AH`** in **`TOOLS`** or `/sweep mute`.

---

## 2026-12-27 — Full Feature Upgrade Pack (5 Commits)

### Step 1: Safety Caps, Adaptive Scanning & Floor Drift (`9820d9f`)
- Added **Gold Reserve** (`goldReserve`) and **Session Spend Cap** (`sessionSpendCap`) enforced in `EvaluateCommodityResults` and `OnCommodityPriceUpdated`.
- Added **Adaptive Priority Scanning** (`adaptiveScan`) that backs off on zero-supply items so active items scan faster.
- Added **Floor Drift Warning** (`[!]` badge on watchlist rows when recent `1H` median / low drifts past `floorDriftPct` from a manual Floor).
- Added two-step **`Confirm?`** safety (auto-disarms after 3s) on all `Clear` / `Reset` buttons.
- Fixed `C.Init()` to bind `C.db = SweepDB` before seeding fresh watchlists.

### Step 2: `Avg Buy`, SMA Trend, Execution Markers & Saved Pop-Outs (`705b50e`)
- Added persistent quantity-weighted **`buyStats[itemID]`** (with one-time backfill from existing `SweepDB.ledger` `BUY` entries).
- Added sky-blue **`Avg Buy`** line + **`B <price>`** pill tag (4-tag anti-overlap across `F`, `M`, `S`, `B`) and true net flip spread in chart footer.
- Added **`SMA`** (5-period moving average overlay) toggle, **`Mkrs`** (`B`/`S` execution markers on candles) toggle, and **`Keep`** toggle to save & restore pop-out chart layouts across `/reload`.

### Step 3: POST Scrolling, `Post Next`, Undercut Scanner & Quick Cancel (`ca6b3d3`)
- Added mousewheel scrolling on the **POST** tab (no 10-item cap).
- Added **`Post Next`** one-click posting button and **`Undercuts`** scanner (`QueryOwnedAuctions` / `OWNED_AUCTIONS_UPDATED`) displaying active listing count/value, `[UC]` badges, and one-click **`Cxl`** cancel buttons.

### Step 4: Per-Item Profit Leaderboard & CSV Export (`d3ce3cf`)
- Added **`Items`** toggle inside **`PROGRESS`** showing a sortable per-item profitability leaderboard (`Profit`, `ROI`, `Qty`, `Spread`).
- Added reusable copy/paste modal (`P.ShowTextModal`) and **`Export CSV`** buttons for Ledger transactions, Gold history, and the Leaderboard.

### Step 5: Groups, Sorting, Quick Actions, Import/Export, Minimap & Scale (`03c2993`)
- Added **`Group`** field in Item Settings, **`sort:`** cycle button (`manual` / `discount` / `hit` / `name`) in the watchlist header, and right-click quick actions menu (`Settings`, `Open Chart`, `Pop Out Chart`, `Pause/Enable Item`, `Remove`).
- Added **`TOOLS`** header button & popup for **Gold Reserve**, **Session Cap**, **Floor Drift %**, **UI Scale**, **Adaptive Priority Scan**, **Watchlist Groups** toggle, and **`SWEEP1` / Auctionator Import & Export**.
- Added draggable **Minimap button** (`SweepMinimapButton`: left-click console, right-click Ledger).
- Added slash commands: `/sweep tools`, `/sweep export`, `/sweep import`, `/sweep scale`, `/sweep reserve`, `/sweep cap`, and `/sweep group`.

---

## 2026-12-27 — Avg Sell Price Line on Candlestick Charts

### New Features
- **Persistent average sell price tracking (`Core/Config.lua`, `Core/Engine.lua`):** Stores quantity-weighted per-item sell/post averages in `SweepDB.sellStats[itemID]` whenever `AUCTION_HOUSE_AUCTION_CREATED` fires (with one-time backfill from existing `SweepDB.ledger` `POST` entries).
- **`AVG SELL` chart overlay (`UI/Popups.lua`):**
  - Adds a violet horizontal **Avg Sell** line and right-axis **`S <price>`** pill tag to both the Ledger **`CHART`** tab and all popped-out chart windows.
  - Auto-scales the Y-axis to include `Avg Sell` and resolves vertical tag overlaps cleanly across all three pills (`F`, `M`, `S`).
  - Shows **`vs Avg Sell`** in candle hover tooltips, **`Sell`** in the legend, and **`Sell: <price> (x<qty>)`** in the chart footer strip.
- **Cleanup:** Removed duplicated init blocks previously inside `EnsureDayBucket` and `RecordPriceSample` in `Core/Config.lua`.
- **Safer button placement (`UI/Popups.lua`):** Moved `Clear Log` / `Reset Stats` / `Reset Gold` / `Clear Chart` in the Ledger and `Clear Chart` in pop-out chart windows from next to the top-right `X` close button down to a dedicated bottom-left footer bar.

---

## 2026-12-27 — Multi-Window Pop-Out Candlestick Charts

### New Features
- **Pop-out chart windows (`UI/Popups.lua`):** Added a **`Pop Out`** button to the Ledger **`CHART`** tab so you can detach multiple independent, movable live candlestick chart windows (pooled up to 12 windows, cascading diagonally so none stack directly on top of each other).
- **Per-window controls:** Each pop-out window has its own item switcher (`<` / `>`, right-click pill for item settings), timeframe buttons (**`15M` / `1H` / `4H` / `1D`**), **`Scan`**, **`Clear`**, **`X`**, and a **`Clone`** button that spawns another window on the next timeframe (`15M → 1H → 4H → 1D`).
- **Always-live updates:** `P.RefreshLedger()` refreshes all visible pop-out windows even when the main Ledger window is closed, and clicking/dragging a pop-out brings it to the front.

---

## 2026-12-27 — Add-Item Search Autocomplete Dropdown

### New Features
- **Upward autocomplete dropdown (`UI/Console.lua`):** Typing in the bottom **Add item** box now opens a matching-items dropdown (up to 8 rows) with icons, gold-highlighted matched letters, and `watching` / `in bags` / `#itemID` badges.
- **Keyboard & mouse support:** Supports `Up` / `Down` arrows to select, `Tab` to autocomplete into the input, `Enter` or click to add immediately, and `Escape` to dismiss.
- **Persistent multi-source item index (`Core/Config.lua`):** Stores up to 1,500 known items in `SweepDB.knownItems`, seeded from your watchlist, ledger, bags, `GET_ITEM_INFO_RECEIVED`, and Auction House browse results. Escapes Lua pattern characters safely when matching word starts and ranks exact → prefix → word-start → ID-prefix → substring.
- **Live AH browse lookup (`Core/Engine.lua`, `Main.lua`):** Listens to `AUCTION_HOUSE_BROWSE_RESULTS_UPDATED` / `AUCTION_HOUSE_BROWSE_RESULTS_ADDED` to harvest real WoW Forever items automatically. Typing 2+ characters while the AH is open schedules a debounced `SendBrowseQuery` (0.35s) and briefly yields background auto-scan so live matches appear promptly.

---

## 2026-12-27 — Candlestick Chart Tab & Posting Fixes

### New Features
- **`CHART` tab in Ledger (`UI/Popups.lua`):** Expanded `SWEEP LEDGER` to 5 tabs (`HISTORY`, `PROGRESS`, `BEST TIMES`, `GOLD`, `CHART`), also accessible via `/sweep chart`.
- **Day-trader candlestick graph:**
  - Persistent OHLC candlesticks (`SweepDB.priceCandles`) recorded on every AH scan, with **`15M`**, **`1H`**, **`4H`**, and **`1D`** timeframes (rolled up from 15-minute base buckets + 90-day daily ring).
  - Horizontal **Floor** line (gold, with right-axis pill tag `F <price>`) and **Max Buy** line (teal, with `M <price>` tag) plus a translucent green **buy zone** band underneath `Max`.
  - Bullish (emerald) / bearish (crimson) candle bodies & wicks, yellow under-max dip markers, live **OHLC** readout header, right-side price grid, and hover tooltips (Open/High/Low/Close, `%` vs Floor, Low `%` vs Max, scan volume, supply depth, buy-zone peak).
  - Aligned **Scan Activity & Buy-Zone Dips** volume bar sub-chart underneath.
  - `<` / `>` item switcher (right-click item pill for settings), per-item **`Scan`** button, and **Clear Chart** button.

### Posting Fixes
- **Surfaced `UI_ERROR_MESSAGE` errors (`Main.lua`, `Core/Engine.lua`):** Blizzard reports `PostCommodity` rejections via `UI_ERROR_MESSAGE`; Sweep now clears `pendingPost` and prints the exact rejection reason instead of timing out silently after 8s.
- **Confirmation dialog support:** Calls `AuctionHouseFrame.CommoditiesSellFrame:CachePendingPost(...)` when `PostCommodity` returns `needsConfirmation = true`.
- **Commodity detection & safety:** `GetBagPostCandidates()` now checks `C_AuctionHouse.GetItemCommodityStatus(loc)` (falling back to `stackCount > 1`) and wraps `C_Item.IsBound(loc)` in `pcall`.

---

## 2026-12-27 — Ledger Gold Earned Tab & Graph

### New Features
- **`GOLD` tab in Ledger (`UI/Popups.lua`):** Expanded `SWEEP LEDGER` to 4 tabs (`HISTORY`, `PROGRESS`, `BEST TIMES`, `GOLD`), sharing the `7D` / `14D` / `30D` / `ALL` timeframe selector.
- **KPI cards:** Displays **Total Gold** (account-wide with current char/alt count or all-time net), **Gold Earned** (total positive gold deltas with net & spent), and **Avg Earned / Day** (with best day highlight).
- **Total Gold Over Time graph:** Smooth shaded area + connected golden trend line (`CreateLine()`) with auto-scaled Y-axis gold labels, gridlines, highlighted data dots, and per-day hover tooltips (balance, earned, spent, net, high/low).
- **Daily Gold Earned bar chart:** Emerald bars with gold caps and peak label showing daily gross gold gains and hover tooltips.
- **Account-safe tracking (`Core/Config.lua`, `Main.lua`):** Records gold on `PLAYER_ENTERING_WORLD` and `PLAYER_MONEY` into `SweepDB.goldChars` and `SweepDB.dailyGold` (365-day cap). First-time alt logins adjust the baseline without counting as fake earned gold. Includes a **Reset Gold** button.

---

## 2026-12-27 — Mailbox Helper Button & Keybind

### New Features
- **`MAIL` header button (`UI/Console.lua`):** Turns on **Minimap Mailbox tracking** (`C_Minimap.SetTracking`) and **Soft-Target Interact** (`SoftTargetInteract = 3`, `SoftTargetInteractArc = 2`, `SoftTargetIconGameObject = 1`, `SoftTargetIconInteract = 1`, raising `SoftTargetInteractRange` to at least `30` without shrinking higher values).
- **Live range detection (`Core/Engine.lua`, `Main.lua`):** Listens to `PLAYER_SOFT_INTERACT_CHANGED` and guards against secret values; when a mailbox is soft-targeted in front of you, the `MAIL` button turns green and displays your bound **Interact With Target** key (e.g. `MAIL [F]`) so a single keypress opens it.
- **Keybind support (`Bindings.xml`, `Main.lua`):** Added **`Mailbox Helper (Track & Soft-Interact)`** (`SWEEP_MAIL`) under **Options → Keybindings → Sweep**.
- **Tooltip & combat safety:** Hovering `MAIL` shows both the `SWEEP_MAIL` and `INTERACTTARGET` keybinds; CVar changes are skipped safely during combat lockdown.

---

## 2026-12-27 — Ledger Progress Over Time & Best Scan Times

### New Features
- **3-Tab Ledger Window (`UI/Popups.lua`):** Expanded `SWEEP LEDGER` into `HISTORY`, `PROGRESS`, and `BEST TIMES` tabs, with a compact `Best: ...` badge in the header.
- **Progress Over Time (`PROGRESS` tab):**
  - Timeframe selector: **`7D`**, **`14D`**, **`30D`**, and **`ALL`**.
  - Summary metrics for Net Est. Profit (after 5% AH cut), Avg/Active Day, Spent, ROI %, Buys, Scans, Hits, Active Days, and Best Day.
  - **Daily Est. Profit** bar chart (green positive / red negative around a dynamic zero line) with per-day hover tooltips.
  - **Cumulative Est. Profit** chart showing your running total over time with gold cap highlights and hover tooltips.
  - **Recent Active Days** breakdown table.
- **Best Time of Day to Scan (`BEST TIMES` tab):**
  - Automatically tracks local-hour (`0–23`) scans, hits, nears, buys, quantity bought, spent, and net profit as you play.
  - Highlights **Best Hour**, **Best 2-Hour Window** (wrapping midnight), and **Current Hour** status (`Above avg`, `Below avg`, or `Warming up`).
  - **24-Hour Scan Performance** bar chart with toggle between **`Hit Rate`** (empirical-Bayes smoothed so tiny samples don't outrank strong hours) and **`Profit`**, average reference line, current-hour marker, and rich hover tooltips.
  - **Top 3 Hours** ranked list with confidence labels (`warming up`, `low data`, `good data`, `high conf`).
  - Context-aware **Reset Stats** button to wipe hourly/daily stats independently from clearing the transaction log.

### Persistence & Data Helpers
- Added `SweepDB.hourlyStats` (`0..23`) and `SweepDB.dailyStats` (`YYYY-MM-DD`, capped at 365 days) in `Core/Config.lua` so progress and best-time history persist even after the 500-entry rolling ledger rotates.
- Added one-time backfill from existing `SweepDB.ledger` entries on init so historical buys show up immediately.
- Added time/formatting helpers (`LocalHour`, `DateKey`, `FormatHourShort`, `FormatHourRange`, `FormatDateShort`) in `Core/Util.lua`.
- Wired scan, hit, near, buy, and post recording into `Core/Engine.lua`.

### Verification
- `luac -p` syntax check passed across all Lua files.
- Mock-API unit tests verified daily progress aggregation, cumulative totals, midnight-wrapping 2-hour window scoring, empirical-Bayes hit-rate smoothing, and one-time ledger backfill.

---

## 2026-12-27 — Sniper & Posting Hardening (`3a56429`)

### Sniper Fixes & Safeguards
- **Fixed purchase hijacking from stray search events:** `COMMODITY_SEARCH_RESULTS_UPDATED` is now only processed when Sweep is actively scanning that exact item (`E.state == E.STATE_SCANNING and E.searchItemID == itemID`). Late responses or manual AH browses can no longer overwrite an active `HIT` or `CONFIRM` quote.
- **Stronger price guard on quotes:**
  - Rejects invalid (`0` / missing) `unitPrice` or `totalPrice` quotes instead of treating `0 <= Max` as valid.
  - Verifies Blizzard's returned `unitPrice`, the computed average unit price, and `totalPrice <= max * qty`.
  - Flags **`[!]`** on the `BUY` button and logs `[+X vs scan]` in the status line if the server quote is higher than the scanned book total while still under `Max`.
- **Sorted search evaluation:** Search results are sorted ascending by unit price before computing `observedFloor` and sweep quantities, protecting against unsorted responses if `Enum.AuctionHouseSortOrder.Price` is unavailable.
- **Smoothed `observedFloor`:** Switched the fallback floor from an unsmoothed 25th-percentile overwrite to a smoothed **50th-percentile (median)** using EMA (`alpha = 0.25`) with `[0.5x, 2.0x]` outlier clamping, preventing single-scan dumps or buyout spikes from distorting prices.
- **Auto-expiring prompts & cleaner timeouts:**
  - Added configurable `hitTimeout` (`20s`) and `confirmTimeout` (`20s`) in `Core/Config.lua` so unclicked `HIT` / `CONFIRM` prompts expire and resume scanning instead of stalling indefinitely.
  - `AUCTION_HOUSE_CLOSED` now cancels any pending commodity purchase via `CancelCommoditiesPurchase()`.
  - Timeout handlers wait one tick before resuming auto-scan so cancel calls finish cleanly.
  - Timed-out `BUYING` attempts retain purchase context briefly (`15s`) so a lagged `COMMODITY_PURCHASE_SUCCEEDED` still logs to the Feed and Ledger instead of being misreported as `LOST`.
- **Lock-on cap enforcement:** `LOST` and `GONE` outcomes now increment `lockAttempts` so recurring bait listings can't hold a lock past `lockMaxAttempts`.
- **Net profit estimate:** Session and Ledger estimated profit now subtract the standard **5% Auction House cut**.

### Posting Mode Fixes
- **Fixed `Post floor %` math:** Removed the hidden `* 0.85` multiplier on `minFloor`. Setting `Post floor % = 100` now strictly clamps posts to `100%` of Floor (and snaps to `minFloor` instead of blindly jumping to `floor`).
- **Confirmed posting flow:**
  - Respects `IsThrottledMessageSystemReady()` before calling `C_AuctionHouse.PostCommodity`.
  - Blocks duplicate posts while one is pending (`E.pendingPost`).
  - Handles the `needsConfirmation` boolean return value when Blizzard prompts a confirmation dialog.
  - Logs `POST` entries to the Live Feed and Ledger only after `AUCTION_HOUSE_AUCTION_CREATED` fires; clears cleanly on `AUCTION_HOUSE_SHOW_ERROR`, `Release()`, or timeout (`8s` normal, `30s` awaiting dialog).
- **Safer, cached bag scanning:**
  - Skips bound, locked, and non-commodity items (so `PostCommodity` won't grab a bound/locked stack or non-stackable gear).
  - Caches bag candidates and refreshes on `BAG_UPDATE_DELAYED`, AH open, auction creation, watchlist updates, or **Refresh Bags**, instead of rescanning all bags every `0.25s`.
- **Silent per-item scans in POST mode:** Clicking `Scan` on a POST row updates its market price and history without switching modes or triggering a buy `HIT`.

### UI & Controls
- **POST mode header controls:** Added a **Cut:** (copper undercut) input and a **`12h` / `24h` / `48h`** duration toggle button.
- **POST mode row improvements:** Added a per-item **`Scan`** button plus price source/age indicators (`low 12s`, `floor cap`, `floor/seen`, etc.).
- **Active Target floor source tags:** Now displays `(seen)` and `(cached)` in addition to `(Auctionator)` and `(TSM)`.
- **Documentation:** Updated [README.md](README.md) to match the current gold/teal/red bar-chart cap colors, 5% AH cut in profit estimates, prompt timeouts, and new POST controls.

### Files Changed
- `Core/Config.lua`
- `Core/Engine.lua`
- `Main.lua`
- `UI/Console.lua`
- `README.md`

### Verification
- `luac -p` syntax check passed on all Lua files.
- Headless mock-API tests (`test_engine.lua`) passed for sorting, stray-event hijack protection, price-guard edge cases, confirm/buy timeouts, 5% net profit math, `observedFloor` smoothing/clamping, bag filtering, exact `postFloorPct` clamping, `AUCTION_HOUSE_AUCTION_CREATED` gating, `Release()`, and silent POST-mode scans.

---

## 2026-12-27 — Initial Repository Baseline (`9c0ec6b`)
- Saved the existing Sweep `v1.0.0` addon files to `git@github.com:itspaul-a/Sweep.git`.
- Includes the core commodity sniper engine, 2-tap buying flow, Auctionator/TSM price lookup, warm Warcraft gold/bronze UI, bar charts, watchlist, live feed, item settings popup, ledger, POST tab, keybindings, and slash commands.
