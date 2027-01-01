# Jak zarejestrować scenę dla Spirula Studio

**W skrócie:** sfotografuj nieruchomy obiekt w równomiernym świetle pod nachodzącymi na siebie kątami, utwórz zbiór danych w Spirula Studio, dopasuj liczbę splatów i szczegółowość koloru do obiektu oraz karty graficznej, a na ekranie 3D zostaw zaznaczoną opcję **View > Włącz 3D** (View: Widok).

Spirula Studio zamienia zdjęcia lub wideo w trójwymiarowy splat gaussowski złożony z tysięcy drobnych, miękkich, kolorowych elips („splatów”), które łączą się płynnie pod każdym kątem.
Stabilne światło, wyraźna ostrość i spokojny ruch znaczą więcej niż drogi sprzęt.
Własny interfejs Spirula Studio jest po angielsku, natomiast dodane w tej wersji programu opcje 3D w menu **View**, pozycja otwierająca ten przewodnik i związane z nimi komunikaty są po polsku, dlatego angielskie nazwy elementów programu podajemy poniżej w oryginalnym brzmieniu z krótkim objaśnieniem przy pierwszym wystąpieniu.
Aby wypróbować cały proces przed sfotografowaniem własnej sceny, otwórz **File > Otwórz przykład... > Przygotuj trening z 16 obrazów** (File: Plik).

![Sześć ponumerowanych kart połączonych strzałkami: kamery wokół obiektu, zdjęcia i wideo trafiające do folderu, chmura punktów z kamerami, nakładające się elipsy splatów z paskiem postępu, trzy pola porównania z lupą oraz ekran 3D z widokiem side-by-side.](graphics/01-workflow-six-steps.svg)
*1: obejdź obiekt dookoła; 2: dodaj zdjęcia lub wideo do zbioru danych; 3: wykonaj rekonstrukcję i sprawdź ścieżkę kamer; 4: przeprowadź trening splatów; 5: porównaj zdjęcie, render i błąd; 6: oglądaj w 3D przez View > Włącz 3D (View: Widok). Spirula Studio wykonuje etapy od 2 do 6 w jednym programie.*

## Czego potrzebujesz

Użyj telefonu lub aparatu z możliwością blokady ekspozycji i ostrości, nieruchomego obiektu oraz Spirula Studio na komputerze z obsługiwaną kartą graficzną.
Spirula Studio samo wykonuje wyodrębnianie klatek, dopasowanie kamer, maskowanie i trening, więc nie potrzeba żadnego innego narzędzia.
Zacznij od pojedynczego obiektu z wyraźną fakturą, na przykład doniczki lub ławki w parku, zanim spróbujesz zeskanować całe pomieszczenie.

## Światło, obiektyw i migawka

Fotografuj w miękkim, równomiernym świetle, na przykład przy zachmurzonym niebie lub rozproszonym oświetleniu we wnętrzu.
Bezpośrednie słońce rzuca przesuwające się cienie i ostre odblaski, które zamieniają się w mgliste smugi.
Jeśli to możliwe, zablokuj ręcznie balans bieli, ISO i ekspozycję, aby kolor i jasność pozostały stałe.

![Trzy panele oświetlenia: panel 1 (ciągła ramka, haczyk) pokazuje miękkie światło chmur równomiernie oświetlające doniczkę; panel 2 (przerywana ramka, krzyżyk) pokazuje słońce z odblaskiem i cieniem; panel 3 pokazuje cień fotografa padający na doniczkę.](graphics/02-lighting-even-vs-hard.svg)
*1: miękkie, równomierne światło zachmurzonego nieba lub rozproszone w pokoju utrzymuje stałe barwy; 2: bezpośrednie słońce albo jedna ostra lampa daje twarde cienie i odblaski; 3: światło za plecami rzuca własny cień na obiekt podczas chodzenia. Fotografuj w miękkim, równomiernym świetle i trzymaj własny cień poza kadrem.*

