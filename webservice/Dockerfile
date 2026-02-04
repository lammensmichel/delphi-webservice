# Dockerfile pour Web Service Free Pascal + PostgreSQL

FROM ubuntu:22.04

ENV DEBIAN_FRONTEND=noninteractive

# Installer Free Pascal et PostgreSQL client
RUN apt-get update && apt-get install -y \
    fpc \
    libpq5 \
    libpq-dev \
    postgresql-client \
    && rm -rf /var/lib/apt/lists/*

# Créer le répertoire de travail
WORKDIR /app

# Copier le code source
COPY WebServer.pas .

# Compiler
RUN fpc -vewnh -O2 -o/app/webserver WebServer.pas

# Exposer le port HTTP
EXPOSE 8080

# Lancer le serveur
CMD ["/app/webserver"]
