# One-click setup for BACKROOMS on Windows: checks/installs the tools, generates the art, compiles the
# game and creates the Unreal assets. Start it with Setup.bat in the Backrooms folder.
# The only thing it cannot install is Unreal Engine itself (5.7 or newer; that needs the Epic Games Launcher).

# 'Continue', not 'Stop': in Windows PowerShell 5.1, 2>&1 on a native tool turns every stderr line into an
# error, and 'Stop' would abort on the first compiler warning. Every step checks its own result instead.
$ErrorActionPreference = 'Continue'
. (Join-Path $PSScriptRoot 'Common.ps1')
Start-Transcript -Path (Join-Path $LogDir 'Setup.log') -Force | Out-Null

function Stop-Setup([string]$Message) {
    Write-Problem $Message
    Write-Host ''
    Write-Host "Die Protokolle liegen in $LogDir" -ForegroundColor Cyan
    Write-Host 'Schick Claude einfach die Datei Setup.log (und Build.log, falls vorhanden).' -ForegroundColor Cyan
    Stop-Transcript | Out-Null
    exit 1
}

Write-Host 'BACKROOMS Setup' -ForegroundColor White
Write-Host "Projekt: $Root"

# --- 1. Unreal Engine (5.7 or newer) -----------------------------------------------------------------
Write-Step '1/7 Unreal Engine (5.7 oder neuer)'
$Engine = Find-UnrealEngine
if (-not $Engine) {
    Write-Problem 'Ich finde keine Unreal Engine ab Version 5.7 automatisch.'
    $candidates = Find-UnrealEngineCandidates
    if ($candidates.Count -gt 0) {
        Write-Host '  Gefunden, aber nicht nutzbar:'
        foreach ($c in $candidates) {
            $why = if (-not $c.Usable) { 'UnrealEditor.exe fehlt (Installation unvollstaendig?)' } elseif (-not $c.Version) { 'Version unbekannt' } else { "Version $($c.Version) ist zu alt" }
            Write-Host "    $($c.Root)  ->  $why"
        }
    }
    Write-Host ''
    Write-Host '  Falls Unreal installiert ist: Im Explorer den Unreal-Ordner suchen (meist "C:\Program Files\Epic Games\UE_5.9"'
    Write-Host '  oder auf einem anderen Laufwerk), oben in die Adressleiste klicken, den Pfad kopieren und hier einfuegen.'
    Write-Host '  (Im Launcher: Unreal Engine -> Bibliothek -> beim 5.9-Kaestchen auf den kleinen Pfeil -> der Ordner steht bei "Optionen".)'
    while (-not $Engine) {
        $answer = Read-Host '  Pfad zum Unreal-Ordner (leer lassen = abbrechen)'
        if (-not $answer) { break }
        $engineRoot = ConvertTo-EngineRoot $answer
        if (-not $engineRoot) { Write-Problem "In '$answer' finde ich kein Engine\Binaries\Win64\UnrealEditor.exe."; continue }
        $engineVersion = Get-EngineVersion $engineRoot
        if ($engineVersion -and $engineVersion -lt $MinEngine) { Write-Problem "Das ist Unreal $engineVersion, gebraucht wird 5.7 oder neuer."; continue }
        Save-EnginePath $engineRoot
        $Engine = @{ Root = $engineRoot; Version = $engineVersion }
    }
    if (-not $Engine) {
        $launcherDir = if (${env:ProgramFiles(x86)}) { Join-Path ${env:ProgramFiles(x86)} 'Epic Games\Launcher' } else { $null }
        if (-not $launcherDir -or -not (Test-Path $launcherDir)) {
            Install-WithWinget 'EpicGames.EpicGamesLauncher' 'Der Epic Games Launcher' | Out-Null
        }
        Stop-Setup 'Bitte Unreal Engine (5.7 oder neuer) im Epic Games Launcher installieren und Setup.bat noch einmal starten.'
    }
}
$UE = $Engine.Root
Write-Ok "Unreal Engine $($Engine.Version) in $UE"
if ($Engine.Version) { Set-ProjectEngine $Engine.Version }

