@echo off
setlocal
set "ROOT=%~dp0.."
cd /d "%ROOT%"
if not exist "%ROOT%\lz4_win64_v1_9_4\lz4.exe" ( echo [ERROR] no lz4 & pause & exit /b 1 )
if not exist "%ROOT%\data" ( echo [ERROR] no data & pause & exit /b 1 )
set "SEVENZIP_ARG="
if defined 7Z_EXE set "SEVENZIP_ARG=-SevenZipExe "%7Z_EXE%""
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0process.ps1" -Batch %SEVENZIP_ARG%
pause
exit /b %errorlevel%