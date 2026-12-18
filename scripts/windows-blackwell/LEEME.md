# Qwen4 para Windows x64 · V0.1.1

Extrae el ZIP completo en una carpeta con permiso de escritura. Usa Windows 11, una RTX 5060 Ti de 16 GB y un controlador NVIDIA compatible con CUDA 13.5. No necesitas instalar el Toolkit, Visual Studio, Python ni Node.js.

1. Abre **Diagnostico.cmd** para verificar la GPU y guardar los datos técnicos. El enlace puede bajar de velocidad en reposo.
2. Descarga las [dos partes UD-Q4_K_XL](https://huggingface.co/unsloth/Qwen4-35B-A3B-GGUF/tree/main/UD-Q4_K_XL). Mantén ambos archivos juntos y sus nombres intactos. El ZIP no contiene los pesos.
3. Abre **Iniciar.cmd**. Elige la primera parte. Se comprobarán ambas y se guardará la ubicación en la carpeta llama-moe-blackwell de tu perfil local. Para cambiarla, coloca los archivos dentro de la subcarpeta modelos del ZIP extraído. El chat usa http://127.0.0.1:8080, contexto 8192, KV FP16 y caché MoE automática sin MTP. Cierra con Ctrl+C.
4. Con el chat cerrado, abre **Probar.cmd**. Usa el perfil de referencia estático sin caché MoE y sin MTP. Ejecuta un calentamiento y tres repeticiones con un texto sintético y hasta 128 tokens generados. El CSV en resultados es una prueba rápida de funcionamiento. No certifica calidad ni sustituye el protocolo P1.

El ZIP incluye `build.txt` con las versiones y opciones, `dependencias.csv` con las DLL y `SHA256SUMS.txt` con los hashes. La prueba de GitHub comprueba una copia extraída con un modelo pequeño en CPU. Ese modelo queda fuera del ZIP. La validación de CUDA y las cifras de rendimiento de Qwen4 corresponden a tu equipo.

Los informes quedan en tu PC. Si Windows bloquea un archivo descargado, verifica primero el SHA-256 del ZIP en el resumen de Actions y revisa sus propiedades antes de extraerlo. Si el servidor falla, conserva el mensaje del terminal. Evita publicar rutas personales.

[Plan, versiones y hashes de los pesos](https://github.com/damonwork/llama.cpp/blob/moe-blackwell/docs/PLAN-Qwen4-35B-A3B-RTX-5060-Ti.md).
