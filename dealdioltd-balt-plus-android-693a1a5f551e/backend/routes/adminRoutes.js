const express = require('express');
const router = express.Router();
const jwt = require('jsonwebtoken');
const { Op } = require('sequelize');
const { User, Follower } = require('../models');

// Middleware to verify admin JWT token
const requireAdmin = (req, res, next) => {
  try {
    const authHeader = req.headers.authorization;
    if (!authHeader) return res.status(401).json({ error: 'No token provided' });

    const token = authHeader.split(' ')[1];
    let decoded;
    try {
      decoded = jwt.verify(token, process.env.JWT_SECRET || 'balt_reels_secret_key_2026');
    } catch (_) {
      decoded = jwt.verify(token, 'balt_reels_secret');
    }
    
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
    res.status(500).json({ error: err.message || 'Failed to fetch users' });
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
    res.status(500).json({ error: err.message || 'Failed to create shop owner' });
  }
});

// GET /api/admin/dashboard-stats — Dashboard statistics
router.get('/dashboard-stats', requireAdmin, async (req, res) => {
  try {
    const totalUsers = await User.count();
    res.json({ totalUsers });
  } catch (err) {
    console.error('Dashboard stats error:', err);
    res.status(500).json({ error: err.message || 'Failed to fetch stats' });
  }
});

