@echo off
set BASE=http://127.0.0.1:8084

curl -s -X POST %BASE%/api/app/boot
echo.
curl -s -X POST %BASE%/api/record/start
echo.
timeout /t 6 >nul
curl -s -X POST %BASE%/api/record/stop
echo.

