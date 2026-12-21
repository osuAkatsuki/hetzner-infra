-- What Grafana's MySQL data source may read. Any Grafana user can send any query to it, whatever the dashboards contain,
-- so this is only what the dashboards need, and no personal data: of `users`, only the columns that the product overview
-- counts. Every deploy applies it as root, so this file is what's in effect.

-- On a new server, the account starts locked and without a password. Its password is GRAFANA_READONLY_PASSWORD in
-- /opt/akatsuki/.env: ALTER USER 'grafana_ro'@'127.0.0.1' IDENTIFIED BY '…' ACCOUNT UNLOCK;
CREATE USER IF NOT EXISTS 'grafana_ro'@'127.0.0.1' ACCOUNT LOCK;

REVOKE ALL PRIVILEGES, GRANT OPTION FROM 'grafana_ro'@'127.0.0.1';

GRANT SELECT ON akatsuki.scores TO 'grafana_ro'@'127.0.0.1';
GRANT SELECT ON akatsuki.scores_relax TO 'grafana_ro'@'127.0.0.1';
GRANT SELECT ON akatsuki.scores_ap TO 'grafana_ro'@'127.0.0.1';
GRANT SELECT ON akatsuki.users_achievements TO 'grafana_ro'@'127.0.0.1';
GRANT SELECT ON akatsuki.achievements TO 'grafana_ro'@'127.0.0.1';
GRANT SELECT ON akatsuki.matches TO 'grafana_ro'@'127.0.0.1';
GRANT SELECT (id, privileges, donor_expire, latest_activity, register_datetime) ON akatsuki.users TO 'grafana_ro'@'127.0.0.1';
-- Not QUERY_SAMPLE_TEXT: a sample of a query can hold the values that a client put into it, such as an e-mail address.
GRANT SELECT (DIGEST_TEXT, COUNT_STAR, SUM_TIMER_WAIT, AVG_TIMER_WAIT, SUM_ROWS_EXAMINED, FIRST_SEEN, LAST_SEEN)
    ON performance_schema.events_statements_summary_by_digest TO 'grafana_ro'@'127.0.0.1';
