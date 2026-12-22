# Image of an application built by the linux-local-nginx build type. The build context
# is the unpacked package: PHP, nginx and their libraries come from it, already compiled
# and tested, so nothing is compiled here.
#
#   mkdir context && tar -xzf <app_id>-linux-local-nginx-*.tar.gz -C context
#   docker build -t <image> --build-arg APP_ID=<app_id> -f templates/docker/Dockerfile context
#
# The base must have a glibc at least as recent as the one of the build machine.
FROM debian:12-slim

ARG APP_ID
RUN test -n "$APP_ID" || { echo "APP_ID build argument is required"; exit 1; }

RUN apt-get update \
 && apt-get install -y --no-install-recommends ca-certificates \
 && rm -rf /var/lib/apt/lists/*

COPY --chown=www-data:www-data nginx/ /opt/app/nginx/

# Errors and requests go to "docker logs".
RUN ln -sf /dev/stderr /opt/app/nginx/logs/error.log \
 && ln -sf /dev/stdout /opt/app/nginx/logs/access.log \
 && ln -sf /dev/stderr /opt/app/nginx/logs/php-fpm-error.log

# Database, configuration and uploaded files of the application.
VOLUME /opt/app/nginx/html/app/${APP_ID}/var

EXPOSE 8080

# Written here so that it does not depend on the files of a build context.
RUN printf '%s\n' \
    '#!/bin/sh' \
    'set -e' \
    'cd /opt/app/nginx' \
    'export LD_LIBRARY_PATH=/opt/app/nginx/lib' \
    'php/sbin/php-fpm -F -p /opt/app/nginx -y /opt/app/nginx/conf/php-fpm.docker.conf -c /opt/app/nginx/php/php.ini &' \
    'exec sbin/nginx -p /opt/app/nginx/ -c conf/nginx_8080.conf -g "daemon off;"' \
    > /opt/app/entrypoint.sh \
 && chmod +x /opt/app/entrypoint.sh

ENTRYPOINT ["/opt/app/entrypoint.sh"]
