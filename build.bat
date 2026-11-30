@echo off
setlocal
cd /d "%~dp0go"
go build -ldflags "-s -w" -o "%~dp0bin\az-zip.exe" .
if errorlevel 1 (
  echo go build failed. Install Go 1.21+ and ensure go is on PATH.
  pause
  exit /b 1
)
echo Built: %~dp0bin\az-zip.exe
pause