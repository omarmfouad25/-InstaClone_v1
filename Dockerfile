# InstaClone runs on the PHP version it was written for. Laravel 7 requires PHP >= 7.2.5
# and is not compatible with PHP 8, so this image pins 7.4 rather than pretending otherwise.
FROM php:7.4-cli

# gd is required by intervention/image for the post and avatar resizing.
# pdo_sqlite backs the default zero-config database.
RUN apt-get update && apt-get install -y --no-install-recommends \
        git \
        unzip \
        sqlite3 \
        libsqlite3-dev \
        libpng-dev \
        libjpeg62-turbo-dev \
        libfreetype6-dev \
        libzip-dev \
    && docker-php-ext-configure gd --with-freetype --with-jpeg \
    && docker-php-ext-install -j"$(nproc)" gd zip pdo_sqlite \
    && rm -rf /var/lib/apt/lists/*

COPY --from=composer:2 /usr/bin/composer /usr/bin/composer

WORKDIR /app

# Dependencies are installed before the source is copied so that editing application
# code does not invalidate the composer layer on rebuild.
COPY composer.json composer.lock ./
RUN composer install \
        --no-interaction \
        --no-progress \
        --prefer-dist \
        --no-scripts \
        --no-autoloader

COPY . /app

RUN composer dump-autoload --optimize --no-interaction

COPY docker/entrypoint.sh /usr/local/bin/entrypoint
RUN chmod +x /usr/local/bin/entrypoint

EXPOSE 8000

ENTRYPOINT ["entrypoint"]
CMD ["php", "artisan", "serve", "--host=0.0.0.0", "--port=8000"]
