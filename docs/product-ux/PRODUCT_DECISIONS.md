# Aktuella produkt- och UX-beslut

Det här är den kanoniska sammanfattningen av Glidlabbets nuvarande
produktinriktning. Använd den för att slippa återöppna redan fattade beslut i
nya diskussioner. Uppdatera den när ett beslut faktiskt ändras, inte för varje
ny skiss eller tillfällig implementation.

Statusmarkeringar:

- **Beslutat:** bekräftad riktning för kommande implementation.
- **Arbetsantagande:** rimlig utgångspunkt som ännu inte är validerad.
- **Pausat:** medvetet utanför nuvarande fokus.

## Produktens kärna

- **Beslutat:** Glidtestet är huvudaktiviteten. Skidan är det beständiga objektet
  som test och framtida lärande kan knytas till. Skidparken stödjer testningen
  men ska inte dominera produkten.
- **Beslutat:** Produktlöftet är **Bättre underlag för dagens skidval**. Appen
  ska inte påstå att den automatiskt väljer rätt eller bästa skida.
- **Beslutat:** Resultatet ska vara granskningsbart. Användaren tolkar kurvor,
  mätvärden och datakvalitet och gör själv den slutliga bedömningen.
- **Beslutat:** Appen heter `Glidlabbet`, med beskrivningen
  `Glidtester för längdskidåkare`. Tidigare arbetsnamn var `SkidPark`.
  Domän- och varumärkesvalidering är inte dokumenterad.
  Tekniska paket-id:n, databasnamn och Git-repo behåller sina befintliga namn
  för att bevara installationernas identitet och data.

## Informationsarkitektur

- **Beslutat:** Huvudnavigationen är `Tester`, `Skidor`, `Mer`, i den ordningen.
  Appen öppnas på `Tester`.
- **Beslutat:** `Glidlabbet` är appnamnet, inte ett separat produktområde
  i navigationen.
- **Beslutat:** Samma test- och analysarbetsyta används hemma, under träning och
  inför tävling. Produkten inför inte separata hemma-/spårlägen.
- **Beslutat:** Ett test har inga obligatoriska faser som förberett, aktivt eller
  avslutat. Användaren kan återvända, lägga till åk och analysera när hen vill.
- **Pausat:** En historiksida för varje skida.

## Verkliga användningssituationer

- **Beslutat:** Test kan förberedas hemma eller i bilen och användas flexibelt i
  spåret.
- **Beslutat:** Appen får inte styra användaren till ett visst växlingsmönster
  mellan åkning och analys. Snabb kontroll och djupanalys ska kunna göras efter
  vilket åk som helst.
- **Arbetsantagande:** En typisk skidpark innehåller omkring sex par och två till
  fyra kandidater väljs ofta inför ett test. Detta bygger på produktägarens egen
  erfarenhet och är inte validerad användarresearch.
- **Arbetsantagande:** Kyla, handskar, rörelse och enhandsanvändning motiverar
  stora tryckytor, tydlig nästa handling och helskärmar för kritiska moment.

## Skidor och preparering

- **Beslutat:** Användarens eget namn, exempelvis `SP1` eller `Atomic Röd`, är
  skidans primära identitet. Märke och modell är sekundärt.
- **Beslutat:** Endast namn krävs när en skida skapas. Övriga uppgifter kan
  läggas till senare.
- **Beslutat:** Valla hör inte hemma som löpande dokumentation på skidans
  detaljvy i det nuvarande flödet. Struktur kan ändras men så sällan att den inte
  prioriteras som historik nu.
- **Pausat:** Strukturerade disciplinetiketter och snabbval som alla stak-,
  klassiska eller skate-skidor.

## Första värde och exempeldata

- **Beslutat:** En ny användare ska kunna utforska ett exempeltest med två
  exempelskidor och fyra illustrativa åk, två per skida.
- **Beslutat:** Exempelkurvorna och GPS-positionerna är syntetiska och testet
  beskriver dem som exempeldata, inte som ett verkligt testresultat.
- **Beslutat:** Exemplet ska använda samma databasposter, rådata, beräkningar och
  analysskärmar som egna test. Ingen parallell mockprodukt byggs.
- **Beslutat:** Exempelskidor märks tydligt och visas inte i användarens egen
  skidpark eller i urvalet för nya egna test.
- **Arbetsantagande:** Exempeltestet skyddas från nya åk och redigering men låter
  analyskontrollerna vara interaktiva. Detta är en reversibel
  implementationsdetalj, inte ett validerat användarbehov.

## Skapa test

