@echo off
setlocal

cd /d "%~dp0"

echo ==========================================
echo   Unpack Pipeline - 3-Step (Short Path)
echo ==========================================
echo.
echo Steps: mp4 volumes -^> inner payload -^> images in out/
echo        (No video / lz4 / final zip round)
echo.

if not exist "%~dp0data" (
    echo [ERROR] data folder not found.
    echo         Put the TWO .mp4 files into the "data" folder first.
    pause
    exit /b 1
)

if not exist "%~dp07-Zip\7z.exe" (
    echo [ERROR] 7z.exe not found: %~dp07-Zip\7z.exe
    echo         Place portable 7-Zip in the project "7-Zip" folder.
    pause
    exit /b 1
)

echo Preparing to execute...
echo.
echo On success, temp work_* dir is removed automatically.
echo On failure, work_* is kept for debugging.
echo To use a custom 7z.exe path: set 7Z_EXE=full_path then run run_step3.bat
echo.

set "SEVENZIP_ARG="
if defined 7Z_EXE set "SEVENZIP_ARG=-SevenZipExe "%7Z_EXE%""

powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0process.ps1" -ThreeStep %SEVENZIP_ARG%

set "EXITCODE=%errorlevel%"

echo.
if %EXITCODE% equ 0 (
    echo [OK] Script finished successfully.
) else (
    echo [FAIL] Script exited with error code: %EXITCODE%
)

echo.
pause
endlocal
exit /b %EXITCODE%