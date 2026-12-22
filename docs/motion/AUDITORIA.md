# Auditoría de movimiento (estado anterior, commit `a7c9637`)

## Versiones de Qt por forma de uso

| Uso | Qt / PyQt | Raíz QML | Render |
|---|---|---|---|
| Mac (`BeyondOS.command` → `mac.sh`) | 6.7 (PyQt6 6.7.1) | `BeyondWindow.qml` | Metal |
| Navegador (`web.sh`, Docker) | **6.4.2** (PyQt 6.6.1) | `shell.qml` | OpenGL por software (llvmpipe) en Xvfb |
| Linux / Raspberry (`install.sh`) | 6.4.2 (paquetes de Ubuntu 24.04) | `shell.qml` | eglfs, OpenGL |

Piso: **Qt 6.4**. Sin `MultiEffect` (6.5). La imagen tampoco trae `QtQuick.Shapes`. Los efectos usan `ShaderEffect` + `.qsb` (`bake.sh`), `Canvas` o `Rectangle`.

## Mapa de pantallas y capas (`BeyondWindow.qml`)

De atrás hacia delante, en orden de declaración (el `z` explícito se indica):

| Capa | Elemento | Línea | Carga |
|---|---|---|---|
| `scene` | `MountainPaper` (fondo) | 448 | siempre |
| `scene` | `HomeScreen` | 458 | siempre, `visible: !locked` |
| `scene` | `homeVeil` (desenfoque al abrir app) | 468 | siempre |
| `scene` | apps: `Repeater` sobre `ListModel running` | 489 | `Loader` por app; `z` 2 (activa) / 1 |
| | barra de estado | 636 | |
| | `NetworkPanel` | 686 | siempre, desliza por `openness` |
| | `ControlCenter` | 697 | `Loader` interno, se mantiene |
| | `TaskSwitcher`, `NoticeCenter`, `HomeSearch` | 698-712 | `Loader { active: panel === ... }` |
| | teclado | 713 | `Loader` |
| | barra de gesto inferior | 731 | |
| | `NowPlaying`, `MessageIsland` | 770-797 | |
| | `LockScreen` | 798 | siempre |
| | llamada, punto de grabación, atenuado | 806-849 | |
| | nota del sistema | 851 | |
| | alarma | 868 | |
| | arranque | 885 | `z: 100000` |

Estados globales: `current` (app activa, -1 = inicio), `panel` (`""`, `search`, `drawer`, `tasks`, `notices`), `cc` (0-1), `drag` (gesto inferior), `lockScreen.locked`, `idle` (0 activo, 1 atenuado, 2 dormido), `wifiOpen`.

Gestos: borde inferior (arrastrar = inicio, mantener = multitarea), barra superior (bajar = centro de control), 3 dedos hacia arriba (Mind Space), inicio (paginar, bajar = buscar, subir = cajón, pellizcar = editar, doble toque = dormir, mantener = editar), bloqueo (subir = desbloquear, mantener = editor).

## Superficies

Veredictos: **C** conservar, **R** reemplazar, **F** falta.

