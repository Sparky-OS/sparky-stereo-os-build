/* Copyright 2026 Daniel Campos Ramos. SPDX-License-Identifier: MIT */
/* What the library says when the GPU chosen for players cannot decode a video, in the edition's ten languages
 * (en, pl, pt_BR, fr, de, es, ja, ko, zh_CN, zh_TW). A library does not own its program's locale, so the language comes
 * from the environment, as gettext's does; the table needs no files. Drafted with AI assistance; native review welcome. */
#include "gpu-private.h"
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

static const char *const languages[] = { "en", "pl", "pt_BR", "fr", "de", "es", "ja", "ko", "zh_CN", "zh_TW" };

static const char *const texts[][10] = {
    [MEDIA_GPU_TEXT_PAGE_FAILED] = {
        "The GPU chosen for players in System Settings, Graphics could not be resolved (sparky-stereo-gpu-env exit status %d). This video is decoded in software, on no other GPU.",
        "Nie udało się ustalić procesora graficznego wybranego dla odtwarzaczy w Ustawieniach systemowych, Grafika (kod wyjścia sparky-stereo-gpu-env %d). To wideo jest dekodowane programowo, na żadnym innym procesorze graficznym.",
        "Não foi possível determinar a GPU escolhida para os reprodutores em Configurações do Sistema, Gráficos (código de saída do sparky-stereo-gpu-env %d). Este vídeo é decodificado em software, em nenhuma outra GPU.",
        "Le GPU choisi pour les lecteurs dans Configuration du système, Graphiques n'a pas pu être déterminé (code de sortie de sparky-stereo-gpu-env %d). Cette vidéo est décodée par logiciel, sur aucun autre GPU.",
        "Die in den Systemeinstellungen unter Grafik für Player gewählte GPU konnte nicht ermittelt werden (Exit-Status von sparky-stereo-gpu-env %d). Dieses Video wird in Software dekodiert, auf keiner anderen GPU.",
        "No se pudo determinar la GPU elegida para los reproductores en Preferencias del sistema, Gráficos (estado de salida de sparky-stereo-gpu-env %d). Este vídeo se decodifica por software, en ninguna otra GPU.",
        "システム設定の「グラフィックス」でプレーヤー用に選んだGPUを特定できませんでした (sparky-stereo-gpu-env の終了ステータス %d)。この動画はソフトウェアでデコードし、他のGPUは使いません。",
        "시스템 설정의 그래픽에서 플레이어용으로 선택한 GPU를 확인하지 못했습니다(sparky-stereo-gpu-env 종료 상태 %d). 이 동영상은 소프트웨어로 디코딩하며 다른 GPU는 사용하지 않습니다.",
        "无法确定在“系统设置 > 图形”中为播放器选择的 GPU（sparky-stereo-gpu-env 退出状态 %d）。此视频以软件解码，不使用其他 GPU。",
        "無法確定在「系統設定 > 圖形」中為播放器選擇的 GPU（sparky-stereo-gpu-env 結束狀態 %d）。此影片以軟體解碼，不使用其他 GPU。",
    },
    [MEDIA_GPU_TEXT_NOT_FOUND] = {
        "The GPU chosen for players in System Settings, Graphics (%s) is not among the GPUs this program can open. This video is decoded in software, on no other GPU.",
        "Procesora graficznego wybranego dla odtwarzaczy w Ustawieniach systemowych, Grafika (%s) nie ma wśród procesorów graficznych, które ten program może otworzyć. To wideo jest dekodowane programowo, na żadnym innym procesorze graficznym.",
        "A GPU escolhida para os reprodutores em Configurações do Sistema, Gráficos (%s) não está entre as GPUs que este programa pode abrir. Este vídeo é decodificado em software, em nenhuma outra GPU.",
        "Le GPU choisi pour les lecteurs dans Configuration du système, Graphiques (%s) ne fait pas partie des GPU que ce programme peut ouvrir. Cette vidéo est décodée par logiciel, sur aucun autre GPU.",
        "Die in den Systemeinstellungen unter Grafik für Player gewählte GPU (%s) ist nicht unter den GPUs, die dieses Programm öffnen kann. Dieses Video wird in Software dekodiert, auf keiner anderen GPU.",
        "La GPU elegida para los reproductores en Preferencias del sistema, Gráficos (%s) no figura entre las GPU que este programa puede abrir. Este vídeo se decodifica por software, en ninguna otra GPU.",
        "システム設定の「グラフィックス」でプレーヤー用に選んだGPU (%s) は、このプログラムが開けるGPUの中にありません。この動画はソフトウェアでデコードし、他のGPUは使いません。",
        "시스템 설정의 그래픽에서 플레이어용으로 선택한 GPU(%s)가 이 프로그램이 열 수 있는 GPU 중에 없습니다. 이 동영상은 소프트웨어로 디코딩하며 다른 GPU는 사용하지 않습니다.",
        "在“系统设置 > 图形”中为播放器选择的 GPU（%s）不在此程序可以打开的 GPU 之中。此视频以软件解码，不使用其他 GPU。",
        "在「系統設定 > 圖形」中為播放器選擇的 GPU（%s）不在此程式可以開啟的 GPU 之中。此影片以軟體解碼，不使用其他 GPU。",
    },
    [MEDIA_GPU_TEXT_CANNOT_DECODE] = {
        "The GPU chosen for players, %s, cannot decode this video in hardware. It is decoded in software; to decode it on another GPU instead, turn on Decode on another GPU in System Settings, Graphics.",
        "Procesor graficzny wybrany dla odtwarzaczy, %s, nie może sprzętowo dekodować tego wideo. Jest ono dekodowane programowo; aby zamiast tego dekodować je na innym procesorze graficznym, włącz Dekoduj na innym procesorze graficznym w Ustawieniach systemowych, Grafika.",
        "A GPU escolhida para os reprodutores, %s, não consegue decodificar este vídeo em hardware. Ele é decodificado em software; para decodificá-lo em outra GPU, ative Decodificar em outra GPU em Configurações do Sistema, Gráficos.",
        "Le GPU choisi pour les lecteurs, %s, ne peut pas décoder cette vidéo matériellement. Elle est décodée par logiciel ; pour la décoder plutôt sur un autre GPU, activez Décoder sur un autre GPU dans Configuration du système, Graphiques.",
        "Die für Player gewählte GPU, %s, kann dieses Video nicht in Hardware dekodieren. Es wird in Software dekodiert; um es stattdessen auf einer anderen GPU zu dekodieren, schalten Sie in den Systemeinstellungen unter Grafik „Auf einer anderen GPU dekodieren“ ein.",
        "La GPU elegida para los reproductores, %s, no puede decodificar este vídeo por hardware. Se decodifica por software; para decodificarlo en otra GPU, active Decodificar en otra GPU en Preferencias del sistema, Gráficos.",
        "プレーヤー用に選んだGPU %s は、この動画をハードウェアでデコードできません。ソフトウェアでデコードします。代わりに別のGPUでデコードするには、システム設定の「グラフィックス」で「別のGPUでデコード」をオンにしてください。",
        "플레이어용으로 선택한 GPU %s은(는) 이 동영상을 하드웨어로 디코딩할 수 없습니다. 소프트웨어로 디코딩합니다. 대신 다른 GPU에서 디코딩하려면 시스템 설정의 그래픽에서 '다른 GPU에서 디코딩'을 켜십시오.",
        "为播放器选择的 GPU %s 无法以硬件解码此视频。此视频以软件解码；要改为在另一个 GPU 上解码，请在“系统设置 > 图形”中打开“在另一个 GPU 上解码”。",
        "為播放器選擇的 GPU %s 無法以硬體解碼此影片。此影片以軟體解碼；要改為在另一個 GPU 上解碼，請在「系統設定 > 圖形」中開啟「在另一個 GPU 上解碼」。",
    },
    [MEDIA_GPU_TEXT_OTHER_GPU] = {
        "The GPU chosen for players cannot decode this video in hardware, so it is decoded on %s, as Decode on another GPU allows.",
        "Procesor graficzny wybrany dla odtwarzaczy nie może sprzętowo dekodować tego wideo, więc jest ono dekodowane na %s, na co pozwala Dekoduj na innym procesorze graficznym.",
        "A GPU escolhida para os reprodutores não consegue decodificar este vídeo em hardware, então ele é decodificado em %s, como Decodificar em outra GPU permite.",
        "Le GPU choisi pour les lecteurs ne peut pas décoder cette vidéo matériellement : elle est donc décodée sur %s, comme Décoder sur un autre GPU le permet.",
        "Die für Player gewählte GPU kann dieses Video nicht in Hardware dekodieren, daher wird es auf %s dekodiert, wie „Auf einer anderen GPU dekodieren“ es erlaubt.",
        "La GPU elegida para los reproductores no puede decodificar este vídeo por hardware, así que se decodifica en %s, como permite Decodificar en otra GPU.",
        "プレーヤー用に選んだGPUはこの動画をハードウェアでデコードできないため、「別のGPUでデコード」の設定どおり %s でデコードします。",
        "플레이어용으로 선택한 GPU가 이 동영상을 하드웨어로 디코딩할 수 없어, '다른 GPU에서 디코딩'이 허용하는 대로 %s에서 디코딩합니다.",
        "为播放器选择的 GPU 无法以硬件解码此视频，因此按照“在另一个 GPU 上解码”的设置，在 %s 上解码。",
        "為播放器選擇的 GPU 無法以硬體解碼此影片，因此依照「在另一個 GPU 上解碼」的設定，在 %s 上解碼。",
    },
    [MEDIA_GPU_TEXT_UNKNOWN] = {
        "The GPU chosen for players, %s, could not be asked what it decodes: its VA-API or NVDEC driver did not answer. This video is decoded in software, on no other GPU.",
        "Nie udało się zapytać procesora graficznego wybranego dla odtwarzaczy, %s, co dekoduje: jego sterownik VA-API lub NVDEC nie odpowiedział. To wideo jest dekodowane programowo, na żadnym innym procesorze graficznym.",
        "Não foi possível perguntar à GPU escolhida para os reprodutores, %s, o que ela decodifica: o driver VA-API ou NVDEC dela não respondeu. Este vídeo é decodificado em software, em nenhuma outra GPU.",
        "Le GPU choisi pour les lecteurs, %s, n'a pas pu indiquer ce qu'il décode : son pilote VA-API ou NVDEC n'a pas répondu. Cette vidéo est décodée par logiciel, sur aucun autre GPU.",
        "Die für Player gewählte GPU, %s, konnte nicht gefragt werden, was sie dekodiert: ihr VA-API- oder NVDEC-Treiber hat nicht geantwortet. Dieses Video wird in Software dekodiert, auf keiner anderen GPU.",
        "No se pudo preguntar a la GPU elegida para los reproductores, %s, qué decodifica: su controlador de VA-API o NVDEC no respondió. Este vídeo se decodifica por software, en ninguna otra GPU.",
        "プレーヤー用に選んだGPU %s に、何をデコードできるかを問い合わせられませんでした。VA-API または NVDEC のドライバーが応答しませんでした。この動画はソフトウェアでデコードし、他のGPUは使いません。",
        "플레이어용으로 선택한 GPU %s에 무엇을 디코딩할 수 있는지 물어보지 못했습니다. VA-API 또는 NVDEC 드라이버가 응답하지 않았습니다. 이 동영상은 소프트웨어로 디코딩하며 다른 GPU는 사용하지 않습니다.",
        "无法询问为播放器选择的 GPU %s 能解码什么：它的 VA-API 或 NVDEC 驱动程序没有响应。此视频以软件解码，不使用其他 GPU。",
        "無法詢問為播放器選擇的 GPU %s 能解碼什麼：它的 VA-API 或 NVDEC 驅動程式沒有回應。此影片以軟體解碼，不使用其他 GPU。",
    },
    [MEDIA_GPU_TEXT_COPY_BACK_OFF] = {
        "Decoding in software: this video's conversion needs the decoded pictures in memory, and copying them back from the GPU is off. To copy them back instead, turn on Copy decoded video back in System Settings, Graphics, or choose a copying decoder in the player.",
        "Dekodowanie programowe: konwersja tego wideo potrzebuje zdekodowanych obrazów w pamięci, a kopiowanie ich z powrotem z procesora graficznego jest wyłączone. Aby zamiast tego je kopiować, włącz Kopiuj zdekodowane wideo z powrotem w Ustawieniach systemowych, Grafika, albo wybierz w odtwarzaczu dekoder, który kopiuje.",
        "Decodificando em software: a conversão deste vídeo precisa das imagens decodificadas na memória, e copiá-las de volta da GPU está desligado. Para copiá-las de volta, ative Copiar o vídeo decodificado de volta em Configurações do Sistema, Gráficos, ou escolha no reprodutor um decodificador que copia.",
        "Décodage par logiciel : la conversion de cette vidéo a besoin des images décodées en mémoire, et leur recopie depuis le GPU est désactivée. Pour les recopier plutôt, activez Recopier la vidéo décodée dans Configuration du système, Graphiques, ou choisissez dans le lecteur un décodeur qui recopie.",
        "Dekodierung in Software: Die Umwandlung dieses Videos braucht die dekodierten Bilder im Speicher, und das Zurückkopieren von der GPU ist aus. Um sie stattdessen zurückzukopieren, schalten Sie in den Systemeinstellungen unter Grafik „Dekodiertes Video zurückkopieren“ ein oder wählen Sie im Player einen kopierenden Decoder.",
        "Decodificando por software: la conversión de este vídeo necesita las imágenes decodificadas en memoria, y la copia de vuelta desde la GPU está desactivada. Para copiarlas de vuelta, active Copiar de vuelta el vídeo decodificado en Preferencias del sistema, Gráficos, o elija en el reproductor un decodificador que copie.",
        "ソフトウェアでデコードしています: この動画の変換にはデコードした画像がメモリー上に必要ですが、GPUからのコピーバックはオフです。代わりにコピーバックするには、システム設定の「グラフィックス」で「デコードした動画をコピーして戻す」をオンにするか、プレーヤーでコピーするデコーダーを選んでください。",
        "소프트웨어로 디코딩 중: 이 동영상의 변환에는 디코딩한 이미지가 메모리에 있어야 하는데, GPU에서 다시 복사해 오는 것이 꺼져 있습니다. 대신 다시 복사해 오려면 시스템 설정의 그래픽에서 '디코딩한 비디오를 다시 복사'를 켜거나, 플레이어에서 복사하는 디코더를 선택하십시오.",
        "正在以软件解码：此视频的转换需要内存中的解码画面，而从 GPU 复制回来的功能已关闭。要改为复制回来，请在“系统设置 > 图形”中打开“将解码的视频复制回来”，或在播放器中选择会复制的解码器。",
        "正在以軟體解碼：此影片的轉換需要記憶體中的解碼畫面，而從 GPU 複製回來的功能已關閉。要改為複製回來，請在「系統設定 > 圖形」中開啟「將解碼的視訊複製回來」，或在播放器中選擇會複製的解碼器。",
    },
    [MEDIA_GPU_TEXT_NO_GPU] = {
        "No GPU of this computer can decode this %s video in hardware, so it is decoded in software.",
        "Żaden procesor graficzny tego komputera nie może sprzętowo dekodować tego wideo %s, więc jest ono dekodowane programowo.",
        "Nenhuma GPU deste computador consegue decodificar este vídeo %s em hardware, então ele é decodificado em software.",
        "Aucun GPU de cet ordinateur ne peut décoder matériellement cette vidéo %s : elle est donc décodée par logiciel.",
        "Keine GPU dieses Computers kann dieses %s-Video in Hardware dekodieren, daher wird es in Software dekodiert.",
        "Ninguna GPU de este equipo puede decodificar este vídeo %s por hardware, así que se decodifica por software.",
        "このコンピューターのGPUはどれもこの %s 動画をハードウェアでデコードできないため、ソフトウェアでデコードします。",
        "이 컴퓨터의 어떤 GPU도 이 %s 동영상을 하드웨어로 디코딩할 수 없어 소프트웨어로 디코딩합니다.",
        "此计算机没有任何 GPU 能以硬件解码此 %s 视频，因此以软件解码。",
        "此電腦沒有任何 GPU 能以硬體解碼此 %s 影片，因此以軟體解碼。",
    },
    [MEDIA_GPU_TEXT_NOT_STARTED] = {
        "The hardware decoder chosen for this video, on %s, did not start, so it is decoded in software.",
        "Dekoder sprzętowy wybrany dla tego wideo, na %s, nie uruchomił się, więc jest ono dekodowane programowo.",
        "O decodificador de hardware escolhido para este vídeo, em %s, não iniciou, então ele é decodificado em software.",
        "Le décodeur matériel choisi pour cette vidéo, sur %s, n'a pas démarré : elle est donc décodée par logiciel.",
        "Der für dieses Video gewählte Hardware-Decoder auf %s ist nicht gestartet, daher wird es in Software dekodiert.",
        "El decodificador por hardware elegido para este vídeo, en %s, no se inició, así que se decodifica por software.",
        "この動画用に選んだ %s のハードウェアデコーダーが起動しなかったため、ソフトウェアでデコードします。",
        "이 동영상용으로 선택한 %s의 하드웨어 디코더가 시작되지 않아 소프트웨어로 디코딩합니다.",
        "为此视频选择的 %s 上的硬件解码器未能启动，因此以软件解码。",
        "為此影片選擇的 %s 上的硬體解碼器未能啟動，因此以軟體解碼。",
    },
    [MEDIA_GPU_TEXT_NOT_STARTED_UNNAMED] = {
        "The hardware decoder chosen for this video did not start, so it is decoded in software.",
        "Dekoder sprzętowy wybrany dla tego wideo nie uruchomił się, więc jest ono dekodowane programowo.",
        "O decodificador de hardware escolhido para este vídeo não iniciou, então ele é decodificado em software.",
        "Le décodeur matériel choisi pour cette vidéo n'a pas démarré : elle est donc décodée par logiciel.",
        "Der für dieses Video gewählte Hardware-Decoder ist nicht gestartet, daher wird es in Software dekodiert.",
        "El decodificador por hardware elegido para este vídeo no se inició, así que se decodifica por software.",
        "この動画用に選んだハードウェアデコーダーが起動しなかったため、ソフトウェアでデコードします。",
        "이 동영상용으로 선택한 하드웨어 디코더가 시작되지 않아 소프트웨어로 디코딩합니다.",
        "为此视频选择的硬件解码器未能启动，因此以软件解码。",
        "為此影片選擇的硬體解碼器未能啟動，因此以軟體解碼。",
    },
    [MEDIA_GPU_TEXT_FEWER_BITS] = {
        "The hardware decoder on %s would give this video fewer bits per colour than it has, so it is decoded in software to keep its depth.",
        "Dekoder sprzętowy na %s dałby temu wideo mniej bitów na kolor, niż ono ma, więc jest dekodowane programowo, aby zachować jego głębię.",
        "O decodificador de hardware em %s daria a este vídeo menos bits por cor do que ele tem, então ele é decodificado em software para manter sua profundidade.",
        "Le décodeur matériel sur %s donnerait à cette vidéo moins de bits par couleur qu'elle n'en a : elle est donc décodée par logiciel pour garder sa profondeur.",
        "Der Hardware-Decoder auf %s würde diesem Video weniger Bits pro Farbe geben, als es hat, daher wird es in Software dekodiert, um seine Farbtiefe zu erhalten.",
        "El decodificador por hardware en %s daría a este vídeo menos bits por color de los que tiene, así que se decodifica por software para conservar su profundidad.",
        "%s のハードウェアデコーダーではこの動画の色あたりのビット数が減るため、色深度を保つためにソフトウェアでデコードします。",
        "%s의 하드웨어 디코더는 이 동영상의 색상당 비트 수를 줄이므로, 색 심도를 유지하기 위해 소프트웨어로 디코딩합니다.",
        "%s 上的硬件解码器会使此视频每种颜色的位数少于其原有位数，因此以软件解码以保留其色深。",
        "%s 上的硬體解碼器會使此影片每種顏色的位元數少於其原有位元數，因此以軟體解碼以保留其色深。",
    },
    [MEDIA_GPU_TEXT_FEWER_BITS_UNNAMED] = {
        "The hardware decoder would give this video fewer bits per colour than it has, so it is decoded in software to keep its depth.",
        "Dekoder sprzętowy dałby temu wideo mniej bitów na kolor, niż ono ma, więc jest dekodowane programowo, aby zachować jego głębię.",
        "O decodificador de hardware daria a este vídeo menos bits por cor do que ele tem, então ele é decodificado em software para manter sua profundidade.",
        "Le décodeur matériel donnerait à cette vidéo moins de bits par couleur qu'elle n'en a : elle est donc décodée par logiciel pour garder sa profondeur.",
        "Der Hardware-Decoder würde diesem Video weniger Bits pro Farbe geben, als es hat, daher wird es in Software dekodiert, um seine Farbtiefe zu erhalten.",
        "El decodificador por hardware daría a este vídeo menos bits por color de los que tiene, así que se decodifica por software para conservar su profundidad.",
        "ハードウェアデコーダーではこの動画の色あたりのビット数が減るため、色深度を保つためにソフトウェアでデコードします。",
        "하드웨어 디코더는 이 동영상의 색상당 비트 수를 줄이므로, 색 심도를 유지하기 위해 소프트웨어로 디코딩합니다.",
        "硬件解码器会使此视频每种颜色的位数少于其原有位数，因此以软件解码以保留其色深。",
        "硬體解碼器會使此影片每種顏色的位元數少於其原有位元數，因此以軟體解碼以保留其色深。",
    },
    [MEDIA_GPU_TEXT_DEPTH_MAP] = {
        "No hardware decoder of this computer gives this video's depth map, so it is decoded in software to keep it.",
        "Żaden dekoder sprzętowy tego komputera nie podaje mapy głębi tego wideo, więc jest ono dekodowane programowo, aby ją zachować.",
        "Nenhum decodificador de hardware deste computador fornece o mapa de profundidade deste vídeo, então ele é decodificado em software para mantê-lo.",
        "Aucun décodeur matériel de cet ordinateur ne fournit la carte de profondeur de cette vidéo : elle est donc décodée par logiciel pour la conserver.",
        "Kein Hardware-Decoder dieses Computers liefert die Tiefenkarte dieses Videos, daher wird es in Software dekodiert, um sie zu erhalten.",
        "Ningún decodificador por hardware de este equipo proporciona el mapa de profundidad de este vídeo, así que se decodifica por software para conservarlo.",
        "このコンピューターのハードウェアデコーダーはどれもこの動画の深度マップを出力できないため、深度マップを保つためにソフトウェアでデコードします。",
        "이 컴퓨터의 어떤 하드웨어 디코더도 이 동영상의 깊이 맵을 제공하지 않으므로, 깊이 맵을 유지하기 위해 소프트웨어로 디코딩합니다.",
        "此计算机没有任何硬件解码器能输出此视频的深度图，因此以软件解码以保留深度图。",
        "此電腦沒有任何硬體解碼器能輸出此影片的深度圖，因此以軟體解碼以保留深度圖。",
    },
    [MEDIA_GPU_TEXT_NO_DECODER] = {
        "No hardware decoder of this computer took this video, so it is decoded in software.",
        "Żaden dekoder sprzętowy tego komputera nie przyjął tego wideo, więc jest ono dekodowane programowo.",
        "Nenhum decodificador de hardware deste computador aceitou este vídeo, então ele é decodificado em software.",
        "Aucun décodeur matériel de cet ordinateur n'a accepté cette vidéo : elle est donc décodée par logiciel.",
        "Kein Hardware-Decoder dieses Computers hat dieses Video angenommen, daher wird es in Software dekodiert.",
        "Ningún decodificador por hardware de este equipo aceptó este vídeo, así que se decodifica por software.",
        "このコンピューターのハードウェアデコーダーはどれもこの動画を受け付けなかったため、ソフトウェアでデコードします。",
        "이 컴퓨터의 어떤 하드웨어 디코더도 이 동영상을 받아들이지 않아 소프트웨어로 디코딩합니다.",
        "此计算机没有任何硬件解码器接受此视频，因此以软件解码。",
        "此電腦沒有任何硬體解碼器接受此影片，因此以軟體解碼。",
    },
    [MEDIA_GPU_TEXT_NOT_ANSWERED] = {
        "The driver of %s did not answer what it decodes (VA-API or NVDEC), and no other hardware decoder of this computer took this video, so it is decoded in software.",
        "Sterownik %s nie odpowiedział, co dekoduje (VA-API lub NVDEC), a żaden inny dekoder sprzętowy tego komputera nie przyjął tego wideo, więc jest ono dekodowane programowo.",
        "O driver de %s não respondeu o que decodifica (VA-API ou NVDEC), e nenhum outro decodificador de hardware deste computador aceitou este vídeo, então ele é decodificado em software.",
        "Le pilote de %s n'a pas indiqué ce qu'il décode (VA-API ou NVDEC), et aucun autre décodeur matériel de cet ordinateur n'a accepté cette vidéo : elle est donc décodée par logiciel.",
        "Der Treiber von %s hat nicht beantwortet, was er dekodiert (VA-API oder NVDEC), und kein anderer Hardware-Decoder dieses Computers hat dieses Video angenommen, daher wird es in Software dekodiert.",
        "El controlador de %s no respondió qué decodifica (VA-API o NVDEC), y ningún otro decodificador por hardware de este equipo aceptó este vídeo, así que se decodifica por software.",
        "%s のドライバー (VA-API または NVDEC) がデコードできる形式に応答せず、このコンピューターの他のハードウェアデコーダーもこの動画を受け付けなかったため、ソフトウェアでデコードします。",
        "%s의 드라이버(VA-API 또는 NVDEC)가 무엇을 디코딩할 수 있는지 응답하지 않았고, 이 컴퓨터의 다른 하드웨어 디코더도 이 동영상을 받아들이지 않아 소프트웨어로 디코딩합니다.",
        "%s 的驱动程序（VA-API 或 NVDEC）没有回应它能解码什么，此计算机的其他硬件解码器也没有接受此视频，因此以软件解码。",
        "%s 的驅動程式（VA-API 或 NVDEC）沒有回應它能解碼什麼，此電腦的其他硬體解碼器也沒有接受此影片，因此以軟體解碼。",
    },
};

