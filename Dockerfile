# Painel ENADE - imagem multi-stage (extra opcional; a forma oficial de rodar e o XAMPP).
#   target prod: codigo + front compilado dentro da imagem (imutavel)
#   target dev : so o ambiente; o codigo vem por bind mount (docker-compose.dev.yml)

# ---- 1) Build do front-end (React + Vite) ----
FROM node:20-alpine AS frontend
WORKDIR /build/app/frontend
COPY app/frontend/package.json app/frontend/package-lock.json ./
RUN npm ci
COPY app/frontend/ ./
# vite.config.js: outDir ../painel  ->  /build/app/painel
RUN npm run build

# ---- 2) Base PHP + Apache ----
FROM php:8.2-apache AS base
RUN apt-get update \
    && apt-get install -y --no-install-recommends curl \
    && rm -rf /var/lib/apt/lists/* \
    && docker-php-ext-install pdo_mysql \
    && a2enmod rewrite headers
# fileinfo ja vem compilado na imagem oficial do PHP.
COPY docker/apache.conf /etc/apache2/conf-available/zz-painel.conf
COPY docker/php.ini /usr/local/etc/php/conf.d/zz-painel.ini
RUN a2enconf zz-painel
COPY docker/entrypoint.sh /usr/local/bin/painel-entrypoint
RUN chmod +x /usr/local/bin/painel-entrypoint
ENTRYPOINT ["painel-entrypoint"]
CMD ["apache2-foreground"]

# ---- 3) Desenvolvimento: sem codigo na imagem ----
FROM base AS dev

# ---- 4) Producao: imagem imutavel ----
FROM base AS prod
COPY --chown=www-data:www-data app/ /var/www/html/app/
RUN rm -rf /var/www/html/app/painel /var/www/html/app/frontend /var/www/html/app/config/config.php
COPY --from=frontend --chown=www-data:www-data /build/app/painel/ /var/www/html/app/painel/
COPY --chown=www-data:www-data docker/config.docker.php /var/www/html/app/config/config.php