Ustaw krótki czas naświetlania, aby klatki były ostre, ponieważ rozmycie ruchu zamienia krawędzie w mgłę.
Unikaj obiektywów szerokokątnych poniżej około 35 mm ekwiwalentu w zwykłych aparatach, gdyż silna dystorsja przy krawędziach utrudnia dopasowanie kamer.
W telefonie pozostań przy głównym obiektywie bez używania zoomu (unikaj obiektywu ultraszerokokątnego); cofnij się nieco albo przymknij przysłonę w aparacie, aby cały obiekt był ostry.

![Dwa panele porównania: po lewej (ciągła ramka, haczyk) krótki impuls migawki (1) daje ostrą doniczkę z wyraźnymi punktami na rogach (2); po prawej (przerywana ramka, krzyżyk) długie okno migawki w ruchu (3) daje rozmazane kontury (4).](graphics/03-shutter-sharp-vs-blur.svg)
*1: krótkie naświetlanie przy szybkim czasie migawki; 2: ostre krawędzie zachowujące wyraźne punkty dopasowania; 3: długie naświetlanie w ruchu przy wolnej migawce; 4: rozmazane krawędzie zamieniające się w mgłę. Ustaw krótki czas naświetlania, aby każda klatka była ostra.*

## Poruszanie się po scenie i pokrycie kadrów

Obchodź obiekt po nachodzących na siebie okręgach na wysokości oczu, wyżej oraz niżej.

![Dwa widoki obchodzenia obiektu: po lewej rzut z góry pokazuje doniczkę w środku (1) otoczoną kołem ośmiu kamer skierowanych do środka (2); po prawej widok z boku pokazuje trzy pierścienie wokół doniczki na wysokości górnej (3), oczu (4) i dolnej (5).](graphics/04-orbit-three-rings.svg)
*1: nieruchomy obiekt pośrodku; 2: pełne okrążenie obiektu widziane z góry z każdym ujęciem skierowanym do środka; 3: górny okrąg lekko w dół; 4: okrąg na wysokości oczu; 5: dolny okrąg lekko w górę. Obchodź obiekt dookoła po nachodzących na siebie okręgach na trzech wysokościach.*

Przesuwaj się bokiem zamiast obracać się w miejscu, aby powstała paralaksa (bliskie obiekty przesuwają się mocniej niż dalekie) i Spirula Studio mogło wyznaczyć głębię.
Zapewnij zakładkę każdej powierzchni między sąsiednimi ujęciami, trzymając poza kadrem własny cień, przechodniów i kołyszące się rośliny.
Obchodź przedmioty stojące na stole zamiast obracać je na tle nieruchomego pokoju, ponieważ nieruchome tło myli dopasowanie kamer; jeśli używasz stolika obrotowego, zamaskuj tło przed treningiem.

![Trzy panele geometrii: panel 1 (ciągła ramka, haczyk) pokazuje dwie przesunięte w bok kamery z przecinającymi się promieniami; panel 2 (przerywana, krzyżyk) pokazuje obrót w jednym miejscu bez paralaksy; panel 3 pokazuje dwa kadry (3 i 4) ze wspólną zakładką (5).](graphics/05-parallax-and-overlap.svg)
*1: krok w bok przesuwa obiekt względem tła (paralaksa), co pozwala wyznaczyć głębię; 2: obracanie się w jednym miejscu nie daje paralaksy; 3: kadr pierwszego zdjęcia; 4: kadr kolejnego zdjęcia; 5: wspólna zakładka tej samej powierzchni. Przesuwaj się bokiem zamiast obracać w miejscu i zapewnij zakładkę każdej powierzchni między sąsiednimi ujęciami.*

## Obiekty matowe a błyszczące

