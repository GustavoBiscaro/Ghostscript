# ============================================================
# GHOSTSCRIPT 10.08.0 - COMPRESSOR PDF INTERATIVO
# Compatível com Windows PowerShell 5.1
# ============================================================

$ErrorActionPreference = "Stop"

function Read-PathInput {
    param([string]$Prompt)

    $value = Read-Host $Prompt
    if ($null -eq $value) { return "" }

    # Permite colar caminhos com ou sem aspas.
    return $value.Trim().Trim('"').Trim("'")
}

try {
    Clear-Host
    Write-Host "============================================" -ForegroundColor Cyan
    Write-Host "       GHOSTSCRIPT - COMPRESSOR PDF" -ForegroundColor Cyan
    Write-Host "============================================" -ForegroundColor Cyan

    # 1. LOCALIZAR O EXECUTAVEL
    $gsCommand = Get-Command "gswin64c.exe" -CommandType Application -ErrorAction SilentlyContinue |
        Select-Object -First 1

    if (-not $gsCommand) {
        $gsCommand = Get-Command "gswin64c" -CommandType Application -ErrorAction SilentlyContinue |
            Select-Object -First 1
    }

    if ($gsCommand) {
        $GS = $gsCommand.Source
    }
    else {
        Write-Host "`nGhostscript nao foi encontrado no PATH." -ForegroundColor Yellow
        $GS = Read-PathInput "Informe o caminho completo de gswin64c.exe"

        if ([string]::IsNullOrWhiteSpace($GS) -or
            -not (Test-Path -LiteralPath $GS -PathType Leaf)) {
            throw "Executavel do Ghostscript nao encontrado."
        }

        if ([IO.Path]::GetFileName($GS) -notmatch '^gswin64c(\.exe)?$') {
            throw "O arquivo informado nao parece ser gswin64c.exe."
        }
    }

    # Confirmar que o executavel inicia e obter a versao.
    $versao = & $GS --version 2>&1
    $codigoVersao = $LASTEXITCODE

    if ($codigoVersao -ne 0) {
        throw "Nao foi possivel consultar a versao do Ghostscript. Codigo: $codigoVersao"
    }

    Write-Host "`nExecutavel: $GS" -ForegroundColor Gray
    Write-Host "Versao:     $versao" -ForegroundColor Gray

    # 2. ARQUIVO DE ENTRADA
    Write-Host "`nInforme o caminho completo do PDF."
    $EntradaInformada = Read-PathInput "Arquivo de origem"

    if ([string]::IsNullOrWhiteSpace($EntradaInformada)) {
        throw "Nenhum arquivo de origem foi informado."
    }

    if (-not (Test-Path -LiteralPath $EntradaInformada -PathType Leaf)) {
        throw "Arquivo de origem nao encontrado: $EntradaInformada"
    }

    $Entrada = (Resolve-Path -LiteralPath $EntradaInformada).Path
    $arquivoEntrada = Get-Item -LiteralPath $Entrada

    if ($arquivoEntrada.Extension -ine ".pdf") {
        throw "O arquivo informado nao possui extensao .pdf."
    }

    if ($arquivoEntrada.Length -le 0) {
        throw "O arquivo PDF esta vazio."
    }

    # 3. PERFIL
    Write-Host "`n============================================" -ForegroundColor Cyan
    Write-Host "       SELECIONE O PERFIL" -ForegroundColor Cyan
    Write-Host "============================================" -ForegroundColor Cyan
    Write-Host "1 - SCREEN   (prioriza menor tamanho; pode reduzir qualidade)"
    Write-Host "2 - EBOOK    (equilibrio entre tamanho e qualidade)"
    Write-Host "3 - PRINTER  (qualidade voltada a impressao)"
    Write-Host "4 - PREPRESS (preparacao para impressao; maior preservacao)"
    Write-Host "5 - DEFAULT  (configuracao padrao do Ghostscript)"

    $Perfis = @{
        "1" = "/screen"
        "2" = "/ebook"
        "3" = "/printer"
        "4" = "/prepress"
        "5" = "/default"
    }

    $Opcao = (Read-Host "`nEscolha uma opcao (1 a 5)").Trim()

    if (-not $Perfis.ContainsKey($Opcao)) {
        throw "Opcao invalida. Escolha um numero de 1 a 5."
    }

    $Perfil = $Perfis[$Opcao]

    # 4. ARQUIVO DE SAIDA
    $Pasta = Split-Path -Parent $Entrada
    $NomeBase = [IO.Path]::GetFileNameWithoutExtension($Entrada)
    $SaidaPadrao = Join-Path $Pasta ($NomeBase + "_compactado.pdf")

    Write-Host "`nDestino padrao: $SaidaPadrao"
    $SaidaInformada = Read-PathInput "Nome/caminho de saida (Enter para usar o padrao)"

    if ([string]::IsNullOrWhiteSpace($SaidaInformada)) {
        $Saida = $SaidaPadrao
    }
    else {
        if ([IO.Path]::GetExtension($SaidaInformada) -eq "") {
            $SaidaInformada += ".pdf"
        }
        $Saida = [IO.Path]::GetFullPath($SaidaInformada)
    }

    if ([IO.Path]::GetExtension($Saida) -ine ".pdf") {
        throw "O arquivo de saida precisa ter extensao .pdf."
    }

    # Impede que a origem seja sobrescrita.
    if ([string]::Equals($Entrada, $Saida, [StringComparison]::OrdinalIgnoreCase)) {
        throw "A origem e o destino sao iguais. Escolha outro nome para a saida."
    }

    # Criar a pasta de destino, se necessario.
    $PastaSaida = Split-Path -Parent $Saida
    if (-not (Test-Path -LiteralPath $PastaSaida -PathType Container)) {
        New-Item -ItemType Directory -Path $PastaSaida -Force | Out-Null
    }

    # Se o destino existir, solicitar autorizacao para substituir.
    if (Test-Path -LiteralPath $Saida -PathType Leaf) {
        $Substituir = Read-Host "`nO arquivo de destino ja existe. Substituir? (S/N)"
        if ($Substituir -notmatch '^(S|s)$') {
            Write-Host "`nOperacao cancelada. O arquivo existente foi preservado." -ForegroundColor Yellow
            return
        }
        Remove-Item -LiteralPath $Saida -Force
    }

    # 5. RESUMO E CONFIRMACAO
    Write-Host "`n============================================" -ForegroundColor Cyan
    Write-Host "       CONFIRME A OPERACAO" -ForegroundColor Cyan
    Write-Host "============================================" -ForegroundColor Cyan
    Write-Host "Ghostscript: $versao"
    Write-Host "Origem:      $Entrada"
    Write-Host "Destino:     $Saida"
    Write-Host "Perfil:      $Perfil"
    Write-Host "Compatib.:   PDF 1.7"

    $Confirmacao = Read-Host "`nDeseja iniciar a compactacao? (S/N)"
    if ($Confirmacao -notmatch '^(S|s)$') {
        Write-Host "`nOperacao cancelada." -ForegroundColor Yellow
        return
    }

    # 6. EXECUCAO
    Write-Host "`nProcessando PDF..." -ForegroundColor Yellow

    $Argumentos = @(
        "-dBATCH"
        "-dNOPAUSE"
        "-sDEVICE=pdfwrite"
        "-dCompatibilityLevel=1.7"
        "-dPDFSETTINGS=$Perfil"
        "-sOutputFile=$Saida"
        $Entrada
    )

    & $GS @Argumentos
    $codigoGhostscript = $LASTEXITCODE

    if ($codigoGhostscript -ne 0) {
        if (Test-Path -LiteralPath $Saida) {
            Remove-Item -LiteralPath $Saida -Force -ErrorAction SilentlyContinue
        }
        throw "Ghostscript terminou com erro. Codigo de saida: $codigoGhostscript"
    }

    if (-not (Test-Path -LiteralPath $Saida -PathType Leaf)) {
        throw "O Ghostscript terminou, mas o arquivo de saida nao foi encontrado."
    }

    $arquivoSaida = Get-Item -LiteralPath $Saida
    if ($arquivoSaida.Length -le 0) {
        throw "O arquivo de saida foi criado, mas esta vazio."
    }

    # 7. RESULTADO
    $Original = (Get-Item -LiteralPath $Entrada).Length
    $Final = (Get-Item -LiteralPath $Saida).Length
    $Reducao = (1 - ($Final / [double]$Original)) * 100

    Write-Host "`n============================================" -ForegroundColor Green
    Write-Host "       PROCESSAMENTO CONCLUIDO" -ForegroundColor Green
    Write-Host "============================================" -ForegroundColor Green
    Write-Host ("Original:  {0:N2} MB" -f ($Original / 1MB))
    Write-Host ("Final:     {0:N2} MB" -f ($Final / 1MB))

    if ($Reducao -ge 0) {
        Write-Host ("Reducao:   {0:N2}%" -f $Reducao) -ForegroundColor Green
    }
    else {
        Write-Host ("Aumento:   {0:N2}%" -f ([Math]::Abs($Reducao))) -ForegroundColor Yellow
        Write-Host "O arquivo final ficou maior que o original." -ForegroundColor Yellow
    }

    Write-Host "`nArquivo gerado: $Saida" -ForegroundColor Cyan
}
catch {
    Write-Host "`nERRO: $($_.Exception.Message)" -ForegroundColor Red
    Write-Host "A operacao foi interrompida." -ForegroundColor Yellow
}
finally {
    Write-Host ""
    Read-Host "Pressione Enter para fechar"
}
