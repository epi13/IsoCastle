# Art Direction

IsoCastle uses a hand-painted storybook silhouette rendered through deterministic 2D vector-and-raster generators. Slate, peat, bone, oxidized iron, faded wool, amber fire, pale cyan moonlight, lichen green, and restrained aurora magenta define the palette.

Each 96×48 isometric diamond has four paving variants per environment. Wall sheets carry four tall and two cutaway courses in 96×136 cells, anchored at (48, 112). The upper courses rise 48 pixels, but drop to 12 on near edges to reveal explored passages. The shared crossings atlas contains four water ripples, two ice facets, two boardwalk axes and a gold-inlaid descent. Map seed and coordinates select the variants without advancing gameplay randomness.

Actors and interactive props occupy 64×80 cells with foot pivots at (32, 68). Actors display at 1.5× scale before camera zoom. Important humanoids use eight directions; minor creatures use at least four. The player has a bright blue contact ring, allies a brass ring and hostiles a coral ring. A cyan crystal hangs in the echo fork; an amber lens marks the landmark. Both dim when spent.

Generated sprites combine layered painted polygons, controlled texture noise, rim light, contact shadows, and animation offsets. Inventory icons use a carved dark-stone frame and a category accent, never generic emoji or system icons. UI panels resemble charcoal timber and hammered bronze without overdecorating text areas.

The canonical source is tools/art_pipeline/generate_art.py plus content definitions and deterministic seed 130713. ASSET_MANIFEST.md records every output and hash. AI-generated key art, when used, is treated as an authored source reference and committed with its generation prompt and provenance; gameplay sprites remain deterministic.

## Movement and weather

SceneMotion samples only visible render entries. The projected body eases between committed cells, settles into a damped plank response or short ice glide, and throws small ballistic droplets on wet contact. Foot rings track the ground independently of stride height. Residents swapping cells take opposing arcs; fog, teleports and a new level discard stale paths. Up to 24 short-lived contacts are held outside save data.

SceneAtmosphere draws original vector scenery at runtime. Each of the twelve vault themes has a distinct palette and type of airborne detail. The coastal, high-pass and citadel panoramas use different strata, weather and light. Keep surface ornament on visible ground; ambient overlays are screen-space weather, not markers for undiscovered features. Reduced motion freezes environmental time and snaps position changes; reduced flashing holds lamp and shrine intensity steady while retaining movement.

