$ErrorActionPreference = 'Stop'
$out = Join-Path $env:RUNNER_TEMP 'llama portable'
New-Item -ItemType Directory -Path $out | Out-Null
$apps = 'llama-server','llama-cli','llama-bench','llama-perplexity'
foreach ($app in $apps) { Copy-Item "build/bin/$app.exe" $out }
Copy-Item build/bin/*.dll $out
Copy-Item LICENSE $out
if (Test-Path licenses) { Copy-Item licenses $out -Recurse }
Copy-Item scripts/windows-blackwell/* $out -Recurse
if (!(Test-Path 'build/ui/apps/chat/dist/index.html') -and !(Test-Path 'ui/apps/chat/dist/index.html')) {
  throw 'The embedded chat UI is missing'
}
foreach ($name in 'cudart64_*.dll','cublas64_*.dll','cublasLt64_*.dll') {
  $dll = Get-ChildItem $env:CUDA_PATH -File -Filter $name -Recurse |
    Where-Object { $_.DirectoryName -notmatch 'arm64' } | Select-Object -First 1
  if (!$dll) { throw "Missing CUDA runtime: $name" }
  Copy-Item $dll.FullName $out
}
foreach ($group in 'CRT','OpenMP') {
  Copy-Item (Join-Path $env:VC_REDIST "x64\Microsoft.VC*.$group\*.dll") $out
}
$licenseDir = Join-Path $out 'Licencias-CUDA'
New-Item -ItemType Directory -Path $licenseDir | Out-Null
Get-ChildItem $env:CUDA_PATH -Recurse -File -Filter 'LICENSE*' |
  ForEach-Object { Copy-Item $_.FullName (Join-Path $licenseDir ($_.Directory.Name + '-' + $_.Name)) }
foreach ($file in 'ggml-cuda.dll','ggml-cpu.dll','Iniciar.cmd','Probar.cmd','Diagnostico.cmd','Qwen.ps1') {
  if (!(Test-Path "$out/$file")) { throw "Missing file: $file" }
}
$stamp = $env:GITHUB_SHA.Substring(0,10)
$zip = "llama-win-x64-rtx5060ti-v0.1.1-$stamp.zip"
@("commit=$env:GITHUB_SHA", "run=$env:GITHUB_RUN_ID", "cuda=13.5", "arch=120a-real", "ui=$env:GITHUB_SHA",
    "node=$(node --version)", "npm=$(npm --version)", "cmake=$((cmake --version)[0])",
    "ccache=$((ccache --version)[0])", "runner=$env:ImageVersion") +
  (Get-Content build/CMakeCache.txt | Where-Object { $_ -match '^(CMAKE_CUDA_ARCHITECTURES|GGML_|LLAMA_).+:(BOOL|STRING)=' }) |
  Set-Content "$out/build.txt" -Encoding utf8
$log = Join-Path $env:RUNNER_TEMP 'compile.log'
Get-Content $log | Where-Object { $_ -match 'compiler identification is|^-- Found CUDAToolkit' } |
    Add-Content "$out/build.txt"
Get-ChildItem -LiteralPath $out -File -Filter '*.dll' | Sort-Object Name |
    Select-Object Name,Length,@{Name='Version';Expression={$_.VersionInfo.FileVersion}} |
    Export-Csv "$out/dependencias.csv" -NoTypeInformation -Encoding utf8
Copy-Item "$out/dependencias.csv" $env:RUNNER_TEMP
# Enumerate first, so the output file cannot include its own partial hash.
$files = @(Get-ChildItem -LiteralPath $out -File -Recurse | Sort-Object FullName)
$files | ForEach-Object {
    $hash = (Get-FileHash -LiteralPath $_.FullName -Algorithm SHA256).Hash
    "$hash  $([IO.Path]::GetRelativePath($out, $_.FullName))"
} | Set-Content "$out/SHA256SUMS.txt" -Encoding utf8
[IO.Compression.ZipFile]::CreateFromDirectory($out, (Join-Path $PWD $zip))
"zip=$zip" >> $env:GITHUB_OUTPUT
