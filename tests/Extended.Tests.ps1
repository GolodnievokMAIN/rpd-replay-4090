BeforeAll {
    $project = Split-Path $PSScriptRoot
    . "$project/src/powershell/RPD-Profiles.ps1"
    $script:manifestDir = "$project/manifests"
}
Describe 'Extended layer and localization invariants' {
    It 'resolves <route> with <count> paths and <translated> winning MSG files' -ForEach @(
        @{route='LeonA'; count=676; translated=6}
        @{route='LeonA-NoHD'; count=238; translated=6}
        @{route='ClaireB'; count=697; translated=16}
        @{route='ClaireB-NoHD'; count=259; translated=16}
        @{route='ClaireB-Extended'; count=786; translated=17}
        @{route='ClaireB-Extended-NoHD'; count=348; translated=17}
    ) {
        $base = @(Get-RPDProfileManifest $manifestDir $route $false)
        $ru = @(Get-RPDProfileManifest $manifestDir $route $true)
        $ru.Count | Should -Be $count
        @(Compare-Object $base $ru -Property Mod,Path).Count | Should -Be 0
        @($ru | Where-Object File -Like 'Localization\*').Count | Should -Be $translated
        if ($route -like 'ClaireB*') {
            @($ru | Where-Object File -Like 'Localization\ru\ClairePatch\*').Count | Should -Be 2
            @($ru | Where-Object File -Like 'Localization\ru\ClaireB\*mes_file_12.msg.*').Count | Should -Be 0
        }
        if ($route -like '*Extended*') {
            ($ru | Where-Object Path -EQ $rpdPurpose).Hash | Should -Be $rpdMergedHash
        }
        else { @($ru | Where-Object Mod -In 'RPD-Merged','Opening').Count | Should -Be 0 }
    }
    It 'rejects a changed objective or Russian input fingerprint' {
        $copy = "$TestDrive/edited"
        Copy-Item $manifestDir $copy -Recurse
        $ledger = @(Import-Csv "$copy/Messages.csv")
        ($ledger | Where-Object Mod -EQ 'Opening').Hash = '0' * 64
        $ledger | Export-Csv "$copy/Messages.csv"
        { & "$project/Test-Manifests.ps1" $copy } | Should -Throw '*message source*'
        $extra = @(Import-Csv "$copy/Opening.csv")
        ($extra | Where-Object Mod -EQ 'RPD-Merged').Hash = '0' * 64
        $extra | Export-Csv "$copy/Opening.csv"
        { Get-RPDProfileManifest $copy 'ClaireB-Extended' } | Should -Throw '*merged objectives*'
    }
    It 'detects a renamed duplicate after a Windows text editor changes the encoding and newlines' {
        $autorun = "$TestDrive/edited-script/reframework/autorun"
        [void][IO.Directory]::CreateDirectory($autorun)
        $text = [IO.File]::ReadAllText("$project/src/lua/RPD_ClaireB_Extended.lua")
        [IO.File]::WriteAllText("$autorun/copy.lua", $text.Replace("`n", "`r`n"), [Text.Encoding]::UTF8)
        { Assert-RPDOpening "$TestDrive/edited-script" 'LeonA' } | Should -Throw '*Duplicate Opening*'
    }
}

