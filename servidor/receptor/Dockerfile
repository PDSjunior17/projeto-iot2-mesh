# Imagem mínima: só o executável já compilado (veja iniciar.sh) e os certificados do sistema.
FROM debian:stable-slim
RUN apt-get update && apt-get install -y --no-install-recommends ca-certificates \
    && rm -rf /var/lib/apt/lists/*
COPY build/receptor /usr/local/bin/receptor
WORKDIR /app
ENTRYPOINT ["/usr/local/bin/receptor"]
