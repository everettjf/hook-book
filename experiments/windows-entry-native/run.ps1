param([Parameter(Mandatory)][string]$MinHookDirectory)

$ErrorActionPreference = 'Stop'

$source = (Resolve-Path -LiteralPath $MinHookDirectory).Path
$revision = & git -C $source rev-parse HEAD
if ($LASTEXITCODE -ne 0 -or $revision -cne 'c3fcafdc10146beb5919319d0683e44e3c30d537') {
    throw 'The fixture requires the recorded MinHook v1.3.4 revision.'
}
$changes = & git -C $source status --porcelain --untracked-files=no
if ($LASTEXITCODE -ne 0 -or $changes) { throw 'The MinHook checkout has pending tracked changes.' }

$vswhere = Join-Path ${env:ProgramFiles(x86)} 'Microsoft Visual Studio\Installer\vswhere.exe'
$installation = & $vswhere -latest -products '*' -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath
if ($LASTEXITCODE -ne 0 -or -not $installation) { throw 'MSVC x64 tools were not found.' }
$vcvars = Join-Path $installation 'VC\Auxiliary\Build\vcvars64.bat'
$fixture = Join-Path $PSScriptRoot '../windows-entry-detour'

$os = Get-CimInstance Win32_OperatingSystem
$identity = [Security.Principal.WindowsPrincipal]::new([Security.Principal.WindowsIdentity]::GetCurrent())
$admin = $identity.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
Write-Output "os=$($os.Caption) version=$($os.Version) build=$($os.BuildNumber) arch=$($os.OSArchitecture)"
Write-Output "runner_image=$env:ImageOS image_version=$env:ImageVersion admin_token=$admin"
Write-Output "MinHook v1.3.4 $revision"

$scratch = Join-Path ([IO.Path]::GetTempPath()) ('hook-book-entry-' + [guid]::NewGuid())
New-Item -ItemType Directory -Path $scratch | Out-Null
Push-Location $scratch
try {
    $implementations = 'buffer', 'hook', 'trampoline', 'hde/hde64' |
        ForEach-Object { '"{0}\src\{1}.c"' -f $source, $_ }
    & cmd.exe /d /c "call `"$vcvars`" && set WindowsSDKVersion && cl /W3 /O2 /c /I`"$source\include`" $($implementations -join ' ')"
    if ($LASTEXITCODE -ne 0) { throw "MinHook build exited with $LASTEXITCODE." }

    foreach ($optimization in '/Od', '/O2') {
        Write-Output "optimization=$optimization"
        $provider = "cl /std:c11 /W3 $optimization /LD `"$fixture\provider.c`" /link /out:bookprovider.dll /implib:bookprovider.lib"
        $program = "cl /std:c11 /W3 $optimization /I`"$source\include`" `"$fixture\main.c`" buffer.obj hook.obj trampoline.obj hde64.obj bookprovider.lib /link /out:fixture.exe"
        & cmd.exe /d /c "call `"$vcvars`" && $provider && $program && dumpbin /imports:bookprovider.dll fixture.exe > imports.txt"
        if ($LASTEXITCODE -ne 0) { throw "Fixture build or import inspection exited with $LASTEXITCODE." }
        $imports = Get-Content -LiteralPath 'imports.txt'
        $imports | Select-String 'bookprovider\.dll|\bbook_score$' | ForEach-Object { $_.Line.Trim() }
        if (-not ($imports -match '\bbook_score$')) { throw 'The expected DLL import is missing.' }

        $lines = & .\fixture.exe
        $status = $LASTEXITCODE
        $lines | Write-Output
        Write-Output "fixture_exit=$status"
        if ($status -ne 0) { throw "The detour fixture exited with $status." }
        $expected = @(
            'baseline imported=6 resolved=6 control=13 wrapper_calls=0 provider_calls=2'
            'enabled imported=7 resolved=7 control=13 wrapper_calls=2 provider_calls=4'
            'disabled imported=6 resolved=6 control=13 wrapper_calls=2 provider_calls=6'
            'entry_changed=1 entry_restored=1'
        )
        if (($lines -join "`n") -cne ($expected -join "`n")) { throw 'The fixture output differs from the expected phase controls.' }

        $sehProvider = "cl /std:c11 /W3 $optimization /LD `"$PSScriptRoot\seh-provider.c`" /link /out:bookseh.dll /implib:bookseh.lib"
        $sehProgram = "cl /std:c11 /W3 $optimization /I`"$source\include`" `"$PSScriptRoot\seh.c`" buffer.obj hook.obj trampoline.obj hde64.obj bookseh.lib /link /out:seh.exe"
        & cmd.exe /d /c "call `"$vcvars`" && $sehProvider && $sehProgram"
        if ($LASTEXITCODE -ne 0) { throw "SEH fixture build exited with $LASTEXITCODE." }

        $sehLines = & .\seh.exe
        $sehStatus = $LASTEXITCODE
        $sehLines | Write-Output
        Write-Output "seh_fixture_exit=$sehStatus"
        if ($sehStatus -ne 0) { throw "The SEH detour fixture exited with $sehStatus." }
        $sehExpected = @(
            'seh_baseline normal=6 caught=1 filter_before_unwind=1 provider_unwind=1 wrapper_entries=0 wrapper_unwind=0 provider_before_wrapper=0'
            'seh_enabled normal=7 caught=1 filter_before_unwind=1 provider_unwind=1 wrapper_entries=2 wrapper_unwind=1 provider_before_wrapper=1'
            'seh_disabled normal=6 caught=1 filter_before_unwind=1 provider_unwind=1 wrapper_entries=0 wrapper_unwind=0 provider_before_wrapper=0'
            'seh_entry_changed=1 seh_entry_restored=1'
        )
        if (($sehLines -join "`n") -cne ($sehExpected -join "`n")) {
            throw 'The SEH fixture output differs from the expected phase controls.'
        }
    }
} finally {
    Pop-Location
    [IO.Directory]::Delete($scratch, $true)
}
