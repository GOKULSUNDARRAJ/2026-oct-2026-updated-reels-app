const { Client } = require('ssh2');

const config = {
  host: '51.68.212.74',
  port: 22,
  username: 'ubuntu',
  password: 'BnHP&5z4GP7i'
};

const conn = new Client();
conn.on('ready', () => {
  const sql = `
    ALTER TABLE reels_users ADD COLUMN isRewardEnabled TINYINT(1) NOT NULL DEFAULT 1;
    UPDATE reels_users SET
      username = 'McDonalds',
      category = 'Chicken Burger',
      userPhoto = 'https://reels.cabera.com/uploads/admin_1792168340930_6261.jpg',
      coverImage = 'https://reels.cabera.com/uploads/admin_1792168292142_4730.jpg',
      cover = 'https://reels.cabera.com/uploads/admin_1792168292142_4730.jpg',
      bio = 'fast food\\n§CAT§Chicken Burger\\n§WEB§https://www.mcdonalds.com/gb/en-gb.html\\n§EMA§danuja+1@mydd.app\\n§COV§https://reels.cabera.com/uploads/admin_1792168292142_4730.jpg',
      address = 'Johanna St, Lower Marsh, London SE1 7RH, UK',
      location = 'London, UK',
      website = 'https://www.mcdonalds.com/gb/en-gb.html',
      openingHours = 'Mon - Sun: 10:00 AM - 12:00 AM',
      isRewardEnabled = 1
    WHERE id = 41;
    SELECT id, username, category, address, userPhoto, coverImage, isRewardEnabled, shopId FROM reels_users WHERE id = 41;
  `;
  conn.exec(`mysql -u reels_app -p'BnHP&5z4GP7!' reels -e "${sql.replace(/\n/g, ' ')}"`, (err, stream) => {
    if (err) throw err;
    let out = '';
    let errOut = '';
    stream.on('data', d => out += d);
    stream.stderr.on('data', d => errOut += d);
    stream.on('close', (code) => {
      console.log('EXIT CODE:', code);
      console.log('OUTPUT:\n', out);
      if (errOut) console.error('STDERR:', errOut);
      conn.end();
    });
  });
}).connect(config);
