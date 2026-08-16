#!/bin/sh
# First-run bootstrap. Everything here is idempotent so the container can be
# restarted without wiping the SQLite database or regenerating the app key.
set -e

if [ ! -f .env ]; then
    echo "==> no .env found, creating one from .env.example"
    cp .env.example .env
fi

if grep -q '^APP_KEY=$' .env; then
    echo "==> generating APP_KEY"
    php artisan key:generate --no-interaction
fi

if [ ! -f database/database.sqlite ]; then
    echo "==> creating SQLite database"
    touch database/database.sqlite
fi

echo "==> running migrations"
php artisan migrate --force --no-interaction

if [ ! -L public/storage ]; then
    echo "==> linking storage"
    php artisan storage:link --no-interaction
fi

chmod -R 777 storage bootstrap/cache

echo "==> InstaClone is up on http://localhost:8000"
exec "$@"
