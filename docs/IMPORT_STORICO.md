# Import dello storico da CSV

Dalla versione web (quella che gira sul tablet del locale nel browser) si può caricare lo storico dei mad dog contati prima che il log esistesse. Pannello impostazioni → **Importa storico (CSV)** → scegliere il file → leggere il riepilogo → **Importa**. Alla fine la pagina si ricarica da sola.

La voce compare solo dove il log lo permette (la versione web). Sull'app Android non c'è.

## Il formato

Un file di testo CSV, una riga per mad dog, oppure per un gruppo di mad dog nello stesso minuto:

```
data;ora;quanti
21/11/2026;21:05;1
21/11/2026;23:15;3
22/11/2026;00:40;1
```

- **data**: `GG/MM/AAAA` (vanno bene anche `GG-MM-AAAA`, `GG.MM.AAAA` e `AAAA-MM-GG`).
- **ora**: `HH:MM` o `HH:MM:SS`. Data e ora possono stare anche nella stessa cella (`21/11/2026 23:15`), come quando Excel esporta una colonna data/ora.
- **quanti**: facoltativo; se manca vale 1. Deve essere almeno 1.
- Separatore `;` (quello di Excel in italiano), `,` o tabulazione. L'intestazione è facoltativa.

Da Excel: *File → Salva con nome → CSV (delimitato dal separatore di elenco)*.

Un modello è in [esempio_storico.csv](esempio_storico.csv): i numeri sono finti, va riempito coi dati veri prima di importarlo.

## Le regole

- **Il totale sul contatore non cambia.** I mad dog importati ci sono già dentro: l'import aggiunge i tap allo storico e un adjust di segno opposto, così la somma del log resta uguale al totale.
- **La serata va da mezzogiorno a mezzogiorno.** Un tap alle 00:40 del 22/11 appartiene alla serata del 21/11.
- **Le serate già presenti nello storico si saltano.** Un import ripetuto non conta due volte; le serate che il tablet ha già registrato restano com'erano. Questo vale anche per la serata record e per quella in corso il giorno dell'aggiornamento, che entrano nello storico da sole.
- **Stasera e il futuro non si importano**: la serata in corso la conta il tablet dal vivo.
- Le righe illeggibili si saltano; il riepilogo dice quante sono e qual è la prima.

Codice: `lib/data/csv_import.dart` (lettura e piano, funzioni pure), `lib/data/prefs_tap_log.dart` (scrittura), `lib/ui/settings_panel.dart` (la voce).
