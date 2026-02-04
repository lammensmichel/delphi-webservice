-- Script d'initialisation PostgreSQL pour Delphi Web Service

-- Table des utilisateurs
CREATE TABLE IF NOT EXISTS users (
    id SERIAL PRIMARY KEY,
    prenom VARCHAR(100) NOT NULL,
    nom VARCHAR(100) NOT NULL,
    email VARCHAR(255) NOT NULL UNIQUE,
    telephone VARCHAR(20),
    pays VARCHAR(5),
    newsletter BOOLEAN DEFAULT FALSE,
    date_inscription TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

-- Index pour les recherches
CREATE INDEX IF NOT EXISTS idx_users_email ON users(email);
CREATE INDEX IF NOT EXISTS idx_users_date ON users(date_inscription);

-- Quelques données de test
INSERT INTO users (prenom, nom, email, telephone, pays, newsletter) VALUES
    ('Jean', 'Dupont', 'jean.dupont@example.com', '0612345678', 'FR', true),
    ('Marie', 'Martin', 'marie.martin@example.com', '0698765432', 'BE', false)
ON CONFLICT (email) DO NOTHING;
