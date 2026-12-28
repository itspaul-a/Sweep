# Sweep — Commodity Sniper Console

A lightweight commodity Auction House sniper console for **World of Warcraft Forever** (`Interface: 16001`).

**Sweep** continuously scans a watchlist of stackable (commodity) items and guides you through a fast, safe 2-tap buying flow whenever listings drop below your target price.

<p align="center">
  <img src="docs/images/console.png" alt="Sweep Sniper Console" width="760">
</p>

## Screenshots

| Candlestick Chart (`CHART`) | Ledger History (`HISTORY`) |
| :---: | :---: |
| <img src="docs/images/chart.png" alt="Sweep Candlestick Chart" width="420"> | <img src="docs/images/ledger-history.png" alt="Sweep Ledger History" width="420"> |
| **OHLC candles with `Avg Sell`, `Floor`, `Max Buy`, `Avg Buy`, `SMA`, and `B`/`S` markers** | **Transaction history with net estimated profit (after 5% AH cut), ROI, and CSV export** |

<p align="center">
  <img src="docs/images/best-times.png" alt="Sweep Best Times to Scan" width="560"><br>
  <em><strong>Best Times to Scan:</strong> Automatically tracks local-hour hit rates &amp; profits to highlight your best hour and 2-hour window</em>
</p>

## Compatibility

- **Client:** WoW Forever (`## Interface: 16001`)
- **API:** Modern `C_AuctionHouse` commodity API with full copper precision, `separateOwnerItems = true` (skips your own auctions), and throttling via `C_AuctionHouse.IsThrottledMessageSystemReady()`
- **Optional Integrations:** `Auctionator` and `TradeSkillMaster` (`DBMarket`) for automatic Floor market-price lookups

## Quick Start

1. Open the Auction House — **Sweep** auto-opens (or click the **SWEEP** button on the AH frame, or type `/sweep` / `/sw`).
2. Right-click any watchlist row (or click its gear icon) to configure:
   - **Floor override:** Normal market price (e.g., `4s96c`, `1g25s`). Leave blank (`0`) for auto (Auctionator → TSM → lowest 25th-percentile price seen on the AH).
   - **Max % of floor:** Highest price you're willing to pay as a percentage of Floor (e.g., `75`% of `4s96c` = `3s72c`).
   - **Fixed Max price:** Optional hard copper cap instead of a percentage (`0` to use `Max %`).
   - **Target qty (`X/N`):** Displayed depth denominator (`Under max X/N`).
   - **Min trigger qty:** Minimum units priced `<= Max` required to trigger a `HIT`.
   - **Max sweep qty:** Maximum units Sweep will buy in a single purchase.
   - **Tag:** Optional label (e.g., `bank`) shown on the watchlist row, live feed, and ledger.
   - **Post floor %:** Safety floor percentage used by **POST** mode.
3. Add items from the bottom **Add item** box using an item **name** (with a live autocomplete dropdown), **itemID**, or **Shift-click** link. Use the checkboxes to toggle individual items on or off.
   - As you type, the dropdown matches your bags, watchlist, ledger, and cached Auction House browse results (with gold substring highlighting, `watching` / `in bags` tags, `Up`/`Down`/`Tab`/`Enter` keyboard navigation, and automatic debounced AH browse lookup while the AH is open).

## The 2-Tap Snipe Loop

Because WoW requires a hardware click or keypress to confirm commodity purchases, Sweep automates scanning and leaves the buy triggers to you:

1. **Scan (`AUTO-SCAN`):** Cycles through enabled watchlist items respecting Blizzard's throttle. Tracks depth (`Under max`, `within 5%`, `within 10%`), rolling latency (`search`, `price`, `buy` ms), and bar-chart history.
2. **Hit:** When total quantity priced `<= Max` meets your **Min trigger qty**, Sweep plays a ping, logs `HIT sweep: ...` in the **LIVE FEED**, and highlights the top action button (`GET PRICE: ...`).
3. **Tap 1 — Get Price:** Click the action button (or press your keybind) to call `C_AuctionHouse.StartCommoditiesPurchase`. The button shows `Getting price...`.
   - **Safety guard:** When the server returns the real copper-precision price, Sweep verifies that it is still `<= Max` and within your gold. If the price jumped or sold out, it **auto-cancels**, logs `GONE`, and resumes scanning.
4. **Tap 2 — Buy:** If the quote passes the check, the button turns green (`BUY ...`). If the quoted total rose above the scan total (while still `<= Max`), `[!]` is shown so you can double-check before confirming. Click or press again to call `C_AuctionHouse.ConfirmCommoditiesPurchase`. Successful buys are logged in the **LIVE FEED** and saved to the **LEDGER** with estimated net profit vs. Floor (after the 5% AH cut). Unclicked `HIT` and `CONFIRM` prompts auto-expire after 20s and resume scanning.

## Controls & Modes

- **Keybindings (recommended):** Bind **Options → Keybindings → Sweep**:
  - **Action:** Get Price / Confirm Buy (double-tap one key to snipe fast)
  - **Release:** Cancel pending purchase and clear lock
  - **Toggle:** Show or hide the Sweep console
  - **Mailbox Helper:** Enable minimap mailbox tracking and soft-target interact
