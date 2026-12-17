$ErrorActionPreference = 'Stop'
$profiles = @{}
foreach ($a in 'LeonA', 'ClaireB', 'LeonA-NoHD', 'ClaireB-NoHD', 'Common') {
    $rows = @(Import-Csv -LiteralPath "$PSScriptRoot/$a.csv" -Encoding UTF8)
    if (!$rows.Count) { throw "Empty $a" }
    $seen = @{}
    foreach ($r in $rows) {
        if (!$r.Path -or $r.Path -match '(^[\\/]|:|/|\.\.|[. ]($|\\)|\\\\)' -or
            $seen.ContainsKey($r.Path) -or $r.Hash -notmatch '^[0-9a-f]{64}$') {
            throw "$a invalid row $($r.Path)"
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
        $base = @(Import-Csv -LiteralPath "$PSScriptRoot/$($a.Split('-')[0]).csv" -Encoding UTF8 | Where-Object Mod -NE HD)
        if (Compare-Object $base $rows -Property Mod, Path, Hash, File) { throw "$a differs from base" }
    }
    "$a OK $($rows.Count)"
}
$conflicts = @(Import-Csv -LiteralPath "$PSScriptRoot/Conflicts.csv" -Encoding UTF8)
foreach ($pair in $conflicts) {
    if ($pair.Profile -notin 'LeonA', 'ClaireB' -or $pair.Hash1 -notmatch '^[a-f0-9]{64}$' -or
        $pair.Hash2 -notmatch '^[a-f0-9]{64}$') { throw 'Invalid conflict row' }
    $winner = if ($pair.Result -eq 'Experimental RSZ merge only') { $pair.Hash1 } else { $pair.Hash2 }
    if ($profiles[$pair.Profile][$pair.Path] -ne $winner) { throw "Conflict winner mismatch $($pair.Path)" }
}
"Conflicts OK $($conflicts.Count)"
