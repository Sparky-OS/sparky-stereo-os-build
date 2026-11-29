#!/usr/bin/python3
# order990-po.py KDECONNECT_SRC BLUEDEVIL_SRC OUT_DIR: the edition's catalogue entries for queue row 990 (a pairing only by
# a person's choice; requests that say who asks and what accepting grants), in the nine languages besides English, added to
# the catalogues of KDE Connect 26.04.3 (core, kded, cli, app) and bluedevil 6.7.4, written as two patches:
# OUT_DIR/kdeconnect-order990.po.patch and OUT_DIR/bluedevil-order990.po.patch (paths relative to each source's root).
# A message already in a catalogue is left as it is. Each catalogue's own terms are kept: pt_BR "emparelhar", fr "associer",
# es "vincular" (the app's button says "Emparejar", as its other buttons do).
import difflib
import os
import shutil
import sys
import tempfile

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import po_entries  # noqa: E402

LANGS = ["pl", "pt_BR", "fr", "de", "es", "ja", "ko", "zh_CN", "zh_TW"]
KDC, BLUEDEVIL, OUT = sys.argv[1:4]

T = {}  # (catalogue, ctxt, msgid) -> {lang: msgstr}


def add(cat, ctxt, msgid, comment, **tr):
    assert sorted(tr) == sorted(LANGS), (msgid, sorted(tr))
    T[(cat, ctxt, msgid, comment)] = tr


add("kdeconnect-core", "@info %1 is the reason Qt Bluetooth gives",
    "The Bluetooth connection could not be made, or the pairing was declined on the other device: %1",
    "core/backends/bluetooth/bluetoothlinkprovider.cpp",
    pl="Nie udało się nawiązać połączenia Bluetooth albo parowanie zostało odrzucone na drugim urządzeniu: %1",
    pt_BR="Não foi possível fazer a conexão Bluetooth, ou o emparelhamento foi recusado no outro dispositivo: %1",
    fr="La connexion Bluetooth n’a pas pu être établie, ou l’association a été refusée sur l’autre périphérique : %1",
    de="Die Bluetooth-Verbindung konnte nicht hergestellt werden, oder die Kopplung wurde auf dem anderen Gerät abgelehnt: %1",
    es="No se pudo establecer la conexión Bluetooth, o la vinculación se rechazó en el otro dispositivo: %1",
    ja="Bluetooth 接続を確立できなかったか、相手のデバイスでペアリングが拒否されました: %1",
    ko="블루투스 연결을 만들 수 없거나 상대 장치에서 페어링이 거부되었습니다: %1",
    zh_CN="无法建立蓝牙连接，或者另一台设备拒绝了配对：%1",
    zh_TW="無法建立藍牙連線，或者另一台裝置拒絕了配對：%1")
add("kdeconnect-core", None, "Bluetooth is turned off in KDE Connect.", "core/daemon.cpp, core/backends/bluetooth/bluetoothlinkprovider.cpp",
    pl="Bluetooth jest wyłączony w KDE Connect.",
    pt_BR="O Bluetooth está desligado no KDE Connect.",
    fr="Le Bluetooth est désactivé dans KDE Connect.",
    de="Bluetooth ist in KDE Connect ausgeschaltet.",
    es="Bluetooth está desactivado en KDE Connect.",
    ja="KDE Connect で Bluetooth がオフになっています。",
    ko="KDE Connect에서 블루투스가 꺼져 있습니다.",
    zh_CN="KDE Connect 中的蓝牙已关闭。",
    zh_TW="KDE Connect 中的藍牙已關閉。")
add("kdeconnect-core", None, "No Bluetooth device at %1 offering KDE Connect was found nearby.",
    "core/backends/bluetooth/bluetoothlinkprovider.cpp",
    pl="W pobliżu nie znaleziono urządzenia Bluetooth %1 oferującego KDE Connect.",
    pt_BR="Nenhum dispositivo Bluetooth em %1 oferecendo o KDE Connect foi encontrado por perto.",
    fr="Aucun périphérique Bluetooth à l’adresse %1 proposant KDE Connect n’a été trouvé à proximité.",
    de="In der Nähe wurde kein Bluetooth-Gerät mit der Adresse %1 gefunden, das KDE Connect anbietet.",
    es="No se encontró cerca ningún dispositivo Bluetooth en %1 que ofrezca KDE Connect.",
    ja="KDE Connect を提供する Bluetooth デバイス %1 が近くに見つかりませんでした。",
    ko="근처에서 KDE Connect를 제공하는 블루투스 장치 %1을(를) 찾지 못했습니다.",
    zh_CN="附近没有找到提供 KDE Connect 的蓝牙设备 %1。",
    zh_TW="附近沒有找到提供 KDE Connect 的藍牙裝置 %1。")
