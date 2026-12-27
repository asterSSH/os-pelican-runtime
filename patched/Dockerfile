FROM rust:1.100-slim-trixie AS build
WORKDIR /src
COPY rust-toolchain.toml .
RUN rustup toolchain install
COPY . .
RUN --mount=type=cache,target=/usr/local/cargo/registry \
    --mount=type=cache,target=/src/target \
    cargo build --release --locked -p open-shen --bin open-shen -p open-shen-cli --bin open-shen-cli \
 && install -Dt /out target/release/open-shen target/release/open-shen-cli

FROM scratch
COPY --from=build /out/ /usr/local/bin/
COPY --from=build /src/resources/keys/ /usr/share/open-shen/keys/
