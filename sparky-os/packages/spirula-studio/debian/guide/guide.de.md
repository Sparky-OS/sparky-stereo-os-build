# Eine Szene für Spirula Studio aufnehmen

**Kurzfassung:** Fotografieren Sie ein ruhiges Motiv bei gleichmäßigem Licht aus sich überlappenden Blickwinkeln, erstellen Sie in Spirula Studio einen Datensatz, stimmen Sie Splat-Anzahl und Farbdetail auf Motiv und Grafikkarte ab und lassen Sie auf einem 3D-Bildschirm **Ansicht > 3D aktivieren** angehakt.

Spirula Studio verwandelt Fotos oder Videos in einen 3D-Gaussian-Splat aus tausenden winzigen, weichen, farbigen Ellipsen („Splats“), die sich aus jedem Blickwinkel nahtlos ineinanderfügen.
Gleichmäßiges Licht, präzise Schärfe und ruhige Bewegungen zählen mehr als teure Ausrüstung.
Um den Ablauf vor dem Fotografieren einer eigenen Szene auszuprobieren, öffnen Sie **Datei > Beispiel öffnen... > Training mit 16 Bildern vorbereiten**.

![Sechs nummerierte Karten mit Pfeilen von links nach rechts: Kameras rund um ein Motiv, Fotos und Video in einen Ordner, Punktwolke mit Kameras, farbige Splat-Ellipsen mit Fortschrittsbalken, drei Vergleichsfelder mit Lupe und ein 3D-Bildschirm nebeneinander.](graphics/01-workflow-six-steps.svg)
*1: Gehen Sie um das Motiv herum; 2: Laden Sie Fotos oder Videos in einen Datensatz; 3: Rekonstruieren und prüfen Sie die Kamerabahn; 4: Trainieren Sie die Splats; 5: Prüfen Sie Foto, Rendering und Fehler; 6: Betrachten Sie das Ergebnis in 3D mit Ansicht > 3D aktivieren. Spirula Studio erledigt die Schritte 2 bis 6 in einem Programm.*

## Was Sie brauchen

Verwenden Sie ein Smartphone oder eine Kamera, bei der sich Belichtung und Fokus sperren lassen, ein unbewegtes Motiv und Spirula Studio auf einem Rechner mit unterstützter Grafikkarte.
Spirula Studio übernimmt Bildextraktion, Kameraausrichtung, Maskierung und Training selbst, sodass kein weiteres Programm nötig ist.
Beginnen Sie mit einem strukturierten Einzelmotiv, etwa einem Blumentopf oder einer Parkbank, bevor Sie sich an einen ganzen Raum wagen.

## Licht, Objektiv und Verschluss

Fotografieren Sie bei weichem, gleichmäßigem Licht, etwa unter bedecktem Himmel oder bei diffusem Innenlicht.
Direktes Sonnenlicht erzeugt wandernde Schatten und harte Reflexe, die im Ergebnis als wolkige Schlieren erscheinen.
Sperren Sie nach Möglichkeit Weißabgleich, ISO und Belichtung manuell, damit Farben und Helligkeit gleich bleiben.

![Drei Lichtfelder: Feld 1 (durchgehender Rahmen, Haken) zeigt weiches Wolkenlicht gleichmäßig auf einem Topf; Feld 2 (gestrichelt, Kreuz) zeigt direktes Sonnenlicht mit Glanzpunkt und schraffiertem Schatten; Feld 3 zeigt den eigenen Schatten auf dem Topf.](graphics/02-lighting-even-vs-hard.svg)
*1: Weiches, gleichmäßiges Licht bei bedecktem Himmel oder diffusem Innenlicht hält die Farben stabil; 2: Direktes Sonnenlicht oder eine einzelne harte Lampe erzeugt scharfe Schatten und grelle Reflexe; 3: Licht im Rücken wirft beim Herumgehen Ihren eigenen Schatten auf das Motiv. Fotografieren Sie bei weichem, gleichmäßigem Licht und halten Sie Ihren Schatten aus dem Bild.*

Wählen Sie eine kurze Verschlusszeit, damit jedes Bild knackig scharf bleibt, denn Bewegungsunschärfe lässt Kanten zu Dunst verschwimmen.
Vermeiden Sie bei gewöhnlichen Kameras Weitwinkelobjektive unter etwa 35 mm Kleinbildäquivalent, da starke Randverzeichnung die Kameraausrichtung erschwert.
Bleiben Sie am Smartphone beim Hauptobjektiv ohne Zoom (vermeiden Sie das Ultraweitwinkelobjektiv); treten Sie etwas weiter zurück, oder blenden Sie an der Kamera leicht ab, damit das gesamte Motiv scharf bleibt.

