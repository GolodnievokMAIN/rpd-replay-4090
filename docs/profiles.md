# Reference profiles

| Component | Version | Role |
|---|---|---|
| [Fix for Route A-B RT](https://www.nexusmods.com/residentevil22019/mods/2240) | 2.6.2 | Select Leon A or Claire B, one at a time |
| [Continuity Fix Addon RT](https://www.nexusmods.com/residentevil22019/mods/2991?tab=files) | 1.1 | Apply after the corresponding route |
| [HD Texture Pack RT](https://www.nexusmods.com/residentevil22019/mods/1115) | 3.01 | 438 additional textures after route overrides |
| [RE2DLSS](https://github.com/GreatDanish1026/RE2DLSS/releases/tag/v2.1.1) | 2.1.1 | Bundled REFramework, one loader, native DLAA with in-game TAA and FSR off |
| [REFix](https://github.com/TheTedder/REFix/releases/tag/v0.5.3-beta.1) | 0.5.3-beta.1 | Zombie animation fix with adaptive difficulty retained |
| [Muffled Audio Fix](https://www.nexusmods.com/residentevil22019/mods/2937) | 1.0 | Turns off in-game spatial audio after initialization |
| [Save Music Always Plays](https://www.nexusmods.com/residentevil22019/mods/2933) | 1.2 | Replays save room music |
| [Extended Opening RT](https://www.nexusmods.com/residentevil22019/mods/2671?tab=description) | 2.2 | Only in the two Extended variants, with the project adapter |
| [RPD Notes](../src/lua/rpd.lua) | Russian UI | Local field notes, F7 and original JSON keys |
| [DualSense Companion](https://github.com/vingt-2/dualsense-companion) | 1.8.1 | Optional external bridge, separate from the profile payload |

## Effective native trees

| Route | HD | NoHD | Russian MSG overrides | Objectives |
|---|---:|---:|---:|---|
| Leon A | 676 | 238 | 6 | Standard |
| Claire B | 697 | 259 | 16 | 27 |
| Claire B Extended | 786 | 348 | 17 | 26 |

All six share 33 managed common files. Counts exclude the optional controller texture, runtime JSON and the Extended script. Localization replaces winners in place. The HD difference is 438 files in every pair. Use separate slots for each route. Changing profiles never unlocks the second run.

[Assembly and first session](extended.md) · [Russian instructions](extended.ru.md) · [What the evidence covers](findings.md)
