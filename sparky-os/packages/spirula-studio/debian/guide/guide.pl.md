# Jak zarejestrować scenę dla Spirula Studio

**W skrócie:** sfotografuj nieruchomy obiekt w równomiernym świetle pod nachodzącymi na siebie kątami, utwórz zbiór danych w Spirula Studio, dopasuj liczbę splatów i szczegółowość koloru do obiektu oraz karty graficznej, a na ekranie 3D zostaw zaznaczoną opcję **View > Włącz 3D** (View: Widok).

Spirula Studio zamienia zdjęcia lub wideo w trójwymiarowy splat gaussowski złożony z tysięcy drobnych, miękkich, kolorowych elips („splatów”), które łączą się płynnie pod każdym kątem.
Stabilne światło, wyraźna ostrość i spokojny ruch znaczą więcej niż drogi sprzęt.
Własny interfejs Spirula Studio jest po angielsku, natomiast dodane w tej wersji programu opcje 3D w menu **View**, pozycja otwierająca ten przewodnik i związane z nimi komunikaty są po polsku, dlatego angielskie nazwy elementów programu podajemy poniżej w oryginalnym brzmieniu z krótkim objaśnieniem przy pierwszym wystąpieniu.
Aby najpierw poćwiczyć, otwórz **File > Open an example... > Prepare training from 16 images** (Plik > Otwórz przykład... > Przygotuj trening z 16 obrazów).

## Czego potrzebujesz

Użyj telefonu lub aparatu z możliwością blokady ekspozycji i ostrości, nieruchomego obiektu oraz Spirula Studio na komputerze z obsługiwaną kartą graficzną.
Spirula Studio samo wykonuje wyodrębnianie klatek, dopasowanie kamer, maskowanie i trening, więc nie potrzeba żadnego innego narzędzia.
Zacznij od pojedynczego obiektu z wyraźną fakturą, na przykład doniczki lub ławki w parku, zanim spróbujesz zeskanować całe pomieszczenie.

## Światło, obiektyw i migawka

Fotografuj w miękkim, równomiernym świetle, na przykład przy zachmurzonym niebie lub rozproszonym oświetleniu we wnętrzu.
Bezpośrednie słońce rzuca przesuwające się cienie i ostre odblaski, które zamieniają się w mgliste smugi.
Jeśli to możliwe, zablokuj ręcznie balans bieli, ISO i ekspozycję, aby kolor i jasność pozostały stałe.

Ustaw krótki czas naświetlania, aby klatki były ostre, ponieważ rozmycie ruchu zamienia krawędzie w mgłę.
Unikaj obiektywów szerokokątnych poniżej około 35 mm ekwiwalentu w zwykłych aparatach, gdyż silna dystorsja przy krawędziach utrudnia dopasowanie kamer.
W telefonie pozostań przy głównym obiektywie bez używania zoomu i cofnij się nieco (albo przymknij przysłonę w aparacie), aby cały obiekt był ostry.

## Poruszanie się po scenie i pokrycie kadrów

Obchodź obiekt po nachodzących na siebie okręgach na wysokości oczu, wyżej oraz niżej.
Przesuwaj się bokiem zamiast obracać się w miejscu, aby powstała paralaksa (bliskie obiekty przesuwają się mocniej niż dalekie) i Spirula Studio mogło wyznaczyć głębię.
Zapewnij zakładkę każdej powierzchni między sąsiednimi ujęciami, trzymając poza kadrem własny cień, przechodniów i kołyszące się rośliny.
Obchodź przedmioty stojące na stole zamiast obracać je na tle nieruchomego pokoju; jeśli używasz stolika obrotowego, zamaskuj tło przed treningiem.

## Obiekty matowe a błyszczące

Matowe powierzchnie z fakturą (kamień, cegła, kora, tkanina, drewno) łatwo się dopasowują, ponieważ ich kolor nie zmienia się pod różnymi kątami.
Błyszczący plastik, polerowany metal, szkło, lustra i gładkie ściany zmieniają wygląd podczas ruchu, co daje mniej punktów dopasowania.
Dokładnie sfotografuj pobliskie matowe elementy wokół błyszczących części, aby zakotwiczyć kamery; błyszczące obiekty wymagają też mniej splatów podczas treningu.

## Ile zdjęć oraz wideo kontra zdjęcia

