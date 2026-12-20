# Projekt, analys och export

## Vad sparas?

Varje projekt har en egen mapp under `Application Support/RiffLoop/Projects/<UUID>/`. Filerna lämnar appen först när användaren väljer att dela dem eller när iOS säkerhetskopierar appdata enligt enhetens inställningar.

- `project.json` innehåller aktuell projektmodell, samplingsfrekvens, spårordning, redigeringar, mixer, metronom, analys, vågformer, klipplängder och kontrollsummor.
- `previous.json` innehåller föregående sparade tillstånd.
- `<UUID>.f32` är oföränderlig PCM i projektets samplingsfrekvens. Varje ram är åtta byte, först vänster och sedan höger kanal som little-endian Float32. En duplicerad kanal delar källfil med originalet i samma projekt.

`StudioModel` köar filoperationerna seriellt utanför ljudtråden. En avslutad tagning sparas direkt. Täta reglageändringar får en gemensam skrivning efter 350 ms. `ProjectStore` skriver nya klipp atomiskt före manifesten och byter sist ut aktuell JSON atomiskt. Endast ljud som saknas i båda generationerna rensas vid en lyckad sparning.

Biblioteket läser projektinformation utan att ladda ljudet. Vid öppning verifieras varje klipp mot längd och SHA-256. Om en fil är trasig eller saknas försöker appen läsa den föregående kompletta generationen. En temporär åtkomstspärr ska inte orsaka återställning.

**Begränsningar.** Den föregående generationen ligger i samma appmapp och försvinner också om appen raderas. En pågående inspelning finns i minnet fram till att den avslutas. Ett tvångsavslut kan förlora den och ändringar som fortfarande köar för skrivning. Skapa ett arkiv i Filer för varje viktigt projekt före ominstallation.

## Flytta eller säkerhetskopiera ett projekt

Välj projektarkiv i exportmenyn och spara filen utanför appens lagring. Importera den via projektbiblioteket. Import skapar ett nytt projekt med ny identitet och ändringstid. Ljud, mixer, redigeringar och projektinställningar följer med. Enhetens mikrofoninställningar, språk och tillfällig ångrahistorik ligger utanför arkivet.

Formatet `.riffloop` version 1 har åtta ASCII-byte `RIFFLOOP`, JSON-längd som little-endian UInt32, 32 byte SHA-256 för JSON, manifestets UTF-8-byte och därefter klippen sorterade efter UUID-sträng. Manifestet innehåller kontrollsumman för varje klipp. Import kontrollerar filstorlek, formatversion, ID-referenser, spårgränser, talområden, ändliga sampel och alla kontrollsummor före sparning. Formatet använder inga sökvägar från indata. Kontrollsummorna upptäcker skador men bevisar inte vem som skapade filen. Arkivet är okrypterat.

Gränserna är åtta spår, högst 16 mastervarv per spår, 1 MiB manifest och 256 MiB unikt PCM-ljud per projekt. Minnesbehovet kan bli större under uppspelning, redigering och export eftersom renderaren äger stabila kopior av ljudbuffertarna.

## Ljudexport

Mixen använder samma C++-renderare som uppspelningen med metronom och medhörning avstängda. Exportlängden är minsta gemensamma multipel av spårens antal varv gånger masterlängden, omräknad till aktuell hastighet. Exempelvis ger två och tre varv sex gemensamma varv. Export över 15 minuter eller beräknad sammanlagd PCM-storlek från 2 GiB avvisas.

| Val | Innehåll |
| --- | --- |
| WAV | Stereo, 24-bitars PCM med mastervolym, limiter enligt inställning, mute och solo |
| M4A | Samma mix i AAC med önskad bithastighet 256 kbit/s. Kodaren kan lägga till utfyllnad. |
| Separata spår | En synkroniserad WAV per kanal, inklusive tystade spår. Volym, panorering, redigeringar, tempo och tonhöjd behålls. Mastervolym, limiter, mute och solo förbikopplas. |

Sänk kanalnivån före separat export vid klippning. Använd projektarkiv för oförändrade Float32-original.

Vid ändrad hastighet eller tonhöjd arbetar `AVAudioUnitTimePitch` i offlineläge. Ett separat renderingspass med fem testimpulser skattar tidsförskjutningen som median av topparnas avvikelser. Samma korrigering används för alla exporterade spår. Renderaren börjar en fjärdedels sekund före loopstarten med ljudet från föregående varv för att fylla effektens analysfönster. Förloppet före loopstarten kastas bort. Transienter kan ändå förskjutas eller smetas ut, särskilt vid kraftig ändring. Denna mätning beskriver export, inte telefonens inspelningslatens.

## Analys

Vågformen visar högsta absoluta sampel i upp till 2 048 intervall över båda kanalerna. BPM skattas med autokorrelation av energiökningar under de första 60 sekunderna. Tonartsanalysen använder upp till 64 Hann-fönstrade FFT-analyser, spektraltoppar och jämförelser av tonklassfördelningen med Krumhansl–Kesslers dur- och mollprofiler. Analysen körs lokalt med Accelerate. Varken nätverk eller tränad modell behövs.

Tystnad, stationärt brus, enstaka toner, svaga anslag, fasutsläckning mellan kanaler och tonartsbyten kan ge osäkra svar. Dubbel eller halv puls är också möjlig. Kontrollera uppskattningen mot örat och justera värdena i studion.

## Verifiering

Kör `Tests/Storage/run.sh` på en Mac med Swift, Clang och åtkomst till systemets ljudkodare. Testerna använder temporära syntetiska signaler och öppnar ingen mikrofon. Den lokala körningen gav 32 godkända kontroller. Bland dem ingick identiska Float32-sampel efter omladdning, trasiga manifest och klipp, skadat och avkortat arkiv, simulerad platsbrist, osäkerhet vid brus, 120 BPM från impulser, isolerade dur- och mollklanger, WAV, separata spår och avkodning av M4A.

| Hastighet | Halvtoner | Uppmätt frekvens för 440 Hz | Antal ramar vid 48 kHz från två sekunder |
| --- | --- | --- | --- |
| 25 % | 0 | 440 Hz | 384 000 |
| 50 % | 0 | 440 Hz | 192 000 |
| 100 % | +12 | 880 Hz | 96 000 |
| 200 % | −12 | 220 Hz | 48 000 |

I ett separat test av 20 impulstoppar vid fem inställningar var största absoluta avvikelsen 315 ramar, cirka 6,56 ms vid 48 kHz. Resultaten gäller lokal macOS-export. Kontrollera ljudkvalitet, minnestryck, delningsblad, import från Filer och avbrott på fysisk iPhone.
