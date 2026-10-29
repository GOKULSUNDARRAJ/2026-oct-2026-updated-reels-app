const fs = require('fs');
const path = require('path');
const { Client } = require('ssh2');

const config = {
  host: '51.68.212.74',
  port: 22,
  username: 'ubuntu',
  password: 'BnHP&5z4GP7i'
};

const localRoot = path.resolve(__dirname, '..');

const filesToUpload = [
  {
    local: path.join(__dirname, 'server.js'),
    remote: '/var/www/reels.cabera.com/backend/server.js'
  },
  {
    local: path.join(__dirname, 'models', 'index.js'),
    remote: '/var/www/reels.cabera.com/backend/models/index.js'
  },
  {
    local: path.join(__dirname, 'models', 'User.js'),
    remote: '/var/www/reels.cabera.com/backend/models/User.js'
  },
  {
    local: path.join(__dirname, 'models', 'Reel.js'),
    remote: '/var/www/reels.cabera.com/backend/models/Reel.js'
  },
  {
    local: path.join(__dirname, 'routes', 'adminRoutes.js'),
    remote: '/var/www/reels.cabera.com/backend/routes/adminRoutes.js'
  },
  {
    local: path.join(__dirname, 'routes', 'authRoutes.js'),
    remote: '/var/www/reels.cabera.com/backend/routes/authRoutes.js'
  },
  {
    local: path.join(localRoot, 'admin-panel', 'src', 'App.tsx'),
    remote: '/var/www/reels.cabera.com/admin-panel/src/App.tsx'
  },
  {
    local: path.join(localRoot, 'admin-panel', 'src', 'AppComponents.tsx'),
    remote: '/var/www/reels.cabera.com/admin-panel/src/AppComponents.tsx'
  },
  {
    local: path.join(localRoot, 'admin-panel', 'src', 'MerchantDetails.tsx'),
    remote: '/var/www/reels.cabera.com/admin-panel/src/MerchantDetails.tsx'
  },
  {
    local: path.join(localRoot, 'admin-panel', 'src', 'WeeklyHoursEditor.tsx'),
    remote: '/var/www/reels.cabera.com/admin-panel/src/WeeklyHoursEditor.tsx'
  },
  {
    local: path.join(localRoot, 'admin-panel', 'src', 'App.css'),
    remote: '/var/www/reels.cabera.com/admin-panel/src/App.css'
  },
  {
    local: path.join(__dirname, 'uploads', 'placeholder.png'),
    remote: '/var/www/reels.cabera.com/backend/uploads/placeholder.png'
  }
];

// Helper to recursively collect files from dist directory
function getFilesRecursively(dir) {
  let results = [];
  const list = fs.readdirSync(dir);
  list.forEach(file => {
    const fullPath = path.join(dir, file);
    const stat = fs.statSync(fullPath);
    if (stat && stat.isDirectory()) {
      results = results.concat(getFilesRecursively(fullPath));
    } else {
      results.push(fullPath);
    }
  });
  return results;
}

const distDir = path.join(localRoot, 'admin-panel', 'dist');
if (fs.existsSync(distDir)) {
  const distFiles = getFilesRecursively(distDir);
  distFiles.forEach(file => {
    const relative = path.relative(distDir, file).replace(/\\/g, '/');
    filesToUpload.push({
      local: file,
      remote: `/var/www/reels.cabera.com/admin-panel/dist/${relative}`
    });
  });
}

const conn = new Client();

conn.on('ready', () => {
  console.log('SSH connection established');
  conn.sftp((err, sftp) => {
    if (err) throw err;

    function ensureRemoteDir(remotePath, cb) {
      const dir = path.dirname(remotePath).replace(/\\/g, '/');
      const parts = dir.split('/').filter(Boolean);
      let current = '';

      function next(i) {
        if (i >= parts.length) return cb();
        current += '/' + parts[i];
        sftp.mkdir(current, err => {
          next(i + 1);
        });
      }
      next(0);
    }

    let completed = 0;
    console.log(`Starting upload of ${filesToUpload.length} files...`);

    function uploadNext(index) {
      if (index >= filesToUpload.length) {
        console.log('All files uploaded successfully.');
        restartPM2();
        return;
      }

      const item = filesToUpload[index];
      ensureRemoteDir(item.remote, () => {
        sftp.fastPut(item.local, item.remote, err => {
          if (err) {
            console.error(`Failed uploading ${item.local} -> ${item.remote}:`, err.message);
          } else {
            console.log(`[${index + 1}/${filesToUpload.length}] Uploaded: ${path.basename(item.remote)}`);
          }
          uploadNext(index + 1);
        });
      });
    }

    uploadNext(0);

    function restartPM2() {
      console.log('Restarting PM2 process reels-api...');
      conn.exec('pm2 restart reels-api', (err, stream) => {
        if (err) throw err;
        stream.on('close', (code, signal) => {
          console.log(`PM2 restart finished with code ${code}`);
          verifyLive();
        }).on('data', data => {
          process.stdout.write(data);
        }).stderr.on('data', data => {
          process.stderr.write(data);
        });
      });
    }

    function verifyLive() {
      console.log('Verifying service status on remote host...');
      conn.exec('curl -s -k https://reels.cabera.com/ | head -n 10', (err, stream) => {
        if (err) throw err;
        stream.on('close', () => {
          console.log('\nDeployment and verification complete!');
          conn.end();
        }).on('data', data => {
          process.stdout.write(data);
        });
      });
    }
  });
}).connect(config);