Zdjęcia dają ostrzejsze krawędzie niż wideo, zwłaszcza w wyraźnych zdjęciach seryjnych z krótkim czasem naświetlania.
Nie ma jednej właściwej liczby: liczy się to, aby każda powierzchnia pojawiła się na kilku sąsiednich ujęciach.
Dla jednego obiektu ponad około 1 500 zdjęć nic już nie daje, ponieważ niemal identyczne ujęcia spowalniają dopasowanie i zapełniają pamięć wideo bez dodawania nowych widoków; przed importem przerzedź nadmiarowe klatki z serii.

Wideo sprawdza się, gdy masz mało czasu, pod warunkiem że poruszasz się powoli przy krótkim czasie naświetlania.
Spirula Studio potrafi automatycznie wybrać najostrzejszą klatkę z każdego krótkiego wycinka nagrania.

## Wczytywanie zdjęć do Spirula Studio

1. Otwórz Spirula Studio i kliknij **Create Dataset from Photos or Video...** (Utwórz zbiór danych ze zdjęć lub wideo...) albo **File > New Dataset...** (Plik > Nowy zbiór danych...).
2. Kliknij **Add photos...** (Dodaj zdjęcia...) dla folderu ze zdjęciami albo **Add video...** (Dodaj wideo...) dla nagrań.
3. W przypadku wideo przytnij poruszone końcówki w podglądzie za pomocą **Play** (Odtwórz), **Pause** (Wstrzymaj), **Start here** (`I`, Zacznij tutaj), **End here** (`O`, Zakończ tutaj) i **Whole video** (Całe wideo), a potem ustaw tempo obok każdego klipu (domyślnie `2` klatki na sekundę, wyświetlane jako `2 fps`; niższe wartości zachowują mniej klatek).
4. W przypadku zdjęć sprawdź **Photos into the dataset** (Zdjęcia do zbioru danych; domyślnie **Copy, re-encoded as JPEG**, czyli kopiowanie z ponownym kodowaniem do JPEG); wybierz **Copy them** (Skopiuj) albo **Leave them where they are** (Zostaw w obecnym miejscu), aby pominąć ponowne kodowanie.
5. Wybierz osobny folder docelowy na zbiór danych przyciskiem **Browse...** (Przeglądaj...).
6. W sekcji **Settings** (Ustawienia) dla ujęcia jednym obiektywem zostaw **Quality** (Jakość) na **High (recommended)** (Wysoka, zalecana), **Camera / lens** (Kamera / obiektyw) na **OpenCV**, **Camera sharing** (Współdzielenie kamery) na **One camera per folder** (Jedna kamera na folder) oraz **Image matching** (Dopasowanie obrazów) na **Automatic** (Automatyczne).
7. Zaznacz **Skip blurry frames** (Pomiń nieostre klatki; domyślny **Blur threshold**, próg rozmycia, to `8` pikseli, wyświetlane jako `8 px`), jeśli ujęcia wyglądają na miękkie, i opcjonalnie zwiększ **Skip similar frames** (Pomiń podobne klatki) powyżej `0`, aby odrzucić niemal identyczne ujęcia.
8. Dla wideo możesz zaznaczyć **Adapt the rate to the motion** (Dostosuj tempo do ruchu), aby zakręty zachowywały więcej klatek niż pauzy; **Sharpness window** (Okno ostrości; domyślnie `3`, pojawia się dopiero po rozwinięciu sekcji **Advanced**, czyli Zaawansowane) wybiera najostrzejszą klatkę w każdej grupie.
9. Kliknij **Create Dataset** (Utwórz zbiór danych) i poczekaj na zakończenie rekonstrukcji.
10. Sprawdź zakładki **Frames** (Klatki), **Sharpness** (Ostrość, tylko dla wideo), **Features** (Punkty cech), **Match map** (Mapa dopasowań) i **Model** pod kątem płynnej ścieżki kamer, a następnie kliknij **Open in Trainer** (Otwórz w module treningowym).

## Trening sceny

Sprawdź liczbę kamer i punktów początkowych na górze panelu bocznego modułu treningowego, który program nazywa Trainer (podsumowanie **Cameras** i **points**, czyli kamery i punkty).
W sekcji **Preset** (Ustawienie wstępne) profil **General purpose (3dgs)** (Ogólny) pasuje do większości scen; dla jednego wyśrodkowanego obiektu **Centered object (centered-object)** (Wyśrodkowany obiekt) obniża **Max splats** (Maks. liczba splatów) do `200000` i włącza maskowanie tła, gdy dostępne są maski.

