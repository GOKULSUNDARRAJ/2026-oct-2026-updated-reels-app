const { Client } = require('ssh2');

const config = {
  host: '51.68.212.74',
  port: 22,
  username: 'ubuntu',
  password: 'BnHP&5z4GP7i'
};

const conn = new Client();
conn.on('ready', () => {
  conn.exec('ls -lt /var/www/reels.cabera.com/backend/uploads/', (err, stream) => {
    if (err) throw err;
    let out = '';
    stream.on('data', d => out += d);
    stream.on('close', () => {
      console.log('UPLOADS ON SERVER:\n', out);
      conn.end();
    });
  });
}).connect(config);
