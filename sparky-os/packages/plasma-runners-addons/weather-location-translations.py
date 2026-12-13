#!/usr/bin/python3 -I
# Sparky Stereo OS, queue row 769: the nine translations of the weather widget's place found from this computer's
# location (kdeplasma-addons, catalogue plasma_applet_org.kde.plasma.weather), appended to the release's catalogues.
#   weather-location-translations.py SOURCE_TREE OUT.po.patch
# The two choices are Night Light's own strings (plasma-workspace, kcm_nighttime): their translations are KDE's
# translators', copied word for word. The rest is a first draft with AI assistance (Claude), pending review by native
# speakers; pt_BR for Daniel's review. Each language's words for location, weather station and the widget's name are
# the ones its catalogue already uses.
import difflib
import sys
from pathlib import Path

LANGS = ['pl', 'pt_BR', 'fr', 'de', 'es', 'ja', 'ko', 'zh_CN', 'zh_TW']
CATALOGUE = 'plasma_applet_org.kde.plasma.weather.po'

# (context, English, flags, [pl, pt_BR, fr, de, es, ja, ko, zh_CN, zh_TW])
T = [
    ('@option:radio', 'Automatically detect location', '', [
        'Sam wykryj położenie', 'Detectar localização automaticamente', "Détecter automatiquement l'emplacement",
        'Standort automatisch ermitteln', 'Detectar la ubicación automáticamente', '自動で地域を識別', '자동으로 위치 감지',
        '自动检测位置', '自動偵測位置']),
    ('@option:radio', 'Use manual location:', '', [
        'Ręcznie wskażę położenie:', 'Usar localização manual:', 'Utiliser un emplacement manuel :',
        'Manuellen Standort verwenden:', 'Usar ubicación manual:', '手動で設定:', '수동으로 위치 지정:', '手动指定位置：',
        '使用手動輸入的位置：']),
    ('@info', "GeoClue finds this computer's position once, at the accuracy of a city, and %1 is asked for the weather "
              "station nearest to it.", 'kde-format', [
        'GeoClue ustala położenie tego komputera jeden raz, z dokładnością do miasta, a %1 jest pytany o najbliższą stację pogodową.',
        'O GeoClue encontra a posição deste computador uma vez, com a precisão de uma cidade, e %1 é consultado sobre a estação meteorológica mais próxima dela.',
        'GeoClue trouve la position de cet ordinateur une seule fois, avec la précision d’une ville, et %1 est interrogé pour la station météo la plus proche.',
        'GeoClue ermittelt die Position dieses Computers einmal, mit der Genauigkeit einer Stadt, und %1 wird nach der nächstgelegenen Wetterstation gefragt.',
        'GeoClue encuentra la posición de este equipo una vez, con la precisión de una ciudad, y se consulta a %1 por la estación meteorológica más cercana.',
        'GeoClue がこのコンピューターの位置を市区町村の精度で一度だけ求め、最も近い気象観測所を %1 に問い合わせます。',
        'GeoClue가 이 컴퓨터의 위치를 도시 수준의 정확도로 한 번 찾고, 가장 가까운 기상대를 %1에 묻습니다.',
        'GeoClue 以城市级精度查找一次此计算机的位置，然后向 %1 查询离它最近的气象站。',
        'GeoClue 以城市等級的精確度找出一次這部電腦的位置，然後向 %1 查詢離它最近的氣象站。']),
    ('@info', "To find the nearest place, this computer's approximate location, to about a kilometre, is sent once to "
              "%1.", 'kde-format', [
        'Aby znaleźć najbliższe miejsce, przybliżone położenie tego komputera, z dokładnością do około kilometra, jest jednorazowo wysyłane do %1.',
        'Para encontrar o lugar mais próximo, a localização aproximada deste computador, com precisão de cerca de um quilômetro, é enviada uma vez para %1.',
        'Pour trouver le lieu le plus proche, l’emplacement approximatif de cet ordinateur, à environ un kilomètre près, est envoyé une fois à %1.',
        'Um den nächstgelegenen Ort zu finden, wird der ungefähre Standort dieses Computers, auf etwa einen Kilometer genau, einmal an %1 gesendet.',
        'Para encontrar el lugar más cercano, la ubicación aproximada de este equipo, con una precisión de alrededor de un kilómetro, se envía una vez a %1.',
        '最も近い場所を見つけるため、このコンピューターのおおよその位置 (約 1 キロメートルの精度) が %1 に一度だけ送信されます。',
        '가장 가까운 장소를 찾기 위해 이 컴퓨터의 대략적인 위치(약 1킬로미터 정확도)가 %1에 한 번 전송됩니다.',
        '为查找最近的地点，此计算机的大致位置（精确到约一公里）会发送一次给 %1。',
        '為了找出最近的地點，這部電腦的大致位置（精確到約一公里）會傳送一次給 %1。']),
    ('@action:button', 'Detect Again', '', [
        'Wykryj ponownie', 'Detectar novamente', 'Détecter à nouveau', 'Erneut ermitteln', 'Volver a detectar', '再検出',
        '다시 감지', '重新检测', '重新偵測']),
    ('@action:button', 'Try Again', '', [
        'Spróbuj ponownie', 'Tentar novamente', 'Réessayer', 'Erneut versuchen', 'Volver a intentarlo', '再試行', '다시 시도',
        '重试', '重試']),
    ('@info:status', 'Finding this computer\'s location…', '', [
        'Ustalanie położenia tego komputera…', 'Encontrando a localização deste computador…',
        'Recherche de l’emplacement de cet ordinateur…', 'Standort dieses Computers wird ermittelt …',
        'Buscando la ubicación de este equipo…', 'このコンピューターの地域を探しています…', '이 컴퓨터의 위치를 찾는 중…',
        '正在查找此计算机的位置…', '正在尋找這部電腦的位置…']),
    ('@info:status', 'Finding the weather station nearest to this computer…', '', [
        'Szukanie stacji pogodowej najbliższej temu komputerowi…',
        'Encontrando a estação meteorológica mais próxima deste computador…',
        'Recherche de la station météo la plus proche de cet ordinateur…',
        'Die nächstgelegene Wetterstation wird gesucht …', 'Buscando la estación meteorológica más cercana a este equipo…',
        'このコンピューターに最も近い気象観測所を探しています…', '이 컴퓨터에서 가장 가까운 기상대를 찾는 중…',
        '正在查找离此计算机最近的气象站…', '正在尋找離這部電腦最近的氣象站…']),
    ('@info:status', 'The location service is not available', '', [
        'Usługa położenia jest niedostępna', 'O serviço de localização não está disponível',
        'Le service de localisation n’est pas disponible', 'Der Standortdienst ist nicht verfügbar',
        'El servicio de ubicación no está disponible', '位置情報サービスを利用できません', '위치 서비스를 사용할 수 없습니다',
        '位置服务不可用', '位置服務無法使用']),
    ('@info:status', "The location service did not give this computer's location", '', [
        'Usługa położenia nie podała położenia tego komputera', 'O serviço de localização não informou a localização deste computador',
        'Le service de localisation n’a pas donné l’emplacement de cet ordinateur',
        'Der Standortdienst hat den Standort dieses Computers nicht mitgeteilt',
        'El servicio de ubicación no ha dado la ubicación de este equipo',
        '位置情報サービスがこのコンピューターの地域を提供しませんでした', '위치 서비스가 이 컴퓨터의 위치를 알려 주지 않았습니다',
        '位置服务未提供此计算机的位置', '位置服務沒有提供這部電腦的位置']),
    ('@info:status', "This computer's location is not known yet", '', [
        'Położenie tego komputera nie jest jeszcze znane', 'A localização deste computador ainda não é conhecida',
        'L’emplacement de cet ordinateur n’est pas encore connu', 'Der Standort dieses Computers ist noch nicht bekannt',
        'La ubicación de este equipo aún no se conoce', 'このコンピューターの地域はまだ分かりません',
        '이 컴퓨터의 위치를 아직 알 수 없습니다', '尚不知道此计算机的位置', '尚不知道這部電腦的位置']),
    ('@info:status', 'No weather station near this computer', '', [
        'Brak stacji pogodowej w pobliżu tego komputera', 'Nenhuma estação meteorológica perto deste computador',
        'Aucune station météo près de cet ordinateur', 'Keine Wetterstation in der Nähe dieses Computers',
        'No hay ninguna estación meteorológica cerca de este equipo', 'このコンピューターの近くに気象観測所がありません',
        '이 컴퓨터 근처에 기상대가 없습니다', '此计算机附近没有气象站', '這部電腦附近沒有氣象站']),
    ('@info:status', '%1 did not answer', 'kde-format', [
        '%1 nie odpowiada', '%1 não respondeu', '%1 n’a pas répondu', '%1 hat nicht geantwortet', '%1 no ha respondido',
        '%1 から応答がありませんでした', '%1이(가) 응답하지 않았습니다', '%1 没有响应', '%1 沒有回應']),
    ('@info', 'Weather Report finds its place through GeoClue, which did not answer (%1). Install or start GeoClue, or '
              'choose a place by hand.', 'kde-format', [
        'Prognoza pogody ustala swoje położenie przez GeoClue, które nie odpowiedziało (%1). Zainstaluj lub uruchom GeoClue albo wybierz miejsce ręcznie.',
        'A Previsão do tempo encontra sua localização pelo GeoClue, que não respondeu (%1). Instale ou inicie o GeoClue, ou escolha um lugar manualmente.',
        'Bulletin météo trouve son emplacement grâce à GeoClue, qui n’a pas répondu (%1). Installez ou démarrez GeoClue, ou choisissez un lieu à la main.',
        'Wetterbericht ermittelt seinen Ort über GeoClue, das nicht geantwortet hat (%1). Installieren oder starten Sie GeoClue oder wählen Sie einen Ort von Hand.',
        'Informe meteorológico encuentra su lugar mediante GeoClue, que no ha respondido (%1). Instale o inicie GeoClue, o elija un lugar manualmente.',
        '天気予報は GeoClue を通じて地域を求めますが、GeoClue が応答しませんでした (%1)。GeoClue をインストールまたは起動するか、地域を手動で選んでください。',
        '일기 예보는 GeoClue를 통해 위치를 찾지만 GeoClue가 응답하지 않았습니다(%1). GeoClue를 설치하거나 시작하거나, 위치를 직접 선택하십시오.',
        '天气预报通过 GeoClue 查找位置，但 GeoClue 没有响应（%1）。请安装或启动 GeoClue，或手动选择地点。',
        '天氣預報透過 GeoClue 尋找位置，但 GeoClue 沒有回應（%1）。請安裝或啟動 GeoClue，或手動選擇地點。']),
    ('@info', 'GeoClue refused the request (%1). Allow location access for Plasma, or choose a place by hand.',
     'kde-format', [
        'GeoClue odrzuciło żądanie (%1). Zezwól Plasmie na dostęp do położenia albo wybierz miejsce ręcznie.',
        'O GeoClue recusou o pedido (%1). Permita o acesso à localização para o Plasma, ou escolha um lugar manualmente.',
        'GeoClue a refusé la demande (%1). Autorisez l’accès à la localisation pour Plasma, ou choisissez un lieu à la main.',
        'GeoClue hat die Anfrage abgelehnt (%1). Erlauben Sie Plasma den Zugriff auf den Standort oder wählen Sie einen Ort von Hand.',
        'GeoClue ha rechazado la solicitud (%1). Permita el acceso a la ubicación para Plasma, o elija un lugar manualmente.',
        'GeoClue が要求を拒否しました (%1)。Plasma に位置情報へのアクセスを許可するか、地域を手動で選んでください。',
        'GeoClue가 요청을 거부했습니다(%1). Plasma의 위치 접근을 허용하거나 위치를 직접 선택하십시오.',
        'GeoClue 拒绝了请求（%1）。请允许 Plasma 访问位置，或手动选择地点。',
        'GeoClue 拒絕了請求（%1）。請允許 Plasma 存取位置，或手動選擇地點。']),
    ('@info', 'no reply in time', '', [
        'brak odpowiedzi w wyznaczonym czasie',
        'sem resposta a tempo',
        'pas de réponse dans le délai',
        'keine Antwort in der vorgesehenen Zeit',
        'sin respuesta a tiempo',
        '時間内に応答がありません',
        '제한 시간 안에 응답이 없음',
        '未在时限内响应',
        '未在時限內回應']),
    ('@info', 'no answer: GeoClue is waiting for a location agent of this session', '', [
        'brak odpowiedzi: GeoClue czeka na agenta położenia tej sesji',
        'sem resposta: o GeoClue está aguardando um agente de localização desta sessão',
        'pas de réponse : GeoClue attend un agent de localisation de cette session',
        'keine Antwort: GeoClue wartet auf einen Standortagenten dieser Sitzung',
        'sin respuesta: GeoClue está esperando un agente de ubicación de esta sesión',
        '応答なし: GeoClue はこのセッションの位置情報エージェントを待っています',
        '응답 없음: GeoClue가 이 세션의 위치 에이전트를 기다리고 있습니다',
        '无响应：GeoClue 正在等待此会话的位置代理',
        '無回應：GeoClue 正在等待此工作階段的位置代理程式']),
    ('@info', 'GeoClue has found no position for this computer. It needs a network connection or a location set by the '
              'administrator. Weather Report keeps waiting for it; you can also choose a place by hand.', '', [
        'GeoClue nie ustaliło położenia tego komputera. Potrzebuje połączenia sieciowego lub położenia ustawionego przez administratora. Prognoza pogody nadal na nie czeka; możesz też wybrać miejsce ręcznie.',
        'O GeoClue não encontrou a posição deste computador. Ele precisa de uma conexão de rede ou de uma localização definida pelo administrador. A Previsão do tempo continua aguardando; você também pode escolher um lugar manualmente.',
        'GeoClue n’a trouvé aucune position pour cet ordinateur. Il lui faut une connexion réseau ou un emplacement défini par l’administrateur. Bulletin météo continue d’attendre ; vous pouvez aussi choisir un lieu à la main.',
        'GeoClue hat keine Position für diesen Computer gefunden. Dafür braucht es eine Netzwerkverbindung oder einen vom Administrator festgelegten Standort. Wetterbericht wartet weiter darauf; Sie können auch einen Ort von Hand wählen.',
        'GeoClue no ha encontrado ninguna posición para este equipo. Necesita una conexión de red o una ubicación definida por el administrador. Informe meteorológico sigue esperándola; también puede elegir un lugar manualmente.',
        'GeoClue はこのコンピューターの位置を見つけていません。ネットワーク接続か、管理者が設定した位置が必要です。天気予報は引き続き待機します。地域を手動で選ぶこともできます。',
        'GeoClue가 이 컴퓨터의 위치를 찾지 못했습니다. 네트워크 연결이나 관리자가 설정한 위치가 필요합니다. 일기 예보는 계속 기다리며, 위치를 직접 선택할 수도 있습니다.',
        'GeoClue 没有找到此计算机的位置。它需要网络连接或由管理员设置的位置。天气预报会继续等待；您也可以手动选择地点。',
        'GeoClue 沒有找到這部電腦的位置。它需要網路連線或由管理員設定的位置。天氣預報會繼續等待；您也可以手動選擇地點。']),
    ('@info', "%1 knows no place near this computer's location. Choose a place by hand, from %1 or another weather "
              "service.", 'kde-format', [
        '%1 nie zna żadnego miejsca w pobliżu położenia tego komputera. Wybierz miejsce ręcznie, z %1 lub innej usługi pogodowej.',
        '%1 não conhece nenhum lugar perto da localização deste computador. Escolha um lugar manualmente, de %1 ou de outro serviço meteorológico.',
        '%1 ne connaît aucun lieu près de l’emplacement de cet ordinateur. Choisissez un lieu à la main, de %1 ou d’un autre service météo.',
        '%1 kennt keinen Ort in der Nähe des Standorts dieses Computers. Wählen Sie einen Ort von Hand, von %1 oder einem anderen Wetterdienst.',
        '%1 no conoce ningún lugar cerca de la ubicación de este equipo. Elija un lugar manualmente, de %1 o de otro servicio meteorológico.',
        '%1 はこのコンピューターの地域の近くに場所を知りません。%1 または別の気象サービスから地域を手動で選んでください。',
        '%1은(는) 이 컴퓨터 위치 근처의 장소를 알지 못합니다. %1 또는 다른 날씨 서비스에서 위치를 직접 선택하십시오.',
        '%1 不知道此计算机位置附近的任何地点。请从 %1 或其他天气服务手动选择地点。',
        '%1 不知道這部電腦位置附近的任何地點。請從 %1 或其他天氣服務手動選擇地點。']),
    ('@info', 'The weather station nearest to this computer could not be found because %1 did not answer. Check the '
              'network connection and try again, or choose a place by hand. No other weather service is used unless you '
              'choose it.', 'kde-format', [
        'Nie można znaleźć stacji pogodowej najbliższej temu komputerowi, ponieważ %1 nie odpowiada. Sprawdź połączenie sieciowe i spróbuj ponownie albo wybierz miejsce ręcznie. Żadna inna usługa pogodowa nie zostanie użyta bez twojego wyboru.',
        'Não foi possível encontrar a estação meteorológica mais próxima deste computador porque %1 não respondeu. Verifique a conexão de rede e tente novamente, ou escolha um lugar manualmente. Nenhum outro serviço meteorológico é usado sem a sua escolha.',
        'La station météo la plus proche de cet ordinateur n’a pas pu être trouvée, car %1 n’a pas répondu. Vérifiez la connexion réseau et réessayez, ou choisissez un lieu à la main. Aucun autre service météo n’est utilisé sans votre choix.',
        'Die nächstgelegene Wetterstation konnte nicht gefunden werden, weil %1 nicht geantwortet hat. Prüfen Sie die Netzwerkverbindung und versuchen Sie es erneut, oder wählen Sie einen Ort von Hand. Ein anderer Wetterdienst wird nur verwendet, wenn Sie ihn wählen.',
        'No se ha podido encontrar la estación meteorológica más cercana a este equipo porque %1 no ha respondido. Compruebe la conexión de red y vuelva a intentarlo, o elija un lugar manualmente. No se usa ningún otro servicio meteorológico a menos que usted lo elija.',
        '%1 が応答しなかったため、このコンピューターに最も近い気象観測所が見つかりませんでした。ネットワーク接続を確認して再試行するか、地域を手動で選んでください。ほかの気象サービスは、あなたが選ばない限り使われません。',
        '%1이(가) 응답하지 않아 이 컴퓨터에서 가장 가까운 기상대를 찾을 수 없습니다. 네트워크 연결을 확인하고 다시 시도하거나 위치를 직접 선택하십시오. 다른 날씨 서비스는 직접 선택하지 않는 한 사용되지 않습니다.',
        '由于 %1 没有响应，无法找到离此计算机最近的气象站。请检查网络连接后重试，或手动选择地点。除非您选择，否则不会使用其他天气服务。',
        '由於 %1 沒有回應，無法找到離這部電腦最近的氣象站。請檢查網路連線後重試，或手動選擇地點。除非您選擇，否則不會使用其他天氣服務。']),
]


