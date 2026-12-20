# From layers to a reviewable profile

```mermaid
flowchart TD
  A[Ordered extracted layers] --> B[Reject links and invalid roots]
  B --> C[Lowercase STM paths and normalize separators]
  C --> D{Duplicate in one layer?}
  D -->|Yes| E[Reject ambiguous layer]
  D -->|No| F[Hash files and look up previous winner]
  F --> G{Earlier row?}
  G -->|No| H[Store candidate]
  G -->|Yes| I{Equal SHA-256?}
  I -->|Yes| J[Record identical]
  I -->|No| K[Flag for review]
  J --> H
  K --> H
  H --> L[Export sorted winners and ordered overlaps]
```

Run `python -m tools.scan Source report HD/natives LeonA/set/natives LeonPatch/natives` with your own extracted directories. Each argument after the new output directory is relative to Source. The first component labels the layer. Input order gives later files priority. Each overlap compares the incoming file with the current winner, so three copies produce two records. A deterministic candidate is useful for review, but the tool never installs it. Avoid symlinked trees, special Windows names and untrusted input. A report may expose filenames. Inspect CSV as text before sharing.

The [reviewed decisions](../manifests/Conflicts.csv) include optional layers. Seven Claire overlaps were identical. Eighteen optional scene files already matched Continuity. One Leon and six Claire replacements follow the [add-on instructions](https://www.nexusmods.com/residentevil22019/mods/2991?tab=files). For eight textures per route the scenario won. Standard Claire B retains its own objective file. The two Extended variants use the validated [26-objective merge](binary-format.md) instead. That accounts for all 49 rows. Scanner output only distinguishes identical bytes and differing overrides. Human review supplies the other categories.

The [content audit](findings.md#content-comparisons) also compared nested references and texture levels. The [Russian overlay](localization.md) applies only to the winning layer at the original digest. It cannot change a Claire document back to its pre-Continuity version.

## Cost model

Let N count all directory entries, F selected files, P total path characters, D input bytes, U unique keys and C collisions. With bounded path lengths, discovery sorts siblings in O(sum d log d) comparisons for directory sizes d, plus O(N) metadata checks. Long paths add construction and comparison costs. The entry list, pending directories and per-layer set retain up to O(N + P) space. SHA-256 reads O(D + F) work in 1 MiB chunks plus retained row metadata. A Python dictionary gives expected O(F + P) grouping time. Sorting the winners adds O(U log U) string comparisons. Winners and the overlap list require O(U + C) records beyond the input. Reports are proportional to emitted bytes.

PowerShell stores a case-insensitive path → hash table per profile. For M rows and K reviewed conflicts, basic checks take expected O(M + K) dictionary operations plus CSV parsing and string work. NoHD comparison filters the full profile and uses Compare-Object across four fields. Widely reordered rows may require quadratic comparisons. The CSVs and tables are resident in memory. A digest proves agreement with the supplied manifest only. Review the origin of the manifest separately.

## Reproduce the benchmark

```bash
python -m tools.benchmark --repeats 5
```

![Median stage durations in milliseconds](../assets/benchmark.svg)

| Total files | Discovery ms | SHA-256 ms | Lookup and sort ms | Overlaps |
|---:|---:|---:|---:|---:|
| 100 | 29.385 | 13.265 | 0.094 | 20 |
| 1000 | 351.864 | 165.959 | 0.576 | 200 |
| 10000 | 3496.040 | 1725.295 | 4.565 | 2000 |

Windows 11 AMD64, Python 3.12.16, isolated workspace. Each row uses two equal layers of 256-byte files. One fifth of all entries overlap, half identical. Five consecutive runs use the same files, without flushing caches. Values are per-stage medians measured with perf_counter_ns. Creation, cleanup and CSV output are excluded. Metadata access and opening small files dominate these measurements. Virtualization, disk cache and antivirus affect timings. Large textures have a different cost profile.

## Profile completeness

A missing HD-only row disappears from the NoHD comparison by design. To catch that omission, the validator checks each of the six route variants and Common against [PathSummary.csv](../manifests/PathSummary.csv). Each row pins a count and a SHA-256 of the lowercased destination paths, sorted in ordinal order and encoded as UTF-8 with one LF after each path. Sorting costs O(M log M) comparisons per profile and the serialized list requires O(P) space for P path characters. Row order and CSV line endings do not matter.

The path digest detects accidental edits even when a different path replaces the missing one. File contents are verified separately. A baseline edited alongside a manifest is not independent evidence of authenticity. Do not regenerate it to silence a failure. For an intentional change, review the actual destination list against the extracted layers first. Print the proposed summary and inspect the diff before updating the baseline.

```powershell
$routeName = 'LeonA'
$paths = (Import-Csv -LiteralPath "manifests/$routeName.csv" -Encoding UTF8).Path
& ./src/powershell/Get-RPDPathSummary.ps1 -RouteName $routeName -Paths $paths
```