if (-not (Test-Path $Uproject)) { Stop-Setup "Interner Fehler: Projektordner verloren ($Root)." }

# --- 2. Visual Studio 2022 with C++ -------------------------------------------------------------------
Write-Step '2/7 Visual Studio (C++)'
$vswhere = Join-Path ${env:ProgramFiles(x86)} 'Microsoft Visual Studio\Installer\vswhere.exe'
$vsWithCpp = $null
$vsAny = $null
if (Test-Path $vswhere) {
    $vsWithCpp = & $vswhere -latest -products * -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath
    $vsAny = & $vswhere -latest -products * -property installationPath
}
if (-not $vsWithCpp) {
    $workloads = '--add Microsoft.VisualStudio.Workload.NativeDesktop --add Microsoft.VisualStudio.Workload.NativeGame --includeRecommended'
    if ($vsAny) {
        Write-Problem "Visual Studio ist da ($vsAny), aber ohne C++."
        if (Confirm-Action 'Soll ich die C++-Workloads hinzufuegen (mehrere GB)?') {
            $installer = Join-Path ${env:ProgramFiles(x86)} 'Microsoft Visual Studio\Installer\setup.exe'
            Start-Process -FilePath $installer -ArgumentList "modify --installPath `"$vsAny`" $workloads --passive --norestart" -Wait
        }
    } else {
        Install-WithWinget 'Microsoft.VisualStudio.2022.Community' 'Visual Studio 2022 Community (mit C++, mehrere GB)' `
            @('--override', "--passive --wait $workloads") | Out-Null
    }
    if (Test-Path $vswhere) {
        $vsWithCpp = & $vswhere -latest -products * -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath
    }
    if (-not $vsWithCpp) { Stop-Setup 'Visual Studio 2022 mit "Desktopentwicklung mit C++" und "Spieleentwicklung mit C++" wird gebraucht.' }
}
Write-Ok $vsWithCpp

# .NET Framework SDK (>= 4.6): UnrealBuildTool refuses to set up the editor target without it (SwarmInterface).
# UBT looks for KitsInstallationFolder under ...\Microsoft SDKs\NETFXSDK\<version>; check the same place.
function Test-NetFxSdk {
    foreach ($base in @('HKLM:\SOFTWARE\Microsoft\Microsoft SDKs\NETFXSDK', 'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Microsoft SDKs\NETFXSDK')) {
        if (-not (Test-Path $base)) { continue }
        foreach ($k in (Get-ChildItem $base -ErrorAction SilentlyContinue)) {
            $v = $null
            if (-not [version]::TryParse($k.PSChildName, [ref]$v) -or $v -lt [version]'4.6') { continue }
            $dir = (Get-ItemProperty -Path $k.PSPath -ErrorAction SilentlyContinue).KitsInstallationFolder
            if ($dir -and (Test-Path $dir)) { return $true }
        }
    }
    return $false
}
if (-not (Test-NetFxSdk)) {
    Install-WithWinget 'Microsoft.DotNet.Framework.DeveloperPack_4' '.NET Framework 4.8.1 Developer Pack (braucht Unreal zum Kompilieren)' | Out-Null
    if (-not (Test-NetFxSdk)) {
        Stop-Setup '.NET Framework SDK fehlt. Von https://dotnet.microsoft.com/download/dotnet-framework/net481 den "Developer Pack" installieren.'
    }
}
Write-Ok '.NET Framework SDK'

# --- 3. Python 3 + numpy/pillow ------------------------------------------------------------------------
Write-Step '3/7 Python 3'
$Python = Find-Python
if (-not $Python) {
    Install-WithWinget 'Python.Python.3.12' 'Python 3' | Out-Null
    $Python = Find-Python
    if (-not $Python) { Stop-Setup 'Python 3 wurde nicht gefunden. Von python.org installieren ("Add Python to PATH" anhaken).' }
}
Write-Ok $Python
& $Python -m pip install --user --quiet --disable-pip-version-check numpy pillow
if ($LASTEXITCODE -ne 0) { Stop-Setup 'pip konnte numpy/pillow nicht installieren.' }
Write-Ok 'numpy, pillow'

# --- 4. Blender ---------------------------------------------------------------------------------------
Write-Step '4/7 Blender'
$Blender = Find-Blender
if (-not $Blender) {
    Install-WithWinget 'BlenderFoundation.Blender' 'Blender' | Out-Null
    $Blender = Find-Blender
    if (-not $Blender) { Stop-Setup 'Blender wurde nicht gefunden. Von blender.org installieren.' }
}
Write-Ok $Blender

# --- 5. Art sources -----------------------------------------------------------------------------------
Write-Step '5/7 Texturen und 3D-Modelle erzeugen'
Push-Location $Root
try {
    & $Python 'Tools\Textures\fetch_polyhaven.py'
    if ($LASTEXITCODE -ne 0) { Stop-Setup 'Download der Teppich-Textur (Poly Haven) fehlgeschlagen (Meldung oben).' }
    & $Python 'Tools\Textures\generate_level0_textures.py'
    if ($LASTEXITCODE -ne 0) { Stop-Setup 'Texturen konnten nicht erzeugt werden.' }
    & $Blender --background --python 'Tools\Blender\export_level0_kit.py' -- 2>&1 |
        Tee-Object -FilePath (Join-Path $LogDir 'Blender.log') | Out-Host
    if (-not (Test-Path 'Art\Generated\Kit\SM_L0_Wall.fbx')) { Stop-Setup 'Blender hat die Modelle nicht exportiert (siehe Blender.log).' }
} finally { Pop-Location }
Write-Ok 'Art\Generated'

# --- 6. Compile ---------------------------------------------------------------------------------------
Write-Step '6/7 Spiel kompilieren (beim ersten Mal 5-15 Minuten)'
$buildBat = Join-Path $UE 'Engine\Build\BatchFiles\Build.bat'
$buildLog = Join-Path $LogDir 'Build.log'
& $buildBat BackroomsEditor Win64 Development "-Project=$Uproject" -WaitMutex 2>&1 | Tee-Object -FilePath $buildLog | Out-Host
if ($LASTEXITCODE -ne 0) {
    Write-Host ''
    Write-Host 'Die ersten Fehler:' -ForegroundColor Red
    Select-String -Path $buildLog -Pattern ': error |: fatal error |Unable to instantiate|Could not find|ERROR:|Result: Failed' |
        Select-Object -First 25 | ForEach-Object { Write-Host "  $($_.Line)" }
    Stop-Setup 'Das Kompilieren ist fehlgeschlagen. Das war beim allerersten Build erwartet. Schick Claude die Build.log.'
}
Write-Ok 'BackroomsEditor'

# --- 7. Unreal assets ---------------------------------------------------------------------------------
Write-Step '7/7 Unreal-Assets anlegen (der Editor oeffnet sich kurz; erster Start kompiliert Shader, kann dauern)'
$editor = Join-Path $UE 'Engine\Binaries\Win64\UnrealEditor.exe'
$assetScript = Join-Path $Root 'Tools\Unreal\setup_level0_assets.py'
Write-Host '  Render-Einstellungen in den Projekt-ini-Dateien:'
Show-RenderConfig
Write-Host '  (Raytracing wird zusaetzlich beim Start per Kommandozeile abgeschaltet.)'
$env:BACKROOMS_SETUP_QUIT = '1'
Start-Process -FilePath $editor -ArgumentList "`"$Uproject`" -ExecutePythonScript=`"$assetScript`" $RenderOverrides" -Wait
Remove-Item Env:\BACKROOMS_SETUP_QUIT
if (-not (Test-Path (Join-Path $Root 'Content\Maps\L_Level0_Test.umap'))) {
    Stop-Setup 'Die Map wurde nicht angelegt. Details stehen in Saved\Logs\Backrooms.log (nach "[Level0 setup]" suchen).'
}
Write-Ok 'Materialien, Kit und Map'

Set-Content -Path (Join-Path $Root 'Saved\SetupDone.txt') -Value (Get-Date -Format s)
Write-Host ''
Write-Host 'Fertig! Starte das Spiel mit Spielen.bat.' -ForegroundColor Green
Stop-Transcript | Out-Null
