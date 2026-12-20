# Installera Riff Loop gratis på din iPhone

Du behöver en Mac med Xcode, en iPhone med minst iOS 17, en datakabel och ditt Apple-konto. Välj en Xcode-version som stöder både din macOS-version och din iPhones systemversion. Projektformatet kräver Xcode 16 eller senare. [Apples versionslista](https://developer.apple.com/support/xcode/)

## Första installationen

1. Öppna **App Store** på Macen, sök efter **Xcode** från Apple och välj **Hämta** och **Installera**. Öppna Xcode, läs och godkänn villkoren om du vill fortsätta. Låt Xcode installera iOS-komponenterna.
2. Välj **Xcode → Settings… → Apple Accounts**. I vissa äldre versioner heter fliken **Accounts**. Klicka på **+** eller **Add Apple Account…** och logga in med ditt Apple-konto. Välj ditt **Personal Team**. Du behöver inte köpa medlemskap.
3. Öppna mappen **RiffLoop** i Finder. Dubbelklicka på **RiffLoop.xcodeproj**. Välj den blå projektikonen **RiffLoop** i vänsterspalten och välj **RiffLoop** under **TARGETS**.
4. Öppna **Signing & Capabilities**. Markera **Automatically manage signing**. Välj ditt **Personal Team** under **Team**. Om knappen **Set Up Signing** visas, klicka på den, välj team och välj **Set Up**. Om Xcode säger att identifieraren är upptagen, ändra **Bundle Identifier** till ett unikt namn, exempelvis `se.dittnamn.riffloop123`. Behåll samma identifierare och team vid uppdateringar. [Apples guide för signering](https://developer.apple.com/documentation/xcode/running-your-app-on-simulated-or-physical-devices)
5. Lås upp din iPhone och anslut den till Macen med kabel. Välj **Lita på** om frågan visas. I Xcodes verktygsfält väljer du schemat **RiffLoop** och din iPhone som körmål. Välj **Register** om Xcode erbjuder det. Vänta tills parkopplingen blir klar.
6. Gå till **Inställningar → Integritet och säkerhet → Utvecklarläge** på iPhone. Slå på reglaget, välj **Starta om**, lås upp och bekräfta med **Aktivera** och din kod. Om alternativet saknas, påbörja parkopplingen från Xcode först. Utvecklarläget ändrar telefonens säkerhetsinställningar och behövs för att köra lokalt signerade utvecklingsappar. [Apples instruktioner för Developer Mode](https://developer.apple.com/documentation/xcode/enabling-developer-mode-on-a-device)
7. Välj **Product → Run** eller tryck **⌘R**. Låt telefonen vara upplåst under installationen. Om telefonen ber dig lita på utvecklaren, öppna **Inställningar → Allmänt → VPN och enhetshantering** och godkänn endast din egen utvecklaridentitet.
8. Anslut helst trådade hörlurar. Tryck på den stora röda cirkeln och välj **Tillåt** när iOS frågar om mikrofonen. Inspelningen startar när du ger tillstånd. Spela några sekunder och tryck igen. Tryck på det gröna pluset för ett nytt lager. Använd **Stopp** för att avsluta.
9. Kontrollera att **Sparat** visas. Tryck på delningssymbolen och välj **Projektarkiv → Spara i Filer**. Välj en plats utanför appens egen mapp. Testa att öppna kopian via **mappsymbolen → Importera projektarkiv**.

## Efter sju dagar

Apple begränsar gratisprofilen till sju dagar. Efter utgången behöver du bygga och installera appen igen. Apple anger även högst tre installerade appar per enhet, tre registrerade enheter och tio app-ID:n för ett personligt team. [Apples regler för Personal Team](https://developer.apple.com/help/account/basics/about-your-developer-account/)

**Radera inte appen inför förnyelse.** Anslut telefonen, öppna samma projekt med samma team och identifierare, välj din iPhone och tryck **⌘R**. Säkerhetskopiera viktiga projekt löpande innan profilen går ut. Raderar du appen kan inspelningarna försvinna.

Appen fungerar lokalt i flygplansläge med giltig signering. Nedladdning av Xcode, inloggning och förnyelse av signeringen kräver normalt internet. Det finns inget konto i Riff Loop, ingen backend och inget abonnemang.
