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

    $ExecutarNovamente = $true

    do {
        Clear-Host
        Write-Host "============================================" -ForegroundColor Cyan
        Write-Host "       GHOSTSCRIPT - COMPRESSOR PDF" -ForegroundColor Cyan
        Write-Host "============================================" -ForegroundColor Cyan
        Write-Host "`nExecutavel: $GS" -ForegroundColor Gray
        Write-Host "Versao:     $versao" -ForegroundColor Gray

        try {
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
            Write-Host "6 - EXTREMO  (compactacao agressiva personalizada)" -ForegroundColor Yellow

            $Perfis = @{
                "1" = "/screen"
                "2" = "/ebook"
                "3" = "/printer"
                "4" = "/prepress"
                "5" = "/default"
                "6" = "EXTREMO"
            }

            $Opcao = (Read-Host "`nEscolha uma opcao (1 a 6)").Trim()

            if (-not $Perfis.ContainsKey($Opcao)) {
                throw "Opcao invalida. Escolha um numero de 1 a 6."
            }

            $Perfil = $Perfis[$Opcao]

            # Variaveis exclusivas do modo EXTREMO
            $ModoExtremo = ($Perfil -eq "EXTREMO")
            $DpiEscolhido = $null
            $JpegQualidade = $null
            $EscalaCinza = $false

            if ($ModoExtremo) {
                Write-Host "`n--------------------------------------------" -ForegroundColor Yellow
                Write-Host "       CONFIGURACOES DO MODO EXTREMO" -ForegroundColor Yellow
                Write-Host "--------------------------------------------" -ForegroundColor Yellow

                # 3.1 Resolucao (DPI)
                Write-Host "`nResolucao das imagens (DPI):"
                Write-Host "1 - 150 DPI (compactacao agressiva moderada)"
                Write-Host "2 - 100 DPI (compactacao agressiva)"
                Write-Host "3 - 72 DPI  (compactacao muito agressiva)"
                Write-Host "4 - 50 DPI  (compactacao ultra agressiva)"

                $MapaDpi = @{
                    "1" = 150
                    "2" = 100
                    "3" = 72
                    "4" = 50
                }

                $OpcaoDpi = (Read-Host "Escolha a resolucao (1 a 4)").Trim()
                if (-not $MapaDpi.ContainsKey($OpcaoDpi)) {
                    throw "Opcao de DPI invalida. Escolha 1, 2, 3 ou 4."
                }
                $DpiEscolhido = $MapaDpi[$OpcaoDpi]

                if ($DpiEscolhido -le 72) {
                    Write-Host "AVISO: $DpiEscolhido DPI pode prejudicar bastante documentos digitalizados, letras pequenas, carimbos e assinaturas." -ForegroundColor Yellow
                }

                # 3.2 Qualidade JPEG
                Write-Host "`nQualidade de recompressao JPEG:"
                Write-Host "1 - 60 (melhor legibilidade)"
                Write-Host "2 - 40 (equilibrio agressivo)"
                Write-Host "3 - 25 (compressao alta)"
                Write-Host "4 - 15 (compressao maxima)"

                $MapaJpeg = @{
                    "1" = 60
                    "2" = 40
                    "3" = 25
                    "4" = 15
                }

                $OpcaoJpeg = (Read-Host "Escolha a qualidade JPEG (1 a 4)").Trim()
                if (-not $MapaJpeg.ContainsKey($OpcaoJpeg)) {
                    throw "Opcao de qualidade JPEG invalida. Escolha 1, 2, 3 ou 4."
                }
                $JpegQualidade = $MapaJpeg[$OpcaoJpeg]

                # 3.3 Conversao para escala de cinza
                $RespCinza = (Read-Host "`nConverter imagens e cores para escala de cinza? (S/N)").Trim()
                if ($RespCinza -match '^(S|s)$') {
                    $EscalaCinza = $true
                }
                elseif ($RespCinza -notmatch '^(N|n)$') {
                    throw "Resposta invalida. Informe S ou N."
                }
            }

            # 4. ARQUIVO DE SAIDA
            $Pasta = Split-Path -Parent $Entrada
            $NomeBase = [IO.Path]::GetFileNameWithoutExtension($Entrada)
            $Sufixo = if ($ModoExtremo) { "_extremo.pdf" } else { "_compactado.pdf" }
            $SaidaPadrao = Join-Path $Pasta ($NomeBase + $Sufixo)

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
            $CancelarOperacao = $false
            if (Test-Path -LiteralPath $Saida -PathType Leaf) {
                $Substituir = Read-Host "`nO arquivo de destino ja existe. Substituir? (S/N)"
                if ($Substituir -notmatch '^(S|s)$') {
                    Write-Host "`nOperacao cancelada. O arquivo existente foi preservado." -ForegroundColor Yellow
                    $CancelarOperacao = $true
                }
                else {
                    Remove-Item -LiteralPath $Saida -Force
                }
            }

            if (-not $CancelarOperacao) {
                # 5. RESUMO E CONFIRMACAO
                Write-Host "`n============================================" -ForegroundColor Cyan
                Write-Host "       CONFIRME A OPERACAO" -ForegroundColor Cyan
                Write-Host "============================================" -ForegroundColor Cyan
                Write-Host "Ghostscript: $versao"
                Write-Host "Origem:      $Entrada"
                Write-Host "Destino:     $Saida"
                Write-Host "Perfil:      $Perfil"
                Write-Host "Compatib.:   PDF 1.7"

                if ($ModoExtremo) {
                    $TextoCinza = if ($EscalaCinza) { "Sim (DeviceGray)" } else { "Nao (CMYK convertido para sRGB)" }
                    Write-Host "Resolucao:   $DpiEscolhido DPI (reamostragem por media)" -ForegroundColor Yellow
                    Write-Host "Qual. JPEG:  $JpegQualidade" -ForegroundColor Yellow
                    Write-Host "Esc. Cinza:  $TextoCinza" -ForegroundColor Yellow
                    Write-Host "Extras:      Deduplicacao, limpeza estrutural/ICC/pre-impressao, CCITT 1-bit e fontes nao-padrao em subconjunto" -ForegroundColor Yellow
                }

                $Confirmacao = Read-Host "`nDeseja iniciar a compactacao? (S/N)"
                if ($Confirmacao -notmatch '^(S|s)$') {
                    Write-Host "`nOperacao cancelada." -ForegroundColor Yellow
                    $CancelarOperacao = $true
                }
            }

            if (-not $CancelarOperacao) {
                # 6. EXECUCAO
                Write-Host "`nProcessando PDF..." -ForegroundColor Yellow

                if (-not $ModoExtremo) {
                    $Argumentos = @(
                        "-dBATCH"
                        "-dNOPAUSE"
                        "-sDEVICE=pdfwrite"
                        "-dCompatibilityLevel=1.7"
                        "-dPDFSETTINGS=$Perfil"
                        "-sOutputFile=$Saida"
                        $Entrada
                    )
                }
                else {
                    $Argumentos = @(
                        "-dBATCH"
                        "-dNOPAUSE"
                        "-sDEVICE=pdfwrite"
                        "-dCompatibilityLevel=1.7"
                        "-dPDFSETTINGS=/screen"

                        # Limpeza estrutural, metadados e pre-impressao
                        "-dPreserveMarkedContent=false"
                        "-dDoThumbnails=false"
                        "-dPreserveAnnots=false"
                        "-dCreateJobTicket=false"
                        "-dOverrideICC=true"
                        "-dPreserveHalftoneInfo=false"
                        "-dPreserveOPIComments=false"
                        "-dPreserveOverprintSettings=false"
                        "-dUCRandBGInfo=/Remove"
                        "-dTransferFunctionInfo=/Remove"

                        # Otimizacao de estrutura e fontes (sem embutir fontes padrao do sistema)
                        "-dDetectDuplicateImages=true"
                        "-dCompressPages=true"
                        "-dCompressFonts=true"
                        "-dSubsetFonts=true"
                        "-dEmbedAllFonts=false"
                        "-dCannotEmbedFontPolicy=/Warning"

                        # Reamostragem por media (menor peso JPEG) e resolucao forcada
                        "-dDownsampleColorImages=true"
                        "-dColorImageDownsampleType=/Average"
                        "-dColorImageDownsampleThreshold=1.0"
                        "-dColorImageResolution=$DpiEscolhido"

                        "-dDownsampleGrayImages=true"
                        "-dGrayImageDownsampleType=/Average"
                        "-dGrayImageDownsampleThreshold=1.0"
                        "-dGrayImageResolution=$DpiEscolhido"

                        # Imagens monocromaticas (1-bit) com compressao maxima CCITT Group 4
                        "-dDownsampleMonoImages=true"
                        "-dMonoImageDownsampleType=/Subsample"
                        "-dMonoImageDownsampleThreshold=1.0"
                        "-dMonoImageResolution=$DpiEscolhido"
                        "-dAutoFilterMonoImages=false"
                        "-dMonoImageFilter=/CCITTFaxEncode"

                        # Recompressao JPEG forcada com qualidade selecionada
                        "-dAutoFilterColorImages=false"
                        "-dColorImageFilter=/DCTEncode"
                        "-dAutoFilterGrayImages=false"
                        "-dGrayImageFilter=/DCTEncode"
                        "-dJPEGQ=$JpegQualidade"
                    )

                    if ($EscalaCinza) {
                        $Argumentos += @(
                            "-sColorConversionStrategy=Gray"
                            "-dProcessColorModel=/DeviceGray"
                        )
                    }
                    else {
                        # Converte imagens CMYK para sRGB para economizar 1 canal de cor
                        $Argumentos += @(
                            "-dConvertCMYKImagesToRGB=true"
                            "-sColorConversionStrategy=sRGB"
                        )
                    }

                    $Argumentos += @(
                        "-sOutputFile=$Saida"
                        $Entrada
                    )
                }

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
        }
        catch {
            Write-Host "`nERRO: $($_.Exception.Message)" -ForegroundColor Red
            Write-Host "A operacao foi interrompida." -ForegroundColor Yellow
        }

        # PERGUNTA DE CONTINUACAO OU FINALIZACAO
        Write-Host "`n============================================" -ForegroundColor Cyan
        Write-Host "1 - Executar outra compressao"
        Write-Host "2 - Finalizar"
        Write-Host "============================================" -ForegroundColor Cyan

        do {
            $RespLoop = (Read-Host "Escolha uma opcao (1 ou 2)").Trim()
        } while ($RespLoop -notin @("1", "2"))

        $ExecutarNovamente = ($RespLoop -eq "1")

    } while ($ExecutarNovamente)
}
catch {
    Write-Host "`nERRO: $($_.Exception.Message)" -ForegroundColor Red
    Write-Host "A operacao foi interrompida." -ForegroundColor Yellow
}
finally {
    Write-Host ""
    Read-Host "Pressione Enter para fechar"
}