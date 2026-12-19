# Eine Szene für Spirula Studio aufnehmen

**Kurzfassung:** Fotografieren Sie ein ruhiges Motiv bei gleichmäßigem Licht aus sich überlappenden Blickwinkeln, erstellen Sie in Spirula Studio einen Datensatz, stimmen Sie Splat-Anzahl und Farbdetail auf Motiv und Grafikkarte ab und lassen Sie auf einem 3D-Bildschirm **Ansicht > 3D aktivieren** angehakt.

Spirula Studio verwandelt Fotos oder Videos in einen 3D-Gaussian-Splat aus tausenden winzigen, weichen, farbigen Ellipsen („Splats“), die sich aus jedem Blickwinkel nahtlos ineinanderfügen.
Gleichmäßiges Licht, präzise Schärfe und ruhige Bewegungen zählen mehr als teure Ausrüstung.
Zum ersten Üben öffnen Sie **Datei > Beispiel öffnen... > Training mit 16 Bildern vorbereiten**.

## Was Sie brauchen

Verwenden Sie ein Smartphone oder eine Kamera, bei der sich Belichtung und Fokus sperren lassen, ein unbewegtes Motiv und Spirula Studio auf einem Rechner mit unterstützter Grafikkarte.
Spirula Studio übernimmt Bildextraktion, Kameraausrichtung, Maskierung und Training selbst, sodass kein weiteres Programm nötig ist.
Beginnen Sie mit einem strukturierten Einzelmotiv, etwa einem Blumentopf oder einer Parkbank, bevor Sie sich an einen ganzen Raum wagen.

## Licht, Objektiv und Verschluss

Fotografieren Sie bei weichem, gleichmäßigem Licht, etwa unter bedecktem Himmel oder bei diffusem Innenlicht.
Direktes Sonnenlicht erzeugt wandernde Schatten und harte Reflexe, die im Ergebnis als wolkige Schlieren erscheinen.
Sperren Sie nach Möglichkeit Weißabgleich, ISO und Belichtung manuell, damit Farben und Helligkeit gleich bleiben.

Wählen Sie eine kurze Verschlusszeit, damit jedes Bild knackig scharf bleibt, denn Bewegungsunschärfe lässt Kanten zu Dunst verschwimmen.
Vermeiden Sie bei gewöhnlichen Kameras Weitwinkelobjektive unter etwa 35 mm Kleinbildäquivalent, da starke Randverzeichnung die Kameraausrichtung erschwert.
Bleiben Sie am Smartphone beim Hauptobjektiv ohne Zoom und treten Sie etwas weiter zurück (oder blenden Sie an der Kamera leicht ab), damit das gesamte Motiv scharf bleibt.

## Bewegung durch die Szene und Abdeckung

Gehen Sie in überlappenden Kreisen auf Augenhöhe, höher und tiefer um das Motiv herum.
Gehen Sie seitlich weiter, statt sich auf der Stelle zu drehen, damit Parallaxe entsteht (nahe Gegenstände verschieben sich stärker als ferne) und Spirula Studio Tiefe berechnen kann.
Überlappen Sie jede Oberfläche zwischen benachbarten Aufnahmen und halten Sie den eigenen Schatten, Passanten und schwankende Pflanzen aus dem Bild.
Gehen Sie um Gegenstände auf einem Tisch herum, statt sie vor einem festen Raum zu drehen; auf einem Drehteller maskieren Sie vor dem Training den Hintergrund aus.

## Matte und glänzende Objekte

Matte, strukturierte Oberflächen (Stein, Ziegel, Rinde, Stoff, Holz) lassen sich leicht ausrichten, weil ihre Farbe aus jedem Blickwinkel konstant bleibt.
Glänzender Kunststoff, poliertes Metall, Glas, Spiegel und kahle Wände verändern ihr Aussehen bei jeder Bewegung und liefern der Ausrichtung weniger Punkte.
Erfassen Sie matte Strukturen rund um glänzende Bereiche besonders gründlich, damit die Kameras sicher sitzen; glänzende Motive brauchen beim Training zudem weniger Splats.

