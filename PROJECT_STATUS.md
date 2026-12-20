# Projektstatus den 20 december 2026

**Utvecklingsbygge för iPhone.** Koden finns på GitHub. Appen är ännu inte installerad på en fysisk telefon eller distribuerad via Apple.

## Genomfört

| Område | Verifiering |
|---|---|
| Senaste appkoden | [Xcode 26.6 på GitHub](https://github.com/ludwigberglund-coder/RiffLoop/actions/runs/50650530839) byggde version `bae3fe7`. Samtliga fyra tester passerade på både iPhone 17e och iPhone 17 Pro Max med iOS 26.4.1 i simulatorn. Sex skärmbilder granskades. |
| Tidigare version | [Xcode 16.4 på GitHub](https://github.com/ludwigberglund-coder/RiffLoop/actions/runs/50643206593) byggde version `2ac9fb4`. Tre enhetstester och ett gränssnittstest godkändes på både iPhone SE (3:e generationen) och iPhone 16 Pro Max i simulator. Sex skärmbilder granskades. |
| Timing | På Mac gav 1 000 varv med åtta stereospår noll felplacerade impulser. För 20 000 block om 128 ramar mätte den avslutande körningen median 2,291 µs, p99 3,042 µs och max 16,125 µs för kärnan. |
| Direkt ljudväg | I offlineprov med AVAudioEngine lästes exakt 4 096 källramar för 4 096 utgående ramar. Testet växlade även mellan neutral hastighet och 75 % med +200 cent. |
| Stabilitet | 4 096 byten av Swift-buffertar och 40 000 samtidiga ändringar av mixen testades. Separata stresstester med ASan/UBSan och TSan passerade. |
| Projekt och export | 32 kontroller på Mac godkändes. De omfattar återställning, utrymmesfel, tempo, tonart, brus, WAV, M4A, separata spår och arkiv. [Mätningar](STORAGE.md) |
| Sammanhängande flöde | En testadapter matade den riktiga ljudkärnan med impulser. Inspelning, omedelbar upprepning, pålägg, avbrott, ångra/gör om, redigering, öppning, export, återimport och bibliotek passerade. |

## Återstår för fysisk acceptans

Xcode saknades lokalt vid utvecklingen. Swift och Apples kommandoradsverktyg användes på Mac, medan iOS-byggen och simulatorer kördes i GitHub Actions. Ingen ansluten iPhone kunde identifieras. Kör [testplanen](TESTING.md) på telefonen.

- Verifiera mikrofonbehörighet, verklig gitarrinspelning, brus, medhörning, hörbara skarvar och synk efter en längre session.
- Mät rundreselatens mot målet under 15 ms, minne, batteri och faktisk bildfrekvens mot målet 60 bilder/s. Macens blocktider är inget mått på telefonens fördröjning.
- Prova samtal, AirPods, externa ljudkort, filväljare, delning, flygplansläge, manuell återställning och låg lagringskapacitet.
- Testa alla reglage på svenska och engelska samt VoiceOver och större text. De automatiska gränssnittstesterna täcker att öppna och stänga pedalläget och rotera telefonen.

## Medvetna begränsningar

Projektet har fasta gränser på åtta spår, 256 MiB unikt inspelat ljud och 90 sekunder per tagning. Ledigt utrymme kan sänka gränsen. Inspelning och medhörning kräver 100 % hastighet och oförändrad tonhöjd. Aktivering eller urkoppling av tempoeffekten kan ge ett kort avbrott. Öppna tagningar kan gå förlorade vid tvångsavslut. Spara viktiga projektarkiv separat innan du ändrar signering eller tar bort appen.
