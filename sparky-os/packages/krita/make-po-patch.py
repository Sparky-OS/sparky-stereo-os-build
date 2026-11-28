#!/usr/bin/env python3
# Created by Daniel Ramos (Capitain Jack) 2026/11/26
# Copyright 2026 under the GNU GPL3 License
# Sparky Stereo OS: the catalogue patch of the edition's Krita (queue row 148, Krita's milestone 1): every sentence the
# edition's patches add, in the nine languages besides English, appended to Krita's own catalogues (po/LANG/krita.po)
# of the source the package builds. "Enable 3D" and "Display Settings…" are the stereo layer's words, in its own
# translations (stereo-layer po/LANG/stereo-layer_qt.po); "canvas" is each catalogue's own word for Krita's canvas.
# The two sentences of the 16-bit canvas surface carry the translations of ORDER 46c unchanged.
# Milestone 2 (the depth layers) adds DEPTH_ENTRIES as a second patch, made against the catalogues as the first leaves
# them, so the first stays as it was; the words GIMP's depth layers share are GIMP's translations (sparky-os/packages/
# gimp/patches/stereo3d-depth-layers-po.patch), the rest uses each Krita catalogue's own terms.
#   make-po-patch.py PO_ROOT OUT [DEPTH_OUT]
#   PO_ROOT    the unpacked source's top folder (it holds po/LANG/krita.po)
#   OUT        the patch to write (-p1, paths po/LANG/krita.po)
#   DEPTH_OUT  the depth layers' patch, applied after OUT
import difflib
import sys
from pathlib import Path

LANGS = ["de", "es", "fr", "ja", "ko", "pl", "pt_BR", "zh_CN", "zh_TW"]

