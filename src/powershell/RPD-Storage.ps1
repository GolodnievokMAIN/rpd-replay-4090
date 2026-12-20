# All destinations used by this file belong to a prepared project.
function Assert-RPDClosed {
    if (Get-Process -Name re2, Modmanager, FluffyModManager, 'Fluffy Mod Manager*', 'FluffyModManager*' -ErrorAction SilentlyContinue) {
        throw 'Close RE2 and Fluffy Mod Manager before running this command.'
    }
}

function Assert-RPDPlainItem([string]$Path) {
    $item = Get-Item -LiteralPath $Path -Force -ErrorAction Stop
    if ($item.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw "Link or junction not allowed here: $Path" }
}

function Copy-RPDVerifiedFile($SourceFile, $Destination, $Relative, $Records) {
    if ($SourceFile.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw "Backup link: $Relative" }
    $target = Join-Path $Destination $Relative
    [void][IO.Directory]::CreateDirectory((Split-Path $target))
    [IO.File]::Copy($SourceFile.FullName, $target, $false)
    $hash = (Get-FileHash -LiteralPath $SourceFile.FullName).Hash
    if (!$hash -or (Get-FileHash -LiteralPath $target).Hash -ne $hash -or
        $SourceFile.LastWriteTimeUtc.Ticks -ne [IO.File]::GetLastWriteTimeUtc($SourceFile.FullName).Ticks) {
        throw "Backup failed or source changed: $Relative"
    }
    $Records.Add([pscustomobject]@{Path = $Relative; Bytes = $SourceFile.Length; Hash = $hash})
}

function Copy-RPDVerifiedTree($SourceDirectory, $Destination, $Prefix, $Records) {
    Assert-RPDPlainItem $SourceDirectory
    foreach ($item in Get-ChildItem -LiteralPath $SourceDirectory -Force) {
        if ($item.PSIsContainer) {
            Copy-RPDVerifiedTree $item.FullName $Destination "$Prefix\$($item.Name)" $Records
        }
        else { Copy-RPDVerifiedFile $item $Destination "$Prefix\$($item.Name)" $Records }
    }
}

function Save-RPDBackup($Project, $Game, $Steam, $Stamp, $Active, [bool]$RequireSaves) {
    $destination = "$Project/Backups/$Stamp"
    if (Test-Path -LiteralPath $destination) { throw 'Backup destination already exists' }
    [void][IO.Directory]::CreateDirectory($destination)
    $records = [Collections.Generic.List[object]]::new()
    foreach ($userDir in Get-ChildItem -LiteralPath "$Steam/userdata" -Directory) {
        $app = "$($userDir.FullName)/883710"
        if (Test-Path -LiteralPath $app -PathType Container) {
            Assert-RPDPlainItem $userDir.FullName
            Copy-RPDVerifiedTree $app $destination $userDir.Name $records
        }
    }
    $count = $records.Count
    if ($RequireSaves -and !($records.Path -match '\\data\d+Slot\.bin$')) {
        throw 'Missing RE2 save slots in the configured Steam library. No profile changes.'
    }
    foreach ($item in Get-ChildItem -LiteralPath $Game -File -Force) {
        if ($item.Extension -eq '.ini' -or $item.Name -eq 're2_fw_config.txt') {
            Copy-RPDVerifiedFile $item $destination $item.Name $records
        }
    }
    if (Test-Path -LiteralPath "$Game/reframework/data") {
        Copy-RPDVerifiedTree "$Game/reframework/data" $destination 'data' $records
    }
    if (Test-Path -LiteralPath "$Project/Runtime/RPD_Opening.json") {
        Copy-RPDVerifiedFile (Get-Item -LiteralPath "$Project/Runtime/RPD_Opening.json") $destination 'runtime\RPD_Opening.json' $records
    }
    if ($records.Count) { $records | Export-Csv -LiteralPath "$destination/SHA256.csv" -Encoding UTF8 -NoTypeInformation }
    "Verified SHA-256 files $($records.Count), Steam 883710 files $count, profile $Active" |
        Set-Content -LiteralPath "$destination/status.txt" -Encoding UTF8
    "Backup $destination, Steam files $count, total verified $($records.Count)"
}

