# Hunt Hub

```lua
loadstring(game:HttpGet("https://raw.githubusercontent.com/choimintang/typeforanimals/refs/heads/main/source.lua"))()
```

## Tabs

- **Hunt**
  - Live diff-checked status display (single renderer, zero flicker)
  - **Auto Cycle** with `Train Time (sec)` and `Hunt Time (sec)` input boxes (`5`–`3600`s, accepts `s`/`m` suffixes)
  - **Auto Train** (legit `Humanoid:MoveTo` to owned desk zone, clicks 2x boost only when visible, corner-pen safe exit waypoint & lateral detour)
  - **Auto Hunt** (integrated TypeHunt typing + shooting, single submit per word with `enterClip` anchor guard, server cooldown & refusal backoff, automatic animation/cutscene skip)
  - **Auto Hunt Event (Stop Train)** (ON by default; detects `Ruby Moon` & weather events, pauses train/cycle, auto-sets `Scope Area` to `Max (Auto)`, respects `Min Rarity`, `Min Size`, and `Mutations`, restores previous area when the event ends)
  - **Min Rarity** (`Any` or minimum tier and above)
  - **Min Size** (`Any`, `Normal`, `Big`, `Large`, `Huge`, `Massive`, `Gigantic`, `Colossal`, `Titanic`)
  - **Mutations (Multi)** (multi-select `None`, `Silver`, `Gold`, `Ruby`, `Rainbow`; empty = all) + live `Selected:` label
- **Index**
  - Live progress status (`unlocked/total | area (left: missing names)`)
  - **Auto Complete Index** (reads `UnlockedAnimals` directly, scans stages `1`–`18` skipping `Mystery`/`Scaled`/`Event`, switches `Scope Area` to the first incomplete unlocked stage, targets unindexed pets, and advances automatically)
- **Pets**
  - Live status (`equipped/cap | total | Equip in Ns`)
  - **Auto Equip Best**
  - **Scope Area** dropdown (18 areas, live-first from game data with safe fallback)
- **Upgrades**
  - **Auto Buy/Equip Best Keyboard** (only when affordable)
  - **Auto Upgrade Pen Equip** (only when affordable)
  - **Auto Upgrade Station** (only when affordable)
- **Extras**
  - **Auto Offline Claim**, **Auto Free Chest**, **Lucky Switch**
- **Settings**
  - **Anti-AFK** (ON by default)
  - **Reset Config** (tap twice)
  - **Unload UI**
