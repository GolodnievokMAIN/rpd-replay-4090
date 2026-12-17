# Shared helpers. Dot-sourcing this file never changes the installation.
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

function Assert-RPDSpace([long]$Available) {
    if ($Available -lt 10GB) { throw 'Not enough space (10 GiB minimum)' }
}

function Assert-RPDReady([string]$Root) {
    if (Test-Path -LiteralPath "$Root/pending.jsonl") {
        throw 'Interrupted switch. Inspect pending.jsonl and Transactions before manual recovery. See docs/recovery.md.'
    }
}

function Move-RPDItem($a, $b) {
    if (Test-Path -LiteralPath $b) { throw "Occupied $b" }
    # Log intent before moving. A crash can leave the last move unexecuted.
    [ordered]@{From = $a; To = $b } | ConvertTo-Json -Compress |
        Add-Content -LiteralPath $journal -Encoding UTF8
    if ([IO.Directory]::Exists($a)) { [IO.Directory]::Move($a, $b) }
    else { [IO.File]::Move($a, $b) }
    $moves.Push(@($a, $b))
}

function Invoke-RPDSwitch([string]$Root, [scriptblock]$Operation) {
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
    Remove-Item -LiteralPath $journal -ErrorAction Stop
}
