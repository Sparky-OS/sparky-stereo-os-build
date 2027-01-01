# Cómo capturar una escena para Spirula Studio

**Versión corta:** fotografíe un sujeto inmóvil con luz uniforme desde ángulos que se solapen, cree un conjunto de datos en Spirula Studio, ajuste la cantidad de splats y el detalle de color a su sujeto y tarjeta gráfica, y deje marcada la opción **Ver > Activar 3D** en una pantalla 3D.

Spirula Studio convierte fotos o vídeo en un splat gaussiano 3D, formado por miles de diminutas elipses suaves y coloreadas («splats») que se funden desde cualquier ángulo.
La luz estable, el enfoque nítido y el movimiento pausado importan más que un equipo caro.
Para probar el flujo de trabajo antes de fotografiar su propia escena, abra **Archivo > Abrir un ejemplo... > Preparar el entrenamiento con 16 imágenes**.

![Seis tarjetas numeradas unidas por flechas: cámaras rodeando un sujeto, fotos y vídeo entrando en una carpeta, puntos dispersos y cámaras, elipses de splats con barra de progreso, tres paneles de comparación con lupa y pantalla 3D lado a lado.](graphics/01-workflow-six-steps.svg)
*1: rodee el sujeto; 2: añada fotos o vídeo a un conjunto de datos; 3: reconstruya y revise la trayectoria de las cámaras; 4: entrene los splats; 5: compare foto, render y error; 6: véalo en 3D con Ver > Activar 3D. Spirula Studio ejecuta los pasos 2 a 6 en un solo programa.*

## Qué necesita

Use un teléfono o una cámara que permita bloquear la exposición y el enfoque, un sujeto inmóvil y Spirula Studio en un equipo con una tarjeta gráfica compatible.
Spirula Studio se encarga de la extracción de fotogramas, el alineamiento de cámaras, el enmascaramiento y el entrenamiento, de modo que no necesita ninguna otra herramienta.
Empiece con un único objeto con textura, como una maceta o un banco de parque, antes de intentar capturar una habitación entera.

## Luz, objetivo y obturador

Fotografíe con luz suave y uniforme, como bajo un cielo nublado o con iluminación interior difusa.
El sol directo proyecta sombras cambiantes y reflejos intensos que acaban convertidos en velos nubosos.
Bloquee manualmente el balance de blancos, el ISO y la exposición siempre que sea posible para que el color y el brillo se mantengan constantes.

![Tres paneles de iluminación: el 1 (borde continuo, verificación) muestra luz difusa uniforme sobre una maceta; el 2 (discontinuo, aspa) muestra sol directo con reflejo intenso y sombra rayada; el 3 muestra la sombra del fotógrafo sobre la maceta.](graphics/02-lighting-even-vs-hard.svg)
*1: luz suave y uniforme de cielo nublado o interior difuso mantiene estables los colores; 2: sol directo o una sola lámpara dura crea sombras marcadas y reflejos intensos; 3: la luz a su espalda proyecta su propia sombra sobre el sujeto al caminar. Fotografíe con luz suave y uniforme y mantenga su sombra fuera del encuadre.*

Use una velocidad de obturación rápida para que los fotogramas salgan nítidos, porque el desenfoque de movimiento convierte los bordes en neblina.
Evite objetivos gran angular por debajo de unos 35 mm equivalentes en cámaras convencionales, ya que la fuerte distorsión en los bordes dificulta el alineamiento de cámaras.
En un teléfono, manténgase en la cámara principal sin usar zoom (evite el objetivo ultra gran angular); aléjese un poco, o cierre el diafragma en una cámara, para que todo el sujeto permanezca enfocado.

![Dos paneles de comparación: a la izquierda (borde continuo, verificación), pulso breve del obturador (1) con maceta nítida y puntos claros en esquinas (2); a la derecha (discontinuo, aspa), exposición larga en movimiento (3) con bordes borrosos (4).](graphics/03-shutter-sharp-vs-blur.svg)
*1: exposición breve con obturador rápido; 2: bordes nítidos que conservan claros los puntos de alineamiento; 3: exposición larga con obturador lento en movimiento; 4: bordes borrosos que se vuelven neblina. Use una velocidad de obturación rápida para que cada fotograma salga nítido.*

## Recorrido por la escena y cobertura

Rodee el sujeto en anillos que se solapen a la altura de los ojos, más arriba y más abajo.