# (msgctxt or None, msgid, {language: msgstr}); a msgid with %1 is a KDE format string
ENTRIES = [
    ("action", "Display Settings…", {
        "de": "Anzeigeeinstellungen …", "es": "Configuración de pantalla…", "fr": "Paramètres d’affichage…",
        "ja": "ディスプレイの設定…", "ko": "디스플레이 설정…", "pl": "Ustawienia ekranu…",
        "pt_BR": "Configurações de tela…", "zh_CN": "显示设置…", "zh_TW": "顯示設定…"}),
    ("action", "Display Settings", {
        "de": "Anzeigeeinstellungen", "es": "Configuración de pantalla", "fr": "Paramètres d’affichage",
        "ja": "ディスプレイの設定", "ko": "디스플레이 설정", "pl": "Ustawienia ekranu",
        "pt_BR": "Configurações de tela", "zh_CN": "显示设置", "zh_TW": "顯示設定"}),
    ("action", "Open the display settings: each screen's 3D format and the depth limits are set there", {
        "de": "Öffnet die Anzeigeeinstellungen: Dort werden das 3D-Format jedes Bildschirms und die Tiefengrenzen eingestellt",
        "es": "Abre la configuración de pantalla: allí se ajustan el formato 3D de cada pantalla y los límites de profundidad",
        "fr": "Ouvre les paramètres d’affichage : le format 3D de chaque écran et les limites de profondeur s’y règlent",
        "ja": "ディスプレイの設定を開きます。各画面の 3D 形式と奥行きの限度はそこで設定します",
        "ko": "디스플레이 설정을 엽니다. 각 화면의 3D 형식과 깊이 한계는 그곳에서 설정합니다",
        "pl": "Otwiera ustawienia ekranu: tam ustawia się format 3D każdego ekranu i granice głębi",
        "pt_BR": "Abre as configurações de tela: lá se ajustam o formato 3D de cada tela e os limites de profundidade",
        "zh_CN": "打开显示设置：每个屏幕的 3D 格式和深度限制都在那里设置",
        "zh_TW": "開啟顯示設定：每個螢幕的 3D 格式與深度限制都在那裡設定"}),
    (None, "Enable 3D", {
        "de": "3D aktivieren", "es": "Activar 3D", "fr": "Activer la 3D", "ja": "3D を有効にする", "ko": "3D 사용",
        "pl": "Włącz 3D", "pt_BR": "Ativar 3D", "zh_CN": "启用 3D", "zh_TW": "啟用 3D"}),
    (None, "Display Settings could not be opened: %1", {
        "de": "Die Anzeigeeinstellungen konnten nicht geöffnet werden: %1",
        "es": "No se pudo abrir la configuración de pantalla: %1",
        "fr": "Les paramètres d’affichage n’ont pas pu être ouverts : %1",
        "ja": "ディスプレイの設定を開けませんでした: %1",
        "ko": "디스플레이 설정을 열 수 없습니다: %1",
        "pl": "Nie można otworzyć ustawień ekranu: %1",
        "pt_BR": "Não foi possível abrir as configurações de tela: %1",
        "zh_CN": "无法打开显示设置：%1",
        "zh_TW": "無法開啟顯示設定：%1"}),
    (None, "This picture is shown flat, as its left eye. %1", {
        "de": "Dieses Bild wird flach gezeigt, als sein linkes Auge. %1",
        "es": "Esta imagen se muestra plana, como su ojo izquierdo. %1",
        "fr": "Cette image est affichée à plat, par son œil gauche. %1",
        "ja": "この画像は左目の画像として平面で表示されています。%1",
        "ko": "이 그림은 왼쪽 눈 화면으로 평면 표시됩니다. %1",
        "pl": "Ten obraz jest wyświetlany płasko, jako lewe oko. %1",
        "pt_BR": "Esta imagem é mostrada plana, como seu olho esquerdo. %1",
        "zh_CN": "此图像以平面方式显示，显示的是左眼画面。%1",
        "zh_TW": "此影像以平面方式顯示，顯示的是左眼畫面。%1"}),
    (None, "This picture is shown flat, as it is. %1", {
        "de": "Dieses Bild wird flach gezeigt, so wie es ist. %1",
        "es": "Esta imagen se muestra plana, tal como es. %1",
        "fr": "Cette image est affichée à plat, telle quelle. %1",
        "ja": "この画像はそのまま平面で表示されています。%1",
        "ko": "이 그림은 있는 그대로 평면 표시됩니다. %1",
        "pl": "Ten obraz jest wyświetlany płasko, tak jak jest. %1",
        "pt_BR": "Esta imagem é mostrada plana, como está. %1",
        "zh_CN": "此图像按原样以平面方式显示。%1",
        "zh_TW": "此影像按原樣以平面方式顯示。%1"}),
    (None, "The 3D canvas needs Krita's OpenGL canvas (Settings > Configure Krita > Display).", {
        "de": "Die 3D-Leinwand braucht Kritas OpenGL-Leinwand (Einstellungen > Krita einrichten > Anzeige).",
        "es": "El lienzo 3D necesita el lienzo OpenGL de Krita (Preferencias > Configurar Krita > Pantalla).",
        "fr": "Le canevas 3D a besoin du canevas OpenGL de Krita (Paramètres > Configuration de Krita > Affichage).",
        "ja": "3D キャンバスには Krita の OpenGL キャンバスが必要です (設定 > Krita の設定を変更 > 表示)。",
        "ko": "3D 캔버스에는 Krita의 OpenGL 캔버스가 필요합니다(설정 > Krita 설정 > 디스플레이).",
        "pl": "Płótno 3D wymaga płótna OpenGL Krity (Ustawienia > Ustawienia Krity > Wyświetlanie).",
        "pt_BR": "A tela de pintura 3D precisa da tela de pintura OpenGL do Krita (Configurações > Configurar o Krita > Visualização).",
        "zh_CN": "3D 画布需要 Krita 的 OpenGL 画布（设置 > 配置 Krita > 显示）。",
        "zh_TW": "3D 畫布需要 Krita 的 OpenGL 畫布（設定 > 設定 Krita > 顯示）。"}),
    (None, "This Krita was built without the surface the 3D canvas is shown on.", {
        "de": "Dieses Krita wurde ohne die Oberfläche gebaut, auf der die 3D-Leinwand gezeigt wird.",
        "es": "Este Krita se compiló sin la superficie en la que se muestra el lienzo 3D.",
        "fr": "Ce Krita a été compilé sans la surface sur laquelle le canevas 3D s’affiche.",
        "ja": "この Krita は 3D キャンバスを表示するサーフェスなしでビルドされています。",
        "ko": "이 Krita는 3D 캔버스를 표시하는 표면 없이 빌드되었습니다.",
        "pl": "Ta Krita została zbudowana bez powierzchni, na której wyświetlane jest płótno 3D.",
        "pt_BR": "Este Krita foi compilado sem a superfície em que a tela de pintura 3D é mostrada.",
        "zh_CN": "此 Krita 构建时未包含显示 3D 画布的表面。",
        "zh_TW": "此 Krita 建置時未包含顯示 3D 畫布的表面。"}),
    (None, "Krita runs on X11 here, and its 3D canvas is shown on Wayland: start Krita without QT_QPA_PLATFORM=xcb.", {
        "de": "Krita läuft hier unter X11, die 3D-Leinwand wird aber unter Wayland gezeigt: Starten Sie Krita ohne QT_QPA_PLATFORM=xcb.",
        "es": "Krita se ejecuta aquí en X11, y su lienzo 3D se muestra en Wayland: inicie Krita sin QT_QPA_PLATFORM=xcb.",
        "fr": "Krita tourne ici sous X11, et son canevas 3D s’affiche sous Wayland : lancez Krita sans QT_QPA_PLATFORM=xcb.",
        "ja": "ここでは Krita は X11 で動いていますが、3D キャンバスは Wayland で表示されます。QT_QPA_PLATFORM=xcb を付けずに Krita を起動してください。",
        "ko": "여기서 Krita는 X11에서 실행 중이며, 3D 캔버스는 Wayland에서 표시됩니다. QT_QPA_PLATFORM=xcb 없이 Krita를 시작하십시오.",
        "pl": "Krita działa tu w X11, a jej płótno 3D jest wyświetlane w Wayland: uruchom Kritę bez QT_QPA_PLATFORM=xcb.",
        "pt_BR": "O Krita roda aqui no X11, e a tela de pintura 3D é mostrada no Wayland: inicie o Krita sem QT_QPA_PLATFORM=xcb.",
        "zh_CN": "此处的 Krita 运行在 X11 上，而它的 3D 画布显示在 Wayland 上：请不带 QT_QPA_PLATFORM=xcb 启动 Krita。",
        "zh_TW": "此處的 Krita 在 X11 上執行，而它的 3D 畫布顯示於 Wayland：請不帶 QT_QPA_PLATFORM=xcb 啟動 Krita。"}),
    (None, "The 3D canvas is not shown in wrap-around mode.", {
        "de": "Im Textumfluss-Modus wird die 3D-Leinwand nicht gezeigt.",
        "es": "El lienzo 3D no se muestra en el modo envolvente.",
        "fr": "Le canevas 3D n’est pas affiché en mode enveloppant.",
        "ja": "ラップアラウンドモードでは 3D キャンバスは表示されません。",
        "ko": "둘러싸기 모드에서는 3D 캔버스가 표시되지 않습니다.",
        "pl": "W trybie owijania płótno 3D nie jest wyświetlane.",
        "pt_BR": "A tela de pintura 3D não é mostrada no modo em ciclo.",
        "zh_CN": "四方连续显示模式下不显示 3D 画布。",
        "zh_TW": "連續環繞模式下不顯示 3D 畫布。"}),
    (None, "The 3D canvas needs desktop OpenGL, and this canvas runs on OpenGL ES.", {
        "de": "Die 3D-Leinwand braucht Desktop-OpenGL, diese Leinwand läuft aber mit OpenGL ES.",
        "es": "El lienzo 3D necesita OpenGL de escritorio, y este lienzo funciona con OpenGL ES.",
        "fr": "Le canevas 3D a besoin d’OpenGL de bureau, et ce canevas fonctionne avec OpenGL ES.",
        "ja": "3D キャンバスにはデスクトップ OpenGL が必要ですが、このキャンバスは OpenGL ES で動作しています。",
        "ko": "3D 캔버스에는 데스크톱 OpenGL이 필요하지만, 이 캔버스는 OpenGL ES로 실행 중입니다.",
        "pl": "Płótno 3D wymaga OpenGL dla komputerów stacjonarnych, a to płótno działa na OpenGL ES.",
        "pt_BR": "A tela de pintura 3D precisa do OpenGL de desktop, e esta tela de pintura roda em OpenGL ES.",
        "zh_CN": "3D 画布需要桌面 OpenGL，而此画布运行在 OpenGL ES 上。",
        "zh_TW": "3D 畫布需要桌面 OpenGL，而此畫布在 OpenGL ES 上執行。"}),
    (None, "The 3D canvas could not make its OpenGL context.", {
        "de": "Die 3D-Leinwand konnte ihren OpenGL-Kontext nicht erzeugen.",
        "es": "El lienzo 3D no pudo crear su contexto de OpenGL.",
        "fr": "Le canevas 3D n’a pas pu créer son contexte OpenGL.",
        "ja": "3D キャンバスは OpenGL コンテキストを作成できませんでした。",
        "ko": "3D 캔버스가 OpenGL 컨텍스트를 만들 수 없습니다.",
        "pl": "Płótno 3D nie mogło utworzyć swojego kontekstu OpenGL.",
        "pt_BR": "A tela de pintura 3D não conseguiu criar seu contexto OpenGL.",
        "zh_CN": "3D 画布无法创建其 OpenGL 上下文。",
        "zh_TW": "3D 畫布無法建立其 OpenGL 上下文。"}),
    (None, "The graphics stack gave the 3D canvas one view (%1).", {
        "de": "Das Grafiksystem hat der 3D-Leinwand nur eine Ansicht gegeben (%1).",
        "es": "El sistema gráfico dio al lienzo 3D una sola vista (%1).",
        "fr": "Le système graphique n’a donné qu’une vue au canevas 3D (%1).",
        "ja": "グラフィックススタックが 3D キャンバスに 1 つのビューしか与えませんでした (%1)。",
        "ko": "그래픽 스택이 3D 캔버스에 뷰를 하나만 주었습니다(%1).",
        "pl": "Stos graficzny dał płótnu 3D tylko jeden widok (%1).",
        "pt_BR": "A pilha gráfica deu à tela de pintura 3D uma só vista (%1).",
        "zh_CN": "图形栈只给了 3D 画布一个视图（%1）。",
        "zh_TW": "圖形堆疊只給了 3D 畫布一個視圖（%1）。"}),
    (None, "The graphics stack does not show the surface the 3D canvas is drawn on (%1).", {
        "de": "Das Grafiksystem zeigt die Oberfläche nicht, auf der die 3D-Leinwand gezeichnet wird (%1).",
        "es": "El sistema gráfico no muestra la superficie en la que se dibuja el lienzo 3D (%1).",
        "fr": "Le système graphique n’affiche pas la surface sur laquelle le canevas 3D est dessiné (%1).",
        "ja": "グラフィックススタックは 3D キャンバスを描画するサーフェスを表示しません (%1)。",
        "ko": "그래픽 스택이 3D 캔버스를 그리는 표면을 표시하지 않습니다(%1).",
        "pl": "Stos graficzny nie wyświetla powierzchni, na której rysowane jest płótno 3D (%1).",
        "pt_BR": "A pilha gráfica não mostra a superfície em que a tela de pintura 3D é desenhada (%1).",
        "zh_CN": "图形栈不显示绘制 3D 画布的表面（%1）。",
        "zh_TW": "圖形堆疊不顯示繪製 3D 畫布的表面（%1）。"}),
    (None, "The canvas reaches the screen with %1 bits per channel, fewer than this document's %2: "
           "the graphics stack offers no deeper canvas surface here.", {
        "de": "Die Leinwand erreicht den Bildschirm mit %1 Bit pro Kanal, weniger als die %2 dieses Dokuments: "
              "Das Grafiksystem bietet hier keine tiefere Oberfläche für die Leinwand.",
        "es": "El lienzo llega a la pantalla con %1 bits por canal, menos que los %2 de este documento: "
              "el sistema gráfico no ofrece aquí una superficie de lienzo más profunda.",
        "fr": "Le canevas atteint l’écran avec %1 bits par canal, moins que les %2 de ce document : "
              "le système graphique n’offre ici aucune surface de canevas plus profonde.",
        "ja": "キャンバスはチャンネルあたり %1 ビットで画面に届き、このドキュメントの %2 ビットより少なくなります: "
              "ここではグラフィックススタックがより深いキャンバスサーフェスを提供していません。",
        "ko": "캔버스가 채널당 %1비트로 화면에 전달되며, 이 문서의 %2비트보다 적습니다. "
              "여기서는 그래픽 스택이 더 깊은 캔버스 표면을 제공하지 않습니다.",
        "pl": "Płótno trafia na ekran z %1 bitami na kanał, mniej niż %2 tego dokumentu: "
              "stos graficzny nie oferuje tu głębszej powierzchni płótna.",
        "pt_BR": "A tela de pintura chega ao monitor com %1 bits por canal, menos que os %2 deste documento: "
                 "a pilha gráfica não oferece aqui uma superfície mais profunda para a tela de pintura.",
        "zh_CN": "画布以每通道 %1 位到达屏幕，少于此文档的 %2 位：此处的图形栈不提供更深的画布表面。",
        "zh_TW": "畫布以每個色版 %1 位元抵達螢幕，少於此文件的 %2 位元：此處的圖形堆疊不提供更深的畫布表面。"}),
    (None, "The canvas reaches the screen with %1 bits per channel, fewer than this document's %2: "
           "the canvas surface bit depth is set to %1 bits in Settings > Configure Krita > Color Management.", {
        "de": "Die Leinwand erreicht den Bildschirm mit %1 Bit pro Kanal, weniger als die %2 dieses Dokuments: "
              "Die Bittiefe der Leinwandoberfläche ist unter Einstellungen > Krita einrichten > Farbverwaltung auf %1 Bit gesetzt.",
        "es": "El lienzo llega a la pantalla con %1 bits por canal, menos que los %2 de este documento: "
              "la profundidad de bits de la superficie del lienzo está fijada en %1 bits en Preferencias > Configurar Krita > Gestión de color.",
        "fr": "Le canevas atteint l’écran avec %1 bits par canal, moins que les %2 de ce document : "
              "la profondeur en bits de la surface du canevas est réglée sur %1 bits dans Paramètres > Configuration de Krita > Gestion des couleurs.",
        "ja": "キャンバスはチャンネルあたり %1 ビットで画面に届き、このドキュメントの %2 ビットより少なくなります: "
              "設定 > Krita の設定を変更 > カラーマネジメント でキャンバスサーフェスのビット深度が %1 ビットに設定されています。",
        "ko": "캔버스가 채널당 %1비트로 화면에 전달되며, 이 문서의 %2비트보다 적습니다. "
              "설정 > Krita 설정 > 색 관리에서 캔버스 표면 비트 깊이가 %1비트로 설정되어 있습니다.",
        "pl": "Płótno trafia na ekran z %1 bitami na kanał, mniej niż %2 tego dokumentu: "
              "głębia bitowa powierzchni płótna jest ustawiona na %1 bitów w Ustawienia > Ustawienia Krity > Zarządzanie barwami.",
        "pt_BR": "A tela de pintura chega ao monitor com %1 bits por canal, menos que os %2 deste documento: "
                 "a profundidade de bits da superfície da tela está definida como %1 bits em Configurações > Configurar o Krita > Gerenciamento de cor.",
        "zh_CN": "画布以每通道 %1 位到达屏幕，少于此文档的 %2 位：设置 > 配置 Krita > 色彩管理 中的画布表面位深度设为 %1 位。",
        "zh_TW": "畫布以每個色版 %1 位元抵達螢幕，少於此文件的 %2 位元：設定 > 設定 Krita > 色彩管理 中的畫布表面位元深度設為 %1 位元。"}),
    (None, "The canvas reaches the screen in half float, about 11 bits per channel, fewer than this document's 16: "
           "the graphics stack offers no 16-bit integer canvas surface here.", {
        "de": "Die Leinwand erreicht den Bildschirm in halber Gleitkommagenauigkeit, etwa 11 Bit pro Kanal, weniger als "
              "die 16 dieses Dokuments: Das Grafiksystem bietet hier keine 16-Bit-Ganzzahl-Oberfläche für die Leinwand.",
        "es": "El lienzo llega a la pantalla en coma flotante de media precisión, unos 11 bits por canal, menos que los 16 "
              "de este documento: el sistema gráfico no ofrece aquí una superficie de lienzo entera de 16 bits.",
        "fr": "Le canevas atteint l’écran en virgule flottante demi-précision, environ 11 bits par canal, moins que les 16 "
              "de ce document : le système graphique n’offre ici aucune surface de canevas entière de 16 bits.",
        "ja": "キャンバスは半精度浮動小数点 (チャンネルあたり約 11 ビット) で画面に届き、このドキュメントの 16 ビットより"
              "少なくなります: ここではグラフィックススタックが 16 ビット整数のキャンバスサーフェスを提供していません。",
        "ko": "캔버스가 반정밀도 부동소수점(채널당 약 11비트)으로 화면에 전달되며, 이 문서의 16비트보다 적습니다. "
              "여기서는 그래픽 스택이 16비트 정수 캔버스 표면을 제공하지 않습니다.",
        "pl": "Płótno trafia na ekran w formacie zmiennoprzecinkowym połówkowej precyzji, około 11 bitów na kanał, mniej "
              "niż 16 tego dokumentu: stos graficzny nie oferuje tu 16-bitowej całkowitoliczbowej powierzchni płótna.",
        "pt_BR": "A tela de pintura chega ao monitor em ponto flutuante de meia precisão, cerca de 11 bits por canal, menos "
                 "que os 16 deste documento: a pilha gráfica não oferece aqui uma superfície inteira de 16 bits para a tela de pintura.",
        "zh_CN": "画布以半精度浮点到达屏幕，每通道约 11 位，少于此文档的 16 位：此处的图形栈不提供 16 位整数画布表面。",
        "zh_TW": "畫布以半精度浮點抵達螢幕，每個色版約 11 位元，少於此文件的 16 位元：此處的圖形堆疊不提供 16 位元整數畫布表面。"}),
    (None, "16-bit", {
        "de": "16 Bit", "es": "16 bits", "fr": "16 bits", "ja": "16 ビット", "ko": "16비트", "pl": "16-bitowy",
        "pt_BR": "16 bits", "zh_CN": "16 位", "zh_TW": "16 位元"}),
    (None, "<p>The bit depth of the color that is passed to the window compositor. \"Auto\" uses the deepest surface "
           "the graphics stack offers. You should use at least 10-bit if you want to use HDR capabilities of your display</p>", {
        "de": "<p>Farbtiefe, die an den Fenster-Compositor übergeben wird. „Auto“ nutzt die höchste vom Grafiksystem "
              "angebotene Farbtiefe. Wählen Sie mindestens 10 Bit, um HDR des Bildschirms zu nutzen</p>",
        "es": "<p>Profundidad de color que se entrega al compositor de ventanas. «Auto» usa la superficie de mayor "
              "profundidad que ofrece el sistema gráfico. Use al menos 10 bits para aprovechar el HDR de la pantalla</p>",
        "fr": "<p>Profondeur de couleur transmise au compositeur de fenêtres. « Auto » utilise la surface de plus grande "
              "profondeur proposée par le système graphique. Choisissez au moins 10 bits pour profiter du HDR de l’écran</p>",
        "ja": "<p>ウィンドウコンポジターに渡す色のビット深度です。「自動」はグラフィックススタックが提供する最も深いサーフェスを"
              "使います。画面の HDR 機能を使うには 10 ビット以上を選んでください</p>",
        "ko": "<p>창 컴포지터로 전달하는 색의 비트 깊이입니다. ‘자동’은 그래픽 스택이 제공하는 가장 깊은 표면을 사용합니다. "
              "디스플레이의 HDR을 사용하려면 10비트 이상을 선택하세요</p>",
        "pl": "<p>Głębia bitowa koloru przekazywanego do kompozytora okien. „Auto” wybiera powierzchnię o największej głębi "
              "obsługiwanej przez stos graficzny. Aby korzystać z HDR ekranu, wybierz co najmniej 10 bitów</p>",
        "pt_BR": "<p>Profundidade de cor passada ao compositor de janelas. “Automático” usa a superfície com a maior "
                 "profundidade disponível. Use pelo menos 10 bits para aproveitar o HDR da tela</p>",
        "zh_CN": "<p>传给窗口合成器的颜色位深。“自动”使用图形系统提供的最高位深表面。要使用显示器的 HDR 功能，请至少选择 10 位</p>",
        "zh_TW": "<p>傳給視窗合成器的色彩位元深度。「自動」會使用圖形系統支援的最高位元深度繪圖表面。若要使用顯示器的 HDR 功能，請選擇至少 10 位元</p>"}),
]


