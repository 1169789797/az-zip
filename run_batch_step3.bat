@echo off
setlocal

cd /d "%~dp0"

chcp 65001 >nul
echo ==========================================
echo   批量解压 - 3 步短链路
echo ==========================================
echo.
echo 全部平铺在 data\ 即可，不必分子文件夹：
echo   大文件  名称.mp4  +  小文件  名称..mp4  算一组
echo 例：紫灵.mp4 + 紫灵..mp4，副本.mp4 + 副本..mp4
echo 报告：out\batch_done_时间戳.txt
echo.

if not exist "%~dp0data" (
    echo [ERROR] data folder not found.
    pause
    exit /b 1
)

if not exist "%~dp07-Zip\7z.exe" (
    echo [ERROR] 7z.exe not found: %~dp07-Zip\7z.exe
    pause
    exit /b 1
)

set "SEVENZIP_ARG="
if defined 7Z_EXE set "SEVENZIP_ARG=-SevenZipExe "%7Z_EXE%""

powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0process.ps1" -Batch -ThreeStep %SEVENZIP_ARG%

set "EXITCODE=%errorlevel%"

echo.
if %EXITCODE% equ 0 (
    echo [OK] Batch finished. See batch_done_*.txt under out\
) else (
    echo [FAIL] Some groups failed. See batch_done_*.txt under out\
)

echo.
pause
endlocal
exit /b %EXITCODE%