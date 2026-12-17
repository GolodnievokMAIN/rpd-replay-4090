# Shared helpers. Dot-sourcing this file never changes the installation.
<#
.SYNOPSIS
Resolve one Steam installation or explicit game and Steam roots.
#>
function Resolve-RPDLocation {
    param([string]$SteamRoot, [string]$GameDirectory)
    if (!$SteamRoot) { $SteamRoot = (Get-ItemProperty HKCU:\Software\Valve\Steam).SteamPath }
    $steam = (Get-Item -LiteralPath $SteamRoot).FullName
    if (!(Test-Path -LiteralPath "$steam/userdata" -PathType Container)) { throw 'Missing Steam userdata' }
    if (!$GameDirectory) {
        $libraries = @($steam)
        $vdf = "$steam/steamapps/libraryfolders.vdf"
        if (Test-Path -LiteralPath $vdf) {
            foreach ($line in Get-Content -LiteralPath $vdf -Encoding UTF8) {
                if ($line -match '^\s*"path"\s+"([^"]+)"') {
                    $libraries += $Matches[1].Replace('\\', '\')
                }
            }
        }
        $found = @(foreach ($lib in ($libraries | Sort-Object -Unique)) {
                $acf = "$lib/steamapps/appmanifest_883710.acf"
                if (!(Test-Path -LiteralPath $acf)) { continue }
                if ((Get-Content -LiteralPath $acf -Raw -Encoding UTF8) -match '"installdir"\s+"([^"\\/]+)"') {
                    $candidate = "$lib/steamapps/common/$($Matches[1])"
                    if (Test-Path -LiteralPath "$candidate/re2.exe" -PathType Leaf) { (Get-Item -LiteralPath $candidate).FullName }
                }
            })
        $found = @($found | Sort-Object -Unique)
        if ($found.Count -ne 1) { throw 'Set GameDirectory in config.local.json (expected one Steam installation)' }
        $GameDirectory = $found[0]
    }
    $game = Get-Item -LiteralPath $GameDirectory
    $manifest = Join-Path $game.Parent.Parent.FullName 'appmanifest_883710.acf'
    if (!(Test-Path -LiteralPath "$GameDirectory/re2.exe" -PathType Leaf) -or !(Test-Path -LiteralPath $manifest)) {
        throw 'Missing re2.exe or Steam manifest'
    }
    [pscustomobject]@{ Steam = $steam; Game = $game.FullName; Manifest = $manifest }
}

<#
.SYNOPSIS
Require 10 GiB of available space before staging.
#>
function Assert-RPDSpace([long]$Available) {
    if ($Available -lt 10GB) { throw 'Not enough space (10 GiB minimum)' }
}

<#
.SYNOPSIS
Block changes while an interrupted transaction needs inspection.
#>
function Assert-RPDReady([string]$Root) {
    if (Test-Path -LiteralPath "$Root/pending.jsonl") {
        throw 'Interrupted switch. Inspect pending.jsonl and Transactions before manual recovery. See docs/recovery.md.'
    }
}

<#
.SYNOPSIS
Record intent and push each completed move inside Invoke-RPDSwitch.
#>
function Move-RPDItem($From, $To) {
    if (Test-Path -LiteralPath $To) { throw "Occupied $To" }
    # Log intent before moving. A crash can leave the last move unexecuted.
    [ordered]@{From = $From; To = $To } | ConvertTo-Json -Compress |
        Add-Content -LiteralPath $journal -Encoding UTF8
    if ([IO.Directory]::Exists($From)) { [IO.Directory]::Move($From, $To) }
    else { [IO.File]::Move($From, $To) }
    $moves.Push(@($From, $To))
}

<#
.SYNOPSIS
Run moves under an intent journal and reverse completed moves on error.
#>
function Invoke-RPDSwitch([string]$Root, [scriptblock]$Operation) {
    $ErrorActionPreference = 'Stop'
    Assert-RPDReady $Root
    $journal = "$Root/pending.jsonl"
    $moves = New-Object System.Collections.Stack
    try {
        & $Operation
    }
    catch {
        while ($moves.Count) {
            $pair = $moves.Pop()
            if (Test-Path -LiteralPath $pair[0]) { throw "Rollback blocked at $($pair[0])" }
            Move-Item -LiteralPath $pair[1] -Destination $pair[0] -ErrorAction Stop
        }
        if (Test-Path -LiteralPath $journal) { Remove-Item -LiteralPath $journal -ErrorAction Stop }
        throw
    }
    if (Test-Path -LiteralPath $journal) { Remove-Item -LiteralPath $journal -ErrorAction Stop }
}

<#
.SYNOPSIS
Verify expected file hashes and optionally require an exact file count.
#>
function Assert-RPDTree($Directory, $Rows, [bool]$Exact) {
    if ($exact -and @(Get-ChildItem -LiteralPath $Directory -File -Recurse -Force).Count -ne $rows.Count) { throw "Unexpected files in $Directory" }
    foreach ($r in $rows) {
        if ($r.Path -match '(^[\\/]|:|\.\.)') { throw 'Invalid path' }
        $file = Join-Path $Directory $r.Path
        if (!$exact -and $r.Path -in 're2_fw_config.txt', 'RE2DLSS.ini', 'reframework\data\refix_config.txt') {
            if (!(Test-Path -LiteralPath $file)) { throw $file }
            continue
        }
        if ((Get-FileHash -LiteralPath $file).Hash -ne $r.Hash) { throw "Hash mismatch $file" }
    }
}
