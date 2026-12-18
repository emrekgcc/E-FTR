#!/bin/sh
(
    set -eu
    psql --username "$POSTGRES_USER" --dbname "$POSTGRES_DB" \
        --set=ON_ERROR_STOP=1 --set=app_password="$EFTR_DB_PASSWORD" <<'SQL'
CREATE ROLE eftr LOGIN PASSWORD :'app_password';
ALTER DATABASE eftr OWNER TO eftr;
SQL
)
