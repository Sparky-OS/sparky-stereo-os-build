#!/usr/bin/env python3
# SPDX-FileCopyrightText: 2026 Daniel Ramos (Capitain Jack)
# SPDX-License-Identifier: GPL-2.0-or-later
"""make-po.py PO_DIR: writes po/LANG/plasma_applet_org.sparky.stereo.lights.po for the ten languages from one table.

The names of OpenRGB's own tabs, buttons and settings ("SDK Server", "Start Server", "Profiles", "Settings", "Start at Login",
"Enable Start at Login", "Custom Arguments") are OpenRGB 1.0's own translations
(qt/i18n/OpenRGB_*.ts of the release_1.0 tag), so the panel and OpenRGB's window say the same words; LACT's words
("Default" for its profile without a name, temperature, fan) follow LACT 0.10.1's own lact-gui/i18n catalogues.
check: make-po.py --check PO_DIR POT: every msgid of the template has a translation in every language, every %N of the English
is in each translation, and no translation is the English text (names that stay the same are listed in SAME)."""
import os
import re
import sys

DOMAIN = "plasma_applet_org.sparky.stereo.lights"
LANGS = ["en", "pl", "pt_BR", "fr", "de", "es", "ja", "ko", "zh_CN", "zh_TW"]
PLURAL = {
    "en": "nplurals=2; plural=(n != 1);",
    "pl": "nplurals=3; plural=(n==1 ? 0 : n%10>=2 && n%10<=4 && (n%100<10 || n%100>=20) ? 1 : 2);",
    "pt_BR": "nplurals=2; plural=(n > 1);",
    "fr": "nplurals=2; plural=(n > 1);",
    "de": "nplurals=2; plural=(n != 1);",
    "es": "nplurals=2; plural=(n != 1);",
    "ja": "nplurals=1; plural=0;",
    "ko": "nplurals=1; plural=0;",
    "zh_CN": "nplurals=1; plural=0;",
    "zh_TW": "nplurals=1; plural=0;",
}
# (language, msgid) pairs whose translation is the English text on purpose: units, the "label: value" form and
# words those languages take from English (Hardware, General)
SAME = {(lang, msgid): True for msgid, langs in {
    "%1: %2": ["pl", "pt_BR", "de", "es", "ko"],
    "%1 °C": ["pl", "pt_BR", "de", "es", "ja", "ko", "zh_CN", "zh_TW"],
    "%1 % (%2 RPM)": ["es"],
    "%1 %": ["de", "es"],
    "%1 RPM": ["pt_BR", "es", "ja", "ko", "zh_CN", "zh_TW"],
    "%1 W": ["pl", "pt_BR", "de", "es", "ja", "ko", "zh_CN", "zh_TW"],
    "Hardware": ["pt_BR", "de", "es"],
    "General": ["es"],
}.items() for lang in langs}

