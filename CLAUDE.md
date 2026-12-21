# Rules for this repo (Igor's, from Bug Restorers: read docs/lessons-from-bug-restorers.md)

- Never draw art in code: no shapes as art, no SF Symbols, no emoji. All pictures come from `HushHoard/Resources/Art` (Igor's Gemini art, packed by `tools/pack_art.py`). Missing art: write a Gemini prompt for Igor.
- Nothing wider than the screen, 16 pt margins, no "…", text ≥ 12 pt, fixed widths for numbers and buttons.
- No system Alert / Menu / confirmationDialog / List / NavigationStack. Own popups only. Fade transitions only. No scroll screens.
- Grey out what is unavailable, never hide it.
- Check every screen on SE / iPhone / Pro Max / iPad (CI mode `screens`, sizes `phone,se,promax,ipad`).
- Privacy manifest: NSPrivacyTracking=false and NO NSPrivacyTrackingDomains key. iPhone-only target.
- Every level must be winnable: `LevelGen` checks each level with the hint bot; `LevelsTests` solves a sample and checks the limits of all 600; `tools/check_balance.py` plays all 600 with the bot before every TestFlight build.
- Raw Gemini art lives only in the private repo ai-arts; this repo is public.
- 22 languages, wide audience (Igor, Dec 17): en, ru, de, fr, es, pt-BR, it, nl, pl, tr, sv, uk, ja, ko, zh-Hans, zh-Hant, th, id, vi, da, nb, fi. Every new string goes into `Core/Loc.swift` (en/ru) AND every `Resources/Loc/<code>.json`; store texts for all locales in `l10n/appstore_metadata.json`. Check screens in all languages (CI `screens`, `langs=` list).
- A mistake made twice becomes an automatic check: `tools/lint_rules.py` (banned APIs, haptics and endless loops only in Theme/Juice, sliding transitions, "…" and banned words in texts), `tools/check_loc.py` (keys and placeholders in all 22 languages), `tools/check_balance.py`. All three run in CI.
