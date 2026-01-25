@echo off
echo ============================================================
echo    ScoreVision - Dev Starter
echo ============================================================
echo.

cd /d C:\Users\kuehn\Documents\Flutter-Projekte\scorevision_flutterproject

echo [1/2] Baue Flutter Web...
call flutter build web

echo [2/2] Kopiere nach scorevision-db\web ...
if exist "C:\Users\kuehn\Documents\scorevision-db\web" rmdir /s /q C:\Users\kuehn\Documents\scorevision-db\web
xcopy /E /I /Y build\web\* C:\Users\kuehn\Documents\scorevision-db\web\ >nul

echo.
echo Starte Server...
cd /d C:\Users\kuehn\Documents\scorevision-db
python server.py