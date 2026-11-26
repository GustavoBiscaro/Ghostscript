@echo off
title Diagnostico e Reparo de PDF - Ghostscript
cd /d "%~dp0"

if not exist "RepararPDF.ps1" (
    echo [ERRO] O arquivo "RepararPDF.ps1" nao foi encontrado nesta pasta.
    pause
    exit /b
)

if "%~1"=="" (
    powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0RepararPDF.ps1"
) else (
    powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0RepararPDF.ps1" -ArquivoEntrada "%~1"
)