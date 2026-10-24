require('dotenv').config();
const { sequelize } = require('./models');

async function migratePublishFields() {
  console.log('Migrating reels publish fields...');

  const columnsToAdd = [
    { name: 'adminPublished', type: 'TINYINT(1) NOT NULL DEFAULT 1' },
    { name: 'shopPublished', type: 'TINYINT(1) NOT NULL DEFAULT 1' },
    { name: 'unpublishedReason', type: 'VARCHAR(255) NULL' },
    { name: 'unpublishedAt', type: 'DATETIME NULL' }
  ];

  for (const col of columnsToAdd) {
    try {
      await sequelize.query(`ALTER TABLE reels ADD COLUMN ${col.name} ${col.type};`);
      console.log(`Added column reels.${col.name}`);
    } catch (err) {
      if (err.message.includes('Duplicate column') || err.message.includes('already exists')) {
        console.log(`Column reels.${col.name} already exists.`);
      } else {
        console.warn(`reels.${col.name} error:`, err.message);
      }
    }
  }

  try {
    // Populate defaults for existing records where null
    await sequelize.query(`
      UPDATE reels 
      SET adminPublished = 1 
      WHERE adminPublished IS NULL;
    `);
    await sequelize.query(`
      UPDATE reels 
      SET shopPublished = 1 
      WHERE shopPublished IS NULL;
    `);
    await sequelize.query(`
      UPDATE reels 
      SET isPublished = (adminPublished = 1 AND shopPublished = 1);
    `);
    console.log('Successfully synced default values for reels publish fields.');
  } catch (err) {
    console.error('Error syncing publish defaults:', err.message);
  }

  const [cols] = await sequelize.query('DESCRIBE reels;');
  console.log('Reels table columns now:');
  cols.forEach(c => console.log(` - ${c.Field} (${c.Type}, Default: ${c.Default})`));

  process.exit(0);
}

migratePublishFields().catch(err => {
  console.error('Migration failed:', err);
  process.exit(1);
});