Describe 'Full switch with synthetic content at the published destinations' {
    BeforeAll {
        $script:originalComputer = $env:COMPUTERNAME
        $env:COMPUTERNAME = 'RPD-TEST'
        $work = "$TestDrive/w"
        $game = "$TestDrive/a/common/g"
        $steam = "$TestDrive/s"
        $script:manager = "$work/RPD-Manager.ps1"
        foreach ($folder in "$work/manifests", "$steam/userdata/9/883710/remote", $game) {
            [void][IO.Directory]::CreateDirectory($folder)
        }
        Copy-Item "$project/*.ps1" $work
        Copy-Item "$project/src" $work -Recurse
        Set-Content "$work/host.local.txt" $env:COMPUTERNAME
        @{SteamRoot=$steam; GameDirectory=$game; Russian=$true; RequireSaves=$true} | ConvertTo-Json | Set-Content "$work/config.local.json"
        Set-Content "$TestDrive/a/appmanifest_883710.acf" '"buildid" "11636119"'
        Set-Content "$game/re2.exe" 'never execute'
        Set-Content "$steam/userdata/9/883710/remote/data021Slot.bin" 'sample'
        Copy-Item "$manifestDir/PathSummary.csv" "$work/manifests"
        $sha = [Security.Cryptography.SHA256]::Create()
        $table = @{}
        function Get-SampleHash([string]$Text) {
            if (!$table.ContainsKey($Text)) {
                $data = [Text.Encoding]::ASCII.GetBytes($Text)
                $table[$Text] = [BitConverter]::ToString($sha.ComputeHash($data)).Replace('-', '')
            }
            $table[$Text]
        }
        function Write-SampleFile([string]$Relative, [string]$Text) {
            $dest = "$work/$Relative"
            [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($dest))
            [IO.File]::WriteAllText($dest, $Text, [Text.Encoding]::ASCII)
        }
        foreach ($name in 'Common','LeonA','ClaireB','LeonA-NoHD','ClaireB-NoHD','Opening','Messages','Conflicts') {
            $rows = @(Import-Csv "$manifestDir/$name.csv")
            foreach ($r in $rows) {
                if ($name -eq 'Common') {
                    if ($r.Path -eq 'reframework\autorun\rpd.lua') {
                        [void][IO.Directory]::CreateDirectory("$work/Common/reframework/autorun")
                        Copy-Item "$work/src/lua/rpd.lua" "$work/Common/reframework/autorun"
                        continue
                    }
                    if ($r.Path -eq 're2_fw_config.txt') { $r.Hash = 'LooseFileLoader_Enabled=true' }
                    Write-SampleFile "Common/$($r.Path)" $r.Hash
                }
                elseif ($name -eq 'Conflicts') {
                    $r.Hash1 = Get-SampleHash $r.Hash1
                    $r.Hash2 = Get-SampleHash $r.Hash2
                    continue
                }
                else {
                    Write-SampleFile $r.File $r.Hash
                    if ($r.RussianHash) {
                        Write-SampleFile "Localization/ru/$($r.Mod)/$($r.Path)" $r.RussianHash
                        $r.RussianHash = Get-SampleHash $r.RussianHash
                    }
                }
                $r.Hash = Get-SampleHash $r.Hash
            }
            $rows | Export-Csv "$work/manifests/$name.csv"
        }
        # Only the disposable copy uses hashes of synthetic payloads.
        $helper = "$work/src/powershell/RPD-Profiles.ps1"
        $body = [IO.File]::ReadAllText($helper).Replace($rpdMergedHash, (Get-SampleHash $rpdMergedHash)).Replace($rpdIconHash, (Get-SampleHash 'icon'))
        [IO.File]::WriteAllText($helper, $body)
        $sha.Dispose()
        Add-Content "$work/src/powershell/RPD-Library.ps1" 'function Assert-RPDSpace([long]$Available) {}'
    }
    AfterAll { $env:COMPUTERNAME = $script:originalComputer }
    It 'switches all six profiles, rolls back a late failure and preserves private settings through Off' {
        & $manager LeonA | Out-Null
        [void][IO.Directory]::CreateDirectory((Split-Path "$game/natives/$rpdIcon"))
        [IO.File]::WriteAllText("$game/natives/$rpdIcon", 'icon')
        Set-Content "$game/RE2DLSS.ini" 'my settings'
        Set-Content "$game/reframework/data/RPD_Notes.json" '{}'
        Set-Content "$game/reframework/autorun/controller.lua" 'sample'
        foreach ($mode in 'ClaireB-Extended','ClaireB-Extended-NoHD') {
            & $manager $mode | Out-Null
            & $manager Check | Should -Be "Verified: $mode"
            (Get-Content "$game/$rpdStamp" -Raw | ConvertFrom-Json).profile | Should -Be $mode
            Get-Content "$game/$rpdPurpose" | Should -Be $rpdMergedHash
        }
        Set-Content "$game/$rpdTrace" '{"version":1}'
        $held = [IO.File]::Open("$work/Active.txt", 'Open','Read','Read')
        try { { & $manager ClaireB } | Should -Throw } finally { $held.Dispose() }
        & $manager Check | Should -Be 'Verified: ClaireB-Extended-NoHD'
        Test-Path "$work/pending.jsonl" | Should -BeFalse
        Get-Content "$game/$rpdTrace" | Should -Be '{"version":1}'
        foreach ($mode in 'ClaireB','ClaireB-NoHD','Restore','LeonA-NoHD','LeonA') {
            & $manager $mode | Out-Null
            Test-Path "$game/$rpdAdapter" | Should -BeFalse
            Test-Path "$game/$rpdStamp" | Should -BeFalse
            Test-Path "$game/$rpdTrace" | Should -BeFalse
            if ($mode -eq 'Restore') { Test-Path "$game/natives" | Should -BeFalse }
            else {
                Get-Content "$game/natives/$rpdIcon" | Should -Be 'icon'
                Get-Content "$game/RE2DLSS.ini" | Should -Be 'my settings'
                Get-Content "$game/reframework/autorun/controller.lua" | Should -Be 'sample'
                Get-Content "$game/reframework/data/RPD_Notes.json" | Should -Be '{}'
            }
        }
        Get-Content "$steam/userdata/9/883710/remote/data021Slot.bin" | Should -Be 'sample'
        Get-Content "$work/Runtime/RPD_Opening.json" | Should -Be '{"version":1}'
    }
}