add("kdeconnect-core", None, "KDE Connect's Bluetooth is still starting; try again in a moment.",
    "core/backends/bluetooth/asynclinkprovider.cpp",
    pl="Bluetooth w KDE Connect jeszcze się uruchamia; spróbuj ponownie za chwilę.",
    pt_BR="O Bluetooth do KDE Connect ainda está iniciando; tente novamente em instantes.",
    fr="Le Bluetooth de KDE Connect est encore en cours de démarrage ; réessayez dans un instant.",
    de="Bluetooth in KDE Connect startet noch; versuchen Sie es gleich noch einmal.",
    es="El Bluetooth de KDE Connect todavía se está iniciando; inténtelo de nuevo en un momento.",
    ja="KDE Connect の Bluetooth はまだ起動中です。少し待ってからもう一度お試しください。",
    ko="KDE Connect의 블루투스가 아직 시작 중입니다. 잠시 후 다시 시도하십시오.",
    zh_CN="KDE Connect 的蓝牙仍在启动；请稍后再试。",
    zh_TW="KDE Connect 的藍牙仍在啟動；請稍後再試。")
add("kdeconnect-core", "@title %1 is a device name or a Bluetooth address", "Pairing with %1 failed", "core/daemon.cpp",
    pl="Parowanie z %1 nie powiodło się",
    pt_BR="O emparelhamento com %1 falhou",
    fr="L’association avec %1 a échoué",
    de="Kopplung mit %1 fehlgeschlagen",
    es="Falló la vinculación con %1",
    ja="%1 とのペアリングに失敗しました",
    ko="%1과(와) 페어링하지 못했습니다",
    zh_CN="与 %1 配对失败",
    zh_TW="與 %1 配對失敗")
add("kdeconnect-core", None, "This KDE Connect has no Bluetooth support.", "core/daemon.cpp",
    pl="Ta wersja KDE Connect nie obsługuje Bluetooth.",
    pt_BR="Este KDE Connect não tem suporte a Bluetooth.",
    fr="Ce KDE Connect ne prend pas en charge le Bluetooth.",
    de="Dieses KDE Connect unterstützt kein Bluetooth.",
    es="Este KDE Connect no es compatible con Bluetooth.",
    ja="この KDE Connect は Bluetooth に対応していません。",
    ko="이 KDE Connect는 블루투스를 지원하지 않습니다.",
    zh_CN="此 KDE Connect 不支持蓝牙。",
    zh_TW="此 KDE Connect 不支援藍牙。")

GRANTS = dict(
    pl="Akceptacja pozwala urządzeniu %1 korzystać z funkcji KDE Connect na tym komputerze, takich jak pliki, schowek, powiadomienia i zdalne sterowanie; każdą z nich można wyłączyć w ustawieniach KDE Connect dla tego urządzenia.",
    pt_BR="Aceitar permite que %1 use os recursos do KDE Connect com este computador, como arquivos, a área de transferência, notificações e entrada remota; você pode desligar cada um nas configurações do KDE Connect para este dispositivo.",
    fr="Accepter permet à %1 d’utiliser les fonctionnalités de KDE Connect avec cet ordinateur, comme les fichiers, le presse-papiers, les notifications et la saisie à distance ; vous pouvez désactiver chacune d’elles dans les paramètres de KDE Connect pour ce périphérique.",
    de="Wenn Sie annehmen, kann %1 die Funktionen von KDE Connect mit diesem Rechner nutzen, etwa Dateien, die Zwischenablage, Benachrichtigungen und Fernsteuerung; jede davon lässt sich in den Einstellungen von KDE Connect für dieses Gerät abschalten.",
    es="Aceptar permite que %1 use las funciones de KDE Connect con este equipo, como archivos, el portapapeles, las notificaciones y la entrada remota; puede desactivar cada una en la configuración de KDE Connect para este dispositivo.",
    ja="承認すると、%1 はこのコンピューターで KDE Connect の機能（ファイル、クリップボード、通知、リモート入力など）を使えるようになります。各機能はこのデバイスの KDE Connect 設定でオフにできます。",
    ko="수락하면 %1이(가) 이 컴퓨터에서 파일, 클립보드, 알림, 원격 입력 같은 KDE Connect 기능을 사용할 수 있습니다. 각 기능은 이 장치의 KDE Connect 설정에서 끌 수 있습니다.",
    zh_CN="接受后，%1 可以在这台计算机上使用 KDE Connect 的功能，例如文件、剪贴板、通知和远程输入；每项功能都可以在 KDE Connect 中此设备的设置里关闭。",
    zh_TW="接受後，%1 可以在這台電腦上使用 KDE Connect 的功能，例如檔案、剪貼簿、通知和遠端輸入；每項功能都可以在 KDE Connect 中此裝置的設定裡關閉。")
