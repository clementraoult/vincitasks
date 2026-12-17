# Étape de build : installe les dépendances dans /install
FROM python:3.15-slim AS build
WORKDIR /src
COPY requirements.txt .
RUN pip install --no-cache-dir --prefix=/install -r requirements.txt

# Image finale : ne reprend que les dépendances installées et le code
FROM python:3.15-slim
# Applique les correctifs de sécurité Debian publiés depuis la construction de l'image de base
RUN apt-get update && apt-get upgrade -y && rm -rf /var/lib/apt/lists/*
WORKDIR /app
COPY --from=build /install /usr/local
COPY wsgi.py .
COPY app ./app

ARG APP_VERSION=0.0.0
ENV APP_VERSION=${APP_VERSION} \
    VINCITASKS_DB=/tmp/vincitasks.db

RUN useradd --uid 10001 --no-create-home vincitasks
USER 10001

EXPOSE 8000
HEALTHCHECK --interval=30s --timeout=3s --retries=3 \
    CMD ["python", "-c", "import urllib.request; urllib.request.urlopen('http://localhost:8000/health')"]

CMD ["gunicorn", "-b", "0.0.0.0:8000", "wsgi:app"]