Matowe powierzchnie z fakturą (kamień, cegła, kora, tkanina, drewno) łatwo się dopasowują, ponieważ ich kolor nie zmienia się pod różnymi kątami.
Błyszczący plastik, polerowany metal, szkło, lustra i gładkie ściany zmieniają wygląd podczas ruchu, co daje mniej punktów dopasowania.
Dokładnie sfotografuj pobliskie matowe elementy wokół błyszczących części, aby zakotwiczyć kamery; błyszczące obiekty wymagają też mniej splatów podczas treningu.

![Trzy panele powierzchni: panel 1 (haczyk) pokazuje matowy blok rozpraszający światło równo do dwóch kamer; panel 2 (przerywany, krzyżyk) pokazuje gładki blok odbijający promień w jedną kamerę; panel 3 (haczyk) pokazuje punkty na matowym otoczeniu (3) wokół błyszczącej butelki (4).](graphics/06-matte-vs-shiny.svg)
*1: matowe powierzchnie z fakturą wyglądają spójnie pod każdym kątem i łatwo się dopasowują; 2: błyszczące lub przezroczyste powierzchnie zmieniają wygląd podczas ruchu i dają mniej punktów; 3: pobliska matowa struktura dokładnie sfotografowana, aby zakotwiczyć kamery; 4: błyszczący obiekt wewnątrz tego otoczenia. Zawsze dokładnie obejmuj matowe otoczenie wokół błyszczących części.*

## Ile zdjęć oraz wideo kontra zdjęcia

Zdjęcia dają ostrzejsze krawędzie niż wideo, zwłaszcza w wyraźnych zdjęciach seryjnych z krótkim czasem naświetlania.
Nie ma jednej właściwej liczby: liczy się to, aby każda powierzchnia pojawiła się na kilku sąsiednich ujęciach.
Na początek nie potrzebujesz setek ujęć, a dla jednego obiektu ponad około 1 500 zdjęć nic już nie daje, ponieważ niemal identyczne ujęcia spowalniają dopasowanie i zapełniają pamięć wideo bez dodawania nowych widoków; przed importem przerzedź nadmiarowe klatki z serii.

Wideo sprawdza się, gdy masz mało czasu, pod warunkiem że poruszasz się powoli przy krótkim czasie naświetlania.
Spirula Studio potrafi automatycznie wybrać najostrzejszą klatkę z każdego krótkiego wycinka nagrania.

![Dwa tory: górny pokazuje pięć rozstawionych ostrych zdjęć (1) obok przerywanej ramki z krzyżykiem ze stosem sześciu podobnych ujęć seryjnych (2); dolny pokazuje wideo w trzech oknach po trzy klatki (3), gdzie z każdego zostaje jedna najostrzejsza klatka (4).](graphics/07-photos-vs-video-frames.svg)
*1: zdjęcia dają ostre krawędzie w kolejnych punktach widzenia; 2: niemal identyczne ujęcia z serii nie dodają nowych widoków i warto je przerzedzić przed importem; 3: wideo podzielone na krótkie wycinki z pomijaniem rozmazanych klatek; 4: najostrzejsza klatka wybierana automatycznie z każdego wycinka. Wybieraj ostre zdjęcia, a przy wideo poruszaj się powoli z krótkim czasem naświetlania.*

## Wczytywanie zdjęć do Spirula Studio

![Okno startowe Spirula Studio z siedmioma przyciskami rozpoczynania pracy po lewej stronie i kartami listy Recent (Ostatnie) po prawej.](pictures/01-first-window.png)
*Pierwsze okno Spirula Studio z siedmioma przyciskami, od których zaczyna się praca, w tym Otwórz przykład... oraz Create Dataset from Photos or Video... (Utwórz zbiór danych ze zdjęć lub wideo...); przycisk Jak zarejestrować scenę dla Spirula Studio otwiera ten przewodnik.*