![Zwei Vergleichsfelder: Links (durchgehend, Haken) zeigt ein kurzes Verschlussfenster (1) einen scharfen Topf mit klaren Eckpunkten (2); rechts (gestrichelt, Kreuz) zeigt eine lange Belichtung in Bewegung (3) verwischte Konturen (4).](graphics/03-shutter-sharp-vs-blur.svg)
*1: Kurze Belichtung durch eine kurze Verschlusszeit; 2: Scharfe Kanten mit klaren Punkten für die Ausrichtung; 3: Lange Belichtung bei langsamer Verschlusszeit in Bewegung; 4: Verwischte Kanten, die zu Dunst werden. Wählen Sie eine kurze Verschlusszeit, damit jedes Bild scharf bleibt.*

## Bewegung durch die Szene und Abdeckung

Gehen Sie in überlappenden Kreisen auf Augenhöhe, höher und tiefer um das Motiv herum.

![Zwei Ansichten des Rundgangs: Links zeigt die Draufsicht einen Topf in der Mitte (1) im Kreis aus acht nach innen gerichteten Kameras (2); rechts zeigt die Seitenansicht drei Ringe um den Topf auf hoher (3), mittlerer (4) und tiefer (5) Höhe.](graphics/04-orbit-three-rings.svg)
*1: Ruhiges Motiv in der Mitte; 2: Vollständiger Rundgang von oben mit jeder Aufnahme nach innen gerichtet; 3: Hoher Kreis leicht nach unten geneigt; 4: Kreis auf Augenhöhe; 5: Tiefer Kreis leicht nach oben geneigt. Gehen Sie in überlappenden Kreisen auf drei Höhen ganz um das Motiv herum.*

Gehen Sie seitlich weiter, statt sich auf der Stelle zu drehen, damit Parallaxe entsteht (nahe Gegenstände verschieben sich stärker als ferne) und Spirula Studio Tiefe berechnen kann.
Überlappen Sie jede Oberfläche zwischen benachbarten Aufnahmen und halten Sie den eigenen Schatten, Passanten und schwankende Pflanzen aus dem Bild.
Gehen Sie um Gegenstände auf einem Tisch herum, statt sie vor einem festen Raum zu drehen, weil ein fester Hintergrund die Kameraausrichtung in die Irre führt; wenn Sie einen Drehteller nutzen, maskieren Sie vor dem Training den Hintergrund aus.

![Drei Geometriefelder: Feld 1 (durchgehend, Haken) zeigt zwei seitlich versetzte Kameras mit kreuzenden Sehstrahlen am Objekt; Feld 2 (gestrichelt, Kreuz) zeigt Drehen auf der Stelle; Feld 3 zeigt zwei Rahmen (3 und 4) mit breiter schraffierter Überlappung (5).](graphics/05-parallax-and-overlap.svg)
*1: Seitliches Weitergehen verschiebt das Motiv vor dem Hintergrund (Parallaxe), sodass Tiefe berechnet werden kann; 2: Drehen auf der Stelle liefert keine Parallaxe; 3: Bildausschnitt der ersten Aufnahme; 4: Ausschnitt der nächsten Aufnahme; 5: Gemeinsame Überlappung derselben Fläche. Gehen Sie seitlich weiter statt auf der Stelle zu drehen und überlappen Sie jede Fläche.*

## Matte und glänzende Objekte

Matte, strukturierte Oberflächen (Stein, Ziegel, Rinde, Stoff, Holz) lassen sich leicht ausrichten, weil ihre Farbe aus jedem Blickwinkel konstant bleibt.
Glänzender Kunststoff, poliertes Metall, Glas, Spiegel und kahle Wände verändern ihr Aussehen bei jeder Bewegung und liefern der Ausrichtung weniger Punkte.
Erfassen Sie matte Strukturen rund um glänzende Bereiche besonders gründlich, damit die Kameras sicher sitzen; glänzende Motive brauchen beim Training zudem weniger Splats.