W sekcji **Basic Options** (Podstawowe opcje) sprawdź **Output folder** (Folder wyjściowy; domyślnie folder `outputs` zbioru danych) i jeśli chcesz, wpisz **Run name** (Nazwa przebiegu; puste pole nadaje nazwę według zbioru danych i czasu).
Zostaw **Training steps** (Kroki treningu) na `30000`, **Primitive** (Prymityw) na `3dgs`, zaznaczone **Bilateral Grid color correction** (Korekcja koloru Bilateral Grid) i **PPISP color correction** (Korekcja koloru PPISP, wygładzające drobne różnice ekspozycji i barw) oraz **Calibration correction** (Korekcja kalibracji) na `basic` (podstawowa).

Trzy ustawienia równoważą szczegółowość i pamięć wideo:

- **Max splats** (domyślnie `1000000`): ogranicza łączną liczbę splatów.
  Dla obiektów błyszczących (szkło, chrom, lakierowana powierzchnia) wpisz niższy limit zbliżony do liczby punktów początkowych (na przykład od `100000` do `250000`), aby mniej, ale większych splatów utrzymało gładkie odbicia zamiast plamistych.
  Dla szczegółowych scen matowych (liście, cegła, kamień) zostaw `1000000` lub więcej, jeśli pozwala na to pamięć.
- **Color detail (SH)** (Szczegółowość koloru; domyślnie `3`, zakres od `0` do `4`): ustawia stopień harmonik sferycznych, który decyduje o zmianie koloru i połysku wraz z kątem patrzenia.
  Zostaw `3` dla odbić, obniż w stronę `0` w scenach matowych, aby zmniejszyć zużycie pamięci wideo i rozmiar pliku, i unikaj `4`, ponieważ wiele programów do oglądania splatów nie obsługuje tego stopnia.
- **Pamięć wideo i rozdzielczość**: obserwuj na pasku pamięci komunikaty **OOM risk: low**, **OOM risk: medium** lub **OOM risk: high** (ryzyko braku pamięci wideo: niskie, średnie, wysokie; OOM oznacza brak pamięci) i najedź kursorem, aby zobaczyć **Biggest savings at the peak** (Największe oszczędności w szczycie).
  Przy średnim lub wysokim ryzyku zmień **Image resolution** (Rozdzielczość obrazu) z **native** (natywna) na `1/2`, ogranicz **Maximum image side** (Maksymalny bok obrazu; domyślnie `0`, bez limitu) albo obniż **Max splats** i **Color detail (SH)**.

Kliknij **Start Training** (Rozpocznij trening).
Po zakończeniu treningu Spirula Studio automatycznie zapisuje pliki `<run>.ply` i `<run>.tar` w folderze nazwanym jak przebieg wewnątrz **Output folder**, bez osobnego kroku eksportu.

## Ocena wyniku i poprawa słabej geometrii

Obracaj widok **3D view** (Widok 3D) w trakcie treningu, używając opcji **live** (na żywo) do bieżących aktualizacji i **cameras** (kamery) do podglądu pozycji kamer (obie są domyślnie zaznaczone) oraz przycisku **Reset view** (Resetuj widok) do ponownego wyśrodkowania; jeśli widok pozostaje pusty po treningu, ustaw **center** (środek) na `point cloud median` (mediana chmury punktów) i naciśnij **Reset view** jeszcze raz.
W zakładce **Metrics** (Metryki) wykres domyślnie pokazuje **PSNR** (kliknij prawym przyciskiem, aby wybrać **SSIM**, **Loss** lub **Loss (log)**, czyli stratę albo stratę logarytmiczną), a podsumowanie poniżej zawsze wypisuje liczbę splatów, PSNR, SSIM i stratę.
Wyższe wartości PSNR i SSIM oznaczają wierniejsze odwzorowanie zdjęć, ale wysokie wyniki w pozycjach kamer wciąż mogą ukrywać luźne smugi („floaters”) widoczne poza ścieżką ujęć.

Przełącz na **Images** (Obrazy), aby porównać **Photograph** (Zdjęcie) z **Render** (Rendering) w trybie **Separate images** (Osobne obrazy) lub **Blend** (Przenikanie), z zaznaczoną opcją **Error map** (Mapa błędów), aby **Detail error** (Błąd szczegółów) wskazał rozbieżności.
Jeśli powierzchnie wyglądają na puste, wygięte lub zaszumione:

