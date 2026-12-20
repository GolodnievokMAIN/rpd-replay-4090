# Russian overlay · reproducibility

[Generator](../tools/localize.py) · [Metadata only](../manifests/Messages.csv) · [Tests](../tests/test_localize.py) · [Русская инструкция](extended.ru.md)

Russian text is a local component. The public repository carries no extracted sentences, finished MSG files or translated dialogue. **An exact rebuild requires the original private catalogue** and the pinned mod versions. A new contributor can supply independently reviewed text and obtain a new local ledger.

## Scope and counts

A record means a named MSG entry. A cell means one language in one version of a file. One record can contain many lines, cues or formatting tags.

| Measurement | Result |
|---|---:|
| Supplied MSG files across five layers | 29 |
| English/Russian pairs compared against the matching stock version | 9,057 |
| Changed English cells, including controls and deliberate blanks | 76 |
| Nonempty English with an empty Russian cell before correction | 8 |
| Files rebuilt and reread | 25 |
| Language cells checked in the rebuilt files | 75,755 |
| Russian cells changed across both formats and all layers | 38 |
| Lower-layer edits shadowed by Continuity | 4 |
| Winning edits including two end markers | 34 |
| Visible winning cells with format duplicates | 32 |
| Distinct displayed changes after collapsing versions and identical route text | **15** |

The 15 consist of two fields for the known Leon document, nine entries across six Claire documents, two subtitle tracks, one item name and one difficulty description. A missing Russian terminator was also restored in both Leon files. The 15 count excludes UI captions in project Lua. The two intentionally hidden route selectors and the blank page slots retain their source semantics. No unresolved missing Russian cells remain among the reviewed English changes. None of the 15 displayed fixes have been verified in the renderer.

The stock objective table contains 65 entries. The merged file refers to 44 of them, including the intentional blank. These are message references, distinct from the 26 objectives. The objective tree needs no new translated table.

## Review and rebuild

1. Use Python 3.12 and check out [REasy v0.7.6](https://github.com/seifhassine/REasy/tree/28be64416c7b6f7dd85a9b3cacdd484ac586b379) outside the project. Its MSG handler imports Qt even in headless mode. The tested MSG environment used PySide6 Essentials 6.9.3 and its matching Shiboken. A full REasy setup is unnecessary for the synthetic tests.
2. Keep the unmodified mod files at the relative `File` paths from the ledger. For a stock comparison provide an independent read-only mirror of the corresponding 19 stock paths beginning with `natives`. Use the same Steam RT build, including the applicable patches. The generator never edits an archive.
3. Keep the UTF-8 catalogue outside source control. The outer key is the ledger’s `Mod`, the next key is the filename before `.msg.` and the innermost key is the entry name. Supply the entire replacement Russian cell. Both MSG formats of the same group use one review. An invented partial example follows.

```json
{
  "Opening": {
    "sample_group": {
      "DEMO_CAPTION": "Пример",
      "DEMO_END": "<END>"
    }
  }
}
```

4. Run from the repository root in an isolated shell with the checkout on the Python import path. Choose a fresh output directory. Commands below are separate modes.

```powershell
$env:PYTHONPATH = (Resolve-Path ../REasy).Path
python -m tools.localize --root . --stock ../stock-mirror
python -m tools.localize --root . --catalog Localization/catalog.local.json
python -m tools.localize --root . --catalog Localization/catalog.local.json --out Localization/ru
```

The stock audit is a triage report. Many identical strings are technical placeholders, brand names or control tokens. Inspect changed English and Russian text, unchanged Russian matches, grammar, names, map terminology and cue boundaries together. The original source SHA-256 must agree before the codec runs.

The builder edits only language code 6. REasy’s string-only path preserves the input ordering of the item and event tables. A complete structural rebuild can reorder those entries. Every result is read again against an independent snapshot of the intended edit, including the header, order, language list, UUIDs, sound IDs, attributes and every other cell. Publishing an output file also requires byte-for-byte read-back. Keep the pinned REasy revision because the two string serialization methods are internal.

One reviewed track was missing a page under an existing cue. Its catalogue entry uses `{"insert_page": 2, "text": "..."}` with a zero-based index and the entire corrected text. The builder requires exactly one missing page, identical timing and control tags, and unchanged subsequent pages. The new page came from the corresponding official Russian track. The other track received a wording and punctuation correction. English audio and English subtitles stay untouched by the overlay.

For an independent translation, `--custom --out <new-directory>` records a private `Messages.local.csv` alongside the alternative files. It still checks input hashes, groups, edit counts and serialization. Review each difference. Only in a private installation, pair that ledger as `manifests/Messages.csv` with its matching output tree and keep a backup of the prior pair. Never replace a live profile’s ledger or set `Russian` to a different value while its old files are installed. Deactivate cleanly first.

## Selection

```mermaid
flowchart LR
  A[Route files] --> B[Continuity winners]
  B --> C{Extended?}
  C -->|Yes| D[Opening and merged objectives]
  C -->|No| E[Winners]
  D --> E
  E --> F{Layer + path + input digest match?}
  F -->|Yes| G[Verified local Russian MSG]
  F -->|No override| H[Original winner]
  F -->|Unexpected source| I[Stop]
```

The six effective profiles use 6, 16 or 17 translated files per route type, independent of HD. Both versions of a lower-layer Claire document stay in the local build for audit. The installed profiles always select the matching Continuity version. The [Russian Notes UI](../src/lua/rpd.lua) retains its original JSON keys, selected campaign and F7 behavior.
