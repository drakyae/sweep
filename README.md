<div align="center">

<img src="docs/images/icon.png" width="112" alt="Icona di Sweep">

<picture><source media="(prefers-color-scheme: dark)" srcset="docs/images/title-dark.svg"><img src="docs/images/title-light.svg" width="160" alt="Sweep"></picture><br>L'app per Mac per liberare la cartella Download.

<br>

<a href="https://github.com/drakyae/sweep/releases/latest/download/Sweep.dmg"><img src="docs/images/download.svg" width="220" alt="Scarica per Mac"></a><br><sub>Gratis · macOS 14 o più recente · Apple e Intel</sub>

<br>

<img src="docs/images/cover.webp" alt="Sweep aperta su un monitor, in vista Swipe">

</div>

<br>

Sweep divide i file per tipo e mostra subito **cosa pesa di più**. Da lì puoi scorrere la **lista**, oppure passare allo **swipe** e decidere, un file alla volta, se cestinarlo, tenerlo o rimandarlo.

<br>

<img src="docs/images/list.webp" alt="La finestra di Sweep in vista Lista, che esce da una cartella di vetro blu">

## Cosa fa

- **Lista** per decidere tanti file insieme, **Swipe** per vederne uno alla volta.
- **Suggerimenti**: i file di cui puoi fare a meno, come doppioni e installer di app già installate. Ognuno con il [suo motivo](docs/suggerimenti.md).
- **Anteprime** di foto, video, PDF, documenti, codice e caratteri.
- **Ricerca** nella cartella e in tutte le sue sottocartelle.
- **Cestino**: quello che cestini si recupera, finché non lo svuoti.

<table>
<tr>
<td width="50%"><img src="docs/images/kinds.webp" alt="Le cartelle di vetro colorate, una per ogni tipo di file"></td>
<td width="50%"><img src="docs/images/folder.webp" alt="Cosa c'è dentro una cartella, diviso per tipo e peso"></td>
</tr>
<tr>
<td align="center">Ogni tipo di file ha la sua cartella</td>
<td align="center">Cosa c'è dentro, prima di aprirla</td>
</tr>
</table>

## Installazione

1. [Scarica Sweep](https://github.com/drakyae/sweep/releases/latest/download/Sweep.dmg) e apri il file.
2. Trascina Sweep nella cartella Applicazioni.
3. Aprila da lì.

### La prima volta

Sweep non è ancora verificata da Apple, quindi al primo avvio il Mac la blocca. Per aprirla:

1. Chiudi l'avviso con **Fine**, senza spostarla nel Cestino.
2. Vai in **Impostazioni di Sistema**, poi **Privacy e sicurezza**.
3. In fondo alla pagina, accanto a Sweep, premi **Apri comunque**.

Dopo si apre con un doppio clic. Il Mac può anche chiederti il permesso di leggere la cartella che scegli.

## Tasti

| Tasto | Azione |
|---|---|
| `←` `→` `D` | Cestina, tieni, dopo (in Swipe) |
| `⌫` | Cestina (in Lista) |
| `↑` `↓` | File precedente o successivo |
| `spazio` | Ingrandisci, o entra nella cartella |
| `⌘F` | Cerca |
| `⇧⌘F` | Cerca anche nelle sottocartelle |
| `⌘A` | Seleziona tutti |
| `⌘O` | Cambia cartella |
| `esc` | Chiudi, o esci dalla cartella |

## Privacy

Sweep lavora solo sul tuo Mac: niente account, niente statistiche, nessun file inviato. Per imparare tiene dei contatori, per esempio quanti `.dmg` hai cestinato, mai i nomi dei file. Li azzeri dalle impostazioni. Per poterli recuperare, ricorda dove sono i file che hai cestinato finché non svuoti il Cestino.

Internet serve solo se guardi l'anteprima di una pagina web creata da te, per caricarne caratteri e script.

## Codice

Scritta in SwiftUI, senza librerie esterne. Per costruirla da te parti da [docs/sviluppo.md](docs/sviluppo.md). Le novità di ogni versione sono in [CHANGELOG.md](CHANGELOG.md).

Progettata e sviluppata da [Stella Traficante](https://stellaspace.it). Licenza [MIT](LICENSE).
