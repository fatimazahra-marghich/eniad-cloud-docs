-- Execute automatiquement au premier demarrage du conteneur MySQL
-- Les FICHIERS sont dans Azure Blob Storage ; la base ne garde que les comptes et les METADONNEES.

CREATE TABLE IF NOT EXISTS utilisateurs (
  id INT AUTO_INCREMENT PRIMARY KEY,
  nom VARCHAR(100) NOT NULL,
  email VARCHAR(190) NOT NULL UNIQUE,
  mot_de_passe CHAR(60) NOT NULL,            -- empreinte bcrypt, jamais le mot de passe en clair
  role ENUM('etudiant', 'admin') NOT NULL DEFAULT 'etudiant',
  cree_le TIMESTAMP DEFAULT CURRENT_TIMESTAMP
) CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS sessions (
  jeton CHAR(64) PRIMARY KEY,                -- SHA-256 du jeton envoye dans le cookie
  utilisateur_id INT NOT NULL,
  expire_le DATETIME NOT NULL,
  FOREIGN KEY (utilisateur_id) REFERENCES utilisateurs(id) ON DELETE CASCADE,
  INDEX idx_expire (expire_le)
);

CREATE TABLE IF NOT EXISTS documents (
  id INT AUTO_INCREMENT PRIMARY KEY,
  titre VARCHAR(200) NOT NULL,
  module VARCHAR(100) NOT NULL,
  description TEXT,
  utilisateur_id INT NOT NULL,
  nom_fichier VARCHAR(255) NOT NULL,
  blob_nom VARCHAR(400) NOT NULL UNIQUE,
  type_mime VARCHAR(150),
  taille BIGINT NOT NULL,
  telechargements INT NOT NULL DEFAULT 0,
  cree_le TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
  FOREIGN KEY (utilisateur_id) REFERENCES utilisateurs(id),
  INDEX idx_module (module)
) CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
