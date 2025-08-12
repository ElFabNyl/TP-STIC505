-- create.sql
-- Requires MySQL 8.0+ (CHECK constraints supported). InnoDB + utf8mb4.

CREATE DATABASE IF NOT EXISTS zma CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci;
USE zma;

-- =========================
-- 1) Entités principales
-- =========================

CREATE TABLE participant (
  id_participant      INT AUTO_INCREMENT PRIMARY KEY,
  nom                 VARCHAR(100) NOT NULL,
  prenom              VARCHAR(100) NOT NULL,
  date_naissance      DATE NULL,
  pays                VARCHAR(80) NULL,
  email               VARCHAR(255) NULL,
  telephone           VARCHAR(30) NULL,
  allergies           TEXT NULL,
  -- un participant peut aussi être formateur -> SET pour combiner les rôles
  role                SET('PARTICIPANT','FORMATEUR') NOT NULL DEFAULT 'PARTICIPANT',
  CONSTRAINT uq_participant_email UNIQUE (email)
) ENGINE=InnoDB;

CREATE TABLE evenement (
  id_evenement  INT AUTO_INCREMENT PRIMARY KEY,
  nom           VARCHAR(150) NOT NULL,
  date_debut    DATE NOT NULL,
  date_fin      DATE NOT NULL,
  lieu          VARCHAR(150) NULL,
  CONSTRAINT chk_evenement_dates CHECK (date_fin >= date_debut)
) ENGINE=InnoDB;

-- Un évènement comporte plusieurs ateliers
CREATE TABLE atelier (
  id_atelier    INT AUTO_INCREMENT PRIMARY KEY,
  id_evenement  INT NOT NULL,
  nom           VARCHAR(150) NOT NULL,
  niveau        VARCHAR(50) NULL,          -- ex: Débutant / Intermédiaire / Avancé
  horaire       DATETIME NULL,
  CONSTRAINT fk_atelier_evenement
    FOREIGN KEY (id_evenement) REFERENCES evenement(id_evenement)
    ON DELETE CASCADE ON UPDATE CASCADE
) ENGINE=InnoDB;

-- =========================
-- 2) Inscriptions & Badge
-- =========================

-- Inscription d'un participant à un évènement
CREATE TABLE inscription (
  id_inscription   INT AUTO_INCREMENT PRIMARY KEY,
  date_inscription DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  mode_paiement    ENUM('EN_LIGNE','CASH') NOT NULL,
  statut_paiement  ENUM('EN_ATTENTE','VALIDE','ANNULE') NOT NULL DEFAULT 'EN_ATTENTE',
  code_validation  VARCHAR(50) NULL,  -- utile pour CASH
  id_participant   INT NOT NULL,
  id_evenement     INT NOT NULL,

  CONSTRAINT fk_inscription_participant
    FOREIGN KEY (id_participant) REFERENCES participant(id_participant)
    ON DELETE CASCADE ON UPDATE CASCADE,
  CONSTRAINT fk_inscription_evenement
    FOREIGN KEY (id_evenement) REFERENCES evenement(id_evenement)
    ON DELETE CASCADE ON UPDATE CASCADE,

  -- 1 inscription max par (participant, évènement)
  CONSTRAINT uq_inscription_unicite UNIQUE (id_participant, id_evenement),

  -- code_validation requis si paiement CASH (activé sur MySQL 8.0+)
  CONSTRAINT chk_code_validation_cash
    CHECK ( (mode_paiement = 'CASH'  AND code_validation IS NOT NULL)
         OR (mode_paiement = 'EN_LIGNE') )
) ENGINE=InnoDB;

-- Badge généré quand le paiement est validé (1–à–0/1 avec inscription)
CREATE TABLE badge (
  id_badge         INT AUTO_INCREMENT PRIMARY KEY,
  url_badge        VARCHAR(500) NOT NULL,
  date_generation  DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  id_inscription   INT NOT NULL,
  CONSTRAINT fk_badge_inscription
    FOREIGN KEY (id_inscription) REFERENCES inscription(id_inscription)
    ON DELETE CASCADE ON UPDATE CASCADE,
  CONSTRAINT uq_badge_inscription UNIQUE (id_inscription)
) ENGINE=InnoDB;

