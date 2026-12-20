# Riff Loop på iPhone

## Studio

Projektet öppnas direkt i studion. Mappen leder till lokala projekt. Projektnamn och sparstatus visas i överkanten tillsammans med export och inställningar.

Tryck på värdena för BPM, tonart, hastighet eller taktart för att öppna tempoverktygen. Frågetecken markerar osäkra uppskattningar. Strecket betyder att tonarten saknas. Metronomsymbolen slår av och på klicket. Metronomen har även egna inställningar i kugghjulsmenyn.

| Pedal | Betydelse | Nästa tryck |
| --- | --- | --- |
| Röd cirkel | Redo | Starta första tagningen |
| Orange siffra eller punkter | Inräkning eller väntan | Avbryt |
| Röd fyrkant | Första tagningen pågår | Avsluta tagningen och börja loopa |
| Grönt plus | Uppspelning | Lägg till ett spår |
| Gröna pilar | Uppspelning med valt spår | Spela in en ny tagning på valt spår |
| Orange fyrkant | Pålägg pågår | Avsluta pålägget |
| Turkos triangel | Paus eller stopp | Spela upp |

Välj inspelningssymbolen vid spårnamnet för att ersätta det spåret vid nästa inspelning. Spårets ram blir röd och dess namn visas ovanför spåren. Tryck igen för att avmarkera. Menyn **Auto** väljer antalet varv för kommande pålägg. Där finns även **Nytt lager** för att avmarkera ett spår samt **Gör om**.

## Redigera och mixa

- Vågen i studion visar aktuell del av ett flervarvsspår. Alla spår delar samma markör. På spår som sträcker sig över flera varv visas aktuellt varv och totalt antal varv.
- Tryck på ett namn eller en våg för att öppna originalinspelningen. Zooma och rulla i sidled. De färgade kanterna visar start och slut. Reglagen kan finjusteras med ett sampelsteg i taget. **Anpassa till markering** ändrar längden i hela projektet.
- M tystar och S solospelar ett spår. Flera spår kan solospelas samtidigt. Tryck på panoreringsvärdet i mixern för att återställa det till mitten.
- Vid inspelning låses redigering och projektbyte. Metronom, stopp och pedal är fortfarande åtkomliga.

## Visuella beslut

Bakgrunden är nära svart. Turkos visar aktiva verktyg. Åtta spårfärger definieras i `StudioTheme.swift`. Spårnamn, symboler och status förmedlar information även när färger är svåra att skilja åt. Mätarna sträcker sig från −60 till 0 dBFS. Vågornas höjd använder kvadratroten av uppmätta toppvärden för att även svaga anslag ska synas. Visningen ändrar aldrig ljudnivåerna.

I liggande läge ligger transporten bredvid spåren. Pedal Mode förstorar knappar och status, med separat stopp, ångra och växling av skärmlås. Solsymbolen ändrar samma inställning som **Håll skärmen aktiv**. SwiftUI läser motorns position för ringen och markören. Gränssnittet styr aldrig loopens klocka.

## Kontroll före leverans till telefon

Statiska SwiftUI-vyer har granskats med ImageRenderer på Mac för den tomma studion och Pedal Mode i stående och liggande format. En separat provvy med konstruerade toppvärden användes för att granska spåren eftersom rullvyn inte återgavs i ImageRenderer. Dessa kontroller täcker inte interaktion eller faktisk iOS-layout.

Verifiera särskilt på iPhone med stor text, VoiceOver och minskad rörelse. Kontrollera åtkomst till alla knappar med åtta spår, med långt projektnamn och när tangentbordet är öppet. Testa också att delningsbladet visas först när exportmenyn stängts.

## Granskade simulatorbilder

I GitHub Actions öppnades studion och Pedal Mode, telefonen roterades och pedalläget stängdes i ett gränssnittstest. [Studion](Docs/Simulator/Studio.png) och [liggande Pedal Mode](Docs/Simulator/Pedal.png) är skärmbilder från iPhone 17 Pro Max med iOS 26.4.1 i simulatorn. De visar ett tomt projekt. Den inspelade studion med flera spår behöver även bedömas under spel på telefonen.