T = {
    "Lights": {
        "pl": "Oświetlenie", "pt_BR": "Luzes", "fr": "Éclairage", "de": "Beleuchtung", "es": "Luces",
        "ja": "照明", "ko": "조명", "zh_CN": "灯光", "zh_TW": "燈光"},
    "Lights on": {
        "pl": "Oświetlenie włączone", "pt_BR": "Luzes acesas", "fr": "Éclairage allumé", "de": "Beleuchtung an",
        "es": "Luces encendidas", "ja": "点灯", "ko": "조명 켜기", "zh_CN": "开灯", "zh_TW": "開燈"},
    "On": {
        "pl": "Włączone", "pt_BR": "Acesas", "fr": "Allumé", "de": "An", "es": "Encendidas",
        "ja": "点灯中", "ko": "켜짐", "zh_CN": "已开灯", "zh_TW": "已開燈"},
    "On: %1": {
        "pl": "Włączone: %1", "pt_BR": "Acesas: %1", "fr": "Allumé : %1", "de": "An: %1", "es": "Encendidas: %1",
        "ja": "点灯中：%1", "ko": "켜짐: %1", "zh_CN": "已开灯：%1", "zh_TW": "已開燈：%1"},
    "Off": {
        "pl": "Wyłączone", "pt_BR": "Apagadas", "fr": "Éteint", "de": "Aus", "es": "Apagadas",
        "ja": "消灯中", "ko": "꺼짐", "zh_CN": "已关灯", "zh_TW": "已關燈"},
    "Profiles": {
        "pl": "Profile", "pt_BR": "Perfis", "fr": "Profils", "de": "Profile", "es": "Perfiles",
        "ja": "プロファイル", "ko": "프로파일", "zh_CN": "配置文件", "zh_TW": "配置文件"},
    "Profile: %1": {
        "pl": "Profil: %1", "pt_BR": "Perfil: %1", "fr": "Profil : %1", "de": "Profil: %1", "es": "Perfil: %1",
        "ja": "プロファイル：%1", "ko": "프로파일: %1", "zh_CN": "配置文件：%1", "zh_TW": "配置文件：%1"},
    "Start OpenRGB": {
        "pl": "Uruchom OpenRGB", "pt_BR": "Iniciar o OpenRGB", "fr": "Démarrer OpenRGB", "de": "OpenRGB starten",
        "es": "Iniciar OpenRGB", "ja": "OpenRGB を起動", "ko": "OpenRGB 시작", "zh_CN": "启动 OpenRGB", "zh_TW": "啟動 OpenRGB"},
    "Open OpenRGB": {
        "pl": "Otwórz OpenRGB", "pt_BR": "Abrir o OpenRGB", "fr": "Ouvrir OpenRGB", "de": "OpenRGB öffnen",
        "es": "Abrir OpenRGB", "ja": "OpenRGB を開く", "ko": "OpenRGB 열기", "zh_CN": "打开 OpenRGB", "zh_TW": "開啟 OpenRGB"},
    "Starting OpenRGB…": {
        "pl": "Uruchamianie OpenRGB…", "pt_BR": "Iniciando o OpenRGB…", "fr": "Démarrage d'OpenRGB…",
        "de": "OpenRGB wird gestartet …", "es": "Iniciando OpenRGB…", "ja": "OpenRGB を起動しています…",
        "ko": "OpenRGB를 시작하는 중…", "zh_CN": "正在启动 OpenRGB…", "zh_TW": "正在啟動 OpenRGB…"},
    "Connecting to OpenRGB…": {
        "pl": "Łączenie z OpenRGB…", "pt_BR": "Conectando ao OpenRGB…", "fr": "Connexion à OpenRGB…",
        "de": "Verbindung mit OpenRGB wird hergestellt …", "es": "Conectando con OpenRGB…", "ja": "OpenRGB に接続しています…",
        "ko": "OpenRGB에 연결하는 중…", "zh_CN": "正在连接 OpenRGB…", "zh_TW": "正在連線 OpenRGB…"},
    "OpenRGB is not running.": {
        "pl": "OpenRGB nie jest uruchomiony.", "pt_BR": "O OpenRGB não está em execução.",
        "fr": "OpenRGB n'est pas lancé.", "de": "OpenRGB läuft nicht.", "es": "OpenRGB no se está ejecutando.",
        "ja": "OpenRGB は実行されていません。", "ko": "OpenRGB가 실행되고 있지 않습니다.",
        "zh_CN": "OpenRGB 没有运行。", "zh_TW": "OpenRGB 沒有執行。"},
    "Start it to choose your lights here.": {
        "pl": "Uruchom go, aby wybierać tutaj oświetlenie.", "pt_BR": "Inicie-o para escolher suas luzes aqui.",
        "fr": "Démarrez-le pour choisir votre éclairage ici.", "de": "Starten Sie es, um Ihre Beleuchtung hier zu wählen.",
        "es": "Inícielo para elegir sus luces aquí.", "ja": "起動すると、ここで照明を選べます。",
        "ko": "시작하면 여기에서 조명을 고를 수 있습니다.", "zh_CN": "启动它，即可在这里选择灯光。", "zh_TW": "啟動它，即可在這裡選擇燈光。"},
    "OpenRGB is running without its SDK server.": {
        "pl": "OpenRGB działa bez Serwera SDK.", "pt_BR": "O OpenRGB está em execução sem o Servidor do SDK.",
        "fr": "OpenRGB fonctionne sans son SDK serveur.", "de": "OpenRGB läuft ohne seinen SDK Server.",
        "es": "OpenRGB se está ejecutando sin su Servidor del SDK.", "ja": "OpenRGB は SDKサーバー なしで実行されています。",
        "ko": "OpenRGB가 SDK 서버 없이 실행되고 있습니다.", "zh_CN": "OpenRGB 正在运行，但没有开启 SDK 服务器。",
        "zh_TW": "OpenRGB 正在執行，但沒有開啟 SDK 伺服器。"},
    "Start its server in OpenRGB's SDK Server tab, or open OpenRGB from its own icon by the clock.": {
        "pl": "Uruchom serwer na karcie Serwer SDK w OpenRGB albo otwórz OpenRGB z jego własnej ikony przy zegarze.",
        "pt_BR": "Inicie o servidor na aba Servidor do SDK do OpenRGB, ou abra o OpenRGB pelo próprio ícone dele ao lado do relógio.",
        "fr": "Démarrez le serveur dans l'onglet SDK serveur d'OpenRGB, ou ouvrez OpenRGB depuis sa propre icône près de l'horloge.",
        "de": "Starten Sie den Server im Reiter „SDK Server“ von OpenRGB, oder öffnen Sie OpenRGB über sein eigenes Symbol neben der Uhr.",
        "es": "Inicie el servidor en la pestaña Servidor del SDK de OpenRGB, o abra OpenRGB desde su propio icono junto al reloj.",
        "ja": "OpenRGB の「SDKサーバー」タブでサーバーをスタートするか、時計の横にある OpenRGB 自身のアイコンから開いてください。",
        "ko": "OpenRGB의 SDK 서버 탭에서 서버를 시작하거나, 시계 옆에 있는 OpenRGB 자체 아이콘에서 여십시오.",
        "zh_CN": "请在 OpenRGB 的“SDK 服务器”标签页中启动服务器，或从时钟旁 OpenRGB 自己的图标打开它。",
        "zh_TW": "請在 OpenRGB 的「SDK 伺服器」分頁中啟動伺服器，或從時鐘旁 OpenRGB 自己的圖示開啟它。"},
    "OpenRGB starts at login by its own setting “Enable Start at Login”, without its server. Add --server to “Custom Arguments” under “Start at Login” in OpenRGB's Settings tab; to start the server now, use Start Server in OpenRGB's SDK Server tab.": {
        "pl": "OpenRGB uruchamia się przy logowaniu dzięki własnemu ustawieniu „Włącz uruchamianie przy logowaniu”, bez swojego serwera. Dodaj --server do „Własne opcje” w sekcji „Start podczas logowania” na karcie Ustawienia w OpenRGB; aby uruchomić serwer teraz, użyj przycisku Uruchom serwer na karcie Serwer SDK w OpenRGB.",
        "pt_BR": "O OpenRGB inicia ao entrar na sessão pela própria configuração “Habilitar início ao fazer login”, sem o servidor dele. Adicione --server a “Argumentos personalizados” em “Iniciar com o usuário”, na aba Configurações do OpenRGB; para iniciar o servidor agora, use Iniciar servidor na aba Servidor do SDK do OpenRGB.",
        "fr": "OpenRGB démarre à l'ouverture de session par son propre réglage « Activer le démarrage à l'ouverture de la session », sans son serveur. Ajoutez --server à « Arguments personnalisés » sous « Démarrer à la connexion », dans l'onglet Paramètres d'OpenRGB ; pour démarrer le serveur maintenant, utilisez Démarrer le serveur dans l'onglet SDK serveur d'OpenRGB.",
        "de": "OpenRGB startet bei der Anmeldung über seine eigene Einstellung „Bei Anmeldung starten“, ohne seinen Server. Fügen Sie --server unter „Bei der Anmeldung starten“ zu „Benutzerdefinierte Argumente“ im Reiter „Einstellungen“ von OpenRGB hinzu; um den Server jetzt zu starten, verwenden Sie „Server starten“ im Reiter „SDK Server“ von OpenRGB.",
        "es": "OpenRGB se inicia al iniciar sesión por su propio ajuste «Habilitar inicio al iniciar sesión», sin su servidor. Añada --server a «Argumentos personalizados» en «Iniciar OpenRGB al iniciar sesión», en la pestaña Configuración de OpenRGB; para iniciar el servidor ahora, use Iniciar servidor en la pestaña Servidor del SDK de OpenRGB.",
        "ja": "OpenRGB は自身の設定「ログイン時に起動する」によってログイン時に起動していますが、サーバーは起動しません。OpenRGB の「設定」タブの「ログイン時に起動」にある「カスタム引数」に --server を追加してください。今すぐサーバーを起動するには、OpenRGB の「SDKサーバー」タブで「サーバースタート」を使ってください。",
        "ko": "OpenRGB는 자체 설정 '로그인 시 시작 활성화'로 로그인할 때 시작되지만 서버는 시작하지 않습니다. OpenRGB의 설정 탭에서 '로그인 시에 시작' 아래의 '사용자 인자'에 --server를 추가하십시오. 지금 서버를 시작하려면 OpenRGB의 SDK 서버 탭에서 서버 시작을 사용하십시오.",
        "zh_CN": "OpenRGB 通过其自身的设置“启用登录时启动”在登录时启动，但不启动其服务器。请在 OpenRGB“设置”标签页“登录时启动”下的“自定义参数”中添加 --server；要立即启动服务器，请使用 OpenRGB“SDK 服务器”标签页中的“启动服务器”。",
        "zh_TW": "OpenRGB 透過其自身的設定「启用登录时启动」在登入時啟動，但不啟動其伺服器。請在 OpenRGB「設置」分頁「登錄時開啟」下的「自訂參數」中加入 --server；要立即啟動伺服器，請使用 OpenRGB「SDK 伺服器」分頁中的「啟動伺服器」。"},
    "It is started by an autostart entry of this account, %1, which does not start its server. Add --server to that entry's command (System Settings, Autostart); to start the server now, use Start Server in OpenRGB's SDK Server tab.": {
        "pl": "Uruchamia go wpis samouruchamiania tego konta, %1, który nie uruchamia jego serwera. Dodaj --server do polecenia tego wpisu (Ustawienia systemowe, Samouruchamiane); aby uruchomić serwer teraz, użyj przycisku Uruchom serwer na karcie Serwer SDK w OpenRGB.",
        "pt_BR": "Ele é iniciado por uma entrada de inicialização automática desta conta, %1, que não inicia o servidor dele. Adicione --server ao comando dessa entrada (Configurações do sistema, Iniciar automaticamente); para iniciar o servidor agora, use Iniciar servidor na aba Servidor do SDK do OpenRGB.",
        "fr": "Il est lancé par une entrée de démarrage automatique de ce compte, %1, qui ne démarre pas son serveur. Ajoutez --server à la commande de cette entrée (Configuration du système, Démarrage automatique) ; pour démarrer le serveur maintenant, utilisez Démarrer le serveur dans l'onglet SDK serveur d'OpenRGB.",
        "de": "Es wird von einem Autostart-Eintrag dieses Kontos gestartet, %1, der seinen Server nicht startet. Fügen Sie --server zum Befehl dieses Eintrags hinzu (Systemeinstellungen, Autostart); um den Server jetzt zu starten, verwenden Sie „Server starten“ im Reiter „SDK Server“ von OpenRGB.",
        "es": "Lo inicia una entrada de inicio automático de esta cuenta, %1, que no inicia su servidor. Añada --server a la orden de esa entrada (Preferencias del sistema, Inicio automático); para iniciar el servidor ahora, use Iniciar servidor en la pestaña Servidor del SDK de OpenRGB.",
        "ja": "OpenRGB はこのアカウントの自動起動項目 %1 によって起動されていますが、その項目はサーバーを起動しません。その項目のコマンドに --server を追加してください（KDE システム設定、自動起動）。今すぐサーバーを起動するには、OpenRGB の「SDKサーバー」タブで「サーバースタート」を使ってください。",
        "ko": "이 계정의 자동 시작 항목 %1이(가) OpenRGB를 시작하지만 서버는 시작하지 않습니다. 해당 항목의 명령에 --server를 추가하십시오(시스템 설정, 자동 시작). 지금 서버를 시작하려면 OpenRGB의 SDK 서버 탭에서 서버 시작을 사용하십시오.",
        "zh_CN": "它由此帐户的自动启动条目 %1 启动，该条目不启动其服务器。请在该条目的命令中添加 --server（系统设置，自动启动）；要立即启动服务器，请使用 OpenRGB“SDK 服务器”标签页中的“启动服务器”。",
        "zh_TW": "它由此帳戶的自動啟動項目 %1 啟動，該項目不啟動其伺服器。請在該項目的指令中加入 --server（系統設定，自動啟動）；要立即啟動伺服器，請使用 OpenRGB「SDK 伺服器」分頁中的「啟動伺服器」。"},
    "OpenRGB is running without its SDK server. Open it from its own icon by the clock.": {
        "pl": "OpenRGB działa bez Serwera SDK. Otwórz go z jego własnej ikony przy zegarze.",
        "pt_BR": "O OpenRGB está em execução sem o Servidor do SDK. Abra-o pelo próprio ícone dele ao lado do relógio.",
        "fr": "OpenRGB fonctionne sans son SDK serveur. Ouvrez-le depuis sa propre icône près de l'horloge.",
        "de": "OpenRGB läuft ohne seinen SDK Server. Öffnen Sie es über sein eigenes Symbol neben der Uhr.",
        "es": "OpenRGB se está ejecutando sin su Servidor del SDK. Ábralo desde su propio icono junto al reloj.",
        "ja": "OpenRGB は SDKサーバー なしで実行されています。時計の横にある OpenRGB 自身のアイコンから開いてください。",
        "ko": "OpenRGB가 SDK 서버 없이 실행되고 있습니다. 시계 옆에 있는 OpenRGB 자체 아이콘에서 여십시오.",
        "zh_CN": "OpenRGB 正在运行，但没有开启 SDK 服务器。请从时钟旁 OpenRGB 自己的图标打开它。",
        "zh_TW": "OpenRGB 正在執行，但沒有開啟 SDK 伺服器。請從時鐘旁 OpenRGB 自己的圖示開啟它。"},
    "OpenRGB found no lights on this computer.": {
        "pl": "OpenRGB nie znalazł oświetlenia w tym komputerze.", "pt_BR": "O OpenRGB não encontrou luzes neste computador.",
        "fr": "OpenRGB n'a trouvé aucun éclairage sur cet ordinateur.", "de": "OpenRGB hat an diesem Computer keine Beleuchtung gefunden.",
        "es": "OpenRGB no encontró luces en este equipo.", "ja": "OpenRGB はこのコンピューターに照明を見つけませんでした。",
        "ko": "OpenRGB가 이 컴퓨터에서 조명을 찾지 못했습니다.", "zh_CN": "OpenRGB 在这台电脑上没有找到灯光。",
        "zh_TW": "OpenRGB 在這台電腦上沒有找到燈光。"},
    "Choose a profile to turn the lights on.": {
        "pl": "Wybierz profil, aby włączyć oświetlenie.", "pt_BR": "Escolha um perfil para acender as luzes.",
        "fr": "Choisissez un profil pour allumer l'éclairage.", "de": "Wählen Sie ein Profil, um die Beleuchtung einzuschalten.",
        "es": "Elija un perfil para encender las luces.", "ja": "点灯するにはプロファイルを選んでください。",
        "ko": "조명을 켜려면 프로파일을 고르십시오.", "zh_CN": "选择一个配置文件即可开灯。", "zh_TW": "選擇一個配置文件即可開燈。"},
    "No profiles saved in OpenRGB yet. Save one in OpenRGB to choose it here.": {
        "pl": "W OpenRGB nie zapisano jeszcze żadnego profilu. Zapisz go w OpenRGB, aby wybrać go tutaj.",
        "pt_BR": "Ainda não há perfis salvos no OpenRGB. Salve um no OpenRGB para escolhê-lo aqui.",
        "fr": "Aucun profil n'est encore enregistré dans OpenRGB. Enregistrez-en un dans OpenRGB pour le choisir ici.",
        "de": "In OpenRGB ist noch kein Profil gespeichert. Speichern Sie eines in OpenRGB, um es hier zu wählen.",
        "es": "Todavía no hay perfiles guardados en OpenRGB. Guarde uno en OpenRGB para elegirlo aquí.",
        "ja": "OpenRGB にはまだプロファイルが保存されていません。OpenRGB で保存すると、ここで選べます。",
        "ko": "OpenRGB에 저장된 프로파일이 아직 없습니다. OpenRGB에서 하나를 저장하면 여기에서 고를 수 있습니다.",
        "zh_CN": "OpenRGB 中还没有保存配置文件。在 OpenRGB 中保存一个，即可在这里选择。",
        "zh_TW": "OpenRGB 中還沒有儲存配置文件。在 OpenRGB 中儲存一個，即可在這裡選擇。"},
    "Something other than OpenRGB answers on port %1.": {
        "pl": "Na porcie %1 odpowiada coś innego niż OpenRGB.", "pt_BR": "Outro programa, não o OpenRGB, responde na porta %1.",
        "fr": "Un autre programme qu'OpenRGB répond sur le port %1.", "de": "Auf Port %1 antwortet etwas anderes als OpenRGB.",
        "es": "Otro programa que no es OpenRGB responde en el puerto %1.", "ja": "ポート %1 で応答しているのは OpenRGB ではありません。",
        "ko": "포트 %1에서 OpenRGB가 아닌 다른 프로그램이 응답합니다.", "zh_CN": "在端口 %1 上应答的不是 OpenRGB。",
        "zh_TW": "在連接埠 %1 上回應的不是 OpenRGB。"},
    "OpenRGB did not take the change (its answer: %1).": {
        "pl": "OpenRGB nie przyjął zmiany (odpowiedź: %1).", "pt_BR": "O OpenRGB não aceitou a mudança (resposta dele: %1).",
        "fr": "OpenRGB n'a pas accepté le changement (sa réponse : %1).", "de": "OpenRGB hat die Änderung nicht übernommen (Antwort: %1).",
        "es": "OpenRGB no aceptó el cambio (su respuesta: %1).", "ja": "OpenRGB は変更を受け付けませんでした（応答：%1）。",
        "ko": "OpenRGB가 변경을 받아들이지 않았습니다(응답: %1).", "zh_CN": "OpenRGB 没有接受这项更改（应答：%1）。",
        "zh_TW": "OpenRGB 沒有接受這項變更（回應：%1）。"},
    "OpenRGB could not be started.": {
        "pl": "Nie udało się uruchomić OpenRGB.", "pt_BR": "Não foi possível iniciar o OpenRGB.",
        "fr": "OpenRGB n'a pas pu être démarré.", "de": "OpenRGB konnte nicht gestartet werden.",
        "es": "No se pudo iniciar OpenRGB.", "ja": "OpenRGB を起動できませんでした。", "ko": "OpenRGB를 시작할 수 없습니다.",
        "zh_CN": "无法启动 OpenRGB。", "zh_TW": "無法啟動 OpenRGB。"},    "OpenRGB's SDK server is switched off.": {
        "pl": "Serwer SDK OpenRGB jest wyłączony.", "pt_BR": "O Servidor do SDK do OpenRGB está desligado.",
        "fr": "Le SDK serveur d'OpenRGB est désactivé.", "de": "Der SDK Server von OpenRGB ist ausgeschaltet.",
        "es": "El Servidor del SDK de OpenRGB está desactivado.", "ja": "OpenRGB の SDKサーバー はオフになっています。",
        "ko": "OpenRGB의 SDK 서버가 꺼져 있습니다.", "zh_CN": "OpenRGB 的 SDK 服务器已关闭。", "zh_TW": "OpenRGB 的 SDK 伺服器已關閉。"},
    "This entry reaches the lights only through it. Switch it on here and it starts with OpenRGB from then on; to start it now, use Start Server in OpenRGB's SDK Server tab.": {
        "pl": "Ten wpis dociera do oświetlenia tylko przez niego. Włącz go tutaj, a od tej pory będzie uruchamiany razem z OpenRGB; aby uruchomić go teraz, użyj przycisku Uruchom serwer na karcie Serwer SDK w OpenRGB.",
        "pt_BR": "Esta entrada alcança as luzes somente por meio dele. Ligue-o aqui e, a partir de então, ele inicia junto com o OpenRGB; para iniciá-lo agora, use Iniciar servidor na aba Servidor do SDK do OpenRGB.",
        "fr": "Cette entrée n'atteint l'éclairage que par lui. Activez-le ici et il démarrera désormais avec OpenRGB ; pour le démarrer maintenant, utilisez Démarrer le serveur dans l'onglet SDK serveur d'OpenRGB.",
        "de": "Dieser Eintrag erreicht die Beleuchtung nur über ihn. Schalten Sie ihn hier ein, dann startet er von nun an mit OpenRGB; um ihn jetzt zu starten, verwenden Sie „Server starten“ im Reiter „SDK Server“ von OpenRGB.",
        "es": "Esta entrada llega a las luces solo a través de él. Actívelo aquí y desde entonces se iniciará con OpenRGB; para iniciarlo ahora, use Iniciar servidor en la pestaña Servidor del SDK de OpenRGB.",
        "ja": "この項目は SDKサーバー を通してのみ照明を操作します。ここでオンにすると、以後 OpenRGB と一緒に起動します。今すぐ起動するには、OpenRGB の「SDKサーバー」タブで「サーバースタート」を使ってください。",
        "ko": "이 항목은 SDK 서버를 통해서만 조명에 접근합니다. 여기에서 켜면 이후 OpenRGB와 함께 시작됩니다. 지금 시작하려면 OpenRGB의 SDK 서버 탭에서 서버 시작을 사용하십시오.",
        "zh_CN": "此条目只能通过它控制灯光。在这里打开后，它从此随 OpenRGB 一起启动；要立即启动，请使用 OpenRGB“SDK 服务器”标签页中的“启动服务器”。",
        "zh_TW": "此項目只能透過它控制燈光。在這裡開啟後，它從此隨 OpenRGB 一起啟動；要立即啟動，請使用 OpenRGB「SDK 伺服器」分頁中的「啟動伺服器」。"},
    "Switch the server on": {
        "pl": "Włącz serwer", "pt_BR": "Ligar o servidor", "fr": "Activer le serveur", "de": "Server einschalten",
        "es": "Activar el servidor", "ja": "サーバーをオンにする", "ko": "서버 켜기", "zh_CN": "打开服务器", "zh_TW": "開啟伺服器"},
    "The lights at login could not be read from OpenRGB: %1": {
        "pl": "Nie udało się odczytać z OpenRGB oświetlenia przy logowaniu: %1",
        "pt_BR": "Não foi possível ler do OpenRGB as luzes ao entrar na sessão: %1",
        "fr": "L'éclairage à l'ouverture de session n'a pas pu être lu dans OpenRGB : %1",
        "de": "Die Beleuchtung bei der Anmeldung konnte nicht aus OpenRGB gelesen werden: %1",
        "es": "No se pudieron leer de OpenRGB las luces al iniciar sesión: %1",
        "ja": "ログイン時の照明を OpenRGB から読み取れませんでした：%1", "ko": "로그인 시 조명을 OpenRGB에서 읽을 수 없습니다: %1",
        "zh_CN": "无法从 OpenRGB 读取登录时的灯光：%1", "zh_TW": "無法從 OpenRGB 讀取登入時的燈光：%1"},
    "OpenRGB could not turn off: %1": {
        "pl": "OpenRGB nie mógł wyłączyć: %1", "pt_BR": "O OpenRGB não conseguiu apagar: %1",
        "fr": "OpenRGB n'a pas pu éteindre : %1", "de": "OpenRGB konnte nicht ausschalten: %1",
        "es": "OpenRGB no pudo apagar: %1", "ja": "OpenRGB が消灯できなかったもの：%1",
        "ko": "OpenRGB가 끄지 못한 장치: %1", "zh_CN": "OpenRGB 无法关闭：%1", "zh_TW": "OpenRGB 無法關閉：%1"},
    "The lights at login could not be set in OpenRGB: %1": {
        "pl": "Nie udało się ustawić w OpenRGB oświetlenia przy logowaniu: %1",
        "pt_BR": "Não foi possível definir no OpenRGB as luzes ao entrar na sessão: %1",
        "fr": "L'éclairage à l'ouverture de session n'a pas pu être réglé dans OpenRGB : %1",
        "de": "Die Beleuchtung bei der Anmeldung konnte in OpenRGB nicht eingestellt werden: %1",
        "es": "No se pudieron configurar en OpenRGB las luces al iniciar sesión: %1",
        "ja": "ログイン時の照明を OpenRGB に設定できませんでした：%1", "ko": "로그인 시 조명을 OpenRGB에 설정할 수 없습니다: %1",
        "zh_CN": "无法在 OpenRGB 中设置登录时的灯光：%1", "zh_TW": "無法在 OpenRGB 中設定登入時的燈光：%1"},
    "OpenRGB did not answer.": {
        "pl": "OpenRGB nie odpowiedział.", "pt_BR": "O OpenRGB não respondeu.", "fr": "OpenRGB n'a pas répondu.",
        "de": "OpenRGB hat nicht geantwortet.", "es": "OpenRGB no respondió.", "ja": "OpenRGB が応答しませんでした。",
        "ko": "OpenRGB가 응답하지 않았습니다.", "zh_CN": "OpenRGB 没有应答。", "zh_TW": "OpenRGB 沒有回應。"},
    "This OpenRGB cannot change its settings through its server.": {
        "pl": "Ta wersja OpenRGB nie może zmieniać swoich ustawień przez swój serwer.",
        "pt_BR": "Esta versão do OpenRGB não consegue mudar as configurações dele pelo servidor.",
        "fr": "Cette version d'OpenRGB ne peut pas modifier ses paramètres par son serveur.",
        "de": "Diese OpenRGB-Version kann ihre Einstellungen nicht über ihren Server ändern.",
        "es": "Esta versión de OpenRGB no puede cambiar su configuración a través de su servidor.",
        "ja": "この OpenRGB はサーバー経由で設定を変更できません。", "ko": "이 OpenRGB는 서버를 통해 설정을 바꿀 수 없습니다.",
        "zh_CN": "此版本的 OpenRGB 无法通过其服务器更改设置。", "zh_TW": "此版本的 OpenRGB 無法透過其伺服器變更設定。"},
    "OpenRGB did not allow this entry to change its settings.": {
        "pl": "OpenRGB nie pozwolił temu wpisowi zmienić swoich ustawień.",
        "pt_BR": "O OpenRGB não permitiu que esta entrada mudasse as configurações dele.",
        "fr": "OpenRGB n'a pas permis à cette entrée de modifier ses paramètres.",
        "de": "OpenRGB hat diesem Eintrag nicht erlaubt, seine Einstellungen zu ändern.",
        "es": "OpenRGB no permitió que esta entrada cambiara su configuración.",
        "ja": "OpenRGB はこの項目による設定の変更を許可しませんでした。", "ko": "OpenRGB가 이 항목의 설정 변경을 허용하지 않았습니다.",
        "zh_CN": "OpenRGB 不允许此条目更改其设置。", "zh_TW": "OpenRGB 不允許此項目變更其設定。"},
    "OpenRGB did not keep the change.": {
        "pl": "OpenRGB nie zachował zmiany.", "pt_BR": "O OpenRGB não manteve a mudança.", "fr": "OpenRGB n'a pas conservé le changement.",
        "de": "OpenRGB hat die Änderung nicht behalten.", "es": "OpenRGB no conservó el cambio.", "ja": "OpenRGB は変更を保持しませんでした。",
        "ko": "OpenRGB가 변경을 유지하지 않았습니다.", "zh_CN": "OpenRGB 没有保留这项更改。", "zh_TW": "OpenRGB 沒有保留這項變更。"},
    "Graphics card": {
        "pl": "Karta graficzna", "pt_BR": "Placa de vídeo", "fr": "Carte graphique", "de": "Grafikkarte", "es": "Tarjeta gráfica",
        "ja": "グラフィックカード", "ko": "그래픽 카드", "zh_CN": "显卡", "zh_TW": "顯示卡"},
    "Connecting to LACT's service…": {
        "pl": "Łączenie z usługą LACT…", "pt_BR": "Conectando ao serviço do LACT…", "fr": "Connexion au service de LACT…",
        "de": "Verbindung mit dem Dienst von LACT wird hergestellt …", "es": "Conectando con el servicio de LACT…",
        "ja": "LACT のサービスに接続しています…", "ko": "LACT 서비스에 연결하는 중…", "zh_CN": "正在连接 LACT 服务…", "zh_TW": "正在連線 LACT 服務…"},
    "LACT's service is not running.": {
        "pl": "Usługa LACT nie jest uruchomiona.", "pt_BR": "O serviço do LACT não está em execução.", "fr": "Le service de LACT n'est pas lancé.",
        "de": "Der Dienst von LACT läuft nicht.", "es": "El servicio de LACT no se está ejecutando.", "ja": "LACT のサービスは実行されていません。",
        "ko": "LACT 서비스가 실행되고 있지 않습니다.", "zh_CN": "LACT 服务没有运行。", "zh_TW": "LACT 服務沒有執行。"},
    "Start it to see your graphics card here. The system asks for an administrator's password.": {
        "pl": "Uruchom ją, aby widzieć tutaj kartę graficzną. System poprosi o hasło administratora.",
        "pt_BR": "Inicie-o para ver sua placa de vídeo aqui. O sistema pede a senha de um administrador.",
        "fr": "Démarrez-le pour voir votre carte graphique ici. Le système demande le mot de passe d'un administrateur.",
        "de": "Starten Sie ihn, um Ihre Grafikkarte hier zu sehen. Das System fragt nach dem Passwort eines Administrators.",
        "es": "Inícielo para ver su tarjeta gráfica aquí. El sistema pide la contraseña de un administrador.",
        "ja": "起動すると、ここでグラフィックカードを確認できます。システムが管理者のパスワードを求めます。",
        "ko": "시작하면 여기에서 그래픽 카드를 볼 수 있습니다. 시스템이 관리자 암호를 묻습니다.",
        "zh_CN": "启动它，即可在这里查看显卡。系统会要求输入管理员密码。", "zh_TW": "啟動它，即可在這裡查看顯示卡。系統會要求輸入管理員密碼。"},
    "Start LACT's service": {
        "pl": "Uruchom usługę LACT", "pt_BR": "Iniciar o serviço do LACT", "fr": "Démarrer le service de LACT", "de": "Dienst von LACT starten",
        "es": "Iniciar el servicio de LACT", "ja": "LACT のサービスを起動", "ko": "LACT 서비스 시작", "zh_CN": "启动 LACT 服务", "zh_TW": "啟動 LACT 服務"},
    "This account cannot reach LACT's service.": {
        "pl": "To konto nie ma dostępu do usługi LACT.", "pt_BR": "Esta conta não alcança o serviço do LACT.",
        "fr": "Ce compte ne peut pas joindre le service de LACT.", "de": "Dieses Konto erreicht den Dienst von LACT nicht.",
        "es": "Esta cuenta no puede llegar al servicio de LACT.", "ja": "このアカウントは LACT のサービスにアクセスできません。",
        "ko": "이 계정은 LACT 서비스에 접근할 수 없습니다.", "zh_CN": "此账户无法访问 LACT 服务。", "zh_TW": "此帳號無法存取 LACT 服務。"},
    "LACT's service answers the members of the group %1. An administrator can add this account to that group, or name another group in LACT's settings (/etc/lact/config.yaml, admin_group).": {
        "pl": "Usługa LACT odpowiada członkom grupy %1. Administrator może dodać to konto do tej grupy albo wskazać inną grupę w ustawieniach LACT (/etc/lact/config.yaml, admin_group).",
        "pt_BR": "O serviço do LACT responde aos membros do grupo %1. Um administrador pode adicionar esta conta a esse grupo, ou indicar outro grupo nas configurações do LACT (/etc/lact/config.yaml, admin_group).",
        "fr": "Le service de LACT répond aux membres du groupe %1. Un administrateur peut ajouter ce compte à ce groupe, ou indiquer un autre groupe dans les paramètres de LACT (/etc/lact/config.yaml, admin_group).",
        "de": "Der Dienst von LACT antwortet den Mitgliedern der Gruppe %1. Ein Administrator kann dieses Konto zu dieser Gruppe hinzufügen oder in den Einstellungen von LACT eine andere Gruppe angeben (/etc/lact/config.yaml, admin_group).",
        "es": "El servicio de LACT responde a los miembros del grupo %1. Un administrador puede añadir esta cuenta a ese grupo, o indicar otro grupo en la configuración de LACT (/etc/lact/config.yaml, admin_group).",
        "ja": "LACT のサービスはグループ %1 のメンバーに応答します。管理者がこのアカウントをそのグループに追加するか、LACT の設定（/etc/lact/config.yaml の admin_group）で別のグループを指定できます。",
        "ko": "LACT 서비스는 %1 그룹의 구성원에게 응답합니다. 관리자가 이 계정을 그 그룹에 추가하거나, LACT 설정(/etc/lact/config.yaml, admin_group)에서 다른 그룹을 지정할 수 있습니다.",
        "zh_CN": "LACT 服务只应答 %1 组的成员。管理员可以把此账户加入该组，或在 LACT 的设置（/etc/lact/config.yaml，admin_group）中指定其他组。",
        "zh_TW": "LACT 服務只回應 %1 群組的成員。管理員可以把此帳號加入該群組，或在 LACT 的設定（/etc/lact/config.yaml，admin_group）中指定其他群組。"},
    "LACT found no graphics card.": {
        "pl": "LACT nie znalazł karty graficznej.", "pt_BR": "O LACT não encontrou nenhuma placa de vídeo.",
        "fr": "LACT n'a trouvé aucune carte graphique.", "de": "LACT hat keine Grafikkarte gefunden.", "es": "LACT no encontró ninguna tarjeta gráfica.",
        "ja": "LACT はグラフィックカードを見つけませんでした。", "ko": "LACT가 그래픽 카드를 찾지 못했습니다.", "zh_CN": "LACT 没有找到显卡。", "zh_TW": "LACT 沒有找到顯示卡。"},
    "Open LACT": {
        "pl": "Otwórz LACT", "pt_BR": "Abrir o LACT", "fr": "Ouvrir LACT", "de": "LACT öffnen", "es": "Abrir LACT",
        "ja": "LACT を開く", "ko": "LACT 열기", "zh_CN": "打开 LACT", "zh_TW": "開啟 LACT"},
    "Temperature": {
        "pl": "Temperatura", "pt_BR": "Temperatura", "fr": "Température", "de": "Temperatur", "es": "Temperatura",
        "ja": "温度", "ko": "온도", "zh_CN": "温度", "zh_TW": "溫度"},
    "Fan": {
        "pl": "Wentylator", "pt_BR": "Ventoinha", "fr": "Ventilateur", "de": "Lüfter", "es": "Ventilador",
        "ja": "ファン", "ko": "팬", "zh_CN": "风扇", "zh_TW": "風扇"},
    "Power": {
        "pl": "Moc", "pt_BR": "Energia", "fr": "Puissance", "de": "Leistung", "es": "Potencia",
        "ja": "電力", "ko": "전력", "zh_CN": "功耗", "zh_TW": "功耗"},
    "%1: %2": {
        "pl": "%1: %2", "pt_BR": "%1: %2", "fr": "%1 : %2", "de": "%1: %2", "es": "%1: %2",
        "ja": "%1：%2", "ko": "%1: %2", "zh_CN": "%1：%2", "zh_TW": "%1：%2"},
    "%1 °C": {
        "pl": "%1 °C", "pt_BR": "%1 °C", "fr": "%1 °C", "de": "%1 °C", "es": "%1 °C",
        "ja": "%1 °C", "ko": "%1 °C", "zh_CN": "%1 °C", "zh_TW": "%1 °C"},
    "%1 % (%2 RPM)": {
        "pl": "%1% (%2 obr./min)", "pt_BR": "%1% (%2 RPM)", "fr": "%1 % (%2 tr/min)", "de": "%1 % (%2 U/min)",
        "es": "%1 % (%2 RPM)", "ja": "%1%（%2 RPM）", "ko": "%1% (%2 RPM)", "zh_CN": "%1%（%2 RPM）", "zh_TW": "%1%（%2 RPM）"},
    "%1 %": {
        "pl": "%1%", "pt_BR": "%1%", "fr": "%1 %", "de": "%1 %", "es": "%1 %",
        "ja": "%1%", "ko": "%1%", "zh_CN": "%1%", "zh_TW": "%1%"},
    "%1 RPM": {
        "pl": "%1 obr./min", "pt_BR": "%1 RPM", "fr": "%1 tr/min", "de": "%1 U/min", "es": "%1 RPM",
        "ja": "%1 RPM", "ko": "%1 RPM", "zh_CN": "%1 RPM", "zh_TW": "%1 RPM"},
    "%1 W of %2 W": {
        "pl": "%1 W z %2 W", "pt_BR": "%1 W de %2 W", "fr": "%1 W sur %2 W", "de": "%1 W von %2 W", "es": "%1 W de %2 W",
        "ja": "%1 W / %2 W", "ko": "%1 W / %2 W", "zh_CN": "%1 W / %2 W", "zh_TW": "%1 W / %2 W"},
    "%1 W": {
        "pl": "%1 W", "pt_BR": "%1 W", "fr": "%1 W", "de": "%1 W", "es": "%1 W",
        "ja": "%1 W", "ko": "%1 W", "zh_CN": "%1 W", "zh_TW": "%1 W"},
    "Default": {
        "pl": "Domyślne", "pt_BR": "Padrão", "fr": "Par défaut", "de": "Standard", "es": "Predeterminado",
        "ja": "デフォルト", "ko": "기본값", "zh_CN": "默认", "zh_TW": "預設"},
    "LACT switches profiles by its own rules. Choosing one here turns that off, as in LACT.": {
        "pl": "LACT przełącza profile według własnych reguł. Wybranie profilu tutaj wyłącza to, tak jak w LACT.",
        "pt_BR": "O LACT troca os perfis pelas regras dele. Escolher um aqui desliga isso, como no LACT.",
        "fr": "LACT bascule les profils selon ses propres règles. En choisir un ici désactive cela, comme dans LACT.",
        "de": "LACT schaltet Profile nach seinen eigenen Regeln um. Wenn Sie hier eines wählen, wird das ausgeschaltet, wie in LACT.",
        "es": "LACT conmuta los perfiles según sus propias reglas. Elegir uno aquí lo desactiva, como en LACT.",
        "ja": "LACT は独自のルールでプロファイルを切り替えます。ここで選ぶと、LACT と同じくその切り替えはオフになります。",
        "ko": "LACT가 자체 규칙에 따라 프로파일을 전환합니다. 여기에서 하나를 고르면 LACT에서처럼 그 전환이 꺼집니다.",
        "zh_CN": "LACT 按其自己的规则切换配置文件。在这里选择一个会关闭此功能，与在 LACT 中一样。",
        "zh_TW": "LACT 依其自己的規則切換配置文件。在這裡選擇一個會關閉此功能，與在 LACT 中一樣。"},
    "LACT's service refused the request.": {
        "pl": "Usługa LACT odrzuciła żądanie.", "pt_BR": "O serviço do LACT recusou o pedido.", "fr": "Le service de LACT a refusé la demande.",
        "de": "Der Dienst von LACT hat die Anfrage abgelehnt.", "es": "El servicio de LACT rechazó la solicitud.",
        "ja": "LACT のサービスが要求を拒否しました。", "ko": "LACT 서비스가 요청을 거부했습니다.", "zh_CN": "LACT 服务拒绝了请求。", "zh_TW": "LACT 服務拒絕了請求。"},
    "LACT's service could not be reached.": {
        "pl": "Nie udało się połączyć z usługą LACT.", "pt_BR": "Não foi possível alcançar o serviço do LACT.",
        "fr": "Le service de LACT n'a pas pu être joint.", "de": "Der Dienst von LACT war nicht erreichbar.", "es": "No se pudo llegar al servicio de LACT.",
        "ja": "LACT のサービスに接続できませんでした。", "ko": "LACT 서비스에 연결할 수 없습니다.", "zh_CN": "无法连接 LACT 服务。", "zh_TW": "無法連線 LACT 服務。"},
    "LACT's service gave an answer that could not be read.": {
        "pl": "Usługa LACT zwróciła odpowiedź, której nie można odczytać.", "pt_BR": "O serviço do LACT deu uma resposta que não pôde ser lida.",
        "fr": "Le service de LACT a donné une réponse illisible.", "de": "Der Dienst von LACT gab eine Antwort, die nicht gelesen werden konnte.",
        "es": "El servicio de LACT dio una respuesta que no se pudo leer.", "ja": "LACT のサービスの応答を読み取れませんでした。",
        "ko": "LACT 서비스의 응답을 읽을 수 없습니다.", "zh_CN": "无法读取 LACT 服务的应答。", "zh_TW": "無法讀取 LACT 服務的回應。"},
    "LACT's service could not be started.": {
        "pl": "Nie udało się uruchomić usługi LACT.", "pt_BR": "Não foi possível iniciar o serviço do LACT.",
        "fr": "Le service de LACT n'a pas pu être démarré.", "de": "Der Dienst von LACT konnte nicht gestartet werden.",
        "es": "No se pudo iniciar el servicio de LACT.", "ja": "LACT のサービスを起動できませんでした。", "ko": "LACT 서비스를 시작할 수 없습니다.",
        "zh_CN": "无法启动 LACT 服务。", "zh_TW": "無法啟動 LACT 服務。"},
    "LACT could not be started.": {
        "pl": "Nie udało się uruchomić LACT.", "pt_BR": "Não foi possível iniciar o LACT.", "fr": "LACT n'a pas pu être démarré.",
        "de": "LACT konnte nicht gestartet werden.", "es": "No se pudo iniciar LACT.", "ja": "LACT を起動できませんでした。",
        "ko": "LACT를 시작할 수 없습니다.", "zh_CN": "无法启动 LACT。", "zh_TW": "無法啟動 LACT。"},
    "LACT's service did not start. If an administrator's password was given, LACT's own log says why: journalctl -b -u lactd.service": {
        "pl": "Usługa LACT nie uruchomiła się. Jeśli podano hasło administratora, przyczynę podaje dziennik LACT: journalctl -b -u lactd.service",
        "pt_BR": "O serviço do LACT não iniciou. Se a senha de um administrador foi informada, o próprio registro do LACT diz por quê: journalctl -b -u lactd.service",
        "fr": "Le service de LACT n'a pas démarré. Si le mot de passe d'un administrateur a été saisi, le journal de LACT en donne la raison : journalctl -b -u lactd.service",
        "de": "Der Dienst von LACT ist nicht gestartet. Wurde das Passwort eines Administrators eingegeben, nennt das Protokoll von LACT den Grund: journalctl -b -u lactd.service",
        "es": "El servicio de LACT no se inició. Si se dio la contraseña de un administrador, el registro de LACT dice por qué: journalctl -b -u lactd.service",
        "ja": "LACT のサービスが起動しませんでした。管理者のパスワードを入力した場合は、LACT 自身のログに理由があります: journalctl -b -u lactd.service",
        "ko": "LACT 서비스가 시작되지 않았습니다. 관리자 암호를 입력했다면 LACT 자체 로그에 이유가 있습니다: journalctl -b -u lactd.service",
        "zh_CN": "LACT 服务未能启动。如果已输入管理员密码，LACT 自己的日志会说明原因：journalctl -b -u lactd.service",
        "zh_TW": "LACT 服務未能啟動。如果已輸入管理員密碼，LACT 自己的日誌會說明原因：journalctl -b -u lactd.service"},
    "OpenRGB ended right after it started.": {
        "pl": "OpenRGB zakończył działanie zaraz po uruchomieniu.", "pt_BR": "O OpenRGB foi encerrado logo depois de iniciar.",
        "fr": "OpenRGB s'est arrêté juste après son démarrage.", "de": "OpenRGB wurde gleich nach dem Start beendet.",
        "es": "OpenRGB se cerró justo después de iniciarse.", "ja": "OpenRGB は起動した直後に終了しました。",
        "ko": "OpenRGB가 시작한 직후 종료되었습니다.", "zh_CN": "OpenRGB 启动后随即退出。", "zh_TW": "OpenRGB 啟動後隨即結束。"},
    "Hardware": {
        "pl": "Sprzęt", "pt_BR": "Hardware", "fr": "Matériel", "de": "Hardware", "es": "Hardware",
        "ja": "ハードウェア", "ko": "하드웨어", "zh_CN": "硬件", "zh_TW": "硬體"},
    "General": {
        "pl": "Ogólne", "pt_BR": "Geral", "fr": "Général", "de": "Allgemein", "es": "General",
        "ja": "全般", "ko": "일반", "zh_CN": "常规", "zh_TW": "一般"},
    "System tray:": {
        "pl": "Zasobnik systemowy:", "pt_BR": "Bandeja do sistema:", "fr": "Boîte à miniatures :", "de": "Systemabschnitt:",
        "es": "Bandeja del sistema:", "ja": "システムトレイ:", "ko": "시스템 트레이:", "zh_CN": "系统托盘：", "zh_TW": "系統匣："},
    "One entry for each job (Lights, Graphics card)": {
        "pl": "Jeden wpis dla każdego zadania (Oświetlenie, Karta graficzna)", "pt_BR": "Uma entrada para cada função (Luzes, Placa de vídeo)",
        "fr": "Une entrée par tâche (Éclairage, Carte graphique)", "de": "Ein Eintrag für jede Aufgabe (Beleuchtung, Grafikkarte)",
        "es": "Una entrada para cada tarea (Luces, Tarjeta gráfica)", "ja": "役割ごとに一つの項目（照明、グラフィックカード）",
        "ko": "작업마다 한 항목 (조명, 그래픽 카드)", "zh_CN": "每项功能一个条目（灯光、显卡）", "zh_TW": "每項功能一個項目（燈光、顯示卡）"},
    "One Hardware entry with a section for each job": {
        "pl": "Jeden wpis Sprzęt z sekcją dla każdego zadania", "pt_BR": "Uma entrada Hardware com uma seção para cada função",
        "fr": "Une entrée Matériel avec une section par tâche", "de": "Ein Eintrag „Hardware“ mit einem Abschnitt für jede Aufgabe",
        "es": "Una entrada Hardware con una sección para cada tarea", "ja": "役割ごとのセクションを持つ一つの「ハードウェア」項目",
        "ko": "작업마다 구역이 있는 하나의 하드웨어 항목", "zh_CN": "一个“硬件”条目，每项功能一个分区", "zh_TW": "一個「硬體」項目，每項功能一個區段"},
    "OpenRGB's SDK server:": {
        "pl": "Serwer SDK OpenRGB:", "pt_BR": "Servidor do SDK do OpenRGB:", "fr": "SDK serveur d'OpenRGB :", "de": "SDK Server von OpenRGB:",
        "es": "Servidor del SDK de OpenRGB:", "ja": "OpenRGB の SDKサーバー:", "ko": "OpenRGB의 SDK 서버:", "zh_CN": "OpenRGB 的 SDK 服务器：",
        "zh_TW": "OpenRGB 的 SDK 伺服器："},
    "Start it with OpenRGB at login": {
        "pl": "Uruchamiaj go razem z OpenRGB przy logowaniu", "pt_BR": "Iniciá-lo junto com o OpenRGB ao entrar na sessão",
        "fr": "Le démarrer avec OpenRGB à l'ouverture de session", "de": "Bei der Anmeldung mit OpenRGB starten",
        "es": "Iniciarlo con OpenRGB al iniciar sesión", "ja": "ログイン時に OpenRGB と一緒に起動する", "ko": "로그인할 때 OpenRGB와 함께 시작",
        "zh_CN": "登录时随 OpenRGB 一起启动", "zh_TW": "登入時隨 OpenRGB 一起啟動"},
    "The Lights entry reaches the lights only through it, on this computer only.": {
        "pl": "Wpis Oświetlenie dociera do oświetlenia tylko przez niego, wyłącznie na tym komputerze.",
        "pt_BR": "A entrada Luzes alcança as luzes somente por meio dele, apenas neste computador.",
        "fr": "L'entrée Éclairage n'atteint l'éclairage que par lui, sur cet ordinateur uniquement.",
        "de": "Der Eintrag „Beleuchtung“ erreicht die Beleuchtung nur über ihn, nur auf diesem Computer.",
        "es": "La entrada Luces llega a las luces solo a través de él, únicamente en este equipo.",
        "ja": "「照明」項目はこのサーバーを通してのみ、このコンピューター上だけで照明を操作します。",
        "ko": "조명 항목은 이 서버를 통해서만, 이 컴퓨터에서만 조명에 접근합니다.",
        "zh_CN": "“灯光”条目只能通过它控制灯光，且仅限这台电脑。", "zh_TW": "「燈光」項目只能透過它控制燈光，且僅限這台電腦。"},
    "OpenRGB starts at login by its own setting “Enable Start at Login”, so this switch does not change how it starts: OpenRGB's “Custom Arguments” decide (--server starts the server).": {
        "pl": "OpenRGB uruchamia się przy logowaniu dzięki własnemu ustawieniu „Włącz uruchamianie przy logowaniu”, więc ten przełącznik nie zmienia sposobu jego uruchamiania: decydują „Własne opcje” OpenRGB (--server uruchamia serwer).",
        "pt_BR": "O OpenRGB inicia ao entrar na sessão pela própria configuração “Habilitar início ao fazer login”, então esta opção não muda como ele inicia: quem decide são os “Argumentos personalizados” do OpenRGB (--server inicia o servidor).",
        "fr": "OpenRGB démarre à l'ouverture de session par son propre réglage « Activer le démarrage à l'ouverture de la session » : cette case ne change donc pas son démarrage, ce sont ses « Arguments personnalisés » qui décident (--server démarre le serveur).",
        "de": "OpenRGB startet bei der Anmeldung über seine eigene Einstellung „Bei Anmeldung starten“, daher ändert dieser Schalter nicht, wie es startet: OpenRGBs „Benutzerdefinierte Argumente“ entscheiden (--server startet den Server).",
        "es": "OpenRGB se inicia al iniciar sesión por su propio ajuste «Habilitar inicio al iniciar sesión», así que esta opción no cambia cómo se inicia: deciden los «Argumentos personalizados» de OpenRGB (--server inicia el servidor).",
        "ja": "OpenRGB は自身の設定「ログイン時に起動する」によって起動するため、この設定は起動方法を変えません。OpenRGB の「カスタム引数」で決まります（--server でサーバーが起動します）。",
        "ko": "OpenRGB는 자체 설정 '로그인 시 시작 활성화'로 시작되므로, 이 설정은 시작 방식을 바꾸지 않습니다. OpenRGB의 '사용자 인자'가 결정합니다(--server는 서버를 시작합니다).",
        "zh_CN": "OpenRGB 通过其自身的设置“启用登录时启动”启动，因此此开关不会改变它的启动方式：由 OpenRGB 的“自定义参数”决定（--server 会启动服务器）。",
        "zh_TW": "OpenRGB 透過其自身的設定「启用登录时启动」啟動，因此此開關不會改變它的啟動方式：由 OpenRGB 的「自訂參數」決定（--server 會啟動伺服器）。"},
    "OpenRGB is started by an autostart entry of this account, %1, so this switch does not change how it starts: that entry's command decides (--server starts the server).": {
        "pl": "OpenRGB jest uruchamiany przez wpis samouruchamiania tego konta, %1, więc ten przełącznik nie zmienia sposobu jego uruchamiania: decyduje polecenie tego wpisu (--server uruchamia serwer).",
        "pt_BR": "O OpenRGB é iniciado por uma entrada de inicialização automática desta conta, %1, então esta opção não muda como ele inicia: quem decide é o comando dessa entrada (--server inicia o servidor).",
        "fr": "OpenRGB est lancé par une entrée de démarrage automatique de ce compte, %1 : cette case ne change donc pas son démarrage, c'est la commande de cette entrée qui décide (--server démarre le serveur).",
        "de": "OpenRGB wird von einem Autostart-Eintrag dieses Kontos gestartet, %1, daher ändert dieser Schalter nicht, wie es startet: Der Befehl dieses Eintrags entscheidet (--server startet den Server).",
        "es": "OpenRGB lo inicia una entrada de inicio automático de esta cuenta, %1, así que esta opción no cambia cómo se inicia: decide la orden de esa entrada (--server inicia el servidor).",
        "ja": "OpenRGB はこのアカウントの自動起動項目 %1 によって起動されるため、この設定は起動方法を変えません。その項目のコマンドで決まります（--server でサーバーが起動します）。",
        "ko": "OpenRGB는 이 계정의 자동 시작 항목 %1에 의해 시작되므로, 이 설정은 시작 방식을 바꾸지 않습니다. 해당 항목의 명령이 결정합니다(--server는 서버를 시작합니다).",
        "zh_CN": "OpenRGB 由此帐户的自动启动条目 %1 启动，因此此开关不会改变它的启动方式：由该条目的命令决定（--server 会启动服务器）。",
        "zh_TW": "OpenRGB 由此帳戶的自動啟動項目 %1 啟動，因此此開關不會改變它的啟動方式：由該項目的指令決定（--server 會啟動伺服器）。"},
    "Lights at login:": {
        "pl": "Oświetlenie przy logowaniu:", "pt_BR": "Luzes ao entrar na sessão:", "fr": "Éclairage à l'ouverture de session :",
        "de": "Beleuchtung bei der Anmeldung:", "es": "Luces al iniciar sesión:", "ja": "ログイン時の照明:", "ko": "로그인 시 조명:",
        "zh_CN": "登录时的灯光：", "zh_TW": "登入時的燈光："},
    "As they were when the session ended": {
        "pl": "Tak jak przy zakończeniu sesji", "pt_BR": "Como estavam quando a sessão terminou", "fr": "Comme à la fin de la session",
        "de": "Wie am Ende der Sitzung", "es": "Como estaban al terminar la sesión", "ja": "セッション終了時のまま",
        "ko": "세션이 끝났을 때 그대로", "zh_CN": "保持会话结束时的状态", "zh_TW": "保持工作階段結束時的狀態"},
    "As OpenRGB's own setting “%1” says": {
        "pl": "Zgodnie z ustawieniem OpenRGB „%1”", "pt_BR": "Conforme a configuração do próprio OpenRGB “%1”",
        "fr": "Selon le paramètre « %1 » d'OpenRGB", "de": "Wie die OpenRGB-Einstellung „%1“ es vorgibt",
        "es": "Según el ajuste propio de OpenRGB «%1»", "ja": "OpenRGB 自身の設定「%1」に従う", "ko": "OpenRGB 자체 설정 “%1”에 따름",
        "zh_CN": "按 OpenRGB 自己的设置“%1”", "zh_TW": "依 OpenRGB 自己的設定「%1」"},
    # OpenRGB 1.0's own translations of its setting (qt/i18n/OpenRGB_*.ts; its zh_TW catalogue has the simplified text)
    "Load Profile on Open": {
        "pl": "Wczytaj profil przy otwieraniu", "pt_BR": "Carregar Perfil ao Abrir", "fr": "Charger le profil à l'ouverture",
        "de": "Profil beim Öffnen laden", "es": "Cargar perfil al abrir", "ja": "開くときにプロファイルを読み込む",
        "ko": "열기 시 프로필 불러오기", "zh_CN": "在打开时加载配置文件", "zh_TW": "在打开时加载配置文件"},
}

