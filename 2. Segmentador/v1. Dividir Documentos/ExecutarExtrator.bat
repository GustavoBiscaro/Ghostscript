@echo off
title Extrator de Intervalos PDF - Ghostscript
cd /d "%~dp0"

if not exist "ExtrairIntervalosPDF.ps1" (
    echo [ERRO] O arquivo "ExtrairIntervalosPDF.ps1" nao foi encontrado nesta pasta.
    pause
    exit /b
)

if "%~1"=="" (
    powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0ExtrairIntervalosPDF.ps1"
) else (
    powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0ExtrairIntervalosPDF.ps1" -ArquivoEntrada "%~1"
)