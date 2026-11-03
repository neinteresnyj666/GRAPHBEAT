@echo off
cd /d "%~dp0"
where node >nul 2>nul
if errorlevel 1 (
  echo Node.js is required to serve the local web build.
  pause
  exit /b 1
)
if not exist "build\web\index.html" (
  echo Build first: flutter build web --release --no-pub
  pause
  exit /b 1
)
start "" "http://localhost:5173"
node tool\serve.mjs
pause
