@echo off
title Conversor Universal - Ghostscript
cd /d "%~dp0"

if not exist "ConversorGS.ps1" (
    echo [ERRO] O arquivo "ConversorGS.ps1" nao foi encontrado nesta pasta.
    pause
    exit /b
)

if "%~1"=="" (
    powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0ConversorGS.ps1"
) else (
    powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0ConversorGS.ps1" -ArquivoEntrada "%~1"
)