- Podnieś **Floater suppression** (Tłumienie unoszących się artefaktów; domyślnie `off`, wyłączone) na `mild` (lekko) lub `moderate` (umiarkowanie); poziom `strong` (silnie) zachowaj dla uporczywego szumu, ponieważ może zmiękczać drobne detale.
- Na ekranie zbioru danych zaznacz **Estimate depth and normals** (Oszacuj głębię i normalne) dla **Normal maps** (Mapy normalnych, kierunek powierzchni) i opcjonalnie **Depth maps** (Mapy głębi, odległość powierzchni), wybierając **Geometry model** (Model geometrii) **MoGe-2 base** (kliknij raz **Get the geometry model**, Pobierz model geometrii), kliknij **Update Dataset** (Zaktualizuj zbiór danych), a potem trenuj ponownie z zaznaczoną opcją **Use dataset normal maps** (Użyj map normalnych zbioru danych; i opcjonalnie **Use dataset depth maps**, Użyj map głębi zbioru danych).
- Otwórz **Edit Reconstruction** (Edytuj rekonstrukcję) na ekranie zbioru danych, jeśli pojedyncze kamery zeszły ze ścieżki.

## Oglądanie w 3D

Otwórz **View** i upewnij się, że opcja **Włącz 3D** jest zaznaczona, aby oglądać scenę lub dowolny plik `.ply` otwarty przez **File > Open a Splat File...** (Plik > Otwórz plik splat...) w stereoskopowym 3D.
Spirula Studio wysyła pełne obrazy side-by-side dla obu oczu do pulpitu, więc działa na telewizorach i projektorach 3D, zestawach VR, wyświetlaczach 3D bez okularów, dowolnym monitorze z okularami czerwono-cyjanowymi oraz zwykłym monitorze 2D bez żadnych zmian.
Po zaznaczeniu tej opcji pod **View** pojawia się **Szerokość renderowania na oko** (domyślnie `1024` piksele); otwórz **View > Ustawienia ekranu** (View: Widok), aby ustawić format ekranu 3D, kolejność oczu i granice głębi.

## Kolejne możliwości

- **Nagrania 360 stopni:** wybierz **360 camera (360-camera)** (Kamera 360) pod **Preset** na obu ekranach, wybierz **Perspective views** (Widoki perspektywiczne) lub **Equirectangular panorama** (Panorama równoprostokątna) pod **Unwrap into (360 video)** (Rozwiń do: wideo 360) i zamaskuj osobę nagrywającą.
- **Maskowanie ruchomych obiektów lub stolików obrotowych:** zaznacz **Remove moving or unwanted objects** (Usuń ruchome lub niechciane obiekty; z zaznaczoną opcją **Hide masked areas from the reconstruction too**, Ukryj zamaskowane obszary także przed rekonstrukcją), kliknij **Get the model** (Pobierz model), sprawdź wynik przez **Try the mask...** (Wypróbuj maskę...), popraw błędy w **Correct Masks** (Popraw maski; narzędzia **Pen**, Pióro, i **Propagate**, Rozpropaguj) oraz wybierz **Ignore distractors** (Ignoruj zakłócenia) lub **Cut out background** (Wytnij tło) pod **Mask mode** (Tryb maski).
- **Gęstsze punkty początkowe:** zaznacz **Enable dense reconstruction** (Włącz gęstą rekonstrukcję; najpierw **Get the dense matching model**, Pobierz model gęstego dopasowania), a potem wybierz **Dense cloud** (Gęsta chmura) pod **Starting points** (Punkty początkowe).
- **Wstrzymywanie i wznawianie:** użyj **Pause**, aby obejrzeć wynik, lub **Stop** (Zatrzymaj) i następnie **Stop and Save** (Zatrzymaj i zapisz), aby wznowić później przez **File > Resume Training...** (Plik > Wznów trening...).

## Podziękowania

- Metodę rejestracji i treningu opracowano własnymi słowami na podstawie filmu, którego autorem jest Andrey Lebrov: [Train Gaussian Splats LIKE A BOSS](https://www.youtube.com/watch?v=QW8ec3qquHA).
- Etapy obsługi Spirula Studio zweryfikowano z trzyczęściowym poradnikiem, którego autorem jest Olli Huttunen: [Część 1](https://www.youtube.com/watch?v=VeHQKk8t67o), [Część 2](https://www.youtube.com/watch?v=iUB1Fcrrpeg), [Część 3](https://www.youtube.com/watch?v=YavvhW2p7cI).
- Autorem Spirula Studio jest Harry Chen (`harry7557558`); program jest udostępniany na licencji GNU General Public License v3.0 (GPL-3.0).
