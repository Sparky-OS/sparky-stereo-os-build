# Cómo capturar una escena para Spirula Studio

**Versión corta:** fotografíe un sujeto inmóvil con luz uniforme desde ángulos que se solapen, cree un conjunto de datos en Spirula Studio, ajuste la cantidad de splats y el detalle de color a su sujeto y tarjeta gráfica, y deje marcada la opción **Ver > Activar 3D** en una pantalla 3D.

Spirula Studio convierte fotos o vídeo en un splat gaussiano 3D, formado por miles de diminutas elipses suaves y coloreadas («splats») que se funden desde cualquier ángulo.
La luz estable, el enfoque nítido y el movimiento pausado importan más que un equipo caro.
Para practicar primero, abra **Archivo > Abrir un ejemplo... > Preparar el entrenamiento con 16 imágenes**.

## Qué necesita

Use un teléfono o una cámara que permita bloquear la exposición y el enfoque, un sujeto inmóvil y Spirula Studio en un equipo con una tarjeta gráfica compatible.
Spirula Studio se encarga de la extracción, el alineamiento de cámaras, el enmascaramiento y el entrenamiento, de modo que no necesita ninguna otra herramienta.
Empiece con un único objeto con textura, como una maceta o un banco de parque, antes de intentar capturar una habitación entera.

## Luz, objetivo y obturador

Fotografíe con luz suave y uniforme, como bajo un cielo nublado o con iluminación interior difusa.
El sol directo proyecta sombras cambiantes y reflejos intensos que acaban convertidos en velos nubosos.
Bloquee manualmente el balance de blancos, el ISO y la exposición siempre que sea posible para que el color y el brillo se mantengan constantes.

Use una velocidad de obturación rápida para que los fotogramas salgan nítidos, porque el desenfoque de movimiento convierte los bordes en neblina.
Evite objetivos gran angular por debajo de unos 35 mm equivalentes en cámaras convencionales, ya que la fuerte distorsión en los bordes dificulta el alineamiento.
En un teléfono, manténgase en la cámara principal sin usar zoom y aléjese un poco (o cierre el diafragma) para que todo el sujeto permanezca enfocado.

## Recorrido por la escena y cobertura

Rodee el sujeto en anillos que se solapen a la altura de los ojos, más arriba y más abajo.
Desplácese de lado en lugar de girar sobre el mismo sitio, creando paralaje (los objetos cercanos se desplazan más que los lejanos) para que Spirula Studio pueda medir la profundidad.
Asegúrese de que cada superficie se solape entre tomas vecinas, manteniendo fuera del encuadre su propia sombra, a los transeúntes y las plantas que se balancean.
Camine alrededor de los objetos sobre una mesa en vez de hacerlos girar frente a una habitación fija; si usa una plataforma giratoria, enmascare el fondo antes de entrenar.

## Objetos mate frente a objetos brillantes

Las superficies mate y con textura (piedra, ladrillo, corteza, tela, madera) se alinean con facilidad porque su color permanece constante desde cualquier ángulo.
El plástico brillante, el metal pulido, el vidrio, los espejos y las paredes lisas cambian de aspecto al moverse y ofrecen menos puntos para el alineamiento.
Cubra a fondo la estructura mate cercana alrededor de las zonas brillantes para fijar bien las cámaras; además, los sujetos brillantes necesitan menos splats al entrenar.

## Cuántas imágenes, y vídeo frente a fotos

Las fotografías fijas ofrecen bordes más nítidos que el vídeo, especialmente en ráfagas limpias con una velocidad de obturación rápida.
No hay un número fijo correcto: lo que importa es que cada superficie aparezca en varias tomas contiguas.
Para un solo objeto, más de unas 1500 fotografías no aportan nada, porque las tomas casi repetidas ralentizan el alineamiento y llenan la memoria de vídeo sin añadir nuevos ángulos; descarte las fotos sobrantes de las ráfagas antes de importarlas.

El vídeo funciona cuando dispone de poco tiempo, siempre que se mueva despacio y con una velocidad de obturación rápida.
Spirula Studio puede elegir automáticamente el fotograma más nítido de cada ventana corta de vídeo.

## Llevar las imágenes a Spirula Studio

