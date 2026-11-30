@echo off
chcp 65001 >nul
setlocal
set "ROOT=%~dp0.."
cd /d "%ROOT%"
if not exist "%ROOT%\data" ( echo [ERROR] no data & pause & exit /b 1 )
if not exist "%ROOT%\7-Zip\7z.exe" ( echo [ERROR] no 7-Zip & pause & exit /b 1 )
set "SEVENZIP_ARG="
if defined 7Z_EXE set "SEVENZIP_ARG=-SevenZipExe "%7Z_EXE%""
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0process.ps1" -Batch -ThreeStep %SEVENZIP_ARG%
pause
exit /b %errorlevel%