FROM python:3.11-slim

ARG HTTP_PROXY
ARG HTTPS_PROXY
RUN if [ -n "$HTTP_PROXY" ]; then \
      pip config set global.proxy "$HTTP_PROXY"; \
    fi

WORKDIR /app
COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt

COPY . .

CMD ["celery", "-A", "celery_app", "worker", "-B", "--loglevel=info", "--concurrency=2"]