![Drei Oberflächenfelder: Feld 1 (Haken) zeigt einen matten Block mit gleichmäßiger Streuung zu zwei Kameras; Feld 2 (gestrichelt, Kreuz) zeigt eine glänzende Fläche mit einem scharfen Reflexstrahl; Feld 3 (Haken) zeigt Ankerpunkte auf matter Unterlage (3) um ein glänzendes Objekt (4).](graphics/06-matte-vs-shiny.svg)
*1: Matte, strukturierte Flächen bleiben aus jedem Winkel konstant und richten sich leicht aus; 2: Glänzende oder durchsichtige Flächen verändern sich bei jeder Bewegung und liefern weniger Punkte; 3: Gründlich erfasste matte Struktur rundherum zum Verankern der Kameras; 4: Glänzendes Objekt darin. Erfassen Sie matte Strukturen rund um glänzende Bereiche besonders gründlich.*

## Wie viele Bilder, und Video oder Fotos

Standbilder liefern schärfere Kanten als Videos, besonders in sauberen Serienaufnahmen mit kurzer Verschlusszeit.
Es gibt keine feste Idealzahl: Entscheidend ist, dass jede Oberfläche in mehreren benachbarten Aufnahmen vorkommt.
Für den Anfang brauchen Sie keine Hunderte von Aufnahmen, und für ein einzelnes Objekt bringen mehr als etwa 1.500 Bilder keinen Vorteil, weil fast identische Aufnahmen die Ausrichtung verlangsamen und den Grafikspeicher füllen, ohne neue Perspektiven zu liefern; dünnen Sie überzählige Serienbilder vor dem Import aus.

Video hilft, wenn die Zeit knapp ist, sofern Sie sich langsam bewegen und eine kurze Verschlusszeit wählen.
Spirula Studio kann aus jedem kurzen Videoabschnitt automatisch das schärfste Einzelbild auswählen.

![Zwei Spuren: Oben fünf getrennte scharfe Standbilder (1) neben einem gestrichelten Feld mit Kreuz und sechs gestapelten Serienbildern (2); unten ein Video in drei Fenstern zu je drei Bildern (3), mit gestrichenen unscharfen Bildern und je einem scharfen Bild (4).](graphics/07-photos-vs-video-frames.svg)
*1: Standbilder liefern scharfe Kanten aus verteilten Blickwinkeln; 2: Fast identische Serienbilder bringen keine neuen Perspektiven und sollten vor dem Import ausgedünnt werden; 3: Video in kurzen Abschnitten mit aussortierten unscharfen Bildern; 4: Pro Abschnitt wird automatisch das schärfste Bild behalten. Nutzen Sie scharfe Standbilder oder bewegen Sie sich bei Video langsam mit kurzer Verschlusszeit.*

## Die Bilder in Spirula Studio laden

![Startfenster von Spirula Studio mit den sieben Startschaltflächen links und den Reitern der Liste Zuletzt rechts.](pictures/01-first-window.png)
*Das Startfenster von Spirula Studio mit seinen sieben Startschaltflächen, darunter Beispiel öffnen... (Open an example...) und Datensatz aus Fotos oder Video erstellen … (Create Dataset from Photos or Video...); die Schaltfläche Eine Szene für Spirula Studio aufnehmen (How to capture a scene for Spirula Studio) öffnet diese Anleitung.*

1. Öffnen Sie Spirula Studio und klicken Sie auf **Datensatz aus Fotos oder Video erstellen …** (oder **Datei > Neuer Datensatz …**).
2. Klicken Sie für einen Fotoordner auf **Fotos hinzufügen …** oder für Videoclips auf **Video hinzufügen …**.
3. Schneiden Sie bei Videos verwackelte Enden in der Vorschau mit **Hier beginnen** (`I`), **Hier enden** (`O`) und **Ganzes Video** weg und stellen Sie neben jedem Clip die Bildrate ein (Standard `2` Bilder pro Sekunde, angezeigt als `2 fps`; kleinere Werte behalten weniger Bilder).
4. Prüfen Sie bei Standbildern **Fotos in den Datensatz** (Standard **Kopieren, als JPEG neu kodiert**); wählen Sie **Kopieren** oder **Dort lassen, wo sie sind**, um das erneute Kodieren zu überspringen.
5. Wählen Sie mit **Durchsuchen …** einen eigenen, leeren Ausgabeordner für den Datensatz.
6. Lassen Sie unter **Einstellungen** für eine Aufnahme mit einem Objektiv **Qualität** auf **Hoch (empfohlen)**, **Kamera / Objektiv** auf **OpenCV**, **Kamera teilen** auf **Eine Kamera je Ordner** und **Bildzuordnung** auf **Automatisch**.
7. Haken Sie **Unscharfe Bilder überspringen** an (Standard **Unschärfeschwelle** `8` Pixel, angezeigt als `8 px`), falls Aufnahmen weich wirken, und erhöhen Sie optional **Ähnliche Bilder überspringen** über `0`, um Fast-Duplikate auszusortieren.
8. Bei Videos können Sie optional **Rate an die Bewegung anpassen** anhaken, damit Drehungen mehr Bilder behalten als Pausen; **Schärfefenster** (Standard `3`; erscheint erst nach dem Öffnen des Abschnitts **Erweitert**) wählt pro Gruppe das schärfste Bild.
9. Klicken Sie auf **Datensatz erstellen** und warten Sie, bis die Rekonstruktion abgeschlossen ist.
10. Prüfen Sie **Bilder**, **Schärfe** (nur bei Video), **Merkmale**, **Zuordnungskarte** und **Modell** auf eine ruhige Kamerabahn und klicken Sie dann auf **Im Trainer öffnen**.

