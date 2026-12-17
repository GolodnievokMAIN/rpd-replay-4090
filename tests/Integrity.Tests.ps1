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
    It 'rejects one missing HD texture in <routeName>' -ForEach @(
        @{routeName='LeonA'}
        @{routeName='ClaireB'}
    ) {
        $file = Join-Path $folder "$routeName.csv"
        $entries = @(Import-Csv -LiteralPath $file)
        $texture = $entries | Where-Object Mod -EQ HD | Select-Object -First 1
        $entries | Where-Object Path -NE $texture.Path | Export-Csv -LiteralPath $file
        { & "$project/Test-Manifests.ps1" -ManifestRoot $folder } | Should -Throw '*path set differs*'
    }
    It 'rejects a replacement even if the count stays the same' {
        $texture = $script:rows | Where-Object Mod -EQ HD | Select-Object -First 1
        $texture.Path = 'natives\stm\unexpected.tex.34'
        $script:rows | Export-Csv -LiteralPath $csv
        { & "$project/Test-Manifests.ps1" -ManifestRoot $folder } | Should -Throw '*path set differs*'
    }
    It 'accepts a different row order' {
        [Array]::Reverse($script:rows)
        $script:rows | Export-Csv -LiteralPath $csv
        { & "$project/Test-Manifests.ps1" -ManifestRoot $folder } | Should -Not -Throw
    }
    It 'rejects a truncated NoHD variant'  {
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
