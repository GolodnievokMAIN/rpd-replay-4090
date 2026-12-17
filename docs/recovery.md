# Recovering a stopped switch

Close the game and Fluffy. Copy Steam saves for app 883710, the project state and affected game directories to independent storage. Preserve Transactions and Backups.

**Ordinary exception.** The manager reverses successful moves in last-in, first-out order. A successful reversal clears pending.jsonl and returns the original error. Inspect that error before running RPD-Check.cmd.

**Process interruption or blocked rollback.** New operations stop when pending.jsonl exists. The journal lists intentions, so its final move may never have happened.

1. Read the journal as data. Never execute it. Locate the timestamped transaction and matching backup status.
2. Compare Active.txt, previous/Active.txt and actual hashes against both manifests. A completed switch may only need journal archival.
3. For a partial switch, inspect entries in reverse. Restore a move only when the original path is absent and the destination contains the verified expected data. Some moves may already have been reversed. Stop on any ambiguity. Never overwrite a populated source.
4. After independently verifying the entire tree and state, archive the journal under a different name. Run RPD-Check.cmd before opening the game.

Restore deactivates mods. It does not rewind saves. A journal cannot guarantee durability across power loss.
