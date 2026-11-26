@echo off
title Unificador de PDFs - Ghostscript
cd /d "%~dp0"

if not exist "UnirPDFs.ps1" (
    echo [ERRO] O arquivo "UnirPDFs.ps1" nao foi encontrado nesta pasta.
    pause
    exit /b
)

:: Repassa todos os arquivos selecionados e arrastados (%*) para o PowerShell
if "%~1"=="" (
    powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0UnirPDFs.ps1"
) else (
    powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0UnirPDFs.ps1" %*
)