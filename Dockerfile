# Demo Tech Store: FastAPI + frozen E5 model + built React app in one image.
#   docker build -t demo-tech-store .
#   docker run --rm -p 8080:8000 --env-file .env -v demo-data:/data demo-tech-store

FROM node:22-alpine AS frontend
WORKDIR /build
COPY frontend/package.json frontend/package-lock.json ./
RUN npm ci
COPY frontend/ ./
RUN npm run build

FROM python:3.12-slim
ENV PYTHONUNBUFFERED=1 PIP_DEFAULT_TIMEOUT=120 PIP_RETRIES=10 PYTHONPATH=/app:/app/src \
    DEMO_DB_PATH=/data/demo_store.sqlite
WORKDIR /app

# CPU-only PyTorch. The default PyPI torch wheel also pulls ~3 GB of CUDA libraries that a
# CPU demo never uses (even on arm64). The pinned 2.11.0 is not on the CPU index, so the image
# uses 2.14.1+cpu; all other packages keep the pins from requirements.txt. The frozen train
# embedding bank is shipped as-is, so only query encodings come from this torch build.
# The pip cache mount lets a retry resume after a network failure.
COPY requirements.txt ./
RUN --mount=type=cache,target=/root/.cache/pip \
    pip install torch==2.14.1 --index-url https://download.pytorch.org/whl/cpu \
 && grep -v '^torch==' requirements.txt > requirements-docker.txt \
 && pip install -r requirements-docker.txt

COPY src/ src/
COPY backend/ backend/
COPY data/kb/ data/kb/
COPY reports/g3/frozen_bundle.json reports/g3/final_evaluation.json reports/g3/
COPY artifacts/g3/E5_classifier.joblib artifacts/g3/
COPY artifacts/g3/embeddings/train-8f3152cc757b8d47df54.npy artifacts/g3/embeddings/
COPY --from=frontend /build/dist frontend/dist

# Download only the pinned encoder files the demo needs (~90 MB), then prove they load offline.
# A full snapshot_download also fetches ONNX/OpenVINO/TF copies (~0.9 GB), and huggingface_hub
# refuses to reuse an incomplete snapshot offline, so load_encoder() reads INTENT_ENCODER_DIR.
RUN python -c "from huggingface_hub import snapshot_download; \
snapshot_download('sentence-transformers/all-MiniLM-L6-v2', revision='1110a243fdf4706b3f48f1d95db1a4f5529b4d41', \
local_dir='/opt/encoder', allow_patterns=['modules.json','config.json','config_sentence_transformers.json', \
'sentence_bert_config.json','tokenizer.json','tokenizer_config.json','special_tokens_map.json','vocab.txt', \
'1_Pooling/config.json','model.safetensors'])" \
 && INTENT_ENCODER_DIR=/opt/encoder HF_HUB_OFFLINE=1 python -c "from intent_support.experiments.g3_embedding import load_encoder; load_encoder()" \
 && useradd --create-home app && mkdir -p /data && chown app /data
ENV INTENT_ENCODER_DIR=/opt/encoder
ENV HF_HUB_OFFLINE=1
USER app
VOLUME /data
EXPOSE 8000
HEALTHCHECK --interval=30s --timeout=5s --start-period=60s \
  CMD python -c "import urllib.request,sys; sys.exit(0 if b'\"ready\":true' in urllib.request.urlopen('http://127.0.0.1:8000/api/health').read() else 1)"
CMD ["uvicorn", "backend.main:app", "--host", "0.0.0.0", "--port", "8000"]