1. Otwórz Spirula Studio i kliknij **Create Dataset from Photos or Video...** (Utwórz zbiór danych ze zdjęć lub wideo...) albo **File > New Dataset...** (Plik > Nowy zbiór danych...).
2. Kliknij **Add photos...** (Dodaj zdjęcia...) dla folderu ze zdjęciami albo **Add video...** (Dodaj wideo...) dla nagrań.
3. W przypadku wideo przytnij poruszone końcówki w podglądzie za pomocą **Start here** (`I`, Zacznij tutaj), **End here** (`O`, Zakończ tutaj) i **Whole video** (Całe wideo), a potem ustaw tempo obok każdego klipu (domyślnie `2` klatki na sekundę, wyświetlane jako `2 fps`; niższe wartości zachowują mniej klatek).
4. W przypadku zdjęć sprawdź **Photos into the dataset** (Zdjęcia do zbioru danych; domyślnie **Copy, re-encoded as JPEG**, czyli kopiowanie z ponownym kodowaniem do JPEG); wybierz **Copy them** (Skopiuj) albo **Leave them where they are** (Zostaw w obecnym miejscu), aby pominąć ponowne kodowanie.
5. Wybierz osobny, pusty folder docelowy na zbiór danych przyciskiem **Browse...** (Przeglądaj...).
6. W sekcji **Settings** (Ustawienia) dla ujęcia jednym obiektywem zostaw **Quality** (Jakość) na **High (recommended)** (Wysoka, zalecana), **Camera / lens** (Kamera / obiektyw) na **OpenCV**, **Camera sharing** (Współdzielenie kamery) na **One camera per folder** (Jedna kamera na folder) oraz **Image matching** (Dopasowanie obrazów) na **Automatic** (Automatyczne).
7. Zaznacz **Skip blurry frames** (Pomiń nieostre klatki; domyślny **Blur threshold**, próg rozmycia, to `8` pikseli, wyświetlane jako `8 px`), jeśli ujęcia wyglądają na miękkie, i opcjonalnie zwiększ **Skip similar frames** (Pomiń podobne klatki) powyżej `0`, aby odrzucić niemal identyczne ujęcia.
8. Dla wideo możesz zaznaczyć **Adapt the rate to the motion** (Dostosuj tempo do ruchu), aby zakręty zachowywały więcej klatek niż pauzy; **Sharpness window** (Okno ostrości; domyślnie `3`, pojawia się dopiero po rozwinięciu sekcji **Advanced**, czyli Zaawansowane) wybiera najostrzejszą klatkę w każdej grupie.
9. Kliknij **Create Dataset** (Utwórz zbiór danych) i poczekaj na zakończenie rekonstrukcji.
10. Sprawdź zakładki **Frames** (Klatki), **Sharpness** (Ostrość, tylko dla wideo), **Features** (Punkty cech), **Match map** (Mapa dopasowań) i **Model** pod kątem płynnej ścieżki kamer, a następnie kliknij **Open in Trainer** (Otwórz w module treningowym).

![Ekran New Dataset (Nowy zbiór danych) z dodanym folderem zdjęć i klipem wideo po lewej, podglądem wideo z uchwytami przycinania po prawej oraz napisem Frames kept: about 16 (zachowane klatki: około 16) poniżej.](pictures/02-new-dataset-photos-and-video.png)
*Ekran nowego zbioru danych (New Dataset) z dodanym folderem zdjęć i wideo, podglądem z uchwytami przycinania, polem tempa 2 fps oraz wskaźnikiem zachowanych klatek Frames kept: about 16.*

![Gotowy zbiór danych w zakładce Model pokazujący 24 z 24 umieszczonych kamer ułożonych w pierścień wokół 12 606 punktów początkowych, z widokiem oddalonym tak, by było widać cały pierścień, i z przyciskiem Open in Trainer w lewym dolnym rogu.](pictures/03-dataset-model-tab.png)
*Gotowy zbiór danych w zakładce Model, z widokiem oddalonym kółkiem myszy tak, by było widać cały pierścień: 24 umieszczone kamery tworzą równy pierścień wokół punktów początkowych, gotowy do otwarcia przyciskiem Open in Trainer.*

## Trening sceny

