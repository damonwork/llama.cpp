# Qwen4-35B-A3B en Windows 11 con RTX 5060 Ti de 16 GB

**Objetivo** · Conseguir la mejor velocidad sostenida de generación para un usuario local con **Unsloth UD-Q4_K_XL**, sin perder calidad medible frente al mismo GGUF en llama.cpp de referencia. Medir también cuánto tarda en empezar la respuesta, qué ocurre con documentos largos y cuánta memoria queda libre para usar Windows.

**Estado al 17 de diciembre de 2026** · Plan de trabajo. La investigación y la revisión del código están hechas. Faltan la compilación portable y las mediciones en el equipo objetivo. [Código de partida del fork, `0e66cadd`](https://github.com/damonwork/llama.cpp/tree/0e66caddc718cfabf35b7c04c4097a8cfa26eb4e). Mantener `master` como referencia y trabajar en `moe-blackwell`.

**Guía de lectura** · [Metas](#meta-de-rendimiento) · [Progreso](#registro-de-progreso) · [Cálculos](#10-cálculos-de-ancho-de-banda) · [Descarga](#1-modelo-exacto-y-descarga) · [Memoria](#2-cómo-repartir-la-memoria) · [Arquitectura](#3-cómo-ejecuta-qwen4-un-token) · [Strata](#4-qué-aprender-de-strata) · [Resultados publicados](#5-qué-funcionó-en-otros-equipos) · [Pruebas y calidad](#8-medición-y-control-de-calidad)

## Meta de rendimiento

**Objetivo inicial del proyecto · 4.000 tokens/s de entrada y 180 tokens/s de salida.** Se medirán por separado con un solo usuario, texto, Windows 11 x64, RTX 5060 Ti de 16 GB, 32 GB de RAM y Core i9 de 12.ª generación. A 4.000 tokens/s, evaluar 4.096 tokens nuevos lleva unos 1,02 s. A 180 tokens/s, generar 256 tokens lleva unos 1,42 s. Son tiempos de cada fase y excluyen el arranque del servidor.

> **Estado · Sin mediciones locales.** Estas metas orientan el desarrollo. La primera entrega debe permitir medir el equipo y repetir las pruebas. Tras medir, se revisarán las expectativas sin borrar la meta original ni los resultados anteriores.

| Etapa | Entrada (tokens/s) | Salida (tokens/s) | Qué se pretende averiguar |
|---|---:|---:|---|
| V0.1 · Referencia sin parches | 500–900 | 35–50 | Cuánto rinde el ZIP con distribución estática, sin predicción de tokens. |
| V0.2 · Ajuste del servidor | 900–1.500 | 60–90 | Qué aportan caché, hilos, reparto de fallos, lotes y MTP. |
| V0.3–V0.5 · Cambios en el motor | 2.000–3.500 | 100–150 | Cuánto mejoran los cambios aislados tras optimizar la configuración. |
| **Meta ideal** | **4.000–5.000** | **150–200** | Sostener **4.000 y 180** en el mismo perfil y luego intentar superar 200 de salida. |
| Investigación opcional | Más de 5.000 | 200–300 | Explorar por separado la entrada por lotes grandes y la generación especulativa con DFlash2 u otra técnica compatible. |

Los intervalos son hipótesis de trabajo. El extremo alto de una fila no es un máximo físico. La fase experimental depende de que el motor pueda verificar las propuestas con el modelo principal. DFlash2 solo se evaluará para generación. Un pico en código repetitivo se registra aparte de la conversación y de la lectura de documentos.

**Condición de calidad.** Conservar los dos GGUF UD-Q4_K_XL de la sección 1, KV FP16, los ocho expertos enrutados y el compartido de cada capa, la plantilla y el razonamiento. Rechazar una mejora que recorte la respuesta, omita trabajo del modelo o introduzca una regresión reproducible. [Cómo medir el avance](#registro-de-progreso) · [Cómo se calcularon los límites](#10-cálculos-de-ancho-de-banda).

## Primera entrega y criterio de éxito

- [ ] GitHub Actions genera un único ZIP para Windows x64. Se extrae en una carpeta y funciona con el controlador NVIDIA compatible, sin instalar Git, Python, CUDA Toolkit, CMake, Visual Studio ni Node.js en el PC.
- [ ] El usuario elige el primer GGUF y abre el chat en el navegador. Un segundo lanzador ejecuta pruebas reproducibles y deja un informe local. Se pueden reutilizar los dos GGUF entre versiones.
- [ ] Establecer una referencia sin cambios en el motor, con un solo usuario, texto, 8.192 tokens de contexto, caché KV en FP16 y MTP desactivado. Validar después 32.768 tokens y, si hay margen, 65.536 y 131.072.
- [ ] Publicar por separado el mejor perfil de conversación y el de documentos largos. Si una configuración sirve para ambos, conservar solo esa. Registrar también las pruebas fallidas y cómo volver a la última versión estable.

## 1. Modelo exacto y descarga

El [modelo de Qwen](https://huggingface.co/Qwen/Qwen4-35B-A3B) tiene 35.000 millones de parámetros en el modelo principal y activa unos 3.000 millones por token. La ficha enumera además 20.000 millones de parámetros de n-gramas y 2.000 millones para predicción multitoken (MTP). Las 40 capas usan 256 expertos enrutables por capa, de los cuales se activan 8 por token, más un experto compartido. Los parámetros activos describen el trabajo por token. **Todos los expertos deben seguir disponibles**.

Descargar las dos partes de [UD-Q4_K_XL de Unsloth](https://huggingface.co/unsloth/Qwen4-35B-A3B-GGUF/tree/main/UD-Q4_K_XL). Conservar los nombres, sin concatenar ni recuantizar. La [actualización de MTP de Unsloth](https://huggingface.co/unsloth/Qwen4-35B-A3B-GGUF/commit/9bf175881f7277a5721b020e78d42b0983b07cb1) y los hashes de abajo identifican la referencia. Si `main` cambia, verificar la revisión antes de comparar resultados.

| Archivo | Contenido | Bytes | GiB |
|---|---|---:|---:|
| [Qwen4-35B-A3B-UD-Q4_K_XL-00001-of-00002.gguf](https://huggingface.co/unsloth/Qwen4-35B-A3B-GGUF/blob/main/UD-Q4_K_XL/Qwen4-35B-A3B-UD-Q4_K_XL-00001-of-00002.gguf) | Pesos principales y cabeza MTP | 24.719.106.144 | 23,02 |
| [Qwen4-35B-A3B-UD-Q4_K_XL-00002-of-00002.gguf](https://huggingface.co/unsloth/Qwen4-35B-A3B-GGUF/blob/main/UD-Q4_K_XL/Qwen4-35B-A3B-UD-Q4_K_XL-00002-of-00002.gguf) | Tabla de n-gramas (Engram o PLE), IQ4_NL | 11.520.258.240 | 10,73 |
| **Total** | **36,239 GB decimales** | **36.239.364.384** | **33,75** |

**Comprobación opcional con PowerShell de Windows**. Ejecutar en la carpeta que contiene ambas partes. Los SHA-256 se tomaron de los punteros de Hugging Face de la [parte 1](https://huggingface.co/unsloth/Qwen4-35B-A3B-GGUF/raw/main/UD-Q4_K_XL/Qwen4-35B-A3B-UD-Q4_K_XL-00001-of-00002.gguf) y la [parte 2](https://huggingface.co/unsloth/Qwen4-35B-A3B-GGUF/raw/main/UD-Q4_K_XL/Qwen4-35B-A3B-UD-Q4_K_XL-00002-of-00002.gguf). El futuro lanzador hará esta comprobación en el primer uso y cuando cambien los ficheros.

```powershell
$hashes = @{
    'Qwen4-35B-A3B-UD-Q4_K_XL-00001-of-00002.gguf' = 'df7f699db92f4950ec820c89925eb40d912ea6a4c3f0388610b37ffe8a9421e6'
    'Qwen4-35B-A3B-UD-Q4_K_XL-00002-of-00002.gguf' = '419b93856e79a6f2338160d98d3b6b75042c57786af92c3010405b7b808dc4b4'
}
foreach ($nombre in $hashes.Keys) {
    $archivo = Get-Item -LiteralPath $nombre -ErrorAction Stop
    $sha = (Get-FileHash -LiteralPath $archivo.FullName -Algorithm SHA256 -ErrorAction Stop).Hash
    if ($sha -ne $hashes[$nombre]) { throw "Revisar descarga o revision de $nombre" }
    Write-Output "OK $nombre"
}
```

Dejar ambas partes juntas, preferentemente en SSD local. Pasar solo la primera a `-m`. No incluir el modelo en el ZIP ni enviarlo a Actions. Para texto basta con estas dos partes. El proyector de visión se evaluará aparte porque afecta al presupuesto de memoria.

## 2. Cómo repartir la memoria

| Recurso | Estrategia inicial | Señal que obliga a revisar |
|---|---|---|
| RTX 5060 Ti de 16 GB | Mantener en GPU las operaciones de atención y pesos compartidos que quepan, la KV FP16, los búferes de cálculo y los expertos más usados. Dejar inicialmente 1.536 MiB de margen sobre la VRAM libre al arrancar. | Aumenta la memoria GPU compartida a la vez que sube la latencia, hay fallos de asignación o cae la generación sostenida. |
| 32 GB de RAM | Alojar los pesos de expertos que alimentan la caché. [Unsloth](https://unsloth.ai/docs/models/qwen4) estima 21,6 GB decimales de pesos MoE en esta variante. Controlar la RAM disponible tras abrir Windows y el navegador. | Paginación sostenida, presión de memoria comprometida, errores al fijar páginas o menos de 4 GiB disponibles durante la prueba. |
| SSD | Leer filas de la tabla de 10,73 GiB bajo demanda con `--lazy-mode on -ot per_layer_token_embd=CPU`. Conservar su precisión y su contenido. | Picos de lectura y pausas repetibles con entradas nuevas. Diferenciar lecturas del GGUF y paginación de Windows. |
| Core i9 de 12.ª generación | Empezar con AVX2 y sin afinidad forzada. Comparar hilos y reparto CPU/GPU bajo carga. | CPU saturada o GPU esperando transferencias. No deducir la distribución de núcleos del nombre de la familia. |

Las dos memorias no forman un bloque contiguo de 48 GB. Un experto en VRAM puede tener también una copia en RAM. Los 23,02 GiB de la primera parte tampoco son una medida de memoria total del proceso. Windows puede conservar páginas de la segunda parte en RAM. Los márgenes anteriores son criterios iniciales de prueba, ajustables con datos.

- [ ] Registrar el modelo exacto de CPU, núcleos físicos y lógicos, módulos y velocidad configurada de RAM, DDR4 o DDR5, SSD SATA o NVMe, versión del controlador, VRAM libre y enlace PCIe negociado **bajo carga**. Usar PowerShell, Administrador de tareas y `nvidia-smi` si está disponible. Marcar datos desconocidos en vez de exigir utilidades nuevas.
- [ ] Recoger solo datos técnicos. Excluir nombres de usuario, rutas personales, números de serie, solicitudes privadas y credenciales del informe compartible.

## 3. Cómo ejecuta Qwen4 un token

La [arquitectura oficial](https://huggingface.co/Qwen/Qwen4-35B-A3B) y la [implementación qwen4exp del fork](https://github.com/damonwork/llama.cpp/blob/0e66caddc718cfabf35b7c04c4097a8cfa26eb4e/src/models/qwen4exp.cpp) permiten separar tres decisiones distintas.

1. **Recuperar información de palabras próximas.** En la segunda capa, Engram o PLE aporta vectores asociados a bigramas y trigramas. [El código calcula los índices en CPU](https://github.com/damonwork/llama.cpp/blob/0e66caddc718cfabf35b7c04c4097a8cfa26eb4e/src/models/qwen4exp.cpp#L1576-L1650) a partir de los tokens y reinicia el historial al final de secuencia. Solo hacen falta determinadas filas de la tabla de 10,73 GiB. Se puede anticipar su lectura cuando se conocen los tokens, respetando los límites de cada secuencia.
2. **Elegir qué contexto consultar.** Hay diez grupos de cuatro capas. En cada grupo, tres usan Gated DeltaNet, con estado recurrente, y una usa Qwen Sparse Attention (QSA). Esta última tiene 16 cabezas de consulta y 2 de claves y valores. Su [indexador](https://github.com/damonwork/llama.cpp/blob/0e66caddc718cfabf35b7c04c4097a8cfa26eb4e/src/models/qwen4exp.cpp#L1109-L1157) selecciona bloques con un presupuesto nominal de 512 bloques o 2.048 tokens. El historial accesible puede ser mucho mayor. Conservar tanto el estado recurrente como el índice, la KV y el presupuesto de atención.
3. **Elegir qué expertos ejecutar.** Tras la atención de cada capa, el enrutador puntúa los 256 expertos de esa capa. [La red de expertos del fork](https://github.com/damonwork/llama.cpp/blob/0e66caddc718cfabf35b7c04c4097a8cfa26eb4e/src/models/qwen4exp.cpp#L1525-L1575) usa softmax, combina con pesos normalizados las salidas de los 8 elegidos y suma la salida del experto compartido, modulada por una puerta sigmoide. El mismo número de experto en dos capas identifica pesos distintos. El parámetro de muestreo `--top-k 20` actúa al elegir el siguiente token y no cambia los 8 expertos.

En el tronco principal hay **40 × 256 = 10.240 pares (capa, experto)**. Para un token, sin especulación, se requieren 320 selecciones enrutadas y 40 ejecuciones compartidas. El 3,125 % se refiere al banco de expertos enrutados de cada capa, no a la fracción de todo el fichero. Los 3B activos incluyen otras operaciones. MTP añade trabajo separado al proponer tokens.

**Ejemplo de coste.** Con un 80 % de aciertos en VRAM quedarían, en promedio, 64 de las 320 selecciones por resolver. Con un 90 % quedarían 32. Solo la parte que se transfiere paga el coste de mover los pesos por PCIe. El resto se calcula en CPU y requiere intercambiar activaciones y resultados. Son escenarios aritméticos. Para estimar el tráfico real hay que contar bytes por tensor y expertos distintos por lote, ya que varios tokens pueden usar los mismos pesos.

## 4. Qué aprender de Strata

Se revisó [Niko1221/Strata, revisión 4f07a6b1](https://github.com/Niko1221/Strata/blob/4f07a6b1821ddb9f367ed113d68341d7761b1ceb/docs/QWEN4_35B.md#L1-L60). Desde la versión 0.2.32 su documentación dirige Qwen4-35B-A3B en NVIDIA al motor principal `strata`. Distinguir la geometría `q4_lite` del antiguo ejecutable y los paquetes convertidos del GGUF UD. Para esta tarea interesan los mecanismos aplicables a los pesos elegidos.

| Mecanismo observado en Strata | Qué aporta y cómo probarlo en llama.cpp |
|---|---|
| [Clasificación de expertos](https://github.com/Niko1221/Strata/blob/4f07a6b1821ddb9f367ed113d68341d7761b1ceb/engine/src/core/expert_cache.cpp#L177-L311) y [actualización de la residencia](https://github.com/Niko1221/Strata/blob/4f07a6b1821ddb9f367ed113d68341d7761b1ceb/engine/src/program/generate.cpp#L1275-L1292) | Mantiene en GPU expertos frecuentes por capa. Puede atenuar el historial e intercambiar un número limitado cuando un experto ausente supera a uno residente. El [fork ya prioriza por frecuencia y antigüedad](https://github.com/damonwork/llama.cpp/blob/0e66caddc718cfabf35b7c04c4097a8cfa26eb4e/src/llama-moe-cache.cpp#L275-L335) y puede dejar los fallos menos frecuentes a la CPU. Medir rotación y tráfico al cambiar de conversación a código antes de modificar esa política. |
| [Reparto dinámico PcieAuto](https://github.com/Niko1221/Strata/blob/4f07a6b1821ddb9f367ed113d68341d7761b1ceb/engine/src/program/generate.cpp#L3417-L3464) | En modos compatibles de una GPU, mide el enlace al inicio y estima la velocidad efectiva del grupo de hilos con los bytes de expertos y el tiempo real de trabajo. Refina el reparto en las primeras ventanas, exige suficientes muestras y limita las actualizaciones. Es el primer experimento del fork si el reparto óptimo varía según la carga. |
| [Trabajo paralelo durante la verificación](https://github.com/Niko1221/Strata/blob/4f07a6b1821ddb9f367ed113d68341d7761b1ceb/engine/src/core/verify.cpp#L5936-L5976) y [experto compartido](https://github.com/Niko1221/Strata/blob/4f07a6b1821ddb9f367ed113d68341d7761b1ceb/engine/src/core/verify.cpp#L3802-L3814) | Mientras la CPU procesa una parte de los fallos, la GPU puede ejecutar los aciertos y recibir pesos. El experto compartido puede usar un flujo CUDA separado. Probar primero la caché dentro del grafo que ya ofrece llama.cpp. Solo plantear otro flujo si quedan tiempos de espera y recursos libres. |
| [Lector PLE](https://github.com/Niko1221/Strata/blob/4f07a6b1821ddb9f367ed113d68341d7761b1ceb/engine/src/ngram/ple_reader.cpp#L36-L122) y [lectura temprana](https://github.com/Niko1221/Strata/blob/4f07a6b1821ddb9f367ed113d68341d7761b1ceb/engine/src/core/verify.cpp#L5966-L5976) | Una caché limitada de filas y lecturas concurrentes permiten solapar el SSD con la primera capa y, cuando corresponde, MTP. Con 32 GB, evaluar primero la caché de archivos de Windows. Si persisten pausas de lectura, probar precarga acotada de las filas exactas. |
| [Procesamiento de entrada](https://github.com/Niko1221/Strata/blob/4f07a6b1821ddb9f367ed113d68341d7761b1ceb/engine/src/prefill/prefill.cpp#L803-L920) y [opciones para Blackwell](https://github.com/Niko1221/Strata/blob/4f07a6b1821ddb9f367ed113d68341d7761b1ceb/engine/src/core/nv_defaults.cpp#L222-L261) | Prepara por turnos los pesos de expertos en búferes reutilizables mientras la GPU avanza. Incluye operaciones fusionadas para cuantizaciones K y rutas específicas de GPU. Evaluar por separado el tiempo hasta el primer token y la velocidad de salida. Las rutas exclusivas de NVFP4 quedan fuera de este GGUF. |
| [Política de borradores](https://github.com/Niko1221/Strata/blob/4f07a6b1821ddb9f367ed113d68341d7761b1ceb/engine/src/spec/draft_policy.cpp#L580-L625) | Puede comparar propuestas MTP y coincidencias con texto previo según tokens aceptados por milisegundo. Conservar la verificación del modelo principal. Probar MTP del GGUF antes de implementar una política nueva. |

**Importante para reproducir el reparto.** En Strata, `--pcie-frac` expresa la parte de fallos que recibe la GPU por PCIe. En llama.cpp, `--moe-cache-cpu-share` expresa la fracción que calcula la CPU una vez llena la caché. Se miden en sentidos opuestos y las políticas de admisión y de agrupación difieren. Copiar un número entre motores puede invertir el experimento.

**Qué se optimiza.** Cuando hay solapamiento, el tiempo de una capa depende aproximadamente del mayor de los tiempos de las dos rutas, más las esperas que no se pueden ocultar. Un mayor porcentaje de aciertos puede coexistir con peor latencia si Windows empieza a usar memoria GPU compartida. Elegir por tiempo total por token aceptado y revisar las pausas largas.

**Límite de calidad.** Mantener `STRATA_ROUTE_TAIL_SKIP=0` al usar Strata como control. [La opción de saltar expertos](https://github.com/Niko1221/Strata/blob/4f07a6b1821ddb9f367ed113d68341d7761b1ceb/docs/DETAILS.md#L1239-L1255) puede descartar contribuciones y está desactivada por defecto en las versiones documentadas. Excluir también poda, sustitución de expertos, recuantización, reducción de contexto silenciosa y cambios de razonamiento. Se puede anticipar un dato, pero solo se usa si coincide con lo que pidió el modelo.

## 5. Qué funcionó en otros equipos

Estas mediciones orientan el orden de las pruebas. **Ninguna se hizo en el equipo objetivo.** Las cifras de generación dependen del texto y de la tasa de aceptación de MTP.

| Fuente y condiciones | Resultado publicado | Decisión para este fork |
|---|---|---|
| [Weights & Wonders, secciones 3, 5 y 13](https://weightsandwonders.com/static/files/gpu-tier-list-qwen-4-35b-test-sheet.pdf). Misma GPU, 32 GB, mismos prefijos SHA-256, i7-13700K, PCIe 5.0 x8, Linux, llama.cpp b13098. | Con 9.216 MiB de caché, reparto CPU 0,5, MTP 2, KV Q8 y ventana de 131.072, midieron 82,2 tokens/s de salida en su prueba corta y 774 de entrada con 10.000 tokens. Tras procesar 126.658 tokens, la salida bajó a 45,5 tokens/s. | Probar ese reparto y distinguir ventana reservada de contexto ocupado. Es una referencia externa con KV cuantizada. El perfil principal conserva FP16. |
| [FREES, Windows 11 y RTX 5060 Ti](https://frees.jp/2026/12/06/qwen4-35b-a3b-llama-cpp-windows/). Mismo UD-Q4_K_XL, Ryzen 9 9900X, 64 GB, b12977, con proyector de visión. | Sin MTP, registró 32–41 tokens/s con 4.096 MiB, 40–50 con 8.192 y 14–17 con 10.240. Este último ocupó 15,9 GB de VRAM. Con MTP 2 y 8.192 MiB, las tareas de texto dieron 53,8–66,8 tokens/s. | Probar 8.192 MiB antes de subir. Reducir caché en cuanto aparezca presión de memoria y medir el efecto real. |
| [Discusión de llama.cpp 34502](https://github.com/ggml-org/llama.cpp/discussions/34502). Misma GPU, 31 GiB de RAM, PCIe 4.0 x8, Linux, Ryzen 5700X y otra cuantización, UD-IQ4_XS. | Con memoria fijada y caché dentro del grafo CUDA, delegar el 0 % de los fallos a CPU superó al 95 %. | Comparar carga y reparto en conjunto. Un porcentaje alto de CPU puede empeorar el resultado. |
| [Guía de Unsloth](https://unsloth.ai/docs/models/qwen4) y [ficha de Qwen](https://huggingface.co/Qwen/Qwen4-35B-A3B). | La cabeza MTP ya está en el GGUF. La mejora varía con la tarea y la profundidad. Algunas pruebas publicadas desactivan el razonamiento. | Medir MTP apagado, 1 y 2 con razonamiento fijo. Evaluar prosa y código por separado. |

**Comparación con Strata.** [FREES también probó Strata](https://frees.jp/2026/12/06/qwen4-35b-a3b-strata-windows/) con 64 GB. Obtuvo 120,7–149,4 tokens/s en tareas de texto con KV INT8 y MTP 3. En la hoja de Weights & Wonders la otra medición de la 5060 Ti corresponde a Basalt con NVFP4. Ninguna aporta una comparación controlada de Strata y este fork en el i9. Si se hace esa comparación, comprobar hashes, expertos completos, ausencia de omisiones aproximadas, KV, razonamiento, plantilla, entrada, longitud de salida y especulación equivalentes. Si difieren, etiquetar los resultados como orientativos. Mantener Strata fuera de los requisitos del ZIP.

**Referencia del proyecto.** En [la demostración de Nichonauta a partir de 9:16](https://www.youtube.com/watch?v=NPX5-I-uGAA&t=556s), el autor informa de 4.109 tokens/s de entrada al procesar un libro y de más de 200 tokens/s de salida al generar código. Utiliza una RTX 3060, una variante personalizada de cuatro bits, Strata modificado y DFlash2. [A partir de 9:54](https://www.youtube.com/watch?v=NPX5-I-uGAA&t=594s) explica que el filtro de repetición cortó la respuesta. Las cifras motivan las metas del proyecto. Son tareas diferentes y la respuesta incompleta quedaría descartada en nuestro control de calidad.

## 6. V0.1 · ZIP portable de referencia

El [workflow de CUDA heredado](https://github.com/damonwork/llama.cpp/blob/0e66caddc718cfabf35b7c04c4097a8cfa26eb4e/.github/workflows/build-cuda-windows.yml) compila el destino `ggml-cuda` para NVIDIA. El [flujo de publicación](https://github.com/damonwork/llama.cpp/blob/0e66caddc718cfabf35b7c04c4097a8cfa26eb4e/.github/workflows/release.yml#L1204-L1300) separa el backend y sus DLL. Se necesita un flujo del fork que entregue el paquete completo en una sola descarga.

- [ ] Crear `.github/workflows/windows-blackwell.yml` con permisos `contents: read` y compilación al actualizar código o scripts de `moe-blackwell`. Evitar compilaciones al editar solo documentación. Verificar que Actions está habilitado. Usar `push` para el primer build de la rama. El [disparador manual `workflow_dispatch`](https://docs.github.com/en/actions/how-tos/manage-workflow-runs/manually-run-a-workflow) requiere que el workflow exista en la rama predeterminada para ofrecer el botón en GitHub.
- [ ] Usar un runner Windows x64 y MSVC con Ninja en modo Release. Partir de la acción CUDA del fork para 13.5 y comprobar el controlador real antes de elegir la versión definitiva. El binario debe incluir código nativo para [Blackwell con capacidad 12.0](https://developer.nvidia.com/cuda/gpus). [Compatibilidad de NVIDIA](https://docs.nvidia.com/cuda/cuda-toolkit-release-notes/).
- [ ] Mantener el backend CPU. Configuración inicial de CMake según el [backend CUDA](https://github.com/damonwork/llama.cpp/blob/0e66caddc718cfabf35b7c04c4097a8cfa26eb4e/ggml/src/ggml-cuda/CMakeLists.txt#L21-L113) y [MSVC para CPU](https://github.com/damonwork/llama.cpp/blob/0e66caddc718cfabf35b7c04c4097a8cfa26eb4e/ggml/src/ggml-cpu/CMakeLists.txt#L288-L345).

```text
-DGGML_CUDA=ON -DCMAKE_CUDA_ARCHITECTURES=120a-real
-DGGML_NATIVE=OFF -DGGML_CPU=ON -DGGML_AVX2=ON -DGGML_AVX512=OFF
-DLLAMA_BUILD_TOOLS=ON -DLLAMA_BUILD_SERVER=ON
```

`GGML_NATIVE=OFF` evita optimizar para la CPU del runner. Limitar las arquitecturas CUDA reduce el trabajo de compilación. El binario oficial puede incluir el mismo código para la GPU, así que aún hay que medir cualquier ganancia.

- [ ] Generar `llama-server.exe` con interfaz de chat local incorporada, `llama-cli.exe`, `llama-bench.exe` y `llama-perplexity.exe`. Incluir las DLL propias, las redistribuibles de CUDA y cuBLAS, las dependencias de MSVC necesarias y las licencias aplicables. Validar las dependencias desde una carpeta limpia sin el Toolkit en `PATH`.
- [ ] Añadir `Iniciar.cmd`, `Probar.cmd` y una guía breve en español. Aceptar rutas con espacios y acentos. Recordar la ubicación de los modelos fuera del ZIP. Si falta una parte o CUDA no se detecta, mostrar un diagnóstico claro y evitar medir accidentalmente en CPU.
- [ ] Empaquetar `llama-win-x64-rtx5060ti-<sha>.zip` con manifiesto de commit, compilador, toolkit, opciones y sumas SHA-256. Subir como artefacto de Actions, sin publicar una release automática y sin pesos ni información personal.
- [ ] En CI, comprobar que arrancan las herramientas, están los archivos esperados y se reconocen las opciones. En el PC, confirmar GPU en `--list-devices`, servidor local, primera respuesta, cierre limpio y reinicio. El runner estándar no puede validar el rendimiento de la 5060 Ti.

## 7. V0.2 · Encontrar el mejor perfil sin modificar la inferencia

### Primer arranque propuesto

Ejemplo para `cmd.exe` desde el ZIP ya extraído, con ambas partes dentro de `modelos`. El lanzador definitivo sustituirá esa ruta por la elegida. Esta orden está contrastada con los [argumentos del servidor](https://github.com/damonwork/llama.cpp/blob/0e66caddc718cfabf35b7c04c4097a8cfa26eb4e/tools/server/README.md), pendiente de ejecución.

```bat
llama-server.exe -m ".\modelos\Qwen4-35B-A3B-UD-Q4_K_XL-00001-of-00002.gguf" ^
  --host 127.0.0.1 --port 8080 -np 1 -c 8192 --jinja --no-mmproj ^
  -fa on -ctk f16 -ctv f16 --cache-ram 0 --spec-type none ^
  --load-mode mmap --lazy-mode on -ot per_layer_token_embd=CPU ^
  --cpu-moe --moe-cache-fit --fit-target 1536 --moe-cache-cpu-share 0 ^
  --temp 1.0 --top-p 0.95 --top-k 20 --min-p 0 --presence-penalty 0 --repeat-penalty 1
```

Usar `http://127.0.0.1:8080`. Confirmar en el registro que CUDA cargó, la tabla PLE queda bajo demanda, el contexto es el solicitado y existe caché de expertos. Guardar la línea `same as` con los parámetros elegidos. `--cache-ram 0` desactiva la caché de prompts en RAM durante la prueba. La caché MoE sigue activa.

**Detalle del fork.** Un `-ot` explícito cuenta como colocación manual en [common_moe_cache_fit](https://github.com/damonwork/llama.cpp/blob/0e66caddc718cfabf35b7c04c4097a8cfa26eb4e/common/common.cpp#L1390-L1462). Por eso se pide también `--cpu-moe`. El [ajuste de carga y reparto](https://github.com/damonwork/llama.cpp/blob/0e66caddc718cfabf35b7c04c4097a8cfa26eb4e/common/common.cpp#L1550-L1610) estima el espacio y deja la fracción de CPU sin medir. Un fallo de caché significa que el experto requerido aún no está en VRAM. Un reparto de 0,5 pide calcular en CPU aproximadamente la mitad de esos fallos una vez llena la caché.

### Orden de las pruebas

Cambiar un factor por vez. Conservar dos candidatos por etapa y volver a cruzar tamaño, carga y reparto al final porque interactúan. Detener una pasada si Windows empieza a paginar de forma sostenida, hay errores CUDA, se reduce el contexto solicitado o se pierde el margen de memoria. Guardar la causa y volver al último perfil estable.

| Paso | Comparación | Decisión |
|---|---|---|
| A · Referencia | Misma revisión sin parches. Quitar `--moe-cache-fit`, usar `--cpu-moe --moe-cache-mib 0`. Medir también una distribución estática con `--n-cpu-moe N` en lugar de `--cpu-moe`. Empezar con N alto y bajarlo según la memoria que quede. | Guardar la mejor distribución estática estable y medir la configuración automática del ejemplo por separado. |
| B · Caché | Conservar `--cpu-moe` y los parámetros efectivos de lote e hilos. Comparar el ajuste automático con `--moe-cache-mib` de 4.096, 6.144 y 8.192 MiB. Probar 9.216 solo si queda margen. Escribir los números sin separador en el comando y retirar `--moe-cache-fit` en pasadas manuales. | Escoger por generación sostenida y pausas, anotando también los MiB efectivos. En modo manual verificar la reserva en el registro. |
| C · RAM y PCIe | Comparar `--load-mode mmap` y `auto`. Luego quitar el modo explícito con `--moe-cache-fit` para observar su elección. Ensayar `none` o `dio` solo si caben los pesos residentes y quedan 4 GiB de RAM disponibles. Conservar `--lazy-mode on` y PLE en CPU. Probar `--moe-cache-cpu-share` de 0, 0.5 y 0.95 en los modos viables. | Repetir alrededor del ganador, por ejemplo 0.25 o 0.75. Controlar que el modo real coincide con el solicitado. Evitar fijar todo el modelo por defecto. |
| D · CPU | Comparar `-t` de 6, 8 y 12, y después `-tb` para entrada. Respetar el número real de hilos disponibles. Comparar afinidad a núcleos P solo tras identificarlos y si mejoran las latencias. | Elegir la menor cantidad de hilos que rinda dentro del margen de ruido del máximo y deje Windows utilizable. |
| E · Entrada | Ensayar `-b / -ub` de 2048/512, 2048/1024, 2048/2048 y 4096/2048 frente a los valores automáticos. | Un lote físico mayor puede reutilizar expertos en el prompt y consumir más búfer. Revalidar espacio de caché y tiempo al primer token. |
| F · MTP | Sustituir `--spec-type none` por `--spec-type draft-mtp --spec-draft-n-max 1` y después 2. Conservar `-np 1`. Recalcular el margen al activar MTP. | Medir propuestas, aceptaciones, tokens finales por segundo y respuestas correctas. Desactivar si hay regresiones. [Incidencia en Windows con varias secuencias](https://github.com/ggml-org/llama.cpp/issues/33673). Verificar la versión probada. |
| G · Contexto | Repetir con 32.768 tokens. Probar 65.536 y 131.072 solo si caben. Reducir primero la caché MoE y después el lote. | Registrar la longitud real del prompt, el espacio libre para generar y los tiempos al principio y al final. Conservar KV FP16. Si no cabe, documentar el último contexto estable. |

### Cómo saber si se está midiendo la ruta correcta

- La [documentación de caché del fork](https://github.com/damonwork/llama.cpp/blob/0e66caddc718cfabf35b7c04c4097a8cfa26eb4e/docs/moe-cache.md) distingue la generación con lotes pequeños del procesamiento inicial con lotes grandes. En Windows, `auto` con CUDA puede fijar en su sitio parte de los expertos mapeados, hasta aproximadamente 12 GiB para 32 GiB de RAM. `mmap` explícito mantiene las páginas movibles. Ninguno de esos dos casos habilita por sí solo la consulta dentro del grafo CUDA.
- Con pesos en memoria fijada, un dispositivo y lotes de hasta 8 tokens, el grafo puede consultar y llenar la caché sin una ida y vuelta a CPU por capa. Si la CPU comparte los fallos, dejar al menos dos procesadores lógicos libres tanto con `-t` como con `-tb`. Buscar `look up and fill the cache within the graph` en el registro. Repetir con `LLAMA_MOE_CACHE_IN_GRAPH=0` como control y retirar la variable al acabar.
- [La carga diferida del modelo](https://github.com/damonwork/llama.cpp/blob/0e66caddc718cfabf35b7c04c4097a8cfa26eb4e/src/llama-model-loader.cpp#L1596-L1615) permite mantener la tabla PLE bajo demanda aunque cambie la carga de los demás pesos. Confirmarlo en cada modo. Si el sistema rechaza memoria fijada, volver a `mmap` o `auto` y repetir con menos presión.
- [Activar la traza MoE](https://github.com/damonwork/llama.cpp/blob/0e66caddc718cfabf35b7c04c4097a8cfa26eb4e/src/llama-moe-cache.cpp#L1379-L1391) desactiva la ruta dentro del grafo en esta revisión. El [script de ajuste existente](https://github.com/damonwork/llama.cpp/blob/0e66caddc718cfabf35b7c04c4097a8cfa26eb4e/scripts/moe-cache-tune.py#L528-L533) usa esa traza. Separar diagnóstico y cronometraje. El lanzador portable usará PowerShell y las solicitudes HTTP reales al servidor, sin depender de Python.

## 8. Medición y control de calidad

**Dos referencias.** Conservar el binario de llama.cpp sin cambios en la misma revisión y con las mismas opciones de compilación. Comparar primero sus perfiles. Para atribuir una ganancia a un parche, ejecutar el original y el parcheado con **idéntico perfil**. En una actualización del proyecto base, volver a medir el original antes de mezclar cambios.

1. Preparar entradas públicas o sintéticas versionadas con su hash y contar tokens con el tokenizador del servidor. Usar el mismo chat, plantilla, razonamiento, semilla, parámetros de muestreo y límite de salida en cada par. Incluir español, código, matemáticas y documentos con datos verificables al principio, en medio y al final.
2. Separar apertura del proceso, primer prompt y sesión caliente. Reiniciar el proceso no vacía la caché del sistema. Para conversación, medir 512 y 4.096 tokens de entrada con 256 de salida como objetivo. Añadir 10.000 de entrada con ventana suficiente. Para contexto largo, reservar espacio para la plantilla y la respuesta. Informar los tokens efectivos si termina antes.
3. Alternar A y B. Tras un calentamiento igual, hacer cinco repeticiones para descartar candidatos y al menos veinte por finalista para informar mediana y percentil 95 de latencia. Usar `cache_prompt: false` en peticiones independientes y verificar el recuento de entrada realmente evaluado. Medir aparte un segundo turno con prefijo reutilizado.
4. Obtener los tiempos nativos de [llama-server](https://github.com/damonwork/llama.cpp/blob/0e66caddc718cfabf35b7c04c4097a8cfa26eb4e/tools/server/README.md) y cronometrar en el cliente la llegada del primer token y de la primera respuesta visible tras el razonamiento. Registrar entrada y generación por separado. El [llama-bench de esta revisión](https://github.com/damonwork/llama.cpp/blob/0e66caddc718cfabf35b7c04c4097a8cfa26eb4e/tools/llama-bench/llama-bench.cpp) sirve de apoyo para casos estáticos, sin sustituir las mediciones de caché dinámica del servidor.
5. Registrar picos de RAM, VRAM dedicada y compartida, actividad de disco, paginación y enlace PCIe bajo carga. Recoger aciertos, fallos CPU, bytes transferidos y aceptación MTP cuando estén disponibles. Indicar «sin dato» si faltan contadores. Mantener resultados con trazas separados de los de rendimiento.

### La calidad manda

- El objetivo es evitar pérdida **adicional** frente a esos dos GGUF. La propia cuantización UD-Q4_K_XL ya difiere de los pesos originales. Ninguna batería finita demuestra equivalencia en todas las tareas.
- Conservar el razonamiento y su presupuesto. Ejecutar una prueba determinista con temperatura cero y una prueba de uso real con muestreo idéntico y varias semillas emparejadas. Comparar respuestas de referencia, soluciones exactas, pruebas de código y recuperación de datos. Registrar errores nuevos y repeticiones anómalas. No premiar una respuesta truncada por haber tardado menos.
- Medir la variación de la referencia contra sí misma. Cuando sea compatible, usar [llama-perplexity y divergencia KL](https://github.com/damonwork/llama.cpp/blob/0e66caddc718cfabf35b7c04c4097a8cfa26eb4e/tools/perplexity/README.md) con los mismos tokens y logits de referencia. Para parches de caché, revisar también logits con una secuencia fija, token a token, en la ruta real de generación. La evaluación por lotes puede saltarse esa ruta. Comprobar la verificación y el rechazo de propuestas MTP por separado.
- Ante un fallo reproducible nuevo, divergencia sin explicar o pérdida de calidad, mantener el perfil anterior. Investigar las primeras diferencias de logits, selección de expertos, PLE y estado recurrente. Las diferencias de redondeo entre CPU y GPU pueden cambiar texto sin implicar por sí solas una pérdida general.

### Plantilla mínima del informe local

Guardar `resultados/<fecha>-<sha>/` con `equipo.json`, `configuracion.json`, `medidas.csv`, `calidad.md` y registro depurado. Incluir versión de Windows, controlador, hashes del modelo y del binario, línea de mando efectiva y razones de descarte. No subir automáticamente los informes.

| Perfil | Contexto ocupado / máximo | Entrada tok/s | Salida tok/s | Primer token p50 / p95 | VRAM dedicada / compartida | RAM libre mín. | Calidad | Decisión |
|---|---|---:|---:|---|---|---|---|---|
| Estático sin parches | Pendiente | — | — | — | — | — | — | Referencia |
| Caché automática | Pendiente | — | — | — | — | — | — | Medir |
| Mejor ajuste manual | Pendiente | — | — | — | — | — | — | Medir |
| Parche aislado | Pendiente | — | — | — | — | — | — | Comparar |

### Registro de progreso

**Protocolo inicial P1.** Usar el servidor ya cargado, una sesión, contexto de 8.192 y textos públicos fijos. Congelar textos, hashes y parámetros de muestreo al medir V0.1. Si se cambia la prueba, versionar el protocolo y repetir la referencia. Conservar tanto el resultado de V0.1 como el de la última versión estable.

| Indicador | Prueba comparable | Cuándo marcarlo como alcanzado |
|---|---|---|
| Entrada | Evaluar 4.096 tokens nuevos de un documento, incluida la plantilla, sin reutilizar prefijos. Verificar el recuento real del servidor. | Mediana de al menos 4.000 tokens/s de entrada. Registrar también tiempo hasta el primer token. |
| Salida | Conversación en español con 512 tokens de entrada y objetivo de 256 de salida. Dividir los tokens finales, incluido el razonamiento, por el tiempo de generación con propuesta y verificación. Excluir borradores descartados. | Mediana de al menos 180 tokens/s de salida. Registrar longitud efectiva, tiempo hasta la primera respuesta visible y tareas completadas. |
| Calidad y estabilidad | Repetir la batería de calidad de esta sección. Separar las pruebas de código y de contexto largo. Revisar latencia p95, paginación y errores. | Sin regresión detectada frente al mismo GGUF, sin cortes artificiales ni fallos y con 30 minutos de uso estable. |

Realizar 20 o más repeticiones por prueba finalista. Contabilizar también fallos y truncamientos. Para declarar la **meta conjunta**, cumplir las tres filas con el mismo binario y perfil. Si se alcanza cada cifra con ajustes distintos, informar los dos resultados por separado. Un ajuste útil puede pasar a estable por el criterio de la sección 9 aunque aún quede lejos de la meta.

| Versión y commit | Perfil / protocolo | Entrada mediana | Avance a 4.000 | Salida mediana | Avance a 180 | Calidad y estabilidad | Informe y decisión |
|---|---|---:|---:|---:|---:|---|---|
| V0.1 · Por compilar | Estático / P1 | — | — | — | — | Pendiente | Medir referencia |
| V0.2 · Prevista | Mejor ajuste / P1 | — | — | — | — | Pendiente | Comparar con V0.1 |
| V0.3 · Prevista | Reparto calibrado / P1 | — | — | — | — | Pendiente | Comparar con V0.2 |

- Completar cada fila con fecha, SHA del binario, perfil y ruta al informe local. Añadir filas para nuevas versiones y ensayos descartados. El guion indica que falta medir.
- **Avance por indicador** = 100 × mediana medida / objetivo original. Ejemplo ficticio, 2.000 de entrada y 90 de salida representan un 50 % en cada indicador. Mantener los porcentajes por separado, incluso si superan el 100 %.
- **Mejora entre versiones** = 100 × (mediana nueva / mediana anterior − 1). Al pasar de 60 a 90 tokens/s la mejora sería del 50 %. Para medir el efecto de un parche usar los controles de perfil idéntico de esta sección.
- **Revisión de metas.** Tras V0.1 y V0.2, anotar fecha, resultados, limitación observada, meta revisada y motivo. Conservar los objetivos originales como referencia histórica. Elegir la siguiente prueba según la fase que más tiempo añada al uso real.

## 9. V0.3 en adelante · Cambios de código condicionados a las mediciones

- [ ] **V0.3 · Calibración del reparto.** Si el mejor porcentaje depende del equipo o del tipo de entrada, empezar con una prueba breve desde el lanzador. Guardar el resultado por modelo, GPU, enlace, hilos, carga y contexto. Si cambia durante las sesiones, instrumentar `src/llama-moe-cache.cpp` y la ruta CUDA. Medir tiempo efectivo de CPU, transferencias y esperas. Probar pequeños ajustes en ventanas con suficientes fallos, congelar al estabilizarse y permitir volver al reparto fijo. Evitar sincronizaciones por capa solo para medir.
- [ ] **V0.4 · Elegir un único cuello de botella.** Si hay expulsiones repetidas, comparar la política actual con admisión limitada y frecuencia reciente por capa. Si dominan las lecturas PLE, probar una cola acotada de precarga de filas exactas. Si domina la entrada, evaluar doble búfer y reutilización por lote. Si domina el cálculo GPU, perfilar las operaciones K-quant y el experto compartido antes de fusionar operaciones. Cada hipótesis tendrá su propio interruptor y su propia comparación.
- [ ] **V0.5 · Especulación adaptativa.** Solo si 1 y 2 propuestas ganan en cargas distintas, probar una política que elija profundidad por tokens verificados por milisegundo y pueda desactivarse. Validar rechazo, reinicio de conversación y contexto largo.
- [ ] **Cierre de cada versión.** Proponer como umbral inicial al menos un 5 % de mejora en la mediana de la métrica objetivo, superior al ruido de repetición, sin regresión de calidad, sin deterioro relevante del p95 y con 30 minutos de uso estable. Si la diferencia es pequeña, preferir el perfil con más memoria libre. Conservar el ZIP, SHA y perfil anterior para volver atrás sin redescargar los pesos.

**Primera decisión práctica.** Entregar primero el ZIP de referencia y medir la caché existente. Si con los mismos pesos y ajustes ya se alcanza el rendimiento buscado, mantener el fork pequeño. Si Strata sigue siendo más rápido en condiciones equivalentes, identificar si la diferencia está en la lectura del prompt, el reparto de fallos, el acceso a PLE o la especulación antes de tocar los núcleos CUDA.

## 10. Cálculos de ancho de banda

Estos cálculos aíslan la capacidad de cada componente. El rendimiento del sistema depende de cuánto tráfico genera realmente cada fase y de qué trabajo pueden hacer en paralelo la GPU, el enlace y la CPU. Se usan GB y MB decimales para el ancho de banda y GiB y MiB binarios para el tamaño de la caché.

| Componente | Máximo nominal | Cómo se obtiene |
|---|---:|---|
| GDDR7 de la RTX 5060 Ti | 448 GB/s | [28 Gbit/s por línea y bus de 128 bits](https://www.msi.com/Graphics-Card/GeForce-RTX-5060-Ti-16G-GAMING/Specification) → 28 × 128 / 8. |
| RAM DDR4-3200 o DDR5-4800 | 51,2 o 76,8 GB/s | Dos canales de 64 bits, 3.200 o 4.800 MT/s × 16 bytes. [Core i9-12900K como ejemplo](https://www.intel.com/content/www/us/en/products/sku/134599/intel-core-i912900k-processor-30m-cache-up-to-5-20-ghz/specifications.html). Falta confirmar el i9 concreto, los canales y la velocidad real. |
| PCIe 4.0 ×8 o 5.0 ×8 | 15,75 o 31,51 GB/s por sentido | [Tabla de PCI-SIG](https://pcisig.com/sites/default/files/files/PCI-SIG-Seamless_Transition_to_PCIe_5.0_in_System_Implementations_FINAL.pdf#page=6). La tarjeta usa ocho líneas. Verificar generación y ancho negociados bajo carga. |

### Salida · Qué exige sostener 180 tokens/s

El tiempo disponible es 1.000 / velocidad en milisegundos. El presupuesto máximo de tráfico por token final es el ancho de banda dividido por esa velocidad. Cada columna supone uso perfecto de ese recurso.

| Salida (tokens/s) | Tiempo por token | Lectura de VRAM | RAM → GPU por PCIe 4.0 ×8 | RAM → GPU por PCIe 5.0 ×8 |
|---:|---:|---:|---:|---:|
| 100 | 10,00 ms | 4,48 GB | 157,5 MB | 315,1 MB |
| **180** | **5,56 ms** | **2,49 GB** | **87,5 MB** | **175,1 MB** |
| 200 | 5,00 ms | 2,24 GB | 78,8 MB | 157,6 MB |

**Escenario ideal de VRAM.** Si una pasada ordinaria leyera de 2,0 a 2,4 GB por token desde la GPU, 448 / 2,4 a 448 / 2,0 daría **187–224 tokens/s**. Sostener 180 requeriría de 360 a 432 GB/s, del 80 al 96 % del máximo nominal. Es una hipótesis de tráfico pendiente de medir. Los 3B de parámetros activos por sí solos no fijan ese volumen porque varían las precisiones, la reutilización, la atención y el trabajo en CPU.

**Cómo interpretar el límite.** Si se miden 120 MB transferidos por token final, PCIe 4.0 ×8 permitiría como máximo unos 131 tokens/s por ese enlace. Antes de intentar 180 habría que mover menos pesos, aumentar aciertos o repartir mejor los fallos con el i9. La especulación puede amortizar una lectura entre varios tokens aceptados, pero hay que contar también el tiempo de proponer, verificar y descartar. Medir siempre sobre los tokens finales.

### Entrada · Cuándo serían posibles 4.000 tokens/s

[Unsloth](https://unsloth.ai/docs/models/qwen4) estima 21,6 GB de pesos MoE. Para un lote físico de 4.096 tokens, el límite impuesto solo por las transferencias es **4.096 × ancho de banda PCIe (GB/s) / GB movidos por lote**. El cálculo supone que los expertos necesarios se transfieren una sola vez por lote y que este cabe en memoria.

| Escenario hipotético | GB movidos por lote | Límite PCIe 4.0 ×8 | Límite PCIe 5.0 ×8 | Tráfico requerido para 4.000 tokens/s |
|---|---:|---:|---:|---:|
| Transferir los 21,6 GB en cada lote | 21,60 | 2.987 tokens/s | 5.975 tokens/s | 21,09 GB/s |
| Reutilizar 9 GiB de expertos durante todo el lote | 11,94 | 5.405 tokens/s | 10.813 tokens/s | 11,66 GB/s |

La segunda fila resta 9 × 1.073.741.824 bytes a los 21,6 GB y usa el resultado sin redondear. La [caché MoE de esta revisión](https://github.com/damonwork/llama.cpp/blob/0e66caddc718cfabf35b7c04c4097a8cfa26eb4e/docs/moe-cache.md) está orientada a lotes pequeños. Los lotes grandes suben los expertos que necesitan. **Reservar 9 GiB para generación no garantiza ese ahorro al procesar el prompt.** Confirmar la reutilización midiendo bytes reales. Un prompt de 4.096 tokens dividido en cuatro lotes físicos de 1.024 puede volver a transferir los mismos pesos cuatro veces.

- [ ] Tras la matriz de la sección 7, probar `-b 4096 -ub 4096` solo si queda margen para los búferes y se conserva la KV FP16. Registrar el tamaño físico real. Volver al último valor estable si aparece presión de memoria.
- [ ] Medir el tráfico de expertos y el ancho de banda efectivo en una ejecución de diagnóstico. Si faltan contadores, dejar el cálculo como estimación. Repetir sin trazas para registrar la velocidad.
- [ ] Recalcular los límites con el tráfico observado y contrastarlos con el tiempo total. Si el enlace tiene margen, investigar cálculo, esperas entre CPU y GPU, acceso a PLE y búferes antes de ampliar la caché.
