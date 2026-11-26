param (
    [string]$ArquivoEntrada,
    [double]$LimiteMB = 0
)

[Console]::OutputEncoding = [System.Text.Encoding]::UTF8

function Encontrar-Ghostscript {
    $caminhosComuns = @("gswin64c.exe", "gswin32c.exe", "gs.exe")
    foreach ($cmd in $caminhosComuns) {
        if (Get-Command $cmd -ErrorAction SilentlyContinue) {
            return $cmd
        }
    }
    $pastas = @(
        "$env:ProgramFiles\gs\*\bin\gswin64c.exe",
        "${env:ProgramFiles(x86)}\gs\*\bin\gswin32c.exe"
    )
    foreach ($padrao in $pastas) {
        $encontrado = Get-ChildItem -Path $padrao -ErrorAction SilentlyContinue | Sort-Object FullName -Descending | Select-Object -First 1
        if ($encontrado) {
            return $encontrado.FullName
        }
    }
    return $null
}

$executarNovamente = $true

do {
    Clear-Host
    Write-Host "==========================================================" -ForegroundColor Cyan
    Write-Host "                     PDF INFORMATIVO                      " -ForegroundColor Cyan
    Write-Host "==========================================================" -ForegroundColor Cyan

    try {
        # 1. Localizar Ghostscript
        $gsExe = Encontrar-Ghostscript
        if (-not $gsExe) {
            Write-Host "[ERRO] Ghostscript nao encontrado no sistema." -ForegroundColor Red
            throw "Instale o Ghostscript ou adicione a pasta 'bin' ao PATH do Windows."
        }

        # 2. Selecionar arquivo PDF
        if ([string]::IsNullOrWhiteSpace($ArquivoEntrada)) {
            Write-Host ""
            $ArquivoEntrada = Read-Host "Arraste o arquivo PDF para esta janela ou digite o caminho completo"
        }
        $ArquivoEntrada = $ArquivoEntrada.Trim('"').Trim("'")

        if (-not (Test-Path -Path $ArquivoEntrada -PathType Leaf)) {
            throw "Arquivo nao encontrado: $ArquivoEntrada"
        }

        $infoArquivo = Get-Item $ArquivoEntrada
        $tamanhoBytes = $infoArquivo.Length
        $tamanhoMB = [Math]::Round($tamanhoBytes / 1MB, 2)
        $tamanhoGB = [Math]::Round($tamanhoBytes / 1GB, 2)

        Write-Host "`nArquivo selecionado: $($infoArquivo.Name) ($tamanhoMB MB)" -ForegroundColor DarkGray

        # 3. Variavel: Limite de tamanho definido pelo usuario (em MB)
        $limiteMaximoMB = $LimiteMB
        if ($limiteMaximoMB -le 0) {
            do {
                $inputLimite = Read-Host "`nInforme o limite maximo de tamanho por arquivo (em MB) [ENTER para 300 MB]"
                if ([string]::IsNullOrWhiteSpace($inputLimite)) {
                    $limiteMaximoMB = 300.0
                    $limiteValido = $true
                } else {
                    $valorConvertido = 0.0
                    $limiteValido = [double]::TryParse($inputLimite.Replace(',', '.'), [ref]$valorConvertido) -and ($valorConvertido -gt 0)
                    if ($limiteValido) {
                        $limiteMaximoMB = $valorConvertido
                    } else {
                        Write-Host "Informe um valor numerico maior que zero (ex: 100, 300, 500)." -ForegroundColor Yellow
                    }
                }
            } while (-not $limiteValido)
        }

        Write-Host "`nLendo estrutura do documento (modo rapido)..." -ForegroundColor Yellow

        # 4. Leitura otimizada do numero de paginas via Ghostscript (sem renderizar conteudo)
        $gsArgsPaginas = @(
            "-q",
            "-dNODISPLAY",
            "-dNOSAFER",
            "-c",
            "($($ArquivoEntrada -replace '\\','/')) (r) file runpdfbegin pdfpagecount = quit"
        )
        $totalPaginasStr = & $gsExe $gsArgsPaginas 2>$null
        $totalPaginas = 0

        if (-not [int]::TryParse(($totalPaginasStr | Select-Object -Last 1), [ref]$totalPaginas) -or $totalPaginas -le 0) {
            throw "Nao foi possivel ler o documento. Verifique se esta protegido por senha ou corrompido."
        }

        # 5. Calculos de dimensionamento com base no limite definido pelo usuario
        $mediaPorPaginaMB = $tamanhoMB / $totalPaginas
        $mediaPorPaginaExibicao = [Math]::Round($mediaPorPaginaMB, 3)

        # Maximo de paginas inteiras que cabem dentro do limite sem ultrapassa-lo
        $maxPaginasPorBloco = [int][Math]::Floor($limiteMaximoMB / $mediaPorPaginaMB)
        if ($maxPaginasPorBloco -lt 1) { $maxPaginasPorBloco = 1 }
        if ($maxPaginasPorBloco -gt $totalPaginas) { $maxPaginasPorBloco = $totalPaginas }

        # Total real de divisoes necessarias respeitando a capacidade por bloco
        $totalDivisoes = [int][Math]::Ceiling($totalPaginas / $maxPaginasPorBloco)

        # 6. Exibicao do Relatorio Informativo
        Clear-Host
        Write-Host "==========================================================" -ForegroundColor Cyan
        Write-Host "                     PDF INFORMATIVO                      " -ForegroundColor Cyan
        Write-Host "==========================================================" -ForegroundColor Cyan
        Write-Host "Arquivo              : $($infoArquivo.Name)"
        Write-Host "Tamanho Total        : $tamanhoMB MB ($tamanhoGB GB)" -ForegroundColor White
        Write-Host "Total de Paginas     : $totalPaginas paginas" -ForegroundColor White
        Write-Host "Peso Medio / Pagina  : $mediaPorPaginaExibicao MB"
        Write-Host "Limite Definido      : Maximo de $limiteMaximoMB MB por arquivo" -ForegroundColor Cyan
        Write-Host "----------------------------------------------------------" -ForegroundColor DarkGray

        if ($tamanhoMB -le $limiteMaximoMB) {
            Write-Host "Status               : DENTRO DO LIMITE (Nao precisa dividir)" -ForegroundColor Green
            Write-Host "Divisoes Sugeridas   : 1 arquivo unico ($totalPaginas paginas | $tamanhoMB MB)" -ForegroundColor Green
        } else {
            Write-Host "Status               : EXCEDE $limiteMaximoMB MB (Segmentacao recomendada)" -ForegroundColor Yellow
            Write-Host "Total de Divisoes    : $totalDivisoes parte(s)" -ForegroundColor Green
            Write-Host "Capacidade / Parte   : Ate $maxPaginasPorBloco paginas por arquivo (teto de $limiteMaximoMB MB)" -ForegroundColor Cyan
        }

        Write-Host "----------------------------------------------------------" -ForegroundColor DarkGray
        Write-Host "GRAFICO / MAPA DE DIVISAO POR PAGINAS:" -ForegroundColor Cyan

        # Calcula e exibe cada faixa sugerida com barra visual de ocupacao
        $paginaAtual = 1
        $parte = 1

        while ($paginaAtual -le $totalPaginas) {
            $paginaFim = $paginaAtual + $maxPaginasPorBloco - 1
            if ($paginaFim -gt $totalPaginas) {
                $paginaFim = $totalPaginas
            }

            $qtdPaginasBloco = $paginaFim - $paginaAtual + 1
            $tamanhoEstimadoBloco = [Math]::Round($qtdPaginasBloco * $mediaPorPaginaMB, 2)

            # Barra visual proporcional ao limite definido (20 blocos)
            $percentual = [Math]::Min(100, [Math]::Round(($tamanhoEstimadoBloco / $limiteMaximoMB) * 100))
            $blocosCheios = [int][Math]::Round(($percentual / 100) * 15)
            $barraVisual = ("#" * $blocosCheios).PadRight(15, "-")

            Write-Host ("  Parte {0:D2} [{1}] {2,3}% -> Pags {3} a {4} ({5} pags | ~{6} MB)" -f `
                $parte, $barraVisual, $percentual, $paginaAtual, $paginaFim, $qtdPaginasBloco, $tamanhoEstimadoBloco)

            $paginaAtual = $paginaFim + 1
            $parte++
        }

        Write-Host "==========================================================" -ForegroundColor Cyan
        Write-Host "Modo apenas informativo: nenhum arquivo foi alterado/criado." -ForegroundColor DarkGray
    }
    catch {
        Write-Host "`n[ERRO] $($_.Exception.Message)" -ForegroundColor Red
    }

    # Limpa os parametros para solicitar novos dados caso o usuario opte por continuar
    $ArquivoEntrada = $null
    $LimiteMB = 0

    Write-Host "`n==========================================================" -ForegroundColor Cyan
    Write-Host "1 - Executar nova analise"
    Write-Host "2 - Finalizar"
    Write-Host "==========================================================" -ForegroundColor Cyan

    do {
        $respLoop = (Read-Host "Escolha uma opcao (1 ou 2)").Trim()
    } while ($respLoop -notin @("1", "2"))

    $executarNovamente = ($respLoop -eq "1")

} while ($executarNovamente)