#!/usr/bin/python3 -I
# Created by Daniel Ramos (Capitain Jack) 2026/12/10
# Copyright 2026 under the GNU GPL3 License
# Sparky Stereo OS, queue row 681: the nine translations of "Mount this folder..." (kio-extras' mountfolder, catalogue
# kio-extras_mountfolder), written as po files from the template xgettext makes of mountfolder/*.cpp.
#   translations.py TEMPLATE.pot OUT_DIR      (writes OUT_DIR/<lang>/kio-extras_mountfolder.po)
# A first draft with AI assistance (Claude), pending review by native speakers; pt_BR for Daniel's review.
import os
import re
import sys

LANGS = ['pl', 'pt_BR', 'fr', 'de', 'es', 'ja', 'ko', 'zh_CN', 'zh_TW']
PLURAL = {'pl': 'nplurals=3; plural=(n==1 ? 0 : n%10>=2 && n%10<=4 && (n%100<10 || n%100>=20) ? 1 : 2);',
          'pt_BR': 'nplurals=2; plural=(n > 1);', 'fr': 'nplurals=2; plural=(n > 1);', 'de': 'nplurals=2; plural=(n != 1);',
          'es': 'nplurals=2; plural=(n != 1);', 'ja': 'nplurals=1; plural=0;', 'ko': 'nplurals=1; plural=0;',
          'zh_CN': 'nplurals=1; plural=0;', 'zh_TW': 'nplurals=1; plural=0;'}

