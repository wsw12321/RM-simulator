param([Parameter(Mandatory=$true)][string]$RunnerTemp)

$ErrorActionPreference = 'Stop'
$repo = (Get-Location).Path
$pin = '77dcf97d82cbfe4e4615475fa52ca03da645dbd8'
$work = Join-Path $RunnerTemp 'rm-experimental-template'
$engine = Join-Path $work 'godot-source'
$dist = Join-Path $work 'dist'
$editorRoot = Join-Path $work 'editor'
$editorHome = Join-Path $work 'editor-data'
$exeName = 'rmuc-tactics-lab-godot-windows-x86_64.exe'
$zipName = 'rmuc-tactics-lab-godot-windows-x86_64.zip'
New-Item -Force -ItemType Directory $work,$dist,$editorRoot,$editorHome | Out-Null

git clone --quiet --depth 1 --branch 4.3-stable https://github.com/godotengine/godot.git $engine
if ($LASTEXITCODE -ne 0) { throw 'Could not fetch the pinned Godot source' }
$head = (git -C $engine rev-parse HEAD).Trim()
if ($LASTEXITCODE -ne 0 -or $head -ne $pin) { throw "Unexpected Godot source commit $head" }
Write-Host "GODOT_TEMPLATE_SOURCE_OK $head"
python -m pip install --disable-pip-version-check --no-deps --only-binary=:all: 'SCons==4.8.1'
if ($LASTEXITCODE -ne 0) { throw 'Could not install pinned SCons 4.8.1' }
$env:RM_SCONS = (Get-Command scons.exe).Source
$env:RM_TEMPLATE_SOURCE = $engine

$programFilesX86 = [Environment]::GetEnvironmentVariable('ProgramFiles(x86)')
$vswhere = Join-Path $programFilesX86 'Microsoft Visual Studio\Installer\vswhere.exe'
$vs = (& $vswhere -latest -products '*' -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath | Select-Object -First 1)
if (-not $vs) { throw 'The runner has no verified x64 MSVC install' }
$env:RM_VSDEVCMD = Join-Path $vs 'Common7\Tools\VsDevCmd.bat'
if (-not (Test-Path -LiteralPath $env:RM_VSDEVCMD)) { throw 'VsDevCmd.bat not found' }
$batch = Join-Path $work 'compile-template.cmd'
@'
@echo off
call "%RM_VSDEVCMD%" -arch=x64 -host_arch=x64
if errorlevel 1 exit /b %errorlevel%
where cl.exe
if errorlevel 1 exit /b %errorlevel%
pushd "%RM_TEMPLATE_SOURCE%"
"%RM_SCONS%" platform=windows target=template_release arch=x86_64 use_mingw=no production=yes lto=none debug_symbols=no -j4
exit /b %errorlevel%
'@ | Set-Content -Encoding ascii -LiteralPath $batch
& cmd.exe /d /c $batch
if ($LASTEXITCODE -ne 0) { throw 'MSVC/no-LTO release template failed to build' }
$template = Join-Path $engine 'bin\godot.windows.template_release.x86_64.exe'
if (-not (Test-Path -LiteralPath $template)) { throw 'Expected release template binary not produced' }
Write-Host "GODOT_TEMPLATE_BUILD_OK sha256=$((Get-FileHash $template).Hash)"

# Use the unmodified official 4.3 editor to pack the same checkout's game data.
$release = 'https://github.com/godotengine/godot/releases/download/4.3-stable'
$editorName = 'Godot_v4.3-stable_win64.exe.zip'
$editorZip = Join-Path $work $editorName
# Published in the official 4.3-stable SHA512-SUMS.txt.
$expected = 'ad09b7e19949327700dfbe64e35880a2a08091c0751277f5cc21b915e5df9b4fe93fb43c50d6bdfb9d16b46168592491aa698e0d2dbe9f92132e163dd77b97e1'
Invoke-WebRequest -Uri "$release/$editorName" -OutFile $editorZip
if ((Get-FileHash -Algorithm SHA512 -LiteralPath $editorZip).Hash -ne $expected) { throw 'Official editor SHA512 mismatch' }
Expand-Archive -LiteralPath $editorZip -DestinationPath $editorRoot -Force
$editor = Get-ChildItem -LiteralPath $editorRoot -Filter 'Godot_v4.3-stable_win64_console.exe' -File -Recurse | Select-Object -First 1
if (-not $editor) { throw 'Official console editor executable missing' }
$version = & $editor.FullName --version
if ($LASTEXITCODE -ne 0 -or "$version" -notmatch '^4\.3\.stable\.official\.77dcf97d8') {
    throw "Unexpected official Godot editor identity: $version"
}
$env:APPDATA = $editorHome
$env:LOCALAPPDATA = Join-Path $work 'editor-cache'
$templates = Join-Path $editorHome 'Godot\export_templates\4.3.stable'
New-Item -Force -ItemType Directory $templates,$env:LOCALAPPDATA | Out-Null
Copy-Item -LiteralPath $template -Destination (Join-Path $templates 'windows_release_x86_64.exe')
$project = Join-Path $repo 'godot'
& $editor.FullName --headless --audio-driver Dummy --path $project --editor --import --quit
if ($LASTEXITCODE -ne 0) { throw 'Official editor could not import unmodified game resources' }
$exe = Join-Path $dist $exeName
$zip = Join-Path $dist $zipName
& $editor.FullName --headless --audio-driver Dummy --path $project --export-release 'Windows' $exe
if ($LASTEXITCODE -ne 0 -or -not (Test-Path -LiteralPath $exe)) { throw 'Experimental Windows export failed' }
Compress-Archive -LiteralPath $exe -DestinationPath $zip -Force
$exeHash = (Get-FileHash -Algorithm SHA256 -LiteralPath $exe).Hash.ToLowerInvariant()
$archiveHash = (Get-FileHash -Algorithm SHA256 -LiteralPath $zip).Hash.ToLowerInvariant()
@("$exeHash  $exeName", "$archiveHash  $zipName") | Set-Content -Encoding ascii -LiteralPath (Join-Path $dist 'SHA256SUMS.txt')
Write-Host "GODOT_EXPERIMENTAL_ZIP_CREATED sha256=$archiveHash"
