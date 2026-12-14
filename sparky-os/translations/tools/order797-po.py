#!/usr/bin/python3
# order797-po.py KDECONNECT_SRC OUT_PATCH: the edition's catalogue entries for queue row 797 (the phone's location over KDE
# Connect: Daniels Šatcs's geolocation plugin, kdeconnect-kde merge request 1032, and the edition's sentences that say what
# the sharing does), in the nine languages besides English, as one patch: entries appended to the catalogues of KDE Connect
# 26.04.3 (kdeconnect-app for the settings page, kdeconnect-plugins for the plugin's page and its status sentences), and
# the plugin's translated Name and Description in its JSON (KDE's form, "Name[xx]", which the plugin loader reads).
# KDECONNECT_SRC is the source with every patch of the series before this one applied (the plugin's JSON exists only then).
# A message already in a catalogue is left as it is. Each catalogue's own terms are kept: pt_BR "emparelhado",
# fr "associé" and "périphérique", es "emparejado" (KDE Connect's own words for a paired device).
import difflib
import json
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import po_entries  # noqa: E402

LANGS = ["pl", "pt_BR", "fr", "de", "es", "ja", "ko", "zh_CN", "zh_TW"]
KDC, OUT = sys.argv[1:3]
APP = "app/qml/Settings.qml"
PAGE = "plugins/geolocation/kdeconnect_geolocation_config.qml"
WORKER = "plugins/geolocation/geolocationworker.cpp"
T = {}  # (catalogue, ctxt, msgid, comment) -> {lang: msgstr}


def add(cat, ctxt, msgid, comment, **tr):
    assert sorted(tr) == sorted(LANGS), (msgid, sorted(tr))
    T[(cat, ctxt, msgid, comment)] = tr


GEOLOCATION = dict(pl="Geolokalizacja", pt_BR="Geolocalização", fr="Géolocalisation", de="Geolokalisierung",
                   es="Geolocalización", ja="位置情報", ko="위치 정보", zh_CN="地理位置", zh_TW="地理位置")
add("kdeconnect-app", "@title:group", "Geolocation", APP, **GEOLOCATION)
add("kdeconnect-app", "@title:group", "Preferred GPS provider", APP,
    pl="Preferowane źródło GPS", pt_BR="Provedor de GPS preferido", fr="Fournisseur GPS préféré",
    de="Bevorzugte GPS-Quelle", es="Proveedor de GPS preferido", ja="優先する GPS 提供元", ko="선호하는 GPS 제공자",
    zh_CN="首选 GPS 提供者", zh_TW="偏好的 GPS 提供者")
add("kdeconnect-app", "@label", "Location sharing", APP,
    pl="Udostępnianie położenia", pt_BR="Compartilhamento da localização", fr="Partage de la position",
    de="Standortfreigabe", es="Compartir la ubicación", ja="位置情報の共有", ko="위치 공유", zh_CN="位置共享",
    zh_TW="位置分享")
add("kdeconnect-plugins", None, "Allow other computers on the network to access geolocation", PAGE,
    pl="Zezwól innym komputerom w sieci na dostęp do geolokalizacji",
    pt_BR="Permitir que outros computadores da rede acessem a geolocalização",
    fr="Autoriser les autres ordinateurs du réseau à accéder à la géolocalisation",
    de="Anderen Rechnern im Netzwerk den Zugriff auf die Geolokalisierung erlauben",
    es="Permitir que otros equipos de la red accedan a la geolocalización",
    ja="ネットワーク上の他のコンピューターに位置情報へのアクセスを許可する",
    ko="네트워크의 다른 컴퓨터가 위치 정보에 접근하도록 허용",
    zh_CN="允许网络上的其他计算机访问地理位置",
    zh_TW="允許網路上的其他電腦存取地理位置")
add("kdeconnect-plugins", None, "Location sharing:", PAGE,
    pl="Udostępnianie położenia:", pt_BR="Compartilhamento da localização:", fr="Partage de la position :",
    de="Standortfreigabe:", es="Compartir la ubicación:", ja="位置情報の共有:", ko="위치 공유:", zh_CN="位置共享：",
    zh_TW="位置分享：")
