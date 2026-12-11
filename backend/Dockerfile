# Imagem da API: PHP-FPM atras do nginx (servico "web" do compose).
# Alvo "dev": codigo vem do volume (docker-compose.yaml).
# Alvo "prod": codigo e dependencias dentro da imagem (docker-compose.prod.yaml).

FROM php:8.1-fpm-alpine AS base
RUN apk add --no-cache unzip \
    && docker-php-ext-install pdo pdo_mysql opcache
COPY --from=composer:2 /usr/bin/composer /usr/bin/composer
COPY docker/php/biblioteca.ini /usr/local/etc/php/conf.d/biblioteca.ini
COPY docker/php/zz-biblioteca.conf /usr/local/etc/php-fpm.d/zz-biblioteca.conf
WORKDIR /var/www/html

FROM base AS dev
COPY docker/php/dev.ini /usr/local/etc/php/conf.d/zz-dev.ini
COPY docker/php/dev-root.conf /usr/local/etc/php-fpm.d/zz-dev-root.conf
# -R: permite os workers como root (so neste alvo).
CMD ["php-fpm", "-R"]

FROM base AS prod
COPY docker/php/prod.ini /usr/local/etc/php/conf.d/zz-prod.ini
COPY backend/composer.json backend/composer.lock ./
RUN composer install --no-dev --no-interaction --no-progress --prefer-dist --optimize-autoloader --no-scripts
COPY backend/ ./
RUN composer dump-autoload --no-dev --optimize \
    && rm -rf storage tests \
    && mkdir -p storage/capas \
    && chown -R www-data:www-data storage
USER www-data