![Ansicht Neuer Datensatz mit einem Fotoordner und einem Videoclip links, der Videovorschau mit Schnittmarken rechts und der Anzeige Behaltene Bilder: etwa 16 darunter.](pictures/02-new-dataset-photos-and-video.png)
*Die Ansicht Neuer Datensatz mit hinzugefügtem Fotoordner und Video, der Vorschau mit Schnittmarken, dem Ratenfeld 2 fps und der Anzeige Behaltene Bilder: etwa 16 (Frames kept: about 16).*

![Fertiger Datensatz im Reiter Modell mit 24 von 24 platzierten Kameras als Ring um 12.606 spärliche Punkte und der Schaltfläche Im Trainer öffnen unten links; die Ansicht ist so weit zurückgezogen, dass der ganze Ring zu sehen ist.](pictures/03-dataset-model-tab.png)
*Ein fertiger Datensatz im Reiter Modell, die Ansicht mit dem Mausrad so weit zurückgezogen, dass der ganze Ring zu sehen ist: Die 24 platzierten Kameras bilden einen sauberen Ring um die spärlichen Punkte, bereit für Im Trainer öffnen (Open in Trainer).*

## Die Szene trainieren

Prüfen Sie oben in der Trainer-Seitenleiste die Anzahl der Kameras und Startpunkte (die Zusammenfassung mit **Kameras** und **Punkte**).
Unter **Voreinstellung** passt **Allzweck (3dgs)** für die meisten Szenen; für ein zentriertes Einzelobjekt senkt **Zentriertes Objekt (centered-object)** **Maximale Splats** auf `200000` und schaltet die Hintergrundmaskierung ein, sobald Masken vorhanden sind.

Prüfen Sie unter **Grundeinstellungen** den **Ausgabeordner** (Standard: der Ordner `outputs` im Datensatz) und geben Sie bei Bedarf unter **Laufname** einen Namen ein (bleibt das Feld leer, wird der Lauf nach dem Datensatz und der Uhrzeit benannt).
Lassen Sie **Trainingsschritte** auf `30000`, **Primitiv** auf `3dgs`, **Farbkorrektur per Bilateral Grid** und **PPISP-Farbkorrektur** angehakt (gleichen kleine Belichtungs- und Farbschwankungen aus) und **Kalibrierkorrektur** auf `einfach (basic)`.

![Trainer-Ansicht vor dem Training mit spärlicher Punktwolke und Kameraring rechts sowie den Grundeinstellungen links, darunter Maximale Splats, Farbdetail (SH) und Unterdrückung von Schwebeteilen.](pictures/04-trainer-sidebar-before-training.png)
*Die Trainer-Seitenleiste mit den Vorgaben vor dem Training: Maximale Splats, Farbdetail (SH) und Unterdrückung von Schwebeteilen (Floater suppression) liegen unter Grundeinstellungen (Basic Options) neben der Punktwolkenvorschau.*

Drei Einstellungen bestimmen das Gleichgewicht zwischen Detailreichtum und Grafikspeicher:

