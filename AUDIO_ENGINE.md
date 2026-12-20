# Ljudmotorn i Riff Loop

## Signalväg

```text
AVAudioSession → inputNode → AVAudioSinkNode → ringbuffert
                                                     ↓
originalklipp → spårmix + inspelning + klick + medhörning
                         ↓
              master och valbar limiter
                         ↓
                AVAudioSourceNode
                         ↓
        (AVAudioUnitTimePitch när aktiv)
                         ↓
             mainMixerNode → utgång
```

- `Recording/AudioRoute.swift` begär mätläge, önskad frekvens och bufferttid. iOS förhandlar det faktiska formatet. Utan mikrofonbehörighet kan appen öppna en uppspelningssession.
- `AudioEngine/LoopAudio.swift` styr AVAudioEngine, bevakar avbrott och enhetsbyten och förmedlar tagningar till projektet. Medhörning är avstängd från början och spärrad för telefonens högtalare och hörsnäcka. Använd helst trådbundna hörlurar även när medhörning är avstängd så att mikrofonen inte fångar den gamla loopen.
- `LoopEngine/LoopRenderer.swift` äger stabila PCM-buffertar och skickar kommandon från en enda styrtråd. Offlineexport använder en separat instans av samma renderare.
- `LoopEngine/RiffKernel.cpp` arbetar med två kanaler i 32-bitars flyttal. Monoinspelning läggs i båda kanalerna. Vid annan ingångsfrekvens än projektets används linjär interpolering med bibehållen fas mellan block. Matchande frekvens är att föredra för kvalitet och latens.

## Gemensam klocka

En frame omfattar samtidigt vänster och höger kanal. Renderingsanropet flyttar en heltalsräknare per frame. UI läser positionen och sätter aldrig ljudets takt. Knappkommandon tillämpas vid nästa renderingsblock. Första tagningen bestämmer antal frames i masterloopen. Exakta gränser inne i ett block används vid automatisk avslutning, nedräkning och kvantisering. Den färdiga tagningen spelas direkt ur inspelningsbufferten tills projektets nya mix tagit över.

Varje spår har perioden `loopFrames × cycles`. Källpositionen är `start + positiv_modulo(cursor − offset, period)`. Spår som slutar före periodens slut följs av tystnad. En kort övertoning blandar motstående punkter nära skarven utan att förkorta perioden. Vid luckor tonas mot tystnad. Reglaget påverkar uppspelningen och exporten. Originalet ligger kvar i kronologisk ordning. Volym, panorering, solo, mute, trim, förskjutning och toningar beräknas vid läsning.

Nya lager kan börja vid aktuell position eller kvantiseras till nästa mastergräns. I automatiskt läge ryms upp till 16 varv inom tids- och minnesbudgeten. Ett avkortat sista varv bevaras med sin ursprungliga längd. Vid avbrott stoppas grafen och uppsamlade frames överlämnas till projektet. En avbruten nedräkning skapar inget spår. Ett hårt processavslut under pågående inspelning kan förlora den ännu osparade tagningen.

## Metronom och hastighet

Metronomen använder samma sampleklocka som spåren och en kort brustransient. Ett slag tar `samplingsfrekvens × 60 / (BPM × nämnare / 4)` frames. Slagnummer räknas från den absoluta positionen så avrundningsfel från föregående slag inte summeras. Nedräkning hörs även med avstängd metronom.

Om första loopen stängs mellan två slag fortsätter klicken i vald takt över skarven. En fri loop om 5 003 frames vid 8 kHz och 120 BPM gav i testet slag vid 0, 4 000, 8 000, 12 000 och 16 000 frames. Därför kan ettans läge förflyttas i en loop som inte omfattar ett helt antal takter. Stopp och ny uppspelning förankrar första slaget på nytt. För fast etta, anpassa looplängden till hela takter. Kvantisering av lager följer masterloopen.

Vid 100 % och noll tonförskjutning är källan kopplad direkt till mixern. I ett manuellt Mac-test drog en förbikopplad AVAudioUnitTimePitch 8 064 källframes för 4 096 utgående frames. Direktkopplingen drog exakt 4 096. Vid ändrad hastighet eller tonhöjd bearbetas hela mixen med en gemensam enhet. Reglage uppdaterar en aktiv effekt direkt. När effekten kopplas in eller ur startas ljudgrafen om, vilket kan ge ett kort avbrott. Inspelning och medhörning kräver neutrala värden. Export utelämnar klick och medhörning.

## Realtid och gränser

- En producent och en konsument per kö. Ingången har 32 768 stereoframes i ringbuffert. Över- och underflöden räknas i `AudioSnapshot.dropouts`. Saknad input fylls med tystnad. Vid inspelningsstart släpps eventuell gammal kö från långsam uppspelning.
- 128 fasta kommandoplatser och tre statusbuffertar. Publicering sker med atomiska index. Tidigare PCM frigörs först när renderaren bekräftat senare mixrevision eller frisläppt tagning. Fil-I/O, allokering av tagningar, kopiering till projektet och analys ligger utanför ljudtråden.
- Åtta spår, högst 90 sekunder per tagning och 256 MiB aktiva original per projekt. Faktisk processförbrukning kan vara högre eftersom renderaren håller stabila kopior och historiken kan behålla tidigare original.
- Automatisk kompensation för lager utgår från iOS rapporterade ingångslatens, utgångslatens och en I/O-buffert. Manuell justering adderas. Positiv justering flyttar inspelningen tidigare. Detta är en uppskattning. Mät verklig rundresa separat för varje enhet, särskilt vid Bluetooth.
- Limiterfunktionen har en mjuk övergång från amplitud 0,85 mot 1. Nivåmätningen sker före begränsning och håller överstyrningsindikeringen cirka 250 ms.

## Test på Mac

Kör från projektroten med Apple Command Line Tools.

```sh
Tests/Audio/run.sh
Tests/Audio/run.sh --graph
Tests/Audio/stress.sh
SANITIZER=thread Tests/Audio/stress.sh
```

Flaggan `--graph` kräver åtkomst till Apples Audio Units. Den kör ett offlineprov utan mikrofon eller högtalaruppspelning. Testerna använder syntetiska impulser och brus. Följande resultat uppmättes lokalt med Apple Swift 6.3.3 på arm64.

| Prov | Resultat |
|---|---|
| 1 000 varv om 1 031 frames med 8 stereospår, olika perioder och varierande blockstorlek | 0 felplacerade impulser |
| 20 000 block om 128 frames, 8 spår, mikrofonkö, metronom, 3 ms övertoning, limiter | Median 2,541 µs, p99 3,500 µs, max 9,125 µs i en optimerad körning |
| Direkt graf med 257 frames mellan impulser, 4 096 utgående frames | 16 korrekt placerade impulser och exakt källposition |
| Direkt graf → 75 % och +200 cent → direkt graf | Växling och återställd blockstorlek verifierade offline |
| 4 096 byten av Swift-buffertar samt 40 000 samtidiga mixrevisioner i C++ | Godkända. C++-provet kördes med AddressSanitizer och UndefinedBehaviorSanitizer samt separat med ThreadSanitizer |

Blocktiderna gäller den isolerade kärnan på Mac. Fysisk iPhone behövs för att bedöma latensmålet under 15 ms, hörbara skarvar, laddning av mikrofonbuffertar, drift vid frekvensbyte, externa ljudkort, Bluetooth, telefonsamtal, strömförbrukning och stabilitet under långvarig belastning.
