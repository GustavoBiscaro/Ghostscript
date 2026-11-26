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
Write-Host "       EXTRATOR DE INTERVALOS DE PDF - GHOSTSCRIPT        " -ForegroundColor Cyan
Write-Host "==========================================================" -ForegroundColor Cyan

# 1. Localizar Ghostscript
$gsExe = Encontrar-Ghostscript
if (-not $gsExe) {
    Write-Host "[ERRO] Ghostscript nao encontrado no sistema." -ForegroundColor Red
    Write-Host "Instale o Ghostscript ou adicione a pasta 'bin' ao PATH do Windows." -ForegroundColor Yellow
    Pause
    exit
}

# 2. Selecionar arquivo PDF (sem analise previa)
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
Write-Host "`nArquivo selecionado: $($infoArquivo.Name)" -ForegroundColor Green

# 3. Coletar intervalos de paginas em loop
$intervalos = @()
$ultimaPaginaFinal = 0

do {
    $numeroParte = $intervalos.Count + 1
    Write-Host "`n--- Definindo Parte $numeroParte ---" -ForegroundColor Cyan

    # Input 1: Pagina inicial (sugere a proxima pagina apos o corte anterior)
    do {
        if ($ultimaPaginaFinal -gt 0) {
            $sugestaoInicio = $ultimaPaginaFinal + 1
            $inputInicio = Read-Host "Pagina inicial [ENTER para continuar da pag. $sugestaoInicio]"
            if ([string]::IsNullOrWhiteSpace($inputInicio)) {
                $pagInicio = $sugestaoInicio
                $inicioValido = $true
            } else {
                $pagInicio = 0
                $inicioValido = [int]::TryParse($inputInicio, [ref]$pagInicio) -and ($pagInicio -ge 1)
            }
        } else {
            $inputInicio = Read-Host "Pagina inicial"
            $pagInicio = 0
            $inicioValido = [int]::TryParse($inputInicio, [ref]$pagInicio) -and ($pagInicio -ge 1)
        }

        if (-not $inicioValido) {
            Write-Host "Informe um numero inteiro maior ou igual a 1." -ForegroundColor Yellow
        }
    } while (-not $inicioValido)

    # Input 2: Pagina final
    do {
        $inputFim = Read-Host "Pagina final (deve ser >= $pagInicio)"
        $pagFim = 0
        $fimValido = [int]::TryParse($inputFim, [ref]$pagFim) -and ($pagFim -ge $pagInicio)

        if (-not $fimValido) {
            Write-Host "Informe um numero inteiro maior ou igual a $pagInicio." -ForegroundColor Yellow
        }
    } while (-not $fimValido)

    # Armazena o intervalo na fila
    $intervalos += [PSCustomObject]@{
        Parte  = $numeroParte
        Inicio = $pagInicio
        Fim    = $pagFim
    }
    $ultimaPaginaFinal = $pagFim

    Write-Host "Adicionado: Parte $numeroParte (Paginas $pagInicio ate $pagFim)" -ForegroundColor DarkGray

    # Pergunta se deseja adicionar mais segmentacoes
    do {
        $continuar = (Read-Host "`nDeseja segmentar mais partes? [S/N]").Trim().ToUpper()
    } while ($continuar -notin @("S", "SIM", "N", "NAO", "NÃO"))

} while ($continuar -in @("S", "SIM"))

# 4. Iniciar segmentacao de todos os intervalos definidos
$pastaSaida = Join-Path $infoArquivo.DirectoryName "$($infoArquivo.BaseName)_Intervalos"
if (-not (Test-Path $pastaSaida)) {
    New-Item -ItemType Directory -Path $pastaSaida | Out-Null
}

$totalPartes = $intervalos.Count
Write-Host "`nIniciando geracao de $totalPartes arquivo(s)..." -ForegroundColor Yellow
Write-Host "Pasta de destino: $pastaSaida`n" -ForegroundColor DarkGray

foreach ($item in $intervalos) {
    $nomeSaida = "{0}_Parte_{1:D2}_Pags_{2}-{3}.pdf" -f $infoArquivo.BaseName, $item.Parte, $item.Inicio, $item.Fim
    $caminhoSaida = Join-Path $pastaSaida $nomeSaida

    Write-Host "[$($item.Parte)/$totalPartes] Extraindo paginas $($item.Inicio) ate $($item.Fim)..." -NoNewline

    $gsArgs = @(
        "-sDEVICE=pdfwrite",
        "-dNOPAUSE",
        "-dBATCH",
        "-dSAFER",
        "-dFirstPage=$($item.Inicio)",
        "-dLastPage=$($item.Fim)",
        "-sOutputFile=$caminhoSaida",
        "$ArquivoEntrada"
    )

    & $gsExe $gsArgs 2>$null | Out-Null

    if (Test-Path $caminhoSaida) {
        $tamanhoGeradoMB = [Math]::Round((Get-Item $caminhoSaida).Length / 1MB, 2)
        Write-Host " Concluido ($tamanhoGeradoMB MB)" -ForegroundColor Green
    } else {
        Write-Host " Falha (verifique se o intervalo existe no PDF)" -ForegroundColor Red
    }
}

Write-Host "`n==========================================================" -ForegroundColor Cyan
Write-Host "Segmentacao concluida!" -ForegroundColor Green
Write-Host "==========================================================" -ForegroundColor Cyan
Pause