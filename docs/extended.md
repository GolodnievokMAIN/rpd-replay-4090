# Claire B Extended · field guide

[Architecture](architecture.md) · [Russian guide](extended.ru.md) · [Rebuild the overlay](localization.md) · [Evidence and limits](findings.md)

**Experimental, opt in.** This is a new Claire B run on the RT build. Keep the two standard Claire profiles available for recovery. The manager does not unlock a route or start the game.

## Assemble offline

Use the [prepared installation](architecture.md#prepared-installation) and keep the game and Fluffy closed. The CSVs describe one reviewed set of inputs. Use independent copies of legally obtained files.

1. Prepare the [base layers](profiles.md) at the paths in the route manifests. The third-party installers and archives are outside this repository. Preserve an unchanged `Source` directory.
2. Extract the **RT** version of [Opening 2.2](https://www.nexusmods.com/residentevil22019/mods/2671?tab=files) so its `natives` folder is directly under `Source\Opening`. Keep both supplied autorun scripts out of the game. The manager stages exactly one [project adapter](../src/lua/RPD_ClaireB_Extended.lua).
3. Rebuild the objective list from two local inputs. Run this in the project root. If the output already exists, verify it in place or select an empty staging directory. The generator refuses an overwrite.

```powershell
$purpose = 'natives\stm\sectionroot\userdata\purposelist\purposelistuserdata.user.2'
$claire = (Import-Csv .\manifests\ClaireB.csv | Where-Object Path -EQ $purpose).File
$output = Join-Path 'Experimental' $purpose
[void][IO.Directory]::CreateDirectory((Split-Path $output))
python -m tools.purpose $claire "Source\Opening\$purpose" --output $output
Get-FileHash -LiteralPath $output
```

The expected [graph](binary-format.md) has **26 objectives** and 21,648 bytes. The [Opening manifest](../manifests/Opening.csv) gives its SHA-256. The manager removes one Claire target before adding 89 supplied files and this generated file. No other destination may collide.

4. Prepare the [optional Russian overlay](localization.md). Copy the project’s [Notes script](../src/lua/rpd.lua) to `Common\reframework\autorun\rpd.lua`. Verify both Lua files without converting line endings.
5. Run `Test-Manifests.ps1`. On a fully prepared installation enable `VerifySources` in local configuration to check on-disk inputs via `RPD-Check.cmd`. Run `RPD-Backup.cmd` and check the new status and hash ledger.

## Start and verify

- Run `RPD-ClaireB-Extended.cmd` or `RPD-ClaireB-Extended-NoHD.cmd`. Wait for the success message. Launch the game yourself through Steam and select a **new second run as Claire**.
- Watch the first intro without skipping it. Look for the opening movie, a playable introduction, changing objectives and a clean transition. Check that the text and voice languages are as intended.
- In the REFramework Insert menu, expand **RPD | Клэр B — вступление**. A temporary scenario of 1 is expected during the opening. After the transition expect **3 for both the live scenario and the header**. Save in a separate slot only after this check. Reload that slot under the same profile.
- If the introduction repeats, objectives stall or the two values disagree, stop before a manual save. Inspect `RPD-Diagnostics.cmd`. Read the timestamp before relying on a previous snapshot.

## What the adapter does

```mermaid
stateDiagram-v2
    [*] --> Idle
    Idle --> Select: setupNewGame
    Select --> Opening: Claire B request, 3 to 1
    Select --> Idle: Other request or timeout
    Opening --> Idle: Fresh boundary, 1 to 3
    Opening --> Probe: Death with known run
    Idle --> Probe: Load with known run
    Probe --> Retry: Same identity twice, header and live both 1
    Probe --> Idle: Timeout or menu
    Retry --> Idle: Fresh boundary, 1 to 3
    Opening --> Idle: Title or conflicting evidence
```

A new selection is armed once. The [SDK](https://refdocs.praydog.com/api/sdk.html) reads the low 32 bits of the requested scenario. The adapter only substitutes Claire B. A missing required hook disables selection. A fresh event is required after an inactive observation. If playback is skipped between frames, both event markers must rise from a previously observed clear state. The adapter only reads event flags. The two scenario setters run once, then the adapter synchronizes live scenario fields still equal to 1 if the live setter succeeded. It never writes a slot, completion record or storyline flag.

A death, Continue or Load can resume a pending transition without selecting a new intro. Only an exact positive `GameStartTicks` and `GameId` pair is eligible. The pair is serialized as a string to preserve 64-bit precision. A missing, different or rounded identity cannot authorize a transition. A checkpoint in the introduction may therefore require a fresh second run. Retry and reload ordering on the actual game still need testing.

## Diagnostics and fallback

`RPD-Diagnostics.cmd` is read-only and can run while the game is open. It reports the active profile, the on-disk objective and adapter checks, and counts matching lines in the existing framework log. The snapshot uses [REFramework JSON](https://refdocs.praydog.com/api/json.html) and retains up to 16 events, current values, the last run identity and a repeat count. It is local and should not be attached to a public issue. Gameplay shows no permanent overlay.

| Code | Interpretation |
|---|---|
| `new` | Temporary selection requested |
| `match` | A checkpoint matched the stored run |
| `done` / `skip` | Both values were 3 at the observed transition |
| `unsafe` / `fault` / `hooks` / `expired` | Inspect before saving |
| `repeat_start` | Another attempt to arm the opening was rejected |

To leave Extended, close the game and Fluffy and run `RPD-ClaireB.cmd`. Check the success message and start a fresh standard Claire B run. Save compatibility across the two profile types is unproven. `RPD-Restore.cmd` deactivates the entire managed setup. See [recovery](recovery.md) for an interrupted switch.
