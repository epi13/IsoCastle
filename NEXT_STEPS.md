# Next Steps

Release target: [IsoCastle on GitHub Pages](https://epi13.github.io/IsoCastle/), with a manually dispatched, tested Web export from `main`. The historical `v0.9.0` tag is unchanged. This browser milestone is still pre-release.

1. Perform a native Windows runtime check before promoting beyond pre-release.
2. Keep Pages deployment manual and verify the live build after every release.
3. Exercise physical-controller remapping and gamepad navigation on representative desktop hardware; automated serialization/controller-event coverage passes, but no physical controller was connected during this run.
4. Exercise optional fullscreen enter/leave and mobile-browser layout on representative hardware; desktop headless Chromium and Firefox coverage passes.
5. Expand the generic spell resolver into bespoke line, cone, chain, summon, aura, and ground-target selection UX.
6. Continue hand-authored surface-area and encounter presentation polish for a future 1.0 candidate.
7. Playtest the Echoes of Greywake routes on Grim and with alternate starting kits. The Journey regression covers both towns, all 26 named NPCs, twelve depths and the Archive ending at Crownkeep. Revisit the other endings and the optional town errands in longer manual sessions.

Exact resume command:

    git status --short --branch
    gh run list --repo epi13/IsoCastle --workflow ci.yml --limit 5

Inspect the Web artifact and production smoke results before changing the release status.

For future performance passes, compare the weather layers and plank, water and ice contacts at both camera zoom limits on low-power hardware. Check Settings → Reduced motion and Reduced flashing separately; neither should alter turns or checkpoints.