add("kdeconnect-plugins", None,
    "The location cannot be shared with programs on this computer: another program is using port 10110.", WORKER,
    pl="Nie można udostępnić położenia programom na tym komputerze: port 10110 jest używany przez inny program.",
    pt_BR="A localização não pode ser compartilhada com os programas deste computador: outro programa está usando a porta 10110.",
    fr="La position ne peut pas être partagée avec les programmes de cet ordinateur : un autre programme utilise le port 10110.",
    de="Der Standort kann nicht an Programme auf diesem Rechner weitergegeben werden: Ein anderes Programm verwendet Port 10110.",
    es="No se puede compartir la ubicación con los programas de este equipo: otro programa está usando el puerto 10110.",
    ja="このコンピューターのプログラムと位置情報を共有できません: 別のプログラムがポート 10110 を使用しています。",
    ko="이 컴퓨터의 프로그램과 위치를 공유할 수 없습니다: 다른 프로그램이 포트 10110을 사용하고 있습니다.",
    zh_CN="无法与这台计算机上的程序共享位置：另一个程序正在使用端口 10110。",
    zh_TW="無法與這台電腦上的程式分享位置：另一個程式正在使用連接埠 10110。")
add("kdeconnect-plugins", None,
    "Programs on this computer cannot find the shared location: the Avahi service did not answer.", WORKER,
    pl="Programy na tym komputerze nie mogą znaleźć udostępnianego położenia: usługa Avahi nie odpowiedziała.",
    pt_BR="Os programas deste computador não conseguem encontrar a localização compartilhada: o serviço Avahi não respondeu.",
    fr="Les programmes de cet ordinateur ne trouvent pas la position partagée : le service Avahi n’a pas répondu.",
    de="Programme auf diesem Rechner finden den freigegebenen Standort nicht: Der Avahi-Dienst hat nicht geantwortet.",
    es="Los programas de este equipo no encuentran la ubicación compartida: el servicio Avahi no respondió.",
    ja="このコンピューターのプログラムは共有された位置情報を見つけられません: Avahi サービスが応答しませんでした。",
    ko="이 컴퓨터의 프로그램이 공유된 위치를 찾을 수 없습니다: Avahi 서비스가 응답하지 않았습니다.",
    zh_CN="这台计算机上的程序找不到共享的位置：Avahi 服务没有响应。",
    zh_TW="這台電腦上的程式找不到分享的位置：Avahi 服務沒有回應。")
add("kdeconnect-plugins", None, "No program on this computer is asking for the location.", WORKER,
    pl="Żaden program na tym komputerze nie prosi o położenie.",
    pt_BR="Nenhum programa deste computador está pedindo a localização.",
    fr="Aucun programme de cet ordinateur ne demande la position.",
    de="Kein Programm auf diesem Rechner fragt nach dem Standort.",
    es="Ningún programa de este equipo está pidiendo la ubicación.",
    ja="このコンピューターで位置情報を求めているプログラムはありません。",
    ko="이 컴퓨터에서 위치를 요청하는 프로그램이 없습니다.",
    zh_CN="这台计算机上没有程序在请求位置。",
    zh_TW="這台電腦上沒有程式在要求位置。")
add("kdeconnect-plugins", None,
    "A program is asking for the location, but no paired device that shares its location is connected.", WORKER,
    pl="Program prosi o położenie, ale żadne sparowane urządzenie udostępniające swoje położenie nie jest połączone.",
    pt_BR="Um programa está pedindo a localização, mas nenhum dispositivo emparelhado que compartilha a sua localização está conectado.",
    fr="Un programme demande la position, mais aucun périphérique associé qui partage sa position n’est connecté.",
    de="Ein Programm fragt nach dem Standort, aber kein gekoppeltes Gerät, das seinen Standort freigibt, ist verbunden.",
    es="Un programa está pidiendo la ubicación, pero no hay conectado ningún dispositivo emparejado que comparta su ubicación.",
    ja="プログラムが位置情報を求めていますが、位置情報を共有するペアリング済みのデバイスが接続されていません。",
    ko="프로그램이 위치를 요청하고 있지만 위치를 공유하는 페어링된 장치가 연결되어 있지 않습니다.",
    zh_CN="有程序在请求位置，但没有连接共享其位置的已配对设备。",
    zh_TW="有程式在要求位置，但沒有連線分享其位置的已配對裝置。")
