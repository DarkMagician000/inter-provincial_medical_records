#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."

sites=(tayninh hcm cantho dongnai)
tables=(patient visit prescription visit_cardio visit_eye visit_blood visit_eye_diagnosis visit_blood_test)

source scripts/psql.sh

for site in "${sites[@]}"; do
    psql_at "$site" -1 -f - < sql/site_views.sql
done

link_args=(-1 -f -)
for site in "${sites[@]:1}"; do
    endpoint "$site"
    link_args+=(-v "${site}_host=$host" -v "${site}_port=$port")
done

{
    printf '%s\n' 'CREATE EXTENSION IF NOT EXISTS postgres_fdw;'
    for site in "${sites[@]:1}"; do
        cat <<SQL
DROP SCHEMA IF EXISTS $site CASCADE;
DROP SERVER IF EXISTS $site CASCADE;
CREATE SERVER $site FOREIGN DATA WRAPPER postgres_fdw
    OPTIONS (host :'${site}_host', port :'${site}_port', dbname 'hospital',
             fetch_size '10000', async_capable 'true');
CREATE USER MAPPING FOR postgres SERVER $site OPTIONS (user 'postgres');
CREATE SCHEMA $site;
IMPORT FOREIGN SCHEMA public FROM SERVER $site INTO $site;
SQL
    done
    for table in "${tables[@]}"; do
        cat <<SQL
CREATE OR REPLACE VIEW public.all_$table AS
    SELECT * FROM public.$table
    UNION ALL SELECT * FROM hcm.$table
    UNION ALL SELECT * FROM cantho.$table
    UNION ALL SELECT * FROM dongnai.$table;
SQL
    done
} | psql_at tayninh "${link_args[@]}"
printf '%s\n' 'Central links and eight reconstruction views ready.'
