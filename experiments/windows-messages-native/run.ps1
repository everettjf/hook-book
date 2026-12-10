$ErrorActionPreference = 'Stop'

$vswhere = Join-Path ${env:ProgramFiles(x86)} 'Microsoft Visual Studio\Installer\vswhere.exe'
$installation = & $vswhere -latest -products '*' -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath
if ($LASTEXITCODE -ne 0 -or -not $installation) { throw 'MSVC x64 tools were not found.' }
$vcvars = Join-Path $installation 'VC\Auxiliary\Build\vcvars64.bat'
$queue = Join-Path $PSScriptRoot '../windows-message-hooks/main.c'
$window = Join-Path $PSScriptRoot '../windows-window-subclass/main.c'
$manifest = Join-Path $PSScriptRoot '../windows-window-subclass/fixture.manifest'

$os = Get-CimInstance Win32_OperatingSystem
Write-Output "os=$($os.Caption) version=$($os.Version) build=$($os.BuildNumber) arch=$($os.OSArchitecture)"
Write-Output "runner_image=$env:ImageOS image_version=$env:ImageVersion"

$scratch = Join-Path ([IO.Path]::GetTempPath()) ('hook-book-messages-' + [guid]::NewGuid())
New-Item -ItemType Directory -Path $scratch | Out-Null
Push-Location $scratch
try {
    $queueBuild = "cl /std:c11 /W3 /O1 `"$queue`" user32.lib /link /out:queue.exe"
    $windowBuild = "cl /std:c11 /W3 /O1 `"$window`" user32.lib comctl32.lib /link /out:window.exe /MANIFEST:EMBED /MANIFESTINPUT:`"$manifest`""
    & cmd.exe /d /c "call `"$vcvars`" && set WindowsSDKVersion && $queueBuild && $windowBuild && mt.exe -nologo -inputresource:window.exe;#1 -out:embedded.manifest"
    if ($LASTEXITCODE -ne 0) { throw "MSVC or manifest inspection exited with $LASTEXITCODE." }

    [xml]$xml = Get-Content -LiteralPath 'embedded.manifest' -Raw
    $controls = $xml.SelectNodes("//*[local-name()='dependentAssembly']/*[local-name()='assemblyIdentity']") |
        Where-Object { $_.name -eq 'Microsoft.Windows.Common-Controls' }
    if ($controls.Count -ne 1 -or $controls.version -ne '6.0.0.0') {
        throw 'The window sample is missing its Common Controls v6 manifest dependency.'
    }
    Write-Output 'embedded_common_controls=6.0.0.0'

    Write-Output 'fixture=queue'
    $lines = & .\queue.exe
    $status = $LASTEXITCODE
    $lines | Write-Output
    Write-Output "queue_exit=$status"
    $expected = @(
        'retrieved=1 first=1 second=1 unhooked=1 restored=1'
        'noremove_first=1 noremove_second=1 removal_order=21'
    )
    if ($status -ne 0 -or ($lines -join "`n") -cne ($expected -join "`n")) {
        throw 'The queue hook phases differ from the expected control.'
    }

    Write-Output 'fixture=window'
    $lines = & .\window.exe
    $status = $LASTEXITCODE
    $lines | Write-Output
    Write-Output "window_exit=$status"
    if ($status -ne 0 -or $lines -cne 'baseline=6 wrapped=7 sibling=6 control=13 restored=6 base=4 callback=1') {
        throw 'The owned-window subclass phases differ from the expected control.'
    }
} finally {
    Pop-Location
    [IO.Directory]::Delete($scratch, $true)
}