![Dos vistas alrededor de un sujeto: a la izquierda, vista superior de una maceta en el centro (1) dentro de un anillo de ocho cámaras apuntando hacia dentro (2); a la derecha, vista lateral con tres anillos arriba (3), a altura de ojos (4) y abajo (5).](graphics/04-orbit-three-rings.svg)
*1: sujeto inmóvil en el centro; 2: vuelta completa vista desde arriba con cada toma apuntando hacia dentro; 3: anillo superior inclinado hacia abajo; 4: anillo a la altura de los ojos; 5: anillo inferior inclinado hacia arriba. Rodee por completo el sujeto en anillos que se solapen a tres alturas.*

Desplácese de lado en lugar de girar sobre el mismo sitio, creando paralaje (los objetos cercanos se desplazan más que los lejanos) para que Spirula Studio pueda medir la profundidad.
Asegúrese de que cada superficie se solape entre tomas vecinas, manteniendo fuera del encuadre su propia sombra, a los transeúntes y las plantas que se balancean.
Camine alrededor de los objetos sobre una mesa en vez de hacerlos girar frente a una habitación fija, porque un fondo fijo confunde el alineamiento de cámaras; si usa una plataforma giratoria, enmascare el fondo antes de entrenar.

![Tres paneles de geometría: el 1 (continuo, verificación) muestra dos cámaras desplazadas lateralmente con rayos cruzándose en el objeto; el 2 (discontinuo, aspa) muestra una cámara girando en el sitio; el 3 muestra dos encuadres (3 y 4) con solapamiento rayado (5).](graphics/05-parallax-and-overlap.svg)
*1: desplazarse de lado mueve el sujeto respecto al fondo (paralaje) para medir la profundidad; 2: girar sobre el mismo sitio no genera paralaje; 3: encuadre de la primera toma; 4: encuadre de la toma vecina; 5: solapamiento común sobre la misma superficie. Desplácese de lado en vez de girar en el sitio y solape cada superficie entre tomas contiguas.*

## Objetos mate frente a objetos brillantes

Las superficies mate y con textura (piedra, ladrillo, corteza, tela, madera) se alinean con facilidad porque su color permanece constante desde cualquier ángulo.
El plástico brillante, el metal pulido, el vidrio, los espejos y las paredes lisas cambian de aspecto al moverse y ofrecen menos puntos para el alineamiento.
Cubra a fondo la estructura mate cercana alrededor de las zonas brillantes para fijar bien las cámaras; además, los sujetos brillantes necesitan menos splats al entrenar.

![Tres paneles de superficies: el 1 (verificación) muestra un bloque mate dispersando luz por igual a dos cámaras; el 2 (discontinuo, aspa) muestra un bloque brillante reflejando un haz a una cámara; el 3 (verificación) muestra puntos en la base mate (3) en torno a un objeto brillante (4).](graphics/06-matte-vs-shiny.svg)
*1: las superficies mate con textura se ven constantes desde cualquier ángulo y se alinean fácilmente; 2: las superficies brillantes o transparentes cambian al moverse y dan menos puntos; 3: estructura mate cercana cubierta a fondo para fijar las cámaras; 4: sujeto brillante rodeado por ella. Cubra siempre bien la estructura mate alrededor de las zonas brillantes.*

## Cuántas imágenes, y vídeo frente a fotos

Las fotografías fijas ofrecen bordes más nítidos que el vídeo, especialmente en ráfagas limpias con una velocidad de obturación rápida.
No hay un número fijo correcto: lo que importa es que cada superficie aparezca en varias tomas contiguas.
No necesita cientos de tomas para empezar, y para un solo objeto más de unas 1500 fotografías no aportan nada, porque las tomas casi repetidas ralentizan el alineamiento y llenan la memoria de vídeo sin añadir nuevos ángulos; descarte las fotos sobrantes de las ráfagas antes de importarlas.

El vídeo funciona cuando dispone de poco tiempo, siempre que se mueva despacio y con una velocidad de obturación rápida.
Spirula Studio puede elegir automáticamente el fotograma más nítido de cada ventana corta de vídeo.

