@echo off
setlocal
cd /d "%~dp0"

set "GODOT="
for %%G in (Godot_v4.7.2-stable_win64.exe godot4.exe godot.exe) do (
    if not defined GODOT (
        for /f "delims=" %%P in ('where %%G 2^>nul') do set "GODOT=%%P"
    )
)

if not defined GODOT (
    set "WINGET_GODOT=%LOCALAPPDATA%\Microsoft\WinGet\Packages\GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe\Godot_v4.7.2-stable_win64.exe"
    if exist "%WINGET_GODOT%" set "GODOT=%WINGET_GODOT%"
)

if not defined GODOT (
    echo Godot nao encontrado no PATH. Instale o Godot 4.7+ ou abra o projeto pelo editor.
    pause
    exit /b 1
)

start "" "%GODOT%" --path "%~dp0."
endlocal
