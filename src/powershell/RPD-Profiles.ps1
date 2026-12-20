# Resolution is deterministic. A translation is keyed by its winning layer and original hash.
$rpdPurpose = 'natives\stm\sectionroot\userdata\purposelist\purposelistuserdata.user.2'
$rpdMergedHash = '32C2EE6AE9438022E50366B970BBAFC2470398FA8A770638835EDD93C237CBB4'
$rpdAdapter = 'reframework\autorun\RPD_ClaireB_Extended.lua'
$rpdAdapterHash = '2DEB73AEA5EEB0B9E6FCEC6DB239438905E1227111DD17E6D583092F766363B7'
$rpdStamp = 'reframework\data\RPD_Profile.json'
$rpdTrace = 'reframework\data\RPD_Opening.json'
$rpdIcon = 'stm\sectionroot\ui\ui0000\tex\ui0000_iam.tex.34.x64'
$rpdIconHash = 'A9EACAA206735608E37713E63B5F77A2A2BDCA83DDB381432B6144215828C1E1'
$rpdProfiles = 'LeonA', 'ClaireB', 'LeonA-NoHD', 'ClaireB-NoHD', 'ClaireB-Extended', 'ClaireB-Extended-NoHD'

function Get-RPDProfileManifest {
    param([string]$ManifestRoot, [string]$ProfileName, [bool]$Russian = $false)
    if ($ProfileName -notin $rpdProfiles) { throw 'Unknown profile' }
    $base = $ProfileName.Replace('-Extended', '')
    $map = @{}
    foreach ($r in Import-Csv -Encoding UTF8 -LiteralPath "$ManifestRoot/$base.csv") {
        if ($map.ContainsKey($r.Path)) { throw "Duplicate destination $($r.Path)" }
        $map.Add($r.Path, $r)
    }
    if ($ProfileName -like 'ClaireB-Extended*') {
        if ($map[$rpdPurpose].Mod -ne 'ClaireB') { throw 'No Claire B objective source' }
        $map.Remove($rpdPurpose)
        $delta = @(Import-Csv -Encoding UTF8 -LiteralPath "$ManifestRoot/Opening.csv")
        if ($delta.Count -ne 90) { throw 'Incomplete Opening layer' }
        foreach ($r in $delta) {
            if ($r.Path -notmatch '^natives\\stm\\' -or $r.Path -match '\.\.|:|/|[. ]($|\\)|\\\\' -or
                $map.ContainsKey($r.Path) -or $r.Hash -notmatch '^[a-f0-9]{64}$') { throw "Invalid Opening row $($r.Path)" }
            if ($r.Path -eq $rpdPurpose) {
                if ($r.Mod -ne 'RPD-Merged' -or $r.File -ne "Experimental\$rpdPurpose" -or $r.Hash -ne $rpdMergedHash) {
                    throw 'Unexpected merged objectives'
                }
            }
            elseif ($r.Mod -ne 'Opening' -or $r.File -ne "Source\Opening\$($r.Path)") { throw 'Invalid Opening source' }
            $map.Add($r.Path, $r)
        }
        if (!$map.ContainsKey($rpdPurpose)) { throw 'Missing merged objectives' }
    }
    if ($Russian) {
        $matchesNeeded = if ($base -like 'LeonA*') { 6 } elseif ($ProfileName -like '*Extended*') { 17 } else { 16 }
        $applied = 0
        foreach ($entry in Import-Csv -Encoding UTF8 -LiteralPath "$ManifestRoot/Messages.csv") {
            $r = $map[$entry.Path]
            if (!$r -or $r.Mod -ne $entry.Mod) { continue }
            if ($entry.Hash -ne $r.Hash -or $entry.File -ne $r.File) { throw "Wrong message source $($entry.Path)" }
            if (!$entry.RussianHash) { continue }
            if ($entry.RussianHash -notmatch '^[0-9a-f]{64}$' -or $entry.Path -notmatch '\.msg\.(17|50397457)$') {
                throw 'Invalid Russian override'
            }
            $r.File = "Localization\ru\$($r.Mod)\$($r.Path)"
            $r.Hash = $entry.RussianHash
            $applied++
        }
        if ($applied -ne $matchesNeeded) { throw "Russian overlay incomplete for $ProfileName ($applied of $matchesNeeded)" }
    }
    $map.Values | Sort-Object Path
}

