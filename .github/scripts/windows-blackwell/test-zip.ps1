param([Parameter(Mandatory)][string]$Zip)
$ErrorActionPreference = 'Stop'
$clean = Join-Path $env:RUNNER_TEMP "Prueba limpia á $([Guid]::NewGuid())"
[IO.Compression.ZipFile]::ExtractToDirectory((Resolve-Path -LiteralPath $Zip).Path, $clean)
Push-Location -LiteralPath $clean
try {
    $manifest = @(Get-Content -LiteralPath 'SHA256SUMS.txt')
    $actual = @(Get-ChildItem -Recurse -File)
    if (!$manifest.Count -or $manifest.Count + 1 -ne $actual.Count) { throw 'Unexpected file count' }
    foreach ($line in $manifest) {
        if ($line -notmatch '^([a-f0-9]{64})  (.+)$') { throw 'Invalid SHA256SUMS entry' }
        $expected = $Matches[1]
        $path = $Matches[2]
        if ((Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash -ne $expected) {
            throw "Checksum failed: $path"
        }
    }
    Write-Host "OK: $($manifest.Count) hashes verified after extraction"
    "CHECKED_FILES=$($manifest.Count)" >> $env:GITHUB_ENV
    if ($actual.Extension -contains '.gguf') { throw 'Model files are not distributable in this ZIP' }
    # Exercise Windows PowerShell 5.1 without the build tree or CUDA Toolkit on PATH.
    $env:PATH = "$env:SystemRoot\System32;$env:SystemRoot;$env:SystemRoot\System32\WindowsPowerShell\v1.0;$env:SystemRoot\System32\Wbem"
    $env:CUDA_PATH = ''
    foreach ($app in 'llama-server','llama-cli','llama-bench','llama-perplexity') {
        $help = & ".\$app.exe" --help 2>&1 | Out-String
        if ($LASTEXITCODE -ne 0) { throw "$app help failed: $help" }
        if ($app -eq 'llama-server') {
            foreach ($flag in '--load-mode','--moe-cache-fit','--moe-cache-mib','--lazy-mode','--cpu-moe','--spec-type') {
                if (!$help.Contains($flag)) { throw "Missing $flag" }
            }
        }
    }
    $env:LLAMA_ZIP_TEST = '1'
    foreach ($launcher in 'Diagnostico','Iniciar','Probar') {
        Write-Host "Testing $launcher.cmd"
        & $env:ComSpec /d /c ".\$launcher.cmd"
        if ($LASTEXITCODE -ne 0) { throw "$launcher.cmd failed with code $LASTEXITCODE" }
    }
    if (!(Get-ChildItem resultados -Filter 'equipo-*.txt' -File | Where-Object Length -gt 0)) {
        throw 'Hardware report missing'
    }
    $csv = @(Get-ChildItem resultados -Filter 'base-*.csv' -File)
    if ($csv.Count -ne 1) { throw 'Expected one benchmark report' }
    $runs = @(Import-Csv -LiteralPath $csv[0].FullName)
    if ($runs.Count -ne 3) { throw 'Expected three measurements after warmup' }
    foreach ($row in $runs) {
        if ($row.profile -ne 'ci-cpu' -or $row.commit -ne $env:GITHUB_SHA -or
            [int]$row.generated_n -lt 1 -or [int]$row.prompt_n -lt 1) {
            throw 'Invalid measurements in the test CSV'
        }
    }
    Write-Host 'OK: diagnostic, health, embedded chat, CPU completions and CSV validated'
} finally {
    Pop-Location
}