# The first two lines are the catalogue's own translation of "Pairing request from %1\nKey: %2"; filled in below.
KDED_ID = ("Pairing request from %1\nKey: %2\nAccepting lets %1 use KDE Connect's features with this computer, such as files, "
           "the clipboard, notifications and remote input; you can turn each one off in KDE Connect's settings for this device.")

add("kdeconnect-cli", None, "List the Bluetooth devices nearby that offer KDE Connect and are not connected (address and name)",
    "cli/kdeconnect-cli.cpp",
    pl="Wyświetl pobliskie urządzenia Bluetooth oferujące KDE Connect, które nie są połączone (adres i nazwa)",
    pt_BR="Listar os dispositivos Bluetooth por perto que oferecem o KDE Connect e não estão conectados (endereço e nome)",
    fr="Lister les périphériques Bluetooth à proximité qui proposent KDE Connect et ne sont pas connectés (adresse et nom)",
    de="Bluetooth-Geräte in der Nähe auflisten, die KDE Connect anbieten und nicht verbunden sind (Adresse und Name)",
    es="Listar los dispositivos Bluetooth cercanos que ofrecen KDE Connect y no están conectados (dirección y nombre)",
    ja="KDE Connect を提供していて接続されていない近くの Bluetooth デバイスを一覧表示（アドレスと名前）",
    ko="KDE Connect를 제공하지만 연결되지 않은 근처의 블루투스 장치 목록 표시(주소와 이름)",
    zh_CN="列出附近提供 KDE Connect 且未连接的蓝牙设备（地址和名称）",
    zh_TW="列出附近提供 KDE Connect 且未連線的藍牙裝置（位址和名稱）")
add("kdeconnect-cli", None, "Pair with the Bluetooth device at this address: Bluetooth and then KDE Connect ask both people to confirm",
    "cli/kdeconnect-cli.cpp",
    pl="Sparuj z urządzeniem Bluetooth o tym adresie: najpierw Bluetooth, potem KDE Connect prosi obie osoby o potwierdzenie",
    pt_BR="Emparelhar com o dispositivo Bluetooth neste endereço: o Bluetooth e depois o KDE Connect pedem confirmação às duas pessoas",
    fr="Associer au périphérique Bluetooth à cette adresse : le Bluetooth puis KDE Connect demandent une confirmation aux deux personnes",
    de="Mit dem Bluetooth-Gerät unter dieser Adresse koppeln: erst Bluetooth, dann KDE Connect bitten beide Personen um Bestätigung",
    es="Vincular con el dispositivo Bluetooth en esta dirección: Bluetooth y después KDE Connect piden confirmación a ambas personas",
    ja="このアドレスの Bluetooth デバイスとペアリング: まず Bluetooth、次に KDE Connect が双方の人に確認を求めます",
    ko="이 주소의 블루투스 장치와 페어링: 먼저 블루투스가, 그다음 KDE Connect가 양쪽 사람에게 확인을 요청합니다",
    zh_CN="与此地址的蓝牙设备配对：先由蓝牙、再由 KDE Connect 请双方确认",
    zh_TW="與此位址的藍牙裝置配對：先由藍牙、再由 KDE Connect 請雙方確認")
add("kdeconnect-cli", None, "address", "cli/kdeconnect-cli.cpp",
    pl="adres", pt_BR="endereço", fr="adresse", de="Adresse", es="dirección", ja="アドレス", ko="주소", zh_CN="地址", zh_TW="位址")
