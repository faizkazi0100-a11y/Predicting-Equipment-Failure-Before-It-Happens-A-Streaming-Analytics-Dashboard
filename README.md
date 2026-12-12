# Predictive Maintenance Dashboard with Real-Time Alerts

Streaming sensor data (Kafka) → feature engineering → Random Forest (24 h failure probability) → live dashboard + webhook/email alerts. Fully containerised.

**Quick start (no Docker, no Kafka):**
```bash
pip install -r requirements.txt
python -m pdm.train                    # trains model into ./models
python -m unittest discover -s tests   # 4 tests
python -m pdm.service                  # http://localhost:8000 (in-process simulator)
```
**Full stack:** `docker compose up --build` – see [RUNBOOK.md](RUNBOOK.md).

| Path | Role |
|---|---|
| `pdm/simulator.py` | degrading-machine generator: 5 sensors, dropouts, optional drift |
| `pdm/features.py` | rolling features (last/mean/std/delta), forward-fill – shared by train & serve |
| `pdm/train.py` | RandomForest pipeline (median imputer), machine-level holdout, metrics + drift baseline |
| `pdm/service.py` | Kafka/simulator ingestion, scoring, Flask API + dashboard |
| `pdm/alerting.py` | threshold + hysteresis + cooldown; log / webhook / email channels |
| `pdm/drift.py` | fleet-level sensor drift monitor |
| `pdm/producer.py` | Kafka producer |

Holdout results (unseen machines): see `models/metrics.json` after training (ROC-AUC ≈ 0.99, precision ≈ 0.93, recall ≈ 0.88 at 0.7).
