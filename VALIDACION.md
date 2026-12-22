# Verificación de BeyondOS

Pruebas realizadas el 12 de diciembre de 2026 en el proyecto local. La guía de arranque y los requisitos están en [README.md](README.md).

## Revisión para Linux

Pruebas en Ubuntu 24.04 x86_64, Qt 6.4, Xvfb y perfiles aislados. La imagen compila QML, Python y los shaders. Pasaron las 28 pruebas de `python3 -m unittest discover -s tests -v`. Se abrió cada una de las 21 apps y se copió texto desde Ajustes hasta Notas. No se midió una Raspberry Pi física.

- Se inyectaron mensajes de prueba de tres conversaciones distintas del transporte local y se tocó el [aviso](docs/visual/aviso.png) en el centro y ambos extremos. En los tres casos se verificó el identificador del chat abierto. Se comprobó el cierre de la ventana con el teclado activo.
- La [lista de WhatsApp](docs/visual/whatsapp-lista.png), la [conversación](docs/visual/whatsapp-chat.png), el [panel de personalización](docs/visual/whatsapp-estilo.png) y el [alias con teclado](docs/visual/whatsapp-teclado.png) muestran datos ficticios. Las pruebas cubren asociaciones entre LID y teléfono, nombres, filtros y borrado de alias.
- Se comprobó el [cristal sobre Clima](docs/visual/cristal-clima.png) con datos de prueba, la [tarjeta de información estática](docs/visual/informacion.png), el [teclado](docs/visual/teclado.png), la [calculadora](docs/visual/calculadora.png) y las [funciones científicas en 332 px](docs/visual/cientifica.png).
- En una pasada con vídeos públicos, desde la apertura hasta el primer avance de la posición del reproductor transcurrieron 7,58 s. Tres cambios con el siguiente clip preparado tomaron 0,57, 0,56 y 0,48 s. Al cerrar y reabrir la app en la misma sesión se midieron 0,60 s. Al bloquear, el reproductor quedó en pausa sin descargas pendientes. En otra prueba con enlaces fallidos el primer vídeo tardó 13,23 s. Los tiempos incluyen red y decodificación, y dependen del proveedor. Las pruebas visuales se hicieron sin salida de audio física.

## Mediciones históricas de la vista anterior

Las cifras siguientes documentan una revisión anterior de la ventana QML nativa para Mac. El lanzador `BeyondOS.command` vuelve a abrir esa ventana con Metal y mantiene separados los controles del sistema Linux.

Mac Intel con Iris Graphics 6100, macOS 12, Qt 6.7 y Metal. Ventana lógica de 420 × 679, escala 2 y panel de 60 Hz. La prueba usó el antiguo lanzador con `--profile` con un perfil temporal. Los intervalos se miden entre señales de presentación de Qt.

| Escena | Fotogramas | FPS | p95 del intervalo | Máximo |
| --- | ---: | ---: | ---: | ---: |
| Cambio de página en el escritorio | 299 | 59,88 | 17,81 ms | 23,66 ms |
| Centro de control | 289 | 59,67 | 17,80 ms | 20,91 ms |
| Desplazamiento en Ajustes | 296 | 59,78 | 17,90 ms | 30,69 ms |
| Gesto de inicio | 300 | 60,02 | 17,76 ms | 27,73 ms |

Durante dos segundos en reposo, bloqueo, escritorio y Ajustes registraron 0, 2 y 1 fotogramas adicionales respectivamente. El segundero de Reloj avanza una vez por segundo en el escritorio. Abrir Ajustes tomó 492 ms en esta ejecución. Se observó un intervalo superior a 25 ms al desplazar Ajustes y otro al volver a inicio. Los resultados corresponden a estas escenas y al equipo de prueba. No se midieron 120 Hz, el consumo de GPU en porcentaje ni una Raspberry Pi física.

## Escritorio

Las capturas de [inicio](docs/visual/inicio.png), [segunda página](docs/visual/pagina.png), [Cristal](docs/visual/cristal.png), [Noche](docs/visual/noche.png) y [búsqueda](docs/visual/buscador.png) corresponden a perfiles temporales con datos de ejemplo. Se comprobaron el gesto horizontal, el intercambio entre un icono y el dock, la búsqueda de Cámara sin tilde, la apertura de carpetas y el diseño compacto.

## Cristal y aplicaciones nativas

Se abrió `BeyondOS.command` en modo Ahorro con un directorio temporal y las mismas preferencias visuales. Las capturas del centro de control [antes](docs/visual/centro-antes.png) y [después](docs/visual/centro-cristal.png) provienen del arranque normal en Metal. Los controles comparten una captura filtrada. En [Ajustes](docs/visual/ajustes-cristal.png) y [Clima en Linux](docs/visual/clima-cristal-linux.png) se comprobó la continuidad de la lista bajo la cabecera al desplazarla. Las franjas incluyen cuatro filas lógicas adicionales por lado para filtrar el límite.

En una medición separada con `BEYOND_PROFILE_GRAPHICS=economy ./BeyondOS.command --profile`, Metal a 60 Hz y escala 2×, el centro de control promedió 59,94 FPS con un p95 de 18,24 ms. Ajustes promedió 59,68 FPS durante el desplazamiento, con un p95 de 18,60 ms y dos intervalos superiores a 25 ms. En dos segundos de reposo de Ajustes no se presentaron fotogramas adicionales.

