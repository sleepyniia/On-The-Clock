@echo off
rem Launches On The Clock directly in Godot (no editor).
set "GODOT=%USERPROFILE%\Downloads\Godot_v4.8-stable_win64.exe\Godot_v4.8-stable_win64_console.exe"
if not exist "%GODOT%" (
  echo Godot not found at %GODOT%
  echo Edit play.bat and set GODOT to your Godot executable.
  pause
  exit /b 1
)
cd /d "%~dp0"
"%GODOT%" --path .
if errorlevel 1 (
  echo.
  echo Godot exited with an error. See above.
  pause
)
