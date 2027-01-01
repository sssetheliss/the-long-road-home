# The Long Road Home

A contemplative, third-person dark-folk walking simulator built in **Godot 4.8 (`Forward+`)** for **Asmongold's AI Game Jam** ([joinaigamejam.com](https://joinaigamejam.com/#/), Jan 1–28, 2027 CT).

You wake beside a cold stone barrow in a deserted northern world with no HUD, no map, and only a single quiet conviction: *I need to go home.* Ahead lies one unbroken road (~7.6 km / 45–60 minutes) spanning seven mythic regions under a continuous day/night cycle where nights are lit strictly by the starry sky.

## Requirements
- **Engine:** Godot 4.8-stable (`Forward+` renderer, Vulkan-capable GPU)
- **Target Platform:** Windows PC (`x86_64` `.zip`, ≤ 512 MB), developed & tested on Linux

## Controls

| Action | Keyboard / Mouse | Gamepad |
|--------|------------------|---------|
| Walk | `WASD` / Arrow Keys | Left Stick |
| Brisk Walk | Hold `Shift` | Hold `R2` / `RT` |
| Camera Look | Mouse | Right Stick |
| Look to the Stars | Hold `Tab` or `RMB` | Hold `L2` / `LT` |
| Interact | `E` or `Space` | `A` / Cross |
| Pause / Menu | `Esc` | `Start` / Options |

## Running Tests (Headless)

```bash
godot --headless --path . --import
godot --headless --path . --script res://tests/test_save_load.gd
```

## License & Attribution
- Original code & scripts: Copyright (c) 2027 `sssetheliss` — [MIT License](LICENSE)
- Third-party textures, models, and audio: 100% CC0 or original — see [CREDITS.md](CREDITS.md)
- AI tooling disclosure (ideation, code, art, audio, cover/banner, trailer production): see [AI_DISCLOSURE.md](AI_DISCLOSURE.md)
- Jam release checklist (Windows `x86_64` `.zip` ≤ 512 MiB, `≤ 60 s` trailer with `≥ 30 s` unedited gameplay, `joinaigamejam.com` submission rules): see [docs/itch_io_page.md](docs/itch_io_page.md)
