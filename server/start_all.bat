@echo off
setlocal
title Planner - start everything

set PROJECT=C:\P_project
set FLUTTER=C:\planner_flutter
set SERVER_PORT=5001
set ADMIN_PORT=5002
set WEB_PORT=7028
set API=http://127.0.0.1:%SERVER_PORT%
set BROWSER_ORIGIN=http://localhost:%WEB_PORT%

echo.
echo [1/6] Closing anything left on ports %SERVER_PORT%, %ADMIN_PORT%, %WEB_PORT% ...
powershell -NoProfile -ExecutionPolicy Bypass -Command "foreach ($p in %SERVER_PORT%,%ADMIN_PORT%,%WEB_PORT%) { Get-NetTCPConnection -LocalPort $p -State Listen -ErrorAction SilentlyContinue | Select-Object -ExpandProperty OwningProcess -Unique | ForEach-Object { if ($_ -and $_ -ne 0) { Stop-Process -Id $_ -Force -ErrorAction SilentlyContinue } } }"

echo.
echo [2/6] Resolving the app packages (adds cryptography) ...
cd /d %FLUTTER%
call flutter pub get
if errorlevel 1 (
  echo.
  echo flutter pub get failed. Nothing else was started.
  pause
  exit /b 1
)
cd /d %PROJECT%

echo [3/6] Starting planner service on %SERVER_PORT% ...
start "planner-server-%SERVER_PORT%" cmd /k "cd /d %PROJECT% && python planner_server_with_access.py --project %PROJECT% --port %SERVER_PORT% --local-http --origin %BROWSER_ORIGIN%"

echo [4/6] Creating the admin session secret and starting the console on %ADMIN_PORT% ...
set SECRET_FILE=%TEMP%\planner_admin_secret.txt
powershell -NoProfile -ExecutionPolicy Bypass -Command "[guid]::NewGuid().ToString('N') + [guid]::NewGuid().ToString('N')" > "%SECRET_FILE%"
set ADMIN_SECRET=
set /p ADMIN_SECRET=<"%SECRET_FILE%"
del "%SECRET_FILE%" >nul 2>&1
if "%ADMIN_SECRET%"=="" (
  echo Could not create the admin secret. The console was not started.
  pause
  exit /b 1
)
start "planner-admin-%ADMIN_PORT%" cmd /k "cd /d %PROJECT% && set PLANNER_ADMIN_SECRET=%ADMIN_SECRET% && python planner_admin_app.py --port %ADMIN_PORT%"

echo [5/6] Starting the app on %WEB_PORT% (first build can take a minute or two) ...
start "planner-app-%WEB_PORT%" cmd /k "cd /d %FLUTTER% && flutter run -d web-server --web-port=%WEB_PORT% --dart-define=PLANNER_API_BASE_URL=%API% --dart-define=PLANNER_ALLOW_INSECURE_LOCALHOST=true"

echo [6/6] Waiting for the app to answer, then opening the browser ...
powershell -NoProfile -ExecutionPolicy Bypass -Command "for ($i=0; $i -lt 120; $i++) { try { $r = Invoke-WebRequest -UseBasicParsing -TimeoutSec 3 'http://localhost:%WEB_PORT%/'; if ($r.StatusCode -eq 200) { Start-Process 'http://localhost:%WEB_PORT%/'; exit 0 } } catch { } ; Start-Sleep -Seconds 2 }; Write-Host 'The app did not answer in time; open http://localhost:%WEB_PORT%/ yourself and press refresh.'"

echo.
echo Ready:
echo   app    %BROWSER_ORIGIN%
echo   admin  http://127.0.0.1:%ADMIN_PORT%/vorood
echo   api    %API%/mobile/v1/access/keys
echo.
echo To stop everything, run stop_all.bat
echo.
pause
