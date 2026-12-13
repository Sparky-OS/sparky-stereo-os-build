#!/usr/bin/python3
# Created by Daniel Ramos (Capitain Jack) 2026/12/12
# Copyright 2026 under the GNU GPL3 License
# Appends the sentences of digikam-models-from-the-system.patch (queue row 748) to digiKam's nine translated catalogues:
#   catalogue.py SOURCE_TREE
# The model files come from the edition's packages, so digiKam no longer asks at start; a feature used without its files
# says which package brings them. A first draft with AI assistance, pending review by native speakers. The dialog's
# sentence without "If you close this dialog you will be prompted again ..." keeps each catalogue's own words for the
# other sentences where the catalogue had translated that text (pt_BR, fr, es, zh_CN); the "Repair" button is named
# as sparky-stereo-problems-plasma's catalogues name it.
import sys
from pathlib import Path

TITLE = ('@title:window', 'Model Files Not Installed')
TEXT = ('%1: a feature, %2: a package name',
        '<p>The feature “%1” needs model files that are not installed on this computer.</p>'
        '<p>They come with the package <b>%2</b>, which downloads them from KDE while it is installed: install it with '
        'Stereo APTus or apt. If it is installed, its download did not finish: the problem it reported has a Repair '
        'button.</p>')
FEATURES = [('@info: a feature of digiKam', f) for f in
            ('Face Management', 'Aesthetic Detection', 'AI Auto-Tools', 'AutoTags Assignment')]
DIALOG = (None, '<p>Some required files are missing. Click “Download” to start installing the necessary model files. '
          'The selected features will not function without these files.</p>'
          '<p><b>You must restart digiKam after successfully downloading the files.</b></p>')

