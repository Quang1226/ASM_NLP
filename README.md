# Intent-Aware Customer Support Chatbot

Course project for Natural Language Processing (HCMUT, Semester I 2026–2027). Student: Phạm Duy Quang (2352975).

The project classifies English customer-support requests into 27 intents and compares five text-representation and classifier combinations. The selected model runs in a local chatbot demo for a simulated tech store. The demo answers from a reviewed knowledge base and performs no real order, payment, or account operation.

- **Report (PDF):** [`reports/g5/latex/main.pdf`](reports/g5/latex/main.pdf) (LaTeX source in [`reports/g5/latex/`](reports/g5/latex/))
- **Demo video:** <https://drive.google.com/file/d/1ZOzgfTBxBBnET1LVY2AiR2vTBTcOXp8U/view?usp=sharing>
- **Step-by-step run guide (macOS and Windows):** [`docs/RUN_GUIDE.md`](docs/RUN_GUIDE.md)

## Results

All five experiments use the same frozen train/validation split. The model was chosen on validation macro-F1, then frozen before the test set was opened once.

| Model | Representation and classifier | Validation macro-F1 |
| --- | --- | ---: |
| E1 | Bag-of-Words + Logistic Regression | 0.980507 |
| E2 | Bag-of-Words + Linear SVM | 0.982836 |
| E3 | TF-IDF + Logistic Regression | 0.984594 |
| E4 | TF-IDF + Linear SVM | 0.984585 |
| **E5** | **Frozen `all-MiniLM-L6-v2` sentence embeddings + Logistic Regression** | **0.989829** |

The selected E5 model reaches test accuracy **0.988106** and macro-F1 **0.985686** on 3,447 held-out Bitext requests. On the 22-case final challenge set it predicts the correct intent for 11 of 14 in-scope requests and chooses the expected chatbot action for 13 of 22. The report discusses these limits, the confusion matrix, and the errors in detail.

## Quick start: run the demo with Docker

No API key is needed. Requirements: Docker Desktop, about 6 GB of free disk space, and internet access for the first build.

```bash
git clone https://github.com/Quang1226/ASM_NLP.git
cd ASM_NLP
cp .env.example .env          # Windows PowerShell: Copy-Item .env.example .env
docker compose up --build
```

The first build takes about 5–15 minutes. Then open:

- Store and chat: <http://localhost:8080>
- Admin workspace: <http://localhost:8080/admin> (log in with the username and password you put in `.env`)
- Health check: <http://localhost:8080/api/health> (should show `"ready": true`)

To run without Docker, see Option B in [`docs/RUN_GUIDE.md`](docs/RUN_GUIDE.md).

### Try these messages

Open the chat widget and send:

| Message | Expected action |
| --- | --- |
| What shipping options do you offer for a graphics card? | `guide` (answer from the knowledge base) |
| My laptop order says pending. What does that mean? | `clarify` (ask a follow-up question) |
| Explain the causes of the French Revolution. | `scope boundary` (out of scope) |
| I want to talk to a real support person about my damaged graphics card. | `handoff` (contact form) |

The bug icon in the widget header shows the predicted intent, the route, and the two scores behind each decision.

## Reproduce the experiments

Use Python 3.12. Run every command from the project root. On Windows, replace `.venv/bin/python` with `.venv\Scripts\python`. The first run needs internet access to download the dataset, the NLTK resources, and the sentence encoder.

```bash
python3.12 -m venv .venv
.venv/bin/python -m pip install -r requirements.txt
.venv/bin/python -m pip install --no-deps -e .

.venv/bin/python scripts/setup_nltk_data.py         # WordNet and POS tagger, checksum-verified
.venv/bin/python scripts/fetch_data.py              # pinned Bitext CSV, SHA-256 verified
.venv/bin/python scripts/audit_data.py              # data audit
.venv/bin/python scripts/split_data.py              # deduplicated train/validation/test split
.venv/bin/python scripts/audit_split_similarity.py  # near-duplicate check across splits
.venv/bin/python scripts/audit_challenge.py         # challenge-set audit
.venv/bin/python scripts/audit_data.py              # refresh the post-split summary
.venv/bin/python scripts/train_g2.py                # E1–E4 and the preprocessing ablation
.venv/bin/python scripts/restore_frozen_model.py    # check the frozen E5 model files
```

- `train_g2.py` trains E1–E4, chooses `C` from {0.1, 1, 10} on validation, and writes results to `reports/g2/`.
- The frozen E5 model files are committed in `artifacts/g3/`. `restore_frozen_model.py` checks their SHA-256 values and rebuilds them only if they are missing or changed.
- E5 was trained with `scripts/train_e5.py`, frozen with `scripts/freeze_g3.py`, and evaluated once with `scripts/evaluate_g3_final.py`. These scripts refuse to overwrite the frozen model and the one-time test results, so do not rerun them.

Run the tests:

```bash
.venv/bin/python -m pip install "pytest>=8,<10"
.venv/bin/python -m pytest -q
```

## Project layout

| Path | Contents |
| --- | --- |
| `src/intent_support/` | Preprocessing, features, models, and evaluation code |
| `scripts/` | Command-line steps for data preparation, training, and evaluation |
| `data/kb/` | Store knowledge base: one approved answer per intent and four fallback replies |
| `data/challenge/` | Hand-reviewed challenge set (44 requests) and its manifest |
| `artifacts/g3/` | Frozen E5 classifier and training embedding bank used by the demo |
| `reports/` | Data audit, split reports, experiment results (`g2/`, `g3/`), demo notes (`g4/`), and the final report (`g5/`) |
| `backend/` | FastAPI service: predict → decide → retrieve → respond |
| `frontend/` | React storefront, chat widget, and admin workspace |
| `docs/` | Run guide, data preparation notes, and the code-reuse record |

The downloaded CSV (`data/raw/`) and the split files (`data/processed/`) are created by the scripts and are not stored in Git.

## Data, model, and reused code

- **Dataset:** [Bitext Customer Support LLM Chatbot Training Dataset](https://huggingface.co/datasets/bitext/Bitext-customer-support-llm-chatbot-training-dataset), revision `430d1a89bd93bd1fa23c16f29dd53e73f0087443`, license CDLA-Sharing-1.0 as listed by the publisher. It is hybrid synthetic. Only the `instruction` column is used as input; its `response` column is not used as a feature or as store policy.
- **Encoder:** [`sentence-transformers/all-MiniLM-L6-v2`](https://huggingface.co/sentence-transformers/all-MiniLM-L6-v2), revision `1110a243fdf4706b3f48f1d95db1a4f5529b4d41`, Apache-2.0. It is used frozen, without fine-tuning.
- **Earlier work:** the chat widget and admin functions recreate the behavior of an earlier chatbot project. No code, database, or asset from that project was copied; [`docs/planning/CODE_REUSE_G4.md`](docs/planning/CODE_REUSE_G4.md) lists what was inspected and what replaced it.

## Limitations

- Bitext is synthetic and repeats templates, so test scores are an internal benchmark, not production performance.
- The challenge set is small (22 final cases) and not fully blind; the report explains why.
- Four rule-based product rules in `backend/service.py` run after the model in the demo. They were added after the final evaluation and are not part of any reported metric.
- The demo stores chats and consented contact details in a local SQLite file (`data/demo/demo_store.sqlite`). It has no production deployment or retention policy.
