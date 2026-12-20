# Riff Loop

En svensk- och engelskspråkig loop-pedal för iPhone. Spela in första varvet utan att välja tempo, taktart eller längd. Lägg på fler tagningar mot samma ljudklocka och spara projektet på telefonen. Appen innehåller inga nätverksanrop, annonser eller externa paket.

**[Installera på iPhone](INSTALLATION.md)** · [Publicering och kostnader](PUBLICERING.md) · [Så spelar du](DESIGN.md) · [Testresultat och kvarstående kontroller](PROJECT_STATUS.md)

<img src="Docs/Simulator/Studio.png" alt="Studio på iPhone 17 Pro Max i simulator" width="216"> <img src="Docs/Simulator/Pedal.png" alt="Pedal Mode i liggande läge i simulator" width="470">

## Din första loop

1. Anslut hörlurar och tryck på den röda pedalen. Tillåt mikrofonen första gången.
2. Spela ditt riff. Tryck på fyrkanten där du vill att loopen ska gå runt.
3. Tryck på det gröna pluset och spela nästa lager. Tryck igen eller välj antal varv i **Auto** före inspelningen. Ångrapilen tar tillbaka ett misstag.
4. Öppna **Mixer** för volym och panorering. Tryck på en ljudvåg för att trimma, förskjuta eller tona. Tryck på BPM-fältet för tempo, tonart och metronom.
5. Exportera via delningssymbolen. Välj **Projektarkiv** för att kunna fortsätta redigera efter en återställning.

## Praktiska gränser

- iOS 17 eller senare. Xcode 16 eller senare. Egen installation med gratis Apple-konto kräver förnyelse var sjunde dag.
- Åtta spår, högst 90 sekunder per tagning, 16 varv i automatiskt läge och 256 MiB unikt inspelat ljud per projekt. Faktisk kapacitet beror också på ledigt utrymme och minne.
- Uppspelning och export stöder 25–200 % hastighet och ±12 halvtoner med centjustering. Återgå till 100 % och noll tonförskjutning före inspelning. Inspelningen använder då den direkta ljudvägen.
- Den senaste avslutade tagningen sparas automatiskt. En pågående tagning kan gå förlorad om appen tvångsavslutas. Exportera viktiga projekt till Filer.

## För utvecklare

Öppna `RiffLoop.xcodeproj` med schemat **RiffLoop**. Ingen paketinstallation krävs. [Arkitektur](ARCHITECTURE.md) · [Ljudmotor](AUDIO_ENGINE.md) · [Filformat och analys](STORAGE.md) · [Tester](TESTING.md) · [Överlämning](HANDOVER.md) · [Plan](ROADMAP.md) · [Ändringar](CHANGELOG.md)
