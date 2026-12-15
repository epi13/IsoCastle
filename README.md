# IsoCastle

IsoCastle is an original, single-player isometric fantasy role-playing game built with Godot 4.7.1 for Linux, Windows, and WebAssembly browsers. You return to Greywake just as an impossible aurora wakes the buried Bell Below. Walk the harbor, descend into twelve seeded vaults with a stop in Highwater, then climb Crownkeep Castle and decide what the Bell should become.

The game is inspired by the spirit of classic shareware-era fantasy RPGs, including Castle of the Winds. It uses no code, assets, names, maps, text, audio, or extracted resources from those games.

**[Play IsoCastle in your browser](https://epi13.github.io/IsoCastle/)**. Use a desktop browser with WebGL 2 and a keyboard or mouse. Select **New Journey** to start beside Edda in Greywake. **F** talks or interacts, **M** opens the chart, and **J** opens the journal. **Continue** keeps an existing expedition on its saved floor. Browser saves stay in the browser profile you use to play.

## Quick start

    godot --editor --path .
    godot --path .

Run all validation and headless tests with:

    ./tools/test_all.sh

Generate deterministic content, art, and audio with:

    python3 tools/generate_content.py
    python3 tools/art_pipeline/generate_art.py
    python3 tools/audio_pipeline/generate_audio.py

See BUILDING.md and TESTING.md for full instructions.

Build and serve the single-threaded WebAssembly release with:

    PATH=/home/epi13/.local/bin:$PATH ./tools/build/export_web.sh
    ./tools/build/serve_web.sh 8060

Then open `http://127.0.0.1:8060/index.html`; a Web export cannot be tested correctly through `file://`. See [CONTROLS.md](CONTROLS.md) for inventory and remapping controls and [WEB_DEPLOYMENT.md](WEB_DEPLOYMENT.md) for hosting and browser-storage constraints.

## Status

The **Echoes of Greywake** browser milestone covers Greywake’s harbor, Highwater’s mountain lift, Crownkeep, and the twelve depths between them. The cast has original sprites and portraits, and each location has its own atmosphere. It remains a pre-release. [WORKLOG.md](WORKLOG.md) records verification and [NEXT_STEPS.md](NEXT_STEPS.md) tracks what remains.
