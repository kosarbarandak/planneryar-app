@echo off
setlocal
title Planner - stop everything

set SERVER_PORT=5001
set ADMIN_PORT=5002
set WEB_PORT=7028

echo Closing ports %SERVER_PORT%, %ADMIN_PORT%, %WEB_PORT% ...
powershell -NoProfile -ExecutionPolicy Bypass -Command "foreach ($p in %SERVER_PORT%,%ADMIN_PORT%,%WEB_PORT%) { Get-NetTCPConnection -LocalPort $p -State Listen -ErrorAction SilentlyContinue | Select-Object -ExpandProperty OwningProcess -Unique | ForEach-Object { if ($_ -and $_ -ne 0) { Stop-Process -Id $_ -Force -ErrorAction SilentlyContinue } } }"

echo Closing the windows this project opened ...
powershell -NoProfile -ExecutionPolicy Bypass -Command "Get-Process | Where-Object { $_.MainWindowTitle -like 'planner-*' } | ForEach-Object { Stop-Process -Id $_.Id -Force -ErrorAction SilentlyContinue }"

echo Done. Nothing of the planner is running.
pause
