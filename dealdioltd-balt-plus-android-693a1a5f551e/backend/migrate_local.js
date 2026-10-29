const sequelize = require('./config/database');

async function migrate() {
  try {
    await sequelize.query('ALTER TABLE reels_users ADD COLUMN isRewardEnabled TINYINT(1) NOT NULL DEFAULT 1;');
    console.log('Local DB migrated: isRewardEnabled added');
  } catch (e) {
    if (e.message.includes('Duplicate column')) {
      console.log('Column isRewardEnabled already exists in local DB');
    } else {
      console.error('Error:', e.message);
    }
  } finally {
    process.exit(0);
  }
}
migrate();
