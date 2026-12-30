#-----------------------------------------------------------------------------
# defender-web/build.ps1
# Self-contained Windows build for the native Defender WebAssembly port.
#
# Fetches Emscripten into an external cache directory when it is not already
# available. Set DEFENDER_EMSDK to reuse an existing emsdk checkout, or
# DEFENDER_EMSDK_VERSION to pin a different Emscripten release.
#-----------------------------------------------------------------------------
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'

$here = Split-Path -Parent $MyInvocation.MyCommand.Path
$repo = Split-Path -Parent $here
$src  = Join-Path $repo 'defender-NeXT\src'
$dist = Join-Path $here 'dist'

$cache = if ($env:DEFENDER_TOOLS) { $env:DEFENDER_TOOLS } else { Join-Path $env:LOCALAPPDATA 'DefenderWeb\toolchain' }
$emsdk = if ($env:DEFENDER_EMSDK) { $env:DEFENDER_EMSDK } else { Join-Path $cache 'emsdk' }
$version = if ($env:DEFENDER_EMSDK_VERSION) { $env:DEFENDER_EMSDK_VERSION } else { '7.0.0' }
$emcc = Join-Path (Join-Path $emsdk 'upstream\emscripten') 'emcc.exe'

if (-not (Test-Path $emcc)) {
    Write-Host "Emscripten not found; fetching SDK $version into $emsdk"
    New-Item -ItemType Directory -Force -Path $cache | Out-Null
    if (-not (Test-Path (Join-Path $emsdk '.git'))) {
        git clone --depth 1 https://github.com/emscripten-core/emsdk.git $emsdk
        if ($LASTEXITCODE -ne 0) { throw 'Could not clone emsdk.' }
    }
    Push-Location $emsdk
    try {
        python emsdk.py install $version
        if ($LASTEXITCODE -ne 0) { throw "Could not install Emscripten $version." }
        python emsdk.py activate $version
        if ($LASTEXITCODE -ne 0) { throw "Could not activate Emscripten $version." }
    } finally {
        Pop-Location
    }
}

# emcc needs its bundled node/python; emsdk records them next to emcc.
$env:EMSDK = $emsdk
$upstream = Join-Path $emsdk 'upstream'
if (Test-Path (Join-Path $upstream 'emscripten')) {
    $env:EMSDK_PYTHON = Join-Path (Join-Path $emsdk 'python') '3.13.3_64bit\python.exe'
    if (Test-Path $env:EMSDK_PYTHON) { $env:PATH = (Split-Path $env:EMSDK_PYTHON) + ';' + $env:PATH }
    $node = Get-ChildItem (Join-Path $emsdk 'node') -Directory -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($node) { $env:PATH = $node.FullName + ';' + $env:PATH }
}

if (Test-Path $dist) { Remove-Item -Recurse -Force $dist }
$distAssets = Join-Path $dist 'assets'
New-Item -ItemType Directory -Force -Path $distAssets | Out-Null

# Title art and site icon used by shell.html and by the landing page.
Copy-Item (Join-Path $repo 'web\assets\defender-logo.png') (Join-Path $distAssets 'defender-logo.png') -Force
Copy-Item (Join-Path $repo 'web\assets\favicon.png')     (Join-Path $distAssets 'favicon.png') -Force
Copy-Item (Join-Path $repo 'web\assets\favicon-180.png') (Join-Path $distAssets 'favicon-180.png') -Force
Copy-Item (Join-Path $repo 'web\assets\favicon.ico')     (Join-Path $distAssets 'favicon.ico') -Force

$sources = @(
    (Join-Path $src 'blit.c'),
    (Join-Path $src 'demo.c'),
    (Join-Path $src 'entry.c'),
    (Join-Path $src 'front.c'),
    (Join-Path $src 'hud.c'),
    (Join-Path $src 'intro.c'),
    (Join-Path $src 'match.c'),
    (Join-Path $src 'player.c'),
    (Join-Path $src 'scanner.c'),
    (Join-Path $src 'scores.c'),
    (Join-Path $src 'text.c'),
    (Join-Path $src 'world.c'),
    (Join-Path $here 'src\web_gfx.c'),
    (Join-Path $here 'src\web_main.c'),
    (Join-Path $here 'src\web_audio.c'),
    (Join-Path $here 'src\web_wave.c')
)

$args = @(
    '-O2', '-std=gnu11', '-DMAXPATHLEN=4096',
    '-I', $src,
    '-I', (Join-Path $here 'include'),
    '-I', (Join-Path $here 'src'),
    '-sALLOW_MEMORY_GROWTH=1',
    '-sINITIAL_MEMORY=67108864',
    '-sSTACK_SIZE=1048576',
    '-sFORCE_FILESYSTEM=1',
    '-sEXPORTED_RUNTIME_METHODS=FS',
    '-sENVIRONMENT=web',
    '-sEXIT_RUNTIME=0',
    '--preload-file', ((Join-Path $src 'sounds') + '@sounds'),
    '--shell-file', (Join-Path $here 'shell.html'),
    '-o', (Join-Path $dist 'index.html')
) + $sources

Write-Host "Building Defender WebAssembly -> $dist"
& $emcc @args
if ($LASTEXITCODE -ne 0) { throw 'emcc failed.' }

Write-Host "Built $dist"
Get-ChildItem $dist -File | ForEach-Object { Write-Host ("  {0}  {1:N0} bytes" -f $_.Name, $_.Length) }
