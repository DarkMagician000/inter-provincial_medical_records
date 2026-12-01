# Shared by load.sh and link.sh (bash 3.2).
config=$("${PY:-python3}" scripts/deployment.py)
endpoint() {
    while read -r name host port site_no; do
        [[ $name != "$1" ]] || return 0
    done <<< "$config"
    return 1
}
psql_at() {
    local name host port site_no
    endpoint "$1" || return 1
    shift
    docker exec -i -e PGCLIENTENCODING=UTF8 -e PGCONNECT_TIMEOUT=10 final_tayninh \
        psql -h "$host" -p "$port" -U postgres -d hospital -v ON_ERROR_STOP=1 -X -q "$@"
}
