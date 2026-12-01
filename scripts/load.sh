#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."

sites=(tayninh hcm cantho dongnai)
tables=(hospital drug patient visit prescription visit_cardio visit_eye visit_blood visit_eye_diagnosis visit_blood_test)

source scripts/psql.sh

for table in "${tables[@]}"; do
    if [[ ! -r "data/lab/$table.csv" || ! -s "data/lab/$table.csv" ]]; then
        printf 'Missing, unreadable or empty data/lab/%s.csv; run make data on A.\n' "$table" >&2
        exit 1
    fi
done
for site in ref "${sites[@]}"; do
    psql_at "$site" -c 'SELECT 1' >/dev/null
done

printf '%s\n' 'Reloading reference database and site fragments; existing project data will be replaced.'
reset='DROP SCHEMA public CASCADE; CREATE SCHEMA public;'
{
    printf '%s\n' 'BEGIN;' "$reset"
    cat sql/schema_central.sql
    for table in "${tables[@]}"; do
        printf '%s\n' "\\copy $table FROM STDIN (FORMAT csv, HEADER)"
        cat < "data/lab/$table.csv"
        printf '%s\n' '\.'
    done
    printf '%s\n' 'ANALYZE; COMMIT;'
} | psql_at ref -f -

for site in "${sites[@]}"; do
    endpoint "$site"
    printf 'Loading %s (%s:%s)\n' "$site" "$host" "$port"
    psql_at "$site" -1 -c "$reset" -f - < sql/schema_central.sql
    patients="SELECT patient_id FROM patient WHERE home_province = '$site'"
    visits="SELECT visit_id FROM visit WHERE patient_id IN ($patients)"
    for table in "${tables[@]}"; do
        query="SELECT * FROM $table"
        case "$table" in
            hospital|drug) ;;
            patient) query+=" WHERE home_province = '$site'" ;;
            visit) query+=" WHERE patient_id IN ($patients)" ;;
            visit_eye_diagnosis) query+=" WHERE visit_id IN (SELECT visit_id FROM visit_eye WHERE visit_id IN ($visits))" ;;
            visit_blood_test) query+=" WHERE visit_id IN (SELECT visit_id FROM visit_blood WHERE visit_id IN ($visits))" ;;
            *) query+=" WHERE visit_id IN ($visits)" ;;
        esac
        printf '  %s\n' "$table"
        psql_at ref -c "\copy ($query) TO STDOUT (FORMAT csv)" |
            psql_at "$site" -c "\copy $table FROM STDIN (FORMAT csv)"
    done
    cat sql/site_constraints.sql sql/site_views.sql | psql_at "$site" -1 -v "site=$site" -v "site_no=$site_no" -f - -c 'ANALYZE;'
done
printf '%s\n' 'Reference and all four sites loaded.'