const char *media_gpu_route_language(void)
{
    /* gettext's order: LANGUAGE (its first entry), then LC_ALL, LC_MESSAGES and LANG */
    const char *names[] = { "LANGUAGE", "LC_ALL", "LC_MESSAGES", "LANG" };
    for (size_t n = 0; n < sizeof(names) / sizeof(names[0]); n++) {
        const char *value = getenv(names[n]);
        if (!value || !*value)
            continue;
        char lang[32];
        size_t length = strcspn(value, ":.@");
        if (length >= sizeof(lang))
            length = sizeof(lang) - 1;
        memcpy(lang, value, length);
        lang[length] = 0;
        if (!strcmp(lang, "C") || !strcmp(lang, "POSIX"))
            return "en";
        if (!strncmp(lang, "zh", 2))
            return !strcmp(lang, "zh_TW") || !strcmp(lang, "zh_HK") ? "zh_TW" : "zh_CN";
        for (size_t i = 0; i < sizeof(languages) / sizeof(languages[0]); i++)
            if (!strcmp(lang, languages[i]))
                return languages[i];
        lang[strcspn(lang, "_")] = 0;
        for (size_t i = 0; i < sizeof(languages) / sizeof(languages[0]); i++)
            if (!strcmp(lang, languages[i]))
                return languages[i];
        return "en";
    }
    return "en";
}

