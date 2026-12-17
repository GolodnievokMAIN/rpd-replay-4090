# RPD Replay 4090

[Русская версия](README.md) · [PowerShell manager](RPD-Manager.ps1) · [RSZ tool](tools/purpose.py) · [Conflict records](Conflicts.csv)

I wanted to replay Resident Evil 2 with consistent Leon A and Claire B campaigns. Each route needs a different set of files. This project switches between prepared profiles, checks file hashes and keeps a backup of local Steam saves.

| Profile | HD | Without HD | Conflict records |
|---|---:|---:|---:|
| Leon A | 676 | 238 | 9 |
| Claire B | 697 | 259 | 40 |

## Try it without the game

Run these commands from the repository root. The Python tools use only the standard library and require Python 3.10 or later.

```powershell
.\Test-Manifests.ps1
python -m unittest discover -s tests -v
# Optional integration suite with PowerShell 7 and Pester 5.7.1
Invoke-Pester -Path tests -Output Detailed
```

The first script checks relative paths, duplicates, hash syntax, profile differences and all 49 recorded conflict decisions. Pester exercises a temporary Steam library with synthetic files. Tests cover a damaged source, exclusive lock, insufficient space, rollback and an interrupted switch. [Windows CI](.github/workflows/checks.yml) runs these checks without the game.

## How switching works

The manager checks the host and acquires an exclusive lock. It verifies the active tree, copies Steam saves and settings, prepares the next profile and checks its hashes. It logs move intentions before replacing directories on the same volume. On an exception it reverses completed moves. If a process dies mid-switch, a remaining journal blocks further operations.

Keep a copy of the installation and saves. If interrupted, inspect `pending.jsonl` and `Transactions` before restoring anything. The last logged move may not have happened. Check both sides and the active profile hashes before archiving the journal. Never overwrite an occupied directory. See [recovery notes in Russian](docs/recovery.md).

## Local installation requirements

This repository manages an existing installation. It excludes game data, mod binaries, local Lua notes, experimental output and saves. A fresh clone alone cannot install the pack. See [versions and upstream links](README.md#состав).

- Use the Steam DX12 release, app 883710, build 11636119. Close RE2 and Fluffy before any action. Never layer Fluffy over an active profile.
- Keep the project and game in separate directories on the same volume. Leave at least 10 GiB free. Preserve all state, cache and backup folders when upgrading. Replace scripts and manifests together.
- Prepare `Source` using the relative File column and `Common` according to Common.csv. Run `$env:COMPUTERNAME | Set-Content .\host.local.txt` in the project directory. Steam libraries are detected automatically. To override them copy [config.example.json](config.example.json) to config.local.json and set SteamRoot and GameDirectory.
- Start with `RPD-Check.cmd`. Off only checks for unexpected managed roots. Use `RPD-LeonA.cmd` for the first run and `RPD-ClaireB.cmd` for the second, with separate save slots. NoHD variants omit 438 textures. Backup copies saves and settings. Restore disables mods while retaining game progress.

## Reproducing the binary experiment

Two mods edit the same objective list. The [USR/RSZ codec](tools/purpose.py) reads seven object types, checks CRCs and references, and round-trips both source files byte for byte. It retains the objectives common to both versions by using known deletion positions from a previous vanilla comparison. It then remaps references and requires both resulting graphs to match.

```powershell
python tools/purpose.py ClaireB/purposelistuserdata.user.2 Opening/purposelistuserdata.user.2
python tools/scan.py Source review-leon HD/natives "LeonA/Leon A v2.6.2/natives"
```

The first command expects Claire B 2.6.2 and Extended Opening 2.2. It verifies a 26-objective, 21,648-byte result in memory. Use `--output candidate.user.2` to create a new file outside the game. The second command inventories extracted STM layers, writing candidate and overlap CSVs to a new directory. Later layers take precedence in the report only.

The merged file is experimental and disabled. Lua hooks still need in-game testing. The original local setup reached Leon's gas station with DLAA at 3440×1440 on an RTX 4090. Neither full campaign nor sustained 144 FPS has been verified. The revised manager has been exercised on synthetic data.

OpenAI Codex assisted with implementation, testing and documentation. Game and mod assets belong to their respective owners.
