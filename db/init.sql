-- Execute automatiquement au premier demarrage du conteneur MySQL
-- Les FICHIERS sont dans Azure Blob Storage ; cette table ne garde que les METADONNEES.
CREATE TABLE IF NOT EXISTS documents (
  id INT AUTO_INCREMENT PRIMARY KEY,
  titre VARCHAR(200) NOT NULL,
  module VARCHAR(100) NOT NULL,
  auteur VARCHAR(100) NOT NULL,
  description TEXT,
  nom_fichier VARCHAR(255) NOT NULL,
  blob_nom VARCHAR(400) NOT NULL UNIQUE,
  type_mime VARCHAR(150),
  taille BIGINT NOT NULL,
  telechargements INT NOT NULL DEFAULT 0,
  cree_le TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
  INDEX idx_module (module)
) CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