1. Abra Spirula Studio y haga clic en **Crear un conjunto de datos a partir de fotos o vídeo…** (o en **Archivo > Nuevo conjunto de datos…**).
2. Haga clic en **Añadir fotos…** para una carpeta de fotos, o en **Añadir un vídeo…** para clips de vídeo.
3. En vídeo, recorte los extremos movidos en la vista previa con **Reproducir**, **Pausa**, **Empezar aquí** (`I`), **Terminar aquí** (`O`) y **Vídeo completo**, y ajuste la frecuencia junto a cada clip (predeterminado `2` fotogramas por segundo, mostrado como `2 fps`; valores más bajos conservan menos fotogramas).
4. Para fotos fijas, compruebe **Fotos hacia el conjunto de datos** (predeterminado **Copiar, recodificadas como JPEG**); elija **Copiarlas** o **Dejarlas donde están** para evitar la recodificación.
5. Elija una carpeta de salida aparte para el conjunto de datos con **Examinar…**.
6. En **Ajustes**, deje **Calidad** en **Alta (recomendada)**, **Cámara / objetivo** en **OpenCV**, **Cámara compartida** en **Una cámara por carpeta** y **Emparejamiento de imágenes** en **Automático** para una captura con un solo objetivo.
7. Marque **Omitir fotogramas borrosos** (predeterminado **Umbral de desenfoque** `8` píxeles, mostrado como `8 px`) si las tomas se ven blandas, y opcionalmente suba **Omitir fotogramas parecidos** por encima de `0` para descartar casi duplicados.
8. En vídeo, puede marcar opcionalmente **Adaptar la tasa al movimiento** para que los giros conserven más fotogramas que las pausas; **Ventana de nitidez** (predeterminado `3`; solo aparece tras abrir la sección **Avanzado**) selecciona el fotograma más nítido de cada grupo.
9. Haga clic en **Crear el conjunto de datos** y espere a que termine la reconstrucción.
10. Revise **Fotogramas**, **Nitidez** (solo en vídeo), **Puntos**, **Mapa de emparejado** y **Modelo** para comprobar que la trayectoria de la cámara sea fluida y haga clic en **Abrir en el entrenador**.

## Entrenar la escena

Compruebe el número de cámaras y puntos iniciales en la parte superior de la barra lateral del entrenador (el resumen de **Cámaras** y **puntos**).
En **Ajuste**, **Uso general (3dgs)** sirve para la mayoría de las escenas; para un objeto centrado, **Objeto centrado (centered-object)** baja **Splats máximos** a `200000` y activa el enmascaramiento del fondo cuando existen máscaras.

En **Opciones básicas**, verifique la **Carpeta de salida** (predeterminado: la carpeta `outputs` del conjunto de datos) y, si lo desea, escriba un **Nombre de la ejecución** (si lo deja vacío, la ejecución toma el nombre del conjunto de datos y la hora).
Deje **Pasos de entrenamiento** en `30000`, **Primitiva** en `3dgs`, **Corrección de color con rejilla bilateral** y **Corrección de color PPISP** marcadas (suavizan pequeñas variaciones de exposición y color), y **Corrección de calibración** en `básica (basic)`.

Tres ajustes equilibran el nivel de detalle frente a la memoria de vídeo:

- **Splats máximos** (predeterminado `1000000`): limita el total de splats.
  Para sujetos brillantes (vidrio, cromo, pintura barnizada), introduzca un límite menor cercano a su recuento inicial de puntos (por ejemplo, de `100000` a `250000`) para que menos splats, pero más grandes, mantengan los reflejos suaves en lugar de moteados.
  Para escenas mate muy detalladas (follaje, ladrillo, piedra), mantenga `1000000` o más si la memoria lo permite.
- **Detalle de color (SH)** (predeterminado `3`, rango de `0` a `4`): fija el grado de armónicos esféricos, que controla cómo cambian el color y el brillo según el ángulo de visión.
  Mantenga `3` para reflejos, baje hacia `0` en escenas mate para reducir memoria de vídeo y tamaño de archivo, y evite `4` porque muchos visores no lo admiten.
- **Memoria de vídeo y resolución**: vigile **Riesgo de falta de memoria: bajo**, **Riesgo de falta de memoria: medio** o **Riesgo de falta de memoria: alto** en la barra de memoria, y pase el cursor por encima para ver **Mayores ahorros en el pico**.
  Cuando el riesgo sea medio o alto, baje **Resolución de imagen** de **original** a `1/2`, limite **Lado máximo de imagen** (predeterminado `0`, sin límite), o reduzca **Splats máximos** y **Detalle de color (SH)**.

Haga clic en **Iniciar el entrenamiento**.
Al terminar el entrenamiento, Spirula Studio guarda `<run>.ply` y `<run>.tar` automáticamente en una carpeta con el nombre de la ejecución dentro de **Carpeta de salida**, sin ningún paso de exportación.

## Leer el resultado y corregir geometría deficiente

