# ---------- Build phase ----------
FROM debian:bookworm AS builder

RUN apt-get update && apt-get install -y --no-install-recommends \
      ca-certificates curl clang \
    && rm -rf /var/lib/apt/lists/*

RUN curl -fsSL https://bend-lang.com/install.sh | sh
ENV PATH="/root/.bend/bin:${PATH}"

WORKDIR /app
COPY hex.bend protocol.bend policy.bend features.bend budget.bend memory.bend planner.bend weights.bend agent.bend LAWS.bend PROOF.bend ./

RUN bend PROOF.bend --check-only
RUN bend agent.bend -o gladiator

# ---------- Deploy phase ----------
FROM gcr.io/distroless/base-debian12

WORKDIR /app
COPY --from=builder /app/gladiator ./

ENTRYPOINT ["./gladiator"]
