const { Sequelize } = require('sequelize');

async function cleanDb(name, host, port, password) {
  console.log(`\n--- Cleaning database: ${name} (${host}) ---`);
  try {
    const sequelize = new Sequelize(
      'defaultdb',
      'avnadmin',
      password,
      {
        host: host,
        port: port,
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

    await sequelize.authenticate();
    console.log(`Connected to ${name} successfully.`);
    
    // Truncate both uppercase and lowercase tables to be absolutely sure
    try {
      await sequelize.query('TRUNCATE TABLE reels;');
      console.log('Truncated lowercase "reels" successfully.');
    } catch (e) {
      console.log('Failed to truncate "reels":', e.message);
    }

    try {
      await sequelize.query('TRUNCATE TABLE Reels;');
      console.log('Truncated uppercase "Reels" successfully.');
    } catch (e) {
      console.log('Failed to truncate "Reels":', e.message);
    }

    await sequelize.close();
  } catch (err) {
    console.error(`Failed to clean ${name}:`, err.message);
  }
}

async function run() {
  // DB 1: meatapp
  await cleanDb(
    'meatapp-db',
    'meatapp-gokulplayconsolve4545-8448.i.aivencloud.com',
    17780,
    'AVNS_2hDHxr_Bnd7QeZngsW-'
  );

  // DB 2: mysql-11e08a86
  await cleanDb(
    'mysql-11e08a86',
    'mysql-11e08a86-gokulsundar4545-d8e6.a.aivencloud.com',
    11934,
    'AVNS_VXtQ3TfRVS_8uugWjuk'
  );

  process.exit(0);
}

run();