- **Beslutat:** `Nytt glidtest` är en helskärm, inte en bottom sheet eller drawer.
- **Beslutat:** Testnamnet är förifyllt och redigerbart.
- **Beslutat:** Anteckningar finns inte i skapandet. De kan läggas till i
  testinformationen direkt efteråt eller senare, utan ett obligatoriskt steg.
- **Beslutat:** Användaren väljer testets skidor vid skapandet. Alla egna skidor
  är valda från början och undantagen klickas ur.
- **Beslutat:** Snabbvalen är `Alla`, `Ingen` och `Senaste testet`.
- **Beslutat:** Nya skidor kan skapas direkt i testflödet, sparas i den riktiga
  skidparken och väljs automatiskt. Knappen `Lägg till ny skida` under listan
  visar och fokuserar fältet `Skidans namn` med knappen `Lägg till` bredvid.
  Efter tillägg töms fältet så att flera skidor kan skapas i följd. Fältet och
  knappen hålls synliga vid inmatning.
  `Skapa test` eller `Spara skidurval` ligger kvar i den fasta knappraden och
  lägger även till en skida vars namn fortfarande står i fältet.
- **Beslutat:** När testet har skapats öppnas testarbetsytan utan att inspelning
  startar automatiskt.
- **Beslutat:** Vid `Nytt åk` visas testets valda skidor först, men användaren kan
  medvetet avvika och välja en annan egen skida.
- **Beslutat:** En saknad skida kan snabbskapas från skidvalet för `Nytt åk`.
  Endast namn krävs; skidan sparas i skidparken, läggs till i testets urval och
  väljs utan att åket startas automatiskt. Formuläret expanderas inline under
  skidlistan. Handlingen ingår inte i volymknappsnavigeringen, som pausas medan
  formuläret är öppet.

## Testarbetsytans interaktionskrav

- **Beslutat:** Åkrader och kurvor ska kunna ses i samma vy. Ett tryck på ett åk
  markerar dess kurva och tillhörande värden.
- **Beslutat:** Grafen är central och ska ges stor yta. Kontroller får ligga som
  overlays där de inte skymmer data.
- **Beslutat:** Datakvalitet hör till respektive åk och ska inte duplicera
  åklistan på en separat skärm.
- **Beslutat:** En dedikerad sidomeny är lämplig för flera filter och
  expertinställningar. Åkurval och medelvisning syns när menyn är stängd;
  beräkningssättets etikett visas inte i sammanfattningsraden. Sidomenyn
  innehåller ingen länk till guiden, som nås under `Testet`.
- **Beslutat:** Analysvyer byts med namngivna flikar under grafen, utan
  svepnavigering. Ordningen är `Översikt`, `Fartskillnad`, `Åkprofil`, `Testet`. Grafens stora
  yta och placering bevaras; sidomenyn behåller åkurval och beräkning.
- **Beslutat:** Flikrad och urvalssammanfattning skrollar tillsammans med
  nederdelens innehåll för att ge åklistan mer plats. Grafen behåller sina
  60 procent av arbetsytan. Skrolla tillbaka upp i nederdelen för att nå flikarna.
- **Beslutat:** `Testet` visar testnamn och allmänna anteckningar, som kan
  redigeras direkt. Testnamnet använder `Spara` och `Avbryt`. Anteckningar
  öppnas med `Redigera` och sparas automatiskt efter en kort skrivpaus, vid
  fokusbyte och när testet lämnas. `Klar` avslutar redigeringen utan ett separat
  sparsteg. `Nytt åk` sparar och avslutar också redigeringen direkt.
  Misslyckad sparning behåller utkastet och erbjuder nytt försök;
  osparad text kräver bekräftelse innan den lämnas. `Ångra ändringar`
  återställer hela anteckningen från före den senaste redigeringen, även efter
  flera automatiska sparningar och efter `Klar`, tills testet lämnas eller en
  ny redigering börjar. Detta är återställning av en redigering, inte beständig
  versionshistorik. Guiden ligger under informationen
  och är inledningsvis hopfälld när åk finns. Anteckningar per åk är uppskjutna.
- **Beslutat:** Testinformationen samlar skidurval, anteckningar och guide. Skidurvalet
  visas före anteckningarna. Tomma anteckningar visas som `Lägg till anteckning`,
  utan stor tom textruta. Sparad text visas i sin helhet utan utfällning; långa
  anteckningar skrollas med testinformationen. All text finns kvar vid
  redigering och sparning. Under redigering växer anteckningsfältet till högst
  sex rader och längre text skrollas inne i fältet, även med tangentbordet öppet.
  Fältet skrollas automatiskt in ovanför flikarna vid fokus och när tangentbordet
  ändrar den tillgängliga ytan. Namn och anteckningar redigeras separat inline.
  Guiden ligger under `Testet`.
