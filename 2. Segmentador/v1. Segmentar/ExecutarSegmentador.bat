@echo off
title Segmentador de PDF - Ghostscript
cd /d "%~dp0"

:: Verifica se o script PowerShell existe na mesma pasta
if not exist "SegmentarPDF.ps1" (
    echo [ERRO] O arquivo "SegmentarPDF.ps1" nao foi encontrado nesta pasta.
    pause
    exit /b
)

:: Executa o PowerShell contornando restricoes de politica de execucao e repassa o arquivo caso tenha sido arrastado
if "%~1"=="" (
    powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0SegmentarPDF.ps1"
) else (
    powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0SegmentarPDF.ps1" -ArquivoEntrada "%~1"
)