add("kdeconnect-cli", None, "No Bluetooth devices offering KDE Connect found nearby", "cli/kdeconnect-cli.cpp",
    pl="W pobliżu nie znaleziono urządzeń Bluetooth oferujących KDE Connect",
    pt_BR="Nenhum dispositivo Bluetooth oferecendo o KDE Connect foi encontrado por perto",
    fr="Aucun périphérique Bluetooth proposant KDE Connect trouvé à proximité",
    de="Keine Bluetooth-Geräte in der Nähe gefunden, die KDE Connect anbieten",
    es="No se encontraron cerca dispositivos Bluetooth que ofrezcan KDE Connect",
    ja="KDE Connect を提供する Bluetooth デバイスが近くに見つかりません",
    ko="근처에서 KDE Connect를 제공하는 블루투스 장치를 찾지 못했습니다",
    zh_CN="附近没有找到提供 KDE Connect 的蓝牙设备",
    zh_TW="附近沒有找到提供 KDE Connect 的藍牙裝置")
add("kdeconnect-cli", None,
    "Connecting to %1: confirm the Bluetooth pairing on both devices, then accept KDE Connect's pairing request on the other device.",
    "cli/kdeconnect-cli.cpp",
    pl="Łączenie z %1: potwierdź parowanie Bluetooth na obu urządzeniach, a potem zaakceptuj prośbę KDE Connect o sparowanie na drugim urządzeniu.",
    pt_BR="Conectando a %1: confirme o emparelhamento Bluetooth nos dois dispositivos e depois aceite a solicitação de emparelhamento do KDE Connect no outro dispositivo.",
    fr="Connexion à %1 : confirmez l’association Bluetooth sur les deux périphériques, puis acceptez la demande d’association de KDE Connect sur l’autre périphérique.",
    de="Verbindung zu %1: Bestätigen Sie die Bluetooth-Kopplung auf beiden Geräten und nehmen Sie dann die Kopplungsanfrage von KDE Connect auf dem anderen Gerät an.",
    es="Conectando con %1: confirme la vinculación Bluetooth en ambos dispositivos y después acepte la solicitud de vinculación de KDE Connect en el otro dispositivo.",
    ja="%1 に接続しています: 両方のデバイスで Bluetooth のペアリングを確認し、次に相手のデバイスで KDE Connect のペアリング要求を承認してください。",
    ko="%1에 연결하는 중: 두 장치에서 블루투스 페어링을 확인한 다음 상대 장치에서 KDE Connect 페어링 요청을 수락하십시오.",
    zh_CN="正在连接到 %1：请在两台设备上确认蓝牙配对，然后在另一台设备上接受 KDE Connect 的配对请求。",
    zh_TW="正在連線到 %1：請在兩台裝置上確認藍牙配對，然後在另一台裝置上接受 KDE Connect 的配對請求。")

add("kdeconnect-app", None, "Nearby over Bluetooth", "app/qml/Main.qml",
    pl="W pobliżu przez Bluetooth", pt_BR="Por perto via Bluetooth", fr="À proximité par Bluetooth",
    de="In der Nähe über Bluetooth", es="Cerca por Bluetooth", ja="近くの Bluetooth デバイス", ko="근처의 블루투스 장치",
    zh_CN="附近的蓝牙设备", zh_TW="附近的藍牙裝置")
add("kdeconnect-app", None, "Not connected until you pair", "app/qml/Main.qml",
    pl="Niepołączone, dopóki nie sparujesz", pt_BR="Não conectado até você emparelhar", fr="Non connecté tant que vous n’associez pas",
    de="Nicht verbunden, bis Sie koppeln", es="No conectado hasta que empareje", ja="ペアリングするまで接続しません",
    ko="페어링할 때까지 연결되지 않음", zh_CN="配对前不会连接", zh_TW="配對前不會連線")
add("kdeconnect-app", "@action:button pair with a Bluetooth device", "Pair", "app/qml/Main.qml",
    pl="Sparuj", pt_BR="Emparelhar", fr="Associer", de="Koppeln", es="Emparejar", ja="ペアリング", ko="페어링", zh_CN="配对", zh_TW="配對")
