-- ALLIN Banking SQL Schema (MariaDB / MySQL + oxmysql)
-- Note: server/main.lua also auto-creates these tables on startup if missing.

CREATE TABLE IF NOT EXISTS `allin_bank_accounts` (
    `identifier` VARCHAR(60) NOT NULL,
    `pin_code` VARCHAR(16) DEFAULT NULL,
    `failed_attempts` INT DEFAULT 0,
    `locked_until` BIGINT DEFAULT 0,
    `updated_at` TIMESTAMP DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    PRIMARY KEY (`identifier`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS `allin_bank_tx` (
    `id` INT AUTO_INCREMENT PRIMARY KEY,
    `identifier` VARCHAR(60) NOT NULL,
    `tx_type` VARCHAR(24) NOT NULL, -- deposit | withdraw | transfer_out | transfer_in
    `amount` BIGINT NOT NULL,
    `detail` VARCHAR(160) NOT NULL,
    `peer_name` VARCHAR(64) DEFAULT NULL,
    `peer_number` VARCHAR(16) DEFAULT NULL,
    `peer_id` INT DEFAULT NULL,
    `balance_after` BIGINT DEFAULT 0,
    `created_at` TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    INDEX `idx_ident_created` (`identifier`, `id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
