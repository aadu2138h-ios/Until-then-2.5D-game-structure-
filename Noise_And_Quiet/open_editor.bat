@echo off
setlocal
cd /d "%~dp0"
set "WINGET_GODOT=%LOCALAPPDATA%\Microsoft\WinGet\Packages\GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe"
set "GODOT_GUI=%WINGET_GODOT%\Godot_v4.8-stable_win64.exe"
set "GODOT_CON=%WINGET_GODOT%\Godot_v4.8-stable_win64_console.exe"
where godot4 >nul 2>nul && (
    start "" godot4 --editor --path "%~dp0." %*
    exit /b 0
)
where godot >nul 2>nul && (
    start "" godot --editor --path "%~dp0." %*
    exit /b 0
)
if exist "%GODOT_GUI%" (
    start "" "%GODOT_GUI%" --editor --path "%~dp0." %*
    exit /b 0
)
if exist "%GODOT_CON%" (
    start "" "%GODOT_CON%" --editor --path "%~dp0." %*
    exit /b 0
)
echo Godot 4.8 binary not found. Install Godot 4.8 or add it to PATH.
pause
exit /b 1