- **Maximale Splats** (Standard `1000000`): begrenzt die Gesamtzahl der Splats.
  Geben Sie bei glänzenden Motiven (Glas, Chrom, lackierte Flächen) eine kleinere Grenze nahe Ihrer Startpunktzahl ein (zum Beispiel `100000` bis `250000`), damit weniger, aber größere Splats Reflexionen glatt statt fleckig halten.
  Bei detailreichen matten Szenen (Laub, Ziegel, Stein) behalten Sie `1000000` oder mehr, sofern der Speicher reicht.
- **Farbdetail (SH)** (Standard `3`, Bereich `0` bis `4`): legt den Grad der Kugelflächenfunktionen fest, der steuert, wie sich Farbe und Glanz je nach Blickwinkel ändern.
  Behalten Sie `3` für Reflexionen, senken Sie den Wert bei matten Szenen Richtung `0`, um Grafikspeicher und Dateigröße zu sparen, und vermeiden Sie `4`, weil viele Betrachter diesen Grad nicht unterstützen.
- **Grafikspeicher und Auflösung**: Achten Sie in der Speicherleiste auf **OOM-Risiko: gering**, **OOM-Risiko: mittel** oder **OOM-Risiko: hoch** (OOM steht für „out of memory“, also Speichermangel) und fahren Sie für **Größte Einsparungen an der Spitze** mit dem Mauszeiger darüber.
  Bei mittlerem oder hohem Risiko senken Sie **Bildauflösung** von **original** auf `1/2`, begrenzen **Maximale Bildkante** (Standard `0`, ohne Grenze) oder reduzieren **Maximale Splats** und **Farbdetail (SH)**.

![Vier Felder in zwei Spalten: Links wenige große glatte Ellipsen mit Haken (1) über vielen winzigen fleckigen Ellipsen mit Kreuz (2); rechts drei Kameras mit verschiedenen Farben und Formen (3) über drei Kameras mit demselben matten Kreis (4).](graphics/08-splats-and-sh-balance.svg)
*1: Weniger, größere Splats halten glänzende Reflexionen glatt; 2: Zu viele winzige Splats machen glänzende Flächen fleckig; 3: Ein höheres Farbdetail (SH) verändert Farbe und Glanz je nach Blickwinkel; 4: Ein niedrigeres Farbdetail (SH) hält matte Farben konstant und spart Grafikspeicher. Stimmen Sie Maximale Splats und Farbdetail (SH) auf glänzende oder matte Motive ab.*

Klicken Sie auf **Training starten**.
Nach dem Training speichert Spirula Studio `<run>.ply` (das fertige Splat-Modell) und `<run>.tar` automatisch in einem nach dem Lauf benannten Unterordner im **Ausgabeordner**, ohne eigenen Exportschritt.

![Trainer-Ansicht nach dem Standardtraining mit 30.000 Schritten, mit der trainierten 3D-Splat-Ente im Ansichtsfenster und der Grafikspeicherleiste darunter bei 0.41 / 1.03 / 12.00 GiB.](pictures/05-trainer-after-training-vram-bar.png)
*Der Trainer nach dem Standardtraining mit 30.000 Schritten: der trainierte Splat in der 3D-Ansicht, darunter die Grafikspeicherleiste (0.41 / 1.03 / 12.00 GiB). Während das Training läuft, steht neben der Leiste das OOM-Risiko: wie wahrscheinlich es ist, dass der Grafikspeicher nicht ausreicht.*

## Das Ergebnis prüfen und schwache Geometrie verbessern

Drehen Sie während des Trainings die **3D-Ansicht**, mit **live** für laufende Aktualisierungen und **Kameras** für die Kamerapositionen (beide standardmäßig angehakt), und drücken Sie **Ansicht zurücksetzen** zum Neuzentrieren.
Bleibt die Ansicht nach dem Training leer, stellen Sie **Zentrum** auf `Median der Punktwolke` und drücken erneut **Ansicht zurücksetzen**.
Unter **Kennzahlen** zeigt das Diagramm standardmäßig **PSNR** (Rechtsklick für **SSIM**, **Verlust** oder **Verlust (log)**), und die Zusammenfassung darunter gibt immer Splat-Anzahl, PSNR, SSIM und Verlust aus.
Höhere PSNR- und SSIM-Werte bedeuten größere Nähe zu Ihren Fotos, doch selbst hohe Werte aus den Kamerapositionen können noch lose Schlieren („Schwebeteile“) verbergen, die abseits der Bahn sichtbar werden.

Wechseln Sie zu **Bilder**, um **Foto** und **Rendering** per **Einzelbilder** oder **Überblenden** zu vergleichen, mit angehakter **Fehlerkarte**, sodass **Detailfehler** Abweichungen hervorhebt.