DEPTH = "the depth of a depth layer, in pixels of separation"
DEPTH_ENTRIES = [
    (DEPTH, "Depth", {
        "de": "Tiefe", "es": "Profundidad", "fr": "Profondeur", "ja": "奥行き", "ko": "깊이", "pl": "Głębia",
        "pt_BR": "Profundidade", "zh_CN": "深度", "zh_TW": "深度"}),
    (DEPTH, "Depth:", {
        "de": "Tiefe:", "es": "Profundidad:", "fr": "Profondeur :", "ja": "奥行き:", "ko": "깊이:", "pl": "Głębia:",
        "pt_BR": "Profundidade:", "zh_CN": "深度：", "zh_TW": "深度："}),
    (None, "Set Depth", {
        "de": "Tiefe festlegen", "es": "Establecer la profundidad", "fr": "Définir la profondeur", "ja": "奥行きの設定",
        "ko": "깊이 설정", "pl": "Ustawienie głębi", "pt_BR": "Definir profundidade", "zh_CN": "设置深度", "zh_TW": "設定深度"}),
    ("Warning message on loading a .kra file",
     "The depth of the group layer \"%1\" cannot be read (\"%2\"): it is opened as a plain group layer, at the screen.", {
        "de": "Die Tiefe der Gruppenebene „%1“ kann nicht gelesen werden („%2“): Sie wird als einfache Gruppenebene geöffnet, in der Bildschirmebene.",
        "es": "No se puede leer la profundidad de la capa de grupo «%1» («%2»): se abre como una capa de grupo normal, en el plano de la pantalla.",
        "fr": "La profondeur du calque de groupe « %1 » ne peut pas être lue (« %2 ») : il est ouvert comme un simple calque de groupe, au plan de l’écran.",
        "ja": "グループレイヤー「%1」の奥行きを読み取れません (「%2」)。通常のグループレイヤーとして画面の位置で開きます。",
        "ko": "그룹 레이어 \"%1\"의 깊이를 읽을 수 없습니다(\"%2\"). 일반 그룹 레이어로 화면 위치에서 엽니다.",
        "pl": "Nie można odczytać głębi warstwy grupy „%1” („%2”): zostaje otwarta jako zwykła warstwa grupy, na płaszczyźnie ekranu.",
        "pt_BR": "A profundidade da camada de grupo \"%1\" não pode ser lida (\"%2\"): ela é aberta como uma camada de grupo comum, no plano da tela.",
        "zh_CN": "无法读取图层组“%1”的深度（“%2”）：它将作为普通图层组在屏幕平面上打开。",
        "zh_TW": "無法讀取群組圖層「%1」的深度（「%2」）：它會以一般群組圖層在螢幕平面上開啟。"}),
    (None, "This picture is packed side by side or top and bottom, which shows its two views: its depth layers are shown at the screen.", {
        "de": "Dieses Bild ist nebeneinander oder übereinander gepackt, was seine zwei Ansichten zeigt: Seine Tiefenebenen werden in der Bildschirmebene gezeigt.",
        "es": "Esta imagen está empaquetada lado a lado o arriba y abajo, lo que muestra sus dos vistas: sus capas de profundidad se muestran en el plano de la pantalla.",
        "fr": "Cette image est empaquetée côte à côte ou haut et bas, ce qui affiche ses deux vues : ses calques de profondeur sont affichés au plan de l’écran.",
        "ja": "この画像はサイドバイサイドまたはトップアンドボトムで 2 つのビューを持つ形式です。奥行きレイヤーは画面の位置に表示されます。",
        "ko": "이 그림은 두 시점을 나란히 또는 위아래로 담은 형식입니다. 깊이 레이어는 화면 위치에 표시됩니다.",
        "pl": "Ten obraz jest spakowany obok siebie lub jeden nad drugim, co pokazuje jego dwa widoki: jego warstwy głębi są pokazywane na płaszczyźnie ekranu.",
        "pt_BR": "Esta imagem está empacotada lado a lado ou em cima e embaixo, o que mostra suas duas vistas: suas camadas de profundidade são mostradas no plano da tela.",
        "zh_CN": "此图片以左右或上下排列包含两个视图：其深度图层显示在屏幕平面上。",
        "zh_TW": "此圖片以左右或上下排列包含兩個視圖：其深度圖層顯示在螢幕平面上。"}),
    (None, "A layer with a layer style, or in a color space whose samples cannot be moved by a fraction of a pixel, "
           "is shown in each eye moved by the whole pixel nearest its depth.", {
        "de": "Eine Ebene mit Ebenenstil oder in einem Farbraum, dessen Werte nicht um Bruchteile eines Pixels verschoben werden können, "
              "wird in jedem Auge um das ganze Pixel verschoben gezeigt, das ihrer Tiefe am nächsten liegt.",
        "es": "Una capa con estilo de capa, o en un espacio de color cuyas muestras no pueden moverse una fracción de píxel, "
              "se muestra en cada ojo movida el píxel entero más cercano a su profundidad.",
        "fr": "Un calque avec un style de calque, ou dans un espace colorimétrique dont les échantillons ne peuvent pas être déplacés d’une fraction de pixel, "
              "est affiché dans chaque œil déplacé du pixel entier le plus proche de sa profondeur.",
        "ja": "レイヤースタイルを持つレイヤー、またはサンプルを 1 ピクセル未満で動かせない色空間のレイヤーは、"
              "各目でその奥行きに最も近い整数ピクセル分だけ動かして表示されます。",
        "ko": "레이어 스타일이 있는 레이어나 샘플을 픽셀 단위 이하로 옮길 수 없는 색 공간의 레이어는 "
              "각 눈에서 깊이에 가장 가까운 정수 픽셀만큼 옮겨 표시됩니다.",
        "pl": "Warstwa z wyglądem warstwy lub w przestrzeni barw, której próbek nie można przesunąć o ułamek piksela, "
              "jest pokazywana w każdym oku przesunięta o cały piksel najbliższy jej głębi.",
        "pt_BR": "Uma camada com estilo de camada, ou em um espaço de cor cujas amostras não podem ser movidas por uma fração de pixel, "
                 "é mostrada em cada olho movida pelo pixel inteiro mais próximo de sua profundidade.",
        "zh_CN": "带图层样式的图层，或其色彩空间的采样不能按小于一个像素移动的图层，在每只眼中按最接近其深度的整像素移动显示。",
        "zh_TW": "具有圖層樣式的圖層，或其色彩空間的取樣無法以小於一個像素移動的圖層，在每隻眼中以最接近其深度的整數像素移動顯示。"}),
    (None, "The effects of a group layer that holds layers at another depth are not shown in 3D.", {
        "de": "Die Effekte einer Gruppenebene, die Ebenen in einer anderen Tiefe enthält, werden in 3D nicht gezeigt.",
        "es": "Los efectos de una capa de grupo que contiene capas a otra profundidad no se muestran en 3D.",
        "fr": "Les effets d’un calque de groupe qui contient des calques à une autre profondeur ne sont pas affichés en 3D.",
        "ja": "別の奥行きのレイヤーを含むグループレイヤーのエフェクトは 3D では表示されません。",
        "ko": "다른 깊이의 레이어를 담은 그룹 레이어의 효과는 3D로 표시되지 않습니다.",
        "pl": "Efekty warstwy grupy, która zawiera warstwy na innej głębi, nie są pokazywane w 3D.",
        "pt_BR": "Os efeitos de uma camada de grupo que contém camadas em outra profundidade não são mostrados em 3D.",
        "zh_CN": "包含处于另一深度图层的图层组，其效果不在 3D 中显示。",
        "zh_TW": "包含位於另一個深度之圖層的群組圖層，其效果不會以 3D 顯示。"}),
    (None, "New Depth Layer", {
        "de": "Neue Tiefenebene", "es": "Capa de profundidad nueva", "fr": "Nouveau calque de profondeur",
        "ja": "新しい奥行きレイヤー", "ko": "새 깊이 레이어", "pl": "Nowa warstwa głębi", "pt_BR": "Nova camada de profundidade",
        "zh_CN": "新建深度图层", "zh_TW": "新增深度圖層"}),
    ("default name for a depth layer", "Depth Layer", {
        "de": "Tiefenebene", "es": "Capa de profundidad", "fr": "Calque de profondeur", "ja": "奥行きレイヤー",
        "ko": "깊이 레이어", "pl": "Warstwa głębi", "pt_BR": "Camada de profundidade", "zh_CN": "深度图层", "zh_TW": "深度圖層"}),
    (None, "To pop or sink a depth layer, select it or a layer in it.", {
        "de": "Um eine Tiefenebene hervorzuholen oder zu versenken, wählen Sie sie oder eine Ebene darin aus.",
        "es": "Para sacar o hundir una capa de profundidad, selecciónela o una capa dentro de ella.",
        "fr": "Pour avancer ou enfoncer un calque de profondeur, sélectionnez-le ou un calque qu’il contient.",
        "ja": "奥行きレイヤーを手前へ出したり奥へ沈めたりするには、そのレイヤーかその中のレイヤーを選択してください。",
        "ko": "깊이 레이어를 앞으로 내거나 뒤로 보내려면 그 레이어나 그 안의 레이어를 선택하십시오.",
        "pl": "Aby wysunąć lub zagłębić warstwę głębi, zaznacz ją lub warstwę w niej.",
        "pt_BR": "Para projetar ou afundar uma camada de profundidade, selecione-a ou uma camada dentro dela.",
        "zh_CN": "要前移或后移深度图层，请选择它或其中的图层。",
        "zh_TW": "要前移或後移深度圖層，請選取它或其中的圖層。"}),
    (None, "Depth Layer", {
        "de": "Tiefenebene", "es": "Capa de profundidad", "fr": "Calque de profondeur", "ja": "奥行きレイヤー",
        "ko": "깊이 레이어", "pl": "Warstwa głębi", "pt_BR": "Camada de profundidade", "zh_CN": "深度图层", "zh_TW": "深度圖層"}),
    (None, "The <i>Depth Layer</i> action turns the pointer's movement into the depth of the depth layer the selected layer is in: "
           "<i>Pop</i> brings it nearer, <i>Sink</i> sends it further, a tenth of a pixel of separation for each pixel moved.", {
        "de": "Die Aktion <i>Tiefenebene</i> macht aus der Bewegung des Zeigers die Tiefe der Tiefenebene, in der die ausgewählte Ebene liegt: "
              "<i>Hervorholen</i> bringt sie näher, <i>Versenken</i> schickt sie weiter weg, ein Zehntel Pixel Abstand für jedes bewegte Pixel.",
        "es": "La acción <i>Capa de profundidad</i> convierte el movimiento del puntero en la profundidad de la capa de profundidad que contiene la capa seleccionada: "
              "<i>Sacar</i> la acerca, <i>Hundir</i> la aleja, una décima de píxel de separación por cada píxel recorrido.",
        "fr": "L’action <i>Calque de profondeur</i> transforme le mouvement du pointeur en profondeur du calque de profondeur qui contient le calque sélectionné : "
              "<i>Avancer</i> le rapproche, <i>Enfoncer</i> l’éloigne, un dixième de pixel de séparation pour chaque pixel parcouru.",
        "ja": "<i>奥行きレイヤー</i>アクションは、ポインターの動きを選択中のレイヤーを含む奥行きレイヤーの奥行きに変えます。"
              "<i>手前へ</i>は近づけ、<i>奥へ</i>は遠ざけます。動いた 1 ピクセルごとに視差 0.1 ピクセルです。",
        "ko": "<i>깊이 레이어</i> 동작은 포인터의 움직임을 선택한 레이어가 속한 깊이 레이어의 깊이로 바꿉니다. "
              "<i>앞으로</i>는 가깝게, <i>뒤로</i>는 멀게 하며, 움직인 1픽셀마다 시차 0.1픽셀입니다.",
        "pl": "Działanie <i>Warstwa głębi</i> zamienia ruch wskaźnika na głębię warstwy głębi, w której jest zaznaczona warstwa: "
              "<i>Wysuń</i> przybliża ją, <i>Zagłęb</i> oddala, o jedną dziesiątą piksela separacji na każdy przesunięty piksel.",
        "pt_BR": "A ação <i>Camada de profundidade</i> transforma o movimento do ponteiro na profundidade da camada de profundidade onde está a camada selecionada: "
                 "<i>Projetar</i> a aproxima, <i>Afundar</i> a afasta, um décimo de pixel de separação para cada pixel percorrido.",
        "zh_CN": "<i>深度图层</i>动作把指针的移动变为所选图层所在深度图层的深度：<i>前移</i>使其更近，<i>后移</i>使其更远，每移动一个像素视差变化 0.1 像素。",
        "zh_TW": "<i>深度圖層</i>動作把指標的移動變為所選圖層所在深度圖層的深度：<i>前移</i>使其更近，<i>後移</i>使其更遠，每移動一個像素視差變化 0.1 像素。"}),
    ("the depth layer comes nearer", "Pop", {
        "de": "Hervorholen", "es": "Sacar", "fr": "Avancer", "ja": "手前へ", "ko": "앞으로", "pl": "Wysuń",
        "pt_BR": "Projetar", "zh_CN": "前移", "zh_TW": "前移"}),
    ("the depth layer goes further", "Sink", {
        "de": "Versenken", "es": "Hundir", "fr": "Enfoncer", "ja": "奥へ", "ko": "뒤로", "pl": "Zagłęb",
        "pt_BR": "Afundar", "zh_CN": "后移", "zh_TW": "後移"}),
    (None, "The depth of the depth layer, in pixels of separation: positive behind the screen, negative in front of it", {
        "de": "Die Tiefe der Tiefenebene in Pixeln Abstand: positiv hinter dem Bildschirm, negativ davor",
        "es": "La profundidad de la capa de profundidad, en píxeles de separación: positiva detrás de la pantalla, negativa delante de ella",
        "fr": "La profondeur du calque de profondeur, en pixels de séparation : positive derrière l’écran, négative devant",
        "ja": "奥行きレイヤーの奥行き (視差のピクセル数)。正の値は画面の奥、負の値は画面の手前",
        "ko": "깊이 레이어의 깊이(시차 픽셀): 양수는 화면 뒤, 음수는 화면 앞",
        "pl": "Głębia warstwy głębi w pikselach separacji: dodatnia za ekranem, ujemna przed nim",
        "pt_BR": "A profundidade da camada de profundidade, em pixels de separação: positiva atrás da tela, negativa à frente dela",
        "zh_CN": "深度图层的深度，以视差像素计：正值在屏幕之后，负值在屏幕之前",
        "zh_TW": "深度圖層的深度，以視差像素計：正值在螢幕之後，負值在螢幕之前"}),
    ("action", "New Depth Layer", {
        "de": "Neue Tiefenebene", "es": "Capa de profundidad nueva", "fr": "Nouveau calque de profondeur",
        "ja": "新しい奥行きレイヤー", "ko": "새 깊이 레이어", "pl": "Nowa warstwa głębi", "pt_BR": "Nova camada de profundidade",
        "zh_CN": "新建深度图层", "zh_TW": "新增深度圖層"}),
    ("action", "Put the selected layers into a new depth layer, which holds them at one depth", {
        "de": "Die ausgewählten Ebenen in eine neue Tiefenebene legen, die sie in einer Tiefe hält",
        "es": "Pone las capas seleccionadas en una capa de profundidad nueva, que las mantiene a una misma profundidad",
        "fr": "Place les calques sélectionnés dans un nouveau calque de profondeur, qui les tient à une même profondeur",
        "ja": "選択したレイヤーを、1 つの奥行きに保つ新しい奥行きレイヤーに入れます",
        "ko": "선택한 레이어를 하나의 깊이에 두는 새 깊이 레이어에 넣습니다",
        "pl": "Umieść zaznaczone warstwy w nowej warstwie głębi, która utrzymuje je na jednej głębi",
        "pt_BR": "Coloca as camadas selecionadas em uma nova camada de profundidade, que as mantém em uma só profundidade",
        "zh_CN": "将所选图层放入新的深度图层，使它们处于同一深度",
        "zh_TW": "將所選圖層放入新的深度圖層，使它們位於同一深度"}),
    ("action", "Pop the Depth Layer", {
        "de": "Tiefenebene hervorholen", "es": "Sacar la capa de profundidad", "fr": "Avancer le calque de profondeur",
        "ja": "奥行きレイヤーを手前へ", "ko": "깊이 레이어를 앞으로", "pl": "Wysuń warstwę głębi",
        "pt_BR": "Projetar a camada de profundidade", "zh_CN": "前移深度图层", "zh_TW": "前移深度圖層"}),
    ("action", "Hold the key and drag over the canvas to bring the depth layer forward; from the menu, one pixel", {
        "de": "Taste halten und über die Leinwand ziehen, um die Tiefenebene nach vorn zu holen; aus dem Menü um ein Pixel",
        "es": "Mantenga la tecla pulsada y arrastre sobre el lienzo para traer la capa de profundidad hacia delante; desde el menú, un píxel",
        "fr": "Maintenez la touche et glissez sur le tableau pour avancer le calque de profondeur ; depuis le menu, d’un pixel",
        "ja": "キーを押したままキャンバス上をドラッグすると奥行きレイヤーが手前に来ます。メニューからは 1 ピクセル",
        "ko": "키를 누른 채 캔버스 위를 끌면 깊이 레이어가 앞으로 옵니다. 메뉴에서는 1픽셀",
        "pl": "Przytrzymaj klawisz i przeciągnij po płótnie, aby przybliżyć warstwę głębi; z menu o jeden piksel",
        "pt_BR": "Mantenha a tecla pressionada e arraste sobre a tela de pintura para trazer a camada de profundidade para a frente; pelo menu, um pixel",
        "zh_CN": "按住此键并在画布上拖动可将深度图层前移；从菜单则移动一个像素",
        "zh_TW": "按住此鍵並在畫布上拖曳可將深度圖層前移；從選單則移動一個像素"}),
    ("action", "Sink the Depth Layer", {
        "de": "Tiefenebene versenken", "es": "Hundir la capa de profundidad", "fr": "Enfoncer le calque de profondeur",
        "ja": "奥行きレイヤーを奥へ", "ko": "깊이 레이어를 뒤로", "pl": "Zagłęb warstwę głębi",
        "pt_BR": "Afundar a camada de profundidade", "zh_CN": "后移深度图层", "zh_TW": "後移深度圖層"}),
    ("action", "Hold the key and drag over the canvas to send the depth layer back; from the menu, one pixel", {
        "de": "Taste halten und über die Leinwand ziehen, um die Tiefenebene nach hinten zu versenken; aus dem Menü um ein Pixel",
        "es": "Mantenga la tecla pulsada y arrastre sobre el lienzo para llevar la capa de profundidad hacia atrás; desde el menú, un píxel",
        "fr": "Maintenez la touche et glissez sur le tableau pour enfoncer le calque de profondeur ; depuis le menu, d’un pixel",
        "ja": "キーを押したままキャンバス上をドラッグすると奥行きレイヤーが奥へ下がります。メニューからは 1 ピクセル",
        "ko": "키를 누른 채 캔버스 위를 끌면 깊이 레이어가 뒤로 갑니다. 메뉴에서는 1픽셀",
        "pl": "Przytrzymaj klawisz i przeciągnij po płótnie, aby oddalić warstwę głębi; z menu o jeden piksel",
        "pt_BR": "Mantenha a tecla pressionada e arraste sobre a tela de pintura para levar a camada de profundidade para trás; pelo menu, um pixel",
        "zh_CN": "按住此键并在画布上拖动可将深度图层后移；从菜单则移动一个像素",
        "zh_TW": "按住此鍵並在畫布上拖曳可將深度圖層後移；從選單則移動一個像素"}),
]


