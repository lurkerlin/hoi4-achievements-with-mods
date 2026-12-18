# How it works: why 1 byte unlocks achievements

[English](how-it-works.md) | [简体中文](how-it-works.zh-CN.md)

## The problem

Steam achievements in HOI4 unlock in Ironman single player. On startup the game computes a file checksum; any mod that changes the checksum marks "game not modified" as false, and achievements are disabled.

## The gate (checksum gate)

In `hoi4.exe`, the check from `gameapplication.cpp` looks like:

```asm
test eax, eax      ; 85 C0    eax = whether files were modified
setz r8b           ; 0F 94 /r r8b = 1 when unmodified (eax==0)
call ...
```

Replace `test eax,eax` with `xor eax,eax` (`31 C0`): eax is always 0, `setz` is always 1, and "unmodified" is always true.
`85 C0` → `31 C0`: the second byte is unchanged, so only **1 byte** is actually modified.

## Locating it: pattern + anchor, no hardcoded address

The upstream patcher's rule (`internal/core/signatures.json`):

```json
"hoi4.exe": {
  "sites": [{
    "id": "checksum_gate",
    "anchor": "Active Mod Count:",
    "find": "85 C0 0F 94 ?? E8",
    "patchOffset": 0,
    "expect": "85 C0",
    "replace": "31 C0",
    "requireInFunc": true,
    "expectMatches": 1
  }]
}
```

Constraints:

1. `find` matches `test eax,eax; setz r8b; call`, with the register byte wildcarded.
2. The match must live inside the `.pdata` function that references the string `Active Mod Count:` — this rules out false matches.
3. The match count must be exactly 1, otherwise writing is refused.
4. `expect` bytes are checked before writing; the file is backed up first and written atomically; running twice is a no-op.

## Measured on 1.20

| Item | Value |
|---|---|
| Version | Operation Postern v1.20.2.1.0f3f (cd8b) |
| `hoi4.exe` size | 56,600,184 bytes |
| Diff offset | `0x1769CA` (0-based) |
| Change | `0x85 → 0x31` |
| Differing bytes | 1 |

Cross-check:

```powershell
fc /b hoi4.exe.backup hoi4.exe
# 0001769CA: 85 31
```

The same gate was at `0x1767AA` in 1.20.0.0.8873 (56,556,664 bytes) and at `0x17671A` in 1.19.5.0.7c6c (56,535,160 bytes). Offsets move between versions, so the scripts re-locate the gate by signature and anchor rather than reading an old offset.

## Backup and restore

- The patcher only writes `.backup` when none exists, so an old backup survives a game update.
- The version number is extracted directly from the `Operation Postern v<version>` string embedded in the exe, not from `launcher-settings.json`; if the backup and current exe report different versions it is treated as stale even when both files have the same size.
- Before `patch`, the script renames a stale backup (size, embedded version, or gate offset mismatch) to `.backup.old-<timestamp>` so the patcher can write a current one.
- If the exe is already patched but has no usable backup, `patch` copies the exe and reverts the gate from `31 C0` back to `85 C0`, yielding a backup byte-identical to the original.
- `restore` refuses to run when the backup's size, embedded version, or gate offset differs from the current exe, so it never downgrades the game to an old exe.

## Version adaptation

When `status` reports `not supported on this version`, the upstream signature does not cover the current build:

1. Re-locate the gate with the upstream `cmd/toolkit`, or confirm it manually using the pattern/anchor rules above.
2. Verify: anchor function reference, unique match, `expect` bytes.
3. Do not blindly edit the offset or guess bytes.

## Limitations

- Only the checksum gate is lifted; Ironman, single player, and no-cheat rules still apply.
- Game updates overwrite `hoi4.exe`; re-patch afterward.
- Multiplayer achievements are unaffected (already disabled there).
- A mod cannot implement this itself: the check lives inside the engine exe, and mod scripts cannot modify it.
