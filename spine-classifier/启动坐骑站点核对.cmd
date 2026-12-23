@echo off
setlocal
cd /d "%~dp0"
if not exist "node_modules\@esotericsoftware\spine-webgl\dist\iife\spine-webgl.min.js" (
  call npm install --no-audit --no-fund
  if errorlevel 1 goto failed
)
node ride/server.mjs --open
if not errorlevel 1 exit /b
:failed
pause
