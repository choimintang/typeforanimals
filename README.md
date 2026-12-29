# Hunt Hub

```lua
loadstring(game:HttpGet("https://raw.githubusercontent.com/choimintang/typeforanimals/refs/heads/main/source.lua"))()
```

## Tabs

- **Hunt**
  - **Live Status:** diff-checked status display (single renderer, zero flicker)
  - **Automation:** **Auto Cycle (Train + Hunt)**, **Auto Train**, and **Auto Hunt** (3-way mutually exclusive), plus **Auto Hunt Event (Stop Train)** (ON by default; detects `Ruby Moon` & weather events, pauses train/cycle, sets `Scope Area` to `Max (Auto)`, respects target filters, restores previous area when the event ends)
  - **Cycle Timers:** `Train Duration (sec)` & `Hunt Duration (sec)` (`5`–`3600`s, accepts `s`/`m` suffixes)
  - **Target Filters:** **Min Rarity** (`Any` or minimum tier+), **Min Size** (`Any`, `Normal`, `Big`, `Large`, `Huge`, `Massive`, `Gigantic`, `Colossal`, `Titanic`), **Mutations (Multi)** (`None`, `Silver`, `Gold`, `Ruby`, `Rainbow`; empty = all) + live `Active Mutations:` label
  - Legit `Humanoid:MoveTo` navigation with raycast wall-aware AFK station exit & tangent detour, `enterClip` anchor guard for single-submit typing, server cooldown & refusal backoff, and auto cutscene skip
- **Index**
  - **Index Progress:** event-driven progress status (`unlocked/total | area (left: missing names)`)
  - **Automation:** **Auto Complete Index** (reads `UnlockedAnimals` directly with cached stage catalog, skips `Mystery`/`Scaled`/`Event`, switches `Scope Area` to the first incomplete unlocked stage, targets unindexed pets, and advances automatically)
- **Pets**
  - **Pet Status:** live equipped/total count & equip countdown
  - **Automation:** **Auto Equip Best** and **Auto Sell (Keep Top/Equipped)** (ranks pets via `Shared/Pets`, protects equipped, limited, locked/favorited, and top upgrade pets)
  - **Scope Area:** **Target Area** dropdown (18 areas, live-first from game data with UI sync)
- **Upgrades**
  - **Auto Upgrades:** **Auto Buy/Equip Best Keyboard**, **Auto Upgrade Pen Equip**, **Auto Upgrade Station** (only when affordable)
- **Extras**
  - **Daily Quests:** event-driven live quest progress (`progress/goal` or `DONE`)
  - **QoL Automation:** **Auto Claim Offline Earnings**, **Auto Claim Free Chest**, **Lucky Type Switch**
- **Settings**
  - **Protection:** **Anti-AFK** (ON by default)
  - **Configuration:** **Reset Config (Tap Twice)**
  - **Session:** **Unload UI**