## Wie viele Bilder, und Video oder Fotos

Standbilder liefern schärfere Kanten als Videos, besonders in sauberen Serienaufnahmen mit kurzer Verschlusszeit.
Es gibt keine feste Idealzahl: Entscheidend ist, dass jede Oberfläche in mehreren benachbarten Aufnahmen vorkommt.
Für ein einzelnes Objekt bringen mehr als etwa 1.500 Bilder keinen Vorteil, weil fast identische Aufnahmen die Ausrichtung verlangsamen und den Grafikspeicher füllen, ohne neue Perspektiven zu liefern; dünnen Sie überzählige Serienbilder vor dem Import aus.

Video hilft, wenn die Zeit knapp ist, sofern Sie sich langsam bewegen und eine kurze Verschlusszeit wählen.
Spirula Studio kann aus jedem kurzen Videoabschnitt automatisch das schärfste Einzelbild auswählen.

## Die Bilder in Spirula Studio laden

1. Öffnen Sie Spirula Studio und klicken Sie auf **Datensatz aus Fotos oder Video erstellen …** (oder **Datei > Neuer Datensatz …**).
2. Klicken Sie für einen Fotoordner auf **Fotos hinzufügen …** oder für Videoclips auf **Video hinzufügen …**.
3. Schneiden Sie bei Videos verwackelte Enden in der Vorschau mit **Abspielen**, **Pause**, **Hier beginnen** (`I`), **Hier enden** (`O`) und **Ganzes Video** weg und stellen Sie neben jedem Clip die Bildrate ein (Standard `2` Bilder pro Sekunde, angezeigt als `2 fps`; kleinere Werte behalten weniger Bilder).
4. Prüfen Sie bei Standbildern **Fotos in den Datensatz** (Standard **Kopieren, als JPEG neu kodiert**); wählen Sie **Kopieren** oder **Dort lassen, wo sie sind**, um das erneute Kodieren zu überspringen.
5. Wählen Sie mit **Durchsuchen …** einen eigenen Ausgabeordner für den Datensatz.
6. Lassen Sie unter **Einstellungen** für eine Aufnahme mit einem Objektiv **Qualität** auf **Hoch (empfohlen)**, **Kamera / Objektiv** auf **OpenCV**, **Kamera teilen** auf **Eine Kamera je Ordner** und **Bildzuordnung** auf **Automatisch**.
7. Haken Sie **Unscharfe Bilder überspringen** an (Standard **Unschärfeschwelle** `8` Pixel, angezeigt als `8 px`), falls Aufnahmen weich wirken, und erhöhen Sie optional **Ähnliche Bilder überspringen** über `0`, um Fast-Duplikate auszusortieren.
8. Bei Videos können Sie optional **Rate an die Bewegung anpassen** anhaken, damit Drehungen mehr Bilder behalten als Pausen; **Schärfefenster** (Standard `3`; erscheint erst nach dem Öffnen des Abschnitts **Erweitert**) wählt pro Gruppe das schärfste Bild.
9. Klicken Sie auf **Datensatz erstellen** und warten Sie, bis die Rekonstruktion abgeschlossen ist.
10. Prüfen Sie **Bilder**, **Schärfe** (nur bei Video), **Merkmale**, **Zuordnungskarte** und **Modell** auf eine ruhige Kamerabahn und klicken Sie dann auf **Im Trainer öffnen**.

## Die Szene trainieren

Prüfen Sie oben in der Trainer-Seitenleiste die Anzahl der Kameras und Startpunkte (die Zusammenfassung mit **Kameras** und **Punkte**).
Unter **Voreinstellung** passt **Allzweck (3dgs)** für die meisten Szenen; für ein zentriertes Einzelobjekt senkt **Zentriertes Objekt (centered-object)** **Maximale Splats** auf `200000` und schaltet die Hintergrundmaskierung ein, sobald Masken vorhanden sind.

