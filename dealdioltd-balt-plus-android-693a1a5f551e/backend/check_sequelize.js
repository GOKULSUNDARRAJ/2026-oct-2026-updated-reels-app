require('dotenv').config();
const { Reel } = require('./models');

async function check() {
  try {
    const reels = await Reel.findAll({ limit: 10 });
    console.log('Reels count in DB:', reels.length);
    console.log(JSON.stringify(reels, null, 2));
    process.exit(0);
  } catch (err) {
    console.error('Error querying reels:', err);
    process.exit(1);
  }
}

check();
