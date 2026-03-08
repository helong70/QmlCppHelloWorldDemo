param(
    [string]$MainQml = "qml\Main.qml",
    [string]$QmlRoot = "qml",
    [string]$ExePath = "build\QmlCppHelloWorld.exe",
    [string]$OutDir = "dist_min",
    [string]$MsysBin = "D:\msys64\mingw64\bin",
    [string]$QtShare = "D:\msys64\mingw64\share\qt6",
    [switch]$CleanOutDir
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

function Ensure-Dir([string]$path) {
    if (-not (Test-Path $path)) {
        New-Item -ItemType Directory -Path $path | Out-Null
    }
}

function Find-Objdump([string]$binDir) {
    $obj = Join-Path $binDir "objdump.exe"
    if (Test-Path $obj) { return $obj }
    $cmd = Get-Command objdump -ErrorAction SilentlyContinue
    if ($cmd) { return $cmd.Source }
    throw "未找到 objdump.exe，请确认 MSYS2 MinGW64 已安装。"
}

function Get-DllDependencies([string]$filePath, [string]$objdumpPath) {
    if (-not (Test-Path $filePath)) { return @() }
    $out = & $objdumpPath -p $filePath 2>$null
    $dlls = @()
    foreach ($line in $out) {
        if ($line -match '(?i)dll name:\s*(\S+)') {
            $dlls += $matches[1]
        }
    }
    return $dlls | Select-Object -Unique
}

function Copy-ModuleMinimal([string]$src, [string]$dst) {
    Ensure-Dir $dst

    # Copy root-level files of the module (qmldir, plugin dll, qmltypes, etc.).
    Get-ChildItem -Path $src -File -ErrorAction SilentlyContinue |
        ForEach-Object {
            Copy-Item -Path $_.FullName -Destination (Join-Path $dst $_.Name) -Force
        }

    # Recurse only into helper folders that are not nested QML modules.
    Get-ChildItem -Path $src -Directory -ErrorAction SilentlyContinue |
        ForEach-Object {
            $child = $_
            $childQmldir = Join-Path $child.FullName 'qmldir'
            if (Test-Path $childQmldir) {
                return
            }
            Copy-Item -Path $child.FullName -Destination (Join-Path $dst $child.Name) -Recurse -Force
        }
}

function Parse-QmlImports([string]$qmlFile) {
    $mods = New-Object System.Collections.Generic.List[string]
    foreach ($line in (Get-Content $qmlFile)) {
        if ($line -match '^\s*import\s+([A-Za-z_][A-Za-z0-9_.]*)\b') {
            $mods.Add($matches[1])
        }
    }
    return $mods | Select-Object -Unique
}

function Parse-QmldirDepends([string]$qmldirFile) {
    $mods = New-Object System.Collections.Generic.List[string]
    foreach ($line in (Get-Content $qmldirFile)) {
        if ($line -match '^\s*depends\s+([A-Za-z_][A-Za-z0-9_.]*)\b') {
            $mods.Add($matches[1])
        }
    }
    return $mods | Select-Object -Unique
}

if (-not (Test-Path $MainQml)) { throw "未找到 Main QML: $MainQml" }
if (-not (Test-Path $ExePath)) { throw "未找到可执行文件: $ExePath" }
if (-not (Test-Path $MsysBin)) { throw "未找到 MSYS2 bin 目录: $MsysBin" }
if (-not (Test-Path $QtShare)) { throw "未找到 Qt share 目录: $QtShare" }

$qmlSrcRoot = Join-Path $QtShare 'qml'
$pluginsSrcRoot = Join-Path $QtShare 'plugins'
if (-not (Test-Path $qmlSrcRoot)) { throw "未找到 Qt QML 模块目录: $qmlSrcRoot" }
if (-not (Test-Path $pluginsSrcRoot)) { throw "未找到 Qt plugins 目录: $pluginsSrcRoot" }

if ($CleanOutDir -and (Test-Path $OutDir)) {
    Remove-Item -Path $OutDir -Recurse -Force
}
Ensure-Dir $OutDir
Ensure-Dir (Join-Path $OutDir 'qml')
Ensure-Dir (Join-Path $OutDir 'platforms')

$objdump = Find-Objdump -binDir $MsysBin

# 1) 复制 exe
$exeName = Split-Path $ExePath -Leaf
$exeDst = Join-Path $OutDir $exeName
Copy-Item -Path $ExePath -Destination $exeDst -Force
Write-Host "Copied: $exeName"

# 2) 复制基础平台插件（Windows 必需）
$qwindowsSrc = Join-Path $pluginsSrcRoot 'platforms\qwindows.dll'
if (Test-Path $qwindowsSrc) {
    Copy-Item -Path $qwindowsSrc -Destination (Join-Path $OutDir 'platforms\qwindows.dll') -Force
    Write-Host 'Copied: platforms\qwindows.dll'
} else {
    Write-Warning "未找到平台插件: $qwindowsSrc"
}

# 3) 解析 Main.qml import + qmldir depends，构建最小模块集合
$moduleQueue = New-Object System.Collections.Queue
$seenModules = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)

