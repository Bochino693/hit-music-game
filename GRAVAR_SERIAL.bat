@echo off
chcp 65001 >nul
setlocal EnableExtensions
cd /d "%~dp0"
title Gravar serial - Hit Music - Lazer ^& Sport

echo(
echo ============================================================
echo    GRAVAR O SERIAL DESTA MAQUINA  ^(Hit Music^)
echo ============================================================
echo(
echo    1^) Gere o serial no site ^(admin ^> Licencas de maquinas^).
echo    2^) Cole o serial abaixo e tecle ENTER.
echo(
set "SERIAL="
set /p "SERIAL=   Serial (XXXX-XXXX-XXXX-XXXX): "

if not defined SERIAL (
  echo(
  echo    Nada foi digitado. Nada foi gravado.
  echo(
  pause
  exit /b 1
)

echo(
echo    Gravando o serial...
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0tools\preparar_licenca.ps1" -Serial "%SERIAL%"
if errorlevel 1 (
  echo(
  echo    ERRO ao gravar o serial. Confira o serial e tente de novo.
  echo(
  pause
  exit /b 1
)

echo(
echo ============================================================
echo    Serial gravado com sucesso.
echo    O Hit Music e exportado pelo editor do Godot ^(nao tem GERAR_APK^):
echo    abra o projeto no Godot e exporte o APK normalmente.
echo(
echo    Depois, suba o APK no site e rode:
echo      git checkout export_presets.cfg licenca_local.gd
echo ============================================================
echo(
pause
