FROM python:3.12-slim
ENV PYTHONUNBUFFERED=1 PIP_NO_CACHE_DIR=1 MODEL_DIR=/models
WORKDIR /app
COPY requirements.txt .
RUN pip install -r requirements.txt && useradd -m app && mkdir /models && chown app /models
COPY pdm ./pdm
USER app
EXPOSE 8000
# default: scoring service + dashboard (single worker: state lives in-process)
CMD ["gunicorn", "-w", "1", "--threads", "8", "-b", "0.0.0.0:8000", "pdm.service:create_app()"]
