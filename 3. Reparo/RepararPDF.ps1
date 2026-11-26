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

function Diagnosticar-PDF {
    param (
        [string]$GsPath,
        [string]$PdfPath
    )

    # Executa leitura completa em dispositivo nulo para capturar avisos e erros estruturais
    $argsDiag = @(
        "-dNOPAUSE",
        "-dBATCH",
        "-dSAFER",
        "-sDEVICE=nullpage",
        "$PdfPath"
    )

    $saidaBruta = & $GsPath $argsDiag 2>&1 | Out-String
    $linhas = $saidaBruta -split "`r?`n"

    $avisos = @()
    $erros = @()
    $totalPaginas = 0

    foreach ($linha in $linhas) {
        if ($linha -match "Processing pages 1 through (\d+)") {
            $totalPaginas = [int]$matches[1]
        }
        elseif ($linha -match "(?i)(\*\*\*\* Warning:|Warning:)") {
            $avisos += $linha.Trim()
        }
        elseif ($linha -match "(?i)(\*\*\*\* Error:|Error:|Unrecoverable error)") {
            $erros += $linha.Trim()
        }
    }

    return [PSCustomObject]@{
        Paginas = $totalPaginas
        Avisos  = ($avisos | Select-Object -Unique)
        Erros   = ($erros | Select-Object -Unique)
        Bruto   = $saidaBruta
    }
}

Clear-Host
Write-Host "==========================================================" -ForegroundColor Cyan
Write-Host "        DIAGNOSTICO E REPARO DE PDF - GHOSTSCRIPT         " -ForegroundColor Cyan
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
$tamanhoMB = [Math]::Round($infoArquivo.Length / 1MB, 2)

# Verifica cabecalho basico %PDF-
$bytesCabecalho = Get-Content -Path $ArquivoEntrada -Encoding Byte -TotalCount 1024 -ErrorAction SilentlyContinue
$textoCabecalho = [System.Text.Encoding]::ASCII.GetString($bytesCabecalho)
$temAssinaturaPDF = $textoCabecalho -match "%PDF-(\d\.\d)"
$versaoPDF = if ($temAssinaturaPDF) { $matches[1] } else { "Desconhecida / Cabecalho deslocado" }

Write-Host "`nAnalisando integridade estrutural do documento..." -ForegroundColor Yellow
$diagInicial = Diagnosticar-PDF -GsPath $gsExe -PdfPath $ArquivoEntrada

# 3. Exibir Boletim de Saude do Documento
Write-Host "`n----------------------------------------------------------" -ForegroundColor DarkGray
Write-Host "BOLETIM DE SAUDE DO DOCUMENTO" -ForegroundColor White
Write-Host "----------------------------------------------------------" -ForegroundColor DarkGray
Write-Host "Arquivo         : $($infoArquivo.Name)"
Write-Host "Tamanho Atual   : $tamanhoMB MB"
Write-Host "Versao PDF      : $versaoPDF"
Write-Host "Paginas Lidas   : $($diagInicial.Paginas)"

if ($diagInicial.Erros.Count -gt 0) {
    Write-Host "Estado Geral    : CRITICO (Erros graves detectados)" -ForegroundColor Red
} elseif ($diagInicial.Avisos.Count -gt 0) {
    Write-Host "Estado Geral    : ALERTA (Inconsistencias estruturais encontradas)" -ForegroundColor Yellow
} elseif ($diagInicial.Paginas -eq 0) {
    Write-Host "Estado Geral    : ILEGIVEL (Arquivo vazio, criptografado ou severamente corrompido)" -ForegroundColor Red
} else {
    Write-Host "Estado Geral    : SAUDAVEL (Nenhum erro estrutural detectado)" -ForegroundColor Green
}

if ($diagInicial.Avisos.Count -gt 0) {
    Write-Host "`n[Avisos encontrados ($($diagInicial.Avisos.Count))]:" -ForegroundColor Yellow
    $diagInicial.Avisos | Select-Object -First 8 | ForEach-Object { Write-Host "  - $_" -ForegroundColor DarkYellow }
}