La imagen Linux x86_64 pasó 29 pruebas. `tests/test_glass.py` comprueba en Qt Quick con Xvfb que el modo Ahorro conserva la franja de la cabecera, que líneas alternas de un píxel se mezclan en gris, que el desenfoque de un borde es gradual y que la textura se actualiza al solicitarlo. La comprobación en Docker usó OpenGL sin una Raspberry Pi física.

- [Clima sobre la tarjeta azul](docs/visual/clima.png) y [la misma cabecera sobre el pronóstico](docs/visual/clima-detalles.png) usan datos locales de prueba.
- Se probó el [PIN](docs/visual/pin.png) con una clave temporal, pulsación en Docker y teclado físico simulado en Mac. Se verificaron los gestos de cierre de tarjetas, descarte de avisos y el estado de una nota al retomar la app.
- En la [cámara](docs/visual/camara.png) se utilizó una señal sintética NV12 de 640 × 480. Con zoom 2× se comprobó el recorte a 320 × 240, el guardado de un MP4 y la cancelación de la cuenta regresiva al bloquear.
- En Docker se comprobó copiar desde Ajustes y pegar en Notas. El entorno de prueba sin servidor PulseAudio emitió advertencias de audio.
- El reinicio de una tarjeta reconstruye la página QML mientras el hilo de interfaz siga respondiendo. Una ventana Wayland recibe una solicitud de cierre y un aviso tras 4,5 segundos si sigue abierta. Las apps QML comparten el proceso.

## Pruebas realizadas

- Imagen `beyondos-web` para Linux x86_64 compilada. La compilación procesa shaders, bytecode Python y los archivos QML y JavaScript. La suite de esa revisión contenía 25 pruebas que se ejecutan con `docker run --rm beyondos-web python3 -m unittest discover -s tests -v`. En macOS las pruebas del servidor se ejecutaron con aiohttp y los recursos de noVNC de la imagen.
- En la revisión del dock se repitió el perfil de Metal. El centro de control promedió 59,77 FPS, el desplazamiento en Ajustes 59,80 FPS y el gesto de inicio 60,06 FPS. Los intervalos p95 fueron 20,46, 17,95 y 21,07 ms respectivamente. En una ejecución anterior con más carga hubo intervalos de hasta 57,2 ms. Una muestra de reposo de Ajustes registró actividad inesperada. En cinco comprobaciones separadas de 1,1 a 1,3 segundos no hubo fotogramas adicionales.
- En Mac y Docker se probó el arrastre desde el borde inferior, el retorno tras cancelar y la inversión de una transición activa. En Mac también se probaron las cabeceras a 332 px de ancho, la vista previa del dock, el guardado de su radio y la apertura de 18 apps en un perfil temporal. Véanse [los criterios de movimiento](MOVIMIENTO.md).
- En Mac y Linux x86_64 se reprodujo vídeo público con Qt Multimedia, se leyeron comentarios con la API de TikWM y se comprobó la pausa al bloquear. Algunos enlaces de vídeo caducaron o fallaron. Los mensajes exportados se probaron con datos locales de ejemplo.
- Se probó la importación de favoritos y recientes con mensajes protobuf de prueba. En Mac y Linux se seleccionó un favorito en QML y se verificó que el transporte simulado recibiera los mismos bytes WebP. La comprobación de avisos de llamadas usó eventos simulados.
- Se verificaron el gesto prolongado de bloqueo, el movimiento y guardado del reloj y el desbloqueo por deslizamiento. En el Mac se comprobó el acceso al editor con PIN temporal sin salir del bloqueo, y el escritorio con iconos de 96 px con y sin etiquetas.
- Se abrieron las 21 aplicaciones en el entorno de pruebas de Ubuntu con cámara virtual. En el Mac se abrieron 18 sin solicitar el uso de la cámara. Se comprobó la lectura de texto español con Vision en el Mac y con Tesseract en Ubuntu.
- Se estableció una conexión de prueba con WhatsApp hasta recibir un QR en Mac y Ubuntu. Se detuvieron los clientes sin vincular un teléfono. Las respuestas por gesto, avisos, estados de lectura, voz y dibujo se probaron con datos y transporte simulados. Falta verificar la vinculación por teléfono, la sincronización con una cuenta y el envío real entre dispositivos.
- Con la fuente de prueba de GStreamer se guardó una foto y se generó un clip de 1280 × 720. La cámara graba clips sin sonido. El envío de notas de voz usa una ruta separada. FFprobe confirmó salidas de 2160 × 3840 y 3840 × 2160 en el editor. Se generaron un collage, un recorte, un relleno con LaMa y un sticker de 24 cuadros.
- Firefox conectó un escritorio de prueba en dos tamaños de ventana. Se verificó un túnel temporal con HTTPS desde el Mac y un cliente Linux autenticado que recibió el protocolo de pantalla mediante WSS. Se cerró el túnel y se descartó el escritorio. No se probó en un móvil físico.
- La biblioteca de neonize 0.12.4 devolvió su versión al cargarla en Python bajo Linux ARM64 emulado. La construcción completa de la imagen ARM64 se detuvo por la batería crítica después de la primera capa de dependencias. Docker puede reutilizar esa capa al repetir el comando de la guía.

## Límites que requieren verificación adicional

Permanecen pendientes las pruebas físicas de VideoCore VI, cámara libcamera o V4L2, gestos multitáctiles, lector de huellas, red, audio Bluetooth dual y sensores. El acceso real al selector de Google Fotos necesita credenciales OAuth y la aprobación del usuario. La integración con otros ordenadores depende de KDE Connect. No se han certificado prestaciones de servicios propietarios de OPPO. Los avisos por ráfagas de ventanas y carga sostenida son indicios de actividad y no clasifican software malicioso.