# plural entries: msgid, msgid_plural, translations per language as a list of forms
P = {
    ("OpenRGB, %1 device", "OpenRGB, %1 devices"): {
        "pl": ["OpenRGB, %1 urządzenie", "OpenRGB, %1 urządzenia", "OpenRGB, %1 urządzeń"],
        "pt_BR": ["OpenRGB, %1 dispositivo", "OpenRGB, %1 dispositivos"],
        "fr": ["OpenRGB, %1 périphérique", "OpenRGB, %1 périphériques"],
        "de": ["OpenRGB, %1 Gerät", "OpenRGB, %1 Geräte"],
        "es": ["OpenRGB, %1 dispositivo", "OpenRGB, %1 dispositivos"],
        "ja": ["OpenRGB、%1 台のデバイス"], "ko": ["OpenRGB, 장치 %1개"],
        "zh_CN": ["OpenRGB，%1 个设备"], "zh_TW": ["OpenRGB，%1 個裝置"]},
}


def esc(s):
    return s.replace("\\", "\\\\").replace('"', '\\"')


def write(po_dir):
    for lang in LANGS:
        os.makedirs(os.path.join(po_dir, lang), exist_ok=True)
        out = ['msgid ""', 'msgstr ""', '"Project-Id-Version: %s\\n"' % DOMAIN, '"Language: %s\\n"' % lang,
               '"MIME-Version: 1.0\\n"', '"Content-Type: text/plain; charset=UTF-8\\n"',
               '"Content-Transfer-Encoding: 8bit\\n"', '"Plural-Forms: %s\\n"' % PLURAL[lang], ""]
        for msgid, tr in T.items():
            out += ['msgid "%s"' % esc(msgid), 'msgstr "%s"' % esc(msgid if lang == "en" else tr[lang]), ""]
        for (one, many), tr in P.items():
            out += ['msgid "%s"' % esc(one), 'msgid_plural "%s"' % esc(many)]
            forms = [one, many] if lang == "en" else tr[lang]
            n = int(re.search(r"nplurals=(\d)", PLURAL[lang]).group(1))
            assert len(forms) == n, (lang, one, forms)
            out += ['msgstr[%d] "%s"' % (i, esc(f)) for i, f in enumerate(forms)] + [""]
        with open(os.path.join(po_dir, lang, DOMAIN + ".po"), "w", encoding="utf-8") as f:
            f.write("\n".join(out))


