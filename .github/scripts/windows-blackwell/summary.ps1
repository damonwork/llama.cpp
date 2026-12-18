$ErrorActionPreference = 'Stop'
$log = Join-Path $env:RUNNER_TEMP 'compile.log'
$deps = Join-Path $env:RUNNER_TEMP 'dependencias.csv'
$summary = @(
    '## V0.1.1 · Windows x64 · RTX 5060 Ti'
    ''
    "| Paso | Resultado |"
    "| --- | --- |"
    "| Commit | $env:GITHUB_SHA |"
    "| Runner | $env:ImageOS / $env:ImageVersion |"
    "| Objetivo | CUDA 13.5, SM 120a, AVX2 |"
    "| Prueba del ZIP | $env:SMOKE_RESULT |"
    "| Publicación | $env:UPLOAD_RESULT |"
    if ($env:BUILD_START) {
        $elapsed = [DateTimeOffset]::UtcNow.ToUnixTimeSeconds() - [long]$env:BUILD_START
        "| Tiempo desde el inicio de la UI | $elapsed s |"
    }
    if ($env:UI_SECONDS) { "| Compilación de la interfaz local | $env:UI_SECONDS s |" }
    if ($env:NATIVE_SECONDS) { "| Compilación nativa | $env:NATIVE_SECONDS s |" }
    if ($env:CHECKED_FILES) { "| Archivos verificados por SHA-256 | $env:CHECKED_FILES |" }
    if ($env:ZIP -and (Test-Path -LiteralPath $env:ZIP)) {
        $size = (Get-Item -LiteralPath $env:ZIP).Length
        "| Tamaño del ZIP | $size bytes |"
        "| SHA-256 del ZIP | $((Get-FileHash -LiteralPath $env:ZIP).Hash) |"
    }
    ''
    if ($env:ARTIFACT_URL) { "[Descargar ZIP]($env:ARTIFACT_URL)" }
    ''
    'La prueba usa un modelo pequeño en CPU. El rendimiento en CUDA y la calidad de Qwen4 se validan en el PC.'
    ''
    if (Test-Path -LiteralPath $log) {
        $warnings = @(Select-String -LiteralPath $log -Pattern '\bwarning\b' | ForEach-Object { $_.Line.Trim() })
        "### Advertencias de la compilación nativa ($($warnings.Count))"
        '~~~text'
        $warnings | Select-Object -First 15
        '~~~'
        '### Herramientas y caché'
        '~~~text'
        Get-Content $log | Where-Object { $_ -match 'compiler identification is|^-- Found CUDAToolkit|^ccache version|^Cacheable calls:|^\s*(Hits|Misses|Uncacheable calls):' }
        $manifest = Join-Path $env:RUNNER_TEMP 'llama portable\build.txt'
        if (Test-Path -LiteralPath $manifest) { Get-Content $manifest -TotalCount 10 }
        '~~~'
    }
    if (Test-Path -LiteralPath $deps) {
        '### Bibliotecas del ZIP'
        '| DLL | Versión | Bytes |'
        '| --- | --- | ---: |'
        foreach ($dll in (Import-Csv -LiteralPath $deps)) {
            "| $($dll.Name) | $($dll.Version) | $($dll.Length) |"
        }
    }
)
$summary | Add-Content -LiteralPath $env:GITHUB_STEP_SUMMARY -Encoding utf8
$summary | Write-Output