add("kdeconnect-plugins", None, "%1 stopped sharing its location: it is no longer connected.", WORKER,
    pl="Urządzenie %1 przestało udostępniać swoje położenie: nie jest już połączone.",
    pt_BR="%1 parou de compartilhar a sua localização: não está mais conectado.",
    fr="%1 a cessé de partager sa position : le périphérique n’est plus connecté.",
    de="%1 gibt seinen Standort nicht mehr frei: Das Gerät ist nicht mehr verbunden.",
    es="%1 dejó de compartir su ubicación: ya no está conectado.",
    ja="%1 は位置情報の共有を停止しました: 接続されていません。",
    ko="%1에서 위치 공유가 중지되었습니다: 더 이상 연결되어 있지 않습니다.",
    zh_CN="%1 已停止共享其位置：它已不再连接。",
    zh_TW="%1 已停止分享其位置：它已不再連線。")
add("kdeconnect-plugins", None, "Waiting for %1 to send its location.", WORKER,
    pl="Oczekiwanie, aż urządzenie %1 wyśle swoje położenie.",
    pt_BR="Aguardando %1 enviar a sua localização.",
    fr="En attente de la position envoyée par %1.",
    de="Warten, bis %1 seinen Standort sendet.",
    es="Esperando a que %1 envíe su ubicación.",
    ja="%1 から位置情報が送られてくるのを待っています。",
    ko="%1에서 위치를 보내기를 기다리는 중입니다.",
    zh_CN="正在等待 %1 发送其位置。",
    zh_TW="正在等待 %1 傳送其位置。")
add("kdeconnect-plugins", None, "%1 has sent no location. Check on %1 that KDE Connect may share its location.", WORKER,
    pl="Urządzenie %1 nie wysłało położenia. Sprawdź na urządzeniu %1, czy KDE Connect może udostępniać jego położenie.",
    pt_BR="%1 não enviou nenhuma localização. Verifique em %1 se o KDE Connect tem permissão para compartilhar a sua localização.",
    fr="%1 n’a envoyé aucune position. Vérifiez sur %1 que KDE Connect peut partager sa position.",
    de="%1 hat keinen Standort gesendet. Prüfen Sie auf %1, ob KDE Connect den Standort freigeben darf.",
    es="%1 no ha enviado ninguna ubicación. Compruebe en %1 que KDE Connect pueda compartir su ubicación.",
    ja="%1 から位置情報が送られていません。%1 で KDE Connect が位置情報を共有できるか確認してください。",
    ko="%1에서 위치를 보내지 않았습니다. %1에서 KDE Connect가 위치를 공유할 수 있는지 확인하십시오.",
    zh_CN="%1 没有发送位置。请在 %1 上检查 KDE Connect 是否可以共享其位置。",
    zh_TW="%1 沒有傳送位置。請在 %1 上檢查 KDE Connect 是否可以分享其位置。")
add("kdeconnect-plugins", None, "%1 is sending, but has no location fix yet.", WORKER,
    pl="Urządzenie %1 wysyła dane, ale nie ustaliło jeszcze położenia.",
    pt_BR="%1 está enviando, mas ainda não obteve a localização.",
    fr="%1 envoie des données, mais n’a pas encore déterminé sa position.",
    de="%1 sendet, hat aber noch keine Standortbestimmung.",
    es="%1 está enviando, pero todavía no ha fijado su ubicación.",
    ja="%1 は送信していますが、まだ位置を測位できていません。",
    ko="%1에서 보내고 있지만 아직 위치를 확정하지 못했습니다.",
    zh_CN="%1 正在发送，但尚未定位。",
    zh_TW="%1 正在傳送，但尚未定位。")