def pot_ids(pot):
    text = open(pot, encoding="utf-8").read()
    ids = set()
    for block in text.split("\n\n"):
        # xgettext wraps a long msgid: 'msgid ""' and then one quoted line per piece
        m = re.search(r'^msgid "(.*)"\n((?:".*"\n?)*)', block, re.M)
        if not m:
            continue
        msgid = m.group(1) + "".join(re.findall(r'^"(.*)"$', m.group(2), re.M))
        if msgid:
            ids.add(msgid.replace('\\"', '"').replace("\\\\", "\\"))
    return ids


def check(po_dir, pot):
    bad = 0
    known = set(T) | {one for one, _ in P}
    for msgid in sorted(pot_ids(pot)):
        if msgid not in known:
            print("MISSING in table:", msgid)
            bad += 1
    for msgid, tr in T.items():
        args = sorted(re.findall(r"%\d", msgid))
        for lang in LANGS[1:]:
            if sorted(re.findall(r"%\d", tr[lang])) != args:
                print("ARGS", lang, msgid)
                bad += 1
            if tr[lang] == msgid and not SAME.get((lang, msgid), False):
                print("SAME AS ENGLISH", lang, msgid)
                bad += 1
    for lang in LANGS:
        if not os.path.exists(os.path.join(po_dir, lang, DOMAIN + ".po")):
            print("NO CATALOGUE", lang)
            bad += 1
    print("checked %d template strings, %d table strings, %d languages: %d problems" % (len(pot_ids(pot)), len(known), len(LANGS), bad))
    return bad


if __name__ == "__main__":
    if sys.argv[1] == "--check":
        sys.exit(1 if check(sys.argv[2], sys.argv[3]) else 0)
    write(sys.argv[1])
