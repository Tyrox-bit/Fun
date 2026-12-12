# Shared helpers for Setup.ps1 and Play.ps1 (Windows PowerShell 5.1 and PowerShell 7).

$script:Root = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path
$script:Uproject = Join-Path $script:Root 'Backrooms.uproject'
$script:LogDir = Join-Path $script:Root 'Saved\Logs'
New-Item -ItemType Directory -Force -Path $script:LogDir | Out-Null

# Forced on the editor/game command line: beats every ini layer (engine defaults, project, Saved). UE 5.9 aborts at
# startup with "Ray tracing requires skin cache to be enabled" when ray tracing ends up on without skin cache shaders.
$script:RenderOverrides = '-ini:Engine:[/Script/Engine.RendererSettings]:r.RayTracing=False,[/Script/Engine.RendererSettings]:r.SkinCache.CompileShaders=True'

function Show-RenderConfig {
    # Prints every ray tracing / skin cache line from the project's ini files, to see which layer sets what.
    $files = @()
    foreach ($dir in @((Join-Path $script:Root 'Config'), (Join-Path $script:Root 'Saved\Config'))) {
        if (Test-Path $dir) { $files += Get-ChildItem -Path $dir -Recurse -Filter *.ini -ErrorAction SilentlyContinue }
    }
    $hits = $files | Select-String -Pattern 'RayTracing|SkinCache' -ErrorAction SilentlyContinue
    if ($hits) { $hits | ForEach-Object { Write-Host ("    {0}:{1}  {2}" -f $_.Path.Replace($script:Root + '\', ''), $_.LineNumber, $_.Line.Trim()) } }
    else { Write-Host '    (keine RayTracing/SkinCache-Zeilen gefunden)' }
}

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

$script:EnginePathFile = Join-Path $script:Root 'Saved\EnginePath.txt'

function Get-EngineVersion([string]$EngineRoot) {
    # Reads the real version from Engine\Build\Build.version (folder names can be anything).
    $buildFile = Join-Path $EngineRoot 'Engine\Build\Build.version'
    if (Test-Path $buildFile) {
        try {
            $b = Get-Content $buildFile -Raw | ConvertFrom-Json
            return [version]"$($b.MajorVersion).$($b.MinorVersion)"
        } catch { }
    }
    $v = $null
    if ([version]::TryParse(((Split-Path $EngineRoot -Leaf) -replace '^UE_', ''), [ref]$v)) { return $v }
    return $null
}

function Test-EngineRoot([string]$EngineRoot) {
    return $EngineRoot -and (Test-Path (Join-Path $EngineRoot 'Engine\Binaries\Win64\UnrealEditor.exe'))
}

function ConvertTo-EngineRoot([string]$PathText) {
    # Accepts the UE folder, its Engine folder, Engine\Binaries\Win64 or UnrealEditor.exe itself.
    $p = $PathText.Trim().Trim('"')
    if (-not $p) { return $null }
    for ($i = 0; $i -lt 5 -and $p; $i++) {
        if (Test-EngineRoot $p) { return $p }
        $p = Split-Path $p -Parent
    }
    return $null
}

function Find-UnrealEngineCandidates {
    $roots = New-Object System.Collections.Generic.List[string]
    if ($env:BACKROOMS_UE_ROOT) { $roots.Add($env:BACKROOMS_UE_ROOT) }
    if (Test-Path $script:EnginePathFile) { $roots.Add((Get-Content $script:EnginePathFile -Raw).Trim()) }
    try {
        Get-ChildItem -Path 'HKLM:\SOFTWARE\EpicGames\Unreal Engine' -ErrorAction Stop | ForEach-Object {
            $dir = (Get-ItemProperty -Path $_.PSPath -ErrorAction SilentlyContinue).InstalledDirectory
            if ($dir) { $roots.Add($dir) }
        }
    } catch { }
    if ($env:ProgramData) {
        $dat = Join-Path $env:ProgramData 'Epic\UnrealEngineLauncher\LauncherInstalled.dat'
        if (Test-Path $dat) {
            try {
                (Get-Content $dat -Raw | ConvertFrom-Json).InstallationList |
                    Where-Object { $_.AppName -like 'UE_*' -and $_.InstallLocation } |
                    ForEach-Object { $roots.Add($_.InstallLocation) }
            } catch { }
        }
    }
    # Every drive: X:\Epic Games, X:\Program Files\Epic Games, X:\Unreal Engine, X:\UnrealEngine
    foreach ($drive in (Get-PSDrive -PSProvider FileSystem -ErrorAction SilentlyContinue)) {
        foreach ($sub in @('Epic Games', 'Program Files\Epic Games', 'Program Files (x86)\Epic Games', 'Unreal Engine', 'UnrealEngine', 'Games\Epic Games')) {
            $dir = Join-Path $drive.Root $sub
            if (Test-Path $dir) {
                Get-ChildItem -Path $dir -Directory -Filter 'UE_*' -ErrorAction SilentlyContinue |
                    ForEach-Object { $roots.Add($_.FullName) }
            }
        }
    }
    # Per-user installs (the launcher offers C:\Users\<name>\Epic Games when Program Files is not writable)
    foreach ($base in @($env:USERPROFILE, $env:LOCALAPPDATA)) {
        if (-not $base) { continue }
        $dir = Join-Path $base 'Epic Games'
        if (Test-Path $dir) {
            Get-ChildItem -Path $dir -Directory -Filter 'UE_*' -ErrorAction SilentlyContinue |
                ForEach-Object { $roots.Add($_.FullName) }
        }
    }
    # UE_* straight on a drive root (D:\UE_5.9)
    foreach ($drive in (Get-PSDrive -PSProvider FileSystem -ErrorAction SilentlyContinue)) {
        Get-ChildItem -Path $drive.Root -Directory -Filter 'UE_*' -ErrorAction SilentlyContinue |
            ForEach-Object { $roots.Add($_.FullName) }
    }
    $result = @()
    foreach ($r in ($roots | Select-Object -Unique)) {
        $result += @{ Root = $r; Version = (Get-EngineVersion $r); Usable = (Test-EngineRoot $r) }
    }
    return $result
}

function Find-UnrealEngine {
    # Returns @{ Root; Version } of the newest usable Unreal Engine 5.x >= $MinEngine, or $null.
    $best = $null
    foreach ($c in (Find-UnrealEngineCandidates)) {
        if (-not $c.Usable -or -not $c.Version -or $c.Version -lt $script:MinEngine) { continue }
        if (-not $best -or $c.Version -gt $best.Version) { $best = @{ Root = $c.Root; Version = $c.Version } }
    }
    return $best
}

function Save-EnginePath([string]$EngineRoot) {
    New-Item -ItemType Directory -Force -Path (Split-Path $script:EnginePathFile -Parent) | Out-Null
    Set-Content -Path $script:EnginePathFile -Value $EngineRoot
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