add("kdeconnect-app", None, "Confirm the Bluetooth pairing on both devices, then accept KDE Connect's request on %1.", "app/qml/Main.qml",
    pl="Potwierdź parowanie Bluetooth na obu urządzeniach, a potem zaakceptuj prośbę KDE Connect na %1.",
    pt_BR="Confirme o emparelhamento Bluetooth nos dois dispositivos e depois aceite a solicitação do KDE Connect em %1.",
    fr="Confirmez l’association Bluetooth sur les deux périphériques, puis acceptez la demande de KDE Connect sur %1.",
    de="Bestätigen Sie die Bluetooth-Kopplung auf beiden Geräten und nehmen Sie dann die Anfrage von KDE Connect auf %1 an.",
    es="Confirme el emparejamiento Bluetooth en ambos dispositivos y después acepte la solicitud de KDE Connect en %1.",
    ja="両方のデバイスで Bluetooth のペアリングを確認し、次に %1 で KDE Connect の要求を承認してください。",
    ko="두 장치에서 블루투스 페어링을 확인한 다음 %1에서 KDE Connect 요청을 수락하십시오.",
    zh_CN="请在两台设备上确认蓝牙配对，然后在 %1 上接受 KDE Connect 的请求。",
    zh_TW="請在兩台裝置上確認藍牙配對，然後在 %1 上接受 KDE Connect 的請求。")

add("bluedevil", "@label %1 is the name of a Bluetooth device", "KDE Connect on “%1” asks to pair", "src/kded/helpers/requestconfirmation.cpp",
    pl="KDE Connect na „%1” prosi o sparowanie", pt_BR="O KDE Connect em “%1” pede para emparelhar",
    fr="KDE Connect sur « %1 » demande une association", de="KDE Connect auf „%1“ möchte koppeln",
    es="KDE Connect en «%1» pide vincularse", ja="“%1” の KDE Connect がペアリングを求めています",
    ko="“%1”의 KDE Connect가 페어링을 요청합니다", zh_CN="“%1”上的 KDE Connect 请求配对", zh_TW="「%1」上的 KDE Connect 請求配對")
add("bluedevil", "%1 is the name of the other computer, %2 the PIN both show",
    "%1 asks to pair with this computer over Bluetooth for KDE Connect. Pairing lets the two computers connect over Bluetooth; "
    "KDE Connect then asks you to accept its own pairing, and sound between them starts only when you choose it. "
    "Pair only if someone started this pairing, here or on %1, and both show the PIN %2.",
    "src/kded/helpers/requestconfirmation.cpp",
    pl="%1 prosi o sparowanie z tym komputerem przez Bluetooth na potrzeby KDE Connect. Parowanie pozwala obu komputerom łączyć się przez Bluetooth; potem KDE Connect poprosi o zaakceptowanie własnego parowania, a dźwięk między nimi popłynie dopiero wtedy, gdy to wybierzesz. Sparuj tylko wtedy, gdy ktoś rozpoczął to parowanie, tutaj lub na %1, i oba urządzenia pokazują PIN %2.",
    pt_BR="%1 pede para emparelhar com este computador via Bluetooth para o KDE Connect. O emparelhamento permite que os dois computadores se conectem via Bluetooth; depois o KDE Connect pede que você aceite o emparelhamento dele, e o som entre eles só começa quando você escolher. Emparelhe somente se alguém iniciou este emparelhamento, aqui ou em %1, e os dois mostram o PIN %2.",
    fr="%1 demande à s’associer à cet ordinateur par Bluetooth pour KDE Connect. L’association permet aux deux ordinateurs de se connecter par Bluetooth ; KDE Connect vous demande ensuite d’accepter sa propre association, et le son entre eux ne passe que lorsque vous le choisissez. N’associez que si quelqu’un a lancé cette association, ici ou sur %1, et que les deux affichent le code PIN %2.",
    de="%1 möchte sich für KDE Connect über Bluetooth mit diesem Rechner koppeln. Die Kopplung lässt die beiden Rechner sich über Bluetooth verbinden; danach bittet KDE Connect Sie, seine eigene Kopplung anzunehmen, und Ton zwischen ihnen gibt es erst, wenn Sie ihn wählen. Koppeln Sie nur, wenn jemand diese Kopplung begonnen hat, hier oder auf %1, und beide die PIN %2 anzeigen.",
    es="%1 pide vincularse con este equipo por Bluetooth para KDE Connect. La vinculación permite que los dos equipos se conecten por Bluetooth; después KDE Connect le pide que acepte su propia vinculación, y el sonido entre ellos solo empieza cuando usted lo elija. Vincule solo si alguien inició esta vinculación, aquí o en %1, y ambos muestran el PIN %2.",
    ja="%1 が KDE Connect のために Bluetooth でこのコンピューターとのペアリングを求めています。ペアリングすると 2 台のコンピューターが Bluetooth で接続できるようになります。その後 KDE Connect が独自のペアリングの承認を求め、2 台の間の音声はあなたが選んだときにだけ始まります。誰かがこのペアリングをここか %1 で始め、両方に PIN %2 が表示されている場合にだけペアリングしてください。",
    ko="%1이(가) KDE Connect를 위해 블루투스로 이 컴퓨터와 페어링하려고 합니다. 페어링하면 두 컴퓨터가 블루투스로 연결할 수 있으며, 그다음 KDE Connect가 자체 페어링 수락을 요청하고, 두 컴퓨터 사이의 소리는 사용자가 선택할 때만 시작됩니다. 누군가 여기 또는 %1에서 이 페어링을 시작했고 양쪽에 PIN %2이(가) 표시되는 경우에만 페어링하십시오.",
    zh_CN="%1 请求通过蓝牙与这台计算机配对，以供 KDE Connect 使用。配对后两台计算机可以通过蓝牙连接；随后 KDE Connect 会请您接受它自己的配对，两台计算机之间的声音只有在您选择时才会开始。只有当有人在这里或在 %1 上发起此配对，并且两边都显示 PIN %2 时才配对。",
    zh_TW="%1 請求透過藍牙與這台電腦配對，以供 KDE Connect 使用。配對後兩台電腦可以透過藍牙連線；隨後 KDE Connect 會請您接受它自己的配對，兩台電腦之間的聲音只有在您選擇時才會開始。只有當有人在這裡或在 %1 上發起此配對，並且兩邊都顯示 PIN %2 時才配對。")