| Superficie | Archivo:línea | Animación actual | Duración / curva | V |
|---|---|---|---|---|
| Arranque | `BeyondWindow.qml:885` | logo con fade y respiración, fundido a negro | 7300 ms lineal + 700 InOutQuad | R |
| Bloqueo → inicio | `LockScreen.qml:39,126` | el reloj vuela al del inicio; la hoja sube con resorte | 1300 ms bezier; spring 3 / 0.34 | C (vuelo) + R (cascada) |
| Entrada de íconos | `HomeScreen.qml:195-219` | escala 1.7→1 escalonada desde fuera | 900 ms OutCubic | R |
| Abrir / cerrar app | `BeyondWindow.qml:504-603`, `LaunchSpring.qml` | resorte analítico icono↔ventana, inclinación 3D, esquinas | ~480 ms | C (base) + F (reacción de vecinos, rebote al caer) |
| Cerrar siguiendo gesto | `BeyondWindow.qml:731` | la ventana se encoge con el arrastre | 1:1 | C; F: seguir en X |
| Multitarea | `TaskSwitcher.qml` | aparece de golpe (`Loader`); tarjetas escalan | 220 ms | R |
| Cerrar tarjeta | `TaskSwitcher.qml:89-99` | sigue el dedo y desaparece de golpe | resorte | R (lanzamiento) |
| Cambio de app por gesto lateral | — | no existe | | F |
| Gesto atrás | `AppPage.qml:38` | no hay gesto | | F |
| Páginas de inicio | `HomeScreen.qml:392-519` | resorte, escala y opacidad leve | spring 4.3 | R (paralaje, indicador líquido) |
| Editar inicio | `HomeScreen.qml:580-616` | sin temblor; tarjeta sube | 200-280 ms | F |
| Carpetas | `HomeScreen.qml:766-808` | escala desde el ícono | spring 5 | R (ícono→panel) |
| Cajón / buscador | `HomeSearch.qml:22` | fade 230 ms; ícono a ícono; **cierre de golpe** (`Loader`) | 230 ms | R |
| Avisos (pantalla) | `NoticeCenter.qml` | **aparece y desaparece de golpe** | — | F |
| Aviso entrante | `BeyondWindow.qml:787` | cápsula baja | spring 5 | R (estirar y fusionar) |
| Nota del sistema | `BeyondWindow.qml:851` | cápsula crece | spring 4 | R |
| Centro de control | `ControlCenter.qml` | escalonado con escala 1.4→1 | 0-1 de `cc` | R (fusión líquida) |
| Interruptor | `PillSwitch.qml` | estira la perilla | 220 ms | C + R |
| Sliders | `ControlsSlider.qml` | escala al presionar | spring | R (elástico en extremos) |
| Botones / tarjetas | `GlassCard.qml:36-47` | escala 0.93 y squash | spring 6 | R (ripple y brillo) |
| Hojas | `GlassSheet.qml:42` | sube desde abajo | 420 OutBack / 300 | R (arrastre para cerrar, velocidad) |
| Entrada de página | `AppPage.qml:61-66` | fade + 22 px | 520 ms | R |
| Listas | `ElasticList.qml` | add/remove/displaced | 180-300 ms | C |
| Selector segmentado | `Segments.qml` | pastilla con resorte | | R (estirado líquido) |
| Teclado | `TouchKeyboard.qml`, `BeyondWindow.qml:713` | **aparece de golpe**; burbuja de tecla sin animación | — | F |
| Volumen / brillo / batería / Wi-Fi | `BeyondWindow.qml:652-666` | estáticos | — | F |
| Tema / fondo | `Theme.configure`, `MountainPaper.qml` | **cambio de golpe** | — | F |
| Apagar / suspender / bloquear | `ControlCenter.qml:108-118`, `lockNow` | sin secuencia | — | F |
| PIN | `PinPad.qml` | cascada de teclas, temblor de error | | C |
| Editor de bloqueo | `LockGallery.qml`, `LockPicker.qml` | entradas con desplazamiento | 340-420 ms | C |
| Programas Linux | `shell.qml`, `BeyondWindow.qml:489` | mismo delegado sin ícono (crece desde el centro) | resorte | R (gelatina / genio) |
| Red Wi-Fi | `BeyondWindow.qml:692` | desliza lateral | 310 OutCubic | R |

## Cambios de golpe

- Cualquier `panel` (`tasks`, `notices`, `drawer`, `search`): el `Loader` destruye el contenido al cerrar, sin salida.
- Teclado (`BeyondWindow.qml:713`): `visible` sigue a `input`.
- Pestañas internas con `visible: tab === N` (Ajustes, Reloj, Mind, Spotify, Estudio, Escáner, Calculadora).
- Fondo y tema.
- Cambio de foto en Galería (`Gallery.qml:167`, `source` cambia).
- Apertura de chat/hojas `full`: animadas; filtros de WhatsApp: reinicio del modelo.
- Cierre de tarjeta en multitarea: `running.remove` sin transición (no hay `remove` en `TaskSwitcher`).

## Causas de que una animación no se vea

1. **Loader que destruye antes de salir**: `BeyondWindow.qml:698-712` (paneles), `TaskSwitcher`, `NoticeCenter`, `HomeSearch`.
2. **`visible` que corta**: `BeyondWindow.qml:773` (`NowPlaying`), `:794` (`MessageIsland` desaparece al abrir un panel).
3. **`Behavior` contra asignación**: `GlassCard.scale` tiene `Behavior` y además consumidores asignan `scale` (p. ej. `ControlCenter.qml:88` anima `scale` de un botón con `Behavior`).
4. **Bindings rotos**: `SequentialAnimation` sobre `toggle.scale` en `ControlCenter.qml:92` sustituye el binding `pressed ? .93 : 1`.
5. **Modelos que se reinician**: `whatsapp_service.Rows.replace` usa `beginResetModel` (solo en cambios grandes). `ControlCenter`, `NoticeCenter` (`model: center.entries`, array JS) y `TaskList` (`Theme.shell.agenda.filter`) reconstruyen todos los delegados en cada cambio, así que `add`/`remove` no se ven.
6. **Trabajo pesado en el hilo de interfaz**: `boot.warmNext` compila apps de forma asíncrona (bien). El resto de Python usa `QThreadPool` (`threads.py`). `Canvas` de la ruta en `Maps.qml` pinta en el hilo de GUI.
7. **Copias viejas**: la imagen Docker `beyondos-web` presente en este equipo era anterior al código (no tenía el usuario `beyondos`); hay que reconstruirla. `mac.sh` reutiliza un entorno en `~/Library/Caches/BeyondOS`; `BeyondOS.command` borra cachés QML. `install.sh` copia `*.qml *.py` y `apps BeyondUI assets`, pero **no copia `*.frag`/`*.vert` de `tools`**: `bake.sh` compila desde la carpeta del repo hacia `/opt/beyondos`, así que un shader nuevo debe agregarse a `bake.sh`.