add("kdeconnect-plugins", None, "Sharing the location of %1 with programs on this computer.", WORKER,
    pl="Położenie urządzenia %1 jest udostępniane programom na tym komputerze.",
    pt_BR="Compartilhando a localização de %1 com os programas deste computador.",
    fr="Partage de la position de %1 avec les programmes de cet ordinateur.",
    de="Der Standort von %1 wird an Programme auf diesem Rechner weitergegeben.",
    es="Compartiendo la ubicación de %1 con los programas de este equipo.",
    ja="%1 の位置情報をこのコンピューターのプログラムと共有しています。",
    ko="%1의 위치를 이 컴퓨터의 프로그램과 공유하고 있습니다.",
    zh_CN="正在与这台计算机上的程序共享 %1 的位置。",
    zh_TW="正在與這台電腦上的程式分享 %1 的位置。")
add("kdeconnect-plugins", None, "%1 stopped sending its location.", WORKER,
    pl="Urządzenie %1 przestało wysyłać swoje położenie.",
    pt_BR="%1 parou de enviar a sua localização.",
    fr="%1 a cessé d’envoyer sa position.",
    de="%1 sendet seinen Standort nicht mehr.",
    es="%1 dejó de enviar su ubicación.",
    ja="%1 は位置情報の送信を停止しました。",
    ko="%1에서 위치 전송이 중지되었습니다.",
    zh_CN="%1 已停止发送其位置。",
    zh_TW="%1 已停止傳送其位置。")

JSON = "plugins/geolocation/kdeconnect_geolocation.json"
JSON_NAME = GEOLOCATION
JSON_DESCRIPTION = dict(
    pl="Pobiera geolokalizację z GPS-u telefonu.",
    pt_BR="Obtém a geolocalização do GPS do seu telefone.",
    fr="Récupérer la géolocalisation depuis le GPS de votre téléphone.",
    de="Geolokalisierung vom GPS Ihres Telefons abrufen.",
    es="Obtener la geolocalización del GPS de su teléfono.",
    ja="電話の GPS から位置情報を取得します。",
    ko="휴대폰의 GPS에서 위치 정보를 가져옵니다.",
    zh_CN="从手机的 GPS 获取地理位置信息。",
    zh_TW="從手機的 GPS 取得地理位置資訊。")


def catalogue_hunks():
    out = []
    for lang in LANGS:
        for cat in ("kdeconnect-app", "kdeconnect-plugins"):
            rel = f"po/{lang}/{cat}.po"
            path = os.path.join(KDC, rel)
            old = open(path, encoding="utf-8").read()
            have = po_entries.read(path)
            new = old.rstrip("\n") + "\n"
            for (c, ctxt, msgid, comment), tr in T.items():
                if c != cat or (ctxt, msgid) in have:
                    continue
                new += "\n" + po_entries.format_entry(ctxt, msgid, tr[lang], comment)
            if new != old:
                out += difflib.unified_diff(old.splitlines(True), new.splitlines(True), "a/" + rel, "b/" + rel)
    return out


def json_hunk():
    # KDE's own form (scripty): each translated key right after its English key, languages in sorted order
    path = os.path.join(KDC, JSON)
    old = open(path, encoding="utf-8").read()
    lines = old.splitlines(True)
    new = []
    for line in lines:
        new.append(line)
        stripped = line.strip()
        for key, table in (("Description", JSON_DESCRIPTION), ("Name", JSON_NAME)):
            if stripped.startswith(f'"{key}": ') and line.startswith("        \""):
                assert json.loads("{" + stripped.rstrip(",") + "}")[key] in ("Geolocation",
                                                                            "Retrieve geolocation info from your phone's GPS.")
                indent = line[:len(line) - len(line.lstrip())]
                last = not stripped.endswith(",")
                if last:
                    new[-1] = line.rstrip("\n") + ",\n"
                added = [f'{indent}"{key}[{lang}]": {json.dumps(table[lang], ensure_ascii=False)},\n' for lang in sorted(LANGS)]
                if last:
                    added[-1] = added[-1][:-2] + "\n"
                new += added
    json.loads("".join(new))
    return list(difflib.unified_diff(lines, new, "a/" + JSON, "b/" + JSON))


with open(OUT, "w", encoding="utf-8") as f:
    f.write("".join(catalogue_hunks() + json_hunk()))
print("strings:", len(T) + 2, "languages:", len(LANGS))
