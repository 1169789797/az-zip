@echo off
setlocal
cd /d "%~dp0"
if not exist "%~dp0bin\az-zip.exe" (
  echo [ERROR] bin\az-zip.exe not found. Run build.bat first.
  pause
  exit /b 1
)
if not exist "%~dp0config.txt" (
  echo [ERROR] config.txt not found in project root.
  pause
  exit /b 1
)
"%~dp0bin\az-zip.exe"
set "EC=%errorlevel%"
if %EC% equ 0 (echo [OK]) else (echo [FAIL] exit %EC%)
pause
exit /b %EC%