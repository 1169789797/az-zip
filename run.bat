@echo off
setlocal

cd /d "%~dp0"

echo ==========================================
echo   Unpack & Rename Pipeline - One-Click Run
echo ==========================================
echo.

if not exist "%~dp0lz4_win64_v1_9_4\lz4.exe" (
    echo [ERROR] lz4.exe not found: %~dp0lz4_win64_v1_9_4\lz4.exe
    echo         Make sure lz4_win64_v1_9_4 folder exists in project root.
    pause
    exit /b 1
)

if not exist "%~dp0data" (
    echo [ERROR] data folder not found.
    echo         Put the TWO .mp4 files into the "data" folder first.
    pause
    exit /b 1
)

echo Preparing to execute...
echo.
echo After the run ends, you will be asked whether to clean temp work dir.
echo To auto-clean temp dir at the end:    run.bat auto
echo To use a custom 7z.exe path:          set 7Z_EXE=full_path
echo                                       then run run.bat
echo.

set "AUTOCLEAN="
if /i "%~1"=="auto" set "AUTOCLEAN=-AutoCleanup"

set "SEVENZIP_ARG="
if defined 7Z_EXE set "SEVENZIP_ARG=-SevenZipExe "%7Z_EXE%""

powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0process.ps1" %AUTOCLEAN% %SEVENZIP_ARG%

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
