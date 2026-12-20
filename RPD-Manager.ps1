<#
.SYNOPSIS
Check, back up, switch or deactivate a prepared RE2 profile. Never starts the game.
#>
param([ValidateSet('Check', 'Backup', 'Restore', 'LeonA', 'ClaireB', 'LeonA-NoHD', 'ClaireB-NoHD',
        'ClaireB-Extended', 'ClaireB-Extended-NoHD')][string]$Action = 'Check')
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/src/powershell/RPD-Library.ps1"
. "$PSScriptRoot/src/powershell/RPD-Profiles.ps1"
. "$PSScriptRoot/src/powershell/RPD-Storage.ps1"
$projectRoot = $PSScriptRoot
$manifests = "$projectRoot/manifests"
if (!$env:COMPUTERNAME -or $env:COMPUTERNAME -ne (Get-Content -LiteralPath "$projectRoot/host.local.txt" -Raw).Trim()) {
    throw 'Wrong host. Check host.local.txt.'
}
$config = @{}
if (Test-Path -LiteralPath "$projectRoot/config.local.json") {
    $config = Get-Content -LiteralPath "$projectRoot/config.local.json" -Encoding UTF8 -Raw | ConvertFrom-Json
}
foreach ($option in 'Russian','RequireSaves','VerifySources','VerifyBase') {
    if ($null -ne $config.$option -and $config.$option -isnot [bool]) { throw "Expected a JSON boolean for $option" }
}
$russian = [bool]$config.Russian
$variant = if ($russian) { '2026.12-ru1' } else { '2026.12-source1' }
$locationInfo = Resolve-RPDLocation $config.SteamRoot $config.GameDirectory
$gameRoot = $locationInfo.Game
if ([IO.Path]::GetPathRoot($gameRoot) -ne [IO.Path]::GetPathRoot($projectRoot) -or
    $gameRoot.StartsWith($projectRoot + [IO.Path]::DirectorySeparatorChar, [StringComparison]::OrdinalIgnoreCase) -or
    $projectRoot.StartsWith($gameRoot + [IO.Path]::DirectorySeparatorChar, [StringComparison]::OrdinalIgnoreCase) -or $projectRoot -eq $gameRoot) {
    throw 'Use separate folders on the same volume'
}
Assert-RPDClosed
foreach ($path in $projectRoot, $gameRoot, "$projectRoot/Transactions", "$projectRoot/Backups", "$projectRoot/Runtime") {
    if (Test-Path -LiteralPath $path) { Assert-RPDPlainItem $path }
}
$lock = [IO.File]::Open("$projectRoot/profile.lock", 'OpenOrCreate', 'ReadWrite', 'None')
try {
    $stamp = Get-Date -Format 'yyyyMMdd-HHmmss-fff'
    $state = "$projectRoot/Active.txt"
    $old = 'Off'
    if (Test-Path -LiteralPath $state) { $old = (Get-Content -LiteralPath $state -Raw).Trim() }
    if ($old -ne 'Off' -and $old -cnotin $rpdProfiles) { throw 'Invalid Active.txt' }
    $backupArgs = @{
        Project = $projectRoot; Game = $gameRoot; Steam = $locationInfo.Steam; Stamp = $stamp
        Active = $old; RequireSaves = [bool]$config.RequireSaves
    }
    if ($Action -eq 'Backup') { Save-RPDBackup @backupArgs; return }
    Assert-RPDReady $projectRoot
    & "$projectRoot/Test-Manifests.ps1" | Out-Null
    $common = @(Import-Csv -Encoding UTF8 -LiteralPath "$manifests/Common.csv")
    $roots = @($common | ForEach-Object { ($_.Path -split '\\')[0] } | Sort-Object -Unique)
    $inactive = Get-RPDInactiveRoot $projectRoot
    $hasIcon = $false
    if (Test-Path -LiteralPath "$gameRoot/dxgi.dll") { throw 'Unexpected dxgi.dll' }
    if ($old -eq 'Off') {
        foreach ($rootName in $roots + @('natives')) {
            if (Test-Path -LiteralPath "$gameRoot/$rootName") { throw "Unexpected $rootName" }
        }
        if ($inactive) {
            Assert-RPDTree -Directory $inactive -Rows $common -Exact $false
            Assert-RPDOpening $inactive 'Off'
            $hasIcon = Test-Path -LiteralPath "$inactive/companion-icon" -PathType Leaf
        }
    }
    else {
        if ($inactive) { throw 'Conflicting active and inactive profile records' }
        $hasIcon = Test-Path -LiteralPath "$gameRoot/natives/$rpdIcon" -PathType Leaf
        $current = @(Get-RPDProfileManifest $manifests $old $russian)
        Assert-RPDLive $gameRoot $common $current $old $hasIcon
        if ($Action -ne 'Restore') { Assert-RPDLoader $gameRoot }
    }
    if ($Action -ne 'Restore' -and !(Select-String -LiteralPath $locationInfo.Manifest -Pattern '"buildid"\s+"11636119"' -Quiet)) {
        throw 'Steam build changed. Review compatibility before switching.'
    }
    if ($Action -eq 'Check' -or $Action -eq $old) {
        if ($config.VerifySources -or $config.VerifyBase) { Assert-RPDPrepared $projectRoot $gameRoot $russian ([bool]$config.VerifyBase) }
        "Verified: $old"
        return
    }
    if ($Action -eq 'Restore' -and $old -eq 'Off') { 'Already off'; return }
    if ($Action -ne 'Restore') { Assert-RPDSpace (Get-Item -LiteralPath $projectRoot).PSDrive.Free }
    Save-RPDBackup @backupArgs
    $work = "$projectRoot/Transactions/$stamp"
    if (Test-Path -LiteralPath $work) { throw 'Duplicate transaction folder' }
    [void][IO.Directory]::CreateDirectory("$work/previous")
    [void][IO.Directory]::CreateDirectory("$work/new")
    $variant | Set-Content -LiteralPath "$work/previous/variant.txt" -Encoding ASCII
    $cache = $null
    $next = if ($Action -eq 'Restore') { 'Off' } else { $Action }
    $wasExtended = $old -like 'ClaireB-Extended*'
    $willExtend = $next -like 'ClaireB-Extended*'
    $parked = "$projectRoot/Runtime/RPD_Opening.json"
    if ($next -ne 'Off') {
        $list = @(Get-RPDProfileManifest $manifests $next $russian)
        $cache = Get-RPDCache $projectRoot $next $variant
        if ($cache) {
            Assert-RPDPlainItem $cache
            Assert-RPDTree -Directory $cache -Rows @(Get-RPDNativeManifest $list $false) -Exact $true
        }
        else {
            foreach ($r in $list) {
                if ($r.Path -notmatch '^natives\\stm\\' -or $r.Path -match '\.\.|:' -or
                    ($r.File -notmatch '^Source\\' -and $r.File -ne "Experimental\$rpdPurpose" -and
                        $r.File -ne "Localization\ru\$($r.Mod)\$($r.Path)")) { throw "Invalid source for $($r.Path)" }
                $target = Join-Path "$work/new" $r.Path
                [void][IO.Directory]::CreateDirectory((Split-Path $target))
                [IO.File]::Copy((Join-Path $projectRoot $r.File), $target)
            }
            Assert-RPDTree -Directory "$work/new" -Rows $list -Exact $true
        }
        if ($old -eq 'Off') {
            if ($inactive) { $commonSource = $inactive }
            else {
                $commonSource = "$work/base"
                Copy-Item -LiteralPath "$projectRoot/Common" -Destination $commonSource -Recurse
                Assert-RPDTree -Directory $commonSource -Rows $common -Exact $true
            }
            Assert-RPDLoader $commonSource
        }
        if ($willExtend) {
            [IO.File]::Copy("$projectRoot/src/lua/RPD_ClaireB_Extended.lua", "$work/adapter.lua")
            if ((Get-FileHash -LiteralPath "$work/adapter.lua").Hash -ne $rpdAdapterHash) { throw 'Opening adapter mismatch' }
            @{profile = $next; version = 1} | ConvertTo-Json -Compress | Set-Content -LiteralPath "$work/profile.json" -Encoding ASCII
        }
    }
    if ($wasExtended -and !$willExtend) { [void][IO.Directory]::CreateDirectory("$projectRoot/Runtime") }
    if ($old -ne 'Off' -and $hasIcon -ne (Test-Path -LiteralPath "$gameRoot/natives/$rpdIcon" -PathType Leaf)) {
        throw 'DualSense Companion changed the icon during staging. Retry after it settles.'
    }
    $next | Set-Content -LiteralPath "$work/next.txt" -Encoding ASCII
    Assert-RPDClosed
    Invoke-RPDSwitch $projectRoot {
        if ($cache) { Move-RPDItem $cache "$work/new/natives" }
        if ($wasExtended) {
            Move-RPDItem "$gameRoot/$rpdAdapter" "$work/previous/adapter.lua"
            Move-RPDItem "$gameRoot/$rpdStamp" "$work/previous/profile.json"
            if (!$willExtend -and (Test-Path -LiteralPath "$gameRoot/$rpdTrace")) { Move-RPDItem "$gameRoot/$rpdTrace" $parked }
        }
        if ($old -ne 'Off') { Move-RPDItem "$gameRoot/natives" "$work/previous/natives" }
        if ($hasIcon) {
            $fromIcon = if ($inactive) { "$inactive/companion-icon" } else { "$work/previous/natives/$rpdIcon" }
            $toIcon = if ($next -eq 'Off') { "$work/previous/companion-icon" } else { "$work/new/natives/$rpdIcon" }
            [void][IO.Directory]::CreateDirectory((Split-Path $toIcon))
            Move-RPDItem $fromIcon $toIcon
            if ((Get-FileHash -LiteralPath $toIcon).Hash -ne $rpdIconHash) { throw 'DualSense icon mismatch' }
        }
        if ($next -eq 'Off') {
            foreach ($rootName in $roots) { Move-RPDItem "$gameRoot/$rootName" "$work/previous/$rootName" }
            $stamp | Set-Content -LiteralPath "$work/inactive.txt" -Encoding ASCII
            Move-RPDItem "$work/inactive.txt" "$projectRoot/Inactive.txt"
        }
        else {
            if ($old -eq 'Off') {
                foreach ($rootName in $roots) { Move-RPDItem "$commonSource/$rootName" "$gameRoot/$rootName" }
                if ($inactive) { Move-RPDItem "$projectRoot/Inactive.txt" "$work/previous/Inactive.txt" }
            }
            Move-RPDItem "$work/new/natives" "$gameRoot/natives"
            if ($willExtend) {
                Move-RPDItem "$work/adapter.lua" "$gameRoot/$rpdAdapter"
                Move-RPDItem "$work/profile.json" "$gameRoot/$rpdStamp"
                if (!$wasExtended -and (Test-Path -LiteralPath $parked)) { Move-RPDItem $parked "$gameRoot/$rpdTrace" }
            }
            Assert-RPDLive $gameRoot $common $list $next $hasIcon
            Assert-RPDLoader $gameRoot
        }
        Assert-RPDClosed
        if (Test-Path -LiteralPath $state) { Move-RPDItem $state "$work/previous/Active.txt" }
        Move-RPDItem "$work/next.txt" $state
    }
    "OK $old -> $next"
}
finally { $lock.Dispose() }
