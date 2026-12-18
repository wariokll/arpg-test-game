#requires -Version 7.0
# Called with the verified console binary plus a private runner directory.
[CmdletBinding()]
param([Parameter(Mandatory)][string]$Godot, [Parameter(Mandatory)][string]$Scratch)
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$Godot = (Get-Item -LiteralPath $Godot).FullName
$Scratch = (Get-Item -LiteralPath $Scratch).FullName
$repo = (Get-Item -LiteralPath (Join-Path $PSScriptRoot '..')).FullName
$staging = (New-Item -ItemType Directory -Path (Join-Path $Scratch 'source')).FullName
$game = Join-Path $staging 'game'
# Keep the profile and ledger outside the source parent; the game's save guard requires this.
# Work in a clean source copy; editor import never mutates the checkout.
Copy-Item -Recurse -LiteralPath (Join-Path $repo 'game') -Destination $game
$profileDir = Join-Path $Scratch 'profile'
$childEnv = @{
    HOME=$profileDir; USERPROFILE=$profileDir; APPDATA=(Join-Path $profileDir 'Roaming')
    LOCALAPPDATA=(Join-Path $profileDir 'Local'); TEMP=(Join-Path $Scratch 'tmp'); TMP=(Join-Path $Scratch 'tmp')
    XDG_CONFIG_HOME=(Join-Path $profileDir 'config'); XDG_CACHE_HOME=(Join-Path $profileDir 'cache')
    XDG_DATA_HOME=(Join-Path $profileDir 'data')
}
foreach ($dir in ($childEnv.Values | Sort-Object -Unique)) { $null = [IO.Directory]::CreateDirectory($dir) }

function Probe([string]$label, [string[]]$argv, [string]$marker = '') {
    $si = [Diagnostics.ProcessStartInfo]::new()
    $si.FileName = $Godot
    $si.WorkingDirectory = $Scratch
    $si.UseShellExecute = $false
    $si.RedirectStandardOutput = $true
    $si.RedirectStandardError = $true
    $si.StandardOutputEncoding = $si.StandardErrorEncoding = [Text.UTF8Encoding]::new($false)
    # No Git credentials, tokens or workflow control files are passed to game scripts.
    $si.Environment.Clear()
    foreach ($k in 'SystemRoot','WINDIR','SystemDrive','ComSpec','Path','PATHEXT','OS','NUMBER_OF_PROCESSORS','PROCESSOR_ARCHITECTURE','LANG') {
        $v = [Environment]::GetEnvironmentVariable($k)
        if ($v) { $si.Environment[$k] = $v }
    }
    foreach ($kv in $childEnv.GetEnumerator()) { $si.Environment[$kv.Key] = $kv.Value }
    foreach ($arg in $argv) { $si.ArgumentList.Add($arg) }
    $p = [Diagnostics.Process]::new()
    $p.StartInfo = $si
    try {
        if (-not $p.Start()) { throw "Cannot start $label" }
        $stdout = $p.StandardOutput.ReadToEndAsync()
        $stderr = $p.StandardError.ReadToEndAsync()
        if (-not $p.WaitForExit(120000)) {
            try { $p.Kill($true) } catch { Write-Warning "Could not stop $label process tree: $_" }
            throw "$label exceeded 120 seconds"
        }
        $out = $stdout.GetAwaiter().GetResult()
        $err = $stderr.GetAwaiter().GetResult()
        $exitCode = $p.ExitCode
    } finally { $p.Dispose() }
    $lines = @(($out + "`n" + $err) -split '\r?\n' | ForEach-Object { ($_ -replace '\x1b\[[0-9;]*m','').TrimEnd() })
    Write-Host "[$label] exit=$exitCode"
    foreach ($line in $lines) { if ($line) { Write-Host "[$label] $line" } }
    if ($exitCode -ne 0) { throw "$label exited $exitCode" }
    if ($lines -match '^\s*(?:SCRIPT ERROR|ERROR):') { throw "$label reported engine/script errors" }
    if ($marker -and -not ($lines -cmatch $marker)) { throw "$label missing success marker: $marker" }
}

