### Costruire Sweep

Servono i Command Line Tools di Xcode (`xcode-select --install`). Nessuna libreria esterna.

| Comando | Cosa fa |
|---|---|
| `make run` | Costruisce l'app per il tuo Mac e la apre |
| `make install` | La mette in Applicazioni |
| `make test` | Prova la logica su una cartella finta |
| `make preview` | Disegna le schermate in `build/previews` |
| `make advice FOLDER=…` | Elenca i suggerimenti su una cartella vera, senza toccarla |
| `make icon` | Ridisegna l'icona dal codice |
| `make dmg` | Prepara `build/Sweep.dmg`, per Mac Apple e Intel |

`make test` e `make preview` chiedono anche `ffmpeg`, `make dmg` chiede `uv`. Si installano con Homebrew.

#### Dove sta cosa

- `Sources/`: l'app. `Desk` contiene tutta la logica, `Page` è la finestra, `Reader` legge e pesa i file.
- `Tools/`: prove, icona, finestra del dmg.
- `Resources/`: icona, `Info.plist`, sfondo del dmg.

#### Regole che non cambiano

- I file vanno sempre nel Cestino. L'unica cosa che elimina davvero è «Svuota», dopo una conferma, e solo sui file cestinati con Sweep.
- L'elenco non si riordina mentre decidi.
- Le cartelle che servono al Mac non si possono cestinare.
