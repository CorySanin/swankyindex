ARG BASE_IMG=golang
ARG BASE_IMG_TAG=1-trixie

FROM --platform=$BUILDPLATFORM node:lts-alpine AS static

WORKDIR /usr/src/static

ENV CI=true
RUN apk add --no-cache libwebp libwebp-tools libavif-apps pnpm
RUN --mount=target=/usr/src/static/package.json,source=static-src/package.json \
    --mount=target=/usr/src/static/pnpm-lock.yaml,source=static-src/pnpm-lock.yaml \
    --mount=target=/usr/src/static/pnpm-workspace.yaml,source=static-src/pnpm-workspace.yaml \
    pnpm install

COPY --link --exclude=assets/ ./static-src/ .
ENV STYLEOUTDIR=staging/static/css/
ENV SCRIPTSOUTDIR=staging/static/js/
RUN mkdir staging && pnpm run build

WORKDIR /usr/src/static/staging

COPY ./LICENSE ./static/
COPY ./static/ ./static/

RUN mkdir http data && chown 1000:1000 data

FROM ${BASE_IMG}:${BASE_IMG_TAG} AS builder

WORKDIR /usr/src/server

RUN --mount=target=/usr/src/server/go.mod,source=go.mod --mount=target=/usr/src/server/go.sum,source=go.sum \
    go mod download

COPY --link --exclude=static/ --exclude=static-src/  . .

RUN CGO_ENABLED=1 GOOS=linux go build \
    -ldflags '-linkmode external -extldflags "-static"' \
    -o /download-count-listing cmd/swankyindex/main.go

FROM ${BASE_IMG}:${BASE_IMG_TAG} AS user-creator

RUN addgroup --system --gid 1000 user && \
    adduser --system --no-create-home --disabled-password --gid 1000 --uid 1000 user

WORKDIR /staging
RUN mkdir etc tmp && \
    chmod 1777 ./tmp && \
    chmod 1755 ./etc && \
    cp /etc/passwd ./etc/

FROM scratch AS deploy

WORKDIR /srv

COPY --link --from=user-creator /staging/ /
COPY --link --from=static /usr/src/static/staging/ .
COPY --link --from=builder --chown=root:root /download-count-listing /download-count-listing

USER 1000
EXPOSE 8080
CMD ["/download-count-listing"]