add("bluedevil", "Notification button: pair with the computer that asks", "Pair", "src/kded/helpers/requestconfirmation.cpp",
    pl="Sparuj", pt_BR="Emparelhar", fr="Associer", de="Koppeln", es="Vincular", ja="ペアリング", ko="페어링", zh_CN="配对", zh_TW="配對")
add("bluedevil", "Notification button: do not pair with the computer that asks", "Do Not Pair", "src/kded/helpers/requestconfirmation.cpp",
    pl="Nie paruj", pt_BR="Não emparelhar", fr="Ne pas associer", de="Nicht koppeln", es="No vincular", ja="ペアリングしない",
    ko="페어링 안 함", zh_CN="不配对", zh_TW="不配對")
add("bluedevil", "%1 is the name of the Bluetooth device",
    "KDE Connect on %1 asks to connect to this computer. KDE Connect's own pairing still decides what it may do.",
    "src/kded/helpers/requestauthorization.cpp",
    pl="KDE Connect na %1 prosi o połączenie z tym komputerem. O tym, co może robić, nadal decyduje własne parowanie KDE Connect.",
    pt_BR="O KDE Connect em %1 pede para se conectar a este computador. O próprio emparelhamento do KDE Connect ainda decide o que ele pode fazer.",
    fr="KDE Connect sur %1 demande à se connecter à cet ordinateur. La propre association de KDE Connect décide toujours de ce qu’il peut faire.",
    de="KDE Connect auf %1 möchte sich mit diesem Rechner verbinden. Was es tun darf, entscheidet weiterhin die eigene Kopplung von KDE Connect.",
    es="KDE Connect en %1 pide conectarse a este equipo. La propia vinculación de KDE Connect sigue decidiendo lo que puede hacer.",
    ja="%1 の KDE Connect がこのコンピューターへの接続を求めています。何ができるかは引き続き KDE Connect 独自のペアリングで決まります。",
    ko="%1의 KDE Connect가 이 컴퓨터에 연결하려고 합니다. 무엇을 할 수 있는지는 여전히 KDE Connect 자체 페어링이 결정합니다.",
    zh_CN="%1 上的 KDE Connect 请求连接到这台计算机。它能做什么仍由 KDE Connect 自己的配对决定。",
    zh_TW="%1 上的 KDE Connect 請求連線到這台電腦。它能做什麼仍由 KDE Connect 自己的配對決定。")
