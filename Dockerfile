#== make image for compiling configurable
ARG BUILDER_IMG=golang
ARG BUILDER_TAG=1.27.4-trixie
ARG CERTSRCPATH=/etc/ssl/certs/ca-certificates.crt  # depends on distro; default: debian

#== 1. compile in builder image ====
FROM ${BUILDER_IMG}:${BUILDER_TAG} AS builder
WORKDIR /app

#== Docker-Layer-Caching: dependencies first
COPY go.mod go.sum ./
RUN go mod download

#== copy src & compile
COPY cmd/      ./cmd/
COPY internal/ ./internal/
RUN CGO_ENABLED=0 GOOS=linux go build -ldflags="-s -w" -o ktailor ./cmd/ktailor

#== 2. build runtime image & copy compiled binary into ====
FROM scratch
WORKDIR /

#== copy CA certificates from Builder
COPY --from=builder  $CERTSRCPATH  /etc/ssl/certs/

#== copy binary
COPY --from=builder --chown=65532:65532 /app/ktailor /ktailor

#== set Non-Root User
USER 65532:65532

EXPOSE 8443
ENTRYPOINT ["/ktailor"]


