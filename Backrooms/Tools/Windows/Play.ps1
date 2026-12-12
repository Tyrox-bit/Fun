# Starts BACKROOMS as a game (no editor UI). The main menu runs over the live world.
$ErrorActionPreference = 'Continue'
. (Join-Path $PSScriptRoot 'Common.ps1')

$Engine = Find-UnrealEngine
if (-not $Engine) { Write-Problem 'Keine Unreal Engine ab 5.7 gefunden. Erst Setup.bat ausfuehren.'; exit 1 }
$UE = $Engine.Root
if (-not (Test-Path (Join-Path $Root 'Saved\SetupDone.txt'))) {
    Write-Problem 'Das Setup ist noch nicht durchgelaufen. Erst Setup.bat ausfuehren.'
    exit 1
}
$editor = Join-Path $UE 'Engine\Binaries\Win64\UnrealEditor.exe'
$extra = ($args -join ' ')
Write-Host 'BACKROOMS startet... (der erste Start kompiliert Shader und dauert laenger)' -ForegroundColor Yellow
Start-Process -FilePath $editor -ArgumentList "`"$Uproject`" -game -log $RenderOverrides $extra"
