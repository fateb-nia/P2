FROM php:8.1-fpm-alpine

# Instala extensões necessárias (PDO MySQL)
RUN docker-php-ext-install pdo pdo_mysql

# Instala Composer
COPY --from=composer:latest /usr/bin/composer /usr/bin/composer

WORKDIR /var/www/html