<#
.SYNOPSIS
Check, back up, switch or deactivate a prepared RE2 profile.
.PARAMETER Action
Defaults to Check. Close the game and Fluffy first.
#>
param([ValidateSet('Check', 'Backup', 'Restore', 'LeonA', 'ClaireB', 'LeonA-NoHD', 'ClaireB-NoHD')][string]$Action = 'Check')
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/src/powershell/RPD-Library.ps1"
$projectRoot = $PSScriptRoot
if (!$env:COMPUTERNAME -or $env:COMPUTERNAME -ne (Get-Content -LiteralPath "$projectRoot/host.local.txt" -Raw).Trim()) {
    throw 'Wrong host'
}
$config = @{}
if (Test-Path -LiteralPath "$projectRoot/config.local.json") {
    $config = Get-Content -LiteralPath "$projectRoot/config.local.json" -Encoding UTF8 -Raw | ConvertFrom-Json
}
$locationInfo = Resolve-RPDLocation $config.SteamRoot $config.GameDirectory
$gameRoot = $locationInfo.Game
$steam = $locationInfo.Steam
if ([IO.Path]::GetPathRoot($gameRoot) -ne [IO.Path]::GetPathRoot($projectRoot) -or
    $gameRoot.StartsWith($projectRoot + [IO.Path]::DirectorySeparatorChar, [StringComparison]::OrdinalIgnoreCase) -or
    $projectRoot.StartsWith($gameRoot + [IO.Path]::DirectorySeparatorChar, [StringComparison]::OrdinalIgnoreCase) -or $projectRoot -eq $gameRoot) {
    throw 'Use separate folders on the same volume'
}
function Assert-RPDClosed {
    if (Get-Process re2, Modmanager -ErrorAction SilentlyContinue) { throw 'Close RE2 and Fluffy first' }
}
function Save-RPD {
    $dest = "$projectRoot/Backups/$stamp"
    [void][IO.Directory]::CreateDirectory($dest)
    $count = 0
    foreach ($u in Get-ChildItem -LiteralPath "$steam/userdata" -Directory) {
        $p = "$($u.FullName)/883710"
        if (Test-Path -LiteralPath $p) {
            Copy-Item -LiteralPath $p -Destination "$dest/$($u.Name)" -Recurse -Force
            foreach ($file in Get-ChildItem -LiteralPath $p -File -Recurse -Force) {
                $rel = $file.FullName.Substring((Get-Item -LiteralPath $p).FullName.Length + 1)
                if ((Get-FileHash -LiteralPath $file.FullName).Hash -ne (Get-FileHash -LiteralPath "$dest/$($u.Name)/$rel").Hash) { throw 'Backup failed' }
                $count++
            }
        }
    }
    Get-ChildItem -LiteralPath $gameRoot -File | Where-Object {
        $_.Extension -eq '.ini' -or $_.Name -eq 're2_fw_config.txt'
    } | Copy-Item -Destination $dest
    if (Test-Path -LiteralPath "$gameRoot/reframework/data") {
        Copy-Item -LiteralPath "$gameRoot/reframework/data" -Destination $dest -Recurse
    }
    "Steam 883710 files: $count. Profile: $old" | Set-Content -LiteralPath "$dest/status.txt"
    "Backup $dest, Steam files: $count"
}
Assert-RPDClosed
$lock = [IO.File]::Open("$projectRoot/profile.lock", 'OpenOrCreate', 'ReadWrite', 'None')
try {
    Assert-RPDReady $projectRoot
    & "$projectRoot/Test-Manifests.ps1" | Out-Null
    $stamp = Get-Date -Format 'yyyyMMdd-HHmmss-fff'
    $state = "$projectRoot/Active.txt"
    $old = 'Off'
    if (Test-Path -LiteralPath $state) { $old = (Get-Content -LiteralPath $state -Raw).Trim() }
    if ($old -notin 'Off', 'LeonA', 'ClaireB', 'LeonA-NoHD', 'ClaireB-NoHD') { throw 'Profile state' }
    $common = @(Import-Csv -Encoding UTF8 -LiteralPath "$projectRoot/manifests/Common.csv")
    $roots = @($common | ForEach-Object { ($_.Path -split '\\')[0] } | Sort-Object -Unique)
    if ($Action -eq 'Backup') { Save-RPD; return }
    if ($old -eq 'Off') {
        foreach ($root in $roots + @('natives', 'dxgi.dll')) { if (Test-Path -LiteralPath "$gameRoot/$root") { throw "Unexpected $root" } }
    }
    else {
        if (Test-Path -LiteralPath "$gameRoot/dxgi.dll") { throw 'Unexpected dxgi.dll' }
        Assert-RPDTree -Directory "$gameRoot/natives" -Rows @((Import-Csv -Encoding UTF8 -LiteralPath "$projectRoot/manifests/$old.csv") | ForEach-Object { $_.Path = $_.Path.Substring(8); $_ }) -Exact $true
        Assert-RPDTree -Directory $gameRoot -Rows $common -Exact $false
        if (!(Select-String -LiteralPath "$gameRoot/re2_fw_config.txt" -Pattern '^LooseFileLoader_Enabled=true\s*$' -Quiet) -and $Action -ne 'Restore') { throw 'Check Loose File Loader' }
    }
    if ($Action -eq 'Check' -or $Action -eq $old) { "Verified: $old"; return }
    if ($Action -eq 'Restore' -and $old -eq 'Off') { 'Already off'; return }
    if ($Action -ne 'Restore') { Assert-RPDSpace (Get-Item -LiteralPath $projectRoot).PSDrive.Free }
    Save-RPD
    $work = "$projectRoot/Transactions/$stamp"
    [void][IO.Directory]::CreateDirectory("$work/previous")
    $cache = $null
    $next = 'Off'
    if ($Action -ne 'Restore') {
        if (!(Select-String -LiteralPath $locationInfo.Manifest -Pattern '"buildid"\s+"11636119"' -Quiet)) { throw 'Steam build changed' }
        $next = $Action
        $list = @(Import-Csv -Encoding UTF8 -LiteralPath "$projectRoot/manifests/$next.csv")

        $cache = Get-ChildItem -LiteralPath "$projectRoot/Transactions" -Directory |
            Sort-Object Name | ForEach-Object {
                Get-Item -LiteralPath "$($_.FullName)/previous/Active.txt" -ErrorAction SilentlyContinue
            } | Where-Object {
                ((Get-Content -LiteralPath $_.FullName -Raw).Trim() -eq $next) -and
                    (Test-Path -LiteralPath "$($_.DirectoryName)/natives")
            } | Select-Object -Last 1
        if ($cache) {
            $saved = "$($cache.DirectoryName)/natives"
            Assert-RPDTree -Directory $saved -Rows @((Import-Csv -Encoding UTF8 -LiteralPath "$projectRoot/manifests/$next.csv") | ForEach-Object { $_.Path = $_.Path.Substring(8); $_ }) -Exact $true
            [void][IO.Directory]::CreateDirectory("$work/new")
            # Keep the cached tree in place until the journal is open.
        }
        else {
            foreach ($r in $list) {
                if ($r.Path -notmatch '^natives\\stm\\' -or $r.Path -match '\.\.|:' -or !$r.File.StartsWith("Source\")) { throw $r.Path }
                $target = Join-Path "$work/new" $r.Path
                [void][IO.Directory]::CreateDirectory((Split-Path $target))
                [IO.File]::Copy((Join-Path $projectRoot $r.File), $target)
            }
            Assert-RPDTree -Directory "$work/new" -Rows $list -Exact $true
        }
        if ($old -eq 'Off') {
            Copy-Item -LiteralPath "$projectRoot/Common" -Destination "$work/base" -Recurse
            Assert-RPDTree -Directory "$work/base" -Rows $common -Exact $true
        }
    }
    Assert-RPDClosed
    Invoke-RPDSwitch $projectRoot {
        if ($next -ne 'Off' -and $cache) { Move-RPDItem $saved "$work/new/natives" }
        if ($old -ne 'Off') { Move-RPDItem "$gameRoot/natives" "$work/previous/natives" }
        if ($next -eq 'Off') {
            foreach ($root in $roots) { Move-RPDItem "$gameRoot/$root" "$work/previous/$root" }
        }
        else {
            if ($old -eq 'Off') { foreach ($root in $roots) { Move-RPDItem "$work/base/$root" "$gameRoot/$root" } }
            Move-RPDItem "$work/new/natives" "$gameRoot/natives"
        }
        if (Test-Path -LiteralPath $state) { Move-RPDItem $state "$work/previous/Active.txt" }
        $next | Set-Content -LiteralPath "$work/next.txt" -Encoding ASCII
        Move-RPDItem "$work/next.txt" $state
    }
    "OK $old -> $next"
}
finally { $lock.Dispose() }
