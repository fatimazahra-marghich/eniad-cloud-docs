// ENIAD Cloud Docs - Plateforme de partage de documents de cours
// Node.js / Express + MySQL (metadonnees) + Azure Blob Storage (fichiers)
const express = require('express');
const multer = require('multer');
const mysql = require('mysql2/promise');
const crypto = require('crypto');
const os = require('os');
const path = require('path');
const { BlobServiceClient, BlobSASPermissions } = require('@azure/storage-blob');

const PORT = process.env.PORT || 3000;
const MAX_MB = Number(process.env.MAX_FILE_MB || 20);
const CONTAINER = process.env.BLOB_CONTAINER || 'documents';
const ALLOWED_EXT = ['.pdf', '.doc', '.docx', '.ppt', '.pptx', '.xls', '.xlsx', '.txt', '.zip', '.png', '.jpg', '.jpeg'];

if (!process.env.AZURE_STORAGE_CONNECTION_STRING) {
  console.error('Variable AZURE_STORAGE_CONNECTION_STRING manquante (voir .env.example)');
  process.exit(1);
}

// ---------- Azure Blob Storage ----------
const blobService = BlobServiceClient.fromConnectionString(process.env.AZURE_STORAGE_CONNECTION_STRING);
const container = blobService.getContainerClient(CONTAINER);

// ---------- MySQL ----------
const dbConfig = {
  host: process.env.DB_HOST || 'localhost',
  port: Number(process.env.DB_PORT || 3306),
  user: process.env.DB_USER || 'app',
  password: process.env.DB_PASSWORD || 'app',
  database: process.env.DB_NAME || 'clouddocs',
  waitForConnections: true,
  connectionLimit: 10,
};
let pool;

async function connectWithRetry(retries = 30, delayMs = 3000) {
  for (let i = 1; i <= retries; i++) {
    try {
      pool = mysql.createPool(dbConfig);
      await pool.query('SELECT 1');
      console.log('Connexion MySQL OK');
      return;
    } catch (err) {
      console.log(`MySQL pas encore pret (${i}/${retries}) : ${err.code || err.message}`);
      await new Promise((r) => setTimeout(r, delayMs));
    }
  }
  throw new Error('Impossible de se connecter a MySQL');
}

// ---------- Upload (en memoire puis envoi vers Blob) ----------
const upload = multer({
  storage: multer.memoryStorage(),
  limits: { fileSize: MAX_MB * 1024 * 1024 },
  fileFilter: (req, file, cb) => {
    const ext = path.extname(file.originalname).toLowerCase();
    if (ALLOWED_EXT.includes(ext)) return cb(null, true);
    cb(new Error(`Type de fichier non autorise (${ext || 'sans extension'})`));
  },
});

const app = express();
app.disable('x-powered-by');
app.use(express.json());
app.use(express.static(path.join(__dirname, 'public')));

// Etat de l'infrastructure (utile pour la demo et la supervision)
app.get('/api/health', async (req, res) => {
  const out = { status: 'ok', hostname: os.hostname(), platform: `${os.type()} ${os.release()}`, uptime_s: Math.round(process.uptime()) };
  try { await pool.query('SELECT 1'); out.database = 'up'; } catch (_) { out.database = 'down'; }
  try { await container.getProperties(); out.blob_storage = 'up'; out.storage_account = blobService.accountName; out.container = CONTAINER; } catch (_) { out.blob_storage = 'down'; }
  res.json(out);
});

app.get('/api/stats', async (req, res) => {
  try {
    const [[s]] = await pool.query(
      'SELECT COUNT(*) AS documents, COALESCE(SUM(taille),0) AS taille_totale, COALESCE(SUM(telechargements),0) AS telechargements, COUNT(DISTINCT module) AS modules FROM documents'
    );
    res.json(s);
  } catch (err) { res.status(500).json({ error: err.message }); }
});

app.get('/api/modules', async (req, res) => {
  try {
    const [rows] = await pool.query('SELECT module, COUNT(*) AS n FROM documents GROUP BY module ORDER BY module');
    res.json(rows);
  } catch (err) { res.status(500).json({ error: err.message }); }
});

app.get('/api/documents', async (req, res) => {
  const { q, module } = req.query;
  const where = [];
  const params = [];
  if (q) { where.push('(titre LIKE ? OR description LIKE ? OR auteur LIKE ? OR nom_fichier LIKE ?)'); params.push(...Array(4).fill(`%${q}%`)); }
  if (module) { where.push('module = ?'); params.push(module); }
  const sql = `SELECT id, titre, module, auteur, description, nom_fichier, type_mime, taille, telechargements, cree_le
               FROM documents ${where.length ? 'WHERE ' + where.join(' AND ') : ''} ORDER BY cree_le DESC, id DESC`;
  try {
    const [rows] = await pool.query(sql, params);
    res.json(rows);
  } catch (err) { res.status(500).json({ error: err.message }); }
});

