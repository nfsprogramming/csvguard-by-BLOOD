# syntax=docker/dockerfile:1.7

FROM debian:bookworm-slim AS builder

ARG TARGETARCH
ARG BLOOD_VERSION=0.0.23
ARG BLOOD_SHA256_AMD64=22bc7b4896607dfc0d69dab91db54416b94367b81646e77d12054f682866ec9a
ARG BLOOD_SHA256_ARM64=d91624e00ac7560d213b17b6e0e44bd147710971a15a4fbd6985bf6efb506d7e

RUN apt-get update \
    && apt-get install -y --no-install-recommends ca-certificates curl tar gcc libc6-dev \
    && rm -rf /var/lib/apt/lists/*

RUN set -eux; \
    case "${TARGETARCH}" in \
      amd64) ARCH="linux-x86_64"; SHA256="${BLOOD_SHA256_AMD64}" ;; \
      arm64) ARCH="linux-arm64";  SHA256="${BLOOD_SHA256_ARM64}" ;; \
      *) echo "Unsupported TARGETARCH: ${TARGETARCH}" >&2; exit 1 ;; \
    esac; \
    ARCHIVE="blood-${BLOOD_VERSION}-${ARCH}.tar.gz"; \
    curl -fsSLO "https://github.com/anomalyco/blood/releases/download/v${BLOOD_VERSION}/${ARCHIVE}"; \
    echo "${SHA256}  ${ARCHIVE}" | sha256sum -c -; \
    mkdir -p /opt/blood; \
    tar -xzf "${ARCHIVE}" -C /opt/blood --strip-components=1; \
    rm -f "${ARCHIVE}"

ENV PATH="/opt/blood/bin:${PATH}"

WORKDIR /src
COPY package.blood *.blood ./
COPY students.csv train.csv test.csv rules.txt pipeline.txt ./

RUN blood check \
    && blood lint \
    && blood test --guard \
    && blood build --release -o /tmp/csvguard

FROM debian:bookworm-slim AS runtime

RUN groupadd --system --gid 10001 csvguard \
    && useradd --system --uid 10001 --gid csvguard --no-create-home --shell /usr/sbin/nologin csvguard \
    && mkdir -p /data \
    && chown csvguard:csvguard /data

COPY --from=builder --chmod=0755 /tmp/csvguard /usr/local/bin/csvguard
COPY --chown=csvguard:csvguard students.csv train.csv test.csv rules.txt pipeline.txt /data/

WORKDIR /data
USER 10001:10001

HEALTHCHECK --interval=30s --timeout=5s --start-period=5s --retries=3 \
    CMD ["/usr/local/bin/csvguard", "version"]

ENTRYPOINT ["/usr/local/bin/csvguard"]
CMD ["version"]