- **Beslutat:** Före anteckningarna visar `Skidor i testet` ett kompakt urval
  och knappen `Ändra skidor`. Den öppnar en separat vy för enbart skidurvalet,
  med `Alla`, `Ingen` och möjlighet att lägga till skidor som vid testskapande.
  Namn och anteckningar redigeras bara på `Testet`; `Redigera testinfo` tas bort
  ur menyn. Skidurvalet styr förslagen för nya åk. Att välja bort en skida
  raderar eller döljer inte dess tidigare åk, som även ska följa med vid export.
- **Beslutat:** Ett test utan åk visar testinformationen och den utfällda guiden,
  utan flikrad eller tom graf. `Nytt åk` är fortsatt synligt. När åk finns öppnas
  Översikt och `Testet` finns längst till höger.
- **Beslutat:** Guiden ska vara en saklig, kort bruksanvisning. Tre synliga
  steg beskriver samma backe/startplats, inspelning och upprepade åk. Fördjupning
  om analys och plattformens styrning kan fällas ut. Formuleringen är
  `Gör flera åk med varje skidpar`: guiden får inte antyda att ett test är
  begränsat till två skidpar.
- **Beslutat:** `Nytt åk`, skidval och inspelning använder helskärmar som inte kan
  stängas genom ett oavsiktligt tryck utanför.
- **Beslutat:** Att öppna eller analysera ett test ska inte begära
  platsbehörighet eller starta GPS. Det sker först efter `Nytt åk`.
- **Beslutat:** Åknummer är stabila inom testet och ändras inte när ett tidigare
  åk raderas. Numret lagras med åket i stället för att räknas från globala
  databas-id:n eller aktuell listposition.
- **Beslutat:** Testets sparade skidurval är beständigt och följer med vid export,
  även för valda skidor som ännu inte har något åk.
- **Pausat:** En ny visuell layout för själva analysgrafen. Kraven ovan ska
  bevaras när den frågan återupptas.

## Fördjupad jämförelse av åk och skidor

- **Beslutat:** Behåll den befintliga fartgrafen som översikt. De två
  fördjupningarna är `Fartskillnad` och `Åkprofil`.
  De har egna flikar med gemensamt urval via sidomenyn. Beräkningen för
  Släppunkt finns kvar för framtida bruk.
- **Fartskillnad:** Jämför alla markerade åk eller skidpar mot en vald referens.
  Varje linje visar fartskillnad i km/h vid samma beräknade distans från
  respektive åks start. Nollinjen är referensen. Den tidigare GPS-projicerade
  jämförelsen finns kvar som mätunderlag. Varje rad visar andelen snabbare,
  jämn och långsammare sträcka samt antal jämförda meter. Räkna längs den
  ritade kurvan och uteslut luckor. Jämnt motsvarar visningsprecisionen
  (absolut skillnad under 0,05 km/h), inte verifierad mätnoggrannhet.
  Visa procentandelarna i kolumner under ”Hela sträckan”, med gemensamt
  meterantal en gång när det är lika. ”Vid en punkt” visar reglage och
  fartskillnad vid vald distans. Tryck på raden för att framhäva kurvan.
  Märk referensens sista mätpunkt när den begränsar jämförelsen.
- **Åkprofil:** En fråga per rubrik och en rangordnad punkt per valt åk under
  den. Visa mätvärde och enhet. Toppfart visas i Översikt. Sortera störst fartökning,
  längst tid över gränsen respektive minst farttapp först. Visa likhet vid
  samma avrundade värde och saknat underlag separat. Rangordningen gäller
  bara den aktuella frågan. Visa ”Ändra sträcka” direkt på båda sträckkorten.
  När ett intervall öppnas markeras samma sträcka i grafen.
- **Rubrikerna visar mätvillkoret.** De två sträckorna väljs automatiskt för
  testet och kan justeras var för sig i hela meter, minst 10 m. I Körundatestet
  är de 10–25 m och 60–80 m. Det sena intervallet kräver täckning för minst
  80 % av åken med minst 10 m användbar räckvidd. Fartgränsen är från början
  20 km/h och kan ändras direkt på kortet. ”Minst” vid en tid betyder att
  en del av åket saknar fartvärden.
