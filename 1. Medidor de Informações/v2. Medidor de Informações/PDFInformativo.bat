@echo off
title PDF Informativo
cd /d "%~dp0"

if not exist "PDFInformativo.ps1" (
    echo [ERRO] O arquivo "PDFInformativo.ps1" nao foi encontrado nesta pasta.
    pause
    exit /b
)

if "%~1"=="" (
    powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0PDFInformativo.ps1"
) else (
    powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0PDFInformativo.ps1" -ArquivoEntrada "%~1"
)