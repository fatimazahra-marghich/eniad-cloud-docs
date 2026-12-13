// Sauvegardes de la base MySQL dans Azure Blob Storage (conteneur "sauvegardes").
// Lance dans le conteneur app (il a deja la chaine de connexion Azure) par deploy/backup.sh et deploy/restore.sh.
//   node scripts/sauvegarde.js envoyer            lit une sauvegarde .sql.gz sur l'entree standard et l'envoie
//   node scripts/sauvegarde.js lister             liste les sauvegardes, de la plus recente a la plus ancienne
//   node scripts/sauvegarde.js recuperer [nom]    ecrit une sauvegarde (la plus recente par defaut) sur la sortie standard
const { BlobServiceClient } = require('@azure/storage-blob');

const CONTENEUR = process.env.BACKUP_CONTAINER || 'sauvegardes';
const service = BlobServiceClient.fromConnectionString(process.env.AZURE_STORAGE_CONNECTION_STRING);
const conteneur = service.getContainerClient(CONTENEUR);
const base = process.env.DB_NAME || 'clouddocs';

async function lister() {
  const liste = [];
  for await (const b of conteneur.listBlobsFlat({ prefix: 'mysql/' })) {
    liste.push({ nom: b.name, taille: b.properties.contentLength, date: b.properties.lastModified, niveau: b.properties.accessTier });
  }
  return liste.sort((a, b) => b.date - a.date);
}

(async () => {
  const action = process.argv[2];
  if (action === 'envoyer') {
    await conteneur.createIfNotExists();
    const horodatage = new Date().toISOString().replace(/[:.]/g, '-').slice(0, 19);
    const nom = `mysql/${base}-${horodatage}.sql.gz`;
    await conteneur.getBlockBlobClient(nom).uploadStream(process.stdin, 4 * 1024 * 1024, 4, {
      blobHTTPHeaders: { blobContentType: 'application/gzip' },
    });
    const props = await conteneur.getBlobClient(nom).getProperties();
    if (props.contentLength < 100) {
      await conteneur.getBlobClient(nom).deleteIfExists(); // ne pas garder une sauvegarde vide : elle serait restaurée en premier
      throw new Error(`Sauvegarde anormalement petite (${props.contentLength} octets), supprimée : vérifiez mysqldump`);
    }
    console.log(`Sauvegarde envoyée : ${CONTENEUR}/${nom} (${Math.round(props.contentLength / 1024)} Ko)`);
  } else if (action === 'lister') {
    const liste = await lister();
    if (!liste.length) return console.log('Aucune sauvegarde.');
    for (const s of liste) console.log(`${s.date.toISOString()}  ${String(Math.round(s.taille / 1024)).padStart(6)} Ko  ${s.niveau || ''}  ${s.nom}`);
  } else if (action === 'recuperer') {
    const nom = process.argv[3] || (await lister())[0]?.nom;
    if (!nom) throw new Error('Aucune sauvegarde à récupérer.');
    console.error(`Récupération de ${CONTENEUR}/${nom}`);
    const dl = await conteneur.getBlobClient(nom).download();
    dl.readableStreamBody.pipe(process.stdout);
  } else {
    console.error('Usage : node scripts/sauvegarde.js envoyer | lister | recuperer [nom]');
    process.exit(2);
  }
})().catch((err) => { console.error('Erreur :', err.message); process.exit(1); });
