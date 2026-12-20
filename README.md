# RPD Replay

![RPD Replay](assets/banner.svg)

[English](README.md) · [Русский](README.ru.md)

![Python](https://img.shields.io/badge/Python-3.12-385670) ![PowerShell](https://img.shields.io/badge/PowerShell-7.4%2B-365678) ![Windows](https://img.shields.io/badge/Windows-profile_manager-464e55) [![MIT](https://img.shields.io/badge/license-MIT-497657)](LICENSE) [![CI](https://github.com/GolodnievokMAIN/rpd-replay-4090/actions/workflows/checks.yml/badge.svg?branch=main)](https://github.com/GolodnievokMAIN/rpd-replay-4090/actions/workflows/checks.yml)

Two Resident Evil 2 Remake mods replace the same objective list. RPD Replay merges the shared graph, verifies a private Russian overlay and switches six Windows profiles for Leon A and Claire B.

**[Claire B Extended](docs/extended.md)** is an opt-in experiment. Both HD variants have passed isolated switch and rollback tests. The introduction and checkpoint recovery still need a gameplay test. [Review the evidence](docs/findings.md).

**Try it without the game.** From the repository root with Python 3.12 on PATH and PowerShell 7.4+ on Windows, run the demo below.
```powershell
pwsh ./demo.ps1
```

Python alone can run `python -m tools.purpose --sample` on synthetic binary data.

## Motivation

I wanted to replay both routes without guessing which files were still installed. A hash told me when two versions differed. It took a closer look at the references inside the file to see which changes could coexist.

## Features

- Scan extracted mod layers, identify identical files and flag conflicting replacements.
- Resolve six profiles, including two Extended variants, with a single verified winner per destination.
- Check 29 MSG inputs and reread every rebuilt language cell with [REasy](docs/localization.md).
- Guard the introduction by run identity and record the latest 16 events locally.
- Back up saves, switch the prepared profile and undo completed moves on error.
- Decode a specific RT PurposeList layout and check byte-for-byte serialization.

## Architecture

```mermaid
flowchart LR
  A[STM layers] --> B[Python scanner]
  B --> C[CSV review]
  C --> D[Profile manifests]
  D --> E[PowerShell manager]
  E --> F[Backup and journal]
  E --> G[Active profile]
  B -.-> H[USR / RSZ analysis]
  H -.-> C
  I[Local Russian overlay] --> D
  J[Extended Lua adapter] --> E
```

[Switch sequence and invariants](docs/architecture.md) · [Recovery](docs/recovery.md)

## Quick start

The demo builds two temporary profiles, compares their files, switches to B and corrupts a staged file in A. It runs the same move and hash helpers used by the manager. A failed check rolls back to B. The demo removes its temporary directory without consulting Steam.

![Actual terminal output using synthetic files](assets/demo.svg)

## Usage

For a prepared Windows installation, read the [setup requirements](docs/architecture.md#prepared-installation) first. Close the game and Fluffy. Keep one manager per installation.

| Entry point | Effect |
|---|---|
| `RPD-Check.cmd` | Verify the active profile and optionally the prepared sources and game baseline |
| `RPD-Backup.cmd` | Copy local Steam saves and settings |
| `RPD-LeonA.cmd` / `RPD-ClaireB.cmd` | Activate one route |
| `RPD-LeonA-NoHD.cmd` / `RPD-ClaireB-NoHD.cmd` | Use the smaller variant |
| `RPD-ClaireB-Extended.cmd` / `RPD-ClaireB-Extended-NoHD.cmd` | Select the [experimental second run](docs/extended.md) |
| `RPD-Diagnostics.cmd` | Read the last Extended snapshot and framework error counts |
| `RPD-Restore.cmd` | Deactivate managed mods and keep save progress |

## Conflict detection

The scanner writes candidate.csv and overlaps.csv to a new report folder. The first command below needs your own extracted layers. The benchmark generates its own inputs.

```bash
python -m tools.scan Source report HD/natives LeonA/set/natives LeonPatch/natives
python -m tools.benchmark --repeats 5
```

[49 reviewed decisions](manifests/Conflicts.csv) · [Algorithm, complexity and benchmark](docs/conflict-resolution.md)

## Binary format analysis

The original has 30 objectives. Claire B retains 27, Extended Opening retains 29, and the two independent reductions yield the same 26-objective graph. The [binary walkthrough](docs/binary-format.md) explains why removing an objective can leave a shared activity alive and how to verify the resulting 21,648 bytes.

## Technical challenges

A relative path can collide after Windows case folding. A dependency can survive through a second reference. A cached route can move successfully before the next rename fails. The [tests](tests) exercise these boundaries using small, inspectable inputs.

## Testing

The demo uses the Python standard library. For development, install Ruff 0.14.10, Lupa 2.9 for Lua 5.3 and 5.4, Pester 5.7.1 and PSScriptAnalyzer 1.24.0. Run from the project root.

```powershell
python -m unittest discover -s tests -v
ruff check tools tests --select E4,E7,E9,F,I,UP
ruff format --check tools tests
./Test-Manifests.ps1
Invoke-ScriptAnalyzer -Path . -Recurse -Severity Error,Warning
Invoke-Pester -Path tests -CI
```

### Tested environment

Windows 11 · RTX 4090 · 3440×1440 · 144 Hz · DirectX 12 · Steam 11636119. The previous Leon A run was completed with native DLAA recorded. The [test matrix](docs/findings.md#verification-method) distinguishes isolated switches and mocked callbacks from in-game results.

## Limitations

This repository supplies the manager, generators, original scripts and metadata. Bring your own game, mod sources and reviewed private catalogue. [Rebuild the localization](docs/localization.md) before enabling it. The generator accepts the pinned RT versions. The standard routes omit Opening. A successful hash check cannot establish which assets the game will load.

## Next gameplay checks

Verify the introduction, objective updates, return to scenario 3 and a reload from a separate slot. Keep earlier saves intact. Use [the fallback procedure](docs/extended.md#diagnostics-and-fallback) if progression stops.

## Contributing

See [contribution guidelines](CONTRIBUTING.md) and the [changelog](CHANGELOG.md).

## Acknowledgements

Thanks to [RE_RSZ](https://github.com/alphazolam/RE_RSZ), [REFramework](https://github.com/praydog/REFramework), [RE2DLSS](https://github.com/GreatDanish1026/RE2DLSS) and the [mod authors](docs/profiles.md). I used AI assistance for development, testing and documentation.

## License

The project's original source code is available under the [MIT License](LICENSE). Game assets, mods and other third-party materials remain subject to their authors’ terms.
