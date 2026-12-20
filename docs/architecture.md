# Architecture and switch invariants

The Python tools work on bytes and directories. PowerShell manages trusted, prepared profiles. The reviewed manifest is the handoff between them. The demo runs both against an isolated tree.

```mermaid
flowchart TD
  A[Closed game and manager] --> B[Acquire exclusive project lock]
  B --> C{Journal present?}
  C -->|Yes| D[Stop for manual inspection]
  C -->|No| E[Validate manifests and active installation]
  E --> F[Check capacity and back up saves]
  F --> G[Stage or verify cached route]
  G --> H[Check processes again]
  H --> I[Journal intent then move]
  I --> J{All moves including Active.txt complete?}
  J -->|More| I
  J -->|Yes| K[Clear journal and release lock]
  J -->|Exception| L[Undo completed moves in reverse]
  L -->|Success| K
  L -->|Blocked| D
```

## Prepared installation

The scripts target Windows with Steam build 11636119. Keep the checkout on the game volume, outside the installation. Close RE2 and Fluffy. Use a clean game and independently backed-up saves. Never run two checkouts against one installation. Use ordinary directories without junctions or symlinks.

1. Inspect [config.example.json](../config.example.json). Set SteamRoot and GameDirectory in an ignored copy named config.local.json if registry or library discovery is ambiguous. SteamRoot owns userdata. GameDirectory contains re2.exe and must have the corresponding app manifest two levels up.
2. From the project root, write the local guard with `$env:COMPUTERNAME | Set-Content ./host.local.txt`. This prevents accidental cross-machine reuse. Anyone who controls the directory can change it.
3. Supply trusted local inputs at the relative `File` paths from the route CSVs. Prepare the 33 [common files](../manifests/Common.csv) in `Common`. The project supplies [Notes](../src/lua/rpd.lua). Settings and third-party binaries must come from the local setup. Review machine-specific configuration differences before adopting a local baseline.
4. For Extended, follow [the build instructions](extended.md#assemble-offline). The [Opening delta](../manifests/Opening.csv) replaces exactly one objective destination. Both supplied selectors stay in Source. The [project adapter](../src/lua/RPD_ClaireB_Extended.lua) is present only while Extended is selected. [The localization layer](localization.md) runs after route resolution.
5. Start with `./Test-Manifests.ps1` and `./RPD-Check.cmd`. Off checks for occupied targets. Existing installations use their own Active.txt and backups. Never copy a blank state over them. Deactivate the previous version before migrating a prepared installation. Preserve personal configuration and save backups.
6. Run `RPD-Backup.cmd`, check the hash ledger and choose a route. `RPD-Restore.cmd` parks managed files. The next activation reuses those same roots, including private configuration and controller data.

### Local options

| Boolean | When enabled |
|---|---|
| `Russian` | Resolve reviewed MSG rows into `Localization/ru`. Set only after building the overlay. |
| `RequireSaves` | Refuse a switch when backup found no RE2 save slots. Use for an existing campaign. |
| `VerifySources` | Have Check verify all base inputs, both additional layers as applicable and the generated patch. Requires the complete prepared set. |
| `VerifyBase` | Also verify the local `BaseHashes.csv` and three nonempty PAKs. This includes source validation. |

All four default to false. `BaseHashes.csv` is a private pre-modification inventory of trusted original root files with `Path` and SHA-256 `Hash` columns. Use the same build and include the three real PAKs. The manager reads only the filename component under the configured RE2 directory. Never create a baseline from an unverified installation just to pass Check.

### State associated with a switch

A variant marker prevents unlocalized legacy caches from being mistaken for translated ones. The selected cache is still hashed before use. An optional controller icon is moved separately only when it has the known path and digest. An Extended switch writes `RPD_Profile.json` for the adapter. Switching out parks its diagnostic snapshot in the project’s private Runtime directory. `Inactive.txt` refers to the previous common roots after Restore. These moves use the same journal as the native tree and Active.txt.

## Transaction boundary

The exclusive file handle serializes cooperating processes using this checkout. Every switch selects a complete natives tree. An occupied destination fails. The journal contains a source and destination before each rename. Only successful moves enter the in-memory stack. Active.txt is replaced last. Cached trees move inside the same journal boundary. Staging and backup directories may remain after failure.

For m moves, the stack uses O(m) path pairs and rollback performs at most m reverse moves plus path checks. Same-volume renames avoid copying payloads during the switch itself. Staging and verifying B bytes across F files takes O(B + F) I/O with bounded path lengths. Backups require extra copies and hash passes for saves. Cache selection sorts T transaction directories in O(T log T) comparisons. The fixed 10 GiB guard is a minimum, not a prediction of required space.

Hashes are strict for staged content. Live checks allow three editable settings files to change, checking only their presence. Deactivation moves whole managed directories including user additions. The sequence is not a single atomic operation. A crash, external writer or failed rollback requires [manual recovery](recovery.md).