T = {
    'Network folders': ['Katalogi sieciowe', 'Pastas de rede', 'Dossiers réseau', 'Netzwerkordner', 'Carpetas de red',
                        'ネットワークフォルダー', '네트워크 폴더', '网络文件夹', '網路資料夾'],
    'No network folder is set to be mounted at %1.': [
        'Żaden katalog sieciowy nie jest ustawiony do zamontowania w %1.',
        'Nenhuma pasta de rede está definida para ser montada em %1.',
        'Aucun dossier réseau n’est prévu pour être monté sur %1.',
        'Für %1 ist kein Netzwerkordner zum Einhängen eingestellt.',
        'No hay ninguna carpeta de red configurada para montarse en %1.',
        '%1 にマウントするネットワークフォルダーが設定されていません。',
        '%1에 마운트할 네트워크 폴더가 설정되어 있지 않습니다.',
        '没有设置要挂载到 %1 的网络文件夹。',
        '沒有設定要掛載到 %1 的網路資料夾。'],
    '%1 is not a kind of network folder that can be mounted yet.': [
        '%1 to rodzaj katalogu sieciowego, którego nie można jeszcze zamontować.',
        '%1 é um tipo de pasta de rede que ainda não pode ser montado.',
        '%1 est un type de dossier réseau qui ne peut pas encore être monté.',
        '%1 ist eine Art Netzwerkordner, die noch nicht eingehängt werden kann.',
        '%1 es un tipo de carpeta de red que todavía no se puede montar.',
        '%1 はまだマウントできない種類のネットワークフォルダーです。',
        '%1은(는) 아직 마운트할 수 없는 종류의 네트워크 폴더입니다.',
        '%1 是一种暂时还不能挂载的网络文件夹。',
        '%1 是一種暫時還不能掛載的網路資料夾。'],
    '%1 is already a mount point.': [
        '%1 jest już punktem montowania.', '%1 já é um ponto de montagem.', '%1 est déjà un point de montage.',
        '%1 ist bereits ein Einhängepunkt.', '%1 ya es un punto de montaje.', '%1 はすでにマウントポイントです。',
        '%1은(는) 이미 마운트 지점입니다.', '%1 已经是一个挂载点。', '%1 已經是一個掛載點。'],
    'The folder %1 could not be created.': [
        'Nie można utworzyć katalogu %1.', 'Não foi possível criar a pasta %1.', 'Impossible de créer le dossier %1.',
        'Der Ordner %1 konnte nicht erstellt werden.', 'No se ha podido crear la carpeta %1.',
        'フォルダー %1 を作成できませんでした。', '폴더 %1을(를) 만들 수 없습니다.', '无法创建文件夹 %1。', '無法建立資料夾 %1。'],
    'Connecting to %1': [
        'Łączenie z %1', 'Conectando a %1', 'Connexion à %1', 'Verbindung zu %1 wird hergestellt', 'Conectando con %1',
        '%1 に接続しています', '%1에 연결하는 중', '正在连接到 %1', '正在連線到 %1'],
    '%1 could not be reached: %2': [
        'Nie można połączyć się z %1: %2', 'Não foi possível alcançar %1: %2', 'Impossible d’atteindre %1 : %2',
        '%1 konnte nicht erreicht werden: %2', 'No se ha podido acceder a %1: %2', '%1 に到達できませんでした: %2',
        '%1에 연결할 수 없습니다: %2', '无法访问 %1：%2', '無法存取 %1：%2'],
    'rclone, which mounts the folder, could not be started: %1': [
        'Nie można uruchomić programu rclone, który montuje katalog: %1',
        'Não foi possível iniciar o rclone, que monta a pasta: %1',
        'Impossible de démarrer rclone, qui monte le dossier : %1',
        'rclone, das den Ordner einhängt, konnte nicht gestartet werden: %1',
        'No se ha podido iniciar rclone, que monta la carpeta: %1',
        'フォルダーをマウントする rclone を起動できませんでした: %1',
        '폴더를 마운트하는 rclone을 시작할 수 없습니다: %1',
        '无法启动用于挂载文件夹的 rclone：%1',
        '無法啟動用來掛載資料夾的 rclone：%1'],
    'rclone, which mounts the folder, could not take the password.': [
        'Program rclone, który montuje katalog, nie mógł przyjąć hasła.',
        'O rclone, que monta a pasta, não conseguiu receber a senha.',
        'rclone, qui monte le dossier, n’a pas pu recevoir le mot de passe.',
        'rclone, das den Ordner einhängt, konnte das Passwort nicht übernehmen.',
        'rclone, que monta la carpeta, no ha podido recibir la contraseña.',
        'フォルダーをマウントする rclone がパスワードを受け取れませんでした。',
        '폴더를 마운트하는 rclone이 암호를 받을 수 없습니다.',
        '用于挂载文件夹的 rclone 无法接收密码。',
        '用來掛載資料夾的 rclone 無法接收密碼。'],
    'rclone stopped: %1': [
        'Program rclone zatrzymał się: %1', 'O rclone parou: %1', 'rclone s’est arrêté : %1', 'rclone wurde beendet: %1',
        'rclone se ha detenido: %1', 'rclone が停止しました: %1', 'rclone이 멈췄습니다: %1', 'rclone 已停止：%1', 'rclone 已停止：%1'],
    'The folder did not appear at %1 within 30 seconds.': [
        'Katalog nie pojawił się w %1 w ciągu 30 sekund.', 'A pasta não apareceu em %1 em 30 segundos.',
        'Le dossier n’est pas apparu sur %1 dans les 30 secondes.', 'Der Ordner ist nicht innerhalb von 30 Sekunden unter %1 erschienen.',
        'La carpeta no ha aparecido en %1 en 30 segundos.', '30 秒以内に %1 にフォルダーが現れませんでした。',
        '30초 안에 %1에 폴더가 나타나지 않았습니다.', '文件夹未在 30 秒内出现在 %1。', '資料夾未在 30 秒內出現在 %1。'],
    '%1 was mounted but could not be read: %2': [
        'Katalog %1 został zamontowany, ale nie można go odczytać: %2',
        '%1 foi montada, mas não pôde ser lida: %2',
        '%1 a été monté mais n’a pas pu être lu : %2',
        '%1 wurde eingehängt, konnte aber nicht gelesen werden: %2',
        '%1 se ha montado, pero no se ha podido leer: %2',
        '%1 はマウントされましたが、読み取れませんでした: %2',
        '%1이(가) 마운트되었지만 읽을 수 없습니다: %2',
        '%1 已挂载，但无法读取：%2',
        '%1 已掛載，但無法讀取：%2'],
    '%1 is mounted at %2': [
        '%1 jest zamontowany w %2', '%1 está montada em %2', '%1 est monté sur %2', '%1 ist unter %2 eingehängt',
        '%1 está montada en %2', '%1 は %2 にマウントされています', '%1이(가) %2에 마운트되었습니다', '%1 已挂载到 %2', '%1 已掛載到 %2'],
    'Network folder': ['Katalog sieciowy', 'Pasta de rede', 'Dossier réseau', 'Netzwerkordner', 'Carpeta de red',
                       'ネットワークフォルダー', '네트워크 폴더', '网络文件夹', '網路資料夾'],
    'The network folder at <filename>%1</filename> does not answer, so its files cannot be opened or saved until it answers again.<nl/>%2': [
        'Katalog sieciowy w <filename>%1</filename> nie odpowiada, więc jego plików nie można otwierać ani zapisywać, dopóki znowu nie odpowie.<nl/>%2',
        'A pasta de rede em <filename>%1</filename> não responde, então seus arquivos não podem ser abertos nem salvos até que ela volte a responder.<nl/>%2',
        'Le dossier réseau sur <filename>%1</filename> ne répond pas : ses fichiers ne peuvent être ni ouverts ni enregistrés tant qu’il ne répond pas à nouveau.<nl/>%2',
        'Der Netzwerkordner unter <filename>%1</filename> antwortet nicht. Seine Dateien können erst wieder geöffnet oder gespeichert werden, wenn er wieder antwortet.<nl/>%2',
        'La carpeta de red en <filename>%1</filename> no responde, así que sus archivos no se pueden abrir ni guardar hasta que vuelva a responder.<nl/>%2',
        '<filename>%1</filename> のネットワークフォルダーが応答しないため、再び応答するまでファイルを開くことも保存することもできません。<nl/>%2',
        '<filename>%1</filename>의 네트워크 폴더가 응답하지 않아, 다시 응답할 때까지 파일을 열거나 저장할 수 없습니다.<nl/>%2',
        '<filename>%1</filename> 处的网络文件夹没有响应，在它再次响应之前无法打开或保存其中的文件。<nl/>%2',
        '<filename>%1</filename> 處的網路資料夾沒有回應，在它再次回應之前無法開啟或儲存其中的檔案。<nl/>%2'],
    '<filename>%1</filename> is no longer mounted: %2': [
        '<filename>%1</filename> nie jest już zamontowany: %2', '<filename>%1</filename> não está mais montada: %2',
        '<filename>%1</filename> n’est plus monté : %2', '<filename>%1</filename> ist nicht mehr eingehängt: %2',
        '<filename>%1</filename> ya no está montada: %2', '<filename>%1</filename> はもうマウントされていません: %2',
        '<filename>%1</filename>이(가) 더 이상 마운트되어 있지 않습니다: %2', '<filename>%1</filename> 已不再挂载：%2',
        '<filename>%1</filename> 已不再掛載：%2'],
    'Mount this folder': ['Zamontuj ten katalog', 'Montar esta pasta', 'Monter ce dossier', 'Diesen Ordner einhängen',
                          'Montar esta carpeta', 'このフォルダーをマウント', '이 폴더 마운트', '挂载此文件夹', '掛載此資料夾'],
    'Mount <filename>%1</filename> as a folder that every program can open.': [
        'Zamontuj <filename>%1</filename> jako katalog, który może otworzyć każdy program.',
        'Montar <filename>%1</filename> como uma pasta que todo programa pode abrir.',
        'Monter <filename>%1</filename> comme un dossier que chaque programme peut ouvrir.',
        '<filename>%1</filename> als Ordner einhängen, den jedes Programm öffnen kann.',
        'Montar <filename>%1</filename> como una carpeta que cualquier programa puede abrir.',
        '<filename>%1</filename> を、どのプログラムからも開けるフォルダーとしてマウントします。',
        '<filename>%1</filename>을(를) 모든 프로그램에서 열 수 있는 폴더로 마운트합니다.',
        '将 <filename>%1</filename> 挂载为每个程序都能打开的文件夹。',
        '將 <filename>%1</filename> 掛載為每個程式都能開啟的資料夾。'],
    'Mount point:': ['Punkt montowania:', 'Ponto de montagem:', 'Point de montage :', 'Einhängepunkt:', 'Punto de montaje:',
                     'マウントポイント:', '마운트 지점:', '挂载点：', '掛載點：'],
    'Mount again at login': ['Zamontuj ponownie po zalogowaniu', 'Montar de novo ao entrar', 'Remonter à la connexion',
                             'Bei der Anmeldung erneut einhängen', 'Volver a montar al iniciar sesión',
                             'ログイン時に再びマウント', '로그인할 때 다시 마운트', '登录时再次挂载', '登入時再次掛載'],
    'Mount': ['Zamontuj', 'Montar', 'Monter', 'Einhängen', 'Montar', 'マウント', '마운트', '挂载', '掛載'],
    'The folder will be created.': ['Katalog zostanie utworzony.', 'A pasta será criada.', 'Le dossier sera créé.',
                                    'Der Ordner wird erstellt.', 'Se creará la carpeta.', 'フォルダーが作成されます。',
                                    '폴더가 만들어집니다.', '将创建该文件夹。', '將建立該資料夾。'],
    'Mounting…': ['Montowanie…', 'Montando…', 'Montage…', 'Wird eingehängt …', 'Montando…', 'マウントしています…',
                  '마운트하는 중…', '正在挂载…', '正在掛載…'],
    'Choose a folder on this computer as the mount point.': [
        'Wybierz katalog na tym komputerze jako punkt montowania.', 'Escolha uma pasta deste computador como ponto de montagem.',
        'Choisissez un dossier de cet ordinateur comme point de montage.', 'Wählen Sie einen Ordner auf diesem Rechner als Einhängepunkt.',
        'Elija una carpeta de este equipo como punto de montaje.', 'このコンピューターのフォルダーをマウントポイントとして選んでください。',
        '이 컴퓨터의 폴더를 마운트 지점으로 선택하십시오.', '请选择本计算机上的一个文件夹作为挂载点。', '請選擇這台電腦上的一個資料夾作為掛載點。'],
    '<filename>%1</filename> is already a mount point.': [
        '<filename>%1</filename> jest już punktem montowania.', '<filename>%1</filename> já é um ponto de montagem.',
        '<filename>%1</filename> est déjà un point de montage.', '<filename>%1</filename> ist bereits ein Einhängepunkt.',
        '<filename>%1</filename> ya es un punto de montaje.', '<filename>%1</filename> はすでにマウントポイントです。',
        '<filename>%1</filename>은(는) 이미 마운트 지점입니다.', '<filename>%1</filename> 已经是一个挂载点。',
        '<filename>%1</filename> 已經是一個掛載點。'],
    '<filename>%1</filename> is not empty. A mount point must be an empty folder, so that nothing in it is hidden while the network folder is mounted.': [
        '<filename>%1</filename> nie jest pusty. Punkt montowania musi być pustym katalogiem, aby nic w nim nie zostało ukryte, gdy katalog sieciowy jest zamontowany.',
        '<filename>%1</filename> não está vazia. Um ponto de montagem precisa ser uma pasta vazia, para que nada nela fique escondido enquanto a pasta de rede estiver montada.',
        '<filename>%1</filename> n’est pas vide. Un point de montage doit être un dossier vide, pour que rien de ce qu’il contient ne soit caché pendant que le dossier réseau est monté.',
        '<filename>%1</filename> ist nicht leer. Ein Einhängepunkt muss ein leerer Ordner sein, damit nichts darin verdeckt wird, solange der Netzwerkordner eingehängt ist.',
        '<filename>%1</filename> no está vacía. Un punto de montaje debe ser una carpeta vacía, para que nada de su contenido quede oculto mientras la carpeta de red está montada.',
        '<filename>%1</filename> は空ではありません。ネットワークフォルダーをマウントしている間に中身が隠れないよう、マウントポイントは空のフォルダーである必要があります。',
        '<filename>%1</filename>이(가) 비어 있지 않습니다. 네트워크 폴더가 마운트된 동안 안의 내용이 가려지지 않도록 마운트 지점은 빈 폴더여야 합니다.',
        '<filename>%1</filename> 不是空的。挂载点必须是空文件夹，这样在挂载网络文件夹期间，其中的内容不会被隐藏。',
        '<filename>%1</filename> 不是空的。掛載點必須是空資料夾，這樣在掛載網路資料夾期間，其中的內容不會被隱藏。'],
    'The folder <filename>%1</filename> could not be created.': [
        'Nie można utworzyć katalogu <filename>%1</filename>.', 'Não foi possível criar a pasta <filename>%1</filename>.',
        'Impossible de créer le dossier <filename>%1</filename>.', 'Der Ordner <filename>%1</filename> konnte nicht erstellt werden.',
        'No se ha podido crear la carpeta <filename>%1</filename>.', 'フォルダー <filename>%1</filename> を作成できませんでした。',
        '폴더 <filename>%1</filename>을(를) 만들 수 없습니다.', '无法创建文件夹 <filename>%1</filename>。', '無法建立資料夾 <filename>%1</filename>。'],
    'the mount stopped without saying why.': [
        'montowanie zatrzymało się bez podania przyczyny.', 'a montagem parou sem dizer por quê.',
        'le montage s’est arrêté sans dire pourquoi.', 'das Einhängen wurde ohne Angabe eines Grundes beendet.',
        'el montaje se ha detenido sin decir por qué.', 'マウントが理由を示さずに停止しました。',
        '마운트가 이유를 알리지 않고 멈췄습니다.', '挂载已停止，但没有说明原因。', '掛載已停止，但沒有說明原因。'],
    '<filename>%1</filename> could not be mounted at <filename>%2</filename>: %3': [
        'Nie można zamontować <filename>%1</filename> w <filename>%2</filename>: %3',
        'Não foi possível montar <filename>%1</filename> em <filename>%2</filename>: %3',
        'Impossible de monter <filename>%1</filename> sur <filename>%2</filename> : %3',
        '<filename>%1</filename> konnte nicht unter <filename>%2</filename> eingehängt werden: %3',
        'No se ha podido montar <filename>%1</filename> en <filename>%2</filename>: %3',
        '<filename>%1</filename> を <filename>%2</filename> にマウントできませんでした: %3',
        '<filename>%1</filename>을(를) <filename>%2</filename>에 마운트할 수 없습니다: %3',
        '无法将 <filename>%1</filename> 挂载到 <filename>%2</filename>：%3',
        '無法將 <filename>%1</filename> 掛載到 <filename>%2</filename>：%3'],
    'Unmount': ['Odmontuj', 'Desmontar', 'Démonter', 'Aushängen', 'Desmontar', 'アンマウント', '마운트 해제', '卸载', '卸載'],
    'a program may still be using it.': [
        'być może jakiś program nadal go używa.', 'talvez algum programa ainda a esteja usando.',
        'un programme l’utilise peut-être encore.', 'möglicherweise wird er noch von einem Programm verwendet.',
        'puede que algún programa todavía la esté usando.', 'まだプログラムが使用している可能性があります。',
        '프로그램이 아직 사용 중일 수 있습니다.', '可能仍有程序在使用它。', '可能仍有程式在使用它。'],
    '<filename>%1</filename> could not be unmounted: %2': [
        'Nie można odmontować <filename>%1</filename>: %2', 'Não foi possível desmontar <filename>%1</filename>: %2',
        'Impossible de démonter <filename>%1</filename> : %2', '<filename>%1</filename> konnte nicht ausgehängt werden: %2',
        'No se ha podido desmontar <filename>%1</filename>: %2', '<filename>%1</filename> をアンマウントできませんでした: %2',
        '<filename>%1</filename>의 마운트를 해제할 수 없습니다: %2', '无法卸载 <filename>%1</filename>：%2', '無法卸載 <filename>%1</filename>：%2'],
    'Mount this folder…': ['Zamontuj ten katalog…', 'Montar esta pasta…', 'Monter ce dossier…', 'Diesen Ordner einhängen …',
                           'Montar esta carpeta…', 'このフォルダーをマウント…', '이 폴더 마운트…', '挂载此文件夹…', '掛載此資料夾…'],
    'rclone ended without a message.': [
        'Program rclone zakończył działanie bez komunikatu.', 'O rclone terminou sem mensagem.', 'rclone s’est terminé sans message.',
        'rclone wurde ohne Meldung beendet.', 'rclone ha terminado sin ningún mensaje.', 'rclone がメッセージなしで終了しました。',
        'rclone이 메시지 없이 종료되었습니다.', 'rclone 已结束，没有给出消息。', 'rclone 已結束，沒有給出訊息。'],
    'Please enter the user name and password for <filename>%1</filename>.': [
        'Podaj nazwę użytkownika i hasło do <filename>%1</filename>.',
        'Digite o nome de usuário e a senha de <filename>%1</filename>.',
        'Saisissez le nom d’utilisateur et le mot de passe de <filename>%1</filename>.',
        'Bitte geben Sie den Benutzernamen und das Passwort für <filename>%1</filename> ein.',
        'Introduzca el nombre de usuario y la contraseña de <filename>%1</filename>.',
        '<filename>%1</filename> のユーザー名とパスワードを入力してください。',
        '<filename>%1</filename>의 사용자 이름과 암호를 입력하십시오.',
        '请输入 <filename>%1</filename> 的用户名和密码。',
        '請輸入 <filename>%1</filename> 的使用者名稱和密碼。'],
    'Waiting for the password of %1': [
        'Oczekiwanie na hasło do %1', 'Aguardando a senha de %1', 'En attente du mot de passe de %1', 'Warten auf das Passwort für %1',
        'Esperando la contraseña de %1', '%1 のパスワードを待っています', '%1의 암호를 기다리는 중', '正在等待 %1 的密码', '正在等待 %1 的密碼'],
    '%1 could not be reached: no password was given.': [
        'Nie można połączyć się z %1: nie podano hasła.', 'Não foi possível alcançar %1: nenhuma senha foi informada.',
        'Impossible d’atteindre %1 : aucun mot de passe n’a été donné.', '%1 konnte nicht erreicht werden: Es wurde kein Passwort angegeben.',
        'No se ha podido acceder a %1: no se ha introducido ninguna contraseña.', '%1 に到達できませんでした: パスワードが入力されませんでした。',
        '%1에 연결할 수 없습니다: 암호가 입력되지 않았습니다.', '无法访问 %1：没有提供密码。', '無法存取 %1：沒有提供密碼。'],
}


