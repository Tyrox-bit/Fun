# Starts BACKROOMS as a game (no editor UI). The main menu runs over the live world.
$ErrorActionPreference = 'Continue'
. (Join-Path $PSScriptRoot 'Common.ps1')

$UE = Find-UnrealEngine
if (-not $UE) { Write-Problem 'Unreal Engine 5.7 nicht gefunden. Erst Setup.bat ausfuehren.'; exit 1 }
if (-not (Test-Path (Join-Path $Root 'Saved\SetupDone.txt'))) {
    Write-Problem 'Das Setup ist noch nicht durchgelaufen. Erst Setup.bat ausfuehren.'
    exit 1
}
$editor = Join-Path $UE 'Engine\Binaries\Win64\UnrealEditor.exe'
$extra = ($args -join ' ')
Write-Host 'BACKROOMS startet... (der erste Start kompiliert Shader und dauert laenger)' -ForegroundColor Yellow
Start-Process -FilePath $editor -ArgumentList "`"$Uproject`" -game -log $extra"
