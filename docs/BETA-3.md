# Jarvisa Control 2.0 beta 3 · build 2004

[Release v2.0.0-beta.3](https://github.com/Krizar72/jarvisa-control/releases/tag/v2.0.0-beta.3) · [Installazione](../INSTALLAZIONE.md) · [English](ENGLISH.md) · [Prove precedenti](BETA-2.md)

## Come verificare l’app attiva

1. Con il controllo disattivato, chiedi al client di leggere `get_status` e `list_apps`.
2. Guarda `frontmost_app`. Contiene `name`, `bundle_id` e `pid`. L’elenco indica l’app attiva con `is_frontmost`. Se il campo vale `null`, rileggi lo stato prima di agire.
3. Passa a un’altra finestra e ripeti il controllo. Cambiando applicazione vedrai il nuovo processo. Più finestre della stessa app possono condividere il PID.
4. Verifica la barra dei menu. L’app principale mostra un puntatore. Ogni sessione MCP con controllo abilitato aggiunge un indicatore STOP temporaneo. Alla disattivazione l’indicatore scompare.

Il client deve abilitare esplicitamente il controllo con `enable_control`. I comandi partono appena il bersaglio supera i controlli. La pausa di ascolto dei profili vocali resta indipendente.

## Dal riconoscimento all’azione

| Comando | Comportamento |
| --- | --- |
| `mouse` con `action` uguale a `move` | Se ometti `target_app`, Jarvisa usa l’app attiva. Se lo specifichi, l’app deve essere già in primo piano. Lo spostamento mantiene il focus. Un trascinamento in corso blocca il movimento. |
| `mouse` con `click`, `double_click` o `right_click` | Serve il `bundle_id` esatto in `target_app`. Jarvisa controlla che il punto appartenga all’app. Usa le coordinate in punti relative al monitor scelto. |
| `inspect_buttons` e `press_button` | Per azioni ordinarie e reversibili usa il nome esatto e il riferimento monouso. Vale al massimo 12 secondi. Jarvisa ricontrolla l’elemento subito prima della pressione. |
| `type_text` e `press_key` | Serve un’app esplicita. Prima di scrivere controlla che sia selezionato il campo corretto. |
| `stop_control`, Esc e **STOP controllo** | Interrompono il lavoro ancora in corso. Un evento già ricevuto può aver cambiato la finestra o il documento. |

Verifica il risultato con una nuova lettura dopo ogni azione. Se un comando ha un esito incerto, evita di ripeterlo alla cieca. Lascia alla persona le conferme sensibili. Alcune finestre protette e alcuni controlli personalizzati possono risultare illeggibili.

## Tempi osservati su Apple Silicon

La finestra di prova ha registrato l’arrivo degli eventi. Il cronometro partiva all’invio del comando locale. Sono esclusi il riconoscimento vocale, la decisione dell’IA e il tempo di rete.

| Prova | Campioni | Tempo osservato |
| --- | ---: | ---: |
| Spostamento del puntatore | 12 | Mediana 10,72 ms, da 9,423 a 61,928 ms |
| Clic | 1 | 50,932 ms |
| Pressione di un pulsante nativo verificato | 1 | 94,051 ms |
| Tasto | 1 | 26,906 ms |

Il passaggio alla finestra di prova è stato riconosciuto correttamente. I 12 spostamenti non hanno generato clic. STOP ha interrotto una scrittura già iniziata. I risultati si riferiscono a un solo Mac e le singole misure possono variare. Il banco locale usato per misurare gli eventi era specifico di quel Mac. L’esecuzione su Intel resta da verificare.

Le verifiche hanno incluso 54 controlli di base, 32 controlli MCP, cinque fasi di prova del menu con quattro processi isolati e la prova del plugin locale. I comandi di compilazione e verifica sono nella [guida di installazione](../INSTALLAZIONE.md). I tempi della [beta 2](BETA-2.md) riguardano attività complete e hanno un metodo di misura diverso.
