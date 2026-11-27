@echo off
REM ============================================================
REM  Clever Project POS (Salon) - build the Windows app
REM  Double-click this file.
REM  Needs: Flutter + Visual Studio "Desktop development with C++"
REM  and supabase.json next to this file (copy supabase.example.json)
REM ============================================================
cd /d "%~dp0"
if not exist supabase.json (
  echo supabase.json is missing. Copy supabase.example.json to supabase.json and fill in your Supabase URL and key.
  pause
  exit /b 1
)
echo.
echo === 1/3  Getting packages ===
call flutter pub get || goto :fail

echo.
echo === 2/3  Building Windows app (takes a few minutes) ===
call flutter build windows --release --dart-define-from-file=supabase.json || goto :fail

echo.
echo === 3/3  Packing ===
if not exist dist mkdir dist
powershell -NoProfile -Command "Compress-Archive -Force -Path 'build\windows\x64\runner\Release\*' -DestinationPath 'dist\CleverProjectPOS_Windows.zip'"

echo.
echo DONE.
echo   Portable app:  %~dp0dist\CleverProjectPOS_Windows.zip  (unzip, run clever_salon_pos.exe)
echo   App folder:    %~dp0build\windows\x64\runner\Release\clever_salon_pos.exe
explorer dist
pause
exit /b 0

:fail
echo.
echo *** BUILD FAILED - copy the red error lines above and send them ***
pause
exit /b 1
