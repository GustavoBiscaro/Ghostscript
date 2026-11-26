param (
    [string]$ArquivoEntrada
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

Clear-Host
Write-Host "==========================================================" -ForegroundColor Cyan
Write-Host "                     PDF INFORMATIVO                      " -ForegroundColor Cyan
Write-Host "==========================================================" -ForegroundColor Cyan

# 1. Localizar Ghostscript
$gsExe = Encontrar-Ghostscript
if (-not $gsExe) {
    Write-Host "[ERRO] Ghostscript nao encontrado no sistema." -ForegroundColor Red
    Write-Host "Instale o Ghostscript ou adicione a pasta 'bin' ao PATH do Windows." -ForegroundColor Yellow
    Pause
    exit
}

# 2. Selecionar arquivo PDF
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
$limiteMaximoMB = 300.0
$tamanhoBytes = $infoArquivo.Length
$tamanhoMB = [Math]::Round($tamanhoBytes / 1MB, 2)
$tamanhoGB = [Math]::Round($tamanhoBytes / 1GB, 2)

Write-Host "`nLendo estrutura do documento (modo rapido)..." -ForegroundColor Yellow

# 3. Leitura otimizada do numero de paginas via Ghostscript (sem renderizar conteudo)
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
    Write-Host "[ERRO] Nao foi possivel ler o documento. Verifique se esta protegido por senha ou corrompido." -ForegroundColor Red
    Pause
    exit
}

# 4. Calculos de dimensionamento (Limite estrito de 300 MB)
$mediaPorPaginaMB = $tamanhoMB / $totalPaginas
$mediaPorPaginaExibicao = [Math]::Round($mediaPorPaginaMB, 3)

# Total de divisoes necessarias para nao ultrapassar 300 MB
$totalDivisoes = [int][Math]::Ceiling($tamanhoMB / $limiteMaximoMB)
if ($totalDivisoes -lt 1) { $totalDivisoes = 1 }
if ($totalDivisoes -gt $totalPaginas) { $totalDivisoes = $totalPaginas }

# Maximo de paginas que cabem dentro de 300 MB com base na media do arquivo
$maxPaginasPorBloco = [int][Math]::Floor($limiteMaximoMB / $mediaPorPaginaMB)
if ($maxPaginasPorBloco -lt 1) { $maxPaginasPorBloco = 1 }
if ($maxPaginasPorBloco -gt $totalPaginas) { $maxPaginasPorBloco = $totalPaginas }

# 5. Exibicao do Relatorio Informativo
Clear-Host
Write-Host "==========================================================" -ForegroundColor Cyan
Write-Host "                     PDF INFORMATIVO                      " -ForegroundColor Cyan
Write-Host "==========================================================" -ForegroundColor Cyan
Write-Host "Arquivo              : $($infoArquivo.Name)"
Write-Host "Tamanho Total        : $tamanhoMB MB ($tamanhoGB GB)" -ForegroundColor White
Write-Host "Total de Paginas     : $totalPaginas paginas" -ForegroundColor White
Write-Host "Peso Medio / Pagina  : $mediaPorPaginaExibicao MB"
Write-Host "Regra de Limite      : Maximo de 300 MB por arquivo" -ForegroundColor DarkGray
Write-Host "----------------------------------------------------------" -ForegroundColor DarkGray

if ($tamanhoMB -le $limiteMaximoMB) {
    Write-Host "Status               : DENTRO DO LIMITE (Nao precisa dividir)" -ForegroundColor Green
    Write-Host "Divisoes Sugeridas   : 1 arquivo unico ($totalPaginas paginas | $tamanhoMB MB)" -ForegroundColor Green
} else {
    Write-Host "Status               : EXCEDE 300 MB (Segmentacao recomendada)" -ForegroundColor Yellow
    Write-Host "Total de Divisoes    : $totalDivisoes parte(s)" -ForegroundColor Green
    Write-Host "Capacidade / Parte   : Ate $maxPaginasPorBloco paginas por arquivo (teto de 300 MB)" -ForegroundColor Cyan
}

Write-Host "----------------------------------------------------------" -ForegroundColor DarkGray
Write-Host "SUGESTAO DE DIVISAO POR PAGINAS:" -ForegroundColor Cyan

# Calcula e exibe cada faixa sugerida sem ultrapassar o teto de 300 MB
$paginaAtual = 1
$parte = 1

while ($paginaAtual -le $totalPaginas) {
    $paginaFim = $paginaAtual + $maxPaginasPorBloco - 1
    if ($paginaFim -gt $totalPaginas) {
        $paginaFim = $totalPaginas
    }

    $qtdPaginasBloco = $paginaFim - $paginaAtual + 1
    $tamanhoEstimadoBloco = [Math]::Round($qtdPaginasBloco * $mediaPorPaginaMB, 2)

    Write-Host ("  Parte {0:D2} -> Paginas {1} ate {2} ({3} pags | ~{4} MB)" -f $parte, $paginaAtual, $paginaFim, $qtdPaginasBloco, $tamanhoEstimadoBloco)

    $paginaAtual = $paginaFim + 1
    $parte++
}

Write-Host "==========================================================" -ForegroundColor Cyan
Write-Host "Modo apenas informativo: nenhum arquivo foi alterado/criado." -ForegroundColor DarkGray
Write-Host ""
Pause