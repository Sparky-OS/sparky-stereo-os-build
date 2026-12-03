#!/usr/bin/env python3
# SPDX-FileCopyrightText: 2026 Daniel Ramos (Capitain Jack)
# SPDX-License-Identifier: GPL-2.0-or-later
"""make-po.py PO_DIR: writes po/LANG/plasma_applet_org.sparky.stereo.lights.po for the ten languages from one table.

The names of OpenRGB's own tabs and buttons ("SDK Server", "Start Server", "Profiles") are OpenRGB 1.0's own translations
(qt/i18n/OpenRGB_*.ts of the release_1.0 tag), so the panel and OpenRGB's window say the same words.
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
# (language, msgid) pairs whose translation is the English text on purpose; none today
SAME = {}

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
        "zh_CN": "无法启动 OpenRGB。", "zh_TW": "無法啟動 OpenRGB。"},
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
