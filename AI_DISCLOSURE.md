# AI Tool Disclosure

This document transparently tracks every AI tool used during development of ***The Long Road Home*** for Asmongold's AI Game Jam (`https://joinaigamejam.com/#/`).

- **Author / Maintainer:** `sssetheliss`
- **Development Start Date:** January 1, 2027 (CT)
- **Pre-existing Code or Levels:** None. All project files, code, data, shaders, scenes, and assets were created strictly on or after January 1, 2027 (CT).
- **Paid Commercial Asset Packs:** None. Only original work and verified CC0 assets are used.
- **Jam Portal Note:** When pasting a summary into the `joinaigamejam.com` `disclosure` text field, **omit all URLs** (including `github.com`), as `text-links.js` (`hasExternalLink()`) blocks external links in text fields.

## Tools Used

| Tool | Provider / Model | Area | Purpose | Phases |
|------|------------------|------|---------|--------|
| Google Antigravity | Gemini (Google DeepMind) | Ideation, Code, Art/Meshes (procedural), Audio (procedural DSP), Docs & Release | Brainstorming, design spec & implementation planning, GDScript & GLSL shader authoring, JSON data authoring, procedural Nordic folk-noir DSP audio synthesis (`tools/generate_audio.py`), procedural 3D `.obj` meshes & U 240-inspired runestone textures (`tools/generate_models.py`), CC0 PBR pipeline & 7-region generator (`tools/fetch_cc0_pbr.py`, `tools/generate_regions.py`), automated headless tests, build/tooling automation, itch.io page copy & submission documentation (`docs/itch_io_page.md`), and trailer script/capture planning | Phase 0–7 |
| Nano Banana (`image-generator`) | Google Antigravity / Google DeepMind | Cover & Banner Art | Text-free dark-folk key art for the itch.io page cover (`docs/itch_media/cover_630x500.png`) and header banner (`docs/itch_media/banner_1200x320.png`) | Phase 7 |
| Trailer Production | Real in-game capture (TBD editing tool) | Trailer Production | 55–60 s (`≤ 60 s` strict max) trailer featuring `≥ 30 s` continuous unedited gameplay recorded directly from the Godot 4.8 build (zero download links, QR codes, or external directions). Update this row before submission if any AI tool is used for editing, captions, or audio post-processing. | Phase 7 |

*This log covers ideation, code, art, audio, cover/banner, and trailer production, and must be updated prior to final submission if any additional AI tool is used.*
