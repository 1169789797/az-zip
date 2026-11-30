@echo off
setlocal

cd /d "%~dp0"

echo ==========================================
echo   Batch Unpack - 3-Step (Short Path)
echo ==========================================
echo.
echo Put pairs in data\  xx.mp4 + xx..mp4  auto-grouped; or one pair per subfolder
echo Report: out\batch_done_YYYYMMDD_HHMMSS.txt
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