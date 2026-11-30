@echo off
rem One-click start for Windows. ASCII only: cmd.exe would misread a batch file that mixes
rem encodings. The work is in scripts\start-windows.ps1 (GetMode, then Start).
setlocal EnableExtensions
cd /d "%~dp0"

echo [CrossDrop] Checking Docker...
where docker >nul 2>nul
if errorlevel 1 goto no_docker
docker info >nul 2>nul
if not errorlevel 1 goto docker_ready
echo [CrossDrop] Docker Desktop is not running; starting it...
docker desktop start --timeout 90 >nul 2>nul
for /L %%i in (1,1,20) do (
    docker info >nul 2>nul
    if not errorlevel 1 goto docker_ready
    timeout /t 3 /nobreak >nul
)
goto no_daemon

:docker_ready

set "SCRIPT=%~dp0scripts\start-windows.ps1"
powershell -NoProfile -ExecutionPolicy Bypass -File "%SCRIPT%" -Action GetMode > "%TEMP%\crossdrop-mode.txt" 2> "%TEMP%\crossdrop-mode.err"
if errorlevel 1 (
    type "%TEMP%\crossdrop-mode.err"
    del "%TEMP%\crossdrop-mode.txt" >nul 2>nul
    del "%TEMP%\crossdrop-mode.err" >nul 2>nul
    goto bad_env
)
set /p MODE=<"%TEMP%\crossdrop-mode.txt"
del "%TEMP%\crossdrop-mode.txt" >nul 2>nul
del "%TEMP%\crossdrop-mode.err" >nul 2>nul
if not defined MODE goto bad_env
echo [CrossDrop] Connector mode: %MODE%

powershell -NoProfile -ExecutionPolicy Bypass -File "%SCRIPT%" -Action Start -Mode "%MODE%"
if errorlevel 1 goto failed

echo.
echo [CrossDrop] Ready. Press any key to close this window.
pause >nul
exit /b 0

:no_docker
echo [CrossDrop] Docker was not found. Install Docker Desktop first:
echo            https://www.docker.com/products/docker-desktop/
pause
exit /b 1

:no_daemon
echo [CrossDrop] Docker Desktop is not running. Start it, then double-click this file again.
pause
exit /b 1

:bad_env
echo [CrossDrop] Could not read .env; fix the error above and try again.
pause
exit /b 1

:failed
echo [CrossDrop] Startup failed; see the error above.
echo            Connector logs: docker compose logs cloudflared
pause
exit /b 1
