# Arkitektur

`RiffLoopApp` äger en enda `StudioModel` på huvudaktören. SwiftUI-vyerna binder sina reglage till värdetyperna i `Models/Project.swift`. Projektet har egen samplingsfrekvens. Maskinvarans aktiva frekvens läses separat. Det går att öppna projekt utan mikrofontillstånd.

## Från pedal till ljud

1. Inspelningskommandot kontrollerar behörighet, kvarvarande projektbudget, ledigt lagringsutrymme och neutral tonhöjd och hastighet.
2. `StudioAudio` avgränsar styrningen av `LoopAudio`. Den anropar `LoopRenderer` som förvaltar buffertar och skickar kommandon över C-gränssnittet till `RiffKernel.cpp`.
3. Ljudkärnan spelar upp den färdiga tagningen redan innan gränssnittet har hunnit läsa den. En timer läser av position, mätvärden och slutförda tagningar upp till 60 gånger per sekund. Ljudet fortsätter oberoende av timern.
4. En tagning blir ett oföränderligt `Clip` och ett `Track` med källreferens, period, startplacering, trimning och mix. Den första tagningen anger masterlängd. Senare tagningar kan starta mitt i ett varv. Ursprunglig placering sparas separat för återställning.
5. `SessionHistory` håller upp till 60 projektversioner under sessionen. Snabba reglageändringar samlas i ett steg. Originalklipp delas tills referenserna försvinner. Äldre historik kan släppas för att begränsa minnet.
6. `LibraryActions` serialiserar läsning, sparande och export på en separat kö. Ett generationsnummer hindrar att ett äldre svar markerar nyare ändringar som sparade. Analys av första inspelningen görs i bakgrunden och kontrollerar klippidentiteten före uppdatering.

## Plattform och beroenden

SwiftUI, AVFoundation, AVFAudio, Accelerate, CryptoKit, UniformTypeIdentifiers och UIKit ingår i Apples SDK. C++17 använder standardbiblioteket. Inga externa musikbibliotek, inspelningar, analysmodeller eller licensnycklar ingår. Xcodes synkroniserade grupper tar med nya filer under appens och testmålens kataloger. Fristående tester ligger i `Tests/` utanför appen.

En MIDI-kontroll kan anropa samma transportkommandon som pedalen. Import av användarens eget ljud kan skapa nya klipp i projektets format. För effekter behöver live- och exportväg dela parametrar och kompensation. Behåll källfilerna oförändrade.