![Zwei Bereiche: Links zeigen drei Felder ein sauberes Foto (1), ein Rendering mit Randfehler und zwei Schlieren (2) und eine dunkle Fehlerkarte mit schraffierten Markierungen (3); rechts zeigt eine Draufsicht den Kamerabogen (4) und eine Seitenansicht auf schraffierte Schwebeteile (5).](graphics/09-compare-and-floaters.svg)
*1: Foto; 2: Rendering mit Kantenfehler und losen Schlieren; 3: Detailfehler, der jede Abweichung hervorhebt; 4: Kamerabahn, auf der die Werte noch hoch wirken können; 5: Lose Schlieren (Schwebeteile), die erst abseits der Bahn auffallen. Prüfen Sie Bilder mit angehakter Fehlerkarte und drehen Sie die Ansicht abseits der Kamerabahn, um Schwebeteile zu entdecken.*

![Ansicht Bilder mit drei Feldern nebeneinander für ein Trainingsbild: Foto links, Rendering in der Mitte und die Wärmekarte Detailfehler rechts.](pictures/06-images-comparison.png)
*Die Ansicht Bilder (Images) im direkten Vergleich von Foto, Rendering und Detailfehler (Detail error) für ein Trainingsbild.*

Wenn Oberflächen hohl, verbogen oder verrauscht wirken:

- Erhöhen Sie **Unterdrückung von Schwebeteilen** (Standard `aus (off)`) auf `leicht (mild)` oder `mittel (moderate)`; nutzen Sie `stark (strong)` nur bei hartnäckigem Rauschen, da es feine Details weichzeichnen kann.
- Haken Sie in der Datensatzansicht **Tiefe und Normalen schätzen** für **Normalenkarten** (Oberflächenrichtung) und optional **Tiefenkarten** (Oberflächenabstand) an, mit **MoGe-2 mittel** als **Geometriemodell**. Klicken Sie beim ersten Mal auf **Geometriemodell holen**: Das App-Center öffnet sich beim Eintrag dieses Modells; dort sehen Sie die Größe und danach die Lizenz, bevor etwas heruntergeladen wird. Installieren Sie das Modell dort und kehren Sie zu Spirula Studio zurück. Klicken Sie dann auf **Datensatz ergänzen** und trainieren Sie erneut mit angehakter Option **Normalenkarten des Datensatzes verwenden** (und optional **Tiefenkarten des Datensatzes verwenden**).
- Öffnen Sie in der Datensatzansicht **Rekonstruktion bearbeiten**, wenn einzelne Kameras von der Bahn abgewichen sind.

## Das Ergebnis in 3D sehen

Öffnen Sie **Ansicht** und achten Sie darauf, dass **3D aktivieren** angehakt ist, um die Szene oder jede über **Datei > Splat-Datei öffnen …** geladene `.ply`-Datei in Stereo-3D zu betrachten.
Spirula Studio sendet vollständige Side-by-Side-Augenbilder an den Desktop, sodass es auf 3D-Fernsehern und 3D-Projektoren, VR-Headsets, brillenlosen 3D-Displays, jedem Monitor mit Rot-Cyan-Brille und auf einem gewöhnlichen 2D-Monitor ohne jede Änderung funktioniert.

![Stereo-Ablauf von links nach rechts: Ein Rahmen geteilt in die linke (1) und rechte Augenansicht (2) mit waagerecht gegeneinander versetztem Topf, über das Desktop-Filterfeld (3) zu einem 3D-Bildschirm mit räumlichem Bild vor zurückgesetztem Hintergrund (4).](graphics/10-stereo-two-eyes-to-depth.svg)
*1: Ansicht für das linke Auge; 2: Ansicht für das rechte Auge daneben in einem vollständigen Side-by-Side-Bild; 3: Der Desktop wandelt das Paar in das Format Ihres 3D-Bildschirms um; 4: Ein räumliches Bild mit Tiefe auf dem Bildschirm. Lassen Sie Ansicht > 3D aktivieren angehakt und stellen Sie Format, Augenreihenfolge und Tiefengrenzen unter Ansicht > Anzeigeeinstellungen ein.*

Ist **3D aktivieren** angehakt, erscheint unter **Ansicht** die **Renderbreite pro Auge** (Standard `1024` Pixel); über **Ansicht > Anzeigeeinstellungen** stellen Sie Format, Augenreihenfolge und Tiefengrenzen Ihres 3D-Bildschirms ein.

