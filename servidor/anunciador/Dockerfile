# Imagem mínima: só o executável já compilado (veja iniciar.sh) e os certificados do sistema.
FROM debian:stable-slim
RUN apt-get update && apt-get install -y --no-install-recommends ca-certificates \
    && rm -rf /var/lib/apt/lists/*
COPY build/anunciador /usr/local/bin/anunciador
ENTRYPOINT ["/usr/local/bin/anunciador"]