def po_quote(s):
    return '"' + s.replace('\\', '\\\\').replace('"', '\\"') + '"'


def entries(pot):
    text = open(pot, encoding='utf-8').read()
    for block in text.split('\n\n')[1:]:
        ctx = re.search(r'^msgctxt "(.*)"$', block, re.M)
        m = re.search(r'^msgid ((?:".*"\n?)+)', block, re.M)
        if not m:
            continue
        msgid = ''.join(re.findall(r'"((?:[^"\\]|\\.)*)"', m.group(1))).replace('\\"', '"').replace('\\\\', '\\')
        refs = [l for l in block.splitlines() if l.startswith('#')]
        yield refs, (ctx.group(1) if ctx else None), msgid


def main(pot, out):
    items = list(entries(pot))
    missing = [mid for _, _, mid in items if mid not in T]
    if missing:
        sys.exit('no translation for: ' + '; '.join(missing))
    for i, lang in enumerate(LANGS):
        os.makedirs(os.path.join(out, lang), exist_ok=True)
        with open(os.path.join(out, lang, 'kio-extras_mountfolder.po'), 'w', encoding='utf-8') as f:
            f.write('# Sparky Stereo OS: "Mount this folder..." in kio-extras (queue row 681).\n'
                    '# A first draft with AI assistance, pending review by native speakers.\n'
                    'msgid ""\nmsgstr ""\n'
                    '"Project-Id-Version: kio-extras\\n"\n'
                    '"PO-Revision-Date: 2026-12-10 00:00+0000\\n"\n'
                    '"Last-Translator: Sparky Stereo OS\\n"\n'
                    '"Language-Team: Sparky Stereo OS\\n"\n'
                    f'"Language: {lang}\\n"\n'
                    '"MIME-Version: 1.0\\n"\n"Content-Type: text/plain; charset=UTF-8\\n"\n"Content-Transfer-Encoding: 8bit\\n"\n'
                    f'"Plural-Forms: {PLURAL[lang]}\\n"\n\n')
            for refs, ctx, msgid in items:
                for r in refs:
                    f.write(r + '\n')
                if ctx is not None:
                    f.write(f'msgctxt "{ctx}"\n')
                f.write(f'msgid {po_quote(msgid)}\nmsgstr {po_quote(T[msgid][i])}\n\n')
    print(f'{len(items)} messages in {len(LANGS)} languages')


if __name__ == '__main__':
    main(sys.argv[1], sys.argv[2])