![Die trainierte Szene in Spirula Studio mit angehaktem Ansicht > 3D aktivieren, gezeigt nur mit der Ansicht für das linke Auge. Das Bild ist ein Link zum 3D-Bild, das die Ansichten für beide Augen enthält.](pictures/07-result-in-3d.pns)
*Die trainierte Szene mit angehaktem Ansicht > 3D aktivieren, hier als eine einzige Ansicht gezeigt, die für das linke Auge. Klicken Sie auf das Bild, um das 3D-Bild mit beiden Ansichten zu öffnen: ein vollständiges Side-by-Side-Paar (PNG mit sTER-Block), in dem die Szene Tiefe hat und Menüs und Leisten flach auf der Bildschirmebene bleiben.*

## Weiterführende Funktionen

- **360-Grad-Aufnahmen:** Wählen Sie auf beiden Ansichten unter **Voreinstellung** **360-Kamera (360-camera)** (im Trainer **360-Grad-Kamera (360-camera)**). Wer die Kamera hält, ist auf jedem 360-Grad-Bild zu sehen; maskieren Sie diese Person daher immer aus: In der Datensatzansicht hakt diese Voreinstellung **Bewegte oder unerwünschte Objekte entfernen** bereits an und trägt Personen unter **Was weg soll** ein; wie Sie die nötigen Modelle bekommen, steht im nächsten Punkt. Nur bei einer `.360`-Datei einer GoPro wählen Sie außerdem unter **Entfalten zu (360-Video)** **Perspektivische Ansichten** oder **Äquirektanguläres Panorama**.
- **Bewegte Objekte oder Drehteller maskieren:** Haken Sie **Bewegte oder unerwünschte Objekte entfernen** an (zusammen mit **Maskierte Bereiche auch vor der Rekonstruktion verbergen**). Dafür sind zwei Modelle nötig. Klicken Sie beim ersten Mal auf **Modell holen**: Das App-Center öffnet sich beim Eintrag des Maskierungsmodells. Installieren Sie es dort, kehren Sie zurück und klicken Sie erneut auf **Modell holen**: Der zweite Eintrag gehört zu dem Modell, das Dinge anhand ihres Namens findet. Bei beiden sehen Sie die Größe und danach die Lizenz, bevor etwas heruntergeladen wird. Geben Sie dann unter **Was weg soll** auf Englisch ein, was maskiert werden soll, und prüfen Sie das Ergebnis über **Maske ausprobieren …**. Bessern Sie Fehler in **Masken korrigieren** (**Zeichenstift** und **Übertragen**) aus und wählen Sie unter **Maskenmodus** **Störendes ignorieren** oder **Hintergrund freistellen**.
- **Dichtere Startpunkte:** Haken Sie **Dichte Rekonstruktion aktivieren** an. Klicken Sie beim ersten Mal auf **Modell für dichten Abgleich holen**: Das App-Center öffnet sich beim Eintrag dieses Modells; dort sehen Sie die Größe und danach die Lizenz, bevor etwas heruntergeladen wird. Installieren Sie das Modell dort und kehren Sie zurück. Klicken Sie dann auf **Datensatz erstellen** oder **Datensatz ergänzen** und lassen Sie im Trainer unter **Startpunkte** **Dichte Punktwolke** gewählt.
- **Anhalten und fortsetzen:** Nutzen Sie **Pause** zum Prüfen oder **Anhalten** und dann **Anhalten und speichern**, um das Training später über **Datei > Training fortsetzen …** wieder aufzunehmen.

## Danksagung

- Aufnahme- und Trainingsmethode in eigenen Worten nach Andrey Lebrovs Video: [Train Gaussian Splats LIKE A BOSS](https://www.youtube.com/watch?v=QW8ec3qquHA).
- Die Schritte in Spirula Studio wurden gegen Olli Huttunens dreiteiliges Tutorial geprüft: [Teil 1](https://www.youtube.com/watch?v=VeHQKk8t67o), [Teil 2](https://www.youtube.com/watch?v=iUB1Fcrrpeg), [Teil 3](https://www.youtube.com/watch?v=YavvhW2p7cI).
- Spirula Studio stammt von Harry Chen (`harry7557558`) und steht unter der GNU General Public License v3.0 (GPL-3.0).
