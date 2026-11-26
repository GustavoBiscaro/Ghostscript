# ============================================================
# GHOSTSCRIPT - CONVERSOR UNIVERSAL INTERATIVO
# Compativel com Windows PowerShell 5.1
# ============================================================

param (
    [string]$ArquivoEntrada
)

$ErrorActionPreference = "Stop"
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8

function Read-PathInput {
    param([string]$Prompt)
    $value = Read-Host $Prompt
    if ($null -eq $value) { return "" }
    return $value.Trim().Trim('"').Trim("'")
}

function Encontrar-Ghostscript {
    $caminhosComuns = @("gswin64c.exe", "gswin32c.exe", "gs.exe")
    foreach ($cmd in $caminhosComuns) {
        $found = Get-Command $cmd -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($found) { return $found.Source }
    }
    $pastas = @(
        "$env:ProgramFiles\gs\*\bin\gswin64c.exe",
        "${env:ProgramFiles(x86)}\gs\*\bin\gswin32c.exe"
    )
    foreach ($padrao in $pastas) {
        $encontrado = Get-ChildItem -Path $padrao -ErrorAction SilentlyContinue | Sort-Object FullName -Descending | Select-Object -First 1
        if ($encontrado) { return $encontrado.FullName }
    }
    return $null
}

try {
    # 1. LOCALIZAR EXECUTAVEL
    $GS = Encontrar-Ghostscript
    if (-not $GS) {
        Clear-Host
        Write-Host "Ghostscript nao foi encontrado no PATH." -ForegroundColor Yellow
        $GS = Read-PathInput "Informe o caminho completo de gswin64c.exe"
        if ([string]::IsNullOrWhiteSpace($GS) -or -not (Test-Path -LiteralPath $GS -PathType Leaf)) {
            throw "Executavel do Ghostscript nao encontrado."
        }
    }

    $versao = & $GS --version 2>&1
    if ($LASTEXITCODE -ne 0) {
        throw "Nao foi possivel consultar a versao do Ghostscript."
    }

    $ExecutarNovamente = $true
    $PrimeiraExecucao = $true

    do {
        Clear-Host
        Write-Host "==========================================================" -ForegroundColor Cyan
        Write-Host "         GHOSTSCRIPT - CONVERSOR UNIVERSAL                " -ForegroundColor Cyan
        Write-Host "==========================================================" -ForegroundColor Cyan
        Write-Host "Executavel : $GS" -ForegroundColor Gray
        Write-Host "Versao     : $versao" -ForegroundColor Gray

        try {
            # 2. ARQUIVO DE ENTRADA (.pdf, .ps, .eps)
            if ($PrimeiraExecucao -and -not [string]::IsNullOrWhiteSpace($ArquivoEntrada)) {
                $EntradaInformada = $ArquivoEntrada.Trim().Trim('"').Trim("'")
            } else {
                Write-Host "`nFormatos de entrada aceitos: .pdf, .ps, .eps" -ForegroundColor DarkGray
                $EntradaInformada = Read-PathInput "Arraste ou informe o caminho do arquivo de origem"
            }
            $PrimeiraExecucao = $false

            if ([string]::IsNullOrWhiteSpace($EntradaInformada) -or -not (Test-Path -LiteralPath $EntradaInformada -PathType Leaf)) {
                throw "Arquivo de origem nao encontrado."
            }

            $Entrada = (Resolve-Path -LiteralPath $EntradaInformada).Path
            $infoEntrada = Get-Item -LiteralPath $Entrada

            if ($infoEntrada.Extension -notin @(".pdf", ".ps", ".eps")) {
                throw "Extensao nao suportada ($($infoEntrada.Extension)). Use .pdf, .ps ou .eps."
            }

            # 3. MENU DE FORMATOS DE CONVERSAO
            Write-Host "`n==========================================================" -ForegroundColor Cyan
            Write-Host "       SELECIONE O FORMATO DE DESTINO" -ForegroundColor Cyan
            Write-Host "==========================================================" -ForegroundColor Cyan
            Write-Host "[IMAGENS RASTERIZADAS]" -ForegroundColor Yellow
            Write-Host "  1  - PNG Colorido 24-bit          (png16m)"
            Write-Host "  2  - PNG Fundo Transparente       (pngalpha)"
            Write-Host "  3  - PNG Escala de Cinza          (pnggray)"
            Write-Host "  4  - PNG Preto e Branco 1-bit     (pngmono)"
            Write-Host "  5  - JPEG Colorido                (jpeg)"
            Write-Host "  6  - JPEG Escala de Cinza         (jpeggray)"
            Write-Host "  7  - TIFF Colorido RGB            (tiff24nc)"
            Write-Host "  8  - TIFF Grafica CMYK            (tiff32nc)"
            Write-Host "  9  - TIFF Escala de Cinza         (tiffgray)"
            Write-Host "  10 - TIFF Fax/Scan P&B Compactado (tiffg4)"
            Write-Host "  11 - BMP Colorido 24-bit          (bmp16m)"

            Write-Host "`n[DOCUMENTOS E VETORES]" -ForegroundColor Yellow
            Write-Host "  12 - PDF Padrao (1.7)             (pdfwrite - ideal p/ PS/EPS -> PDF)"
            Write-Host "  13 - PDF/A-1b                     (Arquivamento longo prazo ISO 19005-1)"
            Write-Host "  14 - PDF/A-2b                     (Arquivamento moderno ISO 19005-2)"
            Write-Host "  15 - PostScript (.ps)             (ps2write)"
            Write-Host "  16 - Encapsulated PS (.eps)       (eps2write - 1 arquivo por pagina)"

            Write-Host "`n[EXTRACAO DE CONTEUDO]" -ForegroundColor Yellow
            Write-Host "  17 - Texto Puro (.txt)            (txtwrite - extrai texto UTF-8)"

            $MapaFormatos = @{
                "1"  = @{ Device = "png16m";    Ext = "png"; Tipo = "Imagem";   MultiArquivo = $true;  Nome = "PNG Colorido" }
                "2"  = @{ Device = "pngalpha";  Ext = "png"; Tipo = "Imagem";   MultiArquivo = $true;  Nome = "PNG Transparente" }
                "3"  = @{ Device = "pnggray";   Ext = "png"; Tipo = "Imagem";   MultiArquivo = $true;  Nome = "PNG Cinza" }
                "4"  = @{ Device = "pngmono";   Ext = "png"; Tipo = "Imagem";   MultiArquivo = $true;  Nome = "PNG P&B 1-bit" }
                "5"  = @{ Device = "jpeg";      Ext = "jpg"; Tipo = "Imagem";   MultiArquivo = $true;  Nome = "JPEG Colorido" }
                "6"  = @{ Device = "jpeggray";  Ext = "jpg"; Tipo = "Imagem";   MultiArquivo = $true;  Nome = "JPEG Cinza" }
                "7"  = @{ Device = "tiff24nc";  Ext = "tif"; Tipo = "Imagem";   MultiArquivo = $true;  Nome = "TIFF RGB" }
                "8"  = @{ Device = "tiff32nc";  Ext = "tif"; Tipo = "Imagem";   MultiArquivo = $true;  Nome = "TIFF CMYK" }
                "9"  = @{ Device = "tiffgray";  Ext = "tif"; Tipo = "Imagem";   MultiArquivo = $true;  Nome = "TIFF Cinza" }
                "10" = @{ Device = "tiffg4";    Ext = "tif"; Tipo = "Imagem";   MultiArquivo = $true;  Nome = "TIFF Group 4" }
                "11" = @{ Device = "bmp16m";    Ext = "bmp"; Tipo = "Imagem";   MultiArquivo = $true;  Nome = "BMP Colorido" }
                "12" = @{ Device = "pdfwrite";  Ext = "pdf"; Tipo = "PDF";      MultiArquivo = $false; Nome = "PDF 1.7" }
                "13" = @{ Device = "pdfwrite";  Ext = "pdf"; Tipo = "PDFA1";    MultiArquivo = $false; Nome = "PDF/A-1b" }
                "14" = @{ Device = "pdfwrite";  Ext = "pdf"; Tipo = "PDFA2";    MultiArquivo = $false; Nome = "PDF/A-2b" }
                "15" = @{ Device = "ps2write";  Ext = "ps";  Tipo = "Vetor";    MultiArquivo = $false; Nome = "PostScript" }
                "16" = @{ Device = "eps2write"; Ext = "eps"; Tipo = "Vetor";    MultiArquivo = $true;  Nome = "EPS" }
                "17" = @{ Device = "txtwrite";  Ext = "txt"; Tipo = "Texto";    MultiArquivo = $false; Nome = "Texto Puro" }
            }

            $Opcao = (Read-Host "`nEscolha uma opcao (1 a 17)").Trim()
            if (-not $MapaFormatos.ContainsKey($Opcao)) {
                throw "Opcao invalida. Escolha um numero de 1 a 17."
            }
            $Config = $MapaFormatos[$Opcao]

            # 4. INTERVALO DE PAGINAS (OPCIONAL)
            $PagInicio = $null
            $PagFim = $null
            $FiltrarPaginas = (Read-Host "`nConverter apenas um intervalo especifico de paginas? [S/N - ENTER = Todas]").Trim()
            if ($FiltrarPaginas -match '^(S|s)$') {
                $inIni = Read-Host "Pagina inicial"
                $inFim = Read-Host "Pagina final"
                $p1 = 0; $p2 = 0
                if (-not ([int]::TryParse($inIni, [ref]$p1) -and [int]::TryParse($inFim, [ref]$p2) -and $p1 -ge 1 -and $p2 -ge $p1)) {
                    throw "Intervalo de paginas invalido."
                }
                $PagInicio = $p1
                $PagFim = $p2
            }

            # 5. PARAMETROS ESPECIFICOS POR TIPO
            $Dpi = 150
            $QualidadeJpeg = 85
            $EstrategiaCorPDFA = "RGB"

            if ($Config.Tipo -eq "Imagem") {
                Write-Host "`nResolucao de saida (DPI):" -ForegroundColor Cyan
                Write-Host "  1 - 72 DPI  (Tela / Web leve)"
                Write-Host "  2 - 150 DPI (Equilibrio padrao)"
                Write-Host "  3 - 300 DPI (Alta definicao / Impressao)"
                Write-Host "  4 - 600 DPI (Qualidade maxima / Arquivamento)"
                Write-Host "  5 - Personalizado"
                $opDpi = (Read-Host "Escolha (1 a 5) [ENTER = 150 DPI]").Trim()
                switch ($opDpi) {
                    "1" { $Dpi = 72 }
                    "2" { $Dpi = 150 }
                    ""  { $Dpi = 150 }
                    "3" { $Dpi = 300 }
                    "4" { $Dpi = 600 }
                    "5" {
                        $customDpi = 0
                        if (-not [int]::TryParse((Read-Host "Digite o DPI desejado (ex: 200)"), [ref]$customDpi) -or $customDpi -lt 10) {
                            throw "DPI invalido."
                        }
                        $Dpi = $customDpi
                    }
                    default { throw "Opcao de DPI invalida." }
                }

                if ($Config.Device -in @("jpeg", "jpeggray")) {
                    $inJpeg = (Read-Host "Qualidade JPEG (1 a 100) [ENTER = 85]").Trim()
                    if (-not [string]::IsNullOrWhiteSpace($inJpeg)) {
                        $q = 0
                        if (-not [int]::TryParse($inJpeg, [ref]$q) -or $q -lt 1 -or $q -gt 100) {
                            throw "Qualidade JPEG deve ser entre 1 e 100."
                        }
                        $QualidadeJpeg = $q
                    }
                }
            }
            elseif ($Config.Tipo -in @("PDFA1", "PDFA2")) {
                $opCor = (Read-Host "`nPerfil de cor do PDF/A: [1] RGB (Tela/Digital) ou [2] CMYK (Grafica) [ENTER = 1]").Trim()
                if ($opCor -eq "2") { $EstrategiaCorPDFA = "CMYK" }
            }

            # 6. DESTINO DE SAIDA
            $PastaDestino = Join-Path $infoEntrada.DirectoryName "$($infoEntrada.BaseName)_Convertido_$($Config.Ext.ToUpper())"
            if (-not (Test-Path -LiteralPath $PastaDestino)) {
                New-Item -ItemType Directory -Path $PastaDestino -Force | Out-Null
            }

            if ($Config.MultiArquivo) {
                $Saida = Join-Path $PastaDestino "$($infoEntrada.BaseName)_pag_%03d.$($Config.Ext)"
            } else {
                $sufixo = if ($Config.Tipo -like "PDFA*") { "_$($Config.Tipo)" } else { "_convertido" }
                $Saida = Join-Path $PastaDestino "$($infoEntrada.BaseName)$sufixo.$($Config.Ext)"
            }

            # 7. MONTAR ARGUMENTOS DO GHOSTSCRIPT
            $Argumentos = @(
                "-dBATCH",
                "-dNOPAUSE",
                "-dSAFER",
                "-sDEVICE=$($Config.Device)"
            )

            if ($null -ne $PagInicio -and $null -ne $PagFim) {
                $Argumentos += @(
                    "-dFirstPage=$PagInicio",
                    "-dLastPage=$PagFim"
                )
            }

            if ($Config.Tipo -eq "Imagem") {
                $Argumentos += "-r$Dpi"
                if ($Config.Device -in @("jpeg", "jpeggray")) {
                    $Argumentos += "-dJPEGQ=$QualidadeJpeg"
                }
            }
            elseif ($Config.Tipo -eq "PDF") {
                $Argumentos += "-dCompatibilityLevel=1.7"
            }
            elseif ($Config.Tipo -in @("PDFA1", "PDFA2")) {
                $nivelPDFA = if ($Config.Tipo -eq "PDFA1") { 1 } else { 2 }
                $Argumentos += @(
                    "-dPDFA=$nivelPDFA",
                    "-dPDFACompatibilityPolicy=1",
                    "-sColorConversionStrategy=$EstrategiaCorPDFA",
                    "-dUseCIEColor"
                )
            }

            $Argumentos += @(
                "-sOutputFile=$Saida",
                $Entrada
            )

            # 8. EXECUCAO
            Write-Host "`nConvertendo '$($infoEntrada.Name)' para $($Config.Nome)..." -ForegroundColor Yellow
            & $GS @Argumentos 2>&1 | Out-Null

            if ($LASTEXITCODE -ne 0) {
                throw "Ghostscript retornou erro durante a conversao (Codigo: $LASTEXITCODE)."
            }

            $arquivosGerados = Get-ChildItem -LiteralPath $PastaDestino -Filter "*.$($Config.Ext)"
            if ($arquivosGerados.Count -eq 0) {
                throw "Nenhum arquivo foi gerado na pasta de destino."
            }

            $tamanhoTotalMB = [Math]::Round(($arquivosGerados | Measure-Object -Property Length -Sum).Sum / 1MB, 2)

            Write-Host "`n==========================================================" -ForegroundColor Green
            Write-Host "CONVERSAO CONCLUIDA COM SUCESSO!" -ForegroundColor Green
            Write-Host "==========================================================" -ForegroundColor Green
            Write-Host "Formato        : $($Config.Nome) (.$($Config.Ext))"
            Write-Host "Arquivos Ger.  : $($arquivosGerados.Count) arquivo(s)"
            Write-Host "Tamanho Total  : $tamanhoTotalMB MB"
            Write-Host "Pasta Destino  : $PastaDestino" -ForegroundColor Cyan
        }
        catch {
            Write-Host "`nERRO: $($_.Exception.Message)" -ForegroundColor Red
            Write-Host "A conversao foi interrompida." -ForegroundColor Yellow
        }

        # 9. LOOP DE CONTINUACAO
        Write-Host "`n==========================================================" -ForegroundColor Cyan
        Write-Host "1 - Executar outra conversao"
        Write-Host "2 - Finalizar"
        Write-Host "==========================================================" -ForegroundColor Cyan

        do {
            $RespLoop = (Read-Host "Escolha uma opcao (1 ou 2)").Trim()
        } while ($RespLoop -notin @("1", "2"))

        $ExecutarNovamente = ($RespLoop -eq "1")

    } while ($ExecutarNovamente)
}
catch {
    Write-Host "`nERRO CRITICO: $($_.Exception.Message)" -ForegroundColor Red
    Read-Host "Pressione Enter para fechar"
}