// DELETE /api/admin/users/:id — Delete a user
router.delete('/users/:id', requireAdmin, async (req, res) => {
  try {
    const user = await User.findByPk(req.params.id);
    if (!user) return res.status(404).json({ error: 'User not found' });

    const userId = user.id;

    // Clean up followers / following associations to prevent foreign key errors
    if (Follower) {
      await Follower.destroy({
        where: { [Op.or]: [{ followerId: userId }, { followingId: userId }] }
      }).catch((e) => console.warn('Follower cleanup error:', e.message));
    }

    // Clean up user likes and comments if models exist
    try {
      const ReelLike = require('../models/ReelLike');
      const ReelComment = require('../models/ReelComment');
      if (ReelLike) await ReelLike.destroy({ where: { userId } }).catch(() => {});
      if (ReelComment) await ReelComment.destroy({ where: { userId } }).catch(() => {});
    } catch (_) {}

    await user.destroy();
    console.log(`User ID ${userId} (${user.username}) deleted successfully by admin`);
    res.json({ message: 'User deleted successfully', userId });
  } catch (err) {
    console.error('Delete user error:', err);
    res.status(500).json({ error: 'Failed to delete user', details: err.message });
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

// --- DEAL TEMPLATES & MENU ITEMS PERSISTENT STORE ---
const fs = require('fs');
const path = require('path');

const templatesFilePath = path.join(__dirname, 'deal_templates_store.json');
const menuFilePath = path.join(__dirname, 'menu_items_store.json');

const defaultDealTemplates = {
  'Recommended': [
    { id: 'curry-meal', title: 'Curry, Rice & Naan Deal', description: 'Complete single meal', product: 'Chicken Tikka Masala', price: '£13.99', channel: 'In restaurant only', buy: 'Chicken Tikka Masala', get: 'Rice & Naan' },
    { id: 'biryani-combo', title: 'Biryani & Starter Combo', description: 'Selected biryani and starter', product: 'Chicken Biryani & Samosa', price: '£14.99', channel: 'In restaurant & Takeaway', buy: 'Chicken Biryani', get: 'Samosa Starter' },
    { id: 'free-naan', title: 'Free Naan with Any Curry', description: 'Selected breads', product: 'Chicken Tikka Masala', price: '£11.99', channel: 'App, delivery & collection', buy: 'Chicken Tikka Masala', get: 'Garlic Naan' },
    { id: 'family-feast', title: 'Family Curry Feast', description: 'Serves four', product: 'Family Feast Bundle', price: '£29.99', channel: 'In restaurant only', buy: '4 Curries & Rice', get: 'Naans & Drinks' }
  ],
  'Meal deals': [
    { id: 'burger-meal', title: 'Burger, Fries & Drink Deal', description: 'Burger + fries + drink', product: 'Classic Smash Burger', price: '£11.99', channel: 'App, delivery & collection', buy: 'Smash Burger', get: 'Fries & Drink' },
    { id: 'pizza-wings', title: 'Pizza & Wings Combo', description: 'Medium Pizza + 6 Wings', product: 'Pepperoni Pizza & Wings', price: '£16.99', channel: 'Delivery & Takeaway', buy: 'Medium Pizza', get: '6 Wings' }
  ],
  'Buy more, save more': [
    { id: 'bogo-biryani', title: 'Buy 1 Get 1 Free Biryani', description: 'Buy 1 Get 1 Free', product: 'Chicken Biryani', price: '£10.99', channel: 'In restaurant & Takeaway', buy: 'Chicken Biryani', get: 'Pepsi 25ml' },
    { id: 'two-curries', title: 'Any 2 Curries for £20', description: 'Selected main curries', product: '2 Main Curries', price: '£20.00', channel: 'In restaurant only', buy: '1st Curry', get: '2nd Curry' }
  ],
  'Free extras': [
    { id: 'free-drink', title: 'Free Soft Drink with Meal', description: 'Refreshing drink add-on', product: 'Main Meal Package', price: '£8.99', channel: 'App, delivery & collection', buy: 'Main Meal', get: 'Soft Drink' },
    { id: 'free-starter', title: 'Free Starter over £20', description: 'Automatic basket reward', product: 'Main Orders', price: '£20.00', channel: 'Delivery & Takeaway', buy: 'Main Dishes', get: 'Free Starter' }
  ],
  'Quiet-time offers': [
    { id: 'curry-night', title: 'Wednesday Curry Night', description: 'Repeats every Wednesday', product: 'Special Curry Set', price: '£10.50', channel: 'In restaurant only', buy: 'Curry Set', get: '20% Discount' },
    { id: 'lunch-box', title: 'Lunch Box Special', description: 'Mon-Fri 12 PM - 3 PM', product: 'Express Lunch Box', price: '£8.50', channel: 'Collection only', buy: 'Lunch Box', get: 'Discounted Price' }
  ]
};

const defaultMenuItems = [
  { id: 1, name: 'Chicken Tikka Masala', price: '£12.99', category: 'Curries', description: 'Creamy tikka masala with spiced chicken' },
  { id: 2, name: 'Chicken Biryani', price: '£10.99', category: 'Rice', description: 'Fragrant basmati rice with tender chicken' },
  { id: 3, name: 'Garlic Naan', price: '£3.50', category: 'Breads', description: 'Freshly baked garlic naan' },
  { id: 4, name: 'Classic Smash Burger', price: '£9.99', category: 'Burgers', description: 'Juicy smash beef burger with cheese' },
  { id: 5, name: 'Pepperoni Pizza', price: '£13.50', category: 'Pizzas', description: 'Stone-baked pizza topped with spicy pepperoni' },
  { id: 6, name: 'Samosa Starter', price: '£4.50', category: 'Starters', description: 'Crispy spiced vegetable samosas' }
];

const saveDealTemplates = (templates) => {
  try {
    fs.writeFileSync(templatesFilePath, JSON.stringify(templates, null, 2), 'utf8');
  } catch (e) {
    console.error("Error saving deal_templates_store.json:", e);
  }
};

const initializeDealTemplates = () => {
  try {
    if (!fs.existsSync(templatesFilePath)) {
      fs.writeFileSync(templatesFilePath, JSON.stringify(defaultDealTemplates, null, 2), 'utf8');
      return JSON.parse(JSON.stringify(defaultDealTemplates));
    }
    const data = fs.readFileSync(templatesFilePath, 'utf8');
    const parsed = JSON.parse(data);
    if (parsed && Object.keys(parsed).length > 0) {
      return parsed;
    }
    return JSON.parse(JSON.stringify(defaultDealTemplates));
  } catch (e) {
    console.error("Error initializing deal templates:", e);
    return JSON.parse(JSON.stringify(defaultDealTemplates));
  }
};

let mockDealTemplates = initializeDealTemplates();

const loadDealTemplates = () => {
  try {
    if (fs.existsSync(templatesFilePath)) {
      const data = fs.readFileSync(templatesFilePath, 'utf8');
      const parsed = JSON.parse(data);
      if (parsed && typeof parsed === 'object') {
        mockDealTemplates = parsed;
        return mockDealTemplates;
      }
    }
  } catch (e) {
    console.error("Error reading deal_templates_store.json:", e);
  }
  return mockDealTemplates;
};

const saveMenuItems = (items) => {
  try {
    fs.writeFileSync(menuFilePath, JSON.stringify(items, null, 2), 'utf8');
  } catch (e) {
    console.error("Error saving menu_items_store.json:", e);
  }
};

const initializeMenuItems = () => {
  try {
    if (!fs.existsSync(menuFilePath)) {
      fs.writeFileSync(menuFilePath, JSON.stringify(defaultMenuItems, null, 2), 'utf8');
      return [...defaultMenuItems];
    }
    const data = fs.readFileSync(menuFilePath, 'utf8');
    const parsed = JSON.parse(data);
    if (Array.isArray(parsed) && parsed.length > 0) {
      return parsed;
    }
    return [...defaultMenuItems];
  } catch (e) {
    console.error("Error initializing menu items:", e);
    return [...defaultMenuItems];
  }
};

let mockMenuItems = initializeMenuItems();

const loadMenuItems = () => {
  try {
    if (fs.existsSync(menuFilePath)) {
      const data = fs.readFileSync(menuFilePath, 'utf8');
      const parsed = JSON.parse(data);
      if (Array.isArray(parsed)) {
        mockMenuItems = parsed;
        return mockMenuItems;
      }
    }
  } catch (e) {
    console.error("Error reading menu_items_store.json:", e);
  }
  return mockMenuItems;
};

const handleGetTemplates = async (req, res) => {
  mockDealTemplates = loadDealTemplates();
  res.json(mockDealTemplates);
};

const handleAddTemplateRoute = async (req, res) => {
  const { category, restaurantType, title, description, product, price, channel, buy, get } = req.body;
  const catKey = category || 'Recommended';
  const newTpl = {
    id: `tpl_${Date.now()}`,
    restaurantType: restaurantType || 'Indian / curry',
    title: title || 'New Deal Template',
    description: description || 'Special Deal',
    product: product || buy || 'Main Dish',
    price: price || '£10.00',
    channel: channel || 'Delivery & Takeaway',
    buy: buy || product || 'Main Item',
    get: get || 'Special Offer'
  };
  if (!mockDealTemplates[catKey]) {
    mockDealTemplates[catKey] = [];
  }
  mockDealTemplates[catKey].unshift(newTpl);
  saveDealTemplates(mockDealTemplates);
  res.json({ message: 'Deal template created successfully', template: newTpl, templates: mockDealTemplates });
};

const handleDeleteTemplateRoute = async (req, res) => {
  const { id } = req.params;
  Object.keys(mockDealTemplates).forEach(cat => {
    mockDealTemplates[cat] = mockDealTemplates[cat].filter(t => t.id !== id);
    if (mockDealTemplates[cat].length === 0) {
      delete mockDealTemplates[cat];
    }
  });
  saveDealTemplates(mockDealTemplates);
  res.json({ message: 'Deal template deleted successfully', templates: mockDealTemplates });
};

router.get('/deals/templates', handleGetTemplates);
router.get('/admin/deals/templates', handleGetTemplates);
router.get('/templates', handleGetTemplates);

router.post('/deals/templates', handleAddTemplateRoute);
router.post('/admin/deals/templates', handleAddTemplateRoute);
router.post('/templates', handleAddTemplateRoute);

router.delete('/deals/templates/:id', handleDeleteTemplateRoute);
router.delete('/admin/deals/templates/:id', handleDeleteTemplateRoute);
router.delete('/templates/:id', handleDeleteTemplateRoute);

// --- MENU ITEMS API ---
const handleGetMenuItems = async (req, res) => {
  mockMenuItems = loadMenuItems();
  res.json(mockMenuItems);
};

const handleAddMenuItemRoute = async (req, res) => {
  const { name, price, category, description } = req.body;
  const newItem = {
    id: Date.now(),
    name: name || 'New Menu Item',
    price: price || '£9.99',
    category: category || 'General',
    description: description || ''
  };
  mockMenuItems.unshift(newItem);
  saveMenuItems(mockMenuItems);
  res.json({ message: 'Menu item created successfully', item: newItem, items: mockMenuItems });
};

const handleDeleteMenuItemRoute = async (req, res) => {
  const { id } = req.params;
  mockMenuItems = mockMenuItems.filter(m => m.id.toString() !== id.toString());
  saveMenuItems(mockMenuItems);
  res.json({ message: 'Menu item deleted successfully', items: mockMenuItems });
};

router.get('/menu/items', handleGetMenuItems);
router.get('/admin/menu/items', handleGetMenuItems);
router.get('/items', handleGetMenuItems);

router.post('/menu/items', handleAddMenuItemRoute);
router.post('/admin/menu/items', handleAddMenuItemRoute);
router.post('/items', handleAddMenuItemRoute);

router.delete('/menu/items/:id', handleDeleteMenuItemRoute);
router.delete('/admin/menu/items/:id', handleDeleteMenuItemRoute);
router.delete('/items/:id', handleDeleteMenuItemRoute);

module.exports = router;
