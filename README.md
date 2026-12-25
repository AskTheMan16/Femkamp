# Femkamp som egen app

Dette er Femkamp som en vanlig nettside du legger ut selv. Vennene dine åpner adressen og kan legge den på hjemskjermen, så den ser ut og oppfører seg som en app. De lager konto med e-post og passord, får et brukernavn med fire tall bak (for eksempel Ola#4821), og kan lage klaner og se hverandres poeng på dagens quiz.

Du trenger to gratis tjenester: én som holder styr på kontoer og poeng (Supabase), og én som legger ut selve sidene (for eksempel Netlify eller GitHub Pages). Det er lettest å gjøre fra en PC eller Mac. Regn med en halvtime.

Menyene hos tjenestene endrer seg av og til, så navnene under kan avvike litt.

## Hva som ligger i mappa

| Fil | Hva den er |
|---|---|
| `index.html` | Hele spillet og skjermene for innlogging og klaner |
| `quiz.json` | Dagens quiz. Bytt denne fila for å legge ut en ny quiz |
| `config.js` | Her limer du inn to verdier fra Supabase |
| `manifest.webmanifest`, `sw.js`, `icon-*.png` | Gjør at siden kan installeres som app |
| `supabase/schema.sql` | Oppsettet for kontoer, klaner og poeng |

## Del 1: Kontoer og klaner (Supabase)

1. Lag en gratis konto på supabase.com og opprett et nytt prosjekt. Velg et sterkt databasepassord og ta vare på det.
2. Åpne **SQL Editor**, lim inn hele innholdet i `supabase/schema.sql` og trykk **Run**. Det skal stå at det gikk bra, uten feil.
3. Åpne **Authentication** og finn innstillingene for e-post. Der er det et valg som heter omtrent **Confirm email**.
   - Slår du det av, kan vennene dine lage konto og spille med en gang. Det er enklest til å begynne med.
   - Lar du det stå på, må alle bekrefte e-posten først. Da må du også fylle inn adressen til nettsiden din under **URL Configuration** (Site URL), ellers peker lenken i e-posten feil. Gratisutgaven sender bare noen få e-poster i timen.
4. Åpne **Project Settings** og finn **API**. Kopier **Project URL** og den offentlige nøkkelen (kalles anon eller publishable).
5. Åpne `config.js` i en teksteditor og lim inn de to verdiene mellom anførselstegnene:

   ```js
   window.FEMKAMP_CONFIG = {
     url: "https://dittprosjekt.supabase.co",
     key: "den-offentlige-nøkkelen"
   };
   ```

   Bruk aldri nøkkelen som heter `service_role`. Den gir full tilgang og skal ikke ligge i en nettside.

## Del 2: Legg ut sidene

Alt i mappa unntatt `supabase/` og denne fila skal ut på nettet, og `index.html` må ligge øverst.

- **Netlify:** lag en gratis konto, velg å legge ut et nettsted ved å dra inn en mappe, og dra inn hele mappa. Du får en adresse som ender på `.netlify.app`.
- **GitHub Pages:** lag et offentlig repository, last opp filene, og slå på Pages under Settings.

Åpne adressen på mobilen. Quizen skal starte, og «Klaner og venner» skal vise innlogging.

## Del 3: Få vennene til å installere

Send dem adressen. Så gjør de dette én gang:

- **iPhone:** åpne adressen i Safari, trykk Del-knappen og velg **Legg til på Hjem-skjerm**.
- **Android:** åpne adressen i Chrome, trykk menyen med tre prikker og velg **Installer app** eller **Legg til på startskjermen**.

Etterpå ligger Femkamp som et eget ikon og åpner uten adresselinje.

## Klaner

- Under «Klaner og venner» lager du en klan og får en kode på seks tegn.
- «Kopier invitasjon» gir en ferdig melding med lenke og kode som du kan sende til vennene dine.
- Klansiden viser alle medlemmene og poengene deres på dagens quiz. De som ikke har spilt ennå, står nederst.
- Det er første forsøk på hver quiz som teller i klanen.
- Du kan være med i opptil 10 klaner, og en klan kan ha 50 medlemmer.

## Ny quiz

Bytt ut `quiz.json` der sidene ligger. Fila må ha en ny `id`, for det er den som skiller dagens poeng fra gårsdagens. Du kan be Claude lage en ny `quiz.json` i samme format.

## Greit å vite

- Koden er testet her med en etterligning av Supabase og en lokal database, ikke mot et ekte Supabase-prosjekt. Si fra hvis noe feiler når du setter det opp.
- Poengene sendes inn av appen selv. Det er laget for venner, ikke for konkurranser med premie, for den som virkelig vil, kan jukse.
- Det finnes ikke «glemt passord» ennå.
- «Vil du vite mer?» finnes bare i utgaven som ligger hos Claude, ikke i denne appen.
- Gratisprosjekter hos Supabase kan bli satt på pause hvis ingen bruker dem på en stund. Da starter du det igjen fra kontrollpanelet.
- Dette er ikke en app i App Store eller Google Play. Det krever utviklerkonto hos Apple og Google og en egen godkjenning.
