# Compatibility evidence · Steam RT 11636119

[Profiles](profiles.md) · [Conflict table](../manifests/Conflicts.csv) · [Rebuild](extended.md) · [Language audit](localization.md)

## Evidence boundary

The original Leon A playthrough was completed before this change. Preparation used hashes, parsed resources, synthetic hooks and a separate installation copy. No Extended game session was observed. File selection by the engine, reliable checkpoints, visual fit and actual progression remain open.

The review covered the published route, Continuity and Opening pages, indexed files, posts, bug and change information, GitHub, [community documentation](https://github.com/Havens-Night/REEngine-Modding-Documentation), translation searches and format tools. Direct access to some Nexus tabs was denied. No verifiable public Russian pack or ready-made compatibility patch for this exact combination surfaced in accessible material. The project reuses [REasy](https://github.com/seifhassine/REasy/tree/28be64416c7b6f7dd85a9b3cacdd484ac586b379), the existing [purpose generator](../tools/purpose.py), the [RT type schema](https://github.com/alphazolam/RE_RSZ/blob/main/rszre2rt.json) and REFramework’s [Lua SDK](https://refdocs.praydog.com/api/sdk.html).

## Loose File Loader

[Opening’s installation instructions](https://www.nexusmods.com/residentevil22019/mods/2671?tab=description) specify Fluffy and advise disabling Loose File Loader. The warning is stronger for the non-RT build. [The author’s related discussion](https://www.nexusmods.com/residentevil22019/mods/2508?tab=posts) describes occasional bugs and a precaution. No reproducible cause specific to the single-loader RT arrangement was established.

The prepared setup has one REFramework entry point from [RE2DLSS 2.1.1](https://github.com/GreatDanish1026/RE2DLSS/releases/tag/v2.1.1), one native tree and no simultaneous Fluffy deployment. All three nonempty archives matched the local baseline. The [bundled loader implementation](https://github.com/praydog/REFramework/blob/2463061542085daa3f2e57ac501976818956da7a/src/mods/LooseFileLoader.cpp#L319-L420) checks loose paths during archive lookup. A hit changes the lookup result. Two manifest rows at the same path cannot be active simultaneously. There was no evidence of a second installed copy of the objective list or a second profile loader. This cannot exclude engine caching, other scene-level incompatibilities or multiple requests for one resource.

The previous session reported a missing `via.io.file.exists` method, followed by a path lookup candidate and initialization. The [fallback in this revision](https://github.com/praydog/REFramework/blob/2463061542085daa3f2e57ac501976818956da7a/src/mods/LooseFileLoader.cpp#L183-L296) explains that sequence. Loose-file logging was disabled. The on-disk hash identifies the candidate that should win. There is no runtime proof of the merged file being consumed. The manager keeps LFL enabled and rejects a conflicting configuration. Leave Fluffy closed. Do not mix the two installation methods.

## Content comparisons

| Inputs inspected | Result |
|---|---|
| 49 recorded overlaps | 7 identical, 18 optional duplicates, 7 intentional add-on overrides, 16 route texture wins, 1 objective merge |
| 591 unique TEX payloads | Header and mip bounds checked. Of 124 comparable levels across both route conflict lists, 38 were byte-identical. Dimensions and encoding differ on several pairs. The route wins to preserve its art. |
| 129 SCN and 13 USER inputs plus 112 stock counterparts | Parsed types, strings, message identifiers and nested resource paths. One overwritten Leon scene needed a four-byte in-memory pad at the last zero vector for inspection. The winning Continuity file parsed directly. |
| Nested path coverage | 1,090 distinct paths in Leon A, 1,462 in Claire B and 1,834 in Extended. All resolved to a profile file or a normalized name in the local archive index. Of 500 Opening paths, 20 matched its own loose resources. Dynamic lookups remain untested. |
| Motion and camera lists | 47 motion lists with 250 nonzero references, 8 camera lists with 81 references. Checked bounds, signatures and payload slices using the [format reference](https://github.com/alphazolam/RE-Engine-010-Templates/blob/main/RE_Engine_motlist.bt). One changed list goes from 5 to 16 entries. No full animation playback test. |
| Timeline overrides | A 256-byte zero placeholder is superseded by a 449,736-byte Continuity track. Four of five supplied Opening timelines had a trailing table pointer at the end of the file or up to 12 bytes beyond it. The stock sample of 184 used a zero pointer. |
| Global variables | The active Claire table contains 4,082 variables versus 4,080 in stock. The added or changed identifiers were absent as literal GUIDs in Opening scene and user data. The adapter does not write those flags. |
| Audio and movies | 123 and 8 streamed sound IDs respectively match their two package indexes. The sets are disjoint. All 8 Opening bank tracks match their streaming IDs. Both video streams decoded, 174 and 189 frames. Text recognition on 44 sampled frames and the two UI textures found no additional readable sentences. OCR cannot rule out stylized lettering. |

**Timeline caveat.** REasy parsed one Opening timeline directly. For the other four, inspection used a temporary in-memory copy with alignment and the expected end record. This allowed inspection of the tracks and keys. No timeline bytes were changed in the profiles. One supplied file has an alternate filename. The number of active timelines cannot be inferred from the file count alone. The engine may ignore the trailing metadata. If playback stalls, report the profile and transition status and revert to standard Claire B. The [author’s posts](https://www.nexusmods.com/residentevil22019/mods/2671?tab=posts) also describe an intentional short delay at the end of a skip.

## Other components

The installed autorun scripts for upscaling, audio, music, Notes and DualSense did not contain a competing scenario selector. The new adapter is staged only in Extended. Both supplied Opening scripts are excluded, including renamed byte-equivalent copies detected after newline normalization. The RT metadata contains `setupLoadGameData`. A similarly named method targeted by the original selector was absent. The [state machine and tests](extended.md#what-the-adapter-does) cover a conservative retry.

The last local renderer log recorded native 3440×1440 DLAA. Frame generation was disabled. The [REFix](https://github.com/TheTedder/REFix/releases/tag/v0.5.3-beta.1) animation fix was enabled and dynamic difficulty remained enabled. Warnings included optional frame-generation components, FreeCam and a presentation code matching [DXGI_STATUS_OCCLUDED](https://learn.microsoft.com/en-us/windows/win32/direct3ddxgi/dxgi-status). No graphics, sound or input configuration was changed.

[DualSense Companion](https://github.com/vingt-2/dualsense-companion) uses DSX-format instructions. A separately installed DSX application does not imply a second active bridge. The last status recorded one connected controller and no active script error. An absent optional configuration file caused a parser warning. The profile manager recognizes one optional texture by path and digest, preserves its presence or absence, and checks for movement during staging. Trigger feel and audio levels still require a human check.

## Verification method

The integration run used a separate copy of the prepared assets, mock Steam userdata and an inert executable placeholder. It exercised the real CMD wrappers, all six profiles, cache reuse, an inactive cycle, controller presence and absence, backup verification and a blocked final rename during both a route change and deactivation. The independently checked fallback removed the Opening adapter, profile marker, live trace and native overrides. No real save was used as a fixture.

The public [PowerShell suite](../tests/Extended.Tests.ps1) uses generated payloads at the reviewed paths. The [Lua fixtures](../tests/test_flow.py) run 75 cases each in Lua 5.3 and 5.4. They model calls and fields. They cannot establish engine call order or prove that a saved checkpoint retains a usable identity.
