param(
    [string]$QtPrefixPath = "",
    [string]$BuildDir = "build",
    [switch]$Run
)

$msysBin = 'D:\msys64\mingw64\bin'
$env:Path = "$msysBin;$env:Path"

Write-Host "Using MinGW bin: $msysBin"

$required = @('gcc','g++','cmake','ninja')
foreach ($t in $required) {
    if (-not (Get-Command $t -ErrorAction SilentlyContinue)) {
        Write-Error "$t not found in PATH. 请在 MSYS2 MinGW64 环境中安装对应包并重试。"
        exit 1
    }
}

$cc = Join-Path $msysBin 'gcc.exe'
$cxx = Join-Path $msysBin 'g++.exe'

$root = Get-Location
$buildPath = Join-Path $root $BuildDir
if (-not (Test-Path $buildPath)) { New-Item -ItemType Directory -Path $buildPath | Out-Null }
Set-Location $buildPath

$cmakeArgs = @('-G','Ninja',"-DCMAKE_C_COMPILER=$cc","-DCMAKE_CXX_COMPILER=$cxx")
if ($QtPrefixPath -ne '') { $cmakeArgs += "-DCMAKE_PREFIX_PATH=$QtPrefixPath" }
$cmakeArgs += '..'

Write-Host "Running cmake $($cmakeArgs -join ' ')"
$cmakeExe = (Get-Command cmake).Source
& $cmakeExe @cmakeArgs
if ($LASTEXITCODE -ne 0) { Write-Error 'cmake 配置失败'; exit $LASTEXITCODE }

Write-Host 'Building with ninja'
$ninjaExe = (Get-Command ninja).Source
& $ninjaExe
if ($LASTEXITCODE -ne 0) { Write-Error 'ninja 构建失败'; exit $LASTEXITCODE }

if ($Run.IsPresent) {
    $exe = Join-Path $buildPath 'QmlCppHelloWorld.exe'
    if (Test-Path $exe) {
        Write-Host "运行: $exe"
        & $exe
    } else {
        Write-Warning "未找到可执行文件: $exe"
    }
}

Set-Location $root
Write-Host '构建脚本完成'
