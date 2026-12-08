[CmdletBinding()]
param([string]$EnvFile = '', [string]$Output = '')
# Builds dart_defines.json (git-ignored) from .env for Flutter's --dart-define-from-file.
# Fails when a key is missing: without AURORA_DISCORD_CLIENT_ID Discord/LAN-only builds are
# silent, and without the Last.fm keys scrobbling stays disabled.
$ErrorActionPreference = 'Stop'
$project = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))
if (-not $EnvFile) { $EnvFile = Join-Path $project '.env' }
if (-not $Output) { $Output = Join-Path $project 'dart_defines.json' }
$required = 'AURORA_CLOUD_URL','AURORA_DISCORD_CLIENT_ID','AURORA_LASTFM_API_KEY','AURORA_LASTFM_SECRET'
if (-not (Test-Path -LiteralPath $EnvFile)) { throw "No existe $EnvFile." }
$values = [ordered]@{}
foreach ($line in Get-Content -LiteralPath $EnvFile) {
    # Acepta «CLAVE=valor» y «CLAVE = valor» (con espacios) y comillas opcionales.
    if ($line -match '^\s*([A-Za-z_][A-Za-z0-9_]*)\s*=\s*(.*?)\s*$') {
        $values[$Matches[1]] = $Matches[2].Trim('"').Trim("'")
    }
}
$missing = $required | Where-Object { -not $values.Contains($_) -or [string]::IsNullOrWhiteSpace($values[$_]) }
if ($missing) { throw "Faltan en ${EnvFile}: $($missing -join ', ')" }
$selected = [ordered]@{}
foreach ($key in $required) { $selected[$key] = $values[$key] }
$selected | ConvertTo-Json | Set-Content -LiteralPath $Output -Encoding utf8
Write-Host "Wrote $Output with $($selected.Count) keys: $($required -join ', ')"
