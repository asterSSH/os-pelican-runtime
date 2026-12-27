ARG SERVER=ghcr.io/kingrainbow44/open-shen/bin:latest
FROM ${SERVER} AS server

FROM debian:trixie-slim
RUN apt-get update \
 && apt-get install -y --no-install-recommends ca-certificates curl jq \
 && rm -rf /var/lib/apt/lists/* \
 && useradd --create-home container
COPY --from=server /usr/local/bin/open-shen /usr/local/bin/open-shen-cli /usr/local/bin/
COPY --from=server /usr/share/open-shen/keys /usr/share/open-shen/keys
COPY open-shen.toml /usr/share/open-shen/
COPY --chmod=755 entrypoint.sh /

# These win over open-shen.toml.
ENV HOME=/home/container \
    OPEN_SHEN_CONFIG=/home/container/open-shen.toml \
    OPEN_SHEN__CRYPTO__KEYS_DIR=/usr/share/open-shen/keys \
    OPEN_SHEN__SDK__AUTO_CREATE=false \
    OPEN_SHEN__SDK__DATABASE__URL=sqlite:///home/container/data/accounts.db \
    OPEN_SHEN__DBGATE__DATABASE__URL=sqlite:///home/container/data/region-dev.db \
    OPEN_SHEN__ADMIN__LISTEN=127.0.0.1:22400 \
    OPEN_SHEN__ADMIN__TOKENS='[{ name = "ops", token_env = "OPEN_SHEN_ADMIN_TOKEN", permissions = "*" }]' \
    OPEN_SHEN__METRICS__ENABLED=false

USER container
WORKDIR /home/container
ENTRYPOINT ["/entrypoint.sh"]