Sprawdź liczbę kamer i punktów początkowych na górze panelu bocznego modułu treningowego, który program nazywa Trainer (podsumowanie **Cameras** i **points**, czyli kamery i punkty).
W sekcji **Preset** (Ustawienie wstępne) profil **General purpose (3dgs)** (Ogólny) pasuje do większości scen; dla jednego wyśrodkowanego obiektu **Centered object (centered-object)** (Wyśrodkowany obiekt) obniża **Max splats** (Maks. liczba splatów) do `200000` i włącza maskowanie tła, gdy dostępne są maski.

W sekcji **Basic Options** (Podstawowe opcje) sprawdź **Output folder** (Folder wyjściowy; domyślnie folder `outputs` zbioru danych) i jeśli chcesz, wpisz **Run name** (Nazwa przebiegu; puste pole nadaje nazwę według zbioru danych i czasu).
Zostaw **Training steps** (Kroki treningu) na `30000`, **Primitive** (Prymityw) na `3dgs`, zaznaczone **Bilateral Grid color correction** (Korekcja koloru Bilateral Grid) i **PPISP color correction** (Korekcja koloru PPISP, wygładzające drobne różnice ekspozycji i barw) oraz **Calibration correction** (Korekcja kalibracji) na `basic` (podstawowa).

![Ekran modułu treningowego (Trainer) przed treningiem: po prawej chmura punktów i pierścień kamer, po lewej domyślne ustawienia Basic Options, w tym Max splats, Color detail (SH) i Floater suppression.](pictures/04-trainer-sidebar-before-training.png)
*Panel boczny modułu treningowego (Trainer) z ustawieniami domyślnymi przed treningiem: opcje Max splats, Color detail (SH) i Floater suppression znajdują się pod Basic Options obok podglądu chmury punktów.*

Trzy ustawienia równoważą szczegółowość i pamięć wideo:

- **Max splats** (domyślnie `1000000`): ogranicza łączną liczbę splatów.
  Dla obiektów błyszczących (szkło, chrom, lakierowana powierzchnia) wpisz niższy limit zbliżony do liczby punktów początkowych (na przykład od `100000` do `250000`), aby mniej, ale większych splatów utrzymało gładkie odbicia zamiast plamistych.
  Dla szczegółowych scen matowych (liście, cegła, kamień) zostaw `1000000` lub więcej, jeśli pozwala na to pamięć.
- **Color detail (SH)** (Szczegółowość koloru; domyślnie `3`, zakres od `0` do `4`): ustawia stopień harmonik sferycznych, który decyduje o zmianie koloru i połysku wraz z kątem patrzenia.
  Zostaw `3` dla odbić, obniż w stronę `0` w scenach matowych, aby zmniejszyć zużycie pamięci wideo i rozmiar pliku, i unikaj `4`, ponieważ wiele programów do oglądania splatów nie obsługuje tego stopnia.
- **Pamięć wideo i rozdzielczość**: obserwuj na pasku pamięci komunikaty **OOM risk: low**, **OOM risk: medium** lub **OOM risk: high** (ryzyko braku pamięci wideo: niskie, średnie, wysokie; OOM oznacza brak pamięci) i najedź kursorem, aby zobaczyć **Biggest savings at the peak** (Największe oszczędności w szczycie).
  Przy średnim lub wysokim ryzyku zmień **Image resolution** (Rozdzielczość obrazu) z **native** (natywna) na `1/2`, ogranicz **Maximum image side** (Maksymalny bok obrazu; domyślnie `0`, bez limitu) albo obniż **Max splats** i **Color detail (SH)**.

![Cztery pola w dwóch kolumnach: po lewej kilka dużych gładkich elips z haczykiem (1) nad wieloma drobnymi elipsami z krzyżykiem (2); po prawej trzy kamery widzące różne symbole i kolory splatu (3) nad trzema widzącymi ten sam matowy kolor (4).](graphics/08-splats-and-sh-balance.svg)
*1: mniej, ale większych splatów utrzymuje gładkie odbicia na błyszczących powierzchniach; 2: zbyt wiele drobnych splatów daje plamisty wygląd; 3: wyższe Color detail (SH) zmienia kolor i połysk zależnie od kąta; 4: niższe Color detail (SH) zachowuje stały matowy kolor i oszczędza pamięć wideo. Dopasuj Max splats oraz Color detail (SH) do obiektów błyszczących lub matowych.*

