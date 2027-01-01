# Changelog

All notable changes to **Hunt Hub** are documented in this file.

## [Unreleased]

- Testing and upcoming features live on the `dev` branch before merging into `main`.

## [2.0.1] - 2027-01-01

### Fixed
- **Mode Toggle & `LoadConfiguration()` Race:** Unified `AutoCycle`, `AutoTrain`, and `AutoHunt` toggle callbacks under `reconcileActiveMode()` so saved `false` toggles firing after a saved `true` toggle in `pairs()` order can no longer cancel the enabled mode.
- **Target Reach Mismatch & Livelock:** Removed the speculative `edgeZ` shortcut in `findBestTarget()` in favor of `ScopeReach.canShoot`, added `SkipIds` backoff on reach mismatch in `fireAtTarget()`, and moved `HerdShoot` ahead of `ShotFx`.
- **Index `ScopeArea` Restoration & Sync:** Saved/restored `PrevScopeAreaBeforeIndex` across `AutoCompleteIndex` and Event overrides, and kept `ScopeUse` re-sync active during Index override on `ScopePoints` growth.
- **Wakeup & Watcher Leak Fixes:** Tracked per-thread wake cleanups in `Runtime.WakeCleanups` (invoked on `cancelThread()` and `cleanup()`), and tracked `HerdViewConn` / `LensWatchConns` separately from `Runtime.Connections` with direct disconnect in `cleanup()`.
- **Bounded Tier Lookup:** Replaced negative `TierLabelCache` entries with a bounded lowercase `TierLookupMap` built once from `Eggs.TierRank` and `Eggs.TierShown`.
- **Explicit Scope Changes & Type/Hunt Edge Cases:** Scoped `applyScopeArea()`'s `0.12s` throttle to `silent == true` only, cleared stale `type` in-flight state on `startAutoTypeLoop()` restart, rejected `"closed"` early in `submitWordToTypeHunt()`, and hoisted `arriveDist` from `Herd.ShotReach` before the walk distance check in `startAutoHuntLoop()`.
- **Hot-Reload & Loop Isolation:** Added `ReloadInProgress` re-entrancy guard, `pcall(loadstring)`, and post-yield unload checks in `hotReloadScript()`; added `safeSortPets()` (`isFiniteNumber` + `pcall`) for `bindPetListeners()`/`trySmartSellPets()` and isolated every `startExtrasLoop()` step with `pcall`.

## [2.0.0] - 2027-01-01

### Added
- **Event-Driven Turbo Engine:** Instant zero-poll wakeups via `BindableEvent` signals on `HerdView.ChildAdded`, `HerdKill`, `HerdRefused`, `ScopePoints`, `TypingHunt`, `Money`, `EggState`, and TypeHunt `Lens` updates.
- **Strict Scope Area Targeting:** Auto Hunt now filters strictly to pets inside the selected Scope Area (using cached stage Z-bounds + `ScopeReach.stageAt` / `Eggs.stageOf`), while `Max (Auto)` uses 100% of your game `ScopePoints` (`ScopeUse(1)`).
- **Target Priority Selector (Hunt Tab):** 6 ranking modes powered by live game formulas (`Pets.cash` and `Herd.catchOdds`):
  - `Best Cash (Game Value)` *(default)*
  - `Best Odds (Rarest)`
  - `Rarity > Size > Mutation`
  - `Rarity > Mutation > Size`
  - `Mutation > Rarity > Size`
  - `Size > Rarity > Mutation`
- **Live Dashboard Telemetry (Hunt Tab):** Real-time Catches/min, Typed count, Session Uptime, adaptive shot margin (`+ms`), and Best/Last Catch with exact `$cash/s`.
- **Rare & Best Catch Alerts (Extras Tab):** Toast notifications for new session records, Mythic+ catches, Huge+ (`>=5x`) sizes, and high-tier (`>=10x`) mutations.
- **Live Server Schema Sync (Settings Tab):** Auto-discovers open areas, rarities, sizes, mutations (merging `Luck.Mutations` + `Pets.Mutations` such as `Frost`), Index creatures, and upgrade caps directly from `ReplicatedStorage.Shared` and `workspace.Stages`, plus a **Resync Live Game Data** button and live schema badge.
- **GitHub Hot-Reload (Settings Tab):** One-click **Hot-Reload Latest Script (GitHub)** button to fetch and run the latest script cleanly without rejoining.
- **UI Theme Picker (Settings Tab):** 9 live-switchable Rayfield themes (`Ocean` default), saved with config.
- **Live Scope Info Label (Pets Tab):** Displays current Scope target, max reachable stage, and live `ScopePoints`.

### Changed
- **Displayed-Only Scope Area List:** Hides unreleased/inaccessible `Fogged` stages using `ScopeReach.lastOpen()` and `Stage.Fogged` watchers, automatically refreshing when new stages open or unlock.
- **Full 3-Lane Scope Reach:** Aims at ~98% of the selected stage (verified with `ScopeReach.reached`) instead of the 50% midpoint so Lane 3 (`1.5x` rare rate) remains reachable without spilling into the next stage, and auto-re-syncs if `ScopePoints` grow by >=8%.
- **O(1) Hot-Path Caching:** Added `AnimalMetaCache`, `StageZBoundsCache`, `TierLabelCache`, hoisted `ScopeReach.edge(zoomOf)`, reused `Pets.cash` payload table, and zero-allocation `fireRemoteSafe`.
- **Adaptive Shot Cadence:** Starts at `ShotCooldown + 15ms`, backs off automatically on `HerdRefused("Wait")`, and decays smoothly back down after clean catch streaks.
- **Instant Upgrades & Pet Equip:** `EggState` immediately triggers `EquipBest` when a stronger pet enters top slots; `Money` attribute changes trigger affordable Pen/Desk/Keyboard upgrades immediately; Auto Sell batches up to 25 pets at `0.06s` intervals.
- **Dynamic Index Discovery:** Rewrote `readCreaturesByStage` to use `ScopeReach.StageRange`, `workspace.Stages`, `AnimalIndex.hunted`, and `Eggs.stageOf` with no hardcoded stage cap.

### Fixed
- **TypeHunt Double-Send & Server Acceptance Audit:** Verified against client scripts — removed the `box.Text == ""` false-positive check, cleared stale box text before writing so `#newText > #typed` always triggers `AutoEnter`, checked `startEnter` (`rootPart.Anchored` / `lens.Visible`) synchronously, and waited up to `6.5s` for authoritative `HerdKill` / `HerdRefused` / `ScopePoints` / `ShotCutscene` confirmation.
- **Executor Thread Identity Restoration:** Saved and restored executor thread identity across every `require()` in `loadSharedModule` and `loadClientModule` (supporting `getthreadidentity`/`setthreadidentity`, `getidentity`/`setidentity`, and `syn.*` aliases), and deferred game module requires until after Rayfield builds all UI sections to prevent `lacking capability Plugin` errors.

## [1.1.0] - Earlier

### Added
- Smart **Auto Sell (Keep Top/Equipped)** with equipped, limited, locked/favorited, and top-cap protection.
- **Index** tab with **Auto Complete Index** and event-driven progress tracking.
- **Auto Hunt Event (Stop Train)** for weather events (`Ruby Moon`, etc.) with automatic area restore.
- Multi-select **Mutations**, **Min Size** filter, **Daily Quests** live tracker, and raycast wall-aware AFK exit & tangent detour.

### Fixed
- Adversarial audit fixes for seat exit, Event/Index guards, `UiMuteDepth`, `ModeGen`/`LuckyGen` coalescing, `ResetTask`, and raycast cleanup.
