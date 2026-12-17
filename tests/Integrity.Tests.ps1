BeforeAll {
    $project = Split-Path $PSScriptRoot
    . "$project/src/powershell/RPD-Library.ps1"
}
Describe 'Manifest validation' {
    BeforeEach {
        $folder = Join-Path $TestDrive ([guid]::NewGuid().ToString())
        Copy-Item -LiteralPath "$project/manifests" -Destination $folder -Recurse
        $csv = Join-Path $folder 'LeonA.csv'
        $script:rows = @(Import-Csv -LiteralPath $csv)
    }
    It 'rejects <reason>' -ForEach @(
        @{reason='malformed SHA-256'; field='Hash'; value='abc'}
        @{reason='source traversal'; field='File'; value='Source\..\bad.dat'}
        @{reason='target traversal'; field='Path'; value='natives\stm\..\bad.dat'}
        @{reason='absolute source'; field='File'; value='C:\bad.dat'}
        @{reason='wrong route'; field='Mod'; value='ClaireB'}
    ) {
        $script:rows[0].$field = $value
        $script:rows | Export-Csv -LiteralPath $csv
        { & "$project/Test-Manifests.ps1" -ManifestRoot $folder } | Should -Throw
    }
    It 'rejects duplicate paths across letter cases' {
        $script:rows[1].Path = $script:rows[0].Path.ToUpperInvariant()
        $script:rows | Export-Csv -LiteralPath $csv
        { & "$project/Test-Manifests.ps1" -ManifestRoot $folder } | Should -Throw '*invalid row*'
    }
    It 'rejects a truncated NoHD variant' {
        $script:rows[0] | Export-Csv -LiteralPath "$folder/LeonA-NoHD.csv"
        { & "$project/Test-Manifests.ps1" -ManifestRoot $folder } | Should -Throw '*differs*'
    }
}
Describe 'Move failure' {
    It 'undoes two completed moves after a missing source' {
        Set-Content "$TestDrive/a" 'preserve'
        { Invoke-RPDSwitch $TestDrive {
            Move-RPDItem "$TestDrive/a" "$TestDrive/b"
            Move-RPDItem "$TestDrive/b" "$TestDrive/c"
            Move-RPDItem "$TestDrive/missing" "$TestDrive/d"
        } } | Should -Throw
        Get-Content "$TestDrive/a" | Should -Be 'preserve'
        Test-Path "$TestDrive/pending.jsonl" | Should -BeFalse
    }
    It 'keeps the journal when rolling back would overwrite new data' {
        Set-Content "$TestDrive/before" 'original'
        { Invoke-RPDSwitch $TestDrive {
            Move-RPDItem "$TestDrive/before" "$TestDrive/after"
            Set-Content "$TestDrive/before" 'external'
            throw 'injected failure'
        } } | Should -Throw '*Rollback blocked*'
        Get-Content "$TestDrive/before" | Should -Be 'external'
        Get-Content "$TestDrive/after" | Should -Be 'original'
        { Assert-RPDReady $TestDrive } | Should -Throw '*Interrupted*'
    }
}