const char *media_gpu_codec_name(enum media_gpu_codec codec)
{
    switch (codec) {
    case MEDIA_GPU_CODEC_H264: return "H.264";
    case MEDIA_GPU_CODEC_HEVC: return "HEVC";
    case MEDIA_GPU_CODEC_VP8: return "VP8";
    case MEDIA_GPU_CODEC_VP9: return "VP9";
    case MEDIA_GPU_CODEC_AV1: return "AV1";
    case MEDIA_GPU_CODEC_MPEG1: return "MPEG-1";
    case MEDIA_GPU_CODEC_MPEG2: return "MPEG-2";
    case MEDIA_GPU_CODEC_MPEG4: return "MPEG-4 Part 2";
    case MEDIA_GPU_CODEC_VC1: return "VC-1";
    case MEDIA_GPU_CODEC_MJPEG: return "Motion JPEG";
    default: return "";
    }
}

const char *media_gpu_route_copy_back_off_text(void)
{
    return media_gpu_route_text(MEDIA_GPU_TEXT_COPY_BACK_OFF);
}

int media_gpu_route_not_started_text(const char *gpu_name, char *text, size_t size)
{
    if (text == NULL || size == 0)
        return 0;
    if (gpu_name != NULL && gpu_name[0] != '\0')
        snprintf(text, size, media_gpu_route_text(MEDIA_GPU_TEXT_NOT_STARTED), gpu_name);
    else
        snprintf(text, size, "%s", media_gpu_route_text(MEDIA_GPU_TEXT_NOT_STARTED_UNNAMED));
    return (int)strlen(text);
}