![Dos pistas: arriba cinco fotos nítidas espaciadas (1) junto a un recuadro discontinuo con aspa con seis fotos de ráfaga apiladas (2); abajo vídeo en tres ventanas de tres fotogramas (3), tachando los borrosos y conservando el más nítido por ventana (4).](graphics/07-photos-vs-video-frames.svg)
*1: las fotografías fijas ofrecen bordes nítidos desde ángulos espaciados; 2: las ráfagas casi repetidas no añaden nuevos ángulos y conviene descartarlas antes de importar; 3: vídeo dividido en ventanas cortas omitiendo los fotogramas borrosos; 4: el fotograma más nítido elegido automáticamente en cada ventana. Prefiera fotos nítidas espaciadas, o muévase despacio con obturador rápido en vídeo.*

## Llevar las imágenes a Spirula Studio

![Ventana de inicio de Spirula Studio con los siete botones de comienzo a la izquierda y las pestañas de la lista Recientes a la derecha.](pictures/01-first-window.png)
*La primera ventana de Spirula Studio, con sus siete botones de comienzo, incluidos Abrir un ejemplo... (Open an example...) y Crear un conjunto de datos a partir de fotos o vídeo… (Create Dataset from Photos or Video...); el botón Cómo capturar una escena para Spirula Studio (How to capture a scene for Spirula Studio) abre esta guía.*

1. Abra Spirula Studio y haga clic en **Crear un conjunto de datos a partir de fotos o vídeo…** (o en **Archivo > Nuevo conjunto de datos…**).
2. Haga clic en **Añadir fotos…** para una carpeta de fotos, o en **Añadir un vídeo…** para clips de vídeo.
3. En vídeo, recorte los extremos movidos en la vista previa con **Empezar aquí** (`I`), **Terminar aquí** (`O`) y **Vídeo completo**, y ajuste la frecuencia junto a cada clip (predeterminado `2` fotogramas por segundo, mostrado como `2 fps`; valores más bajos conservan menos fotogramas).
4. Para fotos fijas, compruebe **Fotos hacia el conjunto de datos** (predeterminado **Copiar, recodificadas como JPEG**); elija **Copiarlas** o **Dejarlas donde están** para evitar la recodificación.
5. Elija una carpeta de salida aparte y vacía para el conjunto de datos con **Examinar…**.
6. En **Ajustes**, deje **Calidad** en **Alta (recomendada)**, **Cámara / objetivo** en **OpenCV**, **Cámara compartida** en **Una cámara por carpeta** y **Emparejamiento de imágenes** en **Automático** para una captura con un solo objetivo.
7. Marque **Omitir fotogramas borrosos** (predeterminado **Umbral de desenfoque** `8` píxeles, mostrado como `8 px`) si las tomas se ven blandas, y opcionalmente suba **Omitir fotogramas parecidos** por encima de `0` para descartar casi duplicados.
8. En vídeo, puede marcar opcionalmente **Adaptar la tasa al movimiento** para que los giros conserven más fotogramas que las pausas; **Ventana de nitidez** (predeterminado `3`; solo aparece tras abrir la sección **Avanzado**) selecciona el fotograma más nítido de cada grupo.
9. Haga clic en **Crear el conjunto de datos** y espere a que termine la reconstrucción.
10. Revise **Fotogramas**, **Nitidez** (solo en vídeo), **Puntos**, **Mapa de emparejado** y **Modelo** para comprobar que la trayectoria de la cámara sea fluida y haga clic en **Abrir en el entrenador**.

![Pantalla Nuevo conjunto de datos con una carpeta de fotos y un clip de vídeo a la izquierda, la vista previa con sus tiradores de recorte a la derecha y Fotogramas conservados: unos 16 debajo.](pictures/02-new-dataset-photos-and-video.png)
*La pantalla Nuevo conjunto de datos con una carpeta de fotos y un vídeo añadidos, la vista previa con sus tiradores de recorte, la casilla de frecuencia 2 fps y la cuenta Fotogramas conservados: unos 16 (Frames kept: about 16).*

![Conjunto de datos terminado en la pestaña Modelo con 24 de 24 cámaras situadas en anillo alrededor de 12 606 puntos dispersos, con la vista alejada para mostrar el anillo entero, y Abrir en el entrenador abajo a la izquierda.](pictures/03-dataset-model-tab.png)
*Un conjunto de datos terminado en la pestaña Modelo, tras alejar la vista con la rueda del ratón para mostrar el anillo entero: las 24 cámaras situadas forman un anillo limpio alrededor de los puntos dispersos, listo para Abrir en el entrenador (Open in Trainer).*

## Entrenar la escena