Gire la **Vista 3D** mientras corre el entrenamiento, usando **en vivo** para ver las actualizaciones y **cámaras** para las posiciones de cámara (ambas marcadas de forma predeterminada) y **Restablecer la vista** para volver a centrar; si la vista queda vacía al terminar el entrenamiento, cambie **centro** a `mediana de la nube de puntos` y pulse de nuevo **Restablecer la vista**.
En **Métricas**, el gráfico muestra **PSNR** de forma predeterminada (clic derecho para **SSIM**, **Pérdida** o **Pérdida (log)**), y el resumen inferior imprime siempre el recuento de splats, PSNR, SSIM y pérdida.
Unos valores más altos de PSNR y SSIM indican mayor fidelidad a sus fotos, aunque puntuaciones altas desde las posiciones de cámara aún pueden ocultar velos sueltos («restos flotantes») visibles fuera de la trayectoria.

Cambie a **Imágenes** para comparar **Foto** frente a **Render** con **Imágenes separadas** o **Mezcla**, con **Mapa de error** marcado para que **Error de detalle** señale las diferencias.
Si las superficies se ven huecas, dobladas o con ruido:

- Suba **Supresión de restos flotantes** (predeterminado `desactivado (off)`) a `suave (mild)` o `moderada (moderate)`; reserve `fuerte (strong)` para el ruido persistente, ya que puede suavizar los detalles finos.
- En la pantalla del conjunto de datos, marque **Estimar profundidad y normales** para generar **Mapas de normales** (orientación de superficie) y opcionalmente **Mapas de profundidad** (distancia de superficie) con **Modelo de geometría** **MoGe-2 medio** (**Obtener el modelo de geometría** una vez), haga clic en **Actualizar el conjunto de datos** y vuelva a entrenar con **Usar los mapas de normales del conjunto de datos** (y opcionalmente **Usar los mapas de profundidad del conjunto de datos**) marcado.
- Abra **Editar la reconstrucción** en la pantalla del conjunto de datos si algunas cámaras sueltas se desviaron de la trayectoria.

## Verlo en 3D

Abra **Ver** y compruebe que **Activar 3D** esté marcado para ver la escena, o cualquier `.ply` abierto mediante **Archivo > Abrir un archivo de splats…**, en 3D estereoscópico.
Spirula Studio envía ambos ojos en lado a lado completo al escritorio, de modo que funciona en televisores y proyectores 3D, cascos de realidad virtual, pantallas 3D sin gafas, cualquier monitor con gafas rojo-cian y un monitor 2D común sin ningún cambio.
Con la opción marcada, aparece **Ancho de renderizado por ojo** (predeterminado `1024` píxeles) bajo **Ver**; abra **Ver > Configuración de pantalla** para elegir el formato de su pantalla 3D, el orden de los ojos y los límites de profundidad.

## Ir más allá

- **Grabaciones en 360 grados:** elija **Cámara 360 (360-camera)** en **Ajuste** en ambas pantallas, seleccione **Vistas en perspectiva** o **Panorama equirectangular** en **Desplegar en (vídeo 360)** y enmascare a quien opera la cámara.
- **Enmascarar objetos en movimiento o plataformas giratorias:** marque **Quitar objetos en movimiento o no deseados** (con **Ocultar también a la reconstrucción las zonas enmascaradas** marcado), haga clic en **Obtener el modelo**, pruebe el resultado con **Probar la máscara…**, corrija fallos en **Corregir máscaras** (**Pluma** y **Propagar**) y elija **Ignorar los elementos molestos** o **Recortar el fondo** en **Modo de máscara**.
- **Puntos iniciales más densos:** marque **Activar reconstrucción densa** (**Obtener el modelo de emparejamiento denso** primero) y después elija **Nube densa** en **Puntos iniciales**.
- **Pausar y reanudar:** use **Pausar** para inspeccionar, o **Detener** y luego **Detener y guardar** para retomar más tarde desde **Archivo > Reanudar entrenamiento…**.

## Créditos

- Método de captura y entrenamiento adaptado con nuestras propias palabras del vídeo de Andrey Lebrov: [Train Gaussian Splats LIKE A BOSS](https://www.youtube.com/watch?v=QW8ec3qquHA).
- Pasos propios de Spirula Studio verificados con el tutorial en tres partes de Olli Huttunen: [Parte 1](https://www.youtube.com/watch?v=VeHQKk8t67o), [Parte 2](https://www.youtube.com/watch?v=iUB1Fcrrpeg), [Parte 3](https://www.youtube.com/watch?v=YavvhW2p7cI).
- Spirula Studio es obra de Harry Chen (`harry7557558`), publicado bajo la GNU General Public License v3.0 (GPL-3.0).
