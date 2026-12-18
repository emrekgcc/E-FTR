FROM python:3.13-slim-trixie

ENV PYTHONUNBUFFERED=1 PYTHONDONTWRITEBYTECODE=1
WORKDIR /app

# PostgreSQL 17 clients are used by the E-FTR backup and restore commands.
RUN apt-get update \
    && apt-get install -y --no-install-recommends postgresql-client-17 \
    && rm -rf /var/lib/apt/lists/*
COPY requirements-lock.txt .
RUN python -m pip install --no-cache-dir -r requirements-lock.txt
RUN groupadd --gid 10001 eftr \
    && useradd --uid 10001 --gid eftr --no-create-home eftr \
    && mkdir -p /var/lib/eftr /var/lib/eftr-backups \
    && chown eftr:eftr /var/lib/eftr /var/lib/eftr-backups
COPY --chown=eftr:eftr eftr ./eftr

USER eftr
