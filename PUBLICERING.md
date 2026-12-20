# Publicera Riff Loop

Kontrollerat mot Apples information den 20 december 2026.

**Rekommendation för egen användning** är att installera direkt från Xcode med gratis Apple-konto och först prova ljudet på din iPhone. Använd [installationsguiden](INSTALLATION.md). Vänta med medlemsavgiften tills det finns behov av enklare distribution. GitHub lagrar källkoden och kör tester. En push till GitHub installerar inget på din telefon.

## Välj efter vem som ska spela

| Mål | Väg | Din kostnad | Viktigaste begränsning |
|---|---|---|---|
| Bara din iPhone | Xcode med Personal Team | 0 kr | Ny utvecklingsprofil efter sju dagar. Bygg och installera igen med samma team och identifierare. [Apple](https://developer.apple.com/help/account/basics/about-your-developer-account/) |
| Bjud in gitarrister för att testa | TestFlight | Ingår i utvecklarprogrammet | Varje bygge kan testas i högst 90 dagar. Upp till 10 000 externa testare. Första externa bygget granskas. [TestFlight](https://developer.apple.com/help/app-store-connect/test-a-beta-version/testflight-overview/) |
| Vem som helst ska kunna ladda ner appen | App Store | Samma årsavgift | Apple granskar appen. Du kan sätta priset till gratis. [App Review](https://developer.apple.com/help/app-store-connect/manage-submissions-to-app-review/submit-an-app/) |
| Begränsad publik med en direktlänk | Olistad app i App Store | Samma årsavgift | Apple måste acceptera ändamålet. Alla med länken kan nå appen. Olämpligt som privat spärr eller beta. [Unlisted App Distribution](https://developer.apple.com/support/unlisted-app-distribution/) |

Apple anger 99 USD per medlemsår med regional prissättning. Svenska App Store visar **995 kr** för Apple Developer Program, motsvarande cirka 83 kr per månad utslaget över året. Kontrollera priset vid registrering. Registrering i Apple Developer-appen förnyas automatiskt tills den sägs upp. [Apple Sverige](https://apps.apple.com/se/app/apple-developer/id640199958) och [medlemsvillkor](https://developer.apple.com/help/account/membership/program-enrollment/).

Årsavgiften betalas en gång för medlemskapet och täcker både TestFlight och App Store. Riff Loop behöver ingen driftserver. Om medlemskapet upphör försvinner möjligheten till nya nedladdningar och uppdateringar, medan redan installerade App Store-versioner enligt Apple fortsätter att fungera. Gratisprofilens sju dagar och TestFlights tidsgräns gäller sina respektive installationssätt. [Apple om förnyelse](https://developer.apple.com/help/account/membership/renewal)

## Så går en framtida lansering till

1. Kontrollera mikrofon, hörlurar, avbrott, långa sessioner, export och återställning på riktig telefon enligt [testplanen](TESTING.md). Exportera privata projekt som arkiv innan du byter signering. Ett annat team eller app-ID kan ge en separat installation.
2. Välj registreringsform innan du betalar. Som privatperson visas ditt juridiska namn som säljare. För EU-distribution ska du ange om du agerar som näringsidkare. För näringsidkare kan adress, telefon och e-post bli offentliga på produktsidan. [Registrering](https://developer.apple.com/help/account/membership/program-enrollment/) och [EU-uppgifter](https://developer.apple.com/help/app-store-connect/manage-compliance-information/manage-european-union-digital-services-act-trader-requirements/)
3. Välj det betalda teamet under **Signing & Capabilities**. Registrera ett unikt **Bundle Identifier**. I **App Store Connect → Apps → + → New App** väljer du iOS, namn, primärt språk, motsvarande Bundle ID och en egen SKU. Appnamnets tillgänglighet avgörs vid registrering.
4. Använd Xcode 26 eller nyare med minst iOS 26 SDK enligt nuvarande uppladdningskrav. Appens lägsta iOS-version kan fortfarande vara 17. Välj ett iOS-enhetsmål och **Product → Archive**. I **Window → Organizer → Archives** väljer du **Distribute App** och alternativet för **TestFlight & App Store** eller **App Store Connect** beroende på Xcode-version. Ladda upp och vänta på behandling. Öka byggnumret vid nästa uppladdning. [SDK-krav](https://developer.apple.com/support/upcoming-requirements/) och [Xcode-distribution](https://developer.apple.com/documentation/xcode/distributing-your-app-for-beta-testing-and-releases/)
5. Välj bygget under **TestFlight** i App Store Connect. Fyll i betainformation och exportfrågor, skapa en extern grupp och skicka till betagranskning. Bjud sedan in testare. TestFlight är frivilligt och ingår i samma medlemskap.
6. För App Store behövs bland annat namn, beskrivning, kategori, skärmbilder, supportadress på webben, åldersklassning, en offentlig integritetspolicy och korrekta uppgifter om databehandling. Kontrollera [integritetsutkastet](PRIVACY.md) mot den faktiska versionen. Ingen betald backend behövs för en statisk informationssida. [Apples integritetskrav](https://developer.apple.com/help/app-store-connect/manage-app-information/manage-app-privacy/)
7. Välj gratis pris om appen ska vara kostnadsfri, välj länder och byggversion och välj manuell lansering om du vill bestämma datumet efter godkännande. Välj **Add for Review** och skicka sedan in granskningsärendet. Enbart uppladdning från Xcode publicerar inte appen. [App Store Connect](https://developer.apple.com/help/app-store-connect/manage-submissions-to-app-review/submit-an-app)

## Andra vägar

AltStore Classic kan försöka förnya sidoladdade appar i bakgrunden. Även där gäller en sjudagarsperiod och datorn behöver köra AltServer och vara nåbar via Wi-Fi eller USB vid förnyelsen. Med projektet redan på Macen är Xcode enklast att börja med. [AltStore Classic](https://faq.altstore.io/altstore-classic/your-altstore) och [AltServer](https://faq.altstore.io/altstore-classic/altserver)

Direktdistribution från en webbplats i EU har särskilda behörighetskrav för organisationer. Den är ingen enkel väg för en ny privat app. En vanlig nedladdningslänk till en IPA på GitHub löser inte Apples signeringskrav. [Apple om web distribution](https://developer.apple.com/support/web-distribution-eu/)