- **MAIL:** Header button that turns on minimap mailbox tracking and WoW's soft-target interact (`SoftTargetInteract = 3` with GameObject icons). When you face a mailbox in range, the button lights up green with your bound **Interact With Target** key (e.g., `MAIL [F]`) so one keypress opens it.
- **Release:** Cancels any pending price quote/purchase and unlocks the active item.
- **AUTO-SCAN:** Continuously rotates through enabled watchlist items.
- **SKIP SCAN:** While idle, pressing Action jumps straight to a `StartCommoditiesPurchase` quote on the selected item without waiting for a browse scan.
- **LOCK ON:** Keeps re-scanning the item you just hit (up to `LOCKED x/8`) so you can catch follow-up cheap listings before rotating away.
- **POST:** Switches the console to scan your bags for unlocked, non-bound watched commodities and post them via `C_AuctionHouse.PostCommodity` with copper precision (using last seen low minus **Cut**, clamped to your **Post floor %**, or Floor). Supports mousewheel scrolling, **`Post Next`**, **`Undercuts`** scan (via `QueryOwnedAuctions`) with one-click **`Cxl`** cancel on undercut items, **Cut** (undercut) input, **`12h` / `24h` / `48h`** duration toggle, and per-item **`Scan`**. Posts are logged to the Feed/Ledger once `AUCTION_HOUSE_AUCTION_CREATED` confirms them.
- **TOOLS:** Opens the Tools & Safety popup for **Gold Reserve**, **Session Spend Cap**, **Floor Drift %**, **UI Scale**, **Adaptive Priority Scan**, **Watchlist Groups** toggle, and **Import / Export** (`SWEEP1` and Auctionator shopping list strings).
- **Minimap Button:** Left-click toggles the console, right-click toggles the Ledger, drag to reposition around the minimap.
- **LEDGER:** Opens the 5-tab analytics window saved in `SweepDB`:
  - **HISTORY:** Scrollable buy/post transaction log with net estimated profit (after the 5% AH cut), ROI, and **Export CSV**.
  - **PROGRESS:** `7D` / `14D` / `30D` / `ALL` daily and cumulative net profit charts with hover tooltips, a recent-days breakdown, **Items** per-item profit leaderboard (`Profit` / `ROI` / `Qty` / `Spread`), and **Export CSV**.
  - **BEST TIMES:** Automatically tracks scans, hits, buys, and profit by local hour (`0–23`), highlighting your best hour, best 2-hour window, and a 24-hour Hit Rate / Profit chart with confidence indicators.
  - **GOLD:** Tracks total account gold and actual gold earned over time (`PLAYER_MONEY`), with a balance area/line graph, daily gold earned bars, **Export CSV**, and `7D` / `14D` / `30D` / `ALL` views.
  - **CHART:** Day-trader style OHLC candlestick chart for every watchlist item across **`15M` / `1H` / `4H` / `1D`** timeframes, showing live **Floor** (gold), **Max Buy** (teal), **Avg Buy** (sky-blue), and **Avg Sell** (violet) levels, **SMA(5)** trend line toggle, **`B`/`S` execution markers** toggle, true flip spread, shaded buy zone, scan-activity volume bars, dip markers, and hover OHLC tooltips. Use **Pop Out** / **Clone** for multiple independent live windows, and **Keep** to restore layouts across `/reload`. Also accessible via `/sweep chart`.
- **Two-step reset safety:** Destructive buttons (`Clear Log`, `Reset Stats`, `Reset Gold`, `Clear Chart`) sit in the bottom-left footer away from `X` and require a second click (`Confirm?`) within 3s.

## Reading the Console

- **Bar charts:** Gray (no deal), green (`HIT`), yellow (`NEAR`, within 5% above Max), orange (`CLOSE`, within 10% above Max). Top caps mark `HIT` (gold), `BUY` (teal/cyan), or `LOST`/`GONE` (red).
- **Live Feed (newest on top):**
  - `HIT` — deal found under Max
  - `BUY` — purchase succeeded
  - `GONE` — listing vanished or jumped above Max before the price quote returned
  - `LOST` — purchase failed (someone bought it first)
  - `POST` — item listed from bags

## Slash Commands

| Command | Action |
|---|---|
| `/sweep` or `/sw` | Toggle the sniper console |
| `/sweep show` / `hide` | Show or hide the console |
| `/sweep add <item>` | Add an item by name, itemID, or link |
| `/sweep ledger` | Open the Ledger window |
| `/sweep chart` | Open the Ledger directly on the Candlestick Chart tab |
| `/sweep tools` | Open the Tools & Safety popup |
| `/sweep export` / `import` | Open Watchlist Export / Import modal |
| `/sweep scale <0.7-1.4>` | Set console UI scale |
| `/sweep reserve <gold>` | Set minimum gold reserve (never spend below this) |
| `/sweep cap <gold>` | Set session spend cap (`0` = unlimited) |
| `/sweep group <name> [on\|off]` | Toggle all watchlist items in a group |
| `/sweep release` | Cancel pending purchase and release lock |
| `/sweep reset` | Reset current session stats |
| `/sweep autoshow` | Toggle auto-open/close with the Auction House |

## Saved Variables

- `SweepDB` (account-wide): watchlist, mode toggles, UI position/scale, defaults, and ledger history
- `SweepCharDB` (per-character): reserved for character-specific data

## Tips

- The default starter watchlist ships with 6 sample items set to `manualFloor = 0`. Either let Auctionator/TSM/live scans populate their Floors or right-click each item to set your own Floor price before sniping.