Prüfen Sie unter **Grundeinstellungen** den **Ausgabeordner** (Standard: der Ordner `outputs` im Datensatz) und geben Sie bei Bedarf unter **Laufname** einen Namen ein (bleibt das Feld leer, wird der Lauf nach dem Datensatz und der Uhrzeit benannt).
Lassen Sie **Trainingsschritte** auf `30000`, **Primitiv** auf `3dgs`, **Farbkorrektur per Bilateral Grid** und **PPISP-Farbkorrektur** angehakt (gleichen kleine Belichtungs- und Farbschwankungen aus) und **Kalibrierkorrektur** auf `einfach (basic)`.

Drei Einstellungen bestimmen das Gleichgewicht zwischen Detailreichtum und Grafikspeicher:

- **Maximale Splats** (Standard `1000000`): begrenzt die Gesamtzahl der Splats.
  Geben Sie bei glänzenden Motiven (Glas, Chrom, lackierte Flächen) eine kleinere Grenze nahe Ihrer Startpunktzahl ein (zum Beispiel `100000` bis `250000`), damit weniger, aber größere Splats Reflexionen glatt statt fleckig halten.
  Bei detailreichen matten Szenen (Laub, Ziegel, Stein) behalten Sie `1000000` oder mehr, sofern der Speicher reicht.
- **Farbdetail (SH)** (Standard `3`, Bereich `0` bis `4`): legt den Grad der Kugelflächenfunktionen fest, der steuert, wie sich Farbe und Glanz je nach Blickwinkel ändern.
  Behalten Sie `3` für Reflexionen, senken Sie den Wert bei matten Szenen Richtung `0`, um Grafikspeicher und Dateigröße zu sparen, und vermeiden Sie `4`, weil viele Betrachter diesen Grad nicht unterstützen.
- **Grafikspeicher und Auflösung**: Achten Sie in der Speicherleiste auf **OOM-Risiko: gering**, **OOM-Risiko: mittel** oder **OOM-Risiko: hoch** (OOM steht für „out of memory“, also Speichermangel) und fahren Sie für **Größte Einsparungen an der Spitze** mit dem Mauszeiger darüber.
  Bei mittlerem oder hohem Risiko senken Sie **Bildauflösung** von **original** auf `1/2`, begrenzen **Maximale Bildkante** (Standard `0`, ohne Grenze) oder reduzieren **Maximale Splats** und **Farbdetail (SH)**.

Klicken Sie auf **Training starten**.
Nach dem Training speichert Spirula Studio `<run>.ply` und `<run>.tar` automatisch in einem nach dem Lauf benannten Unterordner im **Ausgabeordner**, ohne eigenen Exportschritt.

## Das Ergebnis prüfen und schwache Geometrie verbessern

Drehen Sie während des Trainings die **3D-Ansicht**, mit **live** für laufende Aktualisierungen und **Kameras** für die Kamerapositionen (beide standardmäßig angehakt) sowie **Ansicht zurücksetzen** zum Neuzentrieren; bleibt die Ansicht nach dem Training leer, stellen Sie **Zentrum** auf `Median der Punktwolke` und drücken erneut **Ansicht zurücksetzen**.
Unter **Kennzahlen** zeigt das Diagramm standardmäßig **PSNR** (Rechtsklick für **SSIM**, **Verlust** oder **Verlust (log)**), und die Zusammenfassung darunter gibt immer Splat-Anzahl, PSNR, SSIM und Verlust aus.
Höhere PSNR- und SSIM-Werte bedeuten größere Nähe zu Ihren Fotos, doch selbst hohe Werte aus den Kamerapositionen können noch lose Schlieren („Schwebeteile“) verbergen, die abseits der Bahn sichtbar werden.

Wechseln Sie zu **Bilder**, um **Foto** und **Rendering** per **Einzelbilder** oder **Überblenden** zu vergleichen, mit angehakter **Fehlerkarte**, sodass **Detailfehler** Abweichungen hervorhebt.
Wenn Oberflächen hohl, verbogen oder verrauscht wirken:

