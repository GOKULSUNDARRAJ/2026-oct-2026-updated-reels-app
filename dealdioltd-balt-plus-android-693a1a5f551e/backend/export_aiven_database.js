const fs = require('fs');
const path = require('path');
const { Sequelize } = require('sequelize');

async function exportDatabase() {
  const outputFile = path.join(__dirname, 'aiven_database_backup.sql');
  console.log('Connecting to Aiven MySQL database...');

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

  try {
    await sequelize.authenticate();
    console.log('Connected successfully! Exporting data...');

    let sqlDump = `-- ========================================================\n`;
    sqlDump += `-- Aiven Database Backup: defaultdb\n`;
    sqlDump += `-- Service: mysql-11e08a86-gokulsundar4545-d8e6.a.aivencloud.com:11934\n`;
    sqlDump += `-- Export Date: ${new Date().toISOString()}\n`;
    sqlDump += `-- ========================================================\n\n`;
    sqlDump += `SET FOREIGN_KEY_CHECKS = 0;\n\n`;

    const [tables] = await sequelize.query('SHOW TABLES;');

    for (const t of tables) {
      const tableName = Object.values(t)[0];
      console.log(`Exporting table: ${tableName}`);

      sqlDump += `-- --------------------------------------------------------\n`;
      sqlDump += `-- Table structure for table \`${tableName}\`\n`;
      sqlDump += `-- --------------------------------------------------------\n`;
      sqlDump += `DROP TABLE IF EXISTS \`${tableName}\`;\n`;

      const [createTableResult] = await sequelize.query(`SHOW CREATE TABLE \`${tableName}\`;`);
      const createTableSql = createTableResult[0]['Create Table'];
      sqlDump += `${createTableSql};\n\n`;

      const [rows] = await sequelize.query(`SELECT * FROM \`${tableName}\`;`);
      if (rows.length > 0) {
        sqlDump += `-- Dumping data for table \`${tableName}\` (${rows.length} rows)\n`;

        for (const row of rows) {
          const columns = Object.keys(row).map(c => `\`${c}\``).join(', ');
          const values = Object.values(row).map(val => {
            if (val === null || val === undefined) return 'NULL';
            if (typeof val === 'number') return val;
            if (typeof val === 'boolean') return val ? 1 : 0;
            if (val instanceof Date) return `'${val.toISOString().slice(0, 19).replace('T', ' ')}'`;
            if (typeof val === 'object') return `'${JSON.stringify(val).replace(/\\/g, '\\\\').replace(/'/g, "\\'")}'`;
            const strVal = String(val).replace(/\\/g, '\\\\').replace(/'/g, "\\'").replace(/\n/g, '\\n').replace(/\r/g, '\\r');
            return `'${strVal}'`;
          }).join(', ');

          sqlDump += `INSERT INTO \`${tableName}\` (${columns}) VALUES (${values});\n`;
        }
        sqlDump += `\n`;
      }
    }

    sqlDump += `SET FOREIGN_KEY_CHECKS = 1;\n`;

    fs.writeFileSync(outputFile, sqlDump, 'utf8');
    const stats = fs.statSync(outputFile);
    console.log(`\n Database export complete!`);
    console.log(`File saved: ${outputFile} (${(stats.size / 1024).toFixed(2)} KB)`);
  } catch (err) {
    console.error('Export failed:', err);
  } finally {
    await sequelize.close();
  }
}

exportDatabase();
