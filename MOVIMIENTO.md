# Apertura, cierre y bordes de desplazamiento

## Qué aportan las referencias

Apple describe en [Designing Fluid Interfaces](https://developer.apple.com/videos/play/wwdc2018/803/) cómo la app sale de su icono y cómo el gesto de inicio la devuelve a su posición. El destino importa tanto como la curva. En BeyondOS, la pantalla de inicio calcula el centro y el lado del icono visible al abrir. Antes de volver al inicio vuelve a consultar la cuadrícula por si cambió el tamaño de los iconos o la posición del dock.

[Animate with springs](https://developer.apple.com/videos/play/wwdc2023/10158/) explica la continuidad de la posición y la velocidad al soltar un gesto o invertir una animación en curso. Esto evita la pausa perceptible que produce iniciar otra curva de aceleración desde reposo. Para la generación de iOS 27, [Modernize your UIKit app](https://developer.apple.com/videos/play/wwdc2026/278/) describe cambios en la retirada de las barras y la apariencia de los bordes de desplazamiento. [Apple también documenta los ajustes de movimiento de iOS 27](https://support.apple.com/en-mide/guide/iphone/iph0b691d3ed/27/ios/27).

En [ColorOS 17: Flow Everywhere](https://www.oppo.com/en/newsroom/stories/oppo-color-os-17-smooth/), OPPO distingue la continuidad de las transformaciones de la respuesta a cada gesto. [La presentación de ColorOS 17](https://www.oppo.com/in/coloros17/) muestra la influencia de la dirección y la presión. BeyondOS utiliza distancia, dirección y velocidad medidas por Qt. Funciona con ratón y con pantalla táctil sin exigir un sensor de presión.

Las fuentes consultadas no publican las constantes de los lanzadores de iOS 27 ni de ColorOS 17. Los parámetros y tiempos siguientes son decisiones de diseño para BeyondOS.

## Cómo se mueve BeyondOS

El valor de recorrido de `BeyondUI/LaunchSpring.qml` vale 0 sobre el icono y 1 con la app abierta. El reloj de animaciones de Qt proporciona el tiempo transcurrido. El cálculo de cada muestra usa una solución analítica que conserva la velocidad al cambiar de destino.

| Fase | Respuesta |
| --- | --- |
| Apertura desde reposo | El ancho se expande un poco antes que el alto. El primer máximo llega cerca de 280 ms con un exceso de recorrido de 1,6 %. El movimiento termina a los 480 ms. |
| Arrastre desde la barra inferior | La tarjeta sigue el dedo hacia arriba. La posición horizontal se conserva hasta soltar. |
| Cancelación | Un arrastre corto y lento vuelve a la app. Una pausa antes de soltar elimina el impulso residual. |
| Cierre | Se conserva el umbral de 90 px. Un gesto ascendente de más de 35 px y más de 720 px/s también vuelve al inicio. El cierre desde reposo dura unos 438 ms. El impulso reduce la duración. |
| Interrupción | Una nueva apertura durante el cierre conserva el recorrido y la velocidad. El icono conserva sus proporciones durante el cambio de escala de la ventana y se comprime al final. |

Las duraciones incluyen el asentamiento final. La carga en frío de cada aplicación depende de su propio componente QML. La animación de cierre vuelve al inicio y deja la aplicación en segundo plano. Para terminarla, usa **Ajustes → Aplicaciones**.

## Lectura durante el desplazamiento

El título reserva el ancho de los botones y puede ocupar dos líneas. Solo se difumina el contenido que pasa junto a una barra. Cada borde usa una franja de hasta 25 px y una textura de un tercio del ancho y del alto de esa franja. El texto de la cabecera, los botones y las pestañas se dibujan por separado. Al alcanzar el principio o el final se retira el efecto del extremo correspondiente.

## Comprobación

Las pruebas de `tests/test_launch.py` muestrean el componente QML a tiempos conocidos. Comprueban el límite de rebote, la diferencia entre soltar despacio y rápido, la cancelación y la continuidad al invertir el movimiento. El rendimiento del sistema se puede medir por separado con `bash mac.sh --profile`. Para reproducir la prueba manual, abre Ajustes desde el dock, arrastra poco y suelta. A continuación desliza más de 90 px y, durante el cierre, vuelve a tocar el mismo icono. El dock y la cuadrícula deben conservar su sitio.
