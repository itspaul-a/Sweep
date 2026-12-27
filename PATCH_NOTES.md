# Sweep — Patch Notes

All notable updates to the **Sweep** commodity sniper console for World of Warcraft Forever (`Interface: 16001`).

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
