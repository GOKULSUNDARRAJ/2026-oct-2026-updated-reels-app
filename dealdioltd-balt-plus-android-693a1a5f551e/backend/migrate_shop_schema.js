require('dotenv').config();
const { sequelize } = require('./models');

async function migrate() {
  console.log('Starting migration...');
  const userColumns = [
    { name: 'coverImage', type: 'VARCHAR(512) NULL' },
    { name: 'address', type: 'VARCHAR(255) NULL' },
    { name: 'location', type: 'VARCHAR(255) NULL' },
    { name: 'latitude', type: 'DOUBLE NULL' },
    { name: 'longitude', type: 'DOUBLE NULL' },
    { name: 'openingHours', type: "VARCHAR(255) DEFAULT 'Mon - Sun: 10:00 AM - 11:00 PM'" },
    { name: 'status', type: "VARCHAR(50) DEFAULT 'active'" },
    { name: 'isVerified', type: 'TINYINT(1) DEFAULT 0' }
  ];

  for (const col of userColumns) {
    try {
      await sequelize.query(`ALTER TABLE reels_users ADD COLUMN ${col.name} ${col.type};`);
      console.log(`Added column reels_users.${col.name}`);
    } catch (err) {
      if (err.message.includes('Duplicate column') || err.message.includes('already exists')) {
        console.log(`Column reels_users.${col.name} already exists.`);
      } else {
        console.warn(`reels_users.${col.name}: ${err.message}`);
      }
    }
  }

  const reelColumns = [
    { name: 'userId', type: 'INT NULL' },
    { name: 'isPublished', type: 'TINYINT(1) DEFAULT 1' },
    { name: 'status', type: "VARCHAR(50) DEFAULT 'published'" }
  ];

  for (const col of reelColumns) {
    try {
      await sequelize.query(`ALTER TABLE reels ADD COLUMN ${col.name} ${col.type};`);
      console.log(`Added column reels.${col.name}`);
    } catch (err) {
      if (err.message.includes('Duplicate column') || err.message.includes('already exists')) {
        console.log(`Column reels.${col.name} already exists.`);
      } else {
        console.warn(`reels.${col.name}: ${err.message}`);
      }
    }
  }

  // Update existing shopowners if needed
  try {
    await sequelize.query(`
      UPDATE reels_users 
      SET isVerified = 1 
      WHERE role = 'shopowner' AND isVerified IS NULL;
    `);
  } catch (_) {}

  // Link existing reels to user IDs by matching username
  try {
    await sequelize.query(`
      UPDATE reels r
      JOIN reels_users u ON LOWER(TRIM(r.username)) = LOWER(TRIM(u.username))
      SET r.userId = u.id
      WHERE r.userId IS NULL;
    `);
    console.log('Linked existing reels to users via username');
  } catch (err) {
    console.warn('Reel-user link warning:', err.message);
  }

  console.log('Migration finished successfully!');
  process.exit(0);
}

migrate().catch(e => {
  console.error('Migration failed:', e);
  process.exit(1);
});
