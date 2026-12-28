# Installare Jarvisa Control 2.0 beta 3

L’app richiede macOS 13 o successivo. Per catturare due o tre monitor in una richiesta serve macOS 14 o successivo. Il pacchetto contiene un eseguibile universale. Questa beta è stata provata su Apple Silicon. L’esecuzione su Intel è ancora da verificare.

## 1. Scarica e verifica

Scarica lo [ZIP di Jarvisa Control 2.0.0-beta.3](https://github.com/Krizar72/jarvisa-control/releases/download/v2.0.0-beta.3/Jarvisa-Control-2.0.0-beta.3-macOS-universal.zip) e il [file di verifica](https://github.com/Krizar72/jarvisa-control/releases/download/v2.0.0-beta.3/Jarvisa-Control-2.0.0-beta.3-macOS-universal.zip.sha256) dalla [release v2.0.0-beta.3](https://github.com/Krizar72/jarvisa-control/releases/tag/v2.0.0-beta.3).

Per controllare il download, nella cartella che contiene entrambi i file esegui

```sh
shasum -a 256 -c Jarvisa-Control-2.0.0-beta.3-macOS-universal.zip.sha256
```

Procedi solo se il nome del file è seguito da `OK`. L’impronta permette di confrontare i file. L’app ha una firma locale ad hoc e manca la notarizzazione Apple. Se macOS blocca la copia scaricata, puoi compilare dai sorgenti dopo averli esaminati. Lascia attive le protezioni di sistema.

## 2. Apri l’app

1. Estrai lo ZIP. Troverai **Jarvisa Control.app**, **LEGGIMI.txt** e **MCP.example.json**.
2. Se usi una versione precedente, chiudi le sue sessioni MCP, esci dall’app e conservane una copia prima di sostituirla.
3. Copia l’app in **Applicazioni** e aprila. La finestra inizialmente resta nascosta.
4. Nella barra dei menu scegli l’icona del puntatore e poi **Mostra Jarvisa Control**.
5. In **Profili** scegli **Generale** per cominciare. I profili regolano le risposte dei client compatibili. Il controllo rimane disattivato.

Per le acquisizioni serve il permesso di registrazione dello schermo. Per mouse, tastiera e lettura dei controlli serve Accessibilità. La navigazione per pulsante verifica anche il permesso schermo. Autorizza solo i componenti che riconosci. Dopo un aggiornamento macOS può richiedere di confermare nuovamente i permessi.

## 3. Scegli un collegamento

### Client MCP diretto

Apri [MCP.example.json](MCP.example.json) e integra la voce `jarvisa-control` nella configurazione del tuo client, conservando le altre voci. L’esempio avvia l’eseguibile con `--mcp` da `/Applications/Jarvisa Control.app`. Se usi un’altra cartella imposta il percorso assoluto corretto.

### Plugin locale di Codex

Il plugin è nel repository. Dalla radice dei sorgenti, se il client Codex supporta i plugin locali e il Mac dispone di `/usr/bin/ruby`, usa i comandi seguenti. Se hai già configurato il marketplace `jarvisa-local`, controlla il suo percorso prima di aggiungerlo.

```sh
codex plugin marketplace add ./plugin-marketplace --json
codex plugin add jarvisa-control@jarvisa-local --json
codex plugin list --marketplace jarvisa-local --json
```

Aggiorna app e plugin alla stessa versione. Il plugin usa il catalogo incluso, poi avvia il server alla prima chiamata. Cerca prima in `/Applications` e poi in `~/Applications`. La variabile `JARVISA_APP_PATH` permette di indicare una copia diversa. Scegli un solo collegamento per evitare sessioni duplicate.

### Verifica della connessione

Apri una nuova sessione. Chiedi al client di leggere `get_status`, `list_apps` e `list_displays`, lasciando spento il controllo. Controlla che `frontmost_app` compaia nei primi due risultati. Passa a un’altra app e ripeti la lettura. Il campo può valere `null` se macOS non identifica alcuna app attiva.

Le beta 2 e 3 includono entrambe 12 strumenti. Se il catalogo descrive ancora il conto alla rovescia, verifica il percorso dell’app, aggiorna il plugin e riapri la connessione. Se vedi più icone del puntatore a riposo, controlla che siano chiuse tutte le copie precedenti.

**Prima di abilitare il controllo**, considera che i comandi partono subito dopo le verifiche. Esc e STOP interrompono il lavoro ancora in corso. Non annullano un clic già consegnato. [Guida ai comandi e alle prove](docs/BETA-3.md)

## Snapshot e dati locali

Con l’app aperta, **Control + Opzione + Comando + S** acquisisce lo schermo selezionato, sostituisce gli appunti e prova a incollare l’immagine nella conversazione attiva dell’app ChatGPT. Controlla immagine e destinazione prima di inviare. Se il campo non è riconosciuto, l’immagine resta negli appunti. **Salva PNG** effettua invece un salvataggio manuale.

I profili vengono conservati in `~/Library/Application Support/Jarvisa Control/profiles-v2.json`. Il client riceve le preferenze attive senza l’elenco degli altri profili. Tieni privato il registro locale `~/Library/Logs/JarvisaControl/snapshot-status.log`. Controlla le impostazioni del client prima di affidargli immagini o testo.

## Compilazione e verifiche

Dal repository, con gli strumenti da riga di comando di Apple e Python 3 disponibili, esegui

```sh
bash ./build.sh universal
bash ./test.sh
python3 Tests/mcp_smoke.py --profiles-only --app "dist/Jarvisa Control.app"
python3 Tests/lazy_mcp.py --app "dist/Jarvisa Control.app"
```

L’ultimo test richiede Ruby. Queste verifiche non acquisiscono lo schermo e non inviano input. Il test `mcp_smoke.py` **senza** `--profiles-only` tenta una cattura reale e può salvare schermate, elenco delle applicazioni e altri dati locali. Con `--live-input` può anche pilotare TextEdit. Evita di condividere le cartelle di verifica.

## Componenti facoltativi per installazioni esistenti

- Gli script di collegamento remoto in [scripts](scripts) richiedono un client di tunnel configurato separatamente. La beta è stata verificata in locale. Le credenziali e l’identificativo del tunnel devono restare privati.
- [Il modello di avvio al login](scripts/it.krizar.jarvisa-snapshot.plist.example) punta all’app in `/Applications`. Prima di usarlo adatta il percorso dell’app e sostituisci `__HOME__` con il percorso assoluto della tua cartella utente. Crea la cartella `~/Library/Logs/JarvisaControl`. Il modello usa KeepAlive, quindi può riaprire l’app anche dopo **Esci**. Il pacchetto non lo installa automaticamente.
