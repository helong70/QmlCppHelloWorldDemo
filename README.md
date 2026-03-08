# QmlCpp HelloWorld

最小的 Qt Quick (QML) + C++ 示例（Windows + MSYS2/MinGW）。

## 环境要求

- Qt 6 或 Qt 5（包含 `QtQuick`）
- CMake >= 3.16
- Ninja
- MSYS2 MinGW64 工具链（`gcc/g++/objdump`）

默认路径按本仓库脚本约定：

- `D:\msys64\mingw64\bin`
- `D:\msys64\mingw64\share\qt6`

## 构建

推荐直接用仓库脚本：

```powershell
.\build.ps1
```

构建并运行：

```powershell
.\build.ps1 -Run
```

## 最小运行包收集

脚本 `collect_from_dist_manifest.ps1` 会根据当前 `Main.qml` 的 `import` 解析最小 QML 模块集合，并补齐运行时 DLL 依赖。

示例：

```powershell
.\collect_from_dist_manifest.ps1 `
	-MainQml qml\Main.qml `
	-ExePath build\QmlCppHelloWorld.exe `
	-OutDir dist_min `
	-CleanOutDir
```

输出目录 `dist_min` 主要包含：

- `QmlCppHelloWorld.exe`
- Qt/MinGW 运行时 DLL
- `platforms\qwindows.dll`
- 最小 `qml\` 模块目录
- `qt.conf`

## 常见问题

### 为什么 `dist_min` 里没有 `Main.qml`，exe 仍能运行？

因为 `Main.qml` 通过 `qml.qrc` 被编译进可执行文件，运行时从资源路径加载：

- `qml.qrc` 声明：`qml/Main.qml`
- `main.cpp` 加载：`qrc:/qml/Main.qml`

只有在你改成文件路径加载（`file:///...`）或希望热更新 QML 时，才需要在磁盘中额外携带 `Main.qml`。
