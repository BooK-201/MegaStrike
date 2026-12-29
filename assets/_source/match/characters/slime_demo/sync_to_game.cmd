@echo off
setlocal EnableExtensions

REM Save the .blend in Blender first, then double-click this file.
set "HERE=%~dp0"
for %%I in ("%HERE%..\..\..\..\..") do set "ROOT=%%~fI"

if not defined BLENDER_EXE set "BLENDER_EXE=D:\Program Files\Blender Foundation\Blender 5.2\blender.exe"
if not defined GODOT_EXE set "GODOT_EXE=D:\Program Files\Godot\Godot_v4.7.2-stable_win64_console.exe"

if not exist "%BLENDER_EXE%" (
    echo Blender not found: "%BLENDER_EXE%"
    echo Set BLENDER_EXE to blender.exe before running this file.
    pause
    exit /b 1
)
if not exist "%GODOT_EXE%" (
    echo Godot console not found: "%GODOT_EXE%"
    echo Set GODOT_EXE to the Godot console executable before running this file.
    pause
    exit /b 1
)

echo [1/2] Export slime GLB from saved .blend ...
"%BLENDER_EXE%" --background "%HERE%slime_demo.blend" --python-exit-code 1 --python "%HERE%sync_to_game_blender.py"
if errorlevel 1 goto :failed

echo [2/2] Reimport resources in Godot ...
"%GODOT_EXE%" --headless --path "%ROOT%" --import
if errorlevel 1 goto :failed

echo.
echo Done. If the game is already open, restart its scene or the game to see the update.
echo Replaced actions: idle, move, strike, hit, cast, jump, squeeze.
echo Press any key to close this window.
pause >nul
exit /b 0

:failed
echo.
echo Update failed. Read the error above; the game files were not reloaded successfully.
pause
exit /b 1
