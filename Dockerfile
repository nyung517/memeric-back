# ---------- build stage ----------
FROM haskell:9.10 AS build
WORKDIR /app
RUN apt-get update \
    && apt-get install -y --no-install-recommends libpq-dev \
    && rm -rf /var/lib/apt/lists/*
COPY memeric-back.cabal cabal.project ./
RUN cabal update
COPY src ./src
RUN cabal build exe:memeric-back -j
RUN cabal install exe:memeric-back --installdir=/opt/bin --overwrite-policy=always

# ---------- runtime stage ----------
FROM debian:bookworm-slim
RUN apt-get update \
    && apt-get install -y --no-install-recommends ca-certificates libgmp10 libpq5 \
    && rm -rf /var/lib/apt/lists/*
COPY --from=build /opt/bin/memeric-back /usr/local/bin/memeric-back
ENV PORT=8080
EXPOSE 8080
CMD ["memeric-back"]