function Assert-RPDPrepared($Project, $Game, [bool]$Russian, [bool]$VerifyBase) {
    $dir = "$Project/manifests"
    $files = @{}
    foreach ($name in 'LeonA', 'ClaireB', 'Opening') {
        foreach ($r in Import-Csv -LiteralPath "$dir/$name.csv" -Encoding UTF8) {
            if ($files.ContainsKey($r.File) -and $files[$r.File] -ne $r.Hash) { throw "Inconsistent source $($r.File)" }
            $files[$r.File] = $r.Hash
        }
    }
    foreach ($r in Import-Csv -LiteralPath "$dir/Common.csv" -Encoding UTF8) { $files["Common\$($r.Path)"] = $r.Hash }
    if ($Russian) {
        foreach ($r in Import-Csv -LiteralPath "$dir/Messages.csv" -Encoding UTF8) {
            $files[$r.File] = $r.Hash
            if ($r.RussianHash) { $files["Localization\ru\$($r.Mod)\$($r.Path)"] = $r.RussianHash }
        }
    }
    foreach ($path in $files.Keys) {
        if ((Get-FileHash -LiteralPath "$Project/$path").Hash -ne $files[$path]) { throw "Source hash mismatch $path" }
    }
    "Prepared project files verified $($files.Count)"
    if ($VerifyBase) {
        $baseFiles = @(Import-Csv -LiteralPath "$Project/BaseHashes.csv" -Encoding UTF8)
        $packs = @($baseFiles | Where-Object Path -Like '*.pak')
        if ($packs.Count -ne 3) { throw 'Expected three original game archives in the local baseline' }
        foreach ($r in $baseFiles) {
            $file = [IO.Path]::GetFileName($r.Path)
            if ((Get-FileHash -LiteralPath "$Game/$file").Hash -ne $r.Hash) { throw "Original game file changed $file" }
        }
        $actualPacks = @(Get-ChildItem -LiteralPath $Game -File -Filter '*.pak' | Where-Object Length -GT 0)
        if ($actualPacks.Count -ne 3) { throw 'Unexpected non-empty PAK files' }
        "Original files verified $($baseFiles.Count), including 3 archives"
    }
}

function Get-RPDCache($Project, $Next, $Variant) {
    foreach ($item in Get-ChildItem -LiteralPath "$Project/Transactions" -Directory | Sort-Object Name -Descending) {
        $previous = "$($item.FullName)/previous"
        if (!(Test-Path -LiteralPath "$previous/natives") -or !(Test-Path -LiteralPath "$previous/variant.txt") -or
            !(Test-Path -LiteralPath "$previous/Active.txt")) { continue }
        if ((Get-Content -LiteralPath "$previous/Active.txt" -Raw).Trim() -eq $Next -and
            (Get-Content -LiteralPath "$previous/variant.txt" -Raw).Trim() -eq $Variant) {
            return "$previous/natives"
        }
    }
}

function Get-RPDInactiveRoot([string]$Project) {
    if (!(Test-Path -LiteralPath "$Project/Inactive.txt")) { return }
    $folder = (Get-Content -LiteralPath "$Project/Inactive.txt" -Raw).Trim()
    if ($folder -notmatch '^\d{8}-\d{6}-\d{3}$') { throw 'Invalid inactive profile record' }
    $previous = "$Project/Transactions/$folder/previous"
    Assert-RPDPlainItem $previous
    return $previous
}

function Assert-RPDLoader([string]$Game) {
    $lines = @(Select-String -LiteralPath "$Game/re2_fw_config.txt" -Pattern '^\s*LooseFileLoader_Enabled\s*=')
    if ($lines.Count -ne 1 -or $lines[0].Line -notmatch '^LooseFileLoader_Enabled=true\s*$') {
        throw 'Expected one active REFramework Loose File Loader. Check re2_fw_config.txt.'
    }
}

function Assert-RPDLive($Game, $Common, $Rows, $Active, [bool]$WithIcon) {
    Assert-RPDPlainItem "$Game/natives"
    Assert-RPDTree -Directory "$Game/natives" -Rows @(Get-RPDNativeManifest $Rows $WithIcon) -Exact $true
    Assert-RPDTree -Directory $Game -Rows $Common -Exact $false
    Assert-RPDOpening $Game $Active
}
