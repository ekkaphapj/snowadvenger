@echo off
chcp 65001 >nul
cd /d "%~dp0"
echo =========================================================
echo   Antarctic Snow Cruiser - Cloudflare Workers + D1 Setup
echo =========================================================
echo.
echo [1/4] Logging into Cloudflare (if needed)...
call npx --yes wrangler whoami
if errorlevel 1 (
    call npx --yes wrangler login
)
echo.
echo [2/4] Creating Cloudflare D1 database 'snow-cruiser-coop'...
echo (If already created, copy database_id into wrangler.toml)
call npx --yes wrangler d1 create snow-cruiser-coop
echo.
echo Press any key AFTER pasting database_id into wrangler.toml...
pause
echo.
echo [3/4] Initializing D1 SQL tables (schema.sql)...
call npx --yes wrangler d1 execute snow-cruiser-coop --remote --file=./schema.sql
echo.
echo [4/4] Deploying Cloudflare Worker...
call npx --yes wrangler deploy
echo.
echo DONE! Copy your https://snow-cruiser-coop-d1.<your-subdomain>.workers.dev URL
echo and paste it into the Multiplayer menu in Antarctic Snow Cruiser!
pause