def quote(text):
    return '"' + text.replace("\\", "\\\\").replace('"', '\\"') + '"'


def entry(context, msgid, msgstr):
    lines = ["", "#, kde-format"] if "%1" in msgid else [""]
    if context:
        lines.append("msgctxt " + quote(context))
    lines += ["msgid " + quote(msgid), "msgstr " + quote(msgstr)]
    return "\n".join(lines) + "\n"


def appended(old, entries, lang):
    new = old if old.endswith("\n") else old + "\n"
    for context, msgid, translations in entries:
        key = ("msgctxt " + quote(context) + "\n" if context else "") + "msgid " + quote(msgid) + "\n"
        if "\n" + key in "\n" + old:
            raise SystemExit(f"{lang}: {msgid!r} is in Krita's catalogue already; take its translation instead")
        new += entry(context, msgid, translations[lang])
    return new


def main():
    root, out = Path(sys.argv[1]), Path(sys.argv[2])
    depth_out = Path(sys.argv[3]) if len(sys.argv) > 3 else None
    for context, msgid, translations in ENTRIES + DEPTH_ENTRIES:
        missing = set(LANGS) - set(translations)
        assert not missing, (msgid, missing)
    keys = [(c, m) for c, m, _t in ENTRIES + DEPTH_ENTRIES]
    assert len(keys) == len(set(keys)), "an entry twice"
    patch, depth_patch = [], []
    for lang in LANGS:
        path = root / "po" / lang / "krita.po"
        old = path.read_text(encoding="utf-8")
        new = appended(old, ENTRIES, lang)
        patch += difflib.unified_diff(old.splitlines(keepends=True), new.splitlines(keepends=True),
                                      f"a/po/{lang}/krita.po", f"b/po/{lang}/krita.po", n=3)
        if depth_out:
            deeper = appended(new, DEPTH_ENTRIES, lang)
            depth_patch += difflib.unified_diff(new.splitlines(keepends=True), deeper.splitlines(keepends=True),
                                                f"a/po/{lang}/krita.po", f"b/po/{lang}/krita.po", n=3)
    out.write_text("".join(patch), encoding="utf-8")
    if depth_out:
        depth_out.write_text("".join(depth_patch), encoding="utf-8")


if __name__ == "__main__":
    main()