app.post('/api/documents', (req, res) => {
  upload.single('fichier')(req, res, async (err) => {
    if (err) {
      const msg = err.code === 'LIMIT_FILE_SIZE' ? `Fichier trop volumineux (max ${MAX_MB} Mo)` : err.message;
      return res.status(400).json({ error: msg });
    }
    const { titre, module, auteur, description } = req.body || {};
    if (!req.file) return res.status(400).json({ error: 'Aucun fichier envoye' });
    if (!titre || !module || !auteur) return res.status(400).json({ error: 'Titre, module et auteur sont obligatoires' });

    // Nom unique dans le conteneur : <module>/<uuid>-<nom-nettoye>
    const original = Buffer.from(req.file.originalname, 'latin1').toString('utf8');
    const safe = original.normalize('NFD').replace(/[̀-ͯ]/g, '').replace(/[^a-zA-Z0-9._-]/g, '_');
    const safeModule = module.trim().replace(/[^a-zA-Z0-9_-]/g, '_') || 'divers';
    const blobName = `${safeModule}/${crypto.randomUUID()}-${safe}`;

    try {
      const blockBlob = container.getBlockBlobClient(blobName);
      await blockBlob.uploadData(req.file.buffer, {
        blobHTTPHeaders: { blobContentType: req.file.mimetype || 'application/octet-stream' },
        metadata: { module: safeModule },
      });
      const [r] = await pool.query(
        'INSERT INTO documents (titre, module, auteur, description, nom_fichier, blob_nom, type_mime, taille) VALUES (?, ?, ?, ?, ?, ?, ?, ?)',
        [titre.trim(), module.trim(), auteur.trim(), (description || '').trim() || null, original, blobName, req.file.mimetype, req.file.size]
      );
      res.status(201).json({ id: r.insertId, titre, module, auteur, nom_fichier: original, taille: req.file.size });
    } catch (e) {
      console.error(e);
      res.status(500).json({ error: 'Echec de l\'envoi vers Azure Blob Storage : ' + e.message });
    }
  });
});

// Telechargement : lien SAS temporaire (lecture seule, 10 min). Le conteneur reste prive.
// En local (emulateur Azurite), DOWNLOAD_MODE=proxy fait passer le fichier par le serveur.
app.get('/api/documents/:id/download', async (req, res) => {
  try {
    const [[doc]] = await pool.query('SELECT * FROM documents WHERE id = ?', [req.params.id]);
    if (!doc) return res.status(404).json({ error: 'Document introuvable' });
    const blob = container.getBlobClient(doc.blob_nom);
    if (process.env.DOWNLOAD_MODE === 'proxy') {
      const dl = await blob.download();
      await pool.query('UPDATE documents SET telechargements = telechargements + 1 WHERE id = ?', [doc.id]);
      res.setHeader('Content-Type', doc.type_mime || 'application/octet-stream');
      res.setHeader('Content-Disposition', `attachment; filename*=UTF-8''${encodeURIComponent(doc.nom_fichier)}`);
      return dl.readableStreamBody.pipe(res);
    }
    const url = await blob.generateSasUrl({
      permissions: BlobSASPermissions.parse('r'),
      expiresOn: new Date(Date.now() + 10 * 60 * 1000),
      contentDisposition: `attachment; filename*=UTF-8''${encodeURIComponent(doc.nom_fichier)}`,
    });
    await pool.query('UPDATE documents SET telechargements = telechargements + 1 WHERE id = ?', [doc.id]);
    res.redirect(302, url);
  } catch (err) { res.status(500).json({ error: err.message }); }
});

app.delete('/api/documents/:id', async (req, res) => {
  try {
    const [[doc]] = await pool.query('SELECT blob_nom FROM documents WHERE id = ?', [req.params.id]);
    if (!doc) return res.status(404).json({ error: 'Document introuvable' });
    await container.getBlobClient(doc.blob_nom).deleteIfExists();
    await pool.query('DELETE FROM documents WHERE id = ?', [req.params.id]);
    res.status(204).end();
  } catch (err) { res.status(500).json({ error: err.message }); }
});

(async () => {
  try {
    await connectWithRetry();
    await container.createIfNotExists(); // prive par defaut (pas d'acces public)
    console.log(`Conteneur Blob "${CONTAINER}" pret sur le compte ${blobService.accountName}`);
    app.listen(PORT, () => console.log(`ENIAD Cloud Docs demarre sur le port ${PORT}`));
  } catch (err) {
    console.error(err.message);
    process.exit(1);
  }
})();
