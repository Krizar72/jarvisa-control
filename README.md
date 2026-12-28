# Jarvisa 2.0 — Un assistente per Mac ispirato a Skydive

**Jarvisa Control 2.0 beta 3** · build 2004 · macOS 13+ · Apple Silicon e Intel · 12 strumenti MCP

[Scarica l’app universale](https://github.com/Krizar72/jarvisa-control/releases/download/v2.0.0-beta.3/Jarvisa-Control-2.0.0-beta.3-macOS-universal.zip) · [SHA-256](https://github.com/Krizar72/jarvisa-control/releases/download/v2.0.0-beta.3/Jarvisa-Control-2.0.0-beta.3-macOS-universal.zip.sha256) · [Installazione](INSTALLAZIONE.md) · [Novità e prove](docs/BETA-3.md) · [English](docs/ENGLISH.md)

**L’obiettivo di Jarvisa è avvicinarsi all’esperienza di Skydive sul Mac.** Tu descrivi il risultato che vuoi ottenere. L’assistente osserva le finestre, sceglie un’azione e verifica cosa è cambiato prima di continuare. Se trova due pulsanti uguali, si ferma.

*Jarvisa aims to bring a Skydive-inspired experience to the Mac. A connected AI client chooses the next step. Jarvisa handles screen capture and controls locally.*

## Cosa cambia nella beta 3

- **Una sola icona a riposo.** Le sessioni MCP inattive lasciano visibile soltanto il puntatore dell’app principale. Quando abiliti il controllo, ogni sessione attiva mostra il proprio indicatore STOP.
- **Jarvisa riconosce l’app in primo piano.** Chiedi *«Quale app è attiva?»*. Il client può leggere nome, identificativo e processo da `frontmost_app` senza acquisire lo schermo.
- **Il puntatore si sposta subito.** Per `mouse` con `action` uguale a `move`, puoi omettere `target_app` per seguire l’app attiva. Per un clic, un tasto o del testo serve l’identificativo esatto dell’app.
- **I comandi partono appena il bersaglio è pronto.** Il conto alla rovescia è stato rimosso. **Esc** e **STOP controllo** fermano le operazioni in corso. Gli eventi già consegnati restano validi. Le pause vocali dei profili sono indipendenti.

In una finestra di prova su Apple Silicon, **12 spostamenti** hanno impiegato una mediana di **10,72 ms** dal comando locale alla ricezione dell’evento, senza clic involontari. Il tempo di interpretazione della richiesta da parte dell’IA è escluso. [Misure e limiti della beta 3](docs/BETA-3.md)

## Prova della beta 2 su tre monitor

Durante una prova abbiamo chiesto a un assistente IA di completare una procedura su tre schermi. Gli abbiamo dato l’obiettivo e l’accesso a una sola app di prova. Dopo la prima pressione di **Verifica**, l’app ha spostato il comando all’estremità opposta della scrivania.

| Passaggio | Monitor | Che cosa è successo |
| --- | --- | --- |
| 1 · Avvia | Centrale | È comparso **Verifica** a sinistra. |
| 2 · Verifica | Sinistro | Il comando si è spostato a destra. |
| 3 · Verifica | Destro | È comparso **Conferma** a sinistra. |
| 4 · Conferma | Sinistro | Il client ha letto **Completato** su tutti e tre gli schermi. |

**18,2 secondi** dalla prima ispezione alla verifica finale in questa prova con IA. Le decisioni erano del modello esterno. Il client locale ha riletto i controlli dopo ogni passaggio e usato il riconoscimento del testo sulle immagini finali. In un test separato a regole fisse, i tempi sono scesi di circa il 65% rispetto alla beta 1 su due compiti specifici. [Metodo, tempi e limiti](docs/BETA-2.md#tempi-sul-banco-di-prova).

## Altre funzioni di Jarvisa Control

- **Più monitor in una richiesta.** `capture_displays` restituisce due o tre immagini aggiornate nell’ordine richiesto, con dimensioni e origine di ogni display. Richiede macOS 14 o successivo.
- **Pulsanti riconosciuti per nome.** `inspect_buttons` cerca i pulsanti nativi visibili dell’app in primo piano e indica su quale monitor si trovano.
- **Pressioni verificate.** Per le operazioni ordinarie e reversibili, `press_button` ricontrolla app, finestra, identità, nome e visibilità. Se il bersaglio cambia, il client deve ripetere l’ispezione.
- **Profili di risposta.** Scegli Generale, Studio oppure crea un profilo personale. I client compatibili possono adattare lingua, durata delle risposte, pausa di ascolto e modalità solo testo durante la riproduzione.
- **Plugin aggiornato.** Il catalogo comprende 12 strumenti. Il plugin locale mostra gli strumenti subito e avvia il server nativo alla prima chiamata.

<details>
<summary>Vedi il pannello dei profili con i valori predefiniti</summary>

![Profili di risposta di Jarvisa con Generale selezionato, lingua italiana, pausa di tre secondi e limite di dieci secondi](docs/profili.png)

</details>

## Prima prova senza muovere il mouse

1. [Installa l’app e collegala a un client MCP](INSTALLAZIONE.md). L’app è firmata localmente e priva di notarizzazione Apple. macOS può bloccarne l’apertura.
2. Chiedi al client *«Usa Jarvisa per dirmi quali monitor sono collegati. Lascia disattivato il controllo.»*
3. Apri una finestra di prova e chiedi *«Quali pulsanti riconosci nella finestra in primo piano? Limitati a elencarli.»*

Dopo un aggiornamento chiudi le vecchie sessioni e ricollega il client. Se usi il plugin, aggiornalo insieme all’app. Le beta 2 e 3 hanno entrambe 12 strumenti. Verifica che `get_status` includa il campo `frontmost_app`.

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

[Guida ai comandi della beta 3](docs/BETA-3.md) · [Configurazione MCP di esempio](MCP.example.json) · [Plugin locale](plugin-marketplace) · [Archivio 0.2.1](https://github.com/Krizar72/jarvisa-control/releases/tag/v0.2.1) · [Storia del prototipo](PROCESSO.md)

Progetto indipendente di **Krizar**, sviluppato con Codex. Skydive è il riferimento scelto per descrivere l’obiettivo del progetto. Jarvisa non è affiliata a OpenAI.
