const express = require('express');
const router = express.Router();
const jwt = require('jsonwebtoken');
const { User } = require('../models');

// Middleware to verify admin JWT token
const requireAdmin = (req, res, next) => {
  try {
    const authHeader = req.headers.authorization;
    if (!authHeader) return res.status(401).json({ error: 'No token provided' });

    const token = authHeader.split(' ')[1];
    const decoded = jwt.verify(token, process.env.JWT_SECRET || 'balt_reels_secret');
    
    if (decoded.role !== 'admin') {
      return res.status(403).json({ error: 'Admin access required' });
    }
    
    req.admin = decoded;
    next();
  } catch (err) {
    res.status(401).json({ error: 'Invalid or expired token' });
  }
};

// GET /api/admin/users — List all users
router.get('/users', requireAdmin, async (req, res) => {
  try {
    const users = await User.findAll({
      order: [['created_at', 'DESC']]
    });
    res.json(users);
  } catch (err) {
    console.error('Fetch users error:', err);
    res.status(500).json({ error: 'Failed to fetch users' });
  }
});

// POST /api/admin/create-shopowner — Create a shopowner account
router.post('/create-shopowner', requireAdmin, async (req, res) => {
  try {
    const { username, email, password, phoneNumber } = req.body;
    if (!email || !password || !username) {
      return res.status(400).json({ error: 'Username, email, and password are required' });
    }

    // Check if email already exists
    const existing = await User.findOne({ where: { email } });
    if (existing) {
      return res.status(400).json({ error: 'A user with this email already exists' });
    }

    const shopOwner = await User.create({
      username,
      email,
      password,
      phoneNumber,
      role: 'shopowner'
    });

    res.json({ message: 'Shop owner created successfully', user: shopOwner });
  } catch (err) {
    console.error('Create shopowner error:', err);
    res.status(500).json({ error: 'Failed to create shop owner' });
  }
});

// GET /api/admin/dashboard-stats — Dashboard statistics
router.get('/dashboard-stats', requireAdmin, async (req, res) => {
  try {
    const totalUsers = await User.count();
    res.json({ totalUsers });
  } catch (err) {
    console.error('Dashboard stats error:', err);
    res.status(500).json({ error: 'Failed to fetch stats' });
  }
});

// DELETE /api/admin/users/:id — Delete a user
router.delete('/users/:id', requireAdmin, async (req, res) => {
  try {
    const user = await User.findByPk(req.params.id);
    if (!user) return res.status(404).json({ error: 'User not found' });

    await user.destroy();
    res.json({ message: 'User deleted successfully' });
  } catch (err) {
    console.error('Delete user error:', err);
    res.status(500).json({ error: 'Failed to delete user' });
  }
});

// PUT /api/admin/users/:id/location — Update user/shop location after registration
router.put('/users/:id/location', requireAdmin, async (req, res) => {
  try {
    const { location, address, latitude, longitude } = req.body;
    const user = await User.findByPk(req.params.id);
    if (!user) return res.status(404).json({ error: 'User not found' });

    if (location) user.location = location;
    if (address) user.address = address;
    if (latitude) user.latitude = latitude;
    if (longitude) user.longitude = longitude;

    await user.save();
    res.json({ message: 'Shop location updated successfully', user });
  } catch (err) {
    console.error('Update user location error:', err);
    res.status(500).json({ error: 'Failed to update location' });
  }
});

module.exports = router;