Kliknij **Start Training** (Rozpocznij trening).
Po zakończeniu treningu Spirula Studio automatycznie zapisuje pliki `<run>.ply` (gotowy model splatów) i `<run>.tar` w folderze nazwanym jak przebieg wewnątrz **Output folder**, bez osobnego kroku eksportu.

![Ekran modułu treningowego po domyślnym treningu liczącym 30 000 kroków: w oknie widać wytrenowaną kaczkę ze splatów 3D, a poniżej pasek pamięci wideo z wartościami 0.41 / 1.12 / 12.00 GiB.](pictures/05-trainer-after-training-vram-bar.png)
*Moduł treningowy po domyślnym treningu liczącym 30 000 kroków: wytrenowany obiekt ze splatów w 3D view, a poniżej pasek pamięci wideo (0.41 / 1.12 / 12.00 GiB). Podczas treningu obok paska widać wskaźnik OOM risk, czyli ryzyko, że zabraknie pamięci wideo.*

## Ocena wyniku i poprawa słabej geometrii

Obracaj widok **3D view** (Widok 3D) w trakcie treningu, używając opcji **live** (na żywo) do bieżących aktualizacji i **cameras** (kamery) do podglądu pozycji kamer (obie są domyślnie zaznaczone), i naciśnij **Reset view** (Resetuj widok), aby ponownie wyśrodkować widok.
Jeśli widok pozostaje pusty po treningu, ustaw **center** (środek) na `point cloud median` (mediana chmury punktów) i naciśnij **Reset view** jeszcze raz.
W zakładce **Metrics** (Metryki) wykres domyślnie pokazuje **PSNR** (kliknij prawym przyciskiem, aby wybrać **SSIM**, **Loss** lub **Loss (log)**, czyli stratę albo stratę logarytmiczną), a podsumowanie poniżej zawsze wypisuje liczbę splatów, PSNR, SSIM i stratę.
Wyższe wartości PSNR i SSIM oznaczają wierniejsze odwzorowanie zdjęć, ale wysokie wyniki w pozycjach kamer wciąż mogą ukrywać luźne smugi („floaters”) widoczne poza ścieżką ujęć.

Przełącz na **Images** (Obrazy), aby porównać **Photograph** (Zdjęcie) z **Render** (Rendering) w trybie **Separate images** (Osobne obrazy) lub **Blend** (Przenikanie), z zaznaczoną opcją **Error map** (Mapa błędów), aby **Detail error** (Błąd szczegółów) wskazał rozbieżności.

![Dwie części: po lewej trzy pola pokazują czyste zdjęcie (1), render z ubytkiem i smugami (2) oraz ciemną mapę błędów z jasnym kreskowaniem (3); po prawej widok z góry pokazuje ścieżkę kamer (4) i spojrzenie z boku ujawniające unoszące się w powietrzu zakratkowane smugi (5).](graphics/09-compare-and-floaters.svg)
*1: Photograph (Zdjęcie); 2: Render (Rendering) z ubytkiem na krawędzi i smugami; 3: Detail error (Błąd szczegółów) wskazujący każdą rozbieżność; 4: ścieżka kamer, na której wyniki wciąż mogą być wysokie; 5: luźne smugi („floaters”) widoczne po obrocie poza ścieżką. Sprawdzaj zakładkę Images z opcją Error map i obracaj widok poza ścieżkę kamer, aby wychwycić smugi.*

