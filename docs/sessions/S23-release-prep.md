# S23 — Release prep (wave 6)
Agent: **the user** for accounts and payments, **Claude** for the repo changes · Tier: **T4** · Claude: Sonnet 5.5,
medium · Branch: `s23-release`
Depends on: S21 DONE (features), S22 step 1 (store art) · Parallel with: anything that doesn't touch the files below

Owns: `the-last-fire-mage/export_presets.cfg`, `the-last-fire-mage/addons/lastmage_export/`, `steam_appid.txt`,
`core/steam_manager.gd` (app id only), `docs/STEAM_EXPORT_AND_TESTING.md`, `docs/release/**` (new).
Read: `docs/STEAM_EXPORT_AND_TESTING.md`, AGENTS.md §Commands (export + release).

## Steps (user = needs the user's own accounts; Claude never enters payment or login details)
1. User: create the Steamworks app (Steam Direct fee), get the app id; Apple Developer account if macOS
   notarization is wanted.
2. Claude: replace test app 480 with the real id (export plugin, `steam_appid.txt`, `SteamManager`); depot/build
   scripts (`steamcmd` VDFs) in `docs/release/`.
3. Claude + user: store page text (short/long description, tags, system requirements) in `docs/release/store.md`;
   capsule art from S22.
4. User signs (codesign identity + notarize on macOS, optional Windows signing); Claude updates the export presets
   and the guide to match.

## Tests
`tools/run_tests.sh` green; an export from `main` launches on both machines (manual, user).
