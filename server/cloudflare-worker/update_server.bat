@echo off
chcp 65001 >nul
cd /d "%~dp0"
echo Updating the Snow Cruiser server...
call git pull
call npx --yes wrangler whoami
if errorlevel 1 call npx --yes wrangler login
call npx --yes wrangler deploy
if errorlevel 1 (
    echo.
    echo FAILED. Please send a picture of this window to Claude.
) else (
    echo.
    echo DONE. The server is live.
)
pause
