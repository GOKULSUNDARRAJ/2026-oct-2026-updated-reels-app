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

  // --- DEAL TEMPLATES API ---
  let mockDealTemplates = {
    'Recommended': [
      { id: 'curry-meal', title: 'Curry, Rice & Naan Deal', description: 'Complete single meal', product: 'Chicken Tikka Masala', price: '£13.99', channel: 'In restaurant only', buy: 'Chicken Tikka Masala', get: 'Rice & Naan' },
      { id: 'biryani-combo', title: 'Biryani & Starter Combo', description: 'Selected biryani and starter', product: 'Chicken Biryani & Samosa', price: '£14.99', channel: 'In restaurant & Takeaway', buy: 'Chicken Biryani', get: 'Samosa Starter' }
    ],
    'Meal deals': [
      { id: 'burger-meal', title: 'Burger, Fries & Drink Deal', description: 'Burger + fries + drink', product: 'Classic Smash Burger', price: '£11.99', channel: 'App, delivery & collection', buy: 'Smash Burger', get: 'Fries & Drink' }
    ]
  };

  let mockMenuItems = [
    { id: 1, name: 'Chicken Tikka Masala', price: '£12.99', category: 'Curries', description: 'Creamy tikka masala with spiced chicken' },
    { id: 2, name: 'Chicken Biryani', price: '£10.99', category: 'Rice', description: 'Fragrant basmati rice with tender chicken' },
    { id: 3, name: 'Garlic Naan', price: '£3.50', category: 'Breads', description: 'Freshly baked garlic naan' }
  ];

  router.get('/deals/templates', async (req, res) => {
    res.json(mockDealTemplates);
  });

  router.post('/deals/templates', verifyAdmin, async (req, res) => {
    const { category, title, description, product, price, channel, buy, get } = req.body;
    if (!title || !category) return res.status(400).json({ error: 'Title and category required' });
    const newTpl = {
      id: `tpl_${Date.now()}`,
      title,
      description: description || 'Special Deal',
      product: product || buy || 'Main Dish',
      price: price || '£10.00',
      channel: channel || 'Delivery & Takeaway',
      buy: buy || product || 'Main Item',
      get: get || 'Special Offer'
    };
    if (!mockDealTemplates[category]) {
      mockDealTemplates[category] = [];
    }
    mockDealTemplates[category].unshift(newTpl);
    res.json({ message: 'Deal template created successfully', template: newTpl, templates: mockDealTemplates });
  });

  router.delete('/deals/templates/:id', verifyAdmin, async (req, res) => {
    const { id } = req.params;
    Object.keys(mockDealTemplates).forEach(cat => {
      mockDealTemplates[cat] = mockDealTemplates[cat].filter(t => t.id !== id);
    });
    res.json({ message: 'Deal template deleted successfully', templates: mockDealTemplates });
  });

  // --- MENU ITEMS API ---
  router.get('/menu/items', async (req, res) => {
    res.json(mockMenuItems);
  });

  router.post('/menu/items', verifyAdmin, async (req, res) => {
    const { name, price, category, description } = req.body;
    if (!name) return res.status(400).json({ error: 'Item name is required' });
    const newItem = {
      id: Date.now(),
      name,
      price: price || '£9.99',
      category: category || 'General',
      description: description || ''
    };
    mockMenuItems.unshift(newItem);
    res.json({ message: 'Menu item created successfully', item: newItem, items: mockMenuItems });
  });

  router.delete('/menu/items/:id', verifyAdmin, async (req, res) => {
    const { id } = req.params;
    mockMenuItems = mockMenuItems.filter(m => m.id.toString() !== id.toString());
    res.json({ message: 'Menu item deleted successfully', items: mockMenuItems });
  });

  return router;
};