Compruebe el número de cámaras y puntos iniciales en la parte superior de la barra lateral del entrenador (el resumen de **Cámaras** y **puntos**).
En **Ajuste**, **Uso general (3dgs)** sirve para la mayoría de las escenas; para un objeto centrado, **Objeto centrado (centered-object)** baja **Splats máximos** a `200000` y activa el enmascaramiento del fondo cuando existen máscaras.

En **Opciones básicas**, verifique la **Carpeta de salida** (predeterminado: la carpeta `outputs` del conjunto de datos) y, si lo desea, escriba un **Nombre de la ejecución** (si lo deja vacío, la ejecución toma el nombre del conjunto de datos y la hora).
Deje **Pasos de entrenamiento** en `30000`, **Primitiva** en `3dgs`, **Corrección de color con rejilla bilateral** y **Corrección de color PPISP** marcadas (suavizan pequeñas variaciones de exposición y color), y **Corrección de calibración** en `básica (basic)`.

![Pantalla del entrenador antes de entrenar con la nube de puntos dispersos y el anillo de cámaras a la derecha y Opciones básicas a la izquierda, incluidos Splats máximos, Detalle de color (SH) y Supresión de restos flotantes.](pictures/04-trainer-sidebar-before-training.png)
*La barra lateral del entrenador con sus valores predeterminados antes de entrenar: Splats máximos, Detalle de color (SH) y Supresión de restos flotantes (Floater suppression) están en Opciones básicas (Basic Options) junto a la vista previa dispersa.*

Tres ajustes equilibran el nivel de detalle frente a la memoria de vídeo:

- **Splats máximos** (predeterminado `1000000`): limita el total de splats.
  Para sujetos brillantes (vidrio, cromo, pintura barnizada), introduzca un límite menor cercano a su recuento inicial de puntos (por ejemplo, de `100000` a `250000`) para que menos splats, pero más grandes, mantengan los reflejos suaves en lugar de moteados.
  Para escenas mate muy detalladas (follaje, ladrillo, piedra), mantenga `1000000` o más si la memoria lo permite.
- **Detalle de color (SH)** (predeterminado `3`, rango de `0` a `4`): fija el grado de armónicos esféricos, que controla cómo cambian el color y el brillo según el ángulo de visión.
  Mantenga `3` para reflejos, baje hacia `0` en escenas mate para reducir memoria de vídeo y tamaño de archivo, y evite `4` porque muchos visores no lo admiten.
- **Memoria de vídeo y resolución**: vigile **Riesgo de falta de memoria: bajo**, **Riesgo de falta de memoria: medio** o **Riesgo de falta de memoria: alto** en la barra de memoria, y pase el cursor por encima para ver **Mayores ahorros en el pico**.
  Cuando el riesgo sea medio o alto, baje **Resolución de imagen** de **original** a `1/2`, limite **Lado máximo de imagen** (predeterminado `0`, sin límite), o reduzca **Splats máximos** y **Detalle de color (SH)**.

![Cuatro recuadros en dos columnas: a la izquierda, pocas elipses grandes suaves con verificación (1) sobre muchas pequeñas moteadas con aspa (2); a la derecha, tres cámaras viendo formas y colores distintos (3) sobre tres viendo el mismo círculo mate (4).](graphics/08-splats-and-sh-balance.svg)
*1: menos splats, pero más grandes, mantienen suaves los reflejos brillantes; 2: demasiados splats pequeños motean las superficies brillantes; 3: un Detalle de color (SH) más alto cambia el color y el brillo según el ángulo; 4: un Detalle de color (SH) más bajo mantiene un color mate constante y ahorra memoria de vídeo. Ajuste Splats máximos y Detalle de color (SH) a sujetos brillantes o mate.*

Haga clic en **Iniciar el entrenamiento**.
Al terminar el entrenamiento, Spirula Studio guarda `<run>.ply` (el modelo de splats terminado) y `<run>.tar` automáticamente en una carpeta con el nombre de la ejecución dentro de **Carpeta de salida**, sin ningún paso de exportación.

![Pantalla del entrenador tras el entrenamiento predeterminado de 30 000 pasos, con el pato en splats 3D en la vista y, debajo, la barra de memoria de vídeo en 0.41 / 1.12 / 12.00 GiB.](pictures/05-trainer-after-training-vram-bar.png)
*El entrenador tras el entrenamiento predeterminado de 30 000 pasos, mostrando el splat entrenado en Vista 3D y, debajo, la barra de memoria de vídeo (0.41 / 1.12 / 12.00 GiB). Durante el entrenamiento, el riesgo de falta de memoria aparece junto a la barra: la probabilidad de que el entrenamiento se quede sin memoria de vídeo.*

