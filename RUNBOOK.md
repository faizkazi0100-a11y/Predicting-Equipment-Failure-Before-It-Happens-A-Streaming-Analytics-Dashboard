# Runbook – Predictive Maintenance Pipeline

## Architecture
```
 producer (simulated 8 machines x 5 sensors, 1 tick = 1 simulated hour)
     │  JSON  (topic: sensor-readings, key = machine_id)
     ▼
   Kafka (KRaft, single broker)
     │
     ▼
 scorer: consumer → FeatureBuilder → RandomForest → Alerter ─► log / webhook / email
                     │ (rolling features, ffill)       │ hysteresis + cooldown
                     └──────► Flask: dashboard (/), /api/state, /api/score, /api/metrics, /healthz
 trainer (one-shot): simulates history → trains model → writes /models (shared volume)
```
Sensors: `temperature, vibration, pressure, rpm, current`. Label = failure within the next 24 ticks.

## 1. Deploy (Docker)
```bash
docker compose up --build -d
docker compose ps                    # kafka healthy, trainer exited 0, producer + scorer up
open http://localhost:8000           # dashboard
curl localhost:8000/healthz          # {"status":"ok","processed":N,...}
curl localhost:8000/api/metrics      # offline model quality (ROC-AUC, PR-AUC, precision/recall@0.7)
```
Startup order is enforced: `trainer` must finish before `scorer` starts; `kafka` must be healthy before `producer`/`scorer`.

## 2. Configure alerting (env vars, e.g. in a `.env` file next to docker-compose.yml)
| Var | Purpose | Default |
|---|---|---|
| `ALERT_THRESHOLD` | probability that fires an alert | 0.7 |
| `ALERT_CLEAR` | probability below which a machine re-arms | 0.5 |
| `ALERT_COOLDOWN` | ticks between repeat alerts while risk stays high | 12 |
| `ALERT_WEBHOOK_URL` | POST JSON (Slack/Teams/PagerDuty/webhook.site) | – |
| `SMTP_HOST/PORT/USER/PASS`, `ALERT_EMAIL_TO/FROM` | email via STARTTLS | – |

Every alert is also logged and appended to `/models/alerts.jsonl` (SMS: point the webhook at Twilio or an SNS bridge).
Test quickly: `ALERT_WEBHOOK_URL=https://webhook.site/<id> docker compose up -d scorer`.

## 3. Demo drift and robustness
* Sensor drift: `DRIFT_DEMO=1 docker compose up -d producer` → pressure slowly drifts; the dashboard "Sensor drift" panel flags it (>0.75σ vs training baseline).
* Missing data: `MISSING_RATE=0.2` randomly drops 20 % of readings; features are forward-filled, never-seen sensors are median-imputed.
* High velocity: `TICK_SECONDS=0.05 N_MACHINES=200` (scoring is ~1 ms per reading; scale by running more consumers with partitions + a shared state store if you outgrow one process).

## 4. Operate
| Task | Command |
|---|---|
| Logs | `docker compose logs -f scorer producer` |
| Retrain | `docker compose run --rm trainer && docker compose restart scorer` |
| Stop / wipe | `docker compose down` / `docker compose down -v` |
| Ad-hoc scoring | `curl -XPOST localhost:8000/api/score -H 'content-type: application/json' -d '{"readings":[{"tick":1,"temperature":95,"vibration":5.2,"pressure":90,"rpm":1400,"current":15.5}]}'` |

## 5. Troubleshooting
* **Dashboard shows "connecting"/empty** – producer not running or Kafka unhealthy: `docker compose ps`, `logs kafka`.
* **scorer exits "Model not found"** – trainer failed: `docker compose logs trainer`.
* **No alerts** – machines may all be healthy; lower `ALERT_THRESHOLD` or wait (machines fail every ~180-320 ticks).
* **Webhook errors** – logged as `alert channel webhook_channel failed`; other channels are unaffected.

## 6. Production hardening notes
Replace the simulator with real producers (same JSON schema); run Kafka with ≥3 brokers and replication 3; persist scorer state (e.g. Redis) before running several replicas; train on real labelled history with time-based splits and monitor precision/recall + drift; add auth/TLS in front of the dashboard.
