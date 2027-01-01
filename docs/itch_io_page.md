# itch.io Page Kit — *The Long Road Home*

Everything you need to create and launch the itch.io page at [https://itch.io/game/new](https://itch.io/game/new) for **Asmongold's AI Game Jam** ([joinaigamejam.com](https://joinaigamejam.com/#/)).

---

## 1. Exact Form Fields & Theme Settings

Copy each value directly into [https://itch.io/game/new](https://itch.io/game/new):

| Field | Value |
|-------|-------|
| **Title** | `The Long Road Home` |
| **Project URL** | `the-long-road-home` |
| **Short description / tagline** | `Walk one unbroken northern road home under quiet starlight.` |
| **Classification** | `Games` |
| **Kind of project** | `Downloadable` |
| **Release status** | `In development` *(switch to `Released` once final Windows build is uploaded)* |
| **Pricing** | `$0 or donate` (free for the jam) |
| **Genre** | `Adventure` |
| **Tags** *(up to 10)* | `walking-simulator`, `atmospheric`, `nordic`, `dark`, `exploration`, `contemplative`, `godot`, `3d`, `short-story`, `singleplayer` |
| **Average session length** | `About an hour` *(~45–60 min; 53 min base walk / 37 min brisk)* |
| **Input methods** | `Keyboard`, `Mouse`, `Gamepad (any)` |
| **Accessibility features** | `Configurable controls` (sensitivity), `Subtitles` toggle, `Color / brightness` (Dark-Monitor Gamma slider in Pause menu) |
| **AI Generation Disclosure** | Check **Yes** — paste the AI Tool Disclosure snippet from Section 2 below |
| **Visibility & access** | `Draft` *(until the final Windows `.zip` ≤ 512 MB is uploaded, then switch to `Public`)* |

### Edit Theme Colors & Fonts

After saving the draft, open **Edit theme** on your game page:

| Theme Setting | Value |
|---------------|-------|
| **Background** | `#060912` *(deep midnight obsidian)* |
| **Page BG (container)** | `#0d1320` *(slate night indigo)* |
| **Text color** | `#dde4ef` *(soft starlight white)* |
| **Link color** | `#8fb4e8` *(cool constellation blue)* |
| **Button color** | `#1f2e47` *(weathered dusk blue)* |
| **Header Font** | `Cinzel` *(fallback: `Lora`)* |
| **Body Font** | `Inter` |
| **Banner image** | Upload `docs/itch_media/banner_1200x320.png` *(1200 × 320 px)* |
| **Cover image** | Upload `docs/itch_media/cover_630x500.png` *(630 × 500 px)* |
| **Layout** | Centered header banner, screenshots in sidebar column (`Right`) |

---

## 2. Ready-to-Paste Page Description

Copy everything inside the horizontal rules below directly into the **Details / Description** editor on itch.io:

---

### One road. Seven quiet lands. Only the stars to guide you.

You wake beside a cold stone barrow in a deserted northern world. There is no HUD, no minimap, no quest marker—only a single unbroken road ahead and one quiet conviction: *I need to go home.*

***The Long Road Home*** is a contemplative, third-person dark-folk walking simulator built in **Godot 4.8 (`Forward+`)**. Walk **7.6 km** (~45–60 minutes) across seven mythic regions under a seamless forward-progressing day/night cycle where nights are lit strictly by the starry sky.

#### Features

- **Starlight-Only Nights & *Look to the Stars*** — No player flashlight or artificial compass. When dusk settles, hold `Tab` / `RMB` / `L2` to tilt your gaze to a pinpoint Milky Way sky, dim Nordic constellations, and the silence overhead.
- **Seven Mythic Regions (7,630 m, Seamless)** — One continuous road spanning:
  1. *The Awakening Barrow*
  2. *The Sunken Pines*
  3. *The Standing Stones*
  4. *The Silent Hamlet*
  5. *The Mire & The Bone Causeway*
  6. *The High Ridge & The Fallen Bridge*
  7. *The Threshold Home*
- **A Subtle Lone Raven Guide** — Watch the dark bird perch ahead along the verge and take flight toward the horizon as you draw near.
- **Carved Runestones & Sparse Folk-Noir Mystery** — Twelve sparse poetic lines etched into weathered granite runestones inspired by the Uppland U 240 (*Lingsberg*) stone, plus silent echoes left behind in the hamlet and mire.
- **Original Nordic Folk-Noir Audio** — 100% original procedural DSP music and ambience: bowed open-fifth drones, D Dorian/Aeolian lyre motifs, distant raven calls, rusted hamlet bell tolls, and surface-aware footsteps across earth, stone, wood, and puddles.
- **Zero-HUD Minimalism** — No meters, no minimap, no combat—just walking, listening, pausing beneath the stars, and uncovering what happened along the road.

#### Controls

| Action | Keyboard / Mouse | Gamepad |
|--------|------------------|---------|
| Walk | `WASD` / Arrow Keys | Left Stick |
| Brisk Walk | Hold `Shift` | Hold `R2` / `RT` |
| Camera Look | Mouse | Right Stick |
| **Look to the Stars** | Hold `Tab` or `RMB` | Hold `L2` / `LT` |
| Interact | `E` or `Space` | `A` / Cross |
| Pause / Settings | `Esc` | `Start` / Options |

#### Playtime & System Notes

- **Playtime:** ~53 min at a calm walk (~37 min brisk), with automatic checkpoint saving so you can step away and return.
- **Platform:** Windows 64-bit (`x86_64`), free `.zip` download (≤ 512 MB).
- **Graphics Requirements:** Vulkan-capable GPU (Godot 4.8 `Forward+` renderer with AgX tonemapping, volumetric fog, SSAO/SSIL/SSR).
- **Playing in a bright room?** Open the Pause menu (`Esc`) and nudge the **Dark-Monitor Gamma** slider for comfortable starlight visibility. You can also adjust Master/Music/Ambience/SFX volumes, look sensitivity, and subtitles.

#### Open Source & Credits

- **Original Code & Authorship:** `sssetheliss` (MIT License) — [github.com/sssetheliss/the-long-road-home](https://github.com/sssetheliss/the-long-road-home)
- **Textures:** 1K CC0 PBR scanned materials from [Poly Haven](https://polyhaven.com/) (`brown_mud_rocks_01`, `aerial_rocks_04`, `bark_brown_02`, `dark_wooden_planks`, `mossy_cobblestone`, `wool_boucle`).
- **3D Meshes & Runestone Textures:** Original procedural assets (`tools/generate_models.py`), MIT / CC0.
- **Audio & Ambience:** 100% original procedural DSP synthesis (`tools/generate_audio.py`), MIT / CC0. Inspired purely by the mood of traditional Nordic folk music (*"The Road"* by Oliver Satyr & Kati Rán); **zero copyrighted recordings or melodies are used**.
- **Engine:** [Godot Engine 4.8](https://godotengine.org/) (MIT).
- Full attribution list in [`CREDITS.md`](https://github.com/sssetheliss/the-long-road-home/blob/main/CREDITS.md).

#### AI Tool Disclosure

Built strictly on or after **January 1, 2027 (CT)** for **Asmongold's AI Game Jam** with no pre-existing code, levels, or paid commercial asset packs:

- **Google Antigravity (Gemini / Google DeepMind):** Ideation & design spec, GDScript/GLSL shader authoring, JSON region & narrative data, procedural DSP audio synthesis (`tools/generate_audio.py`), procedural 3D `.obj` meshes & runestone textures (`tools/generate_models.py`), CC0 PBR & 7-region pipeline scripts, automated tests, release/documentation authoring, and trailer script/capture planning.
- **Nano Banana (`image-generator`):** Cover and header banner key art on this itch.io page (`docs/itch_media/cover_630x500.png` and `docs/itch_media/banner_1200x320.png`).
- **Trailer Production:** Captured from real in-game footage (no AI-fabricated gameplay). Any AI tooling used in trailer editing, captions, or production will be listed explicitly in `AI_DISCLOSURE.md` before submission.

Full log: [`AI_DISCLOSURE.md`](https://github.com/sssetheliss/the-long-road-home/blob/main/AI_DISCLOSURE.md).

---

## 3. Upload & Jam Submission Checklist

### Media & Page Setup (can be done now as a Draft)
- [ ] Create new project at [https://itch.io/game/new](https://itch.io/game/new) using Section 1 values
- [ ] Upload **Cover Image**: `docs/itch_media/cover_630x500.png` (`630×500`)
- [ ] Upload **Header Banner**: `docs/itch_media/banner_1200x320.png` (`1200×320`) in **Edit theme**
- [ ] Apply theme colors and fonts from Section 1
- [ ] Paste Section 2 description & enable **AI Generation Disclosure**
- [ ] Upload **4–5 crisp in-game screenshots** (captured from the latest polished build, 16:9 PNG/JPG):
  1. Starry night road with the hooded traveler & distant raven
  2. *Look to the Stars* view showing the Milky Way & subtle constellation
  3. U 240-inspired carved granite runestone beside the road
  4. Misty Sunken Pines twilight transition
  5. Mirror-water wooden causeway (*The Mire & The Bone Causeway*) reflecting the starry sky
- [ ] Keep visibility set to **Draft** until the final release build is ready

### Final Jam Submission (before Jan 28, 2027 CT)
- [ ] Paste the jam verification token (`AJ27-...`) into the itch.io description and confirm the project is **NOT marked as a demo** (release date `>= Jan 1, 2027 CT`, free public page)
- [ ] Export final Windows `x86_64` release build (`--export-release "Windows Desktop"` — debug overlay stripped, console wrapper disabled)
- [ ] Zip to `build/the-long-road-home-win64.zip` and verify archive constraints: **≤ 512 MiB** (`536,870,912` bytes) compressed, **≤ 2 GiB** unpacked, **≤ 10,000** entries, zero nested `.zip`/symlinks/`tests/`/`tools/`/`docs/`/`*.import`
- [ ] Upload `.zip` to itch.io and check **"This file will be played in the browser"** = *unchecked*, **"Windows"** platform = *checked*
- [ ] Switch Release Status to **Released** and Visibility to **Public**
- [ ] Record and upload a **55–60 s trailer** (**≤ 60 seconds strict maximum**, with **≥ 30 s continuous unedited gameplay**, e.g. starry-night *Bone Causeway* walk + *Look to the Stars*) to YouTube/Vimeo. **Trailer & description hygiene:** zero download links, zero QR codes, zero external instructions, zero directions to download elsewhere, and zero `"DM for build"` text.
- [ ] Test downloading & launching the `.zip` from itch.io in a clean folder (verify clean launch and save/load)
- [ ] Submit the public itch.io URL and trailer URL on [https://joinaigamejam.com/#/](https://joinaigamejam.com/#/) (no GitHub URL field exists on the portal). **Warning:** Do **NOT** paste `github.com` or any other URLs into `joinaigamejam.com` text fields (`description`, `instructions`, `disclosure`, `members`) — `text-links.js` (`hasExternalLink()`) explicitly blocks external links in those fields.
