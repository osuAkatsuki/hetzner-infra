-- What management-discord-bot may do in the akatsuki database: ask staff about plays that may have been made on a
-- touchscreen, and save their answers; and read who has Akatsuki+ and until when (users.donor_expire), to keep the
-- Akatsuki+ role on Discord in line with it. It can't change scores. Every deploy applies this as root, so this file
-- is what's in effect.

-- Only from Docker's networks. On a new server, the account starts locked and without a password. Its password is
-- AKATSUKI_DB_PASS in the bot's Vault entry:
-- ALTER USER 'management_discord_bot'@'172.16.0.0/255.240.0.0' IDENTIFIED BY '…' ACCOUNT UNLOCK;
CREATE USER IF NOT EXISTS 'management_discord_bot'@'172.16.0.0/255.240.0.0' ACCOUNT LOCK;

REVOKE ALL PRIVILEGES, GRANT OPTION FROM 'management_discord_bot'@'172.16.0.0/255.240.0.0';

GRANT SELECT ON akatsuki.scores TO 'management_discord_bot'@'172.16.0.0/255.240.0.0';
GRANT SELECT ON akatsuki.scores_relax TO 'management_discord_bot'@'172.16.0.0/255.240.0.0';
GRANT SELECT (beatmap_id, beatmap_md5, song_name) ON akatsuki.beatmaps TO 'management_discord_bot'@'172.16.0.0/255.240.0.0';
GRANT SELECT (id, username, privileges, discord_account_id, donor_expire) ON akatsuki.users TO 'management_discord_bot'@'172.16.0.0/255.240.0.0';

GRANT SELECT, UPDATE (review_id, is_touch) ON akatsuki.touch_detections TO 'management_discord_bot'@'172.16.0.0/255.240.0.0';
GRANT SELECT, INSERT, UPDATE ON akatsuki.touch_reviews TO 'management_discord_bot'@'172.16.0.0/255.240.0.0';
GRANT SELECT, INSERT, UPDATE, DELETE ON akatsuki.touch_players TO 'management_discord_bot'@'172.16.0.0/255.240.0.0';
