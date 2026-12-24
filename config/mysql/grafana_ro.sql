-- What Grafana's MySQL data source may read. Any Grafana user can send any query to it, whatever the dashboards contain,
-- so this is only what the dashboards need, and no personal data: of `users`, only the columns that the product overview
-- counts, of messages only when they were sent, and of payments not who paid. Every deploy applies it as root, so this
-- file is what's in effect.

-- On a new server, the account starts locked and without a password. Its password is GRAFANA_READONLY_PASSWORD in
-- /opt/akatsuki/.env: ALTER USER 'grafana_ro'@'127.0.0.1' IDENTIFIED BY '…' ACCOUNT UNLOCK;
CREATE USER IF NOT EXISTS 'grafana_ro'@'127.0.0.1' ACCOUNT LOCK;

-- What supporters of Akatsuki+ paid. The payments themselves hold names, addresses and e-mail addresses. Apart from
-- `grafana`, which is where Grafana keeps its own accounts and settings.
CREATE DATABASE IF NOT EXISTS grafana_views;
CREATE OR REPLACE VIEW grafana_views.payments AS
WITH notified AS (
    SELECT id,
           notification->>'$.provider' = 'stripe' AS is_stripe,
           notification,
           REPLACE(LOWER(TRIM(COALESCE(
               notification->>'$.typed_username',
               REGEXP_SUBSTR(notification->>'$.custom', '(?<=username=)[^&]+')
           ))), ' ', '_') AS typed_name
    FROM akatsuki.notifications
), dated AS (
    SELECT id,
           IF(is_stripe,
              COALESCE(CAST(notification->>'$.paid_at' AS DATETIME), FROM_UNIXTIME(notification->>'$.created')),
              STR_TO_DATE(LEFT(notification->>'$.payment_date', 21), '%H:%i:%s %b %d, %Y')
                  + INTERVAL IF(notification->>'$.payment_date' LIKE '%PDT', 7, 8) HOUR) AS paid_at,
           IF(is_stripe, notification->>'$.amount_total' / 100, notification->>'$.mc_gross' + 0) AS amount,
           UPPER(COALESCE(notification->>'$.currency', notification->>'$.mc_currency')) AS currency,
           COALESCE(notification->>'$.user_id',
                    REGEXP_SUBSTR(notification->>'$.custom', '(?<=userid=)[0-9]+'),
                    (SELECT u.id FROM akatsuki.users u WHERE u.username_safe = CONVERT(typed_name USING latin1)),
                    CONCAT('payment ', id)) AS supporter
    FROM notified
)
SELECT DATE(paid_at) AS paid_on, amount, currency,
       ROW_NUMBER() OVER (PARTITION BY supporter ORDER BY paid_at, id) = 1 AS is_first
FROM dated;

REVOKE ALL PRIVILEGES, GRANT OPTION FROM 'grafana_ro'@'127.0.0.1';

GRANT SELECT ON akatsuki.scores TO 'grafana_ro'@'127.0.0.1';
GRANT SELECT ON akatsuki.scores_relax TO 'grafana_ro'@'127.0.0.1';
GRANT SELECT ON akatsuki.scores_ap TO 'grafana_ro'@'127.0.0.1';
GRANT SELECT ON akatsuki.users_achievements TO 'grafana_ro'@'127.0.0.1';
GRANT SELECT ON akatsuki.achievements TO 'grafana_ro'@'127.0.0.1';
GRANT SELECT ON akatsuki.matches TO 'grafana_ro'@'127.0.0.1';
GRANT SELECT (created_at) ON akatsuki.messages TO 'grafana_ro'@'127.0.0.1';
GRANT SELECT (created_at) ON akatsuki.user_favourites TO 'grafana_ro'@'127.0.0.1';
GRANT SELECT ON grafana_views.payments TO 'grafana_ro'@'127.0.0.1';
GRANT SELECT (id, country, privileges, donor_expire, latest_activity, register_datetime) ON akatsuki.users TO 'grafana_ro'@'127.0.0.1';
-- Not QUERY_SAMPLE_TEXT: a sample of a query can hold the values that a client put into it, such as an e-mail address.
GRANT SELECT (DIGEST_TEXT, COUNT_STAR, SUM_TIMER_WAIT, AVG_TIMER_WAIT, SUM_ROWS_EXAMINED, FIRST_SEEN, LAST_SEEN)
    ON performance_schema.events_statements_summary_by_digest TO 'grafana_ro'@'127.0.0.1';
