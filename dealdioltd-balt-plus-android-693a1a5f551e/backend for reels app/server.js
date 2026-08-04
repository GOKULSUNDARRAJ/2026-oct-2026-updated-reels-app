const express = require('express');
const cors = require('cors');
const mysql = require('mysql2/promise');
const admin = require('firebase-admin');
const dotenv = require('dotenv');

dotenv.config();

const app = express();
app.use(cors());
app.use(express.json());

// Initialize Firebase Admin (Needs service account key)
// admin.initializeApp({
//   credential: admin.credential.cert(require('./firebase-service-account.json'))
// });

// Database connection pool
const db = mysql.createPool({
  host: process.env.DB_HOST || 'localhost',
  user: process.env.DB_USER || 'root',
  password: process.env.DB_PASSWORD || '',
  database: process.env.DB_NAME || 'reels_app',
  waitForConnections: true,
  connectionLimit: 10,
  queueLimit: 0
});

// Test DB Connection
db.getConnection()
  .then(conn => {
    console.log('Connected to MySQL Database');
    conn.release();
  })
  .catch(err => {
    console.error('Failed to connect to MySQL:', err.message);
  });

// Routes
const authRoutes = require('./routes/auth')(db, admin);
const adminRoutes = require('./routes/admin')(db);

app.use('/api/auth', authRoutes);
app.use('/api/admin', adminRoutes);

app.get('/', (req, res) => {
  res.send('Reels App API is running');
});

const PORT = process.env.PORT || 3000;
app.listen(PORT, () => {
  console.log(`Server listening on port ${PORT}`);
});
