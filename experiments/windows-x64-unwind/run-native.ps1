$ErrorActionPreference = 'Stop'
$fixture = $PSScriptRoot
$vswhere = Join-Path ${env:ProgramFiles(x86)} 'Microsoft Visual Studio\Installer\vswhere.exe'
$installation = & $vswhere -latest -products '*' -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath
if ($LASTEXITCODE -ne 0 -or -not $installation) { throw 'MSVC x64 tools were not found.' }
$vcvars = Join-Path $installation 'VC\Auxiliary\Build\vcvars64.bat'

$os = Get-CimInstance Win32_OperatingSystem
Write-Output "os=$($os.Caption) version=$($os.Version) build=$($os.BuildNumber) arch=$($os.OSArchitecture)"
Write-Output "runner_image=$env:ImageOS image_version=$env:ImageVersion"

$scratch = Join-Path ([IO.Path]::GetTempPath()) ('hook-book-unwind-' + [guid]::NewGuid())
New-Item -ItemType Directory -Path $scratch | Out-Null
Push-Location $scratch
try {
    $assemble = "clang --target=x86_64-pc-windows-msvc -c `"$fixture\frame.S`" -o frame.obj"
    $program = "cl /std:c11 /W3 /O1 `"$fixture\main.c`" frame.obj /link /out:unwind.exe"
    $assembleLive = "clang --target=x86_64-pc-windows-msvc -c `"$fixture\live-frame.S`" -o live-frame.obj"
    $liveProgram = "cl /std:c11 /W3 /O1 `"$fixture\live.c`" live-frame.obj /link /out:live.exe"
    & cmd.exe /d /c "call `"$vcvars`" && set WindowsSDKVersion && clang --version && $assemble && $program && $assembleLive && $liveProgram"
    if ($LASTEXITCODE -ne 0) { throw "Unwind fixture build exited with $LASTEXITCODE." }

    $object = & llvm-readobj --unwind frame.obj
    if ($LASTEXITCODE -ne 0) { throw 'COFF unwind inspection failed.' }
    $object | Write-Output
    foreach ($pattern in 'StartAddress: book_static_frame', 'PrologSize: 5', '0x05: ALLOC_SMALL size=32', '0x01: PUSH_NONVOL reg=RBX') {
        if (-not ($object -match [regex]::Escape($pattern))) { throw "Missing metadata: $pattern" }
    }
    if (@($object -match '^  RuntimeFunction \{').Count -ne 1) {
        throw 'Expected one static unwind record in the fixture object.'
    }

    $lines = & .\unwind.exe
    $status = $LASTEXITCODE
    $lines | Write-Output
    Write-Output "fixture_exit=$status"
    if ($status -ne 0) { throw "Unwind fixture exited with $status." }
    $expected = @(
        'ordinary calls: leaf=6 static_frame=6 registered_frame=6'
        'static frame table=present leaf table=absent'
        'entry caller_ip=1 caller_sp=1 rbx=1'
        'after_push caller_ip=1 caller_sp=1 rbx=1'
        'body caller_ip=1 caller_sp=1 rbx=1'
        'epilog caller_ip=1 caller_sp=1 rbx=1'
        'registered_body caller_ip=1 caller_sp=1 rbx=1'
        'private_sample lookup: before=absent registered=present removed=absent read_only=1 restored_result=6'
    )
    foreach ($control in $expected) {
        if ($lines -cnotcontains $control) { throw "Missing control: $control" }
    }
    if (-not ($lines -cmatch '^in_image_gap registration=success lookup=(present|absent)$')) {
        throw 'The fixture did not report its in-image lookup.'
    }
    $live = & .\live.exe
    $status = $LASTEXITCODE
    $live | Write-Output
    Write-Output "live_fixture_exit=$status"
    if ($status -ne 0) { throw "Live fixture exited with $status." }
    $liveControls = @(
        'live caller reconstruction: frames=2 caller_ip=1 caller_sp=1 rbx=1'
        'live normal return: result=6 captures=1'
    )
    foreach ($control in $liveControls) {
        if ($live -cnotcontains $control) { throw "Missing live control: $control" }
    }
} finally {
    Pop-Location
    [IO.Directory]::Delete($scratch, $true)
}