function Get-RPDNativeManifest($Rows, [bool]$WithIcon) {
    foreach ($r in $Rows) {
        if (!$r.Path.StartsWith('natives\stm\')) { throw 'Outside natives' }
        [pscustomobject]@{Path = $r.Path.Substring(8); Hash = $r.Hash}
    }
    if ($WithIcon) { [pscustomobject]@{Path = $rpdIcon; Hash = $rpdIconHash} }
}

function Assert-RPDLanguageLedger([string]$ManifestRoot) {
    $rows = @(Import-Csv -LiteralPath "$ManifestRoot/Messages.csv" -Encoding UTF8)
    $keys = @{}
    $count = 0
    $edits = 0
    foreach ($r in $rows) {
        $key = "$($r.Mod)/$($r.Path)"
        if ($keys.ContainsKey($key) -or $r.Mod -notin 'LeonA','LeonPatch','ClaireB','ClairePatch','Opening' -or
            $r.Path -notmatch '^natives\\stm\\sectionroot\\message\\\w+\\\w+\.msg\.(17|50397457)$' -or
            !$r.File.StartsWith("Source\$($r.Mod)\") -or !$r.File.EndsWith("\$($r.Path)") -or
            $r.File -match '\.\.|:|/|[. ]($|\\)|\\\\' -or $r.Hash -notmatch '^[0-9a-f]{64}$' -or
            $r.Entries -notmatch '^[1-9]\d*$' -or $r.Edits -notmatch '^\d+$' -or [int]$r.Edits -gt [int]$r.Entries) {
            throw "Invalid message record $key"
        }
        if ([int]$r.Edits -gt 0) {
            if ($r.RussianHash -notmatch '^[0-9a-f]{64}$' -or $r.RussianHash -eq $r.Hash) { throw "Invalid translation hash $key" }
            $count++
            $edits += [int]$r.Edits
        }
        elseif ($r.RussianHash) { throw "Unexpected translation $key" }
        $keys.Add($key, $true)
    }
    if ($rows.Count -ne 29 -or $count -ne 25 -or $edits -ne 38) { throw 'Incomplete message ledger' }
}

function Assert-RPDOpening([string]$Directory, [string]$ProfileName) {
    foreach ($scriptName in 'forca inicio state.lua', 'mudar scenario.lua') {
        if (Test-Path -LiteralPath "$Directory/reframework/autorun/$scriptName") { throw "Duplicate Opening script $scriptName" }
    }
    $known = @(
        '8D103430B3C37289FFC1116F56B7A040970F8D1E465AE60D9D0BD356278DBA10'
        'E20B40FD98E9785559B88EB499034AE30319E9A333B84C7CC39571C170824A35'
        'BEACB79B885E35AB14BA898E7F456DA4F6CCD797F9C2847BFE6F770F9E092732'
        $rpdAdapterHash
    )
    $autorun = "$Directory/reframework/autorun"
    if (Test-Path -LiteralPath $autorun -PathType Container) {
        foreach ($scriptFile in Get-ChildItem -LiteralPath $autorun -File -Filter '*.lua' -Force) {
            if ($scriptFile.Name -eq 'RPD_ClaireB_Extended.lua') { continue }
            # Editors may change the BOM or line endings when renaming a supplied selector.
            if ($scriptFile.Length -gt 65536) { continue }
            $source = [IO.File]::ReadAllText($scriptFile.FullName).Replace("`r`n", "`n")
            $bytes = [Text.Encoding]::UTF8.GetBytes($source)
            $sha = [Security.Cryptography.SHA256]::Create()
            try { $fingerprint = [BitConverter]::ToString($sha.ComputeHash($bytes)).Replace('-', '') }
            finally { $sha.Dispose() }
            if ($fingerprint -in $known) {
                throw "Duplicate Opening script under another name: $($scriptFile.Name)"
            }
        }
    }
    if ($ProfileName -like 'ClaireB-Extended*') {
        if ((Get-FileHash -LiteralPath "$Directory/$rpdAdapter").Hash -ne $rpdAdapterHash) { throw 'Opening adapter mismatch' }
        $data = Get-Content -LiteralPath "$Directory/$rpdStamp" -Raw -Encoding UTF8 | ConvertFrom-Json
        if ($data.profile -cne $ProfileName -or $data.version -ne 1) { throw 'Opening profile stamp mismatch' }
    }
    elseif ((Test-Path -LiteralPath "$Directory/$rpdAdapter") -or (Test-Path -LiteralPath "$Directory/$rpdStamp") -or
        (Test-Path -LiteralPath "$Directory/$rpdTrace")) { throw 'Residual Opening files' }
}
