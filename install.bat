@echo off
chcp 65001 >nul
cd /d "%~dp0"
echo gaming kuruluyor...
where pwsh >nul 2>nul
if %errorlevel%==0 (
  pwsh -NoProfile -ExecutionPolicy Bypass -File "%~dp0install.ps1"
) else (
  powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0install.ps1"
)
echo.
echo Kurulum bitti.
echo - Tepsi: sag alttaki simgeye (gaming) tiklayin; Windows ile otomatik acilir.
echo - Terminal: yeni bir terminal acip "gaming" yazin.
echo - Kaldirmak icin: uninstall.ps1
pause