$initialModules = Parse-QmlImports -qmlFile $MainQml
foreach ($m in $initialModules) {
    if (-not [string]::IsNullOrWhiteSpace($m)) {
        $moduleQueue.Enqueue($m)
    }
}

while ($moduleQueue.Count -gt 0) {
    $mod = [string]$moduleQueue.Dequeue()
    if ($seenModules.Contains($mod)) { continue }

    $modPathRel = $mod -replace '\.', '\\'
    $modSrcDir = Join-Path $qmlSrcRoot $modPathRel
    if (-not (Test-Path $modSrcDir)) {
        Write-Warning "QML 模块不存在，跳过: $mod (期望: $modSrcDir)"
        continue
    }

    $seenModules.Add($mod) | Out-Null
    $modDstDir = Join-Path (Join-Path $OutDir 'qml') $modPathRel
    Copy-ModuleMinimal -src $modSrcDir -dst $modDstDir
    Write-Host "Copied QML module: $mod"

    $qmldirFile = Join-Path $modSrcDir 'qmldir'
    if (Test-Path $qmldirFile) {
        $deps = Parse-QmldirDepends -qmldirFile $qmldirFile
        foreach ($d in $deps) {
            if (-not $seenModules.Contains($d)) {
                $moduleQueue.Enqueue($d)
            }
        }
    }
}

# 4) 收集 exe + 平台插件 + QML 插件 DLL 的运行时依赖（仅从 mingw64\bin 复制）
$toScan = New-Object System.Collections.Queue
$seenFiles = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
$copiedDlls = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)

$toScan.Enqueue($exeDst)
$platformDllDst = Join-Path $OutDir 'platforms\qwindows.dll'
if (Test-Path $platformDllDst) { $toScan.Enqueue($platformDllDst) }

# 把 QML 目录中的插件 DLL 也加入扫描入口
Get-ChildItem -Path (Join-Path $OutDir 'qml') -Recurse -Filter '*.dll' -File -ErrorAction SilentlyContinue |
    ForEach-Object { $toScan.Enqueue($_.FullName) }

while ($toScan.Count -gt 0) {
    $cur = [string]$toScan.Dequeue()
    if ($seenFiles.Contains($cur)) { continue }
    $seenFiles.Add($cur) | Out-Null

    $deps = Get-DllDependencies -filePath $cur -objdumpPath $objdump
    foreach ($dll in $deps) {
        if ([string]::IsNullOrWhiteSpace($dll)) { continue }

        $dllSrc = Join-Path $MsysBin $dll
        if (-not (Test-Path $dllSrc)) {
            # 系统 DLL 或无关 DLL，忽略
            continue
        }

        $dllDst = Join-Path $OutDir $dll
        if (-not (Test-Path $dllDst)) {
            Copy-Item -Path $dllSrc -Destination $dllDst -Force
            Write-Host "Copied DLL: $dll"
        }

        if (-not $copiedDlls.Contains($dllDst)) {
            $copiedDlls.Add($dllDst) | Out-Null
            $toScan.Enqueue($dllDst)
        }
    }
}

# 5) 生成最小 qt.conf
$qtConf = Join-Path $OutDir 'qt.conf'
@"
[Paths]
Prefix=.
Plugins=.
Qml2Imports=./qml
"@ | Set-Content -Path $qtConf -Encoding ascii
Write-Host 'Generated: qt.conf'

Write-Host "完成。输出目录: $OutDir"
Write-Host "QML 模块数量: $($seenModules.Count)"
