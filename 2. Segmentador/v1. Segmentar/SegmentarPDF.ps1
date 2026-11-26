param (
    [string]$ArquivoEntrada
)

[Console]::OutputEncoding = [System.Text.Encoding]::UTF8

function Encontrar-Ghostscript {
    $caminhosComuns = @(
        "gswin64c.exe",
        "gswin32c.exe",
        "gs.exe"
    )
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

Clear-Host
Write-Host "==========================================================" -ForegroundColor Cyan
Write-Host "          SEGMENTADOR DE PDF VIA GHOSTSCRIPT              " -ForegroundColor Cyan
Write-Host "==========================================================" -ForegroundColor Cyan

# 1. Localizar Ghostscript
$gsExe = Encontrar-Ghostscript
if (-not $gsExe) {
    Write-Host "[ERRO] Ghostscript nao encontrado no sistema." -ForegroundColor Red
    Write-Host "Instale o Ghostscript ou adicione a pasta 'bin' ao PATH do Windows." -ForegroundColor Yellow
    Pause
    exit
}

# 2. Selecionar arquivo PDF (via parametro arrastar-e-soltar ou digitado)
if ([string]::IsNullOrWhiteSpace($ArquivoEntrada)) {
    Write-Host ""
    $ArquivoEntrada = Read-Host "Arraste o arquivo PDF para esta janela ou digite o caminho completo"
}
$ArquivoEntrada = $ArquivoEntrada.Trim('"').Trim("'")

if (-not (Test-Path -Path $ArquivoEntrada -PathType Leaf)) {
    Write-Host "[ERRO] Arquivo nao encontrado: $ArquivoEntrada" -ForegroundColor Red
    Pause
    exit
}

$infoArquivo = Get-Item $ArquivoEntrada
$tamanhoBytes = $infoArquivo.Length
$tamanhoMB = [Math]::Round($tamanhoBytes / 1MB, 2)
$tamanhoGB = [Math]::Round($tamanhoBytes / 1GB, 2)

Write-Host "`nAnalisando documento com Ghostscript..." -ForegroundColor Yellow

# 3. Obter total de paginas via Ghostscript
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
    Write-Host "[ERRO] Nao foi possivel ler o numero de paginas do PDF. Verifique se o arquivo esta protegido por senha ou corrompido." -ForegroundColor Red
    Pause
    exit
}

Write-Host "----------------------------------------------------------" -ForegroundColor DarkGray
Write-Host "Arquivo        : $($infoArquivo.Name)"
Write-Host "Tamanho Total  : $tamanhoMB MB ($tamanhoGB GB)" -ForegroundColor Green
Write-Host "Total Paginas  : $totalPaginas paginas"
Write-Host "Media/Pagina   : $([Math]::Round($tamanhoMB / $totalPaginas, 2)) MB"
Write-Host "----------------------------------------------------------" -ForegroundColor DarkGray

# 4. Perguntar limite maximo por parte
do {
    $inputLimite = Read-Host "`nQual tamanho maximo das partes segmentadas (em MB)? [Ex: 500]"
    $limiteMB = 0
} while (-not [double]::TryParse($inputLimite.Replace(',', '.'), [ref]$limiteMB) -or $limiteMB -le 0)

# 5. Calcular sugestao recomendada: N = Teto(Tamanho / Limite)
$partesRecomendadas = [int][Math]::Ceiling($tamanhoMB / $limiteMB)
if ($partesRecomendadas -lt 1) { $partesRecomendadas = 1 }
if ($partesRecomendadas -gt $totalPaginas) { $partesRecomendadas = $totalPaginas }

$mediaEstimada = [Math]::Round($tamanhoMB / $partesRecomendadas, 2)

Write-Host "`n>>> RECOMENDACAO DO SISTEMA <<<" -ForegroundColor Cyan
Write-Host "Para respeitar o limite de $limiteMB MB, recomenda-se dividir em: " -NoNewline
Write-Host "$partesRecomendadas parte(s)" -ForegroundColor Green
Write-Host "(Tamanho medio estimado por parte: ~$mediaEstimada MB)" -ForegroundColor DarkGray

# 6. Perguntar em quantas partes segmentar (Enter aceita a recomendacao)
do {
    $inputPartes = Read-Host "`nEm quantas partes deseja segmentar? [Pressione ENTER para aceitar $partesRecomendadas]"
    if ([string]::IsNullOrWhiteSpace($inputPartes)) {
        $numPartes = $partesRecomendadas
        $valido = $true
    } else {
        $numPartes = 0
        $valido = [int]::TryParse($inputPartes, [ref]$numPartes) -and ($numPartes -ge 1) -and ($numPartes -le $totalPaginas)
        if (-not $valido) {
            Write-Host "Informe um numero inteiro entre 1 e $totalPaginas." -ForegroundColor Yellow
        }
    }
} while (-not $valido)

# 7. Preparar pasta de saida e distribuicao equilibrada de paginas
$pastaSaida = Join-Path $infoArquivo.DirectoryName "$($infoArquivo.BaseName)_Segmentado"
if (-not (Test-Path $pastaSaida)) {
    New-Item -ItemType Directory -Path $pastaSaida | Out-Null
}

$paginasBase = [Math]::Floor($totalPaginas / $numPartes)
$paginasResto = $totalPaginas % $numPartes
$paginaAtual = 1

Write-Host "`nIniciando segmentacao em $numPartes partes..." -ForegroundColor Yellow
Write-Host "Pasta de destino: $pastaSaida`n" -ForegroundColor DarkGray

for ($i = 1; $i -le $numPartes; $i++) {
    # Distribui o resto nas ultimas partes (ex: 101 dividido em 2 -> 50 e 51)
    $qtdPaginasParte = $paginasBase
    if ($i -gt ($numPartes - $paginasResto)) {
        $qtdPaginasParte++
    }

    $paginaFim = $paginaAtual + $qtdPaginasParte - 1
    $nomeSaida = "{0}_Parte_{1:D2}_de_{2:D2}.pdf" -f $infoArquivo.BaseName, $i, $numPartes
    $caminhoSaida = Join-Path $pastaSaida $nomeSaida

    Write-Host "[$i/$numPartes] Gerando paginas $paginaAtual ate $paginaFim..." -NoNewline

    $gsArgsSplit = @(
        "-sDEVICE=pdfwrite",
        "-dNOPAUSE",
        "-dBATCH",
        "-dSAFER",
        "-dFirstPage=$paginaAtual",
        "-dLastPage=$paginaFim",
        "-sOutputFile=$caminhoSaida",
        "$ArquivoEntrada"
    )

    & $gsExe $gsArgsSplit 2>$null | Out-Null

    if (Test-Path $caminhoSaida) {
        $tamanhoGeradoMB = [Math]::Round((Get-Item $caminhoSaida).Length / 1MB, 2)
        $corStatus = if ($tamanhoGeradoMB -gt $limiteMB) { "Yellow" } else { "Green" }
        Write-Host " Concluido ($tamanhoGeradoMB MB)" -ForegroundColor $corStatus
    } else {
        Write-Host " Falha ao gerar parte!" -ForegroundColor Red
    }

    $paginaAtual = $paginaFim + 1
}

Write-Host "`n==========================================================" -ForegroundColor Cyan
Write-Host "Processo finalizado! Arquivos salvos na pasta criada." -ForegroundColor Green
Write-Host "==========================================================" -ForegroundColor Cyan
Pause