$ErrorActionPreference = 'Stop'

$vswhere = Join-Path ${env:ProgramFiles(x86)} 'Microsoft Visual Studio\Installer\vswhere.exe'
$installation = & $vswhere -latest -products '*' -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath
if ($LASTEXITCODE -ne 0 -or -not $installation) { throw 'MSVC x64 tools were not found.' }
$vcvars = Join-Path $installation 'VC\Auxiliary\Build\vcvars64.bat'
$veh = Join-Path $PSScriptRoot '../windows-veh/main.c'
$debug = Join-Path $PSScriptRoot '../windows-debug-events/main.c'

$os = Get-CimInstance Win32_OperatingSystem
$identity = [Security.Principal.WindowsPrincipal]::new([Security.Principal.WindowsIdentity]::GetCurrent())
$admin = $identity.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
Write-Output "os=$($os.Caption) version=$($os.Version) build=$($os.BuildNumber) arch=$($os.OSArchitecture)"
Write-Output "runner_image=$env:ImageOS image_version=$env:ImageVersion admin_token=$admin"

$scratch = Join-Path ([IO.Path]::GetTempPath()) ('hook-book-exception-' + [guid]::NewGuid())
New-Item -ItemType Directory -Path $scratch | Out-Null
Push-Location $scratch
try {
    & cmd.exe /d /c "call `"$vcvars`" && set WindowsSDKVersion && cl /std:c11 /W3 /O1 `"$veh`" /link /out:veh.exe && cl /std:c11 /W3 /O1 `"$debug`" /link /out:debug.exe"
    if ($LASTEXITCODE -ne 0) { throw "MSVC exited with $LASTEXITCODE." }

    Write-Output 'fixture=veh'
    & cmd.exe /d /c 'veh.exe > veh.txt 2>&1'
    $status = $LASTEXITCODE
    $lines = Get-Content -LiteralPath 'veh.txt'
    $lines | Write-Output
    Write-Output "fixture_exit=$status"
    if ($status -ne 0 -or 'observer=0,1,1 completed=3' -notin $lines) {
        throw 'The vectored handler control failed.'
    }

    Write-Output 'fixture=debug'
    & cmd.exe /d /c 'debug.exe > debug.txt 2>&1'
    $status = $LASTEXITCODE
    $lines = Get-Content -LiteralPath 'debug.txt'
    $lines | Write-Output
    Write-Output "fixture_exit=$status"
    if ($status -ne 0) { throw "The debugger fixture exited with $status." }

    $expected = @(
        'child mode=plain returned=2 callback_counts=1,2 removed=1'
        'parent mode=plain process_signaled=1 child_exit=0'
        'debug marker=1 first_chance=1 initial_thread=1 disposition=DBG_CONTINUE'
        'debug marker=2 first_chance=1 initial_thread=1 disposition=DBG_EXCEPTION_NOT_HANDLED'
        'child mode=debug returned=2 callback_counts=0,1 removed=1'
        'debug handled=1 passed=1 last_chance=0 exit_event=0'
        'parent mode=debug process_signaled=1 child_exit=0'
        'child mode=plain returned=2 callback_counts=1,2 removed=1'
        'parent mode=plain process_signaled=1 child_exit=0'
    )
    if (($lines -join "`n") -cne ($expected -join "`n")) {
        throw 'The debugger and process traces do not match the expected sequence.'
    }
} finally {
    Pop-Location
    [IO.Directory]::Delete($scratch, $true)
}