![Widok Images porównujący trzy panele obok siebie dla jednej klatki treningowej: Photograph po lewej, Render pośrodku i mapę cieplną Detail error po prawej.](pictures/06-images-comparison.png)
*Widok Images porównujący obok siebie Photograph, Render i Detail error dla jednego zdjęcia treningowego.*

Jeśli powierzchnie wyglądają na puste, wygięte lub zaszumione:

- Podnieś **Floater suppression** (Tłumienie unoszących się artefaktów; domyślnie `off`, wyłączone) na `mild` (lekko) lub `moderate` (umiarkowanie); poziom `strong` (silnie) zachowaj dla uporczywego szumu, ponieważ może zmiękczać drobne detale.
- Na ekranie zbioru danych zaznacz **Estimate depth and normals** (Oszacuj głębię i normalne) dla **Normal maps** (Mapy normalnych, kierunek powierzchni) i opcjonalnie **Depth maps** (Mapy głębi, odległość powierzchni), z **MoGe-2 base** w polu **Geometry model** (Model geometrii). Za pierwszym razem kliknij **Get the geometry model** (Pobierz model geometrii): centrum aplikacji otworzy się na stronie tego modelu, gdzie zobaczysz rozmiar, a potem licencję, zanim cokolwiek zostanie pobrane. Zainstaluj tam model i wróć do Spirula Studio. Następnie kliknij **Update Dataset** (Zaktualizuj zbiór danych) i trenuj ponownie z zaznaczoną opcją **Use dataset normal maps** (Użyj map normalnych zbioru danych; i opcjonalnie **Use dataset depth maps**, Użyj map głębi zbioru danych).
- Otwórz **Edit Reconstruction** (Edytuj rekonstrukcję) na ekranie zbioru danych, jeśli pojedyncze kamery zeszły ze ścieżki.

## Oglądanie w 3D

Otwórz **View** i upewnij się, że opcja **Włącz 3D** jest zaznaczona, aby oglądać scenę lub dowolny plik `.ply` otwarty przez **File > Open a Splat File...** (Plik > Otwórz plik splat...) w stereoskopowym 3D.
Spirula Studio wysyła pełne obrazy side-by-side dla obu oczu do pulpitu, więc działa na telewizorach i projektorach 3D, zestawach VR, wyświetlaczach 3D bez okularów, dowolnym monitorze z okularami czerwono-cyjanowymi oraz zwykłym monitorze 2D bez żadnych zmian.

![Schemat stereo od lewej do prawej: jedna klatka podzielona na widok lewego (1) i prawego oka (2) z lekkim poziomym przesunięciem doniczki, trafia przez blok pulpitu (3) do ekranu 3D pokazującego jedną doniczkę z głębią przed cofniętym tłem (4).](graphics/10-stereo-two-eyes-to-depth.svg)
*1: widok dla lewego oka; 2: widok dla prawego oka obok w pełnej klatce side-by-side; 3: pulpit dopasowujący parę do formatu ekranu 3D; 4: jeden obraz z głębią na wyświetlaczu. Zostaw zaznaczoną opcję View > Włącz 3D (View: Widok), a format ekranu, kolejność oczu i granice głębi ustaw w View > Ustawienia ekranu.*

Po zaznaczeniu opcji **Włącz 3D** pod **View** pojawia się **Szerokość renderowania na oko** (domyślnie `1024` piksele); otwórz **View > Ustawienia ekranu** (View: Widok), aby wybrać format ekranu 3D, kolejność oczu i granice głębi.

![Wytrenowana scena w Spirula Studio z zaznaczoną opcją View > Włącz 3D, pokazana tylko jako widok dla lewego oka. Obraz jest odnośnikiem do obrazu 3D, który zawiera widoki dla obu oczu.](pictures/07-result-in-3d.pns)
*Wytrenowana scena z zaznaczoną opcją View (Widok) > Włącz 3D, pokazana tutaj jako jeden widok, dla lewego oka. Kliknij obraz, aby otworzyć obraz 3D z oboma widokami: pełną parę side-by-side (PNG ze znacznikiem sTER), w której scena ma głębię, a menu i panele pozostają płaskie w płaszczyźnie ekranu.*

