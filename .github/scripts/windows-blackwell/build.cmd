@echo off
setlocal
call "%ProgramFiles%\Microsoft Visual Studio\2022\Enterprise\VC\Auxiliary\Build\vcvars64.bat" || exit /b 1
where ninja >nul 2>&1 || choco install ninja -y
ninja --version || exit /b 1
ccache --version || exit /b 1
ccache --zero-stats || exit /b 1
cmake -S . -B build -G Ninja -DCMAKE_BUILD_TYPE=Release ^
  -DGGML_CCACHE=OFF -DCMAKE_C_COMPILER_LAUNCHER=ccache -DCMAKE_CXX_COMPILER_LAUNCHER=ccache ^
  -DCMAKE_CUDA_COMPILER_LAUNCHER=ccache -DGGML_CUDA=ON -DCMAKE_CUDA_ARCHITECTURES=120a-real ^
  -DGGML_CPU=ON -DGGML_NATIVE=OFF -DGGML_AVX2=ON -DGGML_AVX512=OFF ^
  -DBUILD_SHARED_LIBS=ON -DGGML_BACKEND_DL=ON -DGGML_CPU_ALL_VARIANTS=OFF ^
  -DLLAMA_BUILD_TOOLS=ON -DLLAMA_BUILD_SERVER=ON -DLLAMA_BUILD_APP=OFF ^
  -DLLAMA_BUILD_UI=OFF -DLLAMA_USE_PREBUILT_UI=OFF -DLLAMA_UI_HUGGING_FACE=OFF -DLLAMA_OPENSSL=OFF ^
  -DLLAMA_BUILD_EXAMPLES=OFF -DLLAMA_BUILD_TESTS=OFF
if errorlevel 1 exit /b 1
cmake --build build --parallel 3 --target ggml-cpu ggml-cuda llama-server llama-cli llama-bench llama-perplexity
if errorlevel 1 exit /b 1
ccache --show-stats || exit /b 1
echo VC_REDIST=%VCToolsRedistDir%>>"%GITHUB_ENV%"
exit /b 0
