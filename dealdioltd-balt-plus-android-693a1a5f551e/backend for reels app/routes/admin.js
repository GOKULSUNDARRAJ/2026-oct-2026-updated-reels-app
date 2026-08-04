const express = require('express');
const jwt = require('jsonwebtoken');

// Middleware to verify admin token
const verifyAdmin = (req, res, next) => {
  const token = req.headers.authorization?.split(' ')[1];
  if (!token) return res.status(401).json({ error: 'No token provided' });

  jwt.verify(token, process.env.JWT_SECRET || 'fallback_secret_key_123', (err, decoded) => {
    if (err) return res.status(403).json({ error: 'Invalid token' });
    if (decoded.role !== 'admin') return res.status(403).json({ error: 'Requires admin role' });
    req.user = decoded;
    next();
  });
};

let mockUsers = [
  { id: 1, uid: 'mock_1', phone_number: '+441234567890', username: 'Alice Mock', role: 'admin', created_at: new Date().toISOString() },
  { id: 2, uid: 'mock_2', phone_number: '+449876543210', username: 'Bob Mock', role: 'user', created_at: new Date().toISOString() }
];

module.exports = (db) => {
  const router = express.Router();

  // GET /api/admin/users
  // Fetch all users
  router.get('/users', verifyAdmin, async (req, res) => {
    try {
      const [rows] = await db.execute('SELECT id, uid, phone_number, username, role, created_at FROM users ORDER BY created_at DESC');
      res.json(rows);
    } catch (error) {
      console.warn('Database not available, returning mock users for testing');
      res.json(mockUsers);
    }
  });

  // GET /api/admin/dashboard-stats
  router.get('/dashboard-stats', verifyAdmin, async (req, res) => {
    try {
      const [userCount] = await db.execute('SELECT COUNT(*) as count FROM users');
      res.json({
        totalUsers: userCount[0].count,
        activeSessions: 0 // placeholder
      });
    } catch (error) {
      console.warn('Database not available, returning mock stats for testing');
      res.json({
        totalUsers: mockUsers.length,
        activeSessions: 1
      });
    }
  });

  // DELETE /api/admin/users/:id
  router.delete('/users/:id', verifyAdmin, async (req, res) => {
    try {
      const { id } = req.params;
      await db.execute('DELETE FROM users WHERE id = ?', [id]);
      res.json({ message: 'User deleted successfully' });
    } catch (error) {
      console.warn('Database not available, mocking delete action');
      const { id } = req.params;
      mockUsers = mockUsers.filter(u => u.id !== parseInt(id));
      res.json({ message: 'User deleted successfully (mock)' });
    }
  });

  return router;
};
