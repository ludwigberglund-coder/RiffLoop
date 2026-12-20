# Överlämning

Arbeta från `main` i RiffLoop. Läs [status](PROJECT_STATUS.md), [arkitektur](ARCHITECTURE.md), [ljudmotor](AUDIO_ENGINE.md) och [lagring](STORAGE.md) först. Schemat heter **RiffLoop**. Projektets tre mål använder synkroniserade grupper. Ingen projektgenerator behövs.

## Nästa arbetspass

1. Kontrollera `git status -sb` och den senaste körningen under [Actions](https://github.com/ludwigberglund-coder/RiffLoop/actions/workflows/ios.yml). Dokumentationsändringar kan sakna egen körning.
2. Följ [installationsguiden](INSTALLATION.md) och välj eget team i Xcode. Signeringsuppgifter och utrustningens identifierare ska stanna lokalt. Byt inte app-ID i en befintlig installation utan ett sparat projektarkiv.
3. Kör [testplanen](TESTING.md). Börja med tvåtrycksloopen via inbyggd mikrofon och trådade hörlurar. Dokumentera mätvärden och eventuella ljudbortfall utan användarens ljud.
4. Vid fördröjning, mät först hela signalvägen. Jämför iOS rapporterade latens med en elektrisk loopback. Kontrollera FIFO-tryck vid annan ingångsfrekvens. Profilera när ett långt pålägg avslutas, då en kopia av klippet och vågformen tas fram på styrtråden.
5. Prova snabba projektbyten, bakgrund, mikrofonbehörighet, telefonsamtal, AirPods, byte av ljudkort, nästan full enhet och upprepade arkivimporter.
6. Före extern beta, gå igenom [publiceringsguiden](PUBLICERING.md) med ägaren. Inget medlemskap har köpts och ingen app har skickats till Apple.

## Håll fast vid dessa egenskaper

All ljudtiming ligger i kärnan. En pausad huvudtråd får aldrig stoppa loopens återstart. Testa både direkt och transformerad väg vid ändringar. Ändra inte originalens PCM för trimning, fades eller förskjutning. Vid ändring av filformatet behöver befintliga projekt och arkiv en läsbar migrationsväg. Använd syntetiska testdata i versionshanteringen.
