#!/usr/bin/env bash
# 生成单文件运行 exe（zoo_desktop_pet_single.exe）。
# 不依赖 7-Zip：payload 用 PowerShell Compress-Archive(.NET Deflate) 打包，
# 启动器用 Windows 自带 csc.exe(.NET Framework 4.x) 编译并把 zip 嵌入为资源。
# 运行时解压到 %LOCALAPPDATA%\zhuazhua\app（固定目录，自启/重启路径稳定）。
#
# 用法: bash tool/build_single_exe.sh [BuildId]
# 前置: 已执行 flutter build windows --release
set -euo pipefail
cd "$(dirname "$0")/.."

BUILD_ID="${1:-$(date +%Y%m%d-%H%M)}"
RELEASE_DIR='build\windows\x64\runner\Release'
CSC=/c/Windows/Microsoft.NET/Framework64/v4.0.30319/csc.exe

# 1. 注入 BuildId（解压缓存的版本标识，变更后首次运行重新解压）
sed "s/^    const string BuildId = .*/    const string BuildId = \"${BUILD_ID}\";/" \
  tool/single_file_launcher.cs > build/Launcher.cs
grep -q "\"${BUILD_ID}\"" build/Launcher.cs || { echo "BuildId 注入失败"; exit 1; }

# 2. 用 .NET 压缩打包 payload（保留 data\ 目录结构）
rm -f build/payload.zip
powershell -NoProfile -Command \
  "Compress-Archive -Path '${RELEASE_DIR}\*' -DestinationPath 'build\payload.zip' -CompressionLevel Optimal -Force"

# 3. 编译单文件启动器（Git Bash 下 csc 的 / 开头参数会被路径转换，必须用 - 前缀）
export MSYS2_ARG_CONV_EXCL='*' MSYS_NO_PATHCONV=1
"$CSC" -nologo -target:winexe -platform:x64 \
  '-reference:System.IO.Compression.dll' \
  '-reference:System.IO.Compression.FileSystem.dll' \
  '-reference:System.Windows.Forms.dll' \
  '-win32icon:windows\runner\resources\app_icon.ico' \
  '-resource:build\payload.zip,payload.zip' \
  '-out:zoo_desktop_pet_single.exe' \
  'build\Launcher.cs'

ls -la zoo_desktop_pet_single.exe
echo "完成: zoo_desktop_pet_single.exe (BuildId=${BUILD_ID})"
