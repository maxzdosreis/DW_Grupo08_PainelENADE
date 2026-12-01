#!/bin/sh
set -e

APP_ENV="${APP_ENV:-local}"
UPLOADS=/var/www/html/app/uploads

if [ "$APP_ENV" = "production" ]; then
    erro=0
    for v in DB_PASSWORD DB_ROOT_PASSWORD; do
        eval "valor=\${$v:-}"
        # DB_ROOT_PASSWORD so existe com MySQL local; em banco externo (TiDB) pode faltar.
        if [ "$v" = "DB_ROOT_PASSWORD" ] && [ -z "$valor" ]; then continue; fi
        case "$valor" in
            ""|painel_dev|painel_root_dev|TROQUE_ESTA_SENHA)
                echo "[painel] ERRO: $v esta vazia ou usa um valor padrao/de exemplo. Defina uma senha propria no .env." >&2
                erro=1 ;;
        esac
    done
    if [ "$erro" -ne 0 ]; then
        echo "[painel] APP_ENV=production recusado: nao inicio com senhas padrao." >&2
        exit 1
    fi
fi

# Pasta de anexos: cria se faltar e deixa gravavel, sem apagar nada.
mkdir -p "$UPLOADS"
chown www-data:www-data "$UPLOADS" 2>/dev/null || true
chmod u+rwx "$UPLOADS" 2>/dev/null || true

# Atras de proxy HTTPS o PHP enxerga HTTP; o cookie Secure e controlado por variavel.
if [ "${SESSION_COOKIE_SECURE:-0}" = "1" ]; then
    echo "session.cookie_secure = 1" > /usr/local/etc/php/conf.d/zz-session-secure.ini
else
    echo "session.cookie_secure = 0" > /usr/local/etc/php/conf.d/zz-session-secure.ini
fi

echo "[painel] APP_ENV=$APP_ENV SESSION_COOKIE_SECURE=${SESSION_COOKIE_SECURE:-0}"
exec "$@"
