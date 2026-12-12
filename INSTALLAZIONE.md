# Jarvisa Control per macOS · pacchetto 0.2.1

## Quale versione contiene lo ZIP

Il pacchetto del 12 dicembre 2026 usa il numero del plugin. In `App/` è inclusa la copia universale dell’app in uso, versione **0.2, build 2**, con firma ad hoc e senza notarizzazione. macOS 13 o successivo, Intel o Apple Silicon. Le prove di esecuzione di dicembre sono state eseguite su Intel. Le prove descritte in PROCESSO.md, VERIFICA.md e RISULTATI.json riguardano il pacchetto di ottobre.

I sorgenti Swift più recenti includono anche modifiche successive all’eseguibile distribuito. La versione ricompilata parte con la finestra nascosta, accetta `--show-window` e, fuori dalla modalità MCP, scrive i messaggi di stato in `~/Library/Logs/JarvisaControl/snapshot-status.log`. Tieni privato questo registro. L’app precompilata e quella ricompilata hanno lo stesso identificativo. Usane una sola alla volta.

## Installazione

1. Scarica lo ZIP completo e il file .sha256 collegati nel README. Nella cartella dei download esegui `shasum -a 256 -c Jarvisa-Control-0.2.1-completo-2026-12-12.zip.sha256`. Dopo l’estrazione verifica anche `shasum -a 256 -c CHECKSUMS.sha256` dalla cartella estratta.
2. Copia `App/Jarvisa Control.app` in `~/Applications/`. Se preferisci compilare, installa gli strumenti da riga di comando di Apple, esegui `bash ./build.sh universal` e usa l’app in `dist/`. Il normale ZIP del codice sorgente di GitHub contiene i sorgenti e la cartella downloads. L’app pronta si trova nel pacchetto completo.
3. Avvia l’app e concedi solo i permessi necessari. Registrazione schermo serve per le acquisizioni. Accessibilità serve per mouse, tastiera e incolla nella chat. Per lo snapshot usa Control + Opzione + Comando + S. L’immagine sostituisce gli appunti. Controlla la conversazione e l’immagine prima di inviarla.
4. Per il plugin locale verifica la disponibilità di `/usr/bin/ruby` e usa i comandi seguenti dalla cartella estratta. Se il marketplace jarvisa-local è già configurato, controlla il suo percorso prima di aggiungerlo. Un marketplace personale può contenere altri plugin.

```sh
codex plugin marketplace add ./plugin-marketplace --json
codex plugin add jarvisa-control@jarvisa-local --json
codex plugin list --marketplace jarvisa-local --json
```

5. In una nuova chat prova `get_status` e `list_apps`. Il plugin usa il catalogo locale per elencare gli strumenti. Alla prima chiamata avvia il server nativo. Per usare un’altra copia dell’app imposta `JARVISA_APP_PATH` nell’ambiente del client. Il controllo parte disattivato. Per una prova di input usa un documento vuoto, verifica la destinazione e termina con STOP.
6. Il collegamento a ChatGPT tramite tunnel è facoltativo. Installa il client ufficiale separatamente, crea un tunnel personale e avvia `bash ./scripts/connect-chatgpt.sh` da Terminale. Inserisci ID e credenziale runtime solo sul tuo Mac. Segui le indicazioni nel README.

## Avvio al login facoltativo

Il file `scripts/it.krizar.jarvisa-snapshot.plist.example` riproduce la configurazione di avvio dell’app, senza percorsi personali. Non viene installato automaticamente. Per adattarlo sostituisci ogni `__HOME__` con il percorso assoluto della tua cartella utente e crea la cartella `~/Library/Logs/JarvisaControl`. Il modello usa KeepAlive, quindi launchd riavvia l’app anche dopo Esci finché il servizio è abilitato. Il tunnel è separato.

## Verifiche locali

```sh
bash ./test.sh
python3 Tests/lazy_mcp.py
```

La seconda prova usa l’app del pacchetto. Per provare una nuova compilazione esegui `python3 Tests/lazy_mcp.py --app "dist/Jarvisa Control.app"`. Controlla la scoperta senza eseguibile, il catalogo dei nove strumenti, due letture dello stato e l’uscita alla chiusura del canale. Non richiede catture o input. Il test separato `Tests/mcp_smoke.py` acquisisce invece lo schermo e può generare dati privati.

Il pacchetto non distribuisce chiavi, ID di tunnel, configurazioni personali, plugin estranei, log, schermate o il client di terzi.
