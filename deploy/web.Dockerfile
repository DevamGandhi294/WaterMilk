FROM ubuntu:24.04 AS build
RUN apt-get update && apt-get install -y --no-install-recommends ca-certificates curl git unzip xz-utils && rm -rf /var/lib/apt/lists/*
RUN git clone -q --depth 1 -b 3.50.4 https://github.com/flutter/flutter.git /flutter && /flutter/bin/flutter precache --web
ENV PATH=/flutter/bin:$PATH CI=true
WORKDIR /src
COPY packages packages
COPY apps/droply apps/droply
ARG SITE
RUN cd apps/droply && flutter build web --release --no-web-resources-cdn --no-wasm-dry-run \
  --dart-define=API_URL=$SITE/api --dart-define=WEB_URL=$SITE

FROM nginx:1.29-alpine
COPY deploy/web.conf /etc/nginx/conf.d/default.conf
COPY --from=build /src/apps/droply/build/web /usr/share/nginx/html
