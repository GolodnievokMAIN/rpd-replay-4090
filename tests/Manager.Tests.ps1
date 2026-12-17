BeforeAll {
    $project = Split-Path $PSScriptRoot
    . "$project/src/powershell/RPD-Library.ps1"
}

Describe 'Profile safety' {
    It 'validates the published manifests' {
        (& "$project/Test-Manifests.ps1")[-1] | Should -Be 'Conflicts OK 49'
    }
    It 'blocks a switch below 10 GiB' {
        { Assert-RPDSpace (10GB - 1) } | Should -Throw '*space*'
        { Assert-RPDSpace 10GB } | Should -Not -Throw
    }
    It 'stops after a simulated process interruption' {
        Set-Content "$TestDrive/pending.jsonl" 'incomplete'
        { Assert-RPDReady $TestDrive } | Should -Throw '*Interrupted*'
        Remove-Item "$TestDrive/pending.jsonl"
    }
    It 'rolls back a partial move without overwriting the occupied destination' {
        Set-Content "$TestDrive/old" 'original'
        Set-Content "$TestDrive/busy" 'untouched'
        { Invoke-RPDSwitch $TestDrive {
                Move-RPDItem "$TestDrive/old" "$TestDrive/moved"
                Move-RPDItem "$TestDrive/moved" "$TestDrive/busy"
            } } | Should -Throw '*Occupied*'
        Get-Content "$TestDrive/old" | Should -Be 'original'
        Get-Content "$TestDrive/busy" | Should -Be 'untouched'
        Test-Path "$TestDrive/pending.jsonl" | Should -BeFalse
    }
}

Describe 'Synthetic Steam installation' {
    BeforeAll {
        $script:oldHost = $env:COMPUTERNAME
        $env:COMPUTERNAME = 'RPD-TEST'
        $work = "$TestDrive/проверка проекта"
        $steam = "$TestDrive/test steam"
        $lib = "$TestDrive/extra library"
        $game = "$lib/steamapps/common/Test Game"
        $script:manager = "$work/RPD-Manager.ps1"
        $acf = "$lib/steamapps/appmanifest_883710.acf"
        foreach ($path in "$work/Common", "$work/Source", "$steam/userdata/123/883710/remote", "$steam/steamapps", $game) {
            [void][IO.Directory]::CreateDirectory($path)
        }
        Copy-Item "$project/*.ps1" $work
        Copy-Item "$project/src" $work -Recurse
        [void][IO.Directory]::CreateDirectory("$work/manifests")
        # The fixture is a few KiB. Exercise the real threshold in a separate test.
        Add-Content "$work/src/powershell/RPD-Library.ps1" "
function Assert-RPDSpace([long]`$Available) {}"
        Set-Content "$work/host.local.txt" $env:COMPUTERNAME
        @{SteamRoot = $steam } | ConvertTo-Json | Set-Content "$work/config.local.json" -Encoding UTF8
        Set-Content "$steam/steamapps/libraryfolders.vdf" ('"path" "' + $lib.Replace('\', '\\') + '"')
        Set-Content "$game/re2.exe" 'placeholder'
        Set-Content $acf @('"installdir" "Test Game"', '"buildid" "11636119"')
        Set-Content "$steam/userdata/123/883710/remote/save" 'progress'
        Set-Content "$work/Common/re2_fw_config.txt" 'LooseFileLoader_Enabled=true'
        $hash = (Get-FileHash "$work/Common/re2_fw_config.txt").Hash
        [pscustomobject]@{Path = 're2_fw_config.txt'; Hash = $hash } | Export-Csv "$work/manifests/Common.csv" -NoTypeInformation
        foreach ($name in 'LeonA', 'ClaireB') {
            Set-Content "$work/Source/$name" $name
            $digest = (Get-FileHash "$work/Source/$name").Hash
            1..230 | ForEach-Object {
                [pscustomobject]@{Mod = $name; Path = "natives\stm\$_.dat"; Hash = $digest; File = "Source\$name" }
            } | Export-Csv "$work/manifests/$name.csv" -NoTypeInformation
            Copy-Item "$work/manifests/$name.csv" "$work/manifests/$name-NoHD.csv"
        }
        $summary = foreach ($routeName in 'LeonA', 'ClaireB', 'LeonA-NoHD', 'ClaireB-NoHD', 'Common') {
            $paths = (Import-Csv -LiteralPath "$work/manifests/$routeName.csv").Path
            & "$work/src/powershell/Get-RPDPathSummary.ps1" -RouteName $routeName -Paths $paths
        }
        $summary | Export-Csv -LiteralPath "$work/manifests/PathSummary.csv"
        Set-Content "$work/manifests/Conflicts.csv" 'Profile,First,Second,Result,Path,Hash1,Hash2'
    }
    AfterAll { $env:COMPUTERNAME = $script:oldHost }
    It 'discovers the external library and rejects a concurrent lock' {
        & $script:manager Check | Should -Be 'Verified: Off'
        $held = [IO.File]::Open("$work/profile.lock", 'OpenOrCreate', 'ReadWrite', 'None')
        try { { & $script:manager Check } | Should -Throw } finally { $held.Dispose() }
    }
    It 'rejects a changed source, then switches, checks, restores and reuses cache' {
        Copy-Item "$work/Source/LeonA" "$work/original"
        Set-Content "$work/Source/LeonA" 'changed'
        { & $script:manager LeonA } | Should -Throw '*Hash mismatch*'
        Test-Path "$game/natives" | Should -BeFalse
        Copy-Item "$work/original" "$work/Source/LeonA" -Force
        foreach ($mode in 'LeonA', 'ClaireB', 'Restore', 'LeonA') {
            & $script:manager $mode | Out-Null
            if ($mode -eq 'Restore') {
                Test-Path "$game/natives" | Should -BeFalse
            }
            else {
                Get-Content "$game/natives/stm/1.dat" | Should -Be $mode
                & $script:manager Check | Should -Be "Verified: $mode"
            }
        }
        $backup = Get-ChildItem "$work/Backups" -Directory | Select-Object -Last 1
        Get-Content "$($backup.FullName)/123/remote/save" | Should -Be 'progress'
    }
}