$bootstrap = Join-Path $repo 'tests/bootstrap.gd'
$hostTest = Join-Path $repo 'tests/host_expedition.gd'
$resumeTest = Join-Path $repo 'tests/battle_resume.gd'
$pack = Join-Path $Scratch 'windows smoke.pck'
Probe version @('--version') '^4\.8\.stable\.official\.6b1d9928d$'
Probe import @('--headless','--path',$game,'--editor','--import','--quit')
Probe quiet-excavation @('--headless','--path',$game,'--script','res://training/quiet_excavation/launch.gd','--','--check') '^QUIET PLAYABLE [1-9][0-9]* 0 paid=6 lift=9foreach ($mode in 'raw','pack') {
    if ($mode -eq 'raw') {
        $project = @('--headless','--path',$game)
    } else {
        Probe export @('--headless','--path',$game,'--export-pack','Windows pack smoke',$pack)
        if ((Get-Item -LiteralPath $pack).Length -le 0) { throw 'Empty Windows smoke PCK' }
        $project = @('--headless','--main-pack',$pack)
    }
    $ledger = (New-Item -ItemType Directory -Path (Join-Path $Scratch "$mode ledger")).FullName.Replace('\','/')
    Probe "$mode-bootstrap" ($project + @('--script',$bootstrap)) '^BOOTSTRAP PASS$'
    Probe "$mode-host" ($project + @('--script',$hostTest,'--',$ledger)) '^HOST EXPEDITION checks=[1-9][0-9]* failures=0 ticks=[1-9][0-9]*$'
    # Explicit, separate processes; share only a temporary profile for one mode.
    $resumeLedger = (New-Item -ItemType Directory -Path (Join-Path $Scratch "$mode battle resume ledger")).FullName.Replace('\','/')
    Probe "$mode-battle-checkpoint" ($project + @('--script',$resumeTest,'--',$resumeLedger,'prepare_clean')) '^BATTLE RESUME PASS prepare_clean$'
    Probe "$mode-battle-resume" ($project + @('--script',$resumeTest,'--',$resumeLedger,'resume_clean')) '^BATTLE RESUME PASS resume_clean$'
    foreach ($case in 'pixel_hud','pixel_folio','pixel_scroll','pixel_signature_ui','pixel_signature_live_hud') {
        $uiLedger=(New-Item -ItemType Directory -Path (Join-Path $Scratch "$mode $case")).FullName.Replace('\','/')
        Probe "$mode-$case" ($project + @('--script',(Join-Path $repo "tests/$case.gd"),'--',$uiLedger)) '^PIXEL (HUD|FOLIO|SCROLL|SIGNATURE UI|SIGNATURE LIVE) checks=[1-9][0-9]* failures=0$'
    }
    $fanLedger=(New-Item -ItemType Directory -Path (Join-Path $Scratch "$mode fan drill")).FullName.Replace('\','/')
    Probe "$mode-fan-drill" ($project + @('--script',(Join-Path $repo 'tests/fan_drill.gd'),'--',$fanLedger)) '^FAN DRILL checks=[1-9][0-9]* failures=0$'
    $campPracticeLedger=(New-Item -ItemType Directory -Path (Join-Path $Scratch "$mode camp practice")).FullName.Replace('\','/')
    Probe "$mode-camp-practice" ($project + @('--script',(Join-Path $repo 'tests/camp_practice_routes.gd'),'--',$campPracticeLedger)) '^CAMP PRACTICE checks=[1-9][0-9]* failures=0$'
    $effectsLedger=(New-Item -ItemType Directory -Path (Join-Path $Scratch "$mode effects")).FullName.Replace('\','/')
    Probe "$mode-visual-effects" ($project + @('--script',(Join-Path $repo 'tests/visual_effects.gd'),'--',$effectsLedger)) '^VISUAL EFFECTS checks=[1-9][0-9]* failures=0$'
    # Use distinct app-data for this pair of independent profile launches;
    # neither settings nor their test artifacts belong to a supplied ledger.
    $prefsRoot=(New-Item -ItemType Directory -Path (Join-Path $Scratch "$mode preferences profile")).FullName
    $oldAppData=$childEnv.APPDATA
    $oldXdgData=$childEnv.XDG_DATA_HOME
    try {
        $childEnv.APPDATA=$prefsRoot
        $childEnv.XDG_DATA_HOME=$prefsRoot
        $childEnv.ARPG_PREF_TEST_ROOT=$prefsRoot
        foreach ($prefsPhase in 'write','read','broken') {
            Probe "$mode-visual-prefs-$prefsPhase" ($project + @('--script',(Join-Path $repo 'tests/visual_preferences.gd'),'--',$prefsPhase)) "^VISUAL PREFS $prefsPhase checks=[1-9][0-9]* failures=0$"
        }
    } finally {
        $childEnv.APPDATA=$oldAppData
        $childEnv.XDG_DATA_HOME=$oldXdgData
        $childEnv.Remove('ARPG_PREF_TEST_ROOT')
    }
}

foreach ($mode in 'raw','pack') {
    if ($mode -eq 'raw') {
        $project = @('--headless','--path',$game)
    } else {
        Probe export @('--headless','--path',$game,'--export-pack','Windows pack smoke',$pack)
        if ((Get-Item -LiteralPath $pack).Length -le 0) { throw 'Empty Windows smoke PCK' }
        $project = @('--headless','--main-pack',$pack)
    }
    $ledger = (New-Item -ItemType Directory -Path (Join-Path $Scratch "$mode ledger")).FullName.Replace('\','/')
    Probe "$mode-bootstrap" ($project + @('--script',$bootstrap)) '^BOOTSTRAP PASS$'
    Probe "$mode-host" ($project + @('--script',$hostTest,'--',$ledger)) '^HOST EXPEDITION checks=[1-9][0-9]* failures=0 ticks=[1-9][0-9]*$'
    # Explicit, separate processes; share only a temporary profile for one mode.
    $resumeLedger = (New-Item -ItemType Directory -Path (Join-Path $Scratch "$mode battle resume ledger")).FullName.Replace('\','/')
    Probe "$mode-battle-checkpoint" ($project + @('--script',$resumeTest,'--',$resumeLedger,'prepare_clean')) '^BATTLE RESUME PASS prepare_clean$'
    Probe "$mode-battle-resume" ($project + @('--script',$resumeTest,'--',$resumeLedger,'resume_clean')) '^BATTLE RESUME PASS resume_clean$'
    foreach ($case in 'pixel_hud','pixel_folio','pixel_scroll','pixel_signature_ui','pixel_signature_live_hud') {
        $uiLedger=(New-Item -ItemType Directory -Path (Join-Path $Scratch "$mode $case")).FullName.Replace('\','/')
        Probe "$mode-$case" ($project + @('--script',(Join-Path $repo "tests/$case.gd"),'--',$uiLedger)) '^PIXEL (HUD|FOLIO|SCROLL|SIGNATURE UI|SIGNATURE LIVE) checks=[1-9][0-9]* failures=0$'
    }
    $fanLedger=(New-Item -ItemType Directory -Path (Join-Path $Scratch "$mode fan drill")).FullName.Replace('\','/')
    Probe "$mode-fan-drill" ($project + @('--script',(Join-Path $repo 'tests/fan_drill.gd'),'--',$fanLedger)) '^FAN DRILL checks=[1-9][0-9]* failures=0$'
    $campPracticeLedger=(New-Item -ItemType Directory -Path (Join-Path $Scratch "$mode camp practice")).FullName.Replace('\','/')
    Probe "$mode-camp-practice" ($project + @('--script',(Join-Path $repo 'tests/camp_practice_routes.gd'),'--',$campPracticeLedger)) '^CAMP PRACTICE checks=[1-9][0-9]* failures=0$'
    $effectsLedger=(New-Item -ItemType Directory -Path (Join-Path $Scratch "$mode effects")).FullName.Replace('\','/')
    Probe "$mode-visual-effects" ($project + @('--script',(Join-Path $repo 'tests/visual_effects.gd'),'--',$effectsLedger)) '^VISUAL EFFECTS checks=[1-9][0-9]* failures=0$'
    # Use distinct app-data for this pair of independent profile launches;
    # neither settings nor their test artifacts belong to a supplied ledger.
    $prefsRoot=(New-Item -ItemType Directory -Path (Join-Path $Scratch "$mode preferences profile")).FullName
    $oldAppData=$childEnv.APPDATA
    $oldXdgData=$childEnv.XDG_DATA_HOME
    try {
        $childEnv.APPDATA=$prefsRoot
        $childEnv.XDG_DATA_HOME=$prefsRoot
        $childEnv.ARPG_PREF_TEST_ROOT=$prefsRoot
        foreach ($prefsPhase in 'write','read','broken') {
            Probe "$mode-visual-prefs-$prefsPhase" ($project + @('--script',(Join-Path $repo 'tests/visual_preferences.gd'),'--',$prefsPhase)) "^VISUAL PREFS $prefsPhase checks=[1-9][0-9]* failures=0$"
        }
    } finally {
        $childEnv.APPDATA=$oldAppData
        $childEnv.XDG_DATA_HOME=$oldXdgData
        $childEnv.Remove('ARPG_PREF_TEST_ROOT')
    }
}