int media_gpu_route_said_text(enum media_gpu_said what, const char *gpu_name, char *text, size_t size)
{
    if (text == NULL || size == 0)
        return 0;
    text[0] = '\0';
    const int named = gpu_name != NULL && gpu_name[0] != '\0';
    enum media_gpu_text with_name, without_name;
    switch (what) {
    case MEDIA_GPU_SAID_NOT_STARTED:
        return media_gpu_route_not_started_text(gpu_name, text, size);
    case MEDIA_GPU_SAID_NOT_ASKED: with_name = without_name = MEDIA_GPU_TEXT_UNKNOWN; break;
    case MEDIA_GPU_SAID_OTHER_GPU: with_name = without_name = MEDIA_GPU_TEXT_OTHER_GPU; break;
    case MEDIA_GPU_SAID_FEWER_BITS: with_name = MEDIA_GPU_TEXT_FEWER_BITS; without_name = MEDIA_GPU_TEXT_FEWER_BITS_UNNAMED; break;
    /* 0.2.10: no hardware decoder gives a depth map, whichever GPU: the sentence names none */
    case MEDIA_GPU_SAID_DEPTH_MAP:
        snprintf(text, size, "%s", media_gpu_route_text(MEDIA_GPU_TEXT_DEPTH_MAP));
        return (int)strlen(text);
    default: return 0;
    }
    /* the sentences of a GPU that could not be asked and of another GPU say which GPU: none without its name */
    if (!named && with_name == without_name)
        return 0;
    if (named)
        snprintf(text, size, media_gpu_route_text(with_name), gpu_name);
    else
        snprintf(text, size, "%s", media_gpu_route_text(without_name));
    return (int)strlen(text);
}

const char *media_gpu_route_text(enum media_gpu_text text)
{
    const char *lang = media_gpu_route_language();
    for (size_t i = 0; i < sizeof(languages) / sizeof(languages[0]); i++)
        if (!strcmp(lang, languages[i]))
            return texts[text][i];
    return texts[text][0];
}