- **Sensorfusion vid åkets slut:** När fart saknas på slutet används normalt sista
  användbara GPS-fart. Ett stopp kan skattas vid första fartlösa positionen om
  fyra giltiga fartprov i följd sjunker eller ligger still, sammanlagt minst
  1 m/s ned till högst 1,5 m/s. Minst fyra efterföljande fartlösa positioner
  ska täcka minst tre sekunder. Både sista fartprovet och dessa positioner ska
  ligga inom 1,5 m från den första fartlösa positionen. Positionsnoggrannheten
  måste vara högst 10 m och tidsavståndet mellan proven högst två sekunder.
  Om de sista positionerna fortsätter bort från inbromsningens början
  utan att avståndet minskar och når minst 0,5 m längre bort, lämnas slutfarten öppen.
  Skattningen används även i Översikt med enbart GPS. Rådata och
  analysmåttens krav på uppmätt fart bevaras. Två eller fler giltiga fartvärden i följd på
  högst 0,15 m/s i slutet använder GPS-farten från det första av dem.
  Proven måste ha skilda tidsstämplar med högst två sekunders mellanrum.
  Efter bekräftat stopp slutar kurvan vid första luckan i fartmätningen. Därmed
  tillför handrörelser ingen fart i det avsnittet. En tillfällig inbromsning
  tidigare i åket påverkar inte slutvillkoret. Om accelerometerprov saknas
  mellan två GPS-positioner återgår fusionen till den nya giltiga GPS-farten.
  I äldre exporter utan uppgift om fartens tillgänglighet används en lagrad
  nollfart om GPS-provet även anger en positiv, ändlig fartnoggrannhet.
  Annars är nollvärdet tvetydigt. En uttrycklig uppgift om att fart saknas
  gäller även när ett numeriskt värde finns i filen.
- **Medelkurvan i Översikt:** Medeldistansen räknas för åk med en kurva.
  Åk som sparats i fart bidrar bara fram till sin sista punkt. Ett åk som
  slutat i vila kan bidra med noll därefter. När alla uppmätta åk slutat i
  vila slutar medelkurvan på noll vid medeldistansen.
- **Medelvärde per skida:** Använd det befintliga urvalet. Visa en rad per
  skidpar med antal bidragande åk och möjlighet att granska de ingående
  värdena. Åkprofil beräknar varje mått per åk och
  använder sedan aritmetiskt medel av de giltiga värdena. För Fartskillnad behövs
  medelfart vid samma beräknade distans med giltig täckning. Körundas fem åk
  använder samma skidpar och visar därför en enda skidprofil.

## Styrning och inspelningsstart

- **Beslutat:** iPhone använder skakning för `Nytt åk`, liten snabb
  vänster-/högertippning med återgång för skidval och skakning för att bekräfta
  och starta efter två sekunders nedräkning. Gestprovet har bedömts tillräckligt
  användbart av produktägaren för inkoppling i ordinarie flöde. Bekräftelsen
  låser skidvalet och gestlyssningen stoppas före nedräkningen. Start avbryts
  vid skärmlås, appbyte, täckande vy eller tillbaka.
  Under inspelningen är iPhone-gester avstängda; stopp sker via befintlig
  skärmknapp eller autosparning. En särskild stoppgest är fortsatt uppskjuten.
  Androids volymknappar använder samma handlingar med bibehållet knappbeteende.
  Manuell knappstart går direkt utan nedräkning. Geststartens nedräkning ska
  visa endast en stor siffra och vald skida på appens mörka bakgrund.
  iPhones geststyrning ger haptisk återkoppling utan tal eller andra appljud.
  iPhone-skärmen hålls vaken i synligt skidval och inspelning; normalt
  vilobeteende återställs när rutten lämnas eller appen blir inaktiv.
  Den separata provvyn under `Mer` är borttagen. Styrningen används direkt i
  test- och inspelningsflödet. Kvarvarande enhetskontroller finns i
  [TODO.md](../../TODO.md).

## Feedback och delning

- **Beslutat:** Testets ⋮-meny har `Skicka test till Glidlabbet` och separat
  `Exportera test`. Före feedback med test visas vad filen innehåller:
  alla åk, GPS-positioner, tidpunkter, sensordata, anteckningar och
  enhetsinformation. Användaren fortsätter till ett förifyllt mejl med filen
  bifogad, granskar och skickar själv. Inget skickas automatiskt.
- **Beslutat:** `Mer` har `Skicka feedback` utan testbilaga och hänvisar till
  testets meny för feedback med test. Ingen separat testväljare införs där.
- **Beslutat:** Förifylld feedback innehåller appversion, bygge, operativsystem
  och telefonmodell. Feedback om test frågar vad användaren såg i spåret och
  hur det stämde med appens resultat, gärna med åknummer. Om mejlet inte kan
  öppnas erbjuds kopiering av kontaktadressen och, för test, vanlig export.
