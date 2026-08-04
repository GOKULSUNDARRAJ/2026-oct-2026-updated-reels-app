const { Sequelize } = require('sequelize');

const sequelize = new Sequelize(
  'defaultdb',
  'avnadmin',
  'AVNS_VXtQ3TfRVS_8uugWjuk',
  {
    host: 'mysql-11e08a86-gokulsundar4545-d8e6.a.aivencloud.com',
    port: 11934,
    dialect: 'mysql',
    dialectOptions: {
      ssl: {
        require: true,
        rejectUnauthorized: false
      }
    },
    logging: false,
  }
);

async function run() {
  try {
    await sequelize.authenticate();
    console.log('Connected to mysql-11e08a86 successfully.');
    
    // Truncate Reels table
    await sequelize.query('TRUNCATE TABLE Reels;');
    console.log('Successfully deleted all reels from the database!');
    process.exit(0);
  } catch (err) {
    console.error('Error deleting reels:', err);
    process.exit(1);
  }
}

run();
