# Credits & Asset Attributions

All code in this repository is original (`Copyright (c) 2027 sssetheliss`) and licensed under the [MIT License](LICENSE). All third-party assets (textures, 3D models, audio) included in this project must be **CC0 / Public Domain** or original creations.

## Tonal & Musical Inspiration
- ***"The Road"* by Oliver Satyr & Kati Rán** and traditional Nordic dark-folk music served purely as *creative and atmospheric inspiration*. **Zero copyrighted music or recordings are used in this game.**

## CC0 PBR Textures & 3D Models
All PBR textures are **1K CC0 / Public Domain** scanned sets from [Poly Haven](https://polyhaven.com/) downloaded reproducibly via [`tools/fetch_cc0_pbr.py`](tools/fetch_cc0_pbr.py) (albedo, normal GL, roughness, and ambient occlusion maps).

| Asset ID | Source | Author | License | Usage |
|----------|--------|--------|---------|-------|
| `brown_mud_rocks_01` | [Poly Haven](https://polyhaven.com/a/brown_mud_rocks_01) | Poly Haven Contributors | CC0 | Muddy rocky northern road & earth embankments |
| `aerial_rocks_04` | [Poly Haven](https://polyhaven.com/a/aerial_rocks_04) | Poly Haven Contributors | CC0 | Granite boulders, monoliths, barrow lintel, High Ridge cliffs, slate roofs |
| `bark_brown_02` | [Poly Haven](https://polyhaven.com/a/bark_brown_02) | Poly Haven Contributors | CC0 | Dead pine trunks & weathered timber bark |
| `dark_wooden_planks` | [Poly Haven](https://polyhaven.com/a/dark_wooden_planks) | Poly Haven Contributors | CC0 | Silent Hamlet cottages, causeway planks & waymarkers |
| `mossy_cobblestone` | [Poly Haven](https://polyhaven.com/a/mossy_cobblestone) | Poly Haven Contributors | CC0 | Frosted ancient cobblestone road (Regions 3 & 4) |
| `wool_boucle` | [Poly Haven](https://polyhaven.com/a/wool_boucle) | Poly Haven Contributors | CC0 | Traveler hooded dark-wool cloak PBR |
| `assets_cc0/meshes/*.obj` | Original procedural (`tools/generate_models.py`) | sssetheliss / Antigravity | MIT / CC0 | Cloaked traveler, dead pine, granite boulder, rock cluster, Awakening Barrow mound, distant mountains, hearthstone ring & logs, ruin walls/pillars/arch/burnt cottage, perch post, raven, U 240-inspired runestone |
| `assets_cc0/textures/runestone_u240/*.png` | Original procedural (`tools/generate_models.py`) | sssetheliss / Antigravity | MIT / CC0 | Carved granite runestone inspired by Uppland U 240 (Lingsberg) |

## Audio Stems & Foley
All audio in `audio/` is **100% original procedural DSP synthesis** generated reproducibly by [`tools/generate_audio.py`](tools/generate_audio.py) (zero copyrighted samples or melodies).

| Audio Files | Source | Author | License | Usage |
|-------------|--------|--------|---------|-------|
| `audio/ambience/wind_{moor,pines,hamlet,mire,ridge,dawn}.ogg` | Original procedural DSP (`tools/generate_audio.py`) | sssetheliss / Antigravity | MIT / CC0 | Seamless biome wind & water ambience loops |
| `audio/music/tagelharpa_drone_d.ogg` | Original procedural DSP (`tools/generate_audio.py`) | sssetheliss / Antigravity | MIT / CC0 | Bowed open-fifth Nordic drone (D2/A2) |
| `audio/music/lyre_motif_{wanderer,starlight}.ogg` | Original procedural DSP (`tools/generate_audio.py`) | sssetheliss / Antigravity | MIT / CC0 | D Dorian / Aeolian plucked lyre & starlight shimmer |
| `audio/music/ridge_frame_drum.ogg` | Original procedural DSP (`tools/generate_audio.py`) | sssetheliss / Antigravity | MIT / CC0 | High Ridge slow frame-drum pulse |
| `audio/music/threshold_dawn_chord.ogg` | Original procedural DSP (`tools/generate_audio.py`) | sssetheliss / Antigravity | MIT / CC0 | Region 7 dawn & credits resolving D-add9 chord |
| `audio/music/cairn_awakening_chime.ogg` | Original procedural DSP (`tools/generate_audio.py`) | sssetheliss / Antigravity | MIT / CC0 | Waystone cairn awakening harmonic chime |
| `audio/sfx/step_{earth,stone,wood,puddle}_{01,02}.wav` | Original procedural DSP (`tools/generate_audio.py`) | sssetheliss / Antigravity | MIT / CC0 | Surface-aware footsteps |
| `audio/sfx/raven_call_{01,02}.wav` | Original procedural DSP (`tools/generate_audio.py`) | sssetheliss / Antigravity | MIT / CC0 | Distant raven calls with foggy reverb |
| `audio/sfx/hamlet_bell_toll.wav` | Original procedural DSP (`tools/generate_audio.py`) | sssetheliss / Antigravity | MIT / CC0 | Rusted Hamlet bell toll |
| `audio/sfx/wind_chime_bone.wav` | Original procedural DSP (`tools/generate_audio.py`) | sssetheliss / Antigravity | MIT / CC0 | Dry wood/bone roadside wind-chime |

## Engine
- Built with [Godot Engine 4.8](https://godotengine.org/) (MIT License).
