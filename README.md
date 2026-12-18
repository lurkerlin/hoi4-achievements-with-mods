# HOI4 Achievements with Mods

[English](README.md) | [简体中文](README.zh-CN.md)

[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](LICENSE)
[![Platform: Windows 10/11](https://img.shields.io/badge/platform-Windows%2010%2F11-blue.svg)](#requirements)
[![PowerShell 5.1+](https://img.shields.io/badge/PowerShell-5.1%2B-5391FE.svg)](https://learn.microsoft.com/powershell/)

Keep earning Steam achievements in *Hearts of Iron IV* while mods are enabled. This tool patches the checksum gate inside `hoi4.exe` so a modded checksum no longer disables achievements. **Gameplay rules are not changed.**

> Ironman mode + single player are still required. Console, cheats, and multiplayer restrictions remain in place.

## Verified

| Item | Value |
|---|---|
| Game | Operation Postern v1.20.2.1.0f3f (cd8b) |
| `hoi4.exe` size | 56,600,184 bytes |
| Patch diff | Exactly 1 byte: offset `0x1769CA` (0-based), `0x85 → 0x31` |
| Backup | `hoi4.exe.backup`, byte-identical to the original |
| Verification | `fc /b` reports only that one difference |

Earlier builds are listed in [docs/how-it-works.md](docs/how-it-works.md). The patch is located via "signature + anchor", not a hardcoded offset; the offset above is for cross-checking only.
`status` parses the PE `.pdata` section and the anchored function directly to determine offline whether the patch is really active.
It also extracts the embedded `Operation Postern v<version>` string from the exe and compares it with the backup,
so **a same-size Steam update is still detected as a stale backup**.

## GUI (double-click)

Double-click **`Launch.bat`** in the repository root. The window shows:

- game folder, game version (including the exe-embedded version), `hoi4.exe` size and modification time, enabled mod count, current patch state, and backup state (with version comparison);
- **Patch**: downloads and SHA-256-verifies the patcher, backs up the exe, applies the patch, and re-checks at the byte level. Every step is logged line by line; a stale backup is preserved automatically and the current version's backup is rebuilt;
- **Restore** / **Refresh** / **Open game folder**.

Downloads run asynchronously in the background, so the window stays responsive; if GitHub fails, the built-in gh-proxy / ghfast mirrors are tried.

The GUI can also run without a window:

```powershell
.\scripts\Hoi4AchievementsGui.ps1 -RunAction patch     # patch directly
.\scripts\Hoi4AchievementsGui.ps1 -RunAction restore   # restore directly
.\scripts\Hoi4AchievementsGui.ps1 -SelfTest            # print version and state only
```

## Command line

```powershell
# 1. Patch: locate the game, download and SHA-256-verify the patcher, back up the exe
.\scripts\Patch-Hoi4.ps1 -Action patch

# 2. Byte-level verification: exactly 1 byte should change (85 -> 31)
.\scripts\Patch-Hoi4.ps1 -Action verify

# 3. Check status / restore
.\scripts\Patch-Hoi4.ps1 -Action status
.\scripts\Patch-Hoi4.ps1 -Action restore
```

Blocked by the PowerShell execution policy:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\Patch-Hoi4.ps1 -Action patch
```

If the game is not in the default Steam library, pass the folder explicitly:

```powershell
.\scripts\Patch-Hoi4.ps1 -Action patch -GameDir 'E:\SteamLibrary\steamapps\common\Hearts of Iron IV'
```

## Actions

| Action | Effect |
|---|---|
| `patch` | Apply the patch; stale backups are kept as `.backup.old-*`; a missing/unusable backup is rebuilt from the patched exe |
| `status` | Offline check of the gate and backup state (no patcher needed) |
| `restore` | Restore from `.backup`; refuses a stale backup (size, embedded version, or gate offset mismatch, or a modified backup gate) |
| `verify` | Compare the exe with the backup; requires exactly 1 byte `0x85 → 0x31` |
| `rebuild-backup` | Rebuild a correct `.backup` from an already-patched exe |

## Language

Scripts, the GUI, and logs are in English by default and switch to Chinese automatically on Chinese Windows. Override per run:

```powershell
.\scripts\Patch-Hoi4.ps1 -Action status -Language zh
.\Launch.bat -Language zh
$env:HOI4_PATCH_LANG = 'en'   # or 'zh'; applies to every script
```

Documentation is available in both languages: [README.md](README.md) and [README.zh-CN.md](README.zh-CN.md); [docs/how-it-works.md](docs/how-it-works.md) and [docs/how-it-works.zh-CN.md](docs/how-it-works.zh-CN.md).

## Requirements

- Windows 10/11, Steam version of HOI4
- Ironman mode + single player
- Internet access on first run to fetch the patcher (GitHub directly or the built-in mirrors; SHA-256 verified in either case)

## Layout

```
Launch.bat                         Double-click to open the GUI
scripts/Hoi4AchievementsGui.ps1    GUI (also -SelfTest / -RunAction for headless use)
scripts/Common.ps1                 Shared: Steam library discovery, SHA-256, download, gate inspection, backup maintenance, localization
scripts/Patch-Hoi4.ps1             CLI entry point (patch/status/restore/verify/rebuild-backup)
scripts/Verify-Patch.ps1           Byte-level diff verification
scripts/Build-Release.ps1          Build a source-only release zip and print its SHA-256
docs/how-it-works.md               How it works, measured offsets, backup/restore, version adaptation
docs/how-it-works.zh-CN.md         Chinese translation of the how-it-works guide
```

The repository contains no binaries. The patcher is downloaded at runtime, verified, and cached in the game folder for reuse.

## Re-patch after updates

Steam updates, file-integrity checks, and reinstalls replace `hoi4.exe`:

```powershell
.\scripts\Patch-Hoi4.ps1 -Action status   # "Not patched" means you need to re-patch
.\scripts\Patch-Hoi4.ps1 -Action patch
```

A backup from an older version is never overwritten by the patcher.
`patch` first renames an unusable backup (size, embedded version, or gate offset mismatch) to `hoi4.exe.backup.old-<timestamp>`,
then lets the patcher write the current version's backup;
if the exe is already patched but has no usable backup, it rebuilds one directly from the exe
(the gate differs by only 1 byte, so it can be reverted exactly).
`restore` refuses backups with a mismatched size, version, or gate offset, so it never downgrades the game.

## Troubleshooting

| Symptom | Fix |
|---|---|
| `not supported on this version` | The upstream signature does not cover this build; see version adaptation in `docs/how-it-works.md` |
| Status says "Patched" but the backup is from an old version | Run `-Action patch`: the old backup is preserved and a current one is rebuilt |
| `restore` refuses the backup | The backup is from an old version; run `-Action patch` first, or verify game files in Steam |
| Download fails | The script tries GitHub and the gh-proxy/ghfast mirrors and verifies the hash; if that still fails, download the patcher manually and place it in the game folder; it will be verified and reused |
| Game not found | Add `-GameDir '<folder containing hoi4.exe>'` |
| Antivirus/EDR alert | Modifying the executable is expected behavior for this local single-player tool |

## Risks and compliance

- Only the local `hoi4.exe` is modified; only single-player Ironman achievements are affected. No console, no multiplayer changes, no gameplay changes.
- HOI4 has no VAC, but modifying an executable is a gray area; a future Paradox detection could break this tool.
- Do not distribute a modified `hoi4.exe` (copyright). This repository ships scripts only.
- Use at your own risk.

## Distribution and Workshop

Release archive (source only, no binaries):

```powershell
.\scripts\Build-Release.ps1 -Version 1.0.1
# -> dist/hoi4-achievements-with-mods-v1.0.1.zip, plus its SHA-256
```

CI builds the zip on every push/PR and uploads it as a workflow artifact. Pushing a `v*` tag also publishes it as a GitHub Release.

**This tool cannot be a HOI4 Workshop mod.** Reasons:

- Workshop mods can only provide game data (`common/`, `gfx/`, `localisation/`, etc.) and cannot modify `hoi4.exe`;
- Achievement checksum verification lives inside the engine executable; mod scripts have no way around it;
- Steam Workshop does not allow distributing executable patches for a game, and subscribers would not receive the patch automatically.

A Workshop item could at best be an empty "instructions/helper" mod, which cannot unlock achievements. This tool is therefore distributed as a zip / GitHub Releases, and each player runs it locally.

## Acknowledgments

- [IlliaYalovoi/universal-checksum-patcher](https://github.com/IlliaYalovoi/universal-checksum-patcher) (MIT): the actual patching tool; these scripts wrap and verify it.
- Community Ghidra reverse-engineering (Steam guide "How to Play with Mods and Get Achievements").
