# Teardown di un loop autonomo basato su cron (peer128, 2027-01-01)

Contesto: Fausto chiede di smantellare il loop di review Rebar G0 ("non sono più
interessato a quello sviluppo al momento"). Il loop era già morto da 20h per
`drift_skip`. Procedura eseguita e verificata.

## 1. Inventario: quali job sono del loop

`cronjob action=list` mostra nome/schedule/state ma non il prompt. La mappa
completa sta in `~/.hermes/cron/jobs.json`:

```python
import json
d = json.load(open('/Users/fausto/.hermes/cron/jobs.json'))
print(len(d['jobs']))                       # lista, NON dict
for j in d['jobs']:
    txt = (j.get('prompt') or '') + ' ' + str(j.get('script'))
    print(j['id'], j['name'], j.get('state'), txt.lower().count('rebar'))
```

- chiave primaria del job in jobs.json: **`id`** (non `job_id` — quello è il nome
  usato dal tool `cronjob` e dalla tabella `executions`).
- Il loop Rebar aveva 4 job: 1 attivo (`rebar-g0-review-peer128`, cadenza 2h) e
  3 paused (`watchdog-libero-mail-review`, `ripescatore-watchdog-rebar`,
  `human-mail-dispatch`). Un loop "morto" può lasciare in giro job paused: vanno
  inclusi nello smantellamento, altrimenti restano a sparare/riarmare.

## 2. Conferma prima di rimuovere

Rimozione = distruttiva (irreversibile via tool; il backup notturno di
`~/.hermes` è l'unica rete). Fausto vuole la domanda esplicita con le opzioni di
scope, non una rimozione a sorpresa. Opzioni proposte con `clarify`:

1. rimuovi tutti i job del loop + manda HMP di stand-down al peer;
2. rimuovi solo i job, nessun messaggio;
3. rimuovi solo il job attivo, lascia i paused.

Scelta: 1.

## 3. Rimozione

`cronjob action=remove job_id=<id>` per ciascuno (in parallelo, sono
indipendenti). Verifica: `len(jobs.json['jobs'])` cala di 4 (10 → 6).

**Cosa NON cancellare:** artefatti su disco (ledger, `~/.hermes/scripts/*.sh`,
log in `~/.hermes/cron/output/<job_id>/`, processed-list in `~/.hermes/data/`).
Lo si dichiara esplicitamente all'utente: "smantello i job, non tocco altro".

## 4. HMP di stand-down al peer — verifica di consegna

Formato `/hmp/send` (POST al gateway del TARGET):

```bash
curl -s -m 20 -w "\nHTTP:%{http_code}\n" -X POST http://<ip-peer>:18643/hmp/send \
 -H "Content-Type: application/json" \
 -d '{"hmp_version":"1.0","message_id":"peer128-loop-standdown-<ts>","from":"peer128","to":"peer136","type":"request","timeout":300,"payload":{"text":"<max 2048 chars>"}}'
```

- Il messaggio va scritto in modo chiuso: chi sei, cosa cambia, cosa NON deve
  fare il peer (non attendere altri verdetti / non aprire nuovi step).
- **HTTP 000 = peer non raggiungibile**, messaggio non recapitato. Diagnosi in
  un colpo: `ping -c 2 <ip>`, `arp -a | grep <ip>` (un MAC `(incomplete)` = host
  proprio offline sulla LAN), `nc -z -G 5 <ip> 18643`, `/hmp/health`.
- Nel plugin HMP **non c'è outbox di ritentativi verso l'esterno**: `queue` /
  `dequeue` in `core.py` gestiscono solo i messaggi *in ingresso* locali. Se il
  peer è offline il messaggio è perso e va ritentato (a mano o con un cron di
  retry).
- Riportare l'esito reale a Fausto: "job rimossi ✓, HMP non recapitato ✗" e
  proporre il retry, senza fingere che l'invio sia riuscito.
