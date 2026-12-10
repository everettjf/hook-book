$ErrorActionPreference = 'Stop'

$vswhere = Join-Path ${env:ProgramFiles(x86)} 'Microsoft Visual Studio\Installer\vswhere.exe'
$installation = & $vswhere -latest -products '*' -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath
if ($LASTEXITCODE -ne 0 -or -not $installation) { throw 'MSVC x64 tools were not found.' }
$vcvars = Join-Path $installation 'VC\Auxiliary\Build\vcvars64.bat'
$fixture = Join-Path $PSScriptRoot '../windows-delay-load'

$os = Get-CimInstance Win32_OperatingSystem
$identity = [Security.Principal.WindowsPrincipal]::new([Security.Principal.WindowsIdentity]::GetCurrent())
$admin = $identity.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
Write-Output "os=$($os.Caption) version=$($os.Version) build=$($os.BuildNumber) arch=$($os.OSArchitecture)"
Write-Output "runner_image=$env:ImageOS image_version=$env:ImageVersion admin_token=$admin"

$scratch = Join-Path ([IO.Path]::GetTempPath()) ('hook-book-delay-' + [guid]::NewGuid())
New-Item -ItemType Directory -Path $scratch | Out-Null
Push-Location $scratch
try {
    & cmd.exe /d /c "call `"$vcvars`" && set WindowsSDKVersion && cl /std:c11 /W3 /O2 /LD `"$fixture\provider.c`" /link /out:bookdelay.dll /implib:bookdelay.lib"
    if ($LASTEXITCODE -ne 0) { throw "Provider build exited with $LASTEXITCODE." }

    foreach ($supportsUnload in 0, 1) {
        Write-Output "build_unload=$supportsUnload"
        $option = if ($supportsUnload) { '/delay:unload' } else { '' }
        $program = "cl /std:c11 /W3 /O2 `"$fixture\main.c`" bookdelay.lib delayimp.lib /link /out:fixture.exe /delayload:bookdelay.dll $option"
        & cmd.exe /d /c "call `"$vcvars`" && $program && dumpbin /imports:bookdelay.dll fixture.exe > imports.txt"
        if ($LASTEXITCODE -ne 0) { throw "Fixture build or import inspection exited with $LASTEXITCODE." }
        $imports = Get-Content -LiteralPath 'imports.txt'
        $imports | Select-String 'delay load imports|^\s*bookdelay\.dll\s*$|\bbook_delay_score$|Unload Import Address Table' |
            ForEach-Object { $_.Line.Trim() }
        if (($imports -match '^\s*bookdelay\.dll\s*$').Count -ne 1 -or
            -not ($imports -match 'delay load imports') -or -not ($imports -match '\bbook_delay_score$')) {
            throw 'The delay import inspection did not find the expected provider and symbol.'
        }

        $lines = & .\fixture.exe
        $status = $LASTEXITCODE
        $lines | Write-Output
        Write-Output "fixture_exit=$status"
        if ($status -ne 0) { throw "The delay-load fixture exited with $status." }

        $expected = @(
            'before loaded=0 owner=caller'
            'first=6 loaded=1 owner=provider changed=1'
            'second=8 stable=1'
        )
        if ($supportsUnload) {
            $expected += @(
                'unload_result=1 loaded=0 restored=1'
                'third=10 loaded=1 owner=provider changed=1'
                'final_unload_result=1 loaded=0 restored=1'
            )
        } else {
            $expected += 'unload_result=0 loaded=1 restored=0'
        }
        if ($lines[0] -notmatch "^delay_directory_size=\d+ unload_iat_present=$supportsUnload$" -or
            ($lines[1..($lines.Count - 1)] -join "`n") -cne ($expected -join "`n")) {
            throw 'The observed delay-load phases differ from the expected controls.'
        }
    }
} finally {
    Pop-Location
    [IO.Directory]::Delete($scratch, $true)
}
