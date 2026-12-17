<#
.SYNOPSIS
Exercise conflict detection, hash verification and rollback on synthetic files.
#>
param([string]$Python = 'python')
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/src/powershell/RPD-Library.ps1"
$tempRoot = [System.IO.Directory]::CreateTempSubdirectory('rpd-demo-').FullName
$workspace = Join-Path $tempRoot 'profiles'
try {
    'RPD Replay | synthetic files only'
    Push-Location -LiteralPath $PSScriptRoot
    try {
        & $Python -m tools.demo $workspace
        if ($LASTEXITCODE) { throw 'Synthetic data generation failed' }
    } finally { Pop-Location }
    $profileA = Import-Csv -LiteralPath "$workspace/A.csv"
    $profileB = Import-Csv -LiteralPath "$workspace/B.csv"
    $active = Join-Path $workspace 'active'
    Invoke-RPDSwitch $workspace {
        Move-RPDItem "$workspace/A" $active
        Assert-RPDTree -Directory $active -Rows $profileA -Exact $true
    }
    'Profile A  SHA-256 OK'
    Invoke-RPDSwitch $workspace {
        Move-RPDItem $active "$workspace/A"
        Move-RPDItem "$workspace/B" $active
        Assert-RPDTree -Directory $active -Rows $profileB -Exact $true
    }
    'A -> B     SHA-256 OK'
    Set-Content -LiteralPath "$workspace/A/natives/stm/goals.bin" -Value 'damaged'
    try {
        Invoke-RPDSwitch $workspace {
            Move-RPDItem $active "$workspace/B"
            Move-RPDItem "$workspace/A" $active
            Assert-RPDTree -Directory $active -Rows $profileA -Exact $true
        }
        throw 'Corruption was missed'
    } catch {
        if ($_.Exception.Message -notlike 'Hash mismatch *') { throw }
        'B -> A     blocked | injected SHA-256 mismatch'
    }
    Assert-RPDReady $workspace
    Assert-RPDTree -Directory $active -Rows $profileB -Exact $true
    'Rollback   B restored | SHA-256 OK'
} finally {
    if ((Split-Path $tempRoot -Leaf) -like 'rpd-demo-*' -and
        [IO.Path]::GetDirectoryName($tempRoot) -eq [IO.Path]::TrimEndingDirectorySeparator([IO.Path]::GetTempPath())) {
        Remove-Item -LiteralPath $tempRoot -Recurse -Force
    } else { throw 'Unexpected temporary path' }
}
'Cleanup    temporary workspace removed'
