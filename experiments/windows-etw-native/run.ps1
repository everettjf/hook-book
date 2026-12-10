$ErrorActionPreference = 'Stop'

$vswhere = Join-Path ${env:ProgramFiles(x86)} 'Microsoft Visual Studio\Installer\vswhere.exe'
$installation = & $vswhere -latest -products '*' -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath
if ($LASTEXITCODE -ne 0 -or -not $installation) { throw 'MSVC x64 tools were not found.' }
$vcvars = Join-Path $installation 'VC\Auxiliary\Build\vcvars64.bat'
$source = Join-Path $PSScriptRoot '../windows-etw/main.c'

$os = Get-CimInstance Win32_OperatingSystem
$identity = [Security.Principal.WindowsPrincipal]::new([Security.Principal.WindowsIdentity]::GetCurrent())
$admin = $identity.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
Write-Output "os=$($os.Caption) version=$($os.Version) build=$($os.BuildNumber) arch=$($os.OSArchitecture)"
Write-Output "runner_image=$env:ImageOS image_version=$env:ImageVersion admin_token=$admin"

$scratch = Join-Path ([IO.Path]::GetTempPath()) ('hook-book-etw-' + [guid]::NewGuid())
New-Item -ItemType Directory -Path $scratch | Out-Null
Push-Location $scratch
try {
    $command = "call `"$vcvars`" && set WindowsSDKVersion && cl /std:c11 /W3 /O1 `"$source`" advapi32.lib /link /out:fixture.exe"
    & cmd.exe /d /c $command
    if ($LASTEXITCODE -ne 0) { throw "MSVC exited with $LASTEXITCODE." }

    foreach ($run in 1, 2) {
        Write-Output "run=$run"
        $lines = & .\fixture.exe
        $status = $LASTEXITCODE
        $lines | Write-Output
        Write-Output "fixture_exit=$status"
        if ($status -ne 0) { throw "ETW fixture exited with $status." }
        foreach ($expected in @(
            'marker=1 enabled=0 write_status=0',
            'marker=2 enabled=1 write_status=0',
            'marker=3 enabled=0 write_status=0',
            'stop_status=0 lost_events=0',
            'process_trace_status=0 close_trace_status=0 received=0,1,0',
            'unregister_status=0'
        )) {
            if ($expected -notin $lines) { throw "Missing trace evidence: $expected" }
        }
        Remove-Item -LiteralPath 'fixture.etl'
    }
} finally {
    Pop-Location
    [IO.Directory]::Delete($scratch, $true)
}
