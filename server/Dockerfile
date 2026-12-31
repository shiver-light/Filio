FROM golang:1.24-alpine AS builder
ENV GOPROXY=https://goproxy.cn,https://proxy.golang.org,direct
WORKDIR /src
COPY go.mod go.sum ./
RUN go mod download
COPY . .
RUN CGO_ENABLED=0 GOOS=linux go build -trimpath -ldflags="-s -w" -o /out/folio-server ./cmd/folio-server

FROM alpine:3.21
RUN adduser -D -u 10001 folio
WORKDIR /app
COPY --from=builder /out/folio-server /usr/local/bin/folio-server
COPY configs/config.prod.yaml /app/config.yaml
RUN mkdir -p /app/data/objects && chown -R folio:folio /app
USER folio
EXPOSE 8080
ENV FOLIO_CONFIG_PATH=/app/config.yaml
ENTRYPOINT ["/usr/local/bin/folio-server"]