- Erhöhen Sie **Unterdrückung von Schwebeteilen** (Standard `aus (off)`) auf `leicht (mild)` oder `mittel (moderate)`; nutzen Sie `stark (strong)` nur bei hartnäckigem Rauschen, da es feine Details weichzeichnen kann.
- Haken Sie in der Datensatzansicht **Tiefe und Normalen schätzen** für **Normalenkarten** (Oberflächenrichtung) und optional **Tiefenkarten** (Oberflächenabstand) mit **Geometriemodell** **MoGe-2 mittel** an (einmalig **Geometriemodell holen**), klicken Sie auf **Datensatz ergänzen** und trainieren Sie erneut mit angehakter Option **Normalenkarten des Datensatzes verwenden** (und optional **Tiefenkarten des Datensatzes verwenden**).
- Öffnen Sie in der Datensatzansicht **Rekonstruktion bearbeiten**, wenn einzelne Kameras von der Bahn abgewichen sind.

## Das Ergebnis in 3D sehen

Öffnen Sie **Ansicht** und achten Sie darauf, dass **3D aktivieren** angehakt ist, um die Szene oder jede über **Datei > Splat-Datei öffnen …** geladene `.ply`-Datei in Stereo-3D zu betrachten.
Spirula Studio sendet vollständige Side-by-Side-Augenbilder an den Desktop, sodass es auf 3D-Fernsehern und 3D-Projektoren, VR-Headsets, brillenlosen 3D-Displays, jedem Monitor mit Rot-Cyan-Brille und auf einem gewöhnlichen 2D-Monitor ohne jede Änderung funktioniert.
Ist die Option angehakt, erscheint unter **Ansicht** die **Renderbreite pro Auge** (Standard `1024` Pixel); über **Ansicht > Anzeigeeinstellungen** stellen Sie Format, Augenreihenfolge und Tiefengrenzen Ihres 3D-Bildschirms ein.

## Weiterführende Funktionen

- **360-Grad-Aufnahmen:** Wählen Sie auf beiden Ansichten unter **Voreinstellung** **360-Kamera (360-camera)** (im Trainer **360-Grad-Kamera (360-camera)**), unter **Entfalten zu (360-Video)** **Perspektivische Ansichten** oder **Äquirektanguläres Panorama** und maskieren Sie die aufnehmende Person aus.
- **Bewegte Objekte oder Drehteller maskieren:** Haken Sie **Bewegte oder unerwünschte Objekte entfernen** an (zusammen mit **Maskierte Bereiche auch vor der Rekonstruktion verbergen**), klicken Sie auf **Modell holen**, prüfen Sie das Ergebnis über **Maske ausprobieren …**, bessern Sie Fehler in **Masken korrigieren** (**Zeichenstift** und **Übertragen**) aus und wählen Sie unter **Maskenmodus** **Störendes ignorieren** oder **Hintergrund freistellen**.
- **Dichtere Startpunkte:** Haken Sie **Dichte Rekonstruktion aktivieren** an (zuerst **Modell für dichten Abgleich holen**) und wählen Sie dann unter **Startpunkte** **Dichte Punktwolke**.
- **Anhalten und fortsetzen:** Nutzen Sie **Pause** zum Prüfen oder **Anhalten** und dann **Anhalten und speichern**, um das Training später über **Datei > Training fortsetzen …** wieder aufzunehmen.

## Danksagung

- Aufnahme- und Trainingsmethode in eigenen Worten nach Andrey Lebrovs Video: [Train Gaussian Splats LIKE A BOSS](https://www.youtube.com/watch?v=QW8ec3qquHA).
- Die Schritte in Spirula Studio wurden gegen Olli Huttunens dreiteiliges Tutorial geprüft: [Teil 1](https://www.youtube.com/watch?v=VeHQKk8t67o), [Teil 2](https://www.youtube.com/watch?v=iUB1Fcrrpeg), [Teil 3](https://www.youtube.com/watch?v=YavvhW2p7cI).
- Spirula Studio stammt von Harry Chen (`harry7557558`) und steht unter der GNU General Public License v3.0 (GPL-3.0).
