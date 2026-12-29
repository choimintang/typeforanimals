# Hunt Hub

```lua
loadstring(game:HttpGet("https://raw.githubusercontent.com/choimintang/typeforanimals/refs/heads/main/source.lua"))()
```

## Tabs

- **Hunt**
  - Live diff-checked status display (single renderer, zero flicker)
  - **Auto Cycle** with `Train Time (sec)` and `Hunt Time (sec)` input boxes (`5`–`3600`s, accepts `s`/`m` suffixes)
  - **Auto Train** (legit `Humanoid:MoveTo` to owned desk zone, clicks 2x boost only when visible, corner-pen safe exit waypoint & lateral detour)
  - **Auto Hunt** (integrated TypeHunt typing + shooting, single submit per word, server cooldown & refusal backoff, automatic animation/cutscene skip)
  - **Min Rarity** (`Any` or minimum tier and above for both shooting and typing)
- **Pets**
  - Live status (`equipped/cap | total | Equip in Ns`)
  - **Auto Equip Best**
- **Upgrades**
  - **Auto Buy/Equip Best Keyboard** (only when affordable)
  - **Auto Upgrade Pen Equip** (only when affordable)
  - **Auto Upgrade Station** (only when affordable)
  - **Auto Claim Index Trails**
- **Extras**
  - **Scope Area** dropdown (18 areas, live-first from game data with safe fallback)
  - **Auto Offline Claim**, **Auto Free Chest**, **Lucky Switch**
- **Settings**
  - **Anti-AFK** (ON by default)
  - **Reset Config** (tap twice)
  - **Unload UI**
