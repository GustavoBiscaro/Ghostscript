@echo off
title Expansor de Tamanho de PDF - Ghostscript
cd /d "%~dp0"

if not exist "AumentarPDF.ps1" (
    echo [ERRO] O arquivo "AumentarPDF.ps1" nao foi encontrado nesta pasta.
    pause
    exit /b
)

if "%~1"=="" (
    powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0AumentarPDF.ps1"
) else (
    powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0AumentarPDF.ps1" -ArquivoEntrada "%~1"
)