## Leer el resultado y corregir geometría deficiente

Gire la **Vista 3D** mientras corre el entrenamiento, usando **en vivo** para ver las actualizaciones y **cámaras** para las posiciones de cámara (ambas marcadas de forma predeterminada), y pulse **Restablecer la vista** para volver a centrar.
Si la vista queda vacía al terminar el entrenamiento, cambie **centro** a `mediana de la nube de puntos` y pulse de nuevo **Restablecer la vista**.
En **Métricas**, el gráfico muestra **PSNR** de forma predeterminada (clic derecho para **SSIM**, **Pérdida** o **Pérdida (log)**), y el resumen inferior imprime siempre el recuento de splats, PSNR, SSIM y pérdida.
Unos valores más altos de PSNR y SSIM indican mayor fidelidad a sus fotos, aunque puntuaciones altas desde las posiciones de cámara aún pueden ocultar velos sueltos («restos flotantes») visibles fuera de la trayectoria.

Cambie a **Imágenes** para comparar **Foto** frente a **Render** con **Imágenes separadas** o **Mezcla**, con **Mapa de error** marcado para que **Error de detalle** señale las diferencias.

![Dos zonas: a la izquierda, foto limpia (1), render con muesca y dos velos (2) y mapa de error oscuro resaltando esos fallos en ámbar rayado (3); a la derecha, vista superior del arco de cámaras (4) y giro lateral que revela restos flotantes rayados en el aire (5).](graphics/09-compare-and-floaters.svg)
*1: Foto; 2: Render con un fallo en el borde y velos sueltos; 3: Error de detalle resaltando cada diferencia; 4: trayectoria de las cámaras donde las puntuaciones aún pueden ser altas; 5: velos sueltos (restos flotantes) visibles al girar fuera de la trayectoria. Revise Imágenes con Mapa de error marcado y gire fuera del recorrido de las cámaras para detectar restos flotantes.*

![Vista Imágenes comparando tres paneles lado a lado para un fotograma de entrenamiento: Foto a la izquierda, Render en el centro y el mapa de calor Error de detalle a la derecha.](pictures/06-images-comparison.png)
*La vista Imágenes comparando Foto, Render y Error de detalle (Detail error) lado a lado para una foto de entrenamiento.*

Si las superficies se ven huecas, dobladas o con ruido:

- Suba **Supresión de restos flotantes** (predeterminado `desactivado (off)`) a `suave (mild)` o `moderada (moderate)`; reserve `fuerte (strong)` para el ruido persistente, ya que puede suavizar los detalles finos.
- En la pantalla del conjunto de datos, marque **Estimar profundidad y normales** para generar **Mapas de normales** (orientación de superficie) y opcionalmente **Mapas de profundidad** (distancia de superficie), con **MoGe-2 medio** en **Modelo de geometría**. La primera vez, haga clic en **Obtener el modelo de geometría**: el centro de aplicaciones se abre en la ficha de ese modelo, donde verá el tamaño y después la licencia antes de que se descargue nada. Instale allí el modelo y vuelva a Spirula Studio. Luego haga clic en **Actualizar el conjunto de datos** y vuelva a entrenar con **Usar los mapas de normales del conjunto de datos** (y opcionalmente **Usar los mapas de profundidad del conjunto de datos**) marcado.
- Abra **Editar la reconstrucción** en la pantalla del conjunto de datos si algunas cámaras sueltas se desviaron de la trayectoria.

## Verlo en 3D

Abra **Ver** y compruebe que **Activar 3D** esté marcado para ver la escena, o cualquier `.ply` abierto mediante **Archivo > Abrir un archivo de splats…**, en 3D estereoscópico.
Spirula Studio envía ambos ojos en lado a lado completo al escritorio, de modo que funciona en televisores y proyectores 3D, cascos de realidad virtual, pantallas 3D sin gafas, cualquier monitor con gafas rojo-cian y un monitor 2D común sin ningún cambio.

