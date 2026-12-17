<#
.SYNOPSIS
Return a stable fingerprint for a reviewed profile's destination paths.
.DESCRIPTION
Ordinal sorting makes row order and the machine's culture irrelevant.
Each path is lowercased and terminated by LF in a UTF-8 byte stream.
#>
param(
    [Parameter(Mandatory)][string]$RouteName,
    [Parameter(Mandatory)][string[]]$Paths
)
$ErrorActionPreference = 'Stop'
$keys = [string[]]@(
    foreach ($path in $Paths) {
        if ($path -match '[\r\n]' -or !$path) { throw "Invalid path in $RouteName" }
        $path.ToLowerInvariant()
    }
)
[Array]::Sort($keys, [StringComparer]::Ordinal)
$bytes = [Text.Encoding]::UTF8.GetBytes(($keys -join "`n") + "`n")
$sha = [Security.Cryptography.SHA256]::Create()
try {
    [pscustomobject]@{
        Profile = $RouteName
        Count = $keys.Length
        PathSHA256 = [BitConverter]::ToString($sha.ComputeHash($bytes)).Replace('-', '')
    }
}
finally { $sha.Dispose() }
