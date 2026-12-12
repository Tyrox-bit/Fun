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

$script:MinEngine = [version]'5.7'

function Find-UnrealEngine {
    # Returns @{ Root; Version } of the newest installed Unreal Engine 5.x >= $MinEngine, or $null.
    # Override with BACKROOMS_UE_ROOT (folder that contains Engine\) if the engine lives somewhere unusual.
    if ($env:BACKROOMS_UE_ROOT -and (Test-Path (Join-Path $env:BACKROOMS_UE_ROOT 'Engine'))) {
        $v = $null
        $buildFile = Join-Path $env:BACKROOMS_UE_ROOT 'Engine\Build\Build.version'
        if (Test-Path $buildFile) {
            $b = Get-Content $buildFile -Raw | ConvertFrom-Json
            $v = [version]"$($b.MajorVersion).$($b.MinorVersion)"
        }
        return @{ Root = $env:BACKROOMS_UE_ROOT; Version = $v }
    }
    $found = @()
    try {
        Get-ChildItem -Path 'HKLM:\SOFTWARE\EpicGames\Unreal Engine' -ErrorAction Stop | ForEach-Object {
            $dir = (Get-ItemProperty -Path $_.PSPath -ErrorAction SilentlyContinue).InstalledDirectory
            if ($dir) { $found += @{ Root = $dir; Name = $_.PSChildName } }
        }
    } catch { }
    if ($env:ProgramData) {
        $dat = Join-Path $env:ProgramData 'Epic\UnrealEngineLauncher\LauncherInstalled.dat'
        if (Test-Path $dat) {
            try {
                (Get-Content $dat -Raw | ConvertFrom-Json).InstallationList | Where-Object { $_.AppName -like 'UE_5.*' } |
                    ForEach-Object { $found += @{ Root = $_.InstallLocation; Name = $_.AppName.Substring(3) } }
            } catch { }
        }
    }
    if ($env:ProgramFiles) {
        Get-ChildItem -Path (Join-Path $env:ProgramFiles 'Epic Games') -Directory -Filter 'UE_5.*' -ErrorAction SilentlyContinue |
            ForEach-Object { $found += @{ Root = $_.FullName; Name = $_.Name.Substring(3) } }
    }
    $best = $null
    foreach ($f in $found) {
        $v = $null
        if (-not [version]::TryParse($f.Name, [ref]$v)) { continue }
        if ($v -lt $script:MinEngine -or -not (Test-Path (Join-Path $f.Root 'Engine\Binaries\Win64'))) { continue }
        if (-not $best -or $v -gt $best.Version) { $best = @{ Root = $f.Root; Version = $v } }
    }
    return $best
}

function Set-ProjectEngine([version]$Version) {
    # Points Backrooms.uproject at the installed engine so double-clicking it opens the right version.
    $text = Get-Content $script:Uproject -Raw
    $want = "$($Version.Major).$($Version.Minor)"
    $updated = [regex]::Replace($text, '"EngineAssociation":\s*"[^"]*"', "`"EngineAssociation`": `"$want`"")
    if ($updated -ne $text) {
        [IO.File]::WriteAllText($script:Uproject, $updated)
        Write-Host "  Projekt auf Unreal Engine $want umgestellt (Backrooms.uproject)."
    }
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