![Flujo estéreo de izquierda a derecha: un marco dividido en vista izquierda (1) y derecha (2) con la maceta desplazada ligeramente en sentidos opuestos, pasando por el bloque del escritorio (3) hacia una pantalla 3D que muestra una imagen con profundidad (4).](graphics/10-stereo-two-eyes-to-depth.svg)
*1: vista del ojo izquierdo; 2: vista del ojo derecho junto a ella en un cuadro lado a lado completo; 3: el escritorio adaptando el par al formato de su pantalla 3D; 4: una sola imagen con profundidad en pantalla. Deje marcado Ver > Activar 3D y ajuste formato, orden de los ojos y límites de profundidad en Ver > Configuración de pantalla.*

Con **Activar 3D** marcado, aparece **Ancho de renderizado por ojo** (predeterminado `1024` píxeles) bajo **Ver**; abra **Ver > Configuración de pantalla** para elegir el formato de su pantalla 3D, el orden de los ojos y los límites de profundidad.

![La escena entrenada en Spirula Studio con Ver > Activar 3D marcado, mostrada solo con la vista del ojo izquierdo. La imagen es un enlace a la imagen 3D, que contiene las vistas de los dos ojos.](pictures/07-result-in-3d.pns)
*La escena entrenada con Ver > Activar 3D marcado, mostrada aquí en una sola vista, la del ojo izquierdo. Haga clic en la imagen para abrir la imagen 3D con las dos vistas: un par lado a lado completo (PNG con el bloque sTER), en el que la escena tiene profundidad y los menús y paneles permanecen planos en el plano de la pantalla.*

## Ir más allá

- **Grabaciones en 360 grados:** elija **Cámara 360 (360-camera)** en **Ajuste** en ambas pantallas. Quien sostiene la cámara sale en todas las imágenes de 360 grados, así que enmascare siempre a esa persona: en la pantalla del conjunto de datos este ajuste ya marca **Quitar objetos en movimiento o no deseados** e incluye las personas en **Qué quitar**; el punto siguiente explica cómo obtener los modelos necesarios. Solo para un archivo `.360` de una GoPro, seleccione además **Vistas en perspectiva** o **Panorama equirectangular** en **Desplegar en (vídeo 360)**.
- **Enmascarar objetos en movimiento o plataformas giratorias:** marque **Quitar objetos en movimiento o no deseados** (con **Ocultar también a la reconstrucción las zonas enmascaradas** marcado). Hacen falta dos modelos. La primera vez, haga clic en **Obtener el modelo**: el centro de aplicaciones se abre en la ficha del modelo de enmascaramiento. Instálelo allí, vuelva y haga clic de nuevo en **Obtener el modelo**: la segunda ficha es la del modelo que encuentra las cosas por su nombre. En ambas verá el tamaño y después la licencia antes de que se descargue nada. Luego escriba en **Qué quitar**, con palabras en inglés, lo que quiera enmascarar y compruebe el resultado con **Probar la máscara…**. Corrija fallos en **Corregir máscaras** (**Pluma** y **Propagar**) y elija **Ignorar los elementos molestos** o **Recortar el fondo** en **Modo de máscara**.
- **Puntos iniciales más densos:** marque **Activar reconstrucción densa**. La primera vez, haga clic en **Obtener el modelo de emparejamiento denso**: el centro de aplicaciones se abre en la ficha de ese modelo, donde verá el tamaño y después la licencia antes de que se descargue nada. Instale allí el modelo y vuelva. Luego haga clic en **Crear conjunto de datos** o **Actualizar el conjunto de datos** y deje **Nube densa** en **Puntos iniciales** en el entrenador.
- **Pausar y reanudar:** use **Pausar** para inspeccionar, o **Detener** y luego **Detener y guardar** para retomar más tarde desde **Archivo > Reanudar entrenamiento…**.

## Créditos

- Método de captura y entrenamiento adaptado con nuestras propias palabras del vídeo de Andrey Lebrov: [Train Gaussian Splats LIKE A BOSS](https://www.youtube.com/watch?v=QW8ec3qquHA).
- Pasos propios de Spirula Studio verificados con el tutorial en tres partes de Olli Huttunen: [Parte 1](https://www.youtube.com/watch?v=VeHQKk8t67o), [Parte 2](https://www.youtube.com/watch?v=iUB1Fcrrpeg), [Parte 3](https://www.youtube.com/watch?v=YavvhW2p7cI).
- Spirula Studio es obra de Harry Chen (`harry7557558`), publicado bajo la GNU General Public License v3.0 (GPL-3.0).