## Kolejne możliwości

- **Nagrania 360 stopni:** wybierz **360 camera (360-camera)** (Kamera 360) pod **Preset** na obu ekranach. Osoba trzymająca kamerę jest na każdym obrazie 360 stopni, więc zawsze ją zamaskuj: na ekranie zbioru danych to ustawienie samo zaznacza **Remove moving or unwanted objects** (Usuń ruchome lub niechciane obiekty) i wpisuje ludzi w polu **What to remove** (Co usunąć); następny punkt mówi, jak zdobyć potrzebne modele. Tylko dla pliku `.360` z kamery GoPro wybierz też **Perspective views** (Widoki perspektywiczne) lub **Equirectangular panorama** (Panorama równoprostokątna) pod **Unwrap into (360 video)** (Rozwiń do: wideo 360).
- **Maskowanie ruchomych obiektów lub stolików obrotowych:** zaznacz **Remove moving or unwanted objects** (Usuń ruchome lub niechciane obiekty; z zaznaczoną opcją **Hide masked areas from the reconstruction too**, Ukryj zamaskowane obszary także przed rekonstrukcją). Potrzebne są do tego dwa modele. Za pierwszym razem kliknij **Get the model** (Pobierz model): centrum aplikacji otworzy się na stronie modelu maskującego. Zainstaluj go tam, wróć i kliknij **Get the model** ponownie: za drugim razem otworzy się strona modelu, który znajduje rzeczy po nazwie. Przy obu modelach zobaczysz rozmiar, a potem licencję, zanim cokolwiek zostanie pobrane. Następnie wpisz w polu **What to remove** (Co usunąć), po angielsku, co zamaskować, i sprawdź wynik przez **Try the mask...** (Wypróbuj maskę...). Popraw błędy w **Correct Masks** (Popraw maski; narzędzia **Pen**, Pióro, i **Propagate**, Rozpropaguj) oraz wybierz **Ignore distractors** (Ignoruj zakłócenia) lub **Cut out background** (Wytnij tło) pod **Mask mode** (Tryb maski).
- **Gęstsze punkty początkowe:** zaznacz **Enable dense reconstruction** (Włącz gęstą rekonstrukcję). Za pierwszym razem kliknij **Get the dense matching model** (Pobierz model gęstego dopasowania): centrum aplikacji otworzy się na stronie tego modelu, gdzie zobaczysz rozmiar, a potem licencję, zanim cokolwiek zostanie pobrane. Zainstaluj tam model i wróć. Następnie kliknij **Create Dataset** (Utwórz zbiór danych) lub **Update Dataset** (Zaktualizuj zbiór danych), a w module treningowym pozostaw **Dense cloud** (Gęsta chmura) pod **Starting points** (Punkty początkowe).
- **Wstrzymywanie i wznawianie:** użyj **Pause**, aby obejrzeć wynik, lub **Stop** (Zatrzymaj) i następnie **Stop and Save** (Zatrzymaj i zapisz), aby wznowić później przez **File > Resume Training...** (Plik > Wznów trening...).

## Podziękowania

- Metodę rejestracji i treningu opracowano własnymi słowami na podstawie filmu, którego autorem jest Andrey Lebrov: [Train Gaussian Splats LIKE A BOSS](https://www.youtube.com/watch?v=QW8ec3qquHA).
- Etapy obsługi Spirula Studio zweryfikowano z trzyczęściowym poradnikiem, którego autorem jest Olli Huttunen: [Część 1](https://www.youtube.com/watch?v=VeHQKk8t67o), [Część 2](https://www.youtube.com/watch?v=iUB1Fcrrpeg), [Część 3](https://www.youtube.com/watch?v=YavvhW2p7cI).
- Autorem Spirula Studio jest Harry Chen (`harry7557558`); program jest udostępniany na licencji GNU General Public License v3.0 (GPL-3.0).
