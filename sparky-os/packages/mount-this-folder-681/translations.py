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

# continuation 1 of row 681: every kind, the sleeping NAS, the save that waits, the administrator's route
T.update({
    'Waiting for %1 to answer': ['Oczekiwanie na odpowiedź %1', 'Aguardando resposta de %1', 'En attente d’une réponse de %1', 'Warten auf eine Antwort von %1',
                                 'Esperando respuesta de %1', '%1 の応答を待っています', '%1의 응답을 기다리는 중', '正在等待 %1 响应', '正在等待 %1 回應'],
    '<filename>%1</filename> is not mounted yet because <filename>%2</filename> does not answer. It will be mounted when it answers.': [
        '<filename>%1</filename> nie jest jeszcze zamontowany, bo <filename>%2</filename> nie odpowiada. Zostanie zamontowany, gdy odpowie.',
        '<filename>%1</filename> ainda não está montada porque <filename>%2</filename> não responde. Será montada quando responder.',
        '<filename>%1</filename> n’est pas encore monté, car <filename>%2</filename> ne répond pas. Il sera monté dès qu’il répondra.',
        '<filename>%1</filename> ist noch nicht eingehängt, weil <filename>%2</filename> nicht antwortet. Er wird eingehängt, sobald er antwortet.',
        '<filename>%1</filename> aún no está montada porque <filename>%2</filename> no responde. Se montará cuando responda.',
        '<filename>%2</filename> が応答しないため、<filename>%1</filename> はまだマウントされていません。応答したらマウントされます。',
        '<filename>%2</filename>이(가) 응답하지 않아 <filename>%1</filename>이(가) 아직 마운트되지 않았습니다. 응답하면 마운트됩니다.',
        '由于 <filename>%2</filename> 没有响应，<filename>%1</filename> 尚未挂载。它响应后即会挂载。',
        '由於 <filename>%2</filename> 沒有回應，<filename>%1</filename> 尚未掛載。它回應後就會掛載。'],
    'Waiting for %1 to answer. A server that was asleep can take a minute to wake up.': [
        'Oczekiwanie na odpowiedź %1. Uśpiony serwer może potrzebować minuty, aby się obudzić.',
        'Aguardando resposta de %1. Um servidor que estava em repouso pode levar um minuto para despertar.',
        'En attente d’une réponse de %1. Un serveur en veille peut mettre une minute à se réveiller.',
        'Warten auf eine Antwort von %1. Ein Server im Ruhezustand kann eine Minute zum Aufwachen brauchen.',
        'Esperando respuesta de %1. Un servidor en reposo puede tardar un minuto en despertar.',
        '%1 の応答を待っています。スリープしていたサーバーは起動に 1 分ほどかかることがあります。',
        '%1의 응답을 기다리는 중입니다. 절전 상태였던 서버는 깨어나는 데 1분 정도 걸릴 수 있습니다.',
        '正在等待 %1 响应。处于休眠的服务器可能需要一分钟才能唤醒。',
        '正在等待 %1 回應。處於休眠的伺服器可能需要一分鐘才能喚醒。'],
    '%1 does not answer: %2': ['%1 nie odpowiada: %2', '%1 não responde: %2', '%1 ne répond pas : %2', '%1 antwortet nicht: %2', '%1 no responde: %2',
                               '%1 が応答しません: %2', '%1이(가) 응답하지 않습니다: %2', '%1 没有响应：%2', '%1 沒有回應：%2'],
    '%1 is not a kind of network folder that rclone mounts.': [
        '%1 to rodzaj katalogu sieciowego, którego rclone nie montuje.', '%1 é um tipo de pasta de rede que o rclone não monta.',
        '%1 est un type de dossier réseau que rclone ne monte pas.', '%1 ist eine Art Netzwerkordner, die rclone nicht einhängt.',
        '%1 es un tipo de carpeta de red que rclone no monta.', '%1 は rclone がマウントしない種類のネットワークフォルダーです。',
        '%1은(는) rclone이 마운트하지 않는 종류의 네트워크 폴더입니다.', '%1 是 rclone 不挂载的网络文件夹类型。', '%1 是 rclone 不掛載的網路資料夾類型。'],
    '%1 could not be reached: the user name has a line break.': [
        'Nie udało się połączyć z %1: nazwa użytkownika zawiera podział wiersza.', 'Não foi possível acessar %1: o nome de usuário tem uma quebra de linha.',
        'Impossible d’atteindre %1 : le nom d’utilisateur contient un saut de ligne.', '%1 war nicht erreichbar: Der Benutzername enthält einen Zeilenumbruch.',
        'No se pudo acceder a %1: el nombre de usuario contiene un salto de línea.', '%1 に接続できませんでした: ユーザー名に改行が含まれています。',
        '%1에 연결할 수 없습니다: 사용자 이름에 줄 바꿈이 있습니다.', '无法访问 %1：用户名中含有换行符。', '無法存取 %1：使用者名稱中含有換行字元。'],
    'The folder did not appear at %1 within a minute.': [
        'Katalog nie pojawił się w %1 w ciągu minuty.', 'A pasta não apareceu em %1 em um minuto.', 'Le dossier n’est pas apparu sur %1 en une minute.',
        'Der Ordner ist innerhalb einer Minute nicht unter %1 erschienen.', 'La carpeta no apareció en %1 en un minuto.',
        '1 分以内に %1 にフォルダーが現れませんでした。', '1분 안에 %1에 폴더가 나타나지 않았습니다.', '一分钟内文件夹没有出现在 %1。', '一分鐘內資料夾沒有出現在 %1。'],
    '<filename>%1</filename> answers again, and the files saved while it did not answer have been sent to it.': [
        '<filename>%1</filename> znowu odpowiada, a pliki zapisane, gdy nie odpowiadał, zostały do niego wysłane.',
        '<filename>%1</filename> voltou a responder, e os arquivos salvos enquanto não respondia foram enviados a ele.',
        '<filename>%1</filename> répond de nouveau, et les fichiers enregistrés pendant qu’il ne répondait pas lui ont été envoyés.',
        '<filename>%1</filename> antwortet wieder, und die Dateien, die gespeichert wurden, während er nicht antwortete, wurden an ihn gesendet.',
        '<filename>%1</filename> vuelve a responder, y los archivos guardados mientras no respondía se le han enviado.',
        '<filename>%1</filename> が再び応答し、応答しなかった間に保存されたファイルは送信されました。',
        '<filename>%1</filename>이(가) 다시 응답하며, 응답하지 않는 동안 저장된 파일을 보냈습니다.',
        '<filename>%1</filename> 再次响应，它未响应期间保存的文件已发送给它。',
        '<filename>%1</filename> 再次回應，它未回應期間儲存的檔案已傳送給它。'],
    '<filename>%1</filename> does not answer. Its files cannot be opened until it answers again.<nl/>A file saved in <filename>%2</filename> meanwhile is kept on this computer and sent when it answers, or the next time the folder is mounted. A save that cannot be kept ends with an error in the program that saves it.': [
        '<filename>%1</filename> nie odpowiada. Jego plików nie można otworzyć, dopóki znowu nie odpowie.<nl/>Plik zapisany w tym czasie w <filename>%2</filename> zostaje na tym komputerze i jest wysyłany, gdy serwer odpowie, albo przy następnym zamontowaniu katalogu. Zapis, którego nie da się zachować, kończy się błędem w programie, który zapisuje.',
        '<filename>%1</filename> não responde. Seus arquivos não podem ser abertos até que volte a responder.<nl/>Um arquivo salvo em <filename>%2</filename> nesse meio-tempo fica guardado neste computador e é enviado quando ele responder, ou na próxima vez que a pasta for montada. Um salvamento que não pode ser guardado termina com um erro no programa que salva.',
        '<filename>%1</filename> ne répond pas. Ses fichiers ne peuvent pas être ouverts tant qu’il ne répond pas.<nl/>Un fichier enregistré entre-temps dans <filename>%2</filename> est gardé sur cet ordinateur et envoyé dès qu’il répond, ou au prochain montage du dossier. Un enregistrement qui ne peut pas être gardé se termine par une erreur dans le programme qui enregistre.',
        '<filename>%1</filename> antwortet nicht. Seine Dateien lassen sich erst öffnen, wenn er wieder antwortet.<nl/>Eine Datei, die inzwischen in <filename>%2</filename> gespeichert wird, bleibt auf diesem Computer und wird gesendet, sobald er antwortet, oder beim nächsten Einhängen des Ordners. Ein Speichern, das nicht behalten werden kann, endet mit einem Fehler im speichernden Programm.',
        '<filename>%1</filename> no responde. Sus archivos no se pueden abrir hasta que vuelva a responder.<nl/>Un archivo guardado mientras tanto en <filename>%2</filename> se conserva en este equipo y se envía cuando responda, o la próxima vez que se monte la carpeta. Un guardado que no se puede conservar termina con un error en el programa que guarda.',
        '<filename>%1</filename> が応答しません。再び応答するまで、そのファイルは開けません。<nl/>その間に <filename>%2</filename> に保存したファイルはこのコンピューターに保持され、応答したとき、またはフォルダーを次にマウントしたときに送信されます。保持できない保存は、保存するプログラムでエラーになります。',
        '<filename>%1</filename>이(가) 응답하지 않습니다. 다시 응답할 때까지 그 파일을 열 수 없습니다.<nl/>그동안 <filename>%2</filename>에 저장한 파일은 이 컴퓨터에 보관되었다가 응답하면, 또는 다음에 폴더를 마운트할 때 전송됩니다. 보관할 수 없는 저장은 저장하는 프로그램에서 오류로 끝납니다.',
        '<filename>%1</filename> 没有响应。在它再次响应之前，无法打开其中的文件。<nl/>在此期间保存到 <filename>%2</filename> 的文件会保留在这台计算机上，并在它响应时或下次挂载该文件夹时发送。无法保留的保存会在执行保存的程序中以错误结束。',
        '<filename>%1</filename> 沒有回應。在它再次回應之前，無法開啟其中的檔案。<nl/>在此期間儲存到 <filename>%2</filename> 的檔案會保留在這台電腦上，並在它回應時或下次掛載該資料夾時傳送。無法保留的儲存會在執行儲存的程式中以錯誤結束。'],
    "The administrator's password was not given, so <filename>%1</filename> was not mounted.": [
        'Nie podano hasła administratora, więc <filename>%1</filename> nie został zamontowany.',
        'A senha do administrador não foi informada, então <filename>%1</filename> não foi montada.',
        'Le mot de passe de l’administrateur n’a pas été saisi, <filename>%1</filename> n’a donc pas été monté.',
        'Das Passwort des Administrators wurde nicht eingegeben, daher wurde <filename>%1</filename> nicht eingehängt.',
        'No se indicó la contraseña del administrador, así que <filename>%1</filename> no se montó.',
        '管理者のパスワードが入力されなかったため、<filename>%1</filename> はマウントされませんでした。',
        '관리자 암호를 입력하지 않아 <filename>%1</filename>을(를) 마운트하지 않았습니다.',
        '未输入管理员密码，因此没有挂载 <filename>%1</filename>。',
        '未輸入管理員密碼，因此沒有掛載 <filename>%1</filename>。'],
    'The helper that mounts by the kernel could not run: %1': [
        'Nie udało się uruchomić programu pomocniczego, który montuje przez jądro: %1', 'O auxiliar que monta pelo kernel não pôde ser executado: %1',
        'L’assistant qui monte par le noyau n’a pas pu être lancé : %1', 'Das Hilfsprogramm, das über den Kernel einhängt, konnte nicht ausgeführt werden: %1',
        'No se pudo ejecutar el auxiliar que monta mediante el núcleo: %1', 'カーネルでマウントするヘルパーを実行できませんでした: %1',
        '커널로 마운트하는 도우미를 실행할 수 없습니다: %1', '无法运行通过内核挂载的辅助程序：%1', '無法執行透過核心掛載的輔助程式：%1'],
    "The address <filename>%1</filename> has a character the kernel's mount cannot take safely (a comma or a backslash), so it was not mounted.": [
        'Adres <filename>%1</filename> zawiera znak, którego montowanie przez jądro nie przyjmie bezpiecznie (przecinek lub ukośnik wsteczny), więc nie został zamontowany.',
        'O endereço <filename>%1</filename> tem um caractere que a montagem do kernel não aceita com segurança (uma vírgula ou uma barra invertida), então não foi montado.',
        'L’adresse <filename>%1</filename> contient un caractère que le montage par le noyau ne peut pas accepter sans risque (une virgule ou une barre oblique inverse), elle n’a donc pas été montée.',
        'Die Adresse <filename>%1</filename> enthält ein Zeichen, das das Einhängen über den Kernel nicht sicher annehmen kann (ein Komma oder einen Rückstrich), daher wurde sie nicht eingehängt.',
        'La dirección <filename>%1</filename> tiene un carácter que el montaje del núcleo no puede aceptar con seguridad (una coma o una barra invertida), así que no se montó.',
        'アドレス <filename>%1</filename> には、カーネルのマウントが安全に受け取れない文字 (カンマまたはバックスラッシュ) が含まれているため、マウントされませんでした。',
        '주소 <filename>%1</filename>에 커널 마운트가 안전하게 받을 수 없는 문자(쉼표 또는 백슬래시)가 있어 마운트하지 않았습니다.',
        '地址 <filename>%1</filename> 中有内核挂载无法安全接受的字符（逗号或反斜杠），因此没有挂载。',
        '位址 <filename>%1</filename> 中有核心掛載無法安全接受的字元（逗號或反斜線），因此沒有掛載。'],
    '<filename>%1</filename> cannot be the mount point: it must be a folder reached without symbolic links.': [
        '<filename>%1</filename> nie może być punktem montowania: musi to być katalog osiągany bez dowiązań symbolicznych.',
        '<filename>%1</filename> não pode ser o ponto de montagem: deve ser uma pasta alcançada sem links simbólicos.',
        '<filename>%1</filename> ne peut pas être le point de montage : ce doit être un dossier atteint sans lien symbolique.',
        '<filename>%1</filename> kann nicht der Einhängepunkt sein: Es muss ein Ordner sein, der ohne symbolische Verknüpfungen erreicht wird.',
        '<filename>%1</filename> no puede ser el punto de montaje: debe ser una carpeta a la que se llegue sin enlaces simbólicos.',
        '<filename>%1</filename> はマウントポイントにできません: シンボリックリンクを経由せずにたどれるフォルダーである必要があります。',
        '<filename>%1</filename>은(는) 마운트 지점이 될 수 없습니다: 심볼릭 링크 없이 도달하는 폴더여야 합니다.',
        '<filename>%1</filename> 不能作为挂载点：它必须是不经过符号链接即可到达的文件夹。',
        '<filename>%1</filename> 不能作為掛載點：它必須是不經過符號連結即可到達的資料夾。'],
    '<filename>%1</filename> cannot be the mount point: it is not your own folder.': [
        '<filename>%1</filename> nie może być punktem montowania: to nie jest Twój katalog.',
        '<filename>%1</filename> não pode ser o ponto de montagem: não é uma pasta sua.',
        '<filename>%1</filename> ne peut pas être le point de montage : ce n’est pas votre propre dossier.',
        '<filename>%1</filename> kann nicht der Einhängepunkt sein: Es ist nicht Ihr eigener Ordner.',
        '<filename>%1</filename> no puede ser el punto de montaje: no es una carpeta suya.',
        '<filename>%1</filename> はマウントポイントにできません: あなた自身のフォルダーではありません。',
        '<filename>%1</filename>은(는) 마운트 지점이 될 수 없습니다: 본인의 폴더가 아닙니다.',
        '<filename>%1</filename> 不能作为挂载点：它不是您自己的文件夹。',
        '<filename>%1</filename> 不能作為掛載點：它不是您自己的資料夾。'],
    'The kernel could not mount <filename>%1</filename>: %2': [
        'Jądro nie mogło zamontować <filename>%1</filename>: %2', 'O kernel não conseguiu montar <filename>%1</filename>: %2',
        'Le noyau n’a pas pu monter <filename>%1</filename> : %2', 'Der Kernel konnte <filename>%1</filename> nicht einhängen: %2',
        'El núcleo no pudo montar <filename>%1</filename>: %2', 'カーネルは <filename>%1</filename> をマウントできませんでした: %2',
        '커널이 <filename>%1</filename>을(를) 마운트할 수 없습니다: %2', '内核无法挂载 <filename>%1</filename>：%2', '核心無法掛載 <filename>%1</filename>：%2'],
    '%1 does not answer.': ['%1 nie odpowiada.', '%1 não responde.', '%1 ne répond pas.', '%1 antwortet nicht.', '%1 no responde.',
                            '%1 が応答しません。', '%1이(가) 응답하지 않습니다.', '%1 没有响应。', '%1 沒有回應。'],
    "%1 uses another port than Samba's own, which the kernel's mount is not given.": [
        '%1 używa innego portu niż port Samby, a montowanie przez jądro go nie otrzymuje.',
        '%1 usa outra porta que não a do Samba, e a montagem do kernel não a recebe.',
        '%1 utilise un autre port que celui de Samba, et le montage par le noyau ne le reçoit pas.',
        '%1 verwendet einen anderen Port als den von Samba, und das Einhängen über den Kernel erhält ihn nicht.',
        '%1 usa otro puerto que no es el de Samba, y el montaje del núcleo no lo recibe.',
        '%1 は Samba 本来のポートとは別のポートを使っており、カーネルのマウントにはそのポートは渡されません。',
        '%1은(는) Samba 고유 포트가 아닌 다른 포트를 사용하며, 커널 마운트에는 그 포트가 전달되지 않습니다.',
        '%1 使用的不是 Samba 自己的端口，而内核挂载不会获得该端口。',
        '%1 使用的不是 Samba 自己的連接埠，而核心掛載不會取得該連接埠。'],
    "Waiting for the administrator's password": ['Oczekiwanie na hasło administratora', 'Aguardando a senha do administrador',
                                                 'En attente du mot de passe de l’administrateur', 'Warten auf das Passwort des Administrators',
                                                 'Esperando la contraseña del administrador', '管理者のパスワードを待っています', '관리자 암호를 기다리는 중',
                                                 '正在等待管理员密码', '正在等待管理員密碼'],
    'A fish folder is reached by running commands in a shell on the other computer, and no program on this computer can turn that into a folder for every program without freezing the file manager while the computer does not answer. So it cannot be mounted.<nl/>If the other computer offers SFTP, which it usually does, open the same folder as <filename>%1</filename> and mount that.': [
        'Do katalogu fish dociera się, uruchamiając polecenia w powłoce na drugim komputerze, a żaden program na tym komputerze nie zamieni tego w katalog dla wszystkich programów bez zamrażania menedżera plików, gdy tamten komputer nie odpowiada. Dlatego nie można go zamontować.<nl/>Jeśli drugi komputer oferuje SFTP, co zwykle robi, otwórz ten sam katalog jako <filename>%1</filename> i zamontuj go.',
        'Uma pasta fish é acessada executando comandos num shell do outro computador, e nenhum programa deste computador consegue transformar isso numa pasta para todos os programas sem congelar o gerenciador de arquivos enquanto o computador não responde. Por isso ela não pode ser montada.<nl/>Se o outro computador oferece SFTP, o que costuma fazer, abra a mesma pasta como <filename>%1</filename> e monte essa.',
        'Un dossier fish est atteint en exécutant des commandes dans un shell de l’autre ordinateur, et aucun programme de cet ordinateur ne peut en faire un dossier pour tous les programmes sans figer le gestionnaire de fichiers lorsque l’autre ordinateur ne répond pas. Il ne peut donc pas être monté.<nl/>Si l’autre ordinateur propose SFTP, ce qui est généralement le cas, ouvrez le même dossier en tant que <filename>%1</filename> et montez celui-ci.',
        'Ein fish-Ordner wird erreicht, indem Befehle in einer Shell auf dem anderen Computer ausgeführt werden, und kein Programm auf diesem Computer kann daraus einen Ordner für alle Programme machen, ohne die Dateiverwaltung einzufrieren, während der Computer nicht antwortet. Deshalb kann er nicht eingehängt werden.<nl/>Wenn der andere Computer SFTP anbietet, was meistens der Fall ist, öffnen Sie denselben Ordner als <filename>%1</filename> und hängen Sie diesen ein.',
        'A una carpeta fish se llega ejecutando órdenes en un intérprete del otro equipo, y ningún programa de este equipo puede convertir eso en una carpeta para todos los programas sin congelar el gestor de archivos mientras el equipo no responde. Por eso no se puede montar.<nl/>Si el otro equipo ofrece SFTP, como suele hacer, abra la misma carpeta como <filename>%1</filename> y monte esa.',
        'fish フォルダーは相手のコンピューターのシェルでコマンドを実行してアクセスするもので、相手が応答しない間にファイルマネージャーを固まらせずに、それをすべてのプログラム用のフォルダーにできるプログラムはこのコンピューターにありません。そのためマウントできません。<nl/>相手のコンピューターが SFTP を提供していれば (通常は提供しています)、同じフォルダーを <filename>%1</filename> として開き、そちらをマウントしてください。',
        'fish 폴더는 상대 컴퓨터의 셸에서 명령을 실행하여 접근하며, 상대가 응답하지 않는 동안 파일 관리자를 멈추지 않고 이를 모든 프로그램용 폴더로 만들 수 있는 프로그램이 이 컴퓨터에는 없습니다. 그래서 마운트할 수 없습니다.<nl/>상대 컴퓨터가 SFTP를 제공한다면(보통 제공합니다) 같은 폴더를 <filename>%1</filename>(으)로 열어 그것을 마운트하십시오.',
        'fish 文件夹通过在另一台计算机的 shell 中运行命令来访问，而这台计算机上没有任何程序能把它变成供所有程序使用的文件夹，又不在那台计算机不响应时冻结文件管理器。因此它无法挂载。<nl/>如果另一台计算机提供 SFTP（通常都会），请以 <filename>%1</filename> 打开同一个文件夹并挂载它。',
        'fish 資料夾是透過在另一台電腦的 shell 中執行指令來存取，而這台電腦上沒有任何程式能把它變成供所有程式使用的資料夾，又不在那台電腦不回應時凍結檔案管理員。因此它無法掛載。<nl/>如果另一台電腦提供 SFTP（通常都會），請以 <filename>%1</filename> 開啟同一個資料夾並掛載它。'],
    'Folders reached through %1 cannot be mounted: no program on this computer mounts them as a folder that every program can open.': [
        'Katalogów osiąganych przez %1 nie można zamontować: żaden program na tym komputerze nie montuje ich jako katalogu, który może otworzyć każdy program.',
        'Pastas acessadas por %1 não podem ser montadas: nenhum programa deste computador as monta como uma pasta que todo programa possa abrir.',
        'Les dossiers atteints par %1 ne peuvent pas être montés : aucun programme de cet ordinateur ne les monte comme un dossier que tout programme peut ouvrir.',
        'Über %1 erreichte Ordner können nicht eingehängt werden: Kein Programm auf diesem Computer hängt sie als Ordner ein, den jedes Programm öffnen kann.',
        'Las carpetas a las que se llega mediante %1 no se pueden montar: ningún programa de este equipo las monta como una carpeta que cualquier programa pueda abrir.',
        '%1 でアクセスするフォルダーはマウントできません: このコンピューターには、それをどのプログラムでも開けるフォルダーとしてマウントするプログラムがありません。',
        '%1(으)로 접근하는 폴더는 마운트할 수 없습니다: 이 컴퓨터에는 그것을 모든 프로그램이 열 수 있는 폴더로 마운트하는 프로그램이 없습니다.',
        '通过 %1 访问的文件夹无法挂载：这台计算机上没有程序能把它们挂载为所有程序都能打开的文件夹。',
        '透過 %1 存取的資料夾無法掛載：這台電腦上沒有程式能把它們掛載為所有程式都能開啟的資料夾。'],
    "The key of <filename>%1</filename> is not in this computer's list of known servers, so its identity cannot be checked. Open the folder in Dolphin once, accept the key it shows, and mount it again.": [
        'Klucza <filename>%1</filename> nie ma na liście znanych serwerów tego komputera, więc nie da się sprawdzić jego tożsamości. Otwórz raz katalog w Dolphinie, zaakceptuj pokazany klucz i zamontuj go ponownie.',
        'A chave de <filename>%1</filename> não está na lista de servidores conhecidos deste computador, então sua identidade não pode ser verificada. Abra a pasta no Dolphin uma vez, aceite a chave que ele mostra e monte de novo.',
        'La clé de <filename>%1</filename> ne figure pas dans la liste des serveurs connus de cet ordinateur, son identité ne peut donc pas être vérifiée. Ouvrez une fois le dossier dans Dolphin, acceptez la clé affichée, puis montez-le de nouveau.',
        'Der Schlüssel von <filename>%1</filename> steht nicht in der Liste der bekannten Server dieses Computers, daher lässt sich seine Identität nicht prüfen. Öffnen Sie den Ordner einmal in Dolphin, akzeptieren Sie den angezeigten Schlüssel und hängen Sie ihn erneut ein.',
        'La clave de <filename>%1</filename> no está en la lista de servidores conocidos de este equipo, así que no se puede comprobar su identidad. Abra la carpeta una vez en Dolphin, acepte la clave que muestra y vuelva a montarla.',
        '<filename>%1</filename> の鍵がこのコンピューターの既知のサーバー一覧にないため、その正当性を確認できません。Dolphin でフォルダーを一度開き、表示される鍵を受け入れてから、もう一度マウントしてください。',
        '<filename>%1</filename>의 키가 이 컴퓨터의 알려진 서버 목록에 없어 신원을 확인할 수 없습니다. Dolphin에서 폴더를 한 번 열어 표시되는 키를 수락한 뒤 다시 마운트하십시오.',
        '<filename>%1</filename> 的密钥不在这台计算机的已知服务器列表中，因此无法验证其身份。请在 Dolphin 中打开一次该文件夹，接受它显示的密钥，然后重新挂载。',
        '<filename>%1</filename> 的金鑰不在這台電腦的已知伺服器清單中，因此無法驗證其身分。請在 Dolphin 中開啟一次該資料夾，接受它顯示的金鑰，然後重新掛載。'],
    "<filename>%1</filename> asks a question that only a window can answer, such as whether to trust the server's key. Open it once in Dolphin, answer there, and mount it again.": [
        '<filename>%1</filename> zadaje pytanie, na które może odpowiedzieć tylko okno, na przykład czy ufać kluczowi serwera. Otwórz go raz w Dolphinie, odpowiedz tam i zamontuj ponownie.',
        '<filename>%1</filename> faz uma pergunta que só uma janela pode responder, como confiar ou não na chave do servidor. Abra-a uma vez no Dolphin, responda lá e monte de novo.',
        '<filename>%1</filename> pose une question à laquelle seule une fenêtre peut répondre, par exemple s’il faut faire confiance à la clé du serveur. Ouvrez-le une fois dans Dolphin, répondez-y, puis montez-le de nouveau.',
        '<filename>%1</filename> stellt eine Frage, die nur ein Fenster beantworten kann, etwa ob dem Schlüssel des Servers vertraut werden soll. Öffnen Sie ihn einmal in Dolphin, antworten Sie dort und hängen Sie ihn erneut ein.',
        '<filename>%1</filename> hace una pregunta que solo una ventana puede responder, como si confiar en la clave del servidor. Ábrala una vez en Dolphin, responda allí y vuelva a montarla.',
        '<filename>%1</filename> は、サーバーの鍵を信頼するかどうかなど、ウィンドウでしか答えられない質問をしています。Dolphin で一度開いてそこで答え、もう一度マウントしてください。',
        '<filename>%1</filename>이(가) 서버 키를 신뢰할지 등 창에서만 답할 수 있는 질문을 합니다. Dolphin에서 한 번 열어 그곳에서 답한 뒤 다시 마운트하십시오.',
        '<filename>%1</filename> 提出了一个只能在窗口中回答的问题，例如是否信任服务器的密钥。请在 Dolphin 中打开一次，在那里回答，然后重新挂载。',
        '<filename>%1</filename> 提出了一個只能在視窗中回答的問題，例如是否信任伺服器的金鑰。請在 Dolphin 中開啟一次，在那裡回答，然後重新掛載。'],
    'Waiting for KDE Wallet to be opened': ['Oczekiwanie na otwarcie Portfela KDE', 'Aguardando a abertura da Carteira do KDE', 'En attente de l’ouverture du portefeuille KDE',
                                            'Warten auf das Öffnen der KDE-Brieftasche', 'Esperando a que se abra la cartera de KDE', 'KDE ウォレットが開かれるのを待っています',
                                            'KDE 지갑이 열리기를 기다리는 중', '正在等待打开 KDE 钱包', '正在等待開啟 KDE 錢包'],
    "This computer's kernel cannot name a mount uniquely, which the safe unmount of a mount by the system needs, so <filename>%1</filename> was not mounted.": [
        'Jądro tego komputera nie potrafi jednoznacznie nazwać montowania, czego wymaga bezpieczne odmontowanie montowania wykonanego przez system, więc <filename>%1</filename> nie został zamontowany.',
        'O kernel deste computador não consegue identificar uma montagem de forma única, o que a desmontagem segura de uma montagem feita pelo sistema exige; por isso <filename>%1</filename> não foi montada.',
        'Le noyau de cet ordinateur ne peut pas identifier un montage de façon unique, ce que le démontage sûr d’un montage fait par le système exige ; <filename>%1</filename> n’a donc pas été monté.',
        'Der Kernel dieses Computers kann eine Einhängung nicht eindeutig benennen, was das sichere Aushängen einer Einhängung durch das System braucht; daher wurde <filename>%1</filename> nicht eingehängt.',
        'El núcleo de este equipo no puede identificar un montaje de forma única, lo que necesita el desmontaje seguro de un montaje hecho por el sistema; por eso <filename>%1</filename> no se montó.',
        'このコンピューターのカーネルはマウントを一意に識別できません。システムによるマウントを安全にアンマウントするにはそれが必要なため、<filename>%1</filename> はマウントされませんでした。',
        '이 컴퓨터의 커널은 마운트를 고유하게 식별할 수 없습니다. 시스템이 만든 마운트를 안전하게 해제하려면 그것이 필요하므로 <filename>%1</filename>을(를) 마운트하지 않았습니다.',
        '这台计算机的内核无法唯一地标识一个挂载，而安全卸载由系统挂载的文件夹需要这一点，因此没有挂载 <filename>%1</filename>。',
        '這台電腦的核心無法唯一地識別一個掛載，而安全卸載由系統掛載的資料夾需要這一點，因此沒有掛載 <filename>%1</filename>。'],
    "<filename>%1</filename> was mounted, but the system could not keep its record of the mount, without which it could not unmount it again; so the mount was undone. %2": [
        '<filename>%1</filename> został zamontowany, ale system nie mógł zachować zapisu o tym montowaniu, bez którego nie mógłby go potem odmontować; dlatego montowanie zostało cofnięte. %2',
        '<filename>%1</filename> foi montada, mas o sistema não conseguiu guardar o registro dessa montagem, sem o qual não poderia desmontá-la depois; por isso a montagem foi desfeita. %2',
        '<filename>%1</filename> a été monté, mais le système n’a pas pu conserver la trace de ce montage, sans laquelle il ne pourrait plus le démonter ; le montage a donc été annulé. %2',
        '<filename>%1</filename> wurde eingehängt, aber das System konnte seinen Eintrag über die Einhängung nicht behalten, ohne den es sie nicht wieder aushängen könnte; daher wurde die Einhängung rückgängig gemacht. %2',
        '<filename>%1</filename> se montó, pero el sistema no pudo conservar su registro del montaje, sin el cual no podría volver a desmontarlo; por eso el montaje se deshizo. %2',
        '<filename>%1</filename> はマウントされましたが、システムはそのマウントの記録を保持できませんでした。記録がないと後でアンマウントできないため、マウントを取り消しました。%2',
        '<filename>%1</filename>을(를) 마운트했지만 시스템이 그 마운트의 기록을 보관할 수 없었습니다. 기록이 없으면 나중에 마운트 해제할 수 없으므로 마운트를 취소했습니다. %2',
        '<filename>%1</filename> 已挂载，但系统无法保留此次挂载的记录，没有这份记录就无法再卸载它，因此已撤销挂载。%2',
        '<filename>%1</filename> 已掛載，但系統無法保留這次掛載的紀錄，沒有這份紀錄就無法再卸載它，因此已撤銷掛載。%2'],
    '<filename>%1</filename> does not let you save <filename>%2</filename> there (%3). The file stays on this computer, in <filename>%4</filename>, and is not sent.': [
        '<filename>%1</filename> nie pozwala zapisać tam <filename>%2</filename> (%3). Plik zostaje na tym komputerze, w <filename>%4</filename>, i nie jest wysyłany.',
        '<filename>%1</filename> não permite salvar <filename>%2</filename> ali (%3). O arquivo fica neste computador, em <filename>%4</filename>, e não é enviado.',
        '<filename>%1</filename> ne vous permet pas d’y enregistrer <filename>%2</filename> (%3). Le fichier reste sur cet ordinateur, dans <filename>%4</filename>, et n’est pas envoyé.',
        '<filename>%1</filename> lässt Sie <filename>%2</filename> dort nicht speichern (%3). Die Datei bleibt auf diesem Computer, in <filename>%4</filename>, und wird nicht gesendet.',
        '<filename>%1</filename> no le permite guardar <filename>%2</filename> allí (%3). El archivo se queda en este equipo, en <filename>%4</filename>, y no se envía.',
        '<filename>%1</filename> では <filename>%2</filename> をそこに保存できません (%3)。ファイルはこのコンピューターの <filename>%4</filename> に残り、送信されません。',
        '<filename>%1</filename>에서는 <filename>%2</filename>을(를) 그곳에 저장할 수 없습니다(%3). 파일은 이 컴퓨터의 <filename>%4</filename>에 남으며 전송되지 않습니다.',
        '<filename>%1</filename> 不允许您在那里保存 <filename>%2</filename>（%3）。该文件留在这台计算机的 <filename>%4</filename> 中，不会被发送。',
        '<filename>%1</filename> 不允許您在那裡儲存 <filename>%2</filename>（%3）。該檔案留在這台電腦的 <filename>%4</filename> 中，不會被傳送。'],
    "Without the administrator's password": ['Bez hasła administratora', 'Sem a senha do administrador', 'Sans le mot de passe de l’administrateur',
                                             'Ohne das Passwort des Administrators', 'Sin la contraseña del administrador', '管理者のパスワードなし',
                                             '관리자 암호 없이', '无需管理员密码', '無需管理員密碼'],
    'A server that stops answering never freezes the file manager or the desktop.': [
        'Serwer, który przestaje odpowiadać, nigdy nie zamraża menedżera plików ani pulpitu.',
        'Um servidor que para de responder nunca congela o gerenciador de arquivos nem a área de trabalho.',
        'Un serveur qui cesse de répondre ne fige jamais le gestionnaire de fichiers ni le bureau.',
        'Ein Server, der nicht mehr antwortet, friert weder die Dateiverwaltung noch die Arbeitsfläche ein.',
        'Un servidor que deja de responder nunca congela el gestor de archivos ni el escritorio.',
        '応答しなくなったサーバーが、ファイルマネージャーやデスクトップを固まらせることはありません。',
        '응답을 멈춘 서버가 파일 관리자나 데스크톱을 멈추게 하는 일은 없습니다.',
        '停止响应的服务器绝不会冻结文件管理器或桌面。',
        '停止回應的伺服器絕不會凍結檔案管理員或桌面。'],
    'Faster, needs the administrator': ['Szybciej, wymaga administratora', 'Mais rápido, exige o administrador', 'Plus rapide, nécessite l’administrateur',
                                        'Schneller, erfordert den Administrator', 'Más rápido, requiere al administrador', '高速、管理者が必要',
                                        '더 빠름, 관리자 필요', '更快，需要管理员', '更快，需要管理員'],
    "Mounted by the system itself, which reads files faster. Asks for the administrator's password to mount and to unmount it, and at the first login after the computer starts.": [
        'Montowany przez sam system, który szybciej czyta pliki. Pyta o hasło administratora przy montowaniu i odmontowywaniu oraz przy pierwszym logowaniu po uruchomieniu komputera.',
        'Montada pelo próprio sistema, que lê os arquivos mais rápido. Pede a senha do administrador para montar e desmontar, e no primeiro login depois que o computador liga.',
        'Monté par le système lui-même, qui lit les fichiers plus vite. Demande le mot de passe de l’administrateur pour le monter et le démonter, et à la première connexion après le démarrage de l’ordinateur.',
        'Vom System selbst eingehängt, das Dateien schneller liest. Fragt nach dem Passwort des Administrators beim Ein- und Aushängen sowie bei der ersten Anmeldung nach dem Start des Computers.',
        'Montada por el propio sistema, que lee los archivos más rápido. Pide la contraseña del administrador para montarla y desmontarla, y en el primer inicio de sesión tras encender el equipo.',
        'システム自体がマウントし、ファイルの読み込みが速くなります。マウントとアンマウントのとき、そしてコンピューター起動後の最初のログイン時に管理者のパスワードを求めます。',
        '시스템이 직접 마운트하며 파일을 더 빨리 읽습니다. 마운트하고 마운트 해제할 때, 그리고 컴퓨터를 켠 뒤 처음 로그인할 때 관리자 암호를 묻습니다.',
        '由系统本身挂载，读取文件更快。挂载和卸载时，以及计算机启动后首次登录时，会要求输入管理员密码。',
        '由系統本身掛載，讀取檔案更快。掛載和卸載時，以及電腦啟動後首次登入時，會要求輸入管理員密碼。'],
    "This kind of folder is mounted by the system itself, which asks for the administrator's password to mount and to unmount it, and at the first login after the computer starts.": [
        'Ten rodzaj katalogu montuje sam system, który pyta o hasło administratora przy montowaniu i odmontowywaniu oraz przy pierwszym logowaniu po uruchomieniu komputera.',
        'Este tipo de pasta é montado pelo próprio sistema, que pede a senha do administrador para montar e desmontar, e no primeiro login depois que o computador liga.',
        'Ce type de dossier est monté par le système lui-même, qui demande le mot de passe de l’administrateur pour le monter et le démonter, et à la première connexion après le démarrage de l’ordinateur.',
        'Diese Art Ordner wird vom System selbst eingehängt, das beim Ein- und Aushängen sowie bei der ersten Anmeldung nach dem Start des Computers nach dem Passwort des Administrators fragt.',
        'Este tipo de carpeta lo monta el propio sistema, que pide la contraseña del administrador para montarla y desmontarla, y en el primer inicio de sesión tras encender el equipo.',
        'この種類のフォルダーはシステム自体がマウントし、マウントとアンマウントのとき、そしてコンピューター起動後の最初のログイン時に管理者のパスワードを求めます。',
        '이 종류의 폴더는 시스템이 직접 마운트하며, 마운트하고 마운트 해제할 때, 그리고 컴퓨터를 켠 뒤 처음 로그인할 때 관리자 암호를 묻습니다.',
        '此类文件夹由系统本身挂载，挂载和卸载时以及计算机启动后首次登录时会要求输入管理员密码。',
        '此類資料夾由系統本身掛載，掛載和卸載時以及電腦啟動後首次登入時會要求輸入管理員密碼。'],
    "the administrator's password was not given.": ['nie podano hasła administratora.', 'a senha do administrador não foi informada.',
                                                    'le mot de passe de l’administrateur n’a pas été saisi.', 'das Passwort des Administrators wurde nicht eingegeben.',
                                                    'no se indicó la contraseña del administrador.', '管理者のパスワードが入力されませんでした。', '관리자 암호를 입력하지 않았습니다.',
                                                    '未输入管理员密码。', '未輸入管理員密碼。'],
    'it was not mounted by this action for you.': ['nie został zamontowany przez tę czynność dla Ciebie.', 'ela não foi montada por esta ação para você.',
                                                   'il n’a pas été monté par cette action pour vous.', 'er wurde nicht durch diese Aktion für Sie eingehängt.',
                                                   'no la montó esta acción para usted.', 'この操作であなたのためにマウントされたものではありません。',
                                                   '이 작업으로 사용자를 위해 마운트된 것이 아닙니다.', '它不是由此操作为您挂载的。', '它不是由此操作為您掛載的。'],
})
# a message with plural forms: per language, its forms in the language's order (Plural-Forms)
PLURALS = {
    'One file saved in <filename>%2</filename> has not been sent to <filename>%3</filename> yet, because it did not answer. If you unmount now, the file stays on this computer and is sent the next time the folder is mounted.': [
        ['%1 plik zapisany w <filename>%2</filename> nie został jeszcze wysłany do <filename>%3</filename>, bo nie odpowiadał. Jeśli odmontujesz teraz, plik zostanie na tym komputerze i zostanie wysłany przy następnym zamontowaniu katalogu.',
         '%1 pliki zapisane w <filename>%2</filename> nie zostały jeszcze wysłane do <filename>%3</filename>, bo nie odpowiadał. Jeśli odmontujesz teraz, pliki zostaną na tym komputerze i zostaną wysłane przy następnym zamontowaniu katalogu.',
         '%1 plików zapisanych w <filename>%2</filename> nie zostało jeszcze wysłanych do <filename>%3</filename>, bo nie odpowiadał. Jeśli odmontujesz teraz, pliki zostaną na tym komputerze i zostaną wysłane przy następnym zamontowaniu katalogu.'],
        ['%1 arquivo salvo em <filename>%2</filename> ainda não foi enviado a <filename>%3</filename>, porque ele não respondia. Se desmontar agora, o arquivo fica neste computador e é enviado na próxima vez que a pasta for montada.',
         '%1 arquivos salvos em <filename>%2</filename> ainda não foram enviados a <filename>%3</filename>, porque ele não respondia. Se desmontar agora, os arquivos ficam neste computador e são enviados na próxima vez que a pasta for montada.'],
        ['%1 fichier enregistré dans <filename>%2</filename> n’a pas encore été envoyé à <filename>%3</filename>, car il ne répondait pas. Si vous démontez maintenant, le fichier reste sur cet ordinateur et sera envoyé au prochain montage du dossier.',
         '%1 fichiers enregistrés dans <filename>%2</filename> n’ont pas encore été envoyés à <filename>%3</filename>, car il ne répondait pas. Si vous démontez maintenant, les fichiers restent sur cet ordinateur et seront envoyés au prochain montage du dossier.'],
        ['%1 in <filename>%2</filename> gespeicherte Datei wurde noch nicht an <filename>%3</filename> gesendet, weil er nicht antwortete. Wenn Sie jetzt aushängen, bleibt die Datei auf diesem Computer und wird beim nächsten Einhängen des Ordners gesendet.',
         '%1 in <filename>%2</filename> gespeicherte Dateien wurden noch nicht an <filename>%3</filename> gesendet, weil er nicht antwortete. Wenn Sie jetzt aushängen, bleiben die Dateien auf diesem Computer und werden beim nächsten Einhängen des Ordners gesendet.'],
        ['%1 archivo guardado en <filename>%2</filename> aún no se ha enviado a <filename>%3</filename>, porque no respondía. Si desmonta ahora, el archivo se queda en este equipo y se envía la próxima vez que se monte la carpeta.',
         '%1 archivos guardados en <filename>%2</filename> aún no se han enviado a <filename>%3</filename>, porque no respondía. Si desmonta ahora, los archivos se quedan en este equipo y se envían la próxima vez que se monte la carpeta.'],
        ['<filename>%2</filename> に保存した %1 個のファイルは、<filename>%3</filename> が応答しなかったため、まだ送信されていません。今アンマウントすると、ファイルはこのコンピューターに残り、次にフォルダーをマウントしたときに送信されます。'],
        ['<filename>%2</filename>에 저장한 파일 %1개를 <filename>%3</filename>이(가) 응답하지 않아 아직 보내지 못했습니다. 지금 마운트 해제하면 파일은 이 컴퓨터에 남아 있다가 다음에 폴더를 마운트할 때 전송됩니다.'],
        ['保存在 <filename>%2</filename> 中的 %1 个文件由于 <filename>%3</filename> 没有响应，尚未发送给它。如果现在卸载，这些文件会留在这台计算机上，并在下次挂载该文件夹时发送。'],
        ['儲存在 <filename>%2</filename> 中的 %1 個檔案由於 <filename>%3</filename> 沒有回應，尚未傳送給它。如果現在卸載，這些檔案會留在這台電腦上，並在下次掛載該資料夾時傳送。'],
    ],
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
        mp = re.search(r'^msgid_plural ((?:".*"\n?)+)', block, re.M)
        plural = ''.join(re.findall(r'"((?:[^"\\]|\\.)*)"', mp.group(1))).replace('\\"', '"').replace('\\\\', '\\') if mp else None
        refs = [l for l in block.splitlines() if l.startswith('#')]
        yield refs, (ctx.group(1) if ctx else None), msgid, plural


def main(pot, out):
    items = list(entries(pot))
    missing = [mid for _, _, mid, plural in items if (mid not in PLURALS if plural else mid not in T)]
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
            for refs, ctx, msgid, plural in items:
                for r in refs:
                    f.write(r + '\n')
                if ctx is not None:
                    f.write(f'msgctxt "{ctx}"\n')
                if plural:
                    f.write(f'msgid {po_quote(msgid)}\nmsgid_plural {po_quote(plural)}\n')
                    for n, form in enumerate(PLURALS[msgid][i]):
                        f.write(f'msgstr[{n}] {po_quote(form)}\n')
                    f.write('\n')
                else:
                    f.write(f'msgid {po_quote(msgid)}\nmsgstr {po_quote(T[msgid][i])}\n\n')
    print(f'{len(items)} messages in {len(LANGS)} languages')


if __name__ == '__main__':
    main(sys.argv[1], sys.argv[2])