T = {
 'pl': ['Pliki modeli nie są zainstalowane',
        '<p>Funkcja „%1” wymaga plików modeli, które nie są zainstalowane na tym komputerze.</p>'
        '<p>Dostarcza je pakiet <b>%2</b>, który pobiera je z KDE podczas swojej instalacji: zainstaluj go w Stereo '
        'APTus lub poleceniem apt. Jeśli jest już zainstalowany, jego pobieranie nie zostało ukończone: zgłoszony przez '
        'niego problem ma przycisk Napraw.</p>',
        'Zarządzanie twarzami', 'Wykrywanie estetyki', 'Narzędzia automatyczne AI', 'Samoprzypisywanie znaczników',
        '<p>Brakuje niektórych wymaganych plików. Naciśnij „Pobierz”, aby rozpocząć instalację potrzebnych plików '
        'modeli. Bez tych plików wybrane funkcje nie będą działać.</p><p><b>Po pomyślnym pobraniu plików należy '
        'ponownie uruchomić digiKam.</b></p>'],
 'pt_BR': ['Arquivos de modelo não instalados',
        '<p>O recurso “%1” precisa de arquivos de modelo que não estão instalados neste computador.</p>'
        '<p>Eles vêm com o pacote <b>%2</b>, que os baixa do KDE enquanto é instalado: instale-o pelo Stereo APTus ou '
        'pelo apt. Se ele já está instalado, o download dele não terminou: o problema que ele informou tem um botão '
        'Reparar.</p>',
        'Gerenciamento de rostos', 'Detecção estética', 'Ferramentas automáticas de IA',
        'Atribuição automática de etiquetas',
        '<p>Alguns arquivos necessários estão faltando. Clique em “Baixar” para iniciar a instalação dos arquivos de '
        'modelo necessários. Os recursos selecionados não funcionarão sem esses arquivos.</p><p><b>Você deve reiniciar '
        'o digiKam após baixar os arquivos com sucesso.</b></p>'],
 'fr': ['Fichiers de modèles non installés',
        '<p>La fonctionnalité « %1 » a besoin de fichiers de modèles qui ne sont pas installés sur cet ordinateur.</p>'
        '<p>Ils sont fournis par le paquet <b>%2</b>, qui les télécharge depuis KDE pendant son installation : '
        'installez-le avec Stereo APTus ou apt. S\'il est déjà installé, son téléchargement n\'a pas abouti : le '
        'problème qu\'il a signalé propose un bouton Réparer.</p>',
        'Gestion des visages', 'Détection esthétique', 'Outils automatiques d\'IA',
        'Association automatique des étiquettes',
        '<p>Il a été impossible de trouver certains des fichiers nécessaires. Veuillez cliquer sur « Télécharger » '
        'pour lancer l\'installation des fichiers de modèles nécessaires. Sans ces fichiers, les fonctionnalités '
        'sélectionnées ne pourront fonctionner. </p><p><b>Après un téléchargement réussi de ces fichiers, vous devrez '
        're-démarrer DigiKam.</b></p>'],
 'de': ['Modelldateien nicht installiert',
        '<p>Die Funktion „%1“ benötigt Modelldateien, die auf diesem Computer nicht installiert sind.</p>'
        '<p>Sie kommen mit dem Paket <b>%2</b>, das sie während seiner Installation von KDE herunterlädt: Installieren '
        'Sie es mit Stereo APTus oder apt. Ist es bereits installiert, wurde sein Download nicht abgeschlossen: Das '
        'Problem, das es gemeldet hat, hat einen Knopf „Reparieren“.</p>',
        'Gesichtsverwaltung', 'Ästhetik-Erkennung', 'KI-Automatikwerkzeuge', 'Automatische Stichwortzuweisung',
        '<p>Einige benötigte Dateien fehlen. Klicken Sie auf „Herunterladen“, um die Installation der benötigten '
        'Modelldateien zu starten. Ohne diese Dateien funktionieren die ausgewählten Funktionen nicht.</p><p><b>Nach '
        'erfolgreichem Herunterladen müssen Sie digiKam neu starten.</b></p>'],
 'es': ['Archivos de modelos no instalados',
        '<p>La función «%1» necesita archivos de modelos que no están instalados en este equipo.</p>'
        '<p>Los trae el paquete <b>%2</b>, que los descarga de KDE mientras se instala: instálelo con Stereo APTus o '
        'con apt. Si ya está instalado, su descarga no terminó: el problema que comunicó tiene un botón Reparar.</p>',
        'Gestión de caras', 'Detección estética', 'Herramientas automáticas de IA', 'Asignación automática de etiquetas',
        '<p>Faltan algunos archivos necesarios. Pulse «Descargar» para empezar a instalar los archivos de modelos '
        'necesarios. Las funciones seleccionadas fallarán sin estos archivos.</p><p><b>Debe reiniciar digiKam tras '
        'descargar los archivos correctamente.</b></p>'],
 'ja': ['モデルファイルがインストールされていません',
        '<p>機能「%1」には、このコンピューターにインストールされていないモデルファイルが必要です。</p>'
        '<p>これらはパッケージ <b>%2</b> に含まれ、パッケージのインストール中に KDE からダウンロードされます。Stereo '
        'APTus または apt でインストールしてください。インストール済みの場合は、ダウンロードが完了していません。報告された'
        '問題の「修復」ボタンを使ってください。</p>',
        '顔の管理', '美的品質の検出', 'AI 自動ツール', '自動タグ付け',
        '<p>必要なファイルの一部がありません。「ダウンロード」をクリックすると、必要なモデルファイルのインストールを開始'
        'します。これらのファイルがないと、選択した機能は動作しません。</p><p><b>ファイルのダウンロードに成功したら、'
        'digiKam を再起動する必要があります。</b></p>'],
 'ko': ['모델 파일이 설치되지 않음',
        '<p>“%1” 기능에는 이 컴퓨터에 설치되지 않은 모델 파일이 필요합니다.</p>'
        '<p>이 파일은 <b>%2</b> 패키지에 포함되어 있으며, 패키지를 설치하는 동안 KDE에서 다운로드됩니다. Stereo APTus '
        '또는 apt로 설치하십시오. 이미 설치되어 있다면 다운로드가 완료되지 않은 것입니다. 보고된 문제의 복구 단추를 '
        '사용하십시오.</p>',
        '얼굴 관리', '미적 품질 감지', 'AI 자동 도구', '자동 태그 지정',
        '<p>일부 필요한 파일이 없습니다. “다운로드”를 눌러 필요한 모델 파일 설치를 시작하십시오. 이 파일이 없으면 선택한 '
        '기능이 작동하지 않습니다.</p><p><b>파일을 다운로드한 후에는 digiKam을 다시 시작해야 합니다.</b></p>'],
 'zh_CN': ['模型文件未安装',
        '<p>功能“%1”需要的模型文件尚未安装在这台计算机上。</p>'
        '<p>它们由软件包 <b>%2</b> 提供，该软件包在安装时从 KDE 下载这些文件：请用 Stereo APTus 或 apt 安装它。如果它已经'
        '安装，说明它的下载没有完成：请在它报告的问题上使用“修复”按钮。</p>',
        '人脸管理', '美学检测', 'AI 自动工具', '自动标签分配',
        '<p>缺少某些必需文件。点击“下载”开始安装必要的模型文件。没有这些文件，所选功能将无法使用。</p><p><b>文件下载'
        '完成后，您必须重新启动 digiKam 以生效。</b></p>'],
 'zh_TW': ['模型檔案未安裝',
        '<p>功能「%1」需要的模型檔案尚未安裝在這台電腦上。</p>'
        '<p>它們由套件 <b>%2</b> 提供，該套件在安裝時從 KDE 下載這些檔案：請用 Stereo APTus 或 apt 安裝它。如果它已經'
        '安裝，代表它的下載沒有完成：請在它回報的問題上使用「修復」按鈕。</p>',
        '臉孔管理', '美學偵測', 'AI 自動工具', '自動指定標籤',
        '<p>缺少部分必要的檔案。請點擊「下載」開始安裝需要的模型檔案。沒有這些檔案的話，所選的功能將無法運作。</p>'
        '<p><b>下載成功後您將會需要重新啟動 digiKam。</b></p>'],
}


def q(s):
    return '"' + s.replace('\\', '\\\\').replace('"', '\\"') + '"'


def entry(ctx, msgid, msgstr):
    lines = ['', '#: core/utilities/setup/downloader (Sparky Stereo OS, queue row 748)', '#, kde-format']
    if ctx:
        lines.append('msgctxt ' + q(ctx))
    lines += ['msgid ' + q(msgid), 'msgstr ' + q(msgstr)]
    return '\n'.join(lines) + '\n'


root = Path(sys.argv[1])
keys = [TITLE, TEXT] + FEATURES + [DIALOG]
for lang, words in T.items():
    assert len(words) == len(keys), lang
    po = root / 'po' / lang / 'digikam.po'
    text = po.read_text(encoding='utf-8')
    add = ''
    for (ctx, msgid), msgstr in zip(keys, words):
        assert msgid.count('%') == msgstr.count('%'), (lang, msgid)
        marker = ('msgctxt ' + q(ctx) + '\n' if ctx else '') + 'msgid ' + q(msgid) + '\n'
        if marker in text:
            sys.exit(f'{lang}: {msgid[:40]} is already in the catalogue')
        add += entry(ctx, msgid, msgstr)
    po.write_text(text.rstrip('\n') + '\n' + add, encoding='utf-8')
print('catalogues:', ' '.join(T))
