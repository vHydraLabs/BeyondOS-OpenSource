# Investigación de movimiento

Los números sin fuente están marcados **(est.)**: son decisiones de diseño propias. Ningún sistema publica sus constantes exactas de lanzador. Todo se implementa desde cero; no se copió código ni recursos.

## Fuentes consultadas

- [Apple, WWDC23 «Animate with springs»](https://developer.apple.com/videos/play/wwdc2023/10158/): un resorte se define con duración y rebote; masa 1, rigidez = (2π/duración)². Conserva la velocidad al cambiar de destino.
- [Apple, WWDC18 «Designing Fluid Interfaces»](https://developer.apple.com/videos/play/wwdc2018/803/): la app nace de su ícono y el gesto la devuelve a él.
- [Android, diseño del gesto atrás predictivo](https://developer.android.com/design/ui/mobile/guides/patterns/predictive-back): salida 100 %→90 %, entrada 110 %→100 %, la salida se desvanece al 35 % del avance.
- [OPPO, ColorOS 17 «Flow Everywhere»](https://www.oppo.com/en/newsroom/stories/oppo-color-os-17-smooth/) y [ColorOS 15](https://www.oppo.com/en/newsroom/stories/oppo-coloros-15-launch-smooth/): animaciones paralelas e interrumpibles.
- [Samsung One UI, motion](https://developer.samsung.com/one-ui/motion/basic.html): las transiciones respetan la estructura espacial.
- Ventanas gelatinosas de Compiz ([plugin original](https://bazaar.launchpad.net/~compiz-team/compiz/0.9.10/revision/2278/legacy/wobbly.cpp), GPL, **no se copió**): malla de puntos unidos por resortes con fricción.

## Efectos

| Efecto | Sistema | Qué hace / por qué se recuerda | Parámetros | En QML | Dónde |
|---|---|---|---|---|---|
| App desde el ícono | iOS | Continuidad espacial total | 480 ms, rebote ~1.6 % (ya existía) | `LaunchSpring` | apps |
| Vecinos que reaccionan | HyperOS, OriginOS | Al abrir o caer una app, los íconos cercanos se apartan y vuelven | 14-26 px de empuje, caída con distancia (est.) | pulso radial desde `Motion` hacia cada ícono | inicio |
| Resorte interrumpible | iOS, ColorOS | Se puede agarrar a mitad de camino | forma cerrada subamortiguada | `LaunchSpring` | apps, hojas |
| Tarjeta lanzada | webOS, iOS | Se descarta con la inercia del dedo | umbral 90 px o 700 px/s (est.) | velocidad de `DragHandler` | multitarea, avisos |
| Atrás predictivo | Android | Se ve el destino antes de soltar | 100→90 %, esquinas 32 px | gesto de borde sobre la app | apps |
| Cascada de desbloqueo | OxygenOS, MIUI | Íconos caen en oleada con resorte | 18 ms entre íconos (est.), 900 ms | escalonado | inicio |
| Cápsula que se estira | Dynamic Island | Nace, se alarga, se funde | resorte 0.5 s, rebote 0.25 (est.) | shader de formas fusionadas | avisos, nota |
| Cristal que responde | Liquid Glass | Brillo que sigue al toque y onda al presionar | onda 420 ms (est.) | uniformes en `glass.frag` | todo lo presionable |
| Ripple de superficie | Material | Confirma dónde se tocó | 320-450 ms (est.) | capa circular recortada | botones, filas |
| Revelado circular | Material / Telegram | El tema nuevo crece desde el dedo | 650 ms (est.) | captura vieja + máscara en shader | tema, fondo |
| Genio | macOS | La ventana se deforma hacia su ícono | 450 ms (est.) | `ShaderEffect` + `GridMesh` | programas Linux |
| Gelatina | Compiz | Los bordes se retrasan respecto del centro | resorte amortiguado (est.) | vértices desplazados | programas Linux |
| Temblor al editar | iOS | Los íconos «sueltos» | ±1.8°, 130 ms, fases distintas (est.) | rotación por índice | inicio |
| Indicador líquido | Varios | El punto activo se estira entre posiciones | dos resortes a distinta velocidad | ya existe en `FloatingTabs` | paginador, segmentos |
| Turnstile | Windows Phone | La página gira sobre un borde | 90°→0°, 300 ms (est.) | `Rotation` en eje Y | estilo alternativo |
| Matriz de puntos | Nothing OS | Transiciones de puntos | celdas 12 px (est.) | shader | estilo alternativo |
| Foco que late y fondos vivos | PlayStation, Switch | El foco respira | (est.) | animación cíclica | estilo alternativo |

## Límite honesto

Las familias «alternativas» se aplican como variaciones del mismo motor (resortes, curvas, origen y un efecto distintivo). No reproducen el sistema original completo.
