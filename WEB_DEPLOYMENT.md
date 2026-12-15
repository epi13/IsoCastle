# Web Deployment

[Play IsoCastle](https://epi13.github.io/IsoCastle/) in a desktop browser with a keyboard and mouse. Choose **New Journey**, pick a character and select **Begin the Journey**. Use **F8** to save, then return with **Continue** in the same browser profile. Wait a few seconds before closing the tab after saving.

IsoCastle's supported browser build is the official Godot 4.7.1 single-threaded Web export using the GL Compatibility renderer and WebGL 2. It does not require SharedArrayBuffer or cross-origin isolation. The threaded template is not the supported baseline.

## Build and package

    PATH=/home/epi13/.local/bin:$PATH ./tools/build/export_web.sh

Deploy `builds/web/IsoCastle-web.zip` after extraction, or copy every generated file from `builds/web` except the ZIP itself. `index.html` must remain at the site root relative to its generated `.js`, `.wasm`, `.pck`, worklet, image, and icon files. Do not rename individual generated files.

Production hosting must return successful responses and at least these MIME types:

- `.wasm`: `application/wasm`
- `.pck`: `application/octet-stream`
- `.js`: a JavaScript content type

The single-threaded build does not need COOP/COEP headers. Serve over HTTP(S), not `file://`. The repository helper is local development infrastructure, not a hardened public server.

## Browser expectations

Playwright runs the exported game at `/IsoCastle/`, not just the origin root. The 1280×720 smoke test covers title/new-game startup, keyboard and mouse input, remapping, save/settings reload, audio activation, and inventory drag-and-drop. A separate 800×450 window checks that New Journey, character creation, saving and Continue remain reachable without scrolling. These desktop tests do not certify touch-only gameplay or physical gamepads.

Godot's Web audio context may remain suspended until a click or key press. IsoCastle loads without audio and requests music after intentional interaction; autoplay blocking must not prevent gameplay. Music/effects/master controls, including mute, remain available and persist when browser storage works.

Arrow, movement, and space input is consumed by the focused game canvas so it does not scroll the surrounding page. Clicking the canvas restores game focus. Fullscreen is optional and initiated only from its Settings toggle; browsers may deny fullscreen based on their user-gesture or embedding policies. Browser-reserved shortcuts are not dependable game bindings.

## Browser storage

Godot maps `user://` to browser storage when available. IsoCastle keeps settings and versioned save slots separate, verifies temporary files before atomic-style replacement, preserves the previous valid file as a backup, and explicitly requests a Web filesystem sync. The browser flush is asynchronous; tests allow the synchronization interval before reloading. A corrupted primary save falls back to the previous verified backup.

Durability is subject to browser policy. Private/incognito sessions, blocked storage, embedded third-party contexts, storage quotas, and user-cleared site data may make persistence temporary or unavailable. `OS.is_userfs_persistent()` is reported to diagnostics but can itself be optimistic on some browsers. Failed writes return actionable in-game/log diagnostics and must not crash gameplay; the game does not promise survival after site-data clearing.

## CI and publication

Ordinary pushes and pull requests validate the project, export a single-threaded game and run both Chromium tests. They do **not** publish. The owner-approved release path requires GitHub Pages set to **GitHub Actions** in repository settings. From **Actions → IsoCastle validation → Run workflow**, select `main`, or run:

    gh workflow run ci.yml --repo epi13/IsoCastle --ref main

Only a manual run on `main` can deploy. CI extracts the tested archive into a clean directory and uploads just that directory as the Pages artifact. Deployment needs only Pages write and OIDC permissions, and waits for validation. Inspect the deployment URL on the completed workflow.

To check the live deployment rather than a local build, install Playwright and run:

    npm ci
    npx playwright install chromium
    ISOCASTLE_BASE_URL=https://epi13.github.io/IsoCastle/ npm run test:web:chromium

The trailing slash matters. Playwright uses disposable browser profiles, not a player's saves. When running Godot validation locally, use `./tools/test_all.sh`: it creates an isolated profile and checks two sentinel slots. Direct headless runs and test scripts also isolate save slots inside the game service.

## Official references

- Godot 4.7.1 downloads: https://godotengine.org/download/archive/4.7.1-stable/
- Godot Web export and hosting requirements: https://docs.godotengine.org/en/stable/tutorials/export/exporting_for_web.html
- Godot `JavaScriptBridge` filesystem synchronization: https://docs.godotengine.org/en/stable/classes/class_javascriptbridge.html