if ($diagInicial.Erros.Count -gt 0) {
    Write-Host "`n[Erros encontrados ($($diagInicial.Erros.Count))]:" -ForegroundColor Red
    $diagInicial.Erros | Select-Object -First 8 | ForEach-Object { Write-Host "  - $_" -ForegroundColor Red }
}
Write-Host "----------------------------------------------------------" -ForegroundColor DarkGray

# 4. Menu de Acoes
Write-Host "`nSelecione o modo de operacao:" -ForegroundColor Cyan
Write-Host "  [1] Reparo Padrao (Reconstroi tabela XREF e estrutura mantendo qualidade original)"
Write-Host "  [2] Reparo Profundo + Compatibilidade (Converte para PDF 1.4 e corrige fontes/objetos)"
Write-Host "  [3] Sair (Manter apenas o diagnostico)"

do {
    $opcao = Read-Host "`nDigite a opcao desejada [1, 2 ou 3]"
} while ($opcao -notin @("1", "2", "3"))

if ($opcao -eq "3") {
    Write-Host "`nOperacao encerrada pelo usuario." -ForegroundColor DarkGray
    exit
}

# 5. Executar Reparo
$sufixo = if ($opcao -eq "1") { "_Reparado" } else { "_ReparoProfundo" }
$caminhoSaida = Join-Path $infoArquivo.DirectoryName "$($infoArquivo.BaseName)$sufixo.pdf"

Write-Host "`nReconstruindo estrutura do PDF..." -ForegroundColor Yellow

$gsArgsReparo = @(
    "-sDEVICE=pdfwrite",
    "-dNOPAUSE",
    "-dBATCH",
    "-dSAFER"
)

if ($opcao -eq "2") {
    # Modo profundo: forca compatibilidade 1.4, incorpora fontes e ignora erros menores de fluxo
    $gsArgsReparo += @(
        "-dCompatibilityLevel=1.4",
        "-dPDFSETTINGS=/prepress",
        "-dEmbedAllFonts=true",
        "-dSubsetFonts=true"
    )
}

$gsArgsReparo += @(
    "-sOutputFile=$caminhoSaida",
    "$ArquivoEntrada"
)

& $gsExe $gsArgsReparo 2>$null | Out-Null

# 6. Auditoria Pos-Reparo
if (Test-Path $caminhoSaida) {
    $infoNovo = Get-Item $caminhoSaida
    $novoTamanhoMB = [Math]::Round($infoNovo.Length / 1MB, 2)

    Write-Host "Validando saude do arquivo gerado..." -ForegroundColor Yellow
    $diagFinal = Diagnosticar-PDF -GsPath $gsExe -PdfPath $caminhoSaida

    Write-Host "`n==========================================================" -ForegroundColor Cyan
    Write-Host "RESULTADO DO REPARO" -ForegroundColor Green
    Write-Host "==========================================================" -ForegroundColor Cyan
    Write-Host "Arquivo Gerado  : $($infoNovo.Name)"
    Write-Host "Tamanho         : $tamanhoMB MB -> $novoTamanhoMB MB"
    Write-Host "Paginas         : $($diagInicial.Paginas) -> $($diagFinal.Paginas)"
    Write-Host "Avisos          : $($diagInicial.Avisos.Count) -> $($diagFinal.Avisos.Count)" -ForegroundColor $(if ($diagFinal.Avisos.Count -eq 0) { "Green" } else { "Yellow" })
    Write-Host "Erros           : $($diagInicial.Erros.Count) -> $($diagFinal.Erros.Count)" -ForegroundColor $(if ($diagFinal.Erros.Count -eq 0) { "Green" } else { "Red" })
    Write-Host "Local           : $caminhoSaida" -ForegroundColor DarkGray
} else {
    Write-Host "`n[FALHA] O Ghostscript nao conseguiu reconstruir o arquivo devido a danos irrecuperaveis no fluxo binario." -ForegroundColor Red
}

Write-Host ""
Pause