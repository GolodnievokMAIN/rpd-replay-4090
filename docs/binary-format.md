# PurposeList · one USR container, two routes

[Implementation](../tools/purpose.py) · [Tests](../tests/test_purpose.py) · [RE2 RT type schema](https://github.com/alphazolam/RE_RSZ/blob/main/rszre2rt.json)

Two mods replace the same `purposelistuserdata.user.2`. A path comparison tells us which file would win. To find out whether both changes can survive, we need to compare objectives and everything they reference.

## Reproduced experiment

Positions below start at one in the original list. The third input was compared with the other two locally. The public merge command requires only the two pinned mod versions.

| Graph | Objectives | Bytes | RSZ table offset | Original positions removed |
|---|---:|---:|---:|---|
| Steam build 11636119 | 30 | 26288 | 52 | none |
| [Claire B 2.6.2](https://www.nexusmods.com/residentevil22019/mods/2240) | 27 | 22148 | 52 | 19, 23, 24 |
| [Extended Opening 2.2](https://www.nexusmods.com/residentevil22019/mods/2671) | 29 | 25772 | 56 | 4 |
| Candidate | 26 | 21648 | 52 | 4, 19, 23, 24 |

I decoded the original, pruned each set of positions and compared the full ordered graph against the corresponding file. All four comparisons passed, including byte-for-byte re-encoding in each file's own layout. The original SHA-256 was `3f282aab385a86317aa7781610eac93d39ad5c7cd323d1b261cb4e89277c2211`. The candidate SHA-256 was `32c2ee6ae9438022e50366b970bbafc2470398fa8a770638835edd93c237cbb4`.

## Layout accepted by this reader

All integers use little-endian order. The 48-byte USR wrapper must match the fixed header, including USR followed by a zero byte, three offsets of 48 at bytes 16, 24 and 32, and zeroed remaining fields. External resource tables are unsupported. RSZ starts at file offset 48. All offsets below are relative to RSZ.

| Offset | Width | Meaning in this subset |
|---:|---:|---|
| 0 | 4 | RSZ followed by zero |
| 4 | 4 | Version 16 |
| 8 | 4 | One root object |
| 12 | 4 | Instance count N, including null, 2–4096 |
| 16 | 8 | Zero, no external user data |
| 24 | 8 | Instance table at 52 or 56 |
| 32, 40 | 8 each | Equal offsets at start of field data |
| 48 | 4 | Root instance index N − 1 |

The instance table has N pairs of 32-bit type ID and schema CRC. CRC identifies the expected field layout. It does not validate the payload. The reader recognizes seven concrete pairs plus the zero sentinel. Data starts at the next 16-byte boundary after the table. Canonical encoding fills gaps with zero. Re-encoding catches reserved bytes or offsets that a structural check alone might accept.

`TYPES` is a small layout language. In `gG*2*511i` an objective has a GUID, a GUID list, progress and title reference lists, two activity references and a four-byte integer stored as raw unsigned bits. Uppercase letters or a star before a type number denote arrays. Counts and indices are four-byte aligned. Each array starts with a count limited to 4096. GUIDs occupy 16 bytes on eight-byte boundaries. Booleans retain one byte. Strings store a four-byte count of UTF-16LE code units followed by twice that many bytes. The reader checks decoding and keeps the original bytes, including any terminator. Each following string count is aligned separately.

## Why a reverse pass works

```mermaid
flowchart LR
  I[Check input hashes] --> D[Decode and re-encode each input]
  D --> A[Claire minus position 4]
  D --> B[Opening minus positions 18, 22, 23]
  A --> C{Same full graph?}
  B --> C
  C -->|No| X[Stop]
  C -->|Yes| S[Encode with offset 52]
  S --> V[Decode again and verify output SHA-256]
```

Opening already lacks original position 4, so later positions shift left once. These coordinates apply only to the pinned hashes. No objective names are guessed. A change to a surviving nested flag, activity or reference can make the equality check fail even when the counts match.

Each nonzero reference must point to an earlier instance of the expected type. Zero means null and is forbidden in the objective list. Thus the table is already in dependency order. After filtering the root list, mark the root and sentinel, walk indices backwards and add dependencies of each marked node to a set. Every parent has already been considered by the time a child is visited. A shared child is retained once. Sorting the live indices defines a dense old-to-new map. Reverse the collected records and rewrite scalar and array references through that map. The input reference lists stay unchanged.

For N instances, E reference slots, L live instances and B input bytes, decoding and canonical re-encoding take O(B + N + E) time and O(B + N + E) space under bounded layouts. Pruning takes O(N + E + L log L) time as a sorting upper bound and O(L + E) extra space for the set, mapping, copied records and rewritten edges. Scalar payloads are shared. Equality, output serialization and hashing also visit payload bytes. These are expected bounds for integer sets and dictionaries. The parser reads complete files into memory.

## Try it

```bash
python -m tools.purpose --sample
python -m tools.purpose claire.user.2 opening.user.2
python -m tools.purpose claire.user.2 opening.user.2 --output candidate.user.2
```

The first command constructs two synthetic objectives that share activity 1. Removing one leaves the other pointing at that activity. The other commands require locally obtained inputs in the stated order. Output creation uses exclusive mode. Keep it outside the game. No game data is bundled.

**Boundary:** this is a reader for one RT PurposeList subset. It rejects cycles, forward references, unknown CRCs and other table layouts. It cannot infer changes for new versions. The [Extended profiles](extended.md) install this output and a single project-owned scenario adapter. Standard routes exclude both. Progression, event order and save reloads still require an in-game check.
