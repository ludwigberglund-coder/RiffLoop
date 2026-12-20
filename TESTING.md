# Testa Riff Loop

## Automatiskt på Mac

Kör från projektroten. De fristående testerna skapar temporära signaler och använder ingen mikrofon.

```sh
Tests/Audio/run.sh --graph
Tests/Audio/stress.sh
SANITIZER=thread Tests/Audio/stress.sh
Tests/Storage/run.sh
Tests/Integration/run.sh
```

- **Ljud** mäter varvpositioner, inspelningsstart, tagning över flera varv, upplåsning efter avbrott, kvantisering, metronom, övertoning, trim, panorering, mute, solo, limiter och blocktider. Kör utan `--graph` när systemets ljudenheter för offlinebearbetning inte är tillgängliga.
- **Stresstest** kör inmatning, mixuppdatering och rendering samtidigt. Första körningen använder AddressSanitizer och UndefinedBehaviorSanitizer. Separat körning med ThreadSanitizer letar efter datakapplöpningar.
- **Lagring** verifierar Float32, ändrade och skadade projekt, arkiv, otillräckligt utrymme, tempo och tonart samt WAV, AAC och separata spår. Apples systemkodare behöver vara åtkomlig.
- **Integration** skickar impulser via en testadapter till den riktiga ljudkärnan. Den kör StudioModel, avbruten ersättningsinspelning, redigering, historik, projektbyte, arkiv och bibliotek. Enhetsbytet är simulerat.

## iOS med Xcode

Öppna projektet, välj schemat **RiffLoop**, välj en iPhone-simulator och tryck **⌘U**. Testmålen kör bland annat behörighets- och utrymmesregler, projektsparande, 1 000 varv, ångra/gör om samt öppning, rotation och stängning av Pedal Mode. Se skärmbilder i testresultatet. GitHub Actions väljer en kompakt och en stor iPhone. Körningen lagrar skärmbilder från tomma simulatorer och byggloggar i två dagar. Dokumentationsändringar utan kod startar inget nytt bygge.

## Kontroll på fysisk iPhone

Använd ett nytt testprojekt. Spara inga ljudfiler eller enhetsidentifierare i Git. Notera iOS-version, telefonmodell, ljudväg, aktiv frekvens och buffertstorlek.

1. Neka mikrofonåtkomst. Kontrollera feltext, öppna därefter **Inställningar → Integritet och säkerhet → Mikrofon** och ge appen tillgång. Återgå till appen.
2. Använd trådade hörlurar. Spela in ett kort riff med två tryck. Lyssna minst 30 varv efter knäppar, tystnad och felaktig nivå. Kontrollera att skarvreglaget kan justera övergången.
3. Spela in ett lager mitt i varvet. Prova kvantisering, nedräkning, två och fyra varv, ersätt ett spår och ångra. Kontrollera panorering, solo, mute, nivåvarning och limiter.
4. Kontrollera att alla åtta lager fungerar under 30 minuter. Mät CPU, minne och energi i Instruments och bildfrekvens med Animation Hitches. Målen är 60 bilder/s vid aktiv uppspelning och inga ljudbortfall.
5. Mät verklig rundresa separat med lämpligt ljudkort och elektrisk loopback vid säker nivå. Skicka en kort testimpuls, jämför in- och utgående anslag i sampel och multiplicera skillnaden med 1 000 / samplingsfrekvensen för millisekunder. Upprepa minst 20 gånger per buffert. Målet under 15 ms gäller kompatibel hårdvara. Kontrollera också avvikelsen för ett kompenserat pålägg.
6. Växla till Bluetooth, koppla ur hörlurar, anslut extern ingång, lås skärmen och ta emot ett samtal under inspelning. Kontrollera avslutad deltagning, inaktiv medhörning, varning och återstart. Testa även flygplansläge.
7. Prova 25 %, 75 %, 150 %, 200 % och ±12 halvtoner med centjustering. Lyssna på gitarranslag och utdragna toner. Kontrollera synk mellan spår och jämför exporterad WAV med uppspelning.
8. Testa svenska och engelska, dynamisk textstorlek och VoiceOver. Kontrollera stående och liggande läge, inställningar, projektbyte och att inga knappar hamnar utanför skärmen.
9. Spara, avsluta appen och öppna igen. Exportera WAV, M4A, separata spår och ett arkiv till Filer. Importera kopian och jämför klipp, inställningar och nivåer. Kontrollera att metronomen saknas i mixen när den inte läckt in via mikrofonen.
