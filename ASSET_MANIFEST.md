# Asset Manifest and Provenance

All project-specific visual and audio assets are original to IsoCastle.

## Deterministic visual assets

- Generator: tools/art_pipeline/generate_art.py, with the terrain and prop drawings in tools/art_pipeline/scenery.py
- Seed: 130713
- Dependencies: Python 3 and Pillow
- Outputs: title art, portraits, item icons, terrain, prop sheets, actor sheets, enemy sheets, effects, UI ornaments, map symbols, and loading illustrations
- Manifest: assets/generated/art_manifest.json, containing dimensions, modes, hashes, pivots, directions, and animation coverage
- Verified output count: 370 PNG assets
- To rebuild only the twelve environments, crossings, ruin backdrop, and interactive props, run `python3 tools/art_pipeline/generate_art.py --scenery`. Validate the checked-in output with `python3 tools/art_pipeline/validate_art.py`.
- The 26 named NPCs use hand-authored costume profiles in `tools/art_pipeline/npc_art.py`. Each generates the same clothing, face and role prop in both the eight-direction world sprites and the dialogue portrait. Run `python3 tools/art_pipeline/generate_art.py --npcs` to regenerate only these assets.
- Greywake, Highwater and Crownkeep share the original building and street atlases drawn by `tools/art_pipeline/district_art.py`. Run `python3 tools/art_pipeline/generate_art.py --towns` to regenerate only these assets. Weather and depth cues are painted at runtime by `SceneAtmosphere`.

## Hand-authored vector art

- assets/ui/greywake.svg: original project-authored SVG of Greywake, shared by the menu and Web loading screen.
- assets/ui/greywake_wordmark.svg: original project-authored vector lettering for the Greywake title screen.

## Deterministic audio assets

- Generator: tools/audio_pipeline/generate_audio.py
- Seed: 44117
- Dependencies: Python standard library
- Outputs: original PCM WAV score, ambience, UI, weapon, creature, environment, and spell sounds
- Manifest: assets/generated/audio_manifest.json, containing format, duration, peak, category, and hash
- Verified output count: 12 music cues and 298 sound/ambience files

## Fonts and third-party material

The runtime uses Godot's built-in system font fallback until an original bundled font is generated or a redistributable font is explicitly approved and documented. No third-party art, icons, music, sound libraries, samples, or game resources are included.

The repository's Apache-2.0 LICENSE existed in the initial remote commit. RIGHTS.md records the owner's requested temporary rights notice for original project assets without altering that existing file.