def quote(s):
    return '"' + s.replace('\\', '\\\\').replace('"', '\\"') + '"'


def entries(index):
    out = []
    for context, english, flags, words in T:
        out.append('')
        if flags:
            out.append('#, ' + flags)
        out += ['msgctxt ' + quote(context), 'msgid ' + quote(english), 'msgstr ' + quote(words[index])]
    return out


def main(tree, target):
    tree = Path(tree)
    patch = ['Description: the weather widget\'s place found from this computer\'s location (queue row 769), in nine languages',
             ' Appended to the release\'s plasma_applet_org.kde.plasma.weather catalogues. The two choices are Night',
             ' Light\'s own strings, with KDE\'s translators\' words; the rest is a first draft with AI assistance',
             ' (Claude), pending review by native speakers.',
             'Forwarded: not-needed',
             '']
    for index, lang in enumerate(LANGS):
        rel = f'po/{lang}/{CATALOGUE}'
        old = (tree / rel).read_text(encoding='utf-8').splitlines()
        new = old + entries(index)
        patch += list(difflib.unified_diff(old, new, 'a/' + rel, 'b/' + rel, lineterm='', n=3))
    Path(target).write_text('\n'.join(patch) + '\n', encoding='utf-8')
    print(f'{len(T)} strings in {len(LANGS)} languages: {target}')


if __name__ == '__main__':
    main(*sys.argv[1:3])
