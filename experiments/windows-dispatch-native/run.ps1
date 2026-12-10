$ErrorActionPreference = 'Stop'

$vswhere = Join-Path ${env:ProgramFiles(x86)} 'Microsoft Visual Studio\Installer\vswhere.exe'
$installation = & $vswhere -latest -products '*' -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath
if ($LASTEXITCODE -ne 0 -or -not $installation) { throw 'MSVC x64 tools were not found.' }
$vcvars = Join-Path $installation 'VC\Auxiliary\Build\vcvars64.bat'
$pe = Join-Path $PSScriptRoot '../windows-pe-binding'
$forwarder = Join-Path $PSScriptRoot 'forwarder.c'
$com = Join-Path $PSScriptRoot '../windows-com-dispatch/main.cpp'

$os = Get-CimInstance Win32_OperatingSystem
Write-Output "os=$($os.Caption) version=$($os.Version) build=$($os.BuildNumber) arch=$($os.OSArchitecture)"
Write-Output "runner_image=$env:ImageOS image_version=$env:ImageVersion"

$scratch = Join-Path ([IO.Path]::GetTempPath()) ('hook-book-dispatch-' + [guid]::NewGuid())
New-Item -ItemType Directory -Path $scratch | Out-Null
Push-Location $scratch
try {
    Write-Output 'fixture=pe-forwarder'
    $provider = "cl /std:c11 /W3 /O1 /LD `"$pe\provider.c`" /link /out:provider.dll"
    $facade = "link /dll /noentry /machine:x64 /def:`"$pe\forwarder.def`" /out:facade.dll /implib:facade.lib"
    $caller = "cl /std:c11 /W3 /O1 `"$forwarder`" facade.lib /link /out:forwarder.exe"
    & cmd.exe /d /c "call `"$vcvars`" && set WindowsSDKVersion && $provider && $facade && $caller && dumpbin /imports forwarder.exe > imports.txt && dumpbin /exports facade.dll > exports.txt"
    if ($LASTEXITCODE -ne 0) { throw "PE fixture build or inspection exited with $LASTEXITCODE." }
    $imports = Get-Content -LiteralPath 'imports.txt'
    $exports = Get-Content -LiteralPath 'exports.txt'
    $imports | Select-String '^\s*facade\.dll\s*$|\bbook_score$' | ForEach-Object { $_.Line.Trim() }
    $exports | Select-String 'book_score.*provider\.book_score' | ForEach-Object { $_.Line.Trim() }
    if (-not ($imports -match '^\s*facade\.dll\s*$') -or
        $imports -match '^\s*provider\.dll\s*$' -or
        -not ($imports -match '\bbook_score$') -or
        -not ($exports -match 'book_score.*provider\.book_score')) {
        throw 'The PE imports or forwarder do not match the expected topology.'
    }
    & .\forwarder.exe
    Write-Output "forwarder_exit=$LASTEXITCODE"
    if ($LASTEXITCODE -ne 0) { throw 'The native forwarder fixture failed.' }

    Write-Output 'fixture=com'
    & cmd.exe /d /c "call `"$vcvars`" && cl /std:c++17 /EHsc /W3 /Od `"$com`" ole32.lib uuid.lib /link /out:com.exe"
    if ($LASTEXITCODE -ne 0) { throw "COM fixture build exited with $LASTEXITCODE." }
    $lines = & .\com.exe
    $status = $LASTEXITCODE
    $lines | Write-Output
    Write-Output "com_exit=$status"
    if ($status -ne 0) { throw 'The native COM fixture failed.' }
    $expected = @(
        'apartment=STA deployment=in-process'
        'baseline=6 wrapped=6 direct=6 control=13 after_release=6'
        'canonical_identity=1 distinct_provider=1 unsupported=1 error_preserved=1'
        'provider_calls=5 wrapper_calls=2 wrapper_destroyed=1 provider_destroyed=1'
    )
    if (($lines -join "`n") -cne ($expected -join "`n")) { throw 'The COM evidence differs from the expected controls.' }
} finally {
    Pop-Location
    [IO.Directory]::Delete($scratch, $true)
}
