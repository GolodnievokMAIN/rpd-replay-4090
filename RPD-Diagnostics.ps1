<#
.SYNOPSIS
Summarize an existing REFramework session without writing files or sending input.
#>
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/src/powershell/RPD-Library.ps1"
. "$PSScriptRoot/src/powershell/RPD-Profiles.ps1"
$config = @{}
if (Test-Path -LiteralPath "$PSScriptRoot/config.local.json") {
    $config = Get-Content -LiteralPath "$PSScriptRoot/config.local.json" -Encoding UTF8 -Raw | ConvertFrom-Json
}
$game = (Resolve-RPDLocation $config.SteamRoot $config.GameDirectory).Game
$active = 'Off'
if (Test-Path -LiteralPath "$PSScriptRoot/Active.txt") { $active = (Get-Content -LiteralPath "$PSScriptRoot/Active.txt" -Raw).Trim() }
if ($active -notin $rpdProfiles -and $active -ne 'Off') { throw 'Неизвестный профиль' }
if (Test-Path -LiteralPath "$PSScriptRoot/pending.jsonl") { throw 'Переключение прервано. См. docs/recovery.md.' }
"Профиль $active | Игра запущена $([bool](Get-Process -Name re2 -ErrorAction SilentlyContinue))"
if ($active -like 'ClaireB-Extended*') {
    Assert-RPDOpening $game $active
    $path = "$game/$rpdPurpose"
    if ((Get-FileHash -LiteralPath $path).Hash -ne $rpdMergedHash) { throw 'Неверная контрольная сумма объединённого списка целей' }
    'На диске проверены 26 целей и один адаптер RPD.'
    $file = "$game/$rpdTrace"
    if (Test-Path -LiteralPath $file) {
        try {
            $trace = Get-Content -LiteralPath $file -Encoding UTF8 -Raw | ConvertFrom-Json
            if ($trace.version -ne 1 -or $trace.profile -ne $active) { throw 'Different session' }
            $history = @($trace.history | Where-Object { $_ -match '^[a-z0-9_=/~-]{1,48}$' } | Select-Object -Last 16)
            "Последняя запись $((Get-Item -LiteralPath $file).LastWriteTime.ToString('s'))"
            $scenario = if ($null -ne $trace.scenario) { [int]$trace.scenario } else { '?' }
            $header = if ($null -ne $trace.header) { [int]$trace.header } else { '?' }
            if ($trace.status -notmatch '^[a-z_]{1,24}$') { throw 'Unknown state' }
            "ScenarioType = $scenario | Заголовок = $header | Состояние = $($trace.status) | Повторы = $([int]$trace.repeats)"
            if ((Get-Item -LiteralPath $file).LastWriteTimeUtc -lt (Get-Item -LiteralPath "$game/$rpdStamp").LastWriteTimeUtc) {
                Write-Warning 'Запись сделана до последнего переключения профиля.'
            }
            "События $($history -join ' > ')"
            if ($trace.status -in 'unsafe','fault','hooks','expired' -or $trace.repeats -gt 0) {
                Write-Warning 'Проверьте переход перед сохранением. После вступления ожидается 3 в обоих полях.'
            }
        }
        catch { Write-Warning 'Старая или неполная запись. Повторите проверку после перехода.' }
    }
    else { 'Записей о запуске Extended пока нет.' }
}
$log = "$game/re2_framework_log.txt"
if (Test-Path -LiteralPath $log) {
    $lua = 0
    $resources = 0
    $loaderFailure = 0
    $candidate = $false
    $stream = [IO.File]::Open($log, 'Open', 'Read', [IO.FileShare]::ReadWrite)
    try {
        $reader = [IO.StreamReader]::new($stream)
        while ($null -ne ($line = $reader.ReadLine())) {
            if ($line -match 'Found path_to_hash candidate') { $candidate = $true }
            if ($line -notmatch '\[(error|critical|warning)\]|[.]lua:\d+|lua (error|exception)') { continue }
            if ($line -match '\.lua\b|ScriptRunner|Lua (error|exception)|\[RPD\]') { $lua++ }
            if ($line -match 'cannot continue|Failed to hook path_to_hash') { $loaderFailure++ }
            if ($line -match 'natives[/\\]|\.scn\.|\.user\.|\.msg\.|failed to load resource|resource.*(error|fail)') { $resources++ }
        }
        $reader.Dispose()
    }
    finally { $stream.Dispose() }
    "Последний журнал REFramework $((Get-Item -LiteralPath $log).LastWriteTime.ToString('s')) | Найден обработчик путей $candidate"
    "Строки журнала с ошибками и предупреждениями   Загрузчик $loaderFailure | Lua $lua | Ресурсы $resources"
    'Учитываются только сообщения в журнале. Ноль ошибок не подтверждает загрузку всех ресурсов.'
}
else { 'Журнал REFramework недоступен.' }