-- (Optionnel mais recommandé) Bloquer la création d’un badge si le paiement n’est pas validé
DELIMITER //
CREATE TRIGGER trg_badge_before_insert
BEFORE INSERT ON badge
FOR EACH ROW
BEGIN
  DECLARE v_statut VARCHAR(10);
  SELECT statut_paiement INTO v_statut
  FROM inscription WHERE id_inscription = NEW.id_inscription;
  IF v_statut <> 'VALIDE' THEN
    SIGNAL SQLSTATE '45000'
      SET MESSAGE_TEXT = 'Badge autorisé uniquement pour une inscription payée (statut VALIDE).';
  END IF;
END//
DELIMITER ;

-- =========================
-- 3) Hébergement (Chambres)
-- =========================

CREATE TABLE chambre (
  id_chambre    INT AUTO_INCREMENT PRIMARY KEY,
  numero        VARCHAR(20) NOT NULL,
  type          ENUM('STANDARD','VIP') NOT NULL,
  capacite_max  TINYINT UNSIGNED NOT NULL,
  CONSTRAINT uq_chambre_numero UNIQUE (numero),
  CONSTRAINT chk_chambre_capacite CHECK (capacite_max > 0)
) ENGINE=InnoDB;

-- Affectation d'une inscription à une chambre (historisable)
CREATE TABLE affectation_chambre (
  id_affectation_chambre INT AUTO_INCREMENT PRIMARY KEY,
  date_affectation       DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  id_inscription         INT NOT NULL,
  id_chambre             INT NOT NULL,
  CONSTRAINT fk_affectation_inscription
    FOREIGN KEY (id_inscription) REFERENCES inscription(id_inscription)
    ON DELETE CASCADE ON UPDATE CASCADE,
  CONSTRAINT fk_affectation_chambre
    FOREIGN KEY (id_chambre) REFERENCES chambre(id_chambre)
    ON DELETE RESTRICT ON UPDATE CASCADE
  -- Si tu veux max 1 chambre “active” par inscription, ajoute un flag et une contrainte UNIQUE filtrée (ou gère côté app)
) ENGINE=InnoDB;

-- =========================
-- 4) Ateliers : participation
-- =========================

-- Inscription d’un participant à un atelier
CREATE TABLE affectation_atelier (
  id_affectation_atelier INT AUTO_INCREMENT PRIMARY KEY,
  id_participant         INT NOT NULL,
  id_atelier             INT NOT NULL,
  CONSTRAINT fk_aff_atelier_participant
    FOREIGN KEY (id_participant) REFERENCES participant(id_participant)
    ON DELETE CASCADE ON UPDATE CASCADE,
  CONSTRAINT fk_aff_atelier_atelier
    FOREIGN KEY (id_atelier) REFERENCES atelier(id_atelier)
    ON DELETE CASCADE ON UPDATE CASCADE,
  -- éviter les doublons
  CONSTRAINT uq_affectation_atelier UNIQUE (id_participant, id_atelier)
) ENGINE=InnoDB;

-- =========================
-- 5) Index utiles
-- =========================
CREATE INDEX idx_inscription_participant ON inscription(id_participant);
CREATE INDEX idx_inscription_evenement   ON inscription(id_evenement);
CREATE INDEX idx_atelier_evenement       ON atelier(id_evenement);
CREATE INDEX idx_affch_inscription       ON affectation_chambre(id_inscription);
CREATE INDEX idx_affch_chambre           ON affectation_chambre(id_chambre);
CREATE INDEX idx_affat_participant       ON affectation_atelier(id_participant);
CREATE INDEX idx_affat_atelier           ON affectation_atelier(id_atelier);
