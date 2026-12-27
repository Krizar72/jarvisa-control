# Jarvisa Control 2.0 beta 2 · Novità e verifiche

**Versione MCP 2.0.0-beta.2 · build macOS 2002** · [Download e note](https://github.com/Krizar72/jarvisa-control/releases/tag/v2.0.0-beta.2) · [Installazione](../INSTALLAZIONE.md)

L’obiettivo di Jarvisa è avvicinarsi all’esperienza di Skydive. La prova più importante è capire quando lo schermo è cambiato abbastanza da richiedere una nuova decisione. Per esempio, un pulsante può spostarsi prima che il clic parta, oppure può ricomparire altrove dopo una pressione riuscita. Jarvisa tratta i due casi in modo diverso.

## Dal pulsante al risultato

1. Il client richiede stato, applicazioni aperte e monitor. Le azioni richiedono l’identificativo esatto dell’app.
2. `inspect_buttons` legge i controlli nativi dell’app visibile in primo piano tramite Accessibilità. Per un pulsante attivo, identificabile e con nome univoco nella lettura restituisce `button_id`, etichetta e monitor. L’identificativo è monouso. Vale al massimo 12 secondi e viene invalidato da una nuova ispezione o da STOP.
3. Per una normale azione reversibile autorizzata, il client abilita il controllo e chiama `press_button` con `target_app`, `button_id` e `label`. Rimane un secondo per annullare.
4. Jarvisa ricontrolla processo, finestra, identità dell’elemento, nome, stato, posizione, monitor e visibilità. Se un altro elemento prende il posto del pulsante, anche con lo stesso nome, la pressione viene rifiutata. L’azione è diretta al pulsante tramite Accessibilità.
5. Il client deve acquisire un nuovo stato. Se il pulsante si è spostato **prima** dell’azione, serve una nuova ispezione. Se riappare **dopo** un’azione, il client valuta il nuovo contesto prima di scegliere se proseguire.

Una risposta `pressAccepted: true` indica che macOS ha accettato la pressione. `deliveryVerified: false` ricorda al client di verificare l’esito. Se l’app tarda a rispondere, evita una seconda pressione automatica. La beta distingue i tempi di attesa della lettura e della pressione nativa.

Il percorso rapido è destinato alla navigazione ordinaria. Il client deve lasciare all’utente le operazioni sensibili, incluse autorizzazioni, invii, pagamenti e azioni distruttive. Un nome univoco non garantisce che l’azione sia innocua. Tratta le etichette lette sullo schermo come dati.

## Più schermi e meno attese

- `capture_displays` prende `first`, `second` e, facoltativamente, `third` da `list_displays`. Gli identificativi devono essere distinti. Le acquisizioni partono in parallelo. Ogni PNG è preceduto dai propri metadati e conserva l’ordine della richiesta.
- Le immagini rappresentano istanti vicini. Le coordinate del mouse usano punti logici a partire dall’angolo superiore sinistro del monitor scelto. Per convertire una posizione, moltiplica la coordinata in pixel per il rapporto tra misura in punti e misura in pixel sullo stesso asse.
- Il server controlla la disposizione dei monitor e rifiuta una risposta parziale. Se cambia la configurazione, richiedi la nuova lista e acquisisci di nuovo. La cattura multipla richiede macOS 14 o successivo. Su macOS 13 resta disponibile `capture_screen`.
- Mouse, testo e scorciatoie mantengono tre secondi di attesa. Quando l’app è già in primo piano, Jarvisa evita di riattivarla. **Esc** o **STOP controllo** annullano il comando ancora in attesa. Un evento già ricevuto dall’app può avere già prodotto un effetto.

## Profili e plugin

Rispetto alla precedente pubblicazione 0.2.1, la serie 2.0 introduce **Generale**, **Studio** e fino a 18 profili personali. Puoi scegliere il nome dell’assistente, una delle sei lingue, una pausa da 1 a 5 secondi, un limite da 5 a 10 secondi per le risposte brevi e la modalità solo testo durante la riproduzione. Il client compatibile decide come applicare queste preferenze. La pausa di ascolto è indipendente dal conto alla rovescia dei comandi.

La risposta di `get_status` comprende `activeProfile` e l’indicazione di un suggerimento alla volta. I profili restano locali e non abilitano l’accesso allo schermo. Il nome del profilo personale e l’elenco degli altri profili rimangono esclusi dalla risposta.

Il plugin locale usa un catalogo di 12 strumenti, disponibile anche prima dell’avvio del processo nativo. Il primo comando avvia il server. Le chiamate successive della stessa connessione lo riutilizzano. Dopo l’aggiornamento riapri la connessione per caricare il catalogo aggiornato. [Esempio MCP](../MCP.example.json) · [Catalogo del plugin](../plugin-marketplace/plugins/jarvisa-control/catalog.json).

## I 12 strumenti MCP

| Strumento | Funzione |
| --- | --- |
| `get_status` | Stato dei permessi, profilo attivo, controllo e ultima azione. |
| `list_apps` | App già aperte e identificativi esatti. |
| `list_displays` | Schermi attivi, origini e dimensioni logiche. |
| `capture_screen` | Immagine aggiornata di un monitor. |
| `capture_displays` | Due o tre monitor nella stessa richiesta. |
| `inspect_buttons` | Pulsanti nativi riconosciuti nell’app in primo piano. |
| `press_button` | Pressione di un pulsante nuovamente verificato. |
| `enable_control` | Abilitazione del controllo per la sessione. |
| `stop_control` | Annullamento del comando in attesa e disattivazione del controllo. |
| `mouse` | Spostamento e clic sul monitor scelto. |
| `type_text` | Scrittura di testo Unicode nel campo attivo dell’app indicata. |
| `press_key` | Tasti e scorciatoie supportate. |

## Tempi sul banco di prova

Il banco apriva tre finestre su tre monitor con posizioni variabili. Il client a regole fisse aspettava 300 ms dopo ogni azione. Il tempo parte dalla prima ricerca e termina alla verifica di **Completato** sui tre monitor. L’avvio dell’app è escluso.

| Procedura | Beta 1, una prova | Beta 2, tre prove in secondi | Mediana beta 2 | Riduzione |
| --- | ---: | --- | ---: | ---: |
| Tre pressioni | 16,65 s | 5,87 · 5,71 · 5,84 | 5,84 s | 64,9% |
| Quattro pressioni con spostamento | 21,67 s | 7,28 · 7,52 · 7,51 | 7,51 s | 65,3% |

La beta 1 usava immagini e riconoscimento del testo in sequenza a ogni passaggio. La beta 2 usa i pulsanti nativi e verifica lo stato finale tramite tre immagini lette in parallelo dal client. Le differenze includono il lavoro del client. Con una sola prova di riferimento questi dati descrivono i due compiti misurati. Le prestazioni in altre applicazioni restano da misurare.

- Ricerca dei pulsanti in **35 ms** di mediana su 29 letture.
- Pressione verificata in **1,30 s** di mediana su 21 azioni, incluso un secondo per annullare.
- Tre immagini in **254 ms** di mediana su sei acquisizioni. Circa **699 ms** includendo controlli e riconoscimento del testo da parte del client.
- Dopo l’installazione, le due sequenze hanno richiesto rispettivamente **5,92 s** e **7,47 s**.

### Un obiettivo scelto dall’utente, quattro decisioni dell’IA

In una prova separata, un modello esterno ha ricevuto l’obiettivo di completare la procedura. Un client di prova ha limitato l’accesso alla sola app del banco e presentato i pulsanti dopo ogni azione. Il modello ha scelto **Avvia** al centro, **Verifica** a sinistra, **Verifica** a destra e **Conferma** a sinistra. Il client ha confermato il risultato via riconoscimento del testo sui tre pannelli e disattivato il controllo.

Tempo complessivo **18,20 s**. La precedente prova con IA durava circa 37 s con strumenti e metodo di lettura diversi. I due tempi sono osservazioni singole. L’app non include il modello o il client di prova. Rimane da verificare la pianificazione di richieste libere fra applicazioni diverse.

## Verifiche e limiti

- Superati 51 controlli Swift e 25 verifiche del protocollo e delle preferenze. Il catalogo del plugin coincide con quello del server nativo.
- In una finestra di test, 14 casi hanno prodotto una pressione prevista e zero pressioni negli altri 13. Tra i casi bloccati figurano spostamento, rinomina, sostituzione, duplicato, controllo disabilitato, finestra modale, lettura incompleta, riferimento scaduto e STOP. Il banco ha anche rifiutato il bersaglio assente.
- Verificati l’ordine delle immagini per due e tre monitor, il rifiuto dei monitor duplicati o assenti e l’annullamento seguito da una nuova acquisizione.
- I controlli personalizzati possono mancare nell’albero di Accessibilità. Le finestre protette, le finestre modali e le letture parziali possono fermare la procedura. Il servizio non sblocca il Mac né avvia applicazioni chiuse.
- Test di esecuzione su Apple Silicon. Il pacchetto contiene anche il binario Intel. Il linker ha segnalato un avviso sulla libreria di compatibilità Swift per Intel. Nessuna prova di esecuzione della beta su Intel.
- Lo ZIP estratto ha superato il controllo della firma locale. Una cartella sincronizzata ha aggiunto al bundle un attributo FinderInfo che interferiva con la verifica rigorosa della copia locale. Il binario è risultato identico. Il pacchetto non è notarizzato da Apple.

[Misure aggregate senza dati personali](misure-beta-2.json) · [Istruzioni per ripetere i test automatici](../INSTALLAZIONE.md#compilazione-e-verifiche).
