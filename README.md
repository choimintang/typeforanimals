# Hunt Hub

Fast, event-driven, server-synced automation hub for **Type for Animals**.

### Stable (`main`)
```lua
loadstring(game:HttpGet("https://raw.githubusercontent.com/choimintang/typeforanimals/refs/heads/main/source.lua"))()
```

### Testing (`dev`)
```lua
loadstring(game:HttpGet("https://raw.githubusercontent.com/choimintang/typeforanimals/refs/heads/dev/source.lua"))()
```

---

## Highlights (v2.0.0)
- **Event-Driven Turbo Engine:** Zero-poll wakeups on pet spawns (`HerdView.ChildAdded`), server replies (`HerdKill` / `HerdRefused`), `ScopePoints`, `TypingHunt`, `EggState`, and `Money` updates, paired with O(1) hot-path caches and adaptive shot cadence.
- **Verified TypeHunt Single-Send:** Clears stale box text for `AutoEnter`, verifies `startEnter` (`rootPart.Anchored` / `lens.Visible`), and waits for authoritative server acceptance so words are never double-sent.
- **Live Server-Driven Updates:** Automatically discovers open areas, rarities, sizes, mutations (including special/event mutations from `Pets.Mutations`), Index creatures, and upgrade caps directly from `ReplicatedStorage.Shared` and `workspace.Stages`.
- **Strict Scope Area & Smart Priority:** Hunt strictly within your selected Scope Area with full 3-lane coverage (including Lane 3's `1.5x` rare rate) and 6 ranking modes defaulting to the game's exact `Pets.cash` value formula.

---

## Tabs

- **Hunt**
  - **Live Dashboard:** Diff-checked **Status**, live **Catches/min**, **Typed count**, **Session Uptime**, adaptive shot margin (`+ms`), and **Best / Last Catch** with exact `$cash/s`.
  - **Automation:** **Auto Cycle (Train + Hunt)**, **Auto Train**, and **Auto Hunt** (3-way mutually exclusive), plus **Auto Hunt Event (Stop Train)** (ON by default; detects `Ruby Moon` & weather events, pauses train/cycle, sets `Scope Area` to `Max (Auto)`, respects filters, and restores your previous area afterward).
  - **Cycle Timers:** `Train Duration (sec)` & `Hunt Duration (sec)` (`5`–`3600`s, accepts `s`/`m` suffixes).
  - **Target Filters:**
    - **Min Rarity:** Live from `Eggs.TierOrder` (`Any` or minimum tier+).
    - **Min Size:** Live from `Luck.Sizes` (`Any`, `Normal`, `Big`, `Large`, `Huge`, `Massive`, `Gigantic`, `Colossal`, `Titanic`, plus future tiers).
    - **Mutations (Multi):** Live merge of `Luck.Mutations` + `Pets.Mutations` (empty = all) + live `Active Mutations:` label.
    - **Target Priority:** `Best Cash (Game Value)` *(default)*, `Best Odds (Rarest)`, `Rarity > Size > Mutation`, `Rarity > Mutation > Size`, `Mutation > Rarity > Size`, `Size > Rarity > Mutation`.
  - Legit `Humanoid:MoveTo` navigation with raycast wall-aware AFK station exit & tangent detour, verified single-submit TypeHunt handling, adaptive cooldown backoff, and auto cutscene skip.
- **Index**
  - **Index Progress:** Event-driven progress status (`unlocked/total | area (left: missing names)`).
  - **Automation:** **Auto Complete Index** (dynamically discovers all open stages & creatures from server modules, skips `Mystery`/`Scaled`/`Event`, switches `Scope Area` to the first incomplete unlocked stage, and advances automatically).
- **Pets**
  - **Pet Status:** Live equipped/total count & equip countdown.
  - **Automation:** Instant event-driven **Auto Equip Best** (equips immediately on `EggState` when a stronger pet enters top slots) and fast batched **Auto Sell (Keep Top/Equipped)** (ranks via `Shared/Pets`, protects equipped, limited, locked/favorited, and top upgrade pets).
  - **Scope Area:** **Target Area** dropdown showing only open/displayed areas (hides unreleased `Fogged` stages), strict area filtering with ~98% upper-stage reach covering all 3 lanes, `Max (Auto)` (`ScopeUse(1)`), and live **Scope Info** label.
- **Upgrades**
  - **Auto Upgrades:** Instant `Money`-triggered **Auto Buy/Equip Best Keyboard**, **Auto Upgrade Pen Equip**, and **Auto Upgrade Station** using live server prices and level caps.
- **Extras**
  - **Daily Quests:** Event-driven live quest progress (`progress/goal` or `DONE`).
  - **QoL Automation:** **Auto Claim Offline Earnings**, **Auto Claim Free Chest**, **Lucky Type Switch**, and **Rare & Best Catch Alerts**.
- **Settings**
  - **Appearance:** **UI Theme** picker (9 live Rayfield themes, `Ocean` default).
  - **Server Sync & Updates:** Live synced schema badge (`Areas • Tiers • Sizes • Muts`), **Resync Live Game Data**, and **Hot-Reload Latest Script (GitHub)**.
  - **Protection:** **Anti-AFK** (ON by default).
  - **Configuration:** **Reset Config (Tap Twice)**.
  - **Session:** **Unload UI**.

---

## Development & Releases
- **`main`** — stable release branch (`SCRIPT_CHANNEL = "main"`).
- **`dev`** — active development & testing branch (`SCRIPT_CHANNEL = "dev"`).
- See [CHANGELOG.md](CHANGELOG.md) for full version history.
