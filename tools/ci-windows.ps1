#requires -Version 7.0
[CmdletBinding()]
param()
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
if (-not $IsWindows -or [Runtime.InteropServices.RuntimeInformation]::OSArchitecture -ne 'X64') {
    throw 'The Windows CI entry point requires native x64 Windows.'
}
$run = Join-Path (Get-Item -LiteralPath $env:RUNNER_TEMP).FullName ('arpg-win-' + [guid]::NewGuid().ToString('N'))
$null = New-Item -ItemType Directory -Path $run
try {
    $asset = 'Godot_v4.8-stable_win64.exe.zip'
    $sha = 'a7e86c1dcbf8a1846f5f26c3d35a2bdd222459b5fc74c52f13f4422941e38001'
    $download = Join-Path $run $asset
    $url = "https://github.com/godotengine/godot-builds/releases/download/4.8-stable/$asset"
    Invoke-WebRequest -Uri $url -OutFile $download -MaximumRetryCount 2 -TimeoutSec 120
    if ((Get-FileHash -LiteralPath $download -Algorithm SHA256).Hash -ne $sha) {
        throw 'Godot 4.8 Windows archive checksum mismatch; refusing to extract.'
    }
    $zip = [IO.Compression.ZipFile]::OpenRead($download)
    try {
        foreach ($name in 'Godot_v4.8-stable_win64_console.exe', 'Godot_v4.8-stable_win64.exe') {
            $entries = @($zip.Entries | Where-Object { $_.FullName -ceq $name })
            if ($entries.Count -ne 1 -or $entries[0].Length -le 0) { throw "Missing or duplicate editor binary: $name" }
            [IO.Compression.ZipFileExtensions]::ExtractToFile($entries[0], (Join-Path $run $name))
        }
    } finally { $zip.Dispose() }
    & (Join-Path $PSScriptRoot 'ci-source-smoke.ps1') -Godot (Join-Path $run 'Godot_v4.8-stable_win64_console.exe') -Scratch $run
    Write-Host 'WINDOWS NATIVE SOURCE + MOUNTED PCK PASS'
} finally {
    Remove-Item -LiteralPath $run -Recurse -Force
}