add("bluedevil", "%1 is the name of the Bluetooth device",
    "%1 asks to connect sound with this computer. Accepting connects the Bluetooth sound link between the two.",
    "src/kded/helpers/requestauthorization.cpp",
    pl="%1 prosi o połączenie dźwięku z tym komputerem. Akceptacja łączy oba urządzenia łączem dźwięku Bluetooth.",
    pt_BR="%1 pede para conectar o som com este computador. Aceitar conecta o canal de som Bluetooth entre os dois.",
    fr="%1 demande à connecter le son avec cet ordinateur. Accepter établit la liaison audio Bluetooth entre les deux.",
    de="%1 möchte Ton mit diesem Rechner verbinden. Wenn Sie annehmen, wird die Bluetooth-Tonverbindung zwischen beiden hergestellt.",
    es="%1 pide conectar el sonido con este equipo. Aceptar conecta el enlace de sonido Bluetooth entre ambos.",
    ja="%1 がこのコンピューターとの音声接続を求めています。承認すると、両者の間で Bluetooth の音声リンクが接続されます。",
    ko="%1이(가) 이 컴퓨터와 소리를 연결하려고 합니다. 수락하면 둘 사이의 블루투스 소리 연결이 이루어집니다.",
    zh_CN="%1 请求与这台计算机连接声音。接受后将在两者之间建立蓝牙音频连接。",
    zh_TW="%1 請求與這台電腦連接聲音。接受後將在兩者之間建立藍牙音訊連線。")
add("bluedevil", "%1 is the name of the Bluetooth device",
    "%1 asks to control media playback on this computer (play, pause, volume).",
    "src/kded/helpers/requestauthorization.cpp",
    pl="%1 prosi o sterowanie odtwarzaniem multimediów na tym komputerze (odtwarzanie, pauza, głośność).",
    pt_BR="%1 pede para controlar a reprodução de mídia neste computador (reproduzir, pausar, volume).",
    fr="%1 demande à contrôler la lecture multimédia sur cet ordinateur (lecture, pause, volume).",
    de="%1 möchte die Medienwiedergabe auf diesem Rechner steuern (Wiedergabe, Pause, Lautstärke).",
    es="%1 pide controlar la reproducción multimedia en este equipo (reproducir, pausar, volumen).",
    ja="%1 がこのコンピューターのメディア再生（再生、一時停止、音量）の操作を求めています。",
    ko="%1이(가) 이 컴퓨터의 미디어 재생(재생, 일시 정지, 음량)을 제어하려고 합니다.",
    zh_CN="%1 请求控制这台计算机上的媒体播放（播放、暂停、音量）。",
    zh_TW="%1 請求控制這台電腦上的媒體播放（播放、暫停、音量）。")


def patch_for(src_root, catalogues, extra):
    out = []
    for lang in LANGS:
        for cat in catalogues:
            rel = f"po/{lang}/{cat}.po"
            path = os.path.join(src_root, rel)
            old = open(path, encoding="utf-8").read()
            have = po_entries.read(path)
            new = old.rstrip("\n") + "\n"
            for (c, ctxt, msgid, comment), tr in list(T.items()) + extra(lang, cat, have):
                if c != cat or (ctxt, msgid) in have:
                    continue
                new += "\n" + po_entries.format_entry(ctxt, msgid, tr[lang] if isinstance(tr, dict) else tr, comment)
            if new != old:
                out += difflib.unified_diff(old.splitlines(True), new.splitlines(True), "a/" + rel, "b/" + rel)
    return "".join(out)


def kded_extra(lang, cat, have):
    if cat != "kdeconnect-kded":
        return []
    first = have.get((None, "Pairing request from %1\nKey: %2"))
    assert first, (lang, "no translation of the pairing request to extend")
    return [(("kdeconnect-kded", "%1 is a device name, %2 its verification key", KDED_ID, "daemon/desktop_daemon.cpp"),
             first + "\n" + GRANTS[lang])]


os.makedirs(OUT, exist_ok=True)
with open(os.path.join(OUT, "kdeconnect-order990.po.patch"), "w", encoding="utf-8") as f:
    f.write(patch_for(KDC, ["kdeconnect-core", "kdeconnect-kded", "kdeconnect-cli", "kdeconnect-app"], kded_extra))
with open(os.path.join(OUT, "bluedevil-order990.po.patch"), "w", encoding="utf-8") as f:
    f.write(patch_for(BLUEDEVIL, ["bluedevil"], lambda *a: []))
print("strings:", len(T) + 1, "languages:", len(LANGS))
