@echo off
title Ghostscript - Compressor PDF
set "SCRIPT=%~dp0Compressor_Corrigido.ps1"

if not exist "%SCRIPT%" (
    echo ERRO: Nao encontrei Compressor_Corrigido.ps1 nesta pasta.
    echo Coloque este arquivo .BAT na mesma pasta do script .PS1.
    pause
    exit /b 1
)

powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -NoExit -File "%SCRIPT%"
