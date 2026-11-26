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

function Completar-TamanhoPDF {
    param (
        [string]$CaminhoArquivo,
        [long]$BytesAlvo
    )

    $tamanhoAtual = (Get-Item $CaminhoArquivo).Length
    $bytesFaltantes = $BytesAlvo - $tamanhoAtual

    if ($bytesFaltantes -le 0) { return }

    $stream = [System.IO.File]::Open($CaminhoArquivo, [System.IO.FileMode]::Append, [System.IO.FileAccess]::Write)
    try {
        # Quebra de linha inicial para separar do %%EOF
        $quebra = [System.Text.Encoding]::ASCII.GetBytes("`r`n")
        $stream.Write($quebra, 0, $quebra.Length)
        $bytesFaltantes -= $quebra.Length

        # Bloco de comentario PDF valido (% seguido de zeros e quebra de linha - 1024 bytes)
        $linhaComentario = "%" + ("0" * 1021) + "`r`n"
        $bloco1KB = [System.Text.Encoding]::ASCII.GetBytes($linhaComentario)

        while ($bytesFaltantes -ge $bloco1KB.Length) {
            $stream.Write($bloco1KB, 0, $bloco1KB.Length)
            $bytesFaltantes -= $bloco1KB.Length
        }

        if ($bytesFaltantes -gt 0) {
            if ($bytesFaltantes -eq 1) {
                $resto = [System.Text.Encoding]::ASCII.GetBytes("%")
            } else {
                $restoTexto = "%" + ("0" * ($bytesFaltantes - 1))
                $resto = [System.Text.Encoding]::ASCII.GetBytes($restoTexto)
            }
            $stream.Write($resto, 0, $resto.Length)
        }
    }
    finally {
        $stream.Close()
    }
}

Clear-Host
Write-Host "==========================================================" -ForegroundColor Cyan
Write-Host "         EXPANSOR DE TAMANHO DE PDF - GHOSTSCRIPT         " -ForegroundColor Cyan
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
$tamanhoAtualBytes = $infoArquivo.Length
$tamanhoAtualMB = [Math]::Round($tamanhoAtualBytes / 1MB, 2)

Write-Host "`n----------------------------------------------------------" -ForegroundColor DarkGray
Write-Host "Arquivo Atual : $($infoArquivo.Name)"
Write-Host "Tamanho Atual : $tamanhoAtualMB MB" -ForegroundColor Green
Write-Host "----------------------------------------------------------" -ForegroundColor DarkGray

# 3. Perguntar tamanho desejado (em MB)
do {
    $inputAlvo = Read-Host "`nQual o tamanho final desejado para o PDF (em MB)? [Deve ser maior que $tamanhoAtualMB MB]"
    $tamanhoDesejadoMB = 0.0
    $valido = [double]::TryParse($inputAlvo.Replace(',', '.'), [ref]$tamanhoDesejadoMB) -and ($tamanhoDesejadoMB -gt $tamanhoAtualMB)

    if (-not $valido) {
        Write-Host "Informe um valor numerico maior que $tamanhoAtualMB MB." -ForegroundColor Yellow
    }
} while (-not $valido)

$bytesAlvo = [long][Math]::Round($tamanhoDesejadoMB * 1MB)

# 4. Escolher metodo de expansao
Write-Host "`nEscolha o metodo para atingir $tamanhoDesejadoMB MB:" -ForegroundColor Cyan
Write-Host "  [1] Expansao Estrutural Ghostscript + Ajuste Fino (Descomprime streams/FlateEncode/CMYK e completa)"
Write-Host "  [2] Expansao Rapida Estrutural (Mantem renderizacao original intacta e preenche ate o tamanho exato)"

do {
    $modo = (Read-Host "`nDigite a opcao desejada [1 ou 2]").Trim()
} while ($modo -notin @("1", "2"))

$caminhoSaida = Join-Path $infoArquivo.DirectoryName "$($infoArquivo.BaseName)_${tamanhoDesejadoMB}MB.pdf"

Write-Host "`nProcessando arquivo..." -ForegroundColor Yellow

if ($modo -eq "1") {
    # Reprocessa pelo Ghostscript removendo compressao de paginas e usando FlateEncode/CMYK
    $gsArgs = @(
        "-sDEVICE=pdfwrite",
        "-dNOPAUSE",
        "-dBATCH",
        "-dSAFER",
        "-dCompressPages=false",
        "-dAutoFilterColorImages=false",
        "-dColorImageFilter=/FlateEncode",
        "-dAutoFilterGrayImages=false",
        "-dGrayImageFilter=/FlateEncode",
        "-sColorConversionStrategy=CMYK",
        "-sOutputFile=$caminhoSaida",
        "$ArquivoEntrada"
    )

    & $gsExe $gsArgs 2>$null | Out-Null

    if (-not (Test-Path $caminhoSaida)) {
        Write-Host "[ERRO] Falha ao processar o PDF no Ghostscript." -ForegroundColor Red
        Pause
        exit
    }

    $tamanhoPosGS = [Math]::Round((Get-Item $caminhoSaida).Length / 1MB, 2)
    Write-Host "Tamanho apos reprocessamento Ghostscript: $tamanhoPosGS MB" -ForegroundColor DarkGray

    # Se ainda estiver abaixo do alvo, completa exatamente ate o tamanho solicitado
    if ((Get-Item $caminhoSaida).Length -lt $bytesAlvo) {
        Write-Host "Aplicando ajuste fino para atingir $tamanhoDesejadoMB MB..." -ForegroundColor Yellow
        Completar-TamanhoPDF -CaminhoArquivo $caminhoSaida -BytesAlvo $bytesAlvo
    }
} else {
    # Copia o original e preenche de forma segura ate o tamanho exato
    Copy-Item -Path $ArquivoEntrada -Destination $caminhoSaida -Force
    Completar-TamanhoPDF -CaminhoArquivo $caminhoSaida -BytesAlvo $bytesAlvo
}

# 5. Resultado final
if (Test-Path $caminhoSaida) {
    $infoFinal = Get-Item $caminhoSaida
    $tamanhoFinalMB = [Math]::Round($infoFinal.Length / 1MB, 2)

    Write-Host "`n==========================================================" -ForegroundColor Cyan
    Write-Host "Processo concluido com sucesso!" -ForegroundColor Green
    Write-Host "Arquivo Gerado : $($infoFinal.Name)"
    Write-Host "Tamanho Final  : $tamanhoAtualMB MB -> $tamanhoFinalMB MB" -ForegroundColor White
    Write-Host "Local          : $caminhoSaida" -ForegroundColor DarkGray
    Write-Host "==========================================================" -ForegroundColor Cyan
}

Pause