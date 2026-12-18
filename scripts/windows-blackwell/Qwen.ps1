# Windows PowerShell 5.1. All inferences and reports stay on this machine.
param([Parameter(Mandatory)][ValidateSet('Iniciar','Probar','Diagnostico')][string]$Mode)
$ErrorActionPreference = 'Stop'
Set-Location -LiteralPath $PSScriptRoot
$exe = Join-Path $PSScriptRoot 'llama-server.exe'
$reports = Join-Path $PSScriptRoot 'resultados'
[void][IO.Directory]::CreateDirectory($reports)
$stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
$devices = & $exe --list-devices | Out-String
if ($LASTEXITCODE -ne 0) { throw 'No se pudo ejecutar llama-server.exe. Extrae el ZIP completo.' }
Write-Host $devices

if ($Mode -eq 'Diagnostico') {
    $report = Join-Path $reports "equipo-$stamp.txt"
    $info = @(
        Get-Content -LiteralPath 'build.txt' -TotalCount 3
        Get-CimInstance Win32_OperatingSystem | Select-Object Caption,BuildNumber,FreePhysicalMemory | Format-List | Out-String
        Get-CimInstance Win32_Processor | Select-Object Name,NumberOfCores,NumberOfLogicalProcessors | Format-List | Out-String
        Get-CimInstance Win32_PhysicalMemory | Select-Object Capacity,ConfiguredClockSpeed,SMBIOSMemoryType | Format-Table | Out-String
        Get-CimInstance Win32_BaseBoard | Select-Object Manufacturer,Product | Format-List | Out-String
        $devices
        if (Get-Command nvidia-smi.exe -ErrorAction SilentlyContinue) {
            & nvidia-smi.exe '--query-gpu=name,driver_version,memory.total,memory.free,pcie.link.gen.current,pcie.link.width.current' '--format=csv'
        }
    )
    $info | Tee-Object -FilePath $report
    Write-Host "Diagnostico local guardado en $report. El enlace PCIe puede bajar en reposo."
    exit 0
}

# The runner exercises the extracted ZIP with a pinned CPU model, never Qwen weights.
$smoke = $env:GITHUB_ACTIONS -eq 'true' -and $env:LLAMA_ZIP_TEST -eq '1'
if ($smoke) {
    $testModel = Join-Path $env:RUNNER_TEMP 'stories260K.gguf'
    if ((Get-FileHash -LiteralPath $testModel).Hash -ne '270cba1bd5109f42d03350f60406024560464db173c0e387d91f0426d3bd256d') {
        throw 'Invalid CPU smoke test model'
    }
    $port = 18080
    $flags = @('-m',('"' + $testModel + '"'),'--device','none','-ngl','0','--offline',
        '-c','512','-np','1','--no-warmup','--perf','--host','127.0.0.1','--port',$port)
} else {
    if ($devices -notmatch '(?im)^\s*(CUDA\d+):[^\r\n]*5060\s*Ti') {
        throw 'No se detecta la RTX 5060 Ti mediante CUDA. Comprueba el controlador NVIDIA y ejecuta Diagnostico.cmd.'
    }
    $gpu = $Matches[1]
    $first = 'Qwen4-35B-A3B-UD-Q4_K_XL-00001-of-00002.gguf'
    $second = $first.Replace('00001-of','00002-of')
    $config = Join-Path $env:LOCALAPPDATA 'llama-moe-blackwell'
    [void][IO.Directory]::CreateDirectory($config)
    $settings = Join-Path $config 'model.json'
    $old = $null
    if (Test-Path -LiteralPath $settings) {
        try { $old = Get-Content -Raw -LiteralPath $settings | ConvertFrom-Json } catch { $old = $null }
    }
    $model = Join-Path $PSScriptRoot "modelos\$first"
    if (!(Test-Path -LiteralPath $model) -and $old -and $old.path) { $model = $old.path }
    if (!(Test-Path -LiteralPath $model -PathType Leaf)) {
        Add-Type -AssemblyName System.Windows.Forms
        $dialog = New-Object System.Windows.Forms.OpenFileDialog
        $dialog.Title = 'Selecciona la primera parte de Qwen4 UD-Q4_K_XL'
        $dialog.Filter = "Qwen4 UD-Q4_K_XL|$first"
        if ($dialog.ShowDialog() -ne 'OK') { exit 0 }
        $model = $dialog.FileName
        $dialog.Dispose()
    }
    $folder = Split-Path -LiteralPath $model
    $files = @((Join-Path $folder $first),(Join-Path $folder $second))
    $checksums = @(
        'df7f699db92f4950ec820c89925eb40d912ea6a4c3f0388610b37ffe8a9421e6'
        '419b93856e79a6f2338160d98d3b6b75042c57786af92c3010405b7b808dc4b4'
    )
    $fingerprint = foreach ($path in $files) {
        if (!(Test-Path -LiteralPath $path -PathType Leaf)) { throw "Falta $path. Coloca las dos partes en la misma carpeta." }
        $item = Get-Item -LiteralPath $path
        "$($item.Length)-$($item.LastWriteTimeUtc.Ticks)"
    }
    $key = $fingerprint -join '/'
    if (!$old -or $old.path -ne $files[0] -or $old.key -ne $key) {
        Write-Host 'Verificando los dos GGUF. Puede tardar varios minutos.'
        for ($i=0; $i -lt 2; $i++) {
            if ((Get-FileHash -LiteralPath $files[$i] -Algorithm SHA256).Hash -ne $checksums[$i]) {
                throw "SHA256 diferente en $($files[$i]). Comprueba la descarga y la revision de Unsloth."
            }
        }
        @{path=$files[0];key=$key} | ConvertTo-Json | Set-Content -LiteralPath $settings -Encoding UTF8
    }
    $port = 8080
    $flags = @('-m',('"' + $files[0] + '"'),'--device',$gpu,'--host','127.0.0.1','--port',$port,
        '--offline','--no-mmproj','-np','1','-c','8192','--jinja','-fa','on','-ctk','f16','-ctv','f16',
        '--spec-type','none','--cache-ram','0','--load-mode','mmap','--lazy-mode','on',
        '-ot','per_layer_token_embd=CPU','--cpu-moe','--fit-target','1536')
    if ($Mode -eq 'Probar') {
        $flags += @('--moe-cache-mib','0','--perf')
    } else {
        $flags += @('--moe-cache-fit','--moe-cache-cpu-share','0')
    }
}
if ([Net.NetworkInformation.IPGlobalProperties]::GetIPGlobalProperties().GetActiveTcpListeners().Port -contains $port) {
    throw "El puerto $port esta ocupado. Cierra el servidor anterior antes de continuar."
}
$url = "http://127.0.0.1:$port"
$job = Start-Process -FilePath $exe -ArgumentList $flags -PassThru -NoNewWindow
try {
    $until = (Get-Date).AddMinutes(12)
    if ($smoke) { $until = (Get-Date).AddSeconds(45) }
    do {
        if ($job.HasExited) { throw "El servidor termino con codigo $($job.ExitCode). Revisa los mensajes de carga." }
        if ((Get-Date) -gt $until) { throw 'Tiempo de carga agotado.' }
        Start-Sleep -Seconds 1
        try { $ready = (Invoke-RestMethod "$url/health" -TimeoutSec 3).status -eq 'ok' }
        catch { $ready = $false }
    } until ($ready)
    if ($Mode -eq 'Iniciar') {
        if ($smoke) {
            $page = Invoke-WebRequest -Uri "$url/" -UseBasicParsing -TimeoutSec 10
            if ($page.StatusCode -ne 200 -or $page.Content -notmatch '<html') {
                throw 'The embedded chat did not respond'
            }
            Write-Host 'OK: /health and chat HTML'
            return
        }
        Write-Host "Abre $url . Pulsa Ctrl+C aqui para cerrar el servidor."
        Start-Process $url
        $job.WaitForExit()
    } else {
        $csv = Join-Path $reports "base-$stamp.csv"
        $commit = (Get-Content -LiteralPath build.txt -First 1).Replace('commit=','')
        $prompt = ('Un tren recorre 240 km en tres horas y se detiene media hora. ' * 25) + 'Explica el calculo de la velocidad media paso a paso.'
        $profile = 'static-f16-8k'
        $tokens = 128
        if ($smoke) {
            $profile = 'ci-cpu'
            $prompt = 'Once upon a time'
            $tokens = 8
        }
        $body = @{prompt=$prompt; n_predict=$tokens; temperature=0; seed=42; cache_prompt=$false; stream=$false} | ConvertTo-Json
        foreach ($i in 0..3) {
            if ($i -eq 0) { Write-Host 'Calentamiento...' } else { Write-Host "Prueba $i de 3..." }
            $answer = Invoke-RestMethod "$url/completion" -Method Post -Body $body -ContentType 'application/json' -TimeoutSec 600
            $t = $answer.timings
            if (!$t -or !$t.predicted_n -or !$t.prompt_n) { throw 'El servidor no devolvio tiempos validos.' }
            if ($i -gt 0) {
                $row = [pscustomobject]@{commit=$commit;profile=$profile;run=$i;prompt_n=$t.prompt_n;prompt_tps=$t.prompt_per_second;generated_n=$t.predicted_n;generated_tps=$t.predicted_per_second}
                $row | Export-Csv -LiteralPath $csv -NoTypeInformation -Append -Encoding UTF8
                $row | Format-List
            }
        }
        Write-Host "Resultados preliminares guardados en $csv"
    }
} finally {
    if (!$job.HasExited) { $job.Kill(); $job.WaitForExit() }
    $job.Dispose()
}
