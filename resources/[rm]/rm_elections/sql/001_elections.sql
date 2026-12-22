-- rm_elections :: Wahlen, Kandidaturen, Unterstuetzer, Spenden, Plakate, Stimmabgabe (geheim), Aemter
CREATE TABLE IF NOT EXISTS rm_elections (
    id              INT UNSIGNED NOT NULL AUTO_INCREMENT,
    office          VARCHAR(48)  NOT NULL,
    city            VARCHAR(32)  NOT NULL DEFAULT 'state',
    kind            ENUM('regular','runoff') NOT NULL DEFAULT 'regular',
    parent_id       INT UNSIGNED NULL,
    status          ENUM('nomination','campaign','voting','counting','done','failed','cancelled') NOT NULL DEFAULT 'nomination',
    created_at      INT UNSIGNED NOT NULL,
    created_by      VARCHAR(64)  NOT NULL DEFAULT '',
    nomination_ends INT UNSIGNED NOT NULL,
    campaign_ends   INT UNSIGNED NOT NULL,
    voting_ends     INT UNSIGNED NOT NULL,
    counted_at      INT UNSIGNED NOT NULL DEFAULT 0,
    counted_by      VARCHAR(64)  NOT NULL DEFAULT '',
    outcome         VARCHAR(16)  NOT NULL DEFAULT '',
    winner_id       INT UNSIGNED NULL,
    total_votes     INT UNSIGNED NOT NULL DEFAULT 0,
    result          LONGTEXT     NULL,
    appointed       TINYINT      NOT NULL DEFAULT 0,      -- 0 offen, 1 erledigt, 2 fehlgeschlagen
    certificate     ENUM('none','pending','issued') NOT NULL DEFAULT 'none',
    settled         TINYINT(1)   NOT NULL DEFAULT 0,
    note            VARCHAR(160) NOT NULL DEFAULT '',
    PRIMARY KEY (id),
    UNIQUE KEY uq_parent (parent_id),
    KEY idx_office (office, status)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS rm_election_candidates (
    id              INT UNSIGNED NOT NULL AUTO_INCREMENT,
    election_id     INT UNSIGNED NOT NULL,
    cid             VARCHAR(64)  NOT NULL,
    name            VARCHAR(64)  NOT NULL,
    slogan          VARCHAR(80)  NOT NULL DEFAULT '',
    platform        TEXT         NULL,
    status          ENUM('nominated','qualified','withdrawn','disqualified') NOT NULL DEFAULT 'nominated',
    deposit         INT UNSIGNED NOT NULL DEFAULT 0,
    deposit_funds   ENUM('cash','bank') NOT NULL DEFAULT 'cash',
    deposit_status  ENUM('none','held','refunded','forfeit') NOT NULL DEFAULT 'none',
    supporters      INT UNSIGNED NOT NULL DEFAULT 0,
    fund            INT UNSIGNED NOT NULL DEFAULT 0,
    fund_spent      INT UNSIGNED NOT NULL DEFAULT 0,
    votes           INT UNSIGNED NOT NULL DEFAULT 0,
    withdrawn_phase VARCHAR(16)  NOT NULL DEFAULT '',
    created_at      INT UNSIGNED NOT NULL,
    PRIMARY KEY (id),
    UNIQUE KEY uq_cand (election_id, cid),
    KEY idx_election (election_id, status)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- Je Buerger eine Unterstuetzung je Wahl
CREATE TABLE IF NOT EXISTS rm_election_supporters (
    election_id     INT UNSIGNED NOT NULL,
    cid             VARCHAR(64)  NOT NULL,
    candidate_id    INT UNSIGNED NOT NULL,
    created_at      INT UNSIGNED NOT NULL,
    PRIMARY KEY (election_id, cid)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- Oeffentliche Spendenliste
CREATE TABLE IF NOT EXISTS rm_election_donations (
    id              INT UNSIGNED NOT NULL AUTO_INCREMENT,
    election_id     INT UNSIGNED NOT NULL,
    candidate_id    INT UNSIGNED NOT NULL,
    cid             VARCHAR(64)  NOT NULL,
    name            VARCHAR(64)  NOT NULL,
    amount          INT UNSIGNED NOT NULL,
    created_at      INT UNSIGNED NOT NULL,
    PRIMARY KEY (id),
    KEY idx_donor (election_id, cid),
    KEY idx_cand (candidate_id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS rm_election_posters (
    election_id     INT UNSIGNED NOT NULL,
    board           VARCHAR(48)  NOT NULL,
    candidate_id    INT UNSIGNED NOT NULL,
    placed_at       INT UNSIGNED NOT NULL,
    PRIMARY KEY (election_id, board, candidate_id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- Waehlerverzeichnis: wer gewaehlt hat (je Charakter und je Spieler-Lizenz einmal), OHNE die Stimme
CREATE TABLE IF NOT EXISTS rm_election_voters (
    election_id     INT UNSIGNED NOT NULL,
    cid             VARCHAR(64)  NOT NULL,
    license_hash    CHAR(64)     NOT NULL,
    PRIMARY KEY (election_id, cid),
    UNIQUE KEY uq_license (election_id, license_hash)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- Stimmzettel: zufaelliger Schluessel, KEIN Waehlerbezug, KEINE Uhrzeit (Wahlgeheimnis)
CREATE TABLE IF NOT EXISTS rm_election_ballots (
    token           CHAR(32)     NOT NULL,
    election_id     INT UNSIGNED NOT NULL,
    candidate_id    INT UNSIGNED NOT NULL,
    PRIMARY KEY (token),
    KEY idx_election (election_id, candidate_id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS rm_election_offices (
    office          VARCHAR(48)  NOT NULL,
    holder_cid      VARCHAR(64)  NOT NULL DEFAULT '',
    holder_name     VARCHAR(64)  NOT NULL DEFAULT '',
    term_start      INT UNSIGNED NOT NULL DEFAULT 0,
    term_ends       INT UNSIGNED NOT NULL DEFAULT 0,
    last_election   INT UNSIGNED NOT NULL DEFAULT 0,
    retry_after     INT UNSIGNED NOT NULL DEFAULT 0,
    PRIMARY KEY (office)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;
