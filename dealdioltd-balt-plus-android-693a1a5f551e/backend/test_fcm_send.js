require('dotenv').config();
const { sequelize } = require('./models');

async function listUsers() {
  const [users] = await sequelize.query(`SELECT id, username, fcmToken FROM reels_users;`);
  console.log('All users in DB:', users);
  process.exit(0);
}

listUsers();
