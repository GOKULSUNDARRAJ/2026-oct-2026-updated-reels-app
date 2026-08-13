require('dotenv').config();
const express = require('express');
const cors = require('cors');
const { sequelize } = require('./models');
const authRoutes = require('./routes/authRoutes');
const adminRoutes = require('./routes/adminRoutes');
const ChatMessage = require('./models/ChatMessage');

const path = require('path');
const admin = require('firebase-admin');

try {
  const serviceAccount = require('./serviceAccountKey.json');
  if (!admin.apps.length) {
    admin.initializeApp({
      credential: admin.credential.cert(serviceAccount)
    });
    console.log('🔥 Firebase Admin SDK initialized successfully');
  }
} catch (e) {
  console.error('🔥 Firebase Admin initialization warning:', e.message);
}

const app = express();
const PORT = process.env.PORT || 3000;

app.use(cors());
app.use('/uploads', express.static(path.join(__dirname, 'uploads')));
app.use((req, res, next) => {
  console.log(`[REQUEST] ${req.method} ${req.url}`);
  next();
});
app.use(express.json());
app.use(express.urlencoded({ extended: true }));

// Routes
app.get('/api', (req, res) => {
  res.status(200).json({ 
    status: 'success', 
    message: 'Balt Reels API is running',
    timestamp: new Date().toISOString()
  });
});

app.use('/api/auth', authRoutes);
app.use('/api/user', authRoutes); // Supports /api/user/checkRegister
app.use('/api/chat', authRoutes); // Supports direct /api/chat routes
app.use('/api/deals/templates', (req, res, next) => {
  req.url = '/deals/templates' + (req.url === '/' ? '' : req.url);
  adminRoutes(req, res, next);
});
app.use('/api/menu/items', (req, res, next) => {
  req.url = '/menu/items' + (req.url === '/' ? '' : req.url);
  adminRoutes(req, res, next);
});
app.use('/api/admin', adminRoutes);
app.use('/api/deals', adminRoutes);
app.use('/api/menu', adminRoutes);
app.use('/api', authRoutes);
app.use('/api', adminRoutes);

// Serve Static Frontend (Admin Panel)
const adminPanelPath = path.join(__dirname, '../admin-panel/dist');
app.use(express.static(adminPanelPath));

app.get('*', (req, res, next) => {
  if (req.url.startsWith('/api')) {
    return res.status(404).json({ error: 'Route not found' });
  }
  res.sendFile(path.join(adminPanelPath, 'index.html'), (err) => {
    if (err) {
      res.status(404).json({ error: 'Route not found' });
    }
  });
});

// Error handler
app.use((err, req, res, next) => {
  console.error('Server error:', err);
  res.status(500).json({ error: 'Internal server error', details: err.message });
});

// Start server, then sync database
app.listen(PORT, async () => {
  console.log(`Balt Reels API running on port ${PORT}`);
  
  try {
    await sequelize.query(`ALTER TABLE reels_users ADD COLUMN fcmToken VARCHAR(512) NULL;`).catch(() => {});
    await sequelize.query(`ALTER TABLE reels_users ADD COLUMN category VARCHAR(100) NULL;`).catch(() => {});
    await sequelize.query(`ALTER TABLE reels_users ADD COLUMN website VARCHAR(255) NULL;`).catch(() => {});
    await sequelize.query(`ALTER TABLE reels ADD COLUMN location VARCHAR(255) NULL;`).catch(() => {});
    await sequelize.query(`ALTER TABLE reels ADD COLUMN type VARCHAR(20) DEFAULT 'REEL';`).catch(() => {});
    await sequelize.query(`ALTER TABLE reels ADD COLUMN isMuted TINYINT(1) DEFAULT 0;`).catch(() => {});
    await sequelize.query(`ALTER TABLE reels ADD COLUMN userPhoto VARCHAR(512) NULL;`).catch(() => {});
  } catch (_) {}

  sequelize.sync()
    .then(async () => {
      console.log('MySQL database connected and synced');
      try {
        await sequelize.query(`
          CREATE TABLE IF NOT EXISTS chat_messages (
            id INT AUTO_INCREMENT PRIMARY KEY,
            sender_username VARCHAR(100) NOT NULL,
            receiver_username VARCHAR(100) NOT NULL,
            message_text TEXT NOT NULL,
            is_read TINYINT(1) DEFAULT 0,
            created_at DATETIME DEFAULT CURRENT_TIMESTAMP
          ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;
        `);
        console.log('💬 chat_messages table created/verified via Raw SQL');
        await sequelize.query(`ALTER TABLE reels ADD COLUMN location VARCHAR(255) NULL;`).catch(() => {});
        await sequelize.query(`ALTER TABLE reels ADD COLUMN type VARCHAR(20) DEFAULT 'REEL';`).catch(() => {});
        await sequelize.query(`ALTER TABLE reels ADD COLUMN isMuted TINYINT(1) DEFAULT 0;`).catch(() => {});
        await sequelize.query(`ALTER TABLE reels ADD COLUMN userPhoto VARCHAR(512) NULL;`).catch(() => {});
        const User = require('./models/User');
        const Reel = require('./models/Reel');
        const ReelLike = require('./models/ReelLike');
        const ReelComment = require('./models/ReelComment');
        const { Op } = require('sequelize');

        // Reset all likes count for all reels back to 0
        const [resetCount] = await Reel.update({ likes: '0' }, { where: {} });
        console.log(`🧹 Reset likes count to 0 for ${resetCount} reels.`);

        const count = await User.count({ where: { role: 'shopowner' } });
        if (count === 0) {
          await User.bulkCreate([
            {
              username: 'Burger Bistro 🍔',
              email: 'bistro@burger.com',
              phoneNumber: '+123456789',
              role: 'shopowner',
              bio: 'Gourmet craft burgers made from 100% grass-fed organic beef!'
            },
            {
              username: 'Pizzeria Romana 🍕',
              email: 'romana@pizza.com',
              phoneNumber: '+987654321',
              role: 'shopowner',
              bio: 'Authentic Roman stone-baked thin crust pizzas with fresh mozzarella!'
            },
            {
              username: 'Café de Flore ☕',
              email: 'flore@cafe.com',
              phoneNumber: '+112233445',
              role: 'shopowner',
              bio: 'Charming pastries, fresh croissants, and expert specialty coffee brewing.'
            }
          ]);
          console.log('🌱 Seeded mock restaurants successfully.');
        }
      } catch (seedErr) {
        console.error('Failed to seed database:', seedErr);
      }
    })
    .catch((err) => {
      console.error('Failed to sync database:', err.message);
      console.log('API is still running, but database routes will fail.');
    });
});
