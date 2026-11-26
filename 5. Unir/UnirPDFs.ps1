param (
    [Parameter(ValueFromRemainingArguments = $true)]
    [string[]]$ArquivosEntrada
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

# 1. Localizar Ghostscript
$gsExe = Encontrar-Ghostscript
if (-not $gsExe) {
    Clear-Host
    Write-Host "[ERRO] Ghostscript nao encontrado no sistema." -ForegroundColor Red
    Write-Host "Instale o Ghostscript ou adicione a pasta 'bin' ao PATH do Windows." -ForegroundColor Yellow
    Pause
    exit
}

# 2. Inicializar fila com arquivos arrastados (se houver)
$filaArquivos = [System.Collections.Generic.List[System.IO.FileInfo]]::new()

if ($ArquivosEntrada) {
    foreach ($caminho in $ArquivosEntrada) {
        $limpo = $caminho.Trim('"').Trim("'")
        if (Test-Path -Path $limpo -PathType Leaf) {
            $item = Get-Item $limpo
            if ($item.Extension -eq ".pdf") {
                $filaArquivos.Add($item)
            }
        }
    }
}

# 3. Menu interativo de montagem da fila
$executarUniao = $false

while (-not $executarUniao) {
    Clear-Host
    Write-Host "==========================================================" -ForegroundColor Cyan
    Write-Host "             UNIFICADOR DE PDFs - GHOSTSCRIPT             " -ForegroundColor Cyan
    Write-Host "==========================================================" -ForegroundColor Cyan

    if ($filaArquivos.Count -eq 0) {
        Write-Host "`nFila atual: [Vazia - adicione pelo menos 2 arquivos PDF]" -ForegroundColor Yellow
    } else {
        $tamanhoTotalMB = [Math]::Round(($filaArquivos | Measure-Object -Property Length -Sum).Sum / 1MB, 2)
        Write-Host "`nFila de uniao ($($filaArquivos.Count) arquivo(s) | Total: $tamanhoTotalMB MB):" -ForegroundColor Green
        for ($i = 0; $i -lt $filaArquivos.Count; $i++) {
            $tamItem = [Math]::Round($filaArquivos[$i].Length / 1MB, 2)
            Write-Host ("  [{0}] {1} ({2} MB)" -f ($i + 1), $filaArquivos[$i].Name, $tamItem)
        }
    }

    Write-Host "`n----------------------------------------------------------" -ForegroundColor DarkGray
    Write-Host "Opcoes:" -ForegroundColor Cyan
    Write-Host "  [A] Adicionar arquivo PDF (ou arraste direto e aperte ENTER)"
    Write-Host "  [M] Mover/reordenar um arquivo na fila"
    Write-Host "  [R] Remover um arquivo da fila"
    Write-Host "  [U] Unir arquivos agora"
    Write-Host "  [S] Sair"

    $acao = (Read-Host "`nEscolha uma opcao (ou cole o caminho de um PDF)").Trim()

    # Permite colar/arrastar o caminho do PDF diretamente sem precisar digitar 'A' antes
    $caminhoDireto = $acao.Trim('"').Trim("'")
    if ((Test-Path -Path $caminhoDireto -PathType Leaf) -and ((Get-Item $caminhoDireto).Extension -eq ".pdf")) {
        $filaArquivos.Add((Get-Item $caminhoDireto))
        continue
    }

    switch ($acao.ToUpper()) {
        "A" {
            $novoCaminho = (Read-Host "Arraste o PDF para esta janela ou digite o caminho completo").Trim('"').Trim("'")
            if (Test-Path -Path $novoCaminho -PathType Leaf) {
                $item = Get-Item $novoCaminho
                if ($item.Extension -eq ".pdf") {
                    $filaArquivos.Add($item)
                } else {
                    Write-Host "[AVISO] O arquivo informado nao possui extensao .pdf." -ForegroundColor Yellow
                    Start-Sleep -Seconds 2
                }
            } else {
                Write-Host "[ERRO] Arquivo nao encontrado." -ForegroundColor Red
                Start-Sleep -Seconds 2
            }
        }
        "M" {
            if ($filaArquivos.Count -lt 2) {
                Write-Host "[AVISO] Adicione pelo menos 2 arquivos para reordenar." -ForegroundColor Yellow
                Start-Sleep -Seconds 2
                continue
            }
            $de = 0; $para = 0
            $inDe = Read-Host "Numero do arquivo que deseja mover (1 a $($filaArquivos.Count))"
            $inPara = Read-Host "Nova posicao desejada (1 a $($filaArquivos.Count))"

            if ([int]::TryParse($inDe, [ref]$de) -and [int]::TryParse($inPara, [ref]$para) -and
                $de -ge 1 -and $de -le $filaArquivos.Count -and $para -ge 1 -and $para -le $filaArquivos.Count) {
                $itemMovido = $filaArquivos[$de - 1]
                $filaArquivos.RemoveAt($de - 1)
                $filaArquivos.Insert($para - 1, $itemMovido)
            } else {
                Write-Host "[ERRO] Posicoes invalidas." -ForegroundColor Red
                Start-Sleep -Seconds 2
            }
        }
        "R" {
            if ($filaArquivos.Count -eq 0) { continue }
            $idx = 0
            $inRem = Read-Host "Numero do arquivo para remover (1 a $($filaArquivos.Count))"
            if ([int]::TryParse($inRem, [ref]$idx) -and $idx -ge 1 -and $idx -le $filaArquivos.Count) {
                $filaArquivos.RemoveAt($idx - 1)
            }
        }
        "U" {
            if ($filaArquivos.Count -lt 2) {
                Write-Host "[AVISO] Adicione pelo menos 2 arquivos PDF antes de unir." -ForegroundColor Yellow
                Start-Sleep -Seconds 2
            } else {
                $executarUniao = $true
            }
        }
        "S" {
            exit
        }
    }
}

# 4. Definir nome do arquivo final e executar uniao
$primeiroArquivo = $filaArquivos[0]
$nomePadrao = "$($primeiroArquivo.BaseName)_Unificado.pdf"
$nomeInput = (Read-Host "`nNome do arquivo de saida [ENTER para '$nomePadrao']").Trim()

if ([string]::IsNullOrWhiteSpace($nomeInput)) {
    $nomeFinal = $nomePadrao
} else {
    $nomeFinal = if ($nomeInput.EndsWith(".pdf", [System.StringComparison]::OrdinalIgnoreCase)) { $nomeInput } else { "$nomeInput.pdf" }
}

$caminhoSaida = Join-Path $primeiroArquivo.DirectoryName $nomeFinal

Write-Host "`nUnindo $($filaArquivos.Count) arquivos com Ghostscript..." -ForegroundColor Yellow

$gsArgs = @(
    "-sDEVICE=pdfwrite",
    "-dNOPAUSE",
    "-dBATCH",
    "-dSAFER",
    "-sOutputFile=$caminhoSaida"
)

foreach ($arq in $filaArquivos) {
    $gsArgs += $arq.FullName
}

& $gsExe $gsArgs 2>$null | Out-Null

# 5. Resultado
if (Test-Path $caminhoSaida) {
    $tamanhoFinalMB = [Math]::Round((Get-Item $caminhoSaida).Length / 1MB, 2)
    Write-Host "`n==========================================================" -ForegroundColor Cyan
    Write-Host "Uniao concluida com sucesso!" -ForegroundColor Green
    Write-Host "Arquivo : $nomeFinal ($tamanhoFinalMB MB)"
    Write-Host "Local   : $caminhoSaida" -ForegroundColor DarkGray
    Write-Host "==========================================================" -ForegroundColor Cyan
} else {
    Write-Host "`n[ERRO] Falha ao unir os documentos. Verifique se algum PDF esta protegido por senha." -ForegroundColor Red
}

Pause