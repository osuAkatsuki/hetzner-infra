#!/usr/bin/env bash
set -euo pipefail

# Installs config/mysql/99-akatsuki.cnf and makes the running MySQL match it. Settings that MySQL can change while it
# runs are changed live; MySQL restarts only if one that it can't change differs. A file that MySQL would refuse at
# startup is put back and fails the deploy, so that it can't keep MySQL from starting later.

repo_file=config/mysql/99-akatsuki.cnf
installed_file=/etc/mysql/mysql.conf.d/99-akatsuki.cnf

previous_file=$(mktemp)
trap 'rm -f "$previous_file"' EXIT
if [ -f "$installed_file" ]; then
    cp "$installed_file" "$previous_file"
fi

cp "$repo_file" "$installed_file"
if ! mysqld --validate-config --user=mysql; then
    cp "$previous_file" "$installed_file"
    echo "MySQL would refuse $repo_file, so the previous file is back in place" >&2
    exit 1
fi

status=0
python3 scripts/apply-mysql-config.py "$installed_file" || status=$?
case $status in
    0) ;;
    3)
        systemctl restart mysql
        python3 scripts/apply-mysql-config.py --check "$installed_file"
        ;;
    *) exit "$status" ;;
esac
