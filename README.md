# Jarvisa 2.0 — Un assistente per Mac ispirato a Skydive

**Jarvisa Control 2.0 beta 2** · macOS 13+ · Apple Silicon e Intel · 12 strumenti MCP

[Scarica l’app universale](https://github.com/Krizar72/jarvisa-control/releases/download/v2.0.0-beta.2/Jarvisa-Control-2.0.0-beta.2-macOS-universal.zip) · [SHA-256](https://github.com/Krizar72/jarvisa-control/releases/download/v2.0.0-beta.2/Jarvisa-Control-2.0.0-beta.2-macOS-universal.zip.sha256) · [Installazione](INSTALLAZIONE.md) · [Novità e prove](docs/BETA-2.md) · [English](docs/ENGLISH.md)

**L’obiettivo di Jarvisa è avvicinarsi all’esperienza di Skydive sul Mac.** Tu descrivi il risultato che vuoi ottenere. L’assistente osserva le finestre, sceglie un’azione e verifica cosa è cambiato prima di continuare. Se trova due pulsanti uguali, si ferma.

*Jarvisa aims to bring a Skydive-inspired experience to the Mac. A connected AI client chooses the next step. Jarvisa handles screen capture and controls locally.*

## Un pulsante cambia monitor. L’assistente lo ritrova?

Durante una prova abbiamo chiesto a un assistente IA di completare una procedura su tre schermi. Gli abbiamo dato l’obiettivo e l’accesso a una sola app di prova. Dopo la prima pressione di **Verifica**, l’app ha spostato il comando all’estremità opposta della scrivania.

| Passaggio | Monitor | Che cosa è successo |
| --- | --- | --- |
| 1 · Avvia | Centrale | È comparso **Verifica** a sinistra. |
| 2 · Verifica | Sinistro | Il comando si è spostato a destra. |
| 3 · Verifica | Destro | È comparso **Conferma** a sinistra. |
| 4 · Conferma | Sinistro | Il client ha letto **Completato** su tutti e tre gli schermi. |

**18,2 secondi** dalla prima ispezione alla verifica finale in questa prova con IA. Le decisioni erano del modello esterno. Il client locale ha riletto i controlli dopo ogni passaggio e usato il riconoscimento del testo sulle immagini finali. In un test separato a regole fisse, i tempi sono scesi di circa il 65% rispetto alla beta 1 su due compiti specifici. [Metodo, tempi e limiti](docs/BETA-2.md#tempi-sul-banco-di-prova).

## Le novità della versione 2.0

- **Più monitor in una richiesta.** `capture_displays` restituisce due o tre immagini aggiornate nell’ordine richiesto, con dimensioni e origine di ogni display. Richiede macOS 14 o successivo.
- **Pulsanti riconosciuti per nome.** `inspect_buttons` cerca i pulsanti nativi visibili dell’app in primo piano e indica su quale monitor si trovano.
- **Un secondo per annullare una pressione verificata.** `press_button` ricontrolla l’app, la finestra e il pulsante prima di agire. Se il pulsante si sposta durante l’attesa la pressione viene annullata. I comandi generici di mouse e tastiera mantengono tre secondi.
- **Profili di risposta.** Scegli Generale, Studio oppure crea un profilo personale. I client compatibili possono adattare lingua, durata delle risposte, pausa di ascolto e modalità solo testo durante la riproduzione.
- **Plugin aggiornato.** Il catalogo passa da 9 a 12 strumenti. Il plugin locale mostra gli strumenti subito e avvia il server nativo alla prima chiamata.

<details>
<summary>Vedi il pannello dei profili con i valori predefiniti</summary>

![Profili di risposta di Jarvisa con Generale selezionato, lingua italiana, pausa di tre secondi e limite di dieci secondi](docs/profili.png)

</details>

## Prima prova senza muovere il mouse

1. [Installa l’app e collegala a un client MCP](INSTALLAZIONE.md). L’app è firmata localmente e priva di notarizzazione Apple. macOS può bloccarne l’apertura.
2. Chiedi al client *«Usa Jarvisa per dirmi quali monitor sono collegati. Lascia disattivato il controllo.»*
3. Apri una finestra di prova e chiedi *«Quali pulsanti riconosci nella finestra in primo piano? Limitati a elencarli.»*

Per una pressione autorizzata, il client deve abilitare il controllo e identificare l’app esatta. Puoi interrompere il conto alla rovescia con **Esc** o **STOP controllo**. Dopo un aggiornamento apri una nuova connessione MCP per caricare il catalogo corrente.

## Chi fa cosa

Jarvisa è un’app nativa scritta in Swift e un server locale che comunica con un client tramite il Model Context Protocol (MCP). Il client interpreta la richiesta, decide il passo successivo e verifica il risultato. L’app non include un modello IA o un servizio vocale. Se il client usa un servizio online, immagini, nomi delle app e altre informazioni richieste possono raggiungere quel servizio.

Il controllo parte disattivato. La navigazione rapida è pensata per operazioni ordinarie e reversibili. Lascia alla persona le conferme sensibili. Alcune app disegnano i propri controlli e macOS può impedire la lettura delle finestre protette. Resta da verificare la capacità di completare obiettivi liberi fra applicazioni diverse.

## Per sviluppatori

```sh
bash ./build.sh universal
bash ./test.sh
python3 Tests/mcp_smoke.py --profiles-only --app "dist/Jarvisa Control.app"
python3 Tests/lazy_mcp.py --app "dist/Jarvisa Control.app"
```

[Guida ai 12 strumenti](docs/BETA-2.md#i-12-strumenti-mcp) · [Configurazione MCP di esempio](MCP.example.json) · [Plugin locale](plugin-marketplace) · [Release precedente 0.2.1](https://github.com/Krizar72/jarvisa-control/releases/tag/v0.2.1) · [Storia del prototipo](PROCESSO.md)

Progetto indipendente di **Krizar**, sviluppato con Codex. Skydive è il riferimento scelto per descrivere l’obiettivo del progetto. Jarvisa non è affiliata a OpenAI.
