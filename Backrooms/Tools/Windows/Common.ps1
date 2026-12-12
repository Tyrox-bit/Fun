# Shared helpers for Setup.ps1 and Play.ps1 (Windows PowerShell 5.1 and PowerShell 7).

$script:Root = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path
$script:Uproject = Join-Path $script:Root 'Backrooms.uproject'
$script:LogDir = Join-Path $script:Root 'Saved\Logs'
New-Item -ItemType Directory -Force -Path $script:LogDir | Out-Null

function Write-Step([string]$Text) { Write-Host ''; Write-Host "=== $Text ===" -ForegroundColor Yellow }
function Write-Ok([string]$Text) { Write-Host "  OK: $Text" -ForegroundColor Green }
function Write-Problem([string]$Text) { Write-Host "  PROBLEM: $Text" -ForegroundColor Red }

function Confirm-Action([string]$Question) {
    $answer = Read-Host "$Question (j/n)"
    return $answer -match '^[jJyY]'
}

function Update-SessionPath {
    # Programs installed by winget extend PATH in the registry; pick that up without a new window.
    $machine = [Environment]::GetEnvironmentVariable('Path', 'Machine')
    $user = [Environment]::GetEnvironmentVariable('Path', 'User')
    $env:Path = "$machine;$user"
}

function Find-UnrealEngine {
    if ($env:BACKROOMS_UE_ROOT -and (Test-Path $env:BACKROOMS_UE_ROOT)) { return $env:BACKROOMS_UE_ROOT }
    try {
        $dir = (Get-ItemProperty -Path 'HKLM:\SOFTWARE\EpicGames\Unreal Engine\5.7' -ErrorAction Stop).InstalledDirectory
        if ($dir -and (Test-Path $dir)) { return $dir }
    } catch { }
    $dat = Join-Path $env:ProgramData 'Epic\UnrealEngineLauncher\LauncherInstalled.dat'
    if (Test-Path $dat) {
        try {
            $entry = (Get-Content $dat -Raw | ConvertFrom-Json).InstallationList |
                Where-Object { $_.AppName -eq 'UE_5.7' } | Select-Object -First 1
            if ($entry -and (Test-Path $entry.InstallLocation)) { return $entry.InstallLocation }
        } catch { }
    }
    $default = Join-Path $env:ProgramFiles 'Epic Games\UE_5.7'
    if (Test-Path $default) { return $default }
    return $null
}

function Find-Python {
    # Returns the full path of a real Python 3 (skips the Microsoft Store placeholder), or $null.
    $candidates = @(@('py', '-3'), @('python'), @('python3'))
    foreach ($c in $candidates) {
        if (-not (Get-Command $c[0] -ErrorAction SilentlyContinue)) { continue }
        try {
            $pyArgs = @()
            if ($c.Count -gt 1) { $pyArgs += $c[1..($c.Count - 1)] }
            $exe = & $c[0] @pyArgs -c 'import sys; print(sys.executable)' 2>$null
            if ($LASTEXITCODE -eq 0 -and $exe -and (Test-Path $exe.Trim())) { return $exe.Trim() }
        } catch { }
    }
    return $null
}

function Find-Blender {
    $cmd = Get-Command blender -ErrorAction SilentlyContinue
    if ($cmd) { return $cmd.Source }
    $base = Join-Path $env:ProgramFiles 'Blender Foundation'
    if (Test-Path $base) {
        $exe = Get-ChildItem -Path $base -Filter blender.exe -Recurse -ErrorAction SilentlyContinue |
            Sort-Object FullName -Descending | Select-Object -First 1
        if ($exe) { return $exe.FullName }
    }
    return $null
}

function Install-WithWinget([string]$Id, [string]$Name, [string[]]$Extra = @()) {
    if (-not (Get-Command winget -ErrorAction SilentlyContinue)) {
        Write-Problem "winget fehlt. Bitte $Name von Hand installieren und Setup erneut starten."
        return $false
    }
    if (-not (Confirm-Action "$Name fehlt. Soll ich es jetzt mit winget installieren?")) { return $false }
    & winget install -e --id $Id --accept-package-agreements --accept-source-agreements @Extra
    Update-SessionPath
    return $true
}
