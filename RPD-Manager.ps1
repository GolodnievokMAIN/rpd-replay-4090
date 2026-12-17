param([ValidateSet('Check', 'Backup', 'Restore', 'LeonA', 'ClaireB', 'LeonA-NoHD', 'ClaireB-NoHD')][string]$Action = 'Check')
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/RPD-Library.ps1"
$w = $PSScriptRoot
if (!$env:COMPUTERNAME -or $env:COMPUTERNAME -ne (Get-Content -LiteralPath "$w/host.local.txt" -Raw).Trim()) {
    throw 'Wrong host'
}
$config = @{}
if (Test-Path -LiteralPath "$w/config.local.json") {
    $config = Get-Content -LiteralPath "$w/config.local.json" -Encoding UTF8 -Raw | ConvertFrom-Json
}
$locationInfo = Resolve-RPDLocation $config.SteamRoot $config.GameDirectory
$g = $locationInfo.Game
$steam = $locationInfo.Steam
if ([IO.Path]::GetPathRoot($g) -ne [IO.Path]::GetPathRoot($w) -or
    $g.StartsWith($w + [IO.Path]::DirectorySeparatorChar, [StringComparison]::OrdinalIgnoreCase) -or
    $w.StartsWith($g + [IO.Path]::DirectorySeparatorChar, [StringComparison]::OrdinalIgnoreCase) -or $w -eq $g) {
    throw 'Use separate folders on the same volume'
}
function Assert-Closed {
    if (Get-Process re2, Modmanager -ErrorAction SilentlyContinue) { throw 'Close RE2 and Fluffy first' }
}
function Assert-RPDTree($dir, $rows, [bool]$exact) {
    if ($exact -and @(Get-ChildItem -LiteralPath $dir -File -Recurse -Force).Count -ne $rows.Count) { throw "Unexpected files in $dir" }
    foreach ($r in $rows) {
        if ($r.Path -match '(^[\\/]|:|\.\.)') { throw 'Invalid path' }
        $file = Join-Path $dir $r.Path
        if (!$exact -and $r.Path -in 're2_fw_config.txt', 'RE2DLSS.ini', 'reframework\data\refix_config.txt') {
            if (!(Test-Path -LiteralPath $file)) { throw $file }
            continue
        }
        if ((Get-FileHash -LiteralPath $file).Hash -ne $r.Hash) { throw "Hash mismatch $file" }
    }
}
function Save-RPD {
    $dest = "$w/Backups/$stamp"
    [void][IO.Directory]::CreateDirectory($dest)
    $count = 0
    foreach ($u in Get-ChildItem -LiteralPath "$steam/userdata" -Directory) {
        $p = "$($u.FullName)/883710"
        if (Test-Path $p) {
            Copy-Item -LiteralPath $p -Destination "$dest/$($u.Name)" -Recurse -Force
            foreach ($file in Get-ChildItem $p -File -Recurse -Force) {
                $rel = $file.FullName.Substring((Get-Item $p).FullName.Length + 1)
                if ((Get-FileHash -LiteralPath $file.FullName).Hash -ne (Get-FileHash -LiteralPath "$dest/$($u.Name)/$rel").Hash) { throw 'Backup failed' }
                $count++
            }
        }
    }
    Get-ChildItem "$g/*.ini", "$g/re2_fw_config.txt", "$g/reframework/data" -ErrorAction SilentlyContinue | Copy-Item -Destination $dest -Recurse -Force
    "Steam 883710 files: $count. Profile: $old" | Set-Content "$dest/status.txt"
    "Backup $dest, Steam files: $count"
}
Assert-Closed
$lock = [IO.File]::Open("$w/profile.lock", 'OpenOrCreate', 'ReadWrite', 'None')
try {
    Assert-RPDReady $w
    & "$w/Test-Manifests.ps1" | Out-Null
    $stamp = Get-Date -Format 'yyyyMMdd-HHmmss-fff'
    $state = "$w/Active.txt"
    $old = 'Off'
    if (Test-Path $state) { $old = (Get-Content $state -Raw).Trim() }
    if ($old -notin 'Off', 'LeonA', 'ClaireB', 'LeonA-NoHD', 'ClaireB-NoHD') { throw 'Profile state' }
    $common = @(Import-Csv -Encoding UTF8 -LiteralPath "$w/Common.csv")
    $roots = @($common | ForEach-Object { ($_.Path -split '\\')[0] } | Sort-Object -Unique)
    if ($Action -eq 'Backup') { Save-RPD; return }
    if ($old -eq 'Off') {
        foreach ($root in $roots + @('natives', 'dxgi.dll')) { if (Test-Path -LiteralPath "$g/$root") { throw "Unexpected $root" } }
    }
    else {
        if (Test-Path "$g/dxgi.dll") { throw 'Unexpected dxgi.dll' }
        Assert-RPDTree "$g/natives" @((Import-Csv -Encoding UTF8 -LiteralPath "$w/$old.csv") | ForEach-Object { $_.Path = $_.Path.Substring(8); $_ }) $true
        Assert-RPDTree $g $common $false
        if (!(Select-String -LiteralPath "$g/re2_fw_config.txt" -Pattern '^LooseFileLoader_Enabled=true\s*$' -Quiet) -and $Action -ne 'Restore') { throw 'Check Loose File Loader' }
    }
    if ($Action -eq 'Check' -or $Action -eq $old) { "Verified: $old"; return }
    if ($Action -eq 'Restore' -and $old -eq 'Off') { 'Already off'; return }
    Save-RPD
    $work = "$w/Transactions/$stamp"
    [void][IO.Directory]::CreateDirectory("$work/previous")
    $next = 'Off'
    if ($Action -ne 'Restore') {
        Assert-RPDSpace (Get-Item -LiteralPath $w).PSDrive.Free
        if (!(Select-String -LiteralPath $locationInfo.Manifest -Pattern '"buildid"\s+"11636119"' -Quiet)) { throw 'Steam build changed' }
        $next = $Action
        $list = @(Import-Csv -Encoding UTF8 -LiteralPath "$w/$next.csv")
        if ($list.Count -lt 230) { throw 'Incomplete manifest' }
        $cache = Get-ChildItem -LiteralPath "$w/Transactions" -Directory | Sort-Object Name | ForEach-Object { Get-Item -LiteralPath "$($_.FullName)/previous/Active.txt" -ErrorAction SilentlyContinue } | Where-Object { ((Get-Content $_.FullName -Raw).Trim() -eq $next) -and (Test-Path "$($_.DirectoryName)/natives") } | Select-Object -Last 1
        if ($cache) {
            $saved = "$($cache.DirectoryName)/natives"
            Assert-RPDTree $saved @((Import-Csv -Encoding UTF8 -LiteralPath "$w/$next.csv") | ForEach-Object { $_.Path = $_.Path.Substring(8); $_ }) $true
            [void][IO.Directory]::CreateDirectory("$work/new")
            [IO.Directory]::Move($saved, "$work/new/natives")
        }
        else {
            foreach ($r in $list) {
                if ($r.Path -notmatch '^natives\\stm\\' -or $r.Path -match '\.\.|:' -or !$r.File.StartsWith("Source\")) { throw $r.Path }
                $target = Join-Path "$work/new" $r.Path
                [void][IO.Directory]::CreateDirectory((Split-Path $target))
                [IO.File]::Copy((Join-Path $w $r.File), $target)
            }
            Assert-RPDTree "$work/new" $list $true
        }
        if ($old -eq 'Off') {
            Copy-Item "$w/Common" "$work/base" -Recurse
            Assert-RPDTree "$work/base" $common $true
        }
    }
    Assert-Closed
    Invoke-RPDSwitch $w {
        if ($old -ne 'Off') { Move-RPDItem "$g/natives" "$work/previous/natives" }
        if ($next -eq 'Off') {
            foreach ($root in $roots) { Move-RPDItem "$g/$root" "$work/previous/$root" }
        }
        else {
            if ($old -eq 'Off') { foreach ($root in $roots) { Move-RPDItem "$work/base/$root" "$g/$root" } }
            Move-RPDItem "$work/new/natives" "$g/natives"
        }
        if (Test-Path $state) { Move-RPDItem $state "$work/previous/Active.txt" }
        $next | Set-Content "$work/next.txt" -Encoding ASCII
        Move-RPDItem "$work/next.txt" $state
    }
    "OK $old -> $next"
}
finally { $lock.Dispose() }
