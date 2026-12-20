@echo off
cd /d "%~dp0"
set "GODOT=%LOCALAPPDATA%\Microsoft\WinGet\Packages\GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe\Godot_v4.8-stable_win64.exe"
if not exist "%GODOT%" (
    echo Godot 4.8 not found at: "%GODOT%"
    pause
    exit /b 1
)
start "" "%GODOT%" -e --path .
