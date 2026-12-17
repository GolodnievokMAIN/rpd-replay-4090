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
3. Supply trusted, extracted Source files at the relative File paths in the route CSVs. Provide the contents of Common according to [Common.csv](../manifests/Common.csv). The published Common list includes a private notes script and machine-specific settings. A fresh checkout alone cannot reconstruct this installation. Maintain matching local manifests if your files differ. Never bypass verification to make a mismatched file load.
4. Start with `./Test-Manifests.ps1` and `./RPD-Check.cmd`. Off checks for occupied targets. A switch validates the staged tree before deployment. Existing installations use their own Active.txt and backups. Do not copy a blank state over them.
5. Use RPD-Backup.cmd to snapshot local Steam data, then select a route. RPD-Restore.cmd deactivates the managed files. Keep independent backups before changing a real installation.

## Transaction boundary

The exclusive file handle serializes cooperating processes using this checkout. Every switch selects a complete natives tree. An occupied destination fails. The journal contains a source and destination before each rename. Only successful moves enter the in-memory stack. Active.txt is replaced last. Cached trees move inside the same journal boundary. Staging and backup directories may remain after failure.

For m moves, the stack uses O(m) path pairs and rollback performs at most m reverse moves plus path checks. Same-volume renames avoid copying payloads during the switch itself. Staging and verifying B bytes across F files takes O(B + F) I/O with bounded path lengths. Backups require extra copies and hash passes for saves. Cache selection sorts T transaction directories in O(T log T) comparisons. The fixed 10 GiB guard is a minimum, not a prediction of required space.

Hashes are strict for staged content. Live checks allow three editable settings files to change, checking only their presence. Deactivation moves whole managed directories including user additions. The sequence is not a single atomic operation. A crash, external writer or failed rollback requires [manual recovery](recovery.md).
