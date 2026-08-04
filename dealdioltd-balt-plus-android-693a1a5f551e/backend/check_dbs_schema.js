const { Sequelize } = require('sequelize');

async function checkTables(name, host, port, password, database) {
  console.log(`\n=== Checking: ${name} (${host}) ===`);
  try {
    const sequelize = new Sequelize(
      database,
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
    console.log('Connected.');
    const [results] = await sequelize.query('SHOW TABLES;');
    console.log('Tables:', results);
    
    for (const r of results) {
      const tableName = Object.values(r)[0];
      const [rows] = await sequelize.query(`SELECT COUNT(*) as count FROM ${tableName};`);
      console.log(`Table: ${tableName}, Rows:`, rows[0].count);
    }
    
    await sequelize.close();
  } catch (err) {
    console.error('Error:', err.message);
  }
}

async function run() {
  // DB 1: meatapp
  await checkTables(
    'meatapp-db',
    'meatapp-gokulplayconsolve4545-8448.i.aivencloud.com',
    17780,
    'AVNS_2hDHxr_Bnd7QeZngsW-',
    'defaultdb'
  );

  // DB 2: mysql-11e08a86
  await checkTables(
    'mysql-11e08a86',
    'mysql-11e08a86-gokulsundar4545-d8e6.a.aivencloud.com',
    11934,
    'AVNS_VXtQ3TfRVS_8uugWjuk',
    'defaultdb'
  );

  process.exit(0);
}

run();
