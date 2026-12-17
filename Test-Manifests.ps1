<#
.SYNOPSIS
Validate relative paths, digests, profile variants and recorded winners.
#>
param([string]$ManifestRoot = "$PSScriptRoot/manifests")
$ErrorActionPreference = 'Stop'
$profiles = @{}
$expected = @(Import-Csv -LiteralPath "$ManifestRoot/PathSummary.csv" -Encoding UTF8)
if ($expected.Count -ne 5) { throw 'Expected five profile summaries' }
foreach ($a in 'LeonA', 'ClaireB', 'LeonA-NoHD', 'ClaireB-NoHD', 'Common') {
    $rows = @(Import-Csv -LiteralPath "$ManifestRoot/$a.csv" -Encoding UTF8)
    if (!$rows.Count) { throw "Empty $a" }
    $seen = @{}
    foreach ($r in $rows) {
        if (!$r.Path -or $r.Path -match '(^[\\/]|:|/|\.\.|[. ]($|\\)|\\\\)' -or
            $seen.ContainsKey($r.Path) -or $r.Hash -notmatch '^[0-9a-f]{64}$') {
            throw "$a invalid row $($r.Path)"
        }
        if ($a -eq 'Common' -and $r.Path -notmatch '^(reframework\\|streamline\\|re2dlss-licenses\\|re2_fw_config\.txt$|RE2DLSS\.ini$|re2dlss-(readme\.md|third_party_notices\.txt)$|dinput8\.dll$|nvngx_dlssd?\.dll$|amd_fidelityfx_(framegeneration_dx12|loader_dx12|upscaler_dx12)\.dll$)') {
            throw "Unknown common path $($r.Path)"
        }
        $seen[$r.Path] = $r.Hash
        if ($a -ne 'Common') {
            if (!$r.Path.StartsWith('natives\stm\') -or !$r.File.StartsWith('Source\') -or
                $r.File -match '\.\.|:|/|[. ]($|\\)|\\\\') { throw "Invalid source $($r.File)" }
            if ($r.Mod -notin @('HD', ($a -split '-')[0], ($a -replace '[AB](-NoHD)?$', 'Patch'))) { throw $r.Mod }
        }
    }
    $profiles[$a] = $seen
    if ($a -like '*-NoHD') {
        $base = @(Import-Csv -LiteralPath "$ManifestRoot/$($a.Split('-')[0]).csv" -Encoding UTF8 | Where-Object Mod -NE HD)
        if (Compare-Object $base $rows -Property Mod, Path, Hash, File) { throw "$a differs from base" }
    }
    $baseline = @($expected | Where-Object Profile -EQ $a)
    if ($baseline.Count -ne 1) { throw "Missing or duplicate path summary for $a" }
    $actual = & "$PSScriptRoot/src/powershell/Get-RPDPathSummary.ps1" -RouteName $a -Paths @($seen.Keys)
    if ($actual.Count -ne $baseline[0].Count -or $actual.PathSHA256 -ne $baseline[0].PathSHA256) {
        throw "$a path set differs from baseline (expected $($baseline[0].Count), got $($actual.Count)). Review missing or substituted paths."
    }
    "$a OK $($rows.Count)"
}
$conflicts = @(Import-Csv -LiteralPath "$ManifestRoot/Conflicts.csv" -Encoding UTF8)
foreach ($pair in $conflicts) {
    if ($pair.Profile -notin 'LeonA', 'ClaireB' -or $pair.Hash1 -notmatch '^[a-f0-9]{64}$' -or
        $pair.Hash2 -notmatch '^[a-f0-9]{64}$') { throw 'Invalid conflict row' }
    if ($pair.Result -notin 'Experimental RSZ merge only', 'Identical', 'Optional duplicate excluded', 'Texture override - check visually', 'Expected addon override') { throw 'Unknown conflict category' }
    if (($pair.Result -in 'Identical', 'Optional duplicate excluded') -ne ($pair.Hash1 -eq $pair.Hash2)) { throw 'Conflict classification mismatch' }
    $winner = if ($pair.Result -eq 'Experimental RSZ merge only') { $pair.Hash1 } else { $pair.Hash2 }
    if ($profiles[$pair.Profile][$pair.Path] -ne $winner) { throw "Conflict winner mismatch $($pair.Path)" }
}
"Conflicts OK $($conflicts.Count)"
