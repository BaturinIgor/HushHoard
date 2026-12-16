# Hush Hoard: Treasure Sort

Pixel-art goods-sort puzzle for iPhone: sort treasures on the shelves into triples without waking the dragon who sleeps on top.

- `HushHoard/` SwiftUI app (iOS 16+), generated with XcodeGen (`project.yml`).
- `Core/` game rules (`Sort.swift`), level generator with a solver check (`Levels.swift`), save (`Player.swift`).
- `UI/` level screen, treasure hall, components.
- CI: `.github/workflows/ios.yml` (compile / test / screens / testflight), `asc.yml` (App Store Connect tasks).
