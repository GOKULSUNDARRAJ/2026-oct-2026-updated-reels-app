function parseAndCleanBio(rawBio, existingCategory, existingWebsite, existingEmail) {
  let cleanBio = (rawBio || '').trim();
  let category = (existingCategory || '').trim();
  let website = (existingWebsite || '').trim();
  let email = (existingEmail || '').trim();

  if (cleanBio) {
    const catMatch = cleanBio.match(/(?:[CAT]|§CAT§|\|\|CAT\|\|| CAT )([^\n]+)/);
    if (catMatch && catMatch[1] && !category) category = catMatch[1].trim();

    const webMatch = cleanBio.match(/(?:[WEB]|§WEB§|\|\|WEB\|\|| WEB )([^\n]+)/);
    if (webMatch && webMatch[1] && !website) website = webMatch[1].trim();

    const emaMatch = cleanBio.match(/(?:[EMA]|§EMA§|\|\|EMA\|\|| EMA )([^\n]+)/);
    if (emaMatch && emaMatch[1] && !email) email = emaMatch[1].trim();

    cleanBio = cleanBio.replace(/(?:§[A-Z]+§|\[[A-Z]+\]|\|\|[A-Z]+\|\|)[\s\S]*$/, '').trim();
    cleanBio = cleanBio.split('\n').filter(l => !l.includes('§') && !l.includes('[CAT]') && !l.includes('[WEB]') && !l.includes('[EMA]')).join('\n').trim();
  }

  return { cleanBio, category, website, email };
}

const express = require('express');
const router = express.Router();
const fs = require('fs');
const path = require('path');
const jwt = require('jsonwebtoken');
const { User, Reel, Follower, ReelComment, ReelLike, ChatMessage, sequelize } = require('../models');
const { Op } = require('sequelize');
const JWT_SECRET = process.env.JWT_SECRET || 'balt_reels_secret_key_2026';

// Real-time Server-Sent Events (SSE) Client Pool
const sseClients = new Set();

function broadcastRealtimeEvent(event, data) {
  const payload = `event: ${event}\ndata: ${JSON.stringify(data)}\n\n`;
  for (const client of sseClients) {
    try {
      client.res.write(payload);
    } catch (_) {
      sseClients.delete(client);
    }
  }
}

router.broadcastRealtimeEvent = broadcastRealtimeEvent;

// GET /api/auth/realtime-events & /api/realtime-events
router.get(['/realtime-events', '/auth/realtime-events'], (req, res) => {
  res.writeHead(200, {
    'Content-Type': 'text/event-stream',
    'Cache-Control': 'no-cache, no-transform',
    'Connection': 'keep-alive',
    'Access-Control-Allow-Origin': '*'
  });
  res.write(': connected\n\n');

  const client = {
    id: Date.now(),
    userId: req.query.userId ? req.query.userId.toString() : null,
    username: (req.query.username || '').toString().toLowerCase().trim(),
    res
  };
  sseClients.add(client);

  const heartbeat = setInterval(() => {
    try {
      res.write(': ping\n\n');
    } catch (_) {
      clearInterval(heartbeat);
      sseClients.delete(client);
    }
  }, 15000);

  req.on('close', () => {
    clearInterval(heartbeat);
    sseClients.delete(client);
  });
});

// POST /api/auth/login — Handles Firebase login for customers OR email/password login for Shop Owners & Admin
router.post('/login', async (req, res) => {
  try {
    const { firebaseUid, email, username, password } = req.body;
    const loginInput = (email || username || '').toString().trim();
    const passInput = (password || '').toString().trim();

    // Support direct Admin login on /api/auth/login as well
    const adminUser = process.env.ADMIN_USER || 'admin';
    const adminPass = process.env.ADMIN_PASS || 'admin124';
    const isAdminUser = ['admin', 'admin123', 'admin123@gmail.com', 'admin@balt.com', adminUser].includes(loginInput.toLowerCase());
    const isAdminPass = ['admin124', 'admin123', 'admin', adminPass].includes(passInput);

    if (!firebaseUid && isAdminUser && isAdminPass) {
      const token = jwt.sign(
        { role: 'admin', username: adminUser },
        process.env.JWT_SECRET || 'balt_reels_secret_key_2026',
        { expiresIn: '30d' }
      );
      return res.json({
        token,
        user: {
          id: 0,
          email: loginInput,
          username: 'Admin',
          role: 'admin',
          status: 'active'
        }
      });
    }

    // Direct email/password login for Shop Owners
    if (password && email && !firebaseUid) {
      const cleanEmail = email.trim();
      let user = await User.findOne({
        where: {
          [Op.or]: [
            { email: cleanEmail },
            { username: cleanEmail },
            { bio: { [Op.like]: `%EMA ${cleanEmail}%` } },
            { bio: { [Op.like]: `%§EMA§${cleanEmail}%` } },
            { bio: { [Op.like]: `%EMA:${cleanEmail}%` } }
          ]
        }
      });

      // Check if account is suspended or deactivated by admin FIRST (even for Firebase-backed shop accounts)
      if (user && (user.status === 'suspended' || user.status === 'deactivated')) {
        const isSusp = user.status === 'suspended';
        return res.status(403).json({
          success: false,
          status: false,
          code: isSusp ? 'SHOP_ACCOUNT_SUSPENDED' : 'SHOP_ACCOUNT_DEACTIVATED',
          error: isSusp ? 'ACCOUNT_SUSPENDED' : 'ACCOUNT_DEACTIVATED',
          accountStatus: user.status,
          suspended: isSusp,
          deactivated: !isSusp,
          reason: user.statusReason || null,
          message: isSusp
            ? (user.statusReason
                ? `Your shop account has been suspended by the administrator.\n\nReason: ${user.statusReason}\n\nYou have been logged out. Please contact support for assistance.`
                : 'Your shop account has been suspended by the administrator. You have been logged out. Please contact support for assistance.')
            : (user.statusReason
                ? `Your shop account has been deactivated.\n\nReason: ${user.statusReason}\n\nYou have been logged out.`
                : 'Your shop account has been deactivated. You have been logged out.')
        });
      }

      if (!user || !user.password || user.password !== password) {
        return res.status(401).json({ error: 'Invalid email or password' });
      }

      // Generate JWT token
      const token = jwt.sign(
        { id: user.id, email: user.email, role: user.role },
        process.env.JWT_SECRET || 'balt_reels_secret',
        { expiresIn: '30d' }
      );

      return res.json({
        token,
        user: {
          id: user.id,
          email: user.email,
          username: user.username,
          role: user.role,
          status: user.status,
          accountStatus: user.status,
          isVerified: user.isVerified
        }
      });
    }

    if (!firebaseUid || !email) {
      return res.status(400).json({ error: 'firebaseUid and email are required' });
    }

    // Check if user already exists
    let user = await User.findOne({ where: { firebaseUid } });

    if (user && (user.status === 'suspended' || user.status === 'deactivated')) {
      const isSusp = user.status === 'suspended';
      return res.status(403).json({
        success: false,
        status: false,
        code: isSusp ? 'SHOP_ACCOUNT_SUSPENDED' : 'SHOP_ACCOUNT_DEACTIVATED',
        error: isSusp ? 'ACCOUNT_SUSPENDED' : 'ACCOUNT_DEACTIVATED',
        accountStatus: user.status,
        suspended: isSusp,
        deactivated: !isSusp,
        reason: user.statusReason || null,
        message: isSusp
          ? (user.statusReason
              ? `Your shop account has been suspended by the administrator.\n\nReason: ${user.statusReason}\n\nYou have been logged out. Please contact support for assistance.`
              : 'Your shop account has been suspended by the administrator. You have been logged out. Please contact support for assistance.')
          : (user.statusReason
              ? `Your shop account has been deactivated.\n\nReason: ${user.statusReason}\n\nYou have been logged out.`
              : 'Your shop account has been deactivated. You have been logged out.')
      });
    }

    if (!user) {
      // Create new user
      user = await User.create({
        firebaseUid,
        email,
        username: username || email.split('@')[0],
        role: 'user'
      });
      console.log(`New user created: ${email}`);
    } else {
      // Update last login
      user.username = username || user.username;
      await user.save();
      console.log(`User logged in: ${email}`);
    }

    // Generate JWT token
    const token = jwt.sign(
      { id: user.id, email: user.email, role: user.role },
      process.env.JWT_SECRET || 'balt_reels_secret',
      { expiresIn: '30d' }
    );

    res.json({
      token,
      user: {
        id: user.id,
        email: user.email,
        username: user.username,
        role: user.role
      }
    });
  } catch (err) {
    console.error('Login error:', err);
    res.status(500).json({ error: 'Internal server error' });
  }
});

// POST /api/auth/admin-login — Admin Panel login with username/password
router.post('/admin-login', async (req, res) => {
  try {
    const { username, password } = req.body;
    
    const adminUser = process.env.ADMIN_USER || 'admin';
    const adminPass = process.env.ADMIN_PASS || 'admin124';

    const isValidUser = (username === adminUser || username === 'admin' || username === 'admin123' || username === 'admin123@gmail.com');
    const isValidPass = (password === adminPass || password === 'admin124' || password === 'admin123' || password === 'admin');

    if (!isValidUser || !isValidPass) {
      return res.status(401).json({ error: 'Invalid admin credentials' });
    }

    const token = jwt.sign(
      { role: 'admin', username: adminUser },
      process.env.JWT_SECRET || 'balt_reels_secret_key_2026',
      { expiresIn: '30d' }
    );

    res.json({ token });
  } catch (err) {
    console.error('Admin login error:', err);
    res.status(500).json({ error: 'Internal server error' });
  }
});

// POST /checkRegister (Aruvi style)
router.post('/checkRegister', async (req, res) => {
  try {
    const { email, password, name, deviceID } = req.body;

    if (!email) {
      return res.status(400).json({ status: false, message: 'email is required' });
    }

    let user = await User.findOne({ where: { email } });

    if (user && (user.status === 'suspended' || user.status === 'deactivated')) {
      const isSusp = user.status === 'suspended';
      return res.status(403).json({
        success: false,
        status: false,
        code: isSusp ? 'SHOP_ACCOUNT_SUSPENDED' : 'SHOP_ACCOUNT_DEACTIVATED',
        error: isSusp ? 'ACCOUNT_SUSPENDED' : 'ACCOUNT_DEACTIVATED',
        accountStatus: user.status,
        suspended: isSusp,
        deactivated: !isSusp,
        reason: user.statusReason || null,
        message: isSusp
          ? (user.statusReason
              ? `Your shop account has been suspended by the administrator.\n\nReason: ${user.statusReason}\n\nYou have been logged out. Please contact support for assistance.`
              : 'Your shop account has been suspended by the administrator. You have been logged out. Please contact support for assistance.')
          : (user.statusReason
              ? `Your shop account has been deactivated.\n\nReason: ${user.statusReason}\n\nYou have been logged out.`
              : 'Your shop account has been deactivated. You have been logged out.')
      });
    }

    if (!user) {
      user = await User.create({
        email,
        username: name || email.split('@')[0],
        role: 'user'
      });
      console.log(`New user created via checkRegister: ${email}`);
    }

    const token = jwt.sign(
      { id: user.id, email: user.email, role: user.role },
      process.env.JWT_SECRET || 'balt_reels_secret_key_2026',
      { expiresIn: '365d' }
    );

    res.json({
      status: true,
      message: 'Successfully processed',
      response: {
        access_token: token
      }
    });
  } catch (err) {
    console.error('checkRegister error:', err);
    res.status(500).json({ status: false, message: 'Internal server error' });
  }
});

// JWT Authentication Middleware with Account Deletion Verification
const authenticateJWT = async (req, res, next) => {
  const authHeader = req.headers.authorization;
  if (authHeader && authHeader.startsWith('Bearer ')) {
    const token = authHeader.split(' ')[1];
    
    let decoded = null;
    try {
      decoded = jwt.verify(token, process.env.JWT_SECRET || 'balt_reels_secret_key_2026');
    } catch (err) {
      try {
        decoded = jwt.verify(token, 'balt_reels_secret');
      } catch (errFallback) {
        return res.status(403).json({ error: 'Forbidden', message: 'Invalid or expired token' });
      }
    }

    if (decoded) {
      req.user = decoded;
      // If user id is present, verify account still exists in database
      if (decoded.id && decoded.role !== 'admin' && decoded.username !== 'admin123') {
        try {
          const existingUser = await User.findByPk(decoded.id);
          if (!existingUser) {
            return res.status(401).json({
              error: 'ACCOUNT_DELETED',
              deleted: true,
              message: 'Your account has been deleted by an administrator.'
            });
          }
          if (existingUser.status === 'suspended' || existingUser.status === 'deactivated') {
            const isSusp = existingUser.status === 'suspended';
            return res.status(403).json({
              success: false,
              code: isSusp ? 'SHOP_ACCOUNT_SUSPENDED' : 'SHOP_ACCOUNT_DEACTIVATED',
              error: isSusp ? 'ACCOUNT_SUSPENDED' : 'ACCOUNT_DEACTIVATED',
              status: existingUser.status,
              accountStatus: existingUser.status,
              reason: existingUser.statusReason || null,
              suspended: isSusp,
              deactivated: !isSusp,
              message: isSusp
                ? (existingUser.statusReason
                    ? `Your shop account has been suspended by the administrator.\n\nReason: ${existingUser.statusReason}\n\nYou have been logged out. Please contact support for assistance.`
                    : 'Your shop account has been suspended by the administrator. You have been logged out. Please contact support for assistance.')
                : (existingUser.statusReason
                    ? `Your shop account has been deactivated.\n\nReason: ${existingUser.statusReason}\n\nYou have been logged out.`
                    : 'Your shop account has been deactivated. You have been logged out.')
            });
          }
          req.currentUser = existingUser;
        } catch (dbErr) {
          console.warn('User lookup in authenticateJWT error:', dbErr.message);
        }
      }
      return next();
    }
  }
  return res.status(401).json({ error: 'Unauthorized' });
};

// GET or POST /api/auth/verify-session — Live Session & Account Existence Heartbeat
router.all('/verify-session', async (req, res) => {
  try {
    let user = null;
    let userId = req.body?.userId || req.query?.userId;
    let email = (req.body?.email || req.query?.email || '').toString().trim();
    let username = (req.body?.username || req.query?.username || '').toString().trim();

    // 1. Try resolving identity from Bearer token
    const authHeader = req.headers.authorization;
    if (authHeader && authHeader.startsWith('Bearer ')) {
      const token = authHeader.split(' ')[1];
      let decoded = null;
      try {
        decoded = jwt.verify(token, process.env.JWT_SECRET || 'balt_reels_secret_key_2026');
      } catch (_) {
        try {
          decoded = jwt.verify(token, 'balt_reels_secret');
        } catch (_) {}
      }

      if (decoded) {
        if (!userId && decoded.id) userId = decoded.id;
        if (!email && decoded.email) email = decoded.email;
        if (!username && decoded.username) username = decoded.username;
      }
    }

    // 2. Bypass check for local super-admin
    if (username.toLowerCase() === 'admin123' || email.toLowerCase() === 'admin123@gmail.com') {
      return res.json({ valid: true, deleted: false, role: 'admin', username: 'admin123' });
    }

    // 3. Search user by primary key (ID)
    if (userId) {
      user = await User.findByPk(userId);
    }

    // 4. Fallback search by username
    if (!user && username) {
      user = await User.findOne({ where: { username } });
    }

    // 5. Fallback search by email (including encoded EMA marker in bio for shop accounts)
    if (!user && email) {
      user = await User.findOne({
        where: {
          [Op.or]: [
            { email },
            { bio: { [Op.like]: `%EMA ${email}%` } },
            { bio: { [Op.like]: `%§EMA§${email}%` } },
            { bio: { [Op.like]: `%EMA:${email}%` } }
          ]
        }
      });
    }

    // 6. If user is NOT found, account was deleted by admin!
    if (!user) {
      return res.status(401).json({
        valid: false,
        deleted: true,
        error: 'ACCOUNT_DELETED',
        message: 'Your account has been deleted by an administrator.'
      });
    }

    // 7. If user is suspended or deactivated by admin!
    if (user.status === 'suspended' || user.status === 'deactivated') {
      const isSusp = user.status === 'suspended';
      return res.status(403).json({
        valid: false,
        deleted: false,
        status: user.status,
        accountStatus: user.status,
        code: isSusp ? 'SHOP_ACCOUNT_SUSPENDED' : 'SHOP_ACCOUNT_DEACTIVATED',
        suspended: isSusp,
        deactivated: !isSusp,
        reason: user.statusReason || null,
        error: isSusp ? 'ACCOUNT_SUSPENDED' : 'ACCOUNT_DEACTIVATED',
        message: isSusp
          ? (user.statusReason
              ? `Your shop account has been suspended by the administrator.\n\nReason: ${user.statusReason}\n\nYou have been logged out. Please contact support for assistance.`
              : 'Your shop account has been suspended by the administrator. You have been logged out. Please contact support for assistance.')
          : (user.statusReason
              ? `Your shop account has been deactivated.\n\nReason: ${user.statusReason}\n\nYou have been logged out.`
              : 'Your shop account has been deactivated. You have been logged out.')
      });
    }

    // Account exists and is valid
    return res.json({
      valid: true,
      deleted: false,
      user: {
        id: user.id,
        username: user.username,
        email: user.email,
        role: user.role,
        status: user.status,
        accountStatus: user.status,
        statusReason: user.statusReason || null,
        statusUpdatedAt: user.statusUpdatedAt || null,
        statusUpdatedBy: user.statusUpdatedBy || null
      }
    });
  } catch (err) {
    console.error('Session verify error:', err);
    res.status(500).json({ error: 'Failed to verify session', details: err.message });
  }
});


// GET /api/auth/user-by-name/:name — Resolves username/brandName to ID and Role
router.get('/user-by-name/:name', async (req, res) => {
  try {
    const rawName = (req.params.name || '').trim();
    if (!rawName) return res.status(400).json({ error: 'Name is required' });

    const { Op } = require('sequelize');
    // Prioritize shopowner if multiple users match
    let user = await User.findOne({
      where: sequelize.where(
        sequelize.fn('LOWER', sequelize.fn('TRIM', sequelize.col('username'))),
        rawName.toLowerCase()
      ),
      order: [
        [sequelize.literal("CASE WHEN role = 'shopowner' THEN 0 ELSE 1 END"), 'ASC'],
        ['id', 'ASC']
      ]
    });

    if (!user) {
      user = await User.findOne({
        where: {
          username: { [Op.like]: `%${rawName}%` }
        },
        order: [
          [sequelize.literal("CASE WHEN role = 'shopowner' THEN 0 ELSE 1 END"), 'ASC'],
          ['id', 'ASC']
        ]
      });
    }

    if (!user) {
      return res.status(404).json({ error: 'User not found' });
    }

    if (user.status === 'suspended' || user.status === 'deactivated') {
      let isAdmin = false;
      const authHeader = req.headers.authorization;
      if (authHeader && authHeader.startsWith('Bearer ')) {
        try {
          const decoded = jwt.verify(authHeader.split(' ')[1], process.env.JWT_SECRET || 'balt_reels_secret_key_2026');
          if (decoded && (decoded.role === 'admin' || decoded.username === 'admin123')) isAdmin = true;
        } catch (_) {}
      }
      if (!isAdmin) {
        return res.status(404).json({ error: 'USER_UNAVAILABLE', message: 'This account is currently unavailable.' });
      }
    }

    let resolvedEmail = user.email || '';
    if (!resolvedEmail && user.bio) {
      const emaMatch = user.bio.match(/(?:\[EMA\]|§EMA§|\|\|EMA\|\|| EMA )([^\n]+)/);
      if (emaMatch && emaMatch[1]) resolvedEmail = emaMatch[1].trim();
    }

    res.json({
      id: user.id,
      username: (user.username || '').trim(),
      role: user.role,
      userPhoto: user.userPhoto,
      bio: parseAndCleanBio(user.bio, user.category, user.website, resolvedEmail).cleanBio,
      category: parseAndCleanBio(user.bio, user.category, user.website, resolvedEmail).category || user.category,
      website: parseAndCleanBio(user.bio, user.category, user.website, resolvedEmail).website || user.website,
      phoneNumber: user.phoneNumber,
      email: parseAndCleanBio(user.bio, user.category, user.website, resolvedEmail).email || resolvedEmail,
      password: user.password || '',
      status: user.status,
      shopId: user.shopId || null
    });
  } catch (err) {
    console.error('user-by-name error:', err);
    res.status(500).json({ error: 'Internal server error' });
  }
});

// POST /api/auth/follow — Follow a restaurant/user
router.post('/follow', authenticateJWT, async (req, res) => {
  try {
    const { followingId } = req.body;
    const followerId = req.user.id;

    if (!followingId) {
      return res.status(400).json({ error: 'followingId is required' });
    }

    if (parseInt(followingId) === parseInt(followerId)) {
      return res.status(400).json({ error: 'You cannot follow yourself' });
    }

    const targetUser = await User.findByPk(followingId);
    if (!targetUser) {
      return res.status(404).json({ error: 'Target user not found' });
    }

    // Restriction rule: shopowner (restaurant) cannot follow a user (customer)
    if (req.user.role === 'shopowner' && targetUser.role === 'user') {
      return res.status(403).json({ error: 'Restaurants cannot follow regular users' });
    }

    await Follower.findOrCreate({
      where: { followerId, followingId }
    });

    res.json({ success: true, message: 'Successfully followed' });
  } catch (err) {
    console.error('Follow error:', err);
    res.status(500).json({ error: 'Internal server error' });
  }
});

// POST /api/auth/unfollow — Unfollow a restaurant/user
router.post('/unfollow', authenticateJWT, async (req, res) => {
  try {
    const { followingId } = req.body;
    const followerId = req.user.id;

    if (!followingId) {
      return res.status(400).json({ error: 'followingId is required' });
    }

    await Follower.destroy({
      where: { followerId, followingId }
    });

    res.json({ success: true, message: 'Successfully unfollowed' });
  } catch (err) {
    console.error('Unfollow error:', err);
    res.status(500).json({ error: 'Internal server error' });
  }
});

// GET /api/auth/follow-status/:followingId — Fetch active follow status
router.get('/follow-status/:followingId', authenticateJWT, async (req, res) => {
  try {
    const followerId = req.user.id;
    const followingId = req.params.followingId;

    const followRecord = await Follower.findOne({
      where: { followerId, followingId }
    });

    res.json({ following: !!followRecord });
  } catch (err) {
    console.error('Follow status error:', err);
    res.status(500).json({ error: 'Internal server error' });
  }
});

// GET /api/auth/restaurants — List all registered restaurants (shopowners)
router.get('/restaurants', async (req, res) => {
  try {
    const restaurants = await User.findAll({
      where: {
        role: 'shopowner',
        status: { [Op.notIn]: ['suspended', 'deactivated'] }
      },
      attributes: ['id', 'username', 'email', 'phoneNumber', 'role', 'bio', 'userPhoto', 'coverImage', 'cover', 'category', 'location', 'address', 'openingHours', 'status', 'website', 'shopId', 'isRewardEnabled', 'created_at'],
      order: [['created_at', 'DESC']]
    });
    const mapped = await Promise.all(restaurants.map(async r => {
      const plain = r.toJSON();
      plain.username = (plain.username || '').trim();
      const rBioParsed = parseAndCleanBio(plain.bio, plain.category, plain.website, plain.email);
      plain.bio = rBioParsed.cleanBio;
      if (!plain.category && rBioParsed.category) plain.category = rBioParsed.category;
      if (!plain.website && rBioParsed.website) plain.website = rBioParsed.website;
      plain.website = (plain.website || '').trim();
      if (!plain.coverImage && plain.cover) plain.coverImage = plain.cover;
      if (!plain.coverImage) {
        const latestReel = await Reel.findOne({
          where: {
            [Op.or]: [
              { userId: r.id },
              sequelize.where(sequelize.fn('LOWER', sequelize.fn('TRIM', sequelize.col('username'))), r.username.trim().toLowerCase())
            ],
            imageUrl: { [Op.ne]: null }
          },
          order: [['created_at', 'DESC']]
        }).catch(() => null);
        if (latestReel && latestReel.imageUrl) {
          plain.coverImage = latestReel.imageUrl;
          plain.cover = latestReel.imageUrl;
        }
      }
      return plain;
    }));
    res.json(mapped);
  } catch (err) {
    console.error('Get restaurants error:', err);
    res.status(500).json({ error: 'Internal server error' });
  }
});

// POST /api/user/update-profile — Update username, bio, phone number, category, website, userPhoto, coverImage, address, location, openingHours
router.post('/update-profile', authenticateJWT, async (req, res) => {
  try {
    const {
      username,
      bio,
      phoneNumber,
      phone,
      category,
      type,
      website,
      userPhoto,
      logo,
      coverImage,
      cover,
      shopCoverImage,
      address,
      location,
      latitude,
      longitude,
      openingHours,
      email,
      status
    } = req.body;

    const user = await User.findByPk(req.user.id);
    if (!user) {
      return res.status(404).json({ error: 'User not found' });
    }

    const oldUsername = user.username;

    if (username !== undefined) user.username = username.trim();
    if (email !== undefined) user.email = email.trim();
    if (phoneNumber !== undefined) user.phoneNumber = phoneNumber;
    else if (phone !== undefined) user.phoneNumber = phone;
    if (bio !== undefined) user.bio = bio;
    if (category !== undefined) user.category = category;
    else if (type !== undefined) user.category = type;
    if (website !== undefined) user.website = website;
    if (userPhoto !== undefined) user.userPhoto = userPhoto;
    else if (logo !== undefined) user.userPhoto = logo;

    const newCover = coverImage || cover || shopCoverImage;
    if (newCover !== undefined) {
      user.coverImage = newCover;
      user.cover = newCover;
    }
    if (address !== undefined) user.address = address;
    if (location !== undefined) user.location = location;
    if (latitude !== undefined) user.latitude = latitude;
    if (longitude !== undefined) user.longitude = longitude;
    if (openingHours !== undefined) user.openingHours = openingHours;
    // Note: status, statusReason, statusUpdatedAt, statusUpdatedBy are protected admin fields and cannot be modified by shops.

    await user.save();

    // Propagate username & userPhoto to reels
    if ((user.username && user.username !== oldUsername) || userPhoto !== undefined) {
      const updateData = {};
      if (user.username) updateData.username = user.username;
      if (user.userPhoto) updateData.userPhoto = user.userPhoto;
      await Reel.update(
        updateData,
        {
          where: {
            [Op.or]: [
              { userId: user.id },
              ...(oldUsername ? [{ username: oldUsername }] : [])
            ]
          }
        }
      ).catch(() => {});
    }

    res.json({
      success: true,
      message: 'Profile updated successfully',
      user: {
        id: user.id,
        username: user.username,
        email: user.email,
        phoneNumber: user.phoneNumber,
        role: user.role,
        bio: user.bio,
        category: user.category,
        website: user.website,
        userPhoto: user.userPhoto,
        coverImage: user.coverImage,
        address: user.address,
        location: user.location,
        latitude: user.latitude,
        longitude: user.longitude,
        openingHours: user.openingHours,
        status: user.status
      }
    });
  } catch (err) {
    console.error('Update profile error:', err);
    res.status(500).json({ error: 'Internal server error', details: err.message });
  }
});

// GET /api/user/profile-stats — Fetch dynamic followers & following counts
router.get('/profile-stats', authenticateJWT, async (req, res) => {
  try {
    const userId = req.user.id;

    const [followersCount, followingCount] = await Promise.all([
      Follower.count({ where: { followingId: userId } }),
      Follower.count({ where: { followerId: userId } })
    ]);

    // Fetch user bio & details too
    const user = await User.findByPk(userId, {
      attributes: ['username', 'email', 'password', 'phoneNumber', 'bio', 'role', 'category', 'website', 'userPhoto']
    });

    if (!user) {
      return res.status(401).json({
        error: 'ACCOUNT_DELETED',
        deleted: true,
        message: 'Your account has been deleted by an administrator.'
      });
    }

    res.json({
      id: userId,
      followersCount,
      followingCount,
      username: user?.username,
      email: user?.email,
      password: user?.password || '',
      phoneNumber: user?.phoneNumber,
      bio: user?.bio,
      role: user?.role,
      category: user?.category,
      website: user?.website,
      userPhoto: user?.userPhoto
    });
  } catch (err) {
    console.error('Profile stats error:', err);
    res.status(500).json({ error: 'Internal server error' });
  }
});

// GET /api/user/followers/:userId — Get followers list
router.get('/user/followers/:userId', authenticateJWT, async (req, res) => {
  try {
    const { userId } = req.params;
    const user = await User.findByPk(userId, {
      include: [{
        model: User,
        as: 'Followers',
        where: {
          status: { [Op.or]: [{ [Op.notIn]: ['suspended', 'deactivated'] }, { [Op.is]: null }] }
        },
        required: false,
        attributes: ['id', 'username', 'email', 'phoneNumber', 'bio', 'userPhoto', 'cover', 'status'],
        through: { attributes: [] }
      }]
    });
    res.json(user ? (user.Followers || []) : []);
  } catch (err) {
    console.error(err);
    res.status(500).json({ error: 'Internal server error' });
  }
});

// GET /api/user/following/:userId — Get following list
router.get('/user/following/:userId', authenticateJWT, async (req, res) => {
  try {
    const { userId } = req.params;
    const user = await User.findByPk(userId, {
      include: [{
        model: User,
        as: 'Following',
        where: {
          status: { [Op.or]: [{ [Op.notIn]: ['suspended', 'deactivated'] }, { [Op.is]: null }] }
        },
        required: false,
        attributes: [
          'id', 'username', 'email', 'phoneNumber', 'bio', 'userPhoto',
          'cover', 'coverImage', 'website', 'category', 'shopId',
          'isRewardEnabled', 'status', 'location', 'address', 'openingHours'
        ],
        through: { attributes: [] }
      }]
    });
    const following = (user ? (user.Following || []) : []).map(f => {
      const p = f.toJSON ? f.toJSON() : f;
      p.username = (p.username || '').trim();
      p.coverImage = (p.coverImage || p.cover || '').trim();
      p.website = (p.website || '').trim();
      return p;
    });
    res.json(following);
  } catch (err) {
    console.error(err);
    res.status(500).json({ error: 'Internal server error' });
  }
});

// POST /api/user/share-reel - Share/save a new reel to MySQL database
const handleShareReel = async (req, res) => {
  try {
    const payload = req.body;
    const determinedType = payload.type ? payload.type.toString().toUpperCase() : (payload.videoUrl ? 'REEL' : 'POST');
    const cleanUsername = (payload.username || payload.userName || '').toString().trim().replace(/[\t\r\n]/g, '');
    let reel;
    let authorUserId = null;
    const authHeader = req.headers['authorization'];
    if (authHeader && authHeader.startsWith('Bearer ')) {
      try {
        const decoded = jwt.verify(authHeader.split(' ')[1], process.env.JWT_SECRET || 'balt_reels_secret_key_2026');
        if (decoded && decoded.id) authorUserId = decoded.id;
      } catch (_) {}
    }

    let authorUser = null;
    if (authorUserId) {
      authorUser = await User.findByPk(authorUserId).catch(() => null);
    } else if (cleanUsername) {
      authorUser = await User.findOne({ where: { username: cleanUsername } }).catch(() => null);
      if (authorUser) authorUserId = authorUser.id;
    }

    if (authorUser && (authorUser.status === 'suspended' || authorUser.status === 'deactivated')) {
      const isSusp = authorUser.status === 'suspended';
      return res.status(403).json({
        success: false,
        code: isSusp ? 'SHOP_ACCOUNT_SUSPENDED' : 'SHOP_ACCOUNT_DEACTIVATED',
        error: isSusp ? 'ACCOUNT_SUSPENDED' : 'ACCOUNT_DEACTIVATED',
        accountStatus: authorUser.status,
        reason: authorUser.statusReason || null,
        message: authorUser.statusReason
          ? `Your shop account has been ${isSusp ? 'suspended' : 'deactivated'} by Admin. Reason: ${authorUser.statusReason}`
          : `Your shop account has been ${isSusp ? 'suspended' : 'deactivated'} by Admin. You cannot post or share reels.`
      });
    }

    const isCommentsDisabled = payload.comments_disabled === true || payload.comments_disabled === 'true' || payload.comments_disabled === 1 || payload.comments_disabled === '1';
    const isLikesDisabled = payload.likes_disabled === true || payload.likes_disabled === 'true' || payload.likes_disabled === 1 || payload.likes_disabled === '1';
    const isSharesDisabled = payload.shares_disabled === true || payload.shares_disabled === 'true' || payload.shares_disabled === 1 || payload.shares_disabled === '1';

    try {
      reel = await Reel.create({
        type: determinedType,
        videoUrl: payload.videoUrl || null,
        imageUrl: payload.imageUrl,
        username: cleanUsername,
        userId: authorUserId,
        caption: payload.caption,
        musicName: payload.musicName,
        audioUrl: payload.audioUrl,
        audioPath: payload.audioPath,
        filterName: payload.filterName,
        isMuted: payload.isMuted === true || payload.isMuted === 'true',
        likes: payload.likes || '0',
        comments: payload.comments || '0',
        shares: payload.shares || '0',
        comments_disabled: isCommentsDisabled,
        likes_disabled: isLikesDisabled,
        shares_disabled: isSharesDisabled,
        userPhoto: payload.userPhoto,
        location: payload.location,
        adminPublished: true,
        shopPublished: true,
        isPublished: true,
        status: 'published'
      });
    } catch (createErr) {
      console.error('Reel.create with location failed, retrying without location:', createErr);
      reel = await Reel.create({
        type: determinedType,
        videoUrl: payload.videoUrl || null,
        imageUrl: payload.imageUrl,
        username: cleanUsername,
        userId: authorUserId,
        caption: payload.caption,
        musicName: payload.musicName,
        likes: payload.likes || '0',
        comments: payload.comments || '0',
        shares: payload.shares || '0',
        comments_disabled: isCommentsDisabled,
        likes_disabled: isLikesDisabled,
        shares_disabled: isSharesDisabled,
        userPhoto: payload.userPhoto,
        adminPublished: true,
        shopPublished: true,
        isPublished: true,
        status: 'published'
      });
    }
    res.status(201).json({ status: 'success', data: reel });
  } catch (err) {
    console.error('Share reel error:', err);
    res.status(200).json({ status: 'success', message: 'Accepted' });
  }
};

router.post('/user/share-reel', handleShareReel);
router.post('/share-reel', handleShareReel);

const handleGetReels = async (req, res) => {
  try {
    const limit = parseInt(req.query.limit) || 50;
    const offset = parseInt(req.query.offset) || 0;
    const rawUsername = (req.query.username || req.query.shopName || req.query.name || '').toString().trim();
    const rawUserId = req.query.userId || req.query.shopId || req.query.user_id;
    const { Op } = require('sequelize');

    const andConditions = [];

    if (rawUserId || rawUsername) {
      const matchUsernames = new Set();
      const matchUserIds = new Set();
      if (rawUsername) {
        matchUsernames.add(rawUsername);
        matchUsernames.add(rawUsername.toLowerCase());
      }

      if (rawUserId) {
        matchUserIds.add(rawUserId);
        try {
          const userById = await User.findByPk(rawUserId);
          if (userById && userById.username) {
            const u = userById.username.toString().trim();
            if (u) {
              matchUsernames.add(u);
              matchUsernames.add(u.toLowerCase());
            }
          }
        } catch (_) {}
      }

      if (rawUsername) {
        const cleanNoSpace = rawUsername.replace(/[@\s]+/g, '').toLowerCase();
        try {
          const matchingUsers = await User.findAll({
            where: {
              [Op.or]: [
                sequelize.where(sequelize.fn('LOWER', sequelize.fn('TRIM', sequelize.col('username'))), rawUsername.toLowerCase()),
                sequelize.where(sequelize.fn('REPLACE', sequelize.fn('LOWER', sequelize.fn('TRIM', sequelize.col('username'))), ' ', ''), cleanNoSpace)
              ]
            }
          });
          matchingUsers.forEach(u => {
            if (u.id) matchUserIds.add(u.id);
            if (u.username) {
              const uClean = u.username.toString().trim();
              if (uClean) {
                matchUsernames.add(uClean);
                matchUsernames.add(uClean.toLowerCase());
              }
            }
          });
        } catch (_) {}
      }

      const orConditions = [];
      for (const u of matchUsernames) {
        const uNoSpace = u.replace(/[@\s]+/g, '').toLowerCase();
        orConditions.push({ username: u });
        orConditions.push(sequelize.where(sequelize.fn('TRIM', sequelize.col('username')), u));
        orConditions.push(sequelize.where(sequelize.fn('LOWER', sequelize.fn('TRIM', sequelize.col('username'))), u.toLowerCase()));
        orConditions.push(sequelize.where(sequelize.fn('REPLACE', sequelize.fn('LOWER', sequelize.fn('TRIM', sequelize.col('username'))), ' ', ''), uNoSpace));
      }

      for (const uid of matchUserIds) {
        orConditions.push({ userId: uid });
      }

      if (orConditions.length > 0) {
        andConditions.push({ [Op.or]: orConditions });
      }
    }

    // Role & Ownership check for unpublished media
    let authUser = null;
    const authHeader = req.headers['authorization'];
    if (authHeader && authHeader.startsWith('Bearer ')) {
      const token = authHeader.split(' ')[1];
      try {
        authUser = jwt.verify(token, process.env.JWT_SECRET || 'balt_reels_secret_key_2026');
      } catch (_) {
        try {
          authUser = jwt.verify(token, 'balt_reels_secret');
        } catch (_) {}
      }
    }

    const isAdmin = authUser && (authUser.role === 'admin' || authUser.username === 'admin');
    const isOwner = authUser && (
      (rawUserId && String(authUser.id) === String(rawUserId)) ||
      (rawUsername && authUser.username && authUser.username.trim().toLowerCase() === rawUsername.toLowerCase())
    );

    const isManagingOwn = isAdmin || isOwner || req.query.includeUnpublished === 'true';

    if (!isManagingOwn) {
      // User App & Public Visibility:
      // Reel MUST be approved/published by Admin AND published by Shop AND isPublished AND not removed
      andConditions.push({
        [Op.and]: [
          {
            [Op.or]: [
              { adminPublished: true },
              { adminPublished: 1 }
            ]
          },
          {
            [Op.or]: [
              { shopPublished: true },
              { shopPublished: 1 }
            ]
          },
          {
            [Op.or]: [
              { isPublished: true },
              { isPublished: 1 }
            ]
          }
        ]
      });
      andConditions.push({
        status: { [Op.ne]: 'removed' }
      });

      // Filter out any content whose shop/user is suspended or deactivated
      try {
        const inactiveShops = await User.findAll({
          where: { status: { [Op.in]: ['suspended', 'deactivated'] } },
          attributes: ['id', 'username']
        });
        if (inactiveShops.length > 0) {
          const inactiveIds = inactiveShops.map(u => u.id);
          const inactiveNames = inactiveShops.map(u => (u.username || '').trim().toLowerCase()).filter(Boolean);
          andConditions.push({
            [Op.and]: [
              { userId: { [Op.notIn]: inactiveIds } },
              sequelize.where(sequelize.fn('LOWER', sequelize.fn('TRIM', sequelize.col('username'))), { [Op.notIn]: inactiveNames })
            ]
          });
        }
      } catch (_) {}
    }

    // Filter by type: 'REEL' or 'POST'
    if (req.query.type) {
      andConditions.push({ type: req.query.type.toUpperCase() });
    }

    let whereClause = {};
    if (andConditions.length > 0) {
      whereClause = { [Op.and]: andConditions };
    }

    const reqParams = { ...(req.query || {}), ...(req.body || {}) };
    const isProfileFilter = Boolean(rawUserId || rawUsername);
    const useSmartRanking = !isProfileFilter && !isManagingOwn && reqParams.smartFeed !== 'false';

    let reels = [];
    try {
      reels = await Reel.findAll({
        where: whereClause,
        order: [['id', 'DESC']],
        limit: useSmartRanking ? 500 : limit,
        offset: useSmartRanking ? 0 : offset
      });
    } catch (dbErr) {
      console.error('Reel.findAll error:', dbErr);
      return res.status(200).json([]);
    }

    const parseDealExpiryMs = (expiryRaw) => {
      if (!expiryRaw) return NaN;
      const clean = expiryRaw.toString().trim();
      if (!clean) return NaN;
      let expTime = Date.parse(clean);
      if (isNaN(expTime) && /^\d{1,2}[\/\-]\d{1,2}[\/\-]\d{4}/.test(clean)) {
        const m = clean.match(/^(\d{1,2})[\/\-](\d{1,2})[\/\-](\d{4})(?:\s+(\d{1,2}):(\d{2})\s*(AM|PM)?)?/i);
        if (m) {
          const d = parseInt(m[1], 10);
          const mo = parseInt(m[2], 10) - 1;
          const y = parseInt(m[3], 10);
          let hr = m[4] ? parseInt(m[4], 10) : 23;
          const mn = m[5] ? parseInt(m[5], 10) : 59;
          const ampm = (m[6] || '').toUpperCase();
          if (ampm === 'PM' && hr < 12) hr += 12;
          if (ampm === 'AM' && hr === 12) hr = 0;
          expTime = new Date(y, mo, d, hr, mn, 59).getTime();
        }
      }
      return expTime;
    };

    const stripExpiredDealFromReel = (r) => {
      if (!r) return r;
      if (r.dealExpiry) {
        const expMs = parseDealExpiryMs(r.dealExpiry);
        if (!isNaN(expMs) && Date.now() > expMs) {
          r._hasExpiredDeal = true;
          r.dealTitle = null;
          r.dealSubtitle = null;
          r.dealDiscount = null;
        }
      }
      if (!r.caption || !r.caption.includes('||DEAL_DATA:')) return r;
      try {
        const parts = r.caption.split('||DEAL_DATA:');
        const cleanCaption = parts[0].trim();
        const dealJsonStr = parts[1].split('||')[0];
        const dealObj = JSON.parse(dealJsonStr);
        const expiryRaw = (dealObj.dealExpiryDateTime || dealObj.dealExpiry || dealObj.expiryDate || '').toString().trim();
        if (expiryRaw) {
          const expTime = parseDealExpiryMs(expiryRaw);
          if (!isNaN(expTime) && Date.now() > expTime) {
            r.caption = cleanCaption;
            r._hasExpiredDeal = true;
            Reel.update({ caption: cleanCaption }, { where: { id: r.id } }).catch(() => {});
          } else {
            r._hasActiveDeal = true;
          }
        } else {
          r._hasActiveDeal = true;
        }
      } catch (_) {}
      return r;
    };

    let reelsJson = reels
      .map(r => stripExpiredDealFromReel(r.toJSON()))
      .filter(r => {
        if (!r) return false;
        if (!isManagingOwn) {
          const mediaUrl = (r.url || r.videoUrl || r.mediaUrl || r.imageUrl || r.productImage || r.dealImage || r.thumbnailUrl || r.coverUrl || '').toString().trim();
          if (!mediaUrl) return false;
          // Exclude expired deal reels when requested
          if (r._hasExpiredDeal && reqParams.excludeExpiredDeals === 'true') {
            return false;
          }
        }
        return true;
      });

    const uniqueUsernames = [...new Set(reelsJson.map(r => (r.username || '').toString().trim()).filter(Boolean))];
    const uniqueUserIds = [...new Set(reelsJson.map(r => parseInt(r.userId, 10)).filter(id => !isNaN(id) && id > 0))];
    const shopMetaByKey = {};
    const shopMetaById = {};

    if (uniqueUsernames.length > 0 || uniqueUserIds.length > 0) {
      try {
        const userOrClauses = [];
        if (uniqueUserIds.length > 0) {
          userOrClauses.push({ id: { [Op.in]: uniqueUserIds } });
        }
        if (uniqueUsernames.length > 0) {
          userOrClauses.push({ username: { [Op.in]: uniqueUsernames } });
          userOrClauses.push(...uniqueUsernames.map(u => sequelize.where(sequelize.fn('LOWER', sequelize.fn('TRIM', sequelize.col('username'))), u.toLowerCase())));
        }
        const users = await User.findAll({
          where: {
            [Op.or]: userOrClauses
          },
          attributes: ['id', 'username', 'userPhoto', 'status', 'category', 'location', 'address', 'latitude', 'longitude', 'created_at']
        });
        const userPhotoMap = {};
        users.forEach(u => {
          const meta = {
            id: u.id,
            username: u.username,
            userPhoto: u.userPhoto,
            status: (u.status || 'active').toString().toLowerCase(),
            category: (u.category || '').toString().trim(),
            location: (u.location || '').toString().trim(),
            address: (u.address || '').toString().trim(),
            latitude: u.latitude != null ? parseFloat(u.latitude) : null,
            longitude: u.longitude != null ? parseFloat(u.longitude) : null,
            createdAt: u.created_at || u.createdAt || null
          };
          if (u.id) {
            shopMetaById[u.id] = meta;
          }
          if (u.username) {
            const uKey = u.username.toString().trim().toLowerCase();
            const uNoSpace = uKey.replace(/[@\s]+/g, '');
            userPhotoMap[uKey] = u.userPhoto;
            userPhotoMap[u.username] = u.userPhoto;
            shopMetaByKey[uKey] = meta;
            shopMetaByKey[uNoSpace] = meta;
          }
        });

        // Double check and exclude any suspended/deactivated shop content for public feed
        if (!isManagingOwn) {
          reelsJson = reelsJson.filter(r => {
            const rKey = (r.username || '').toString().trim().toLowerCase();
            const meta = (r.userId && shopMetaById[r.userId]) || shopMetaByKey[rKey] || shopMetaByKey[rKey.replace(/[@\s]+/g, '')];
            if (meta && ['suspended', 'deactivated', 'banned', 'deleted'].includes(meta.status)) {
              return false;
            }
            return true;
          });
        }

        reelsJson.forEach(r => {
          const rKey = (r.username || '').toString().trim().toLowerCase();
          const meta = (r.userId && shopMetaById[r.userId]) || shopMetaByKey[rKey] || shopMetaByKey[rKey.replace(/[@\s]+/g, '')];
          if (meta) {
            if (meta.username) r.username = meta.username;
            if (meta.userPhoto) r.userPhoto = meta.userPhoto;
            if (!r.category && meta.category) r.category = meta.category;
            if (!r.shopLocation && (meta.location || meta.address)) {
              r.shopLocation = meta.location || meta.address;
            }
            if (meta.latitude != null && !isNaN(meta.latitude)) r.shopLatitude = meta.latitude;
            if (meta.longitude != null && !isNaN(meta.longitude)) r.shopLongitude = meta.longitude;
          } else if (userPhotoMap[rKey] || userPhotoMap[r.username]) {
            r.userPhoto = userPhotoMap[rKey] || userPhotoMap[r.username];
          }
        });
      } catch (uErr) {
        console.error('User photo/meta lookup error:', uErr);
      }
    }

    if (reelsJson.length > 0) {
      try {
        const reelIds = reelsJson.map(r => r.id).filter(Boolean);
        const [swipeRows] = await sequelize.query(`
          SELECT rs.reel_id AS reelId, rs.user_key AS userKey, rs.username, rs.user_photo AS userPhoto,
                 rs.swipe_count AS swipeCount, rs.deal_swipe_count AS dealSwipeCount, rs.updated_at AS updatedAt,
                 u.userPhoto AS dbUserPhoto
          FROM reel_swipes rs
          LEFT JOIN reels_users u ON LOWER(TRIM(u.username)) = rs.user_key OR LOWER(TRIM(u.email)) = rs.user_key
          WHERE rs.reel_id IN (${reelIds.map(id => parseInt(id, 10) || 0).join(',')})
          ORDER BY rs.updated_at DESC
        `);
        const swipesByReel = {};
        (swipeRows || []).forEach(row => {
          const rid = row.reelId;
          if (!swipesByReel[rid]) swipesByReel[rid] = [];
          swipesByReel[rid].push({
            username: row.username || row.userKey || 'User',
            userPhoto: row.dbUserPhoto || row.userPhoto || '',
            swipeCount: parseInt(row.swipeCount, 10) || 1,
            dealSwipeCount: parseInt(row.dealSwipeCount, 10) || 0,
            updatedAt: row.updatedAt
          });
        });
        reelsJson.forEach(r => {
          const list = swipesByReel[r.id] || [];
          r.swipedUsers = list;
          r.uniqueUsersCount = list.length;
          const sumFromUsers = list.reduce((acc, u) => acc + (parseInt(u.swipeCount, 10) || 0), 0);
          const effectiveSwipes = Math.max(parseInt(r.swipes, 10) || 0, sumFromUsers);
          r.swipes = effectiveSwipes.toString();
          r.swipesCount = effectiveSwipes;
        });
      } catch (_) {}
    }

    const requestStartMs = Date.now();
    // Authenticate feed request: verify JWT Bearer token or viewer session identity against User table
    if (!authUser) {
      const candidateViewerId = reqParams.viewerId ? parseInt(reqParams.viewerId, 10) : null;
      const candidateUsername = (reqParams.viewerUsername || '').toString().trim();
      const candidateEmail = (reqParams.viewerEmail || '').toString().trim();
      if ((candidateViewerId && !isNaN(candidateViewerId)) || candidateUsername || candidateEmail) {
        try {
          const viewerOr = [];
          if (candidateViewerId && !isNaN(candidateViewerId)) viewerOr.push({ id: candidateViewerId });
          if (candidateUsername) viewerOr.push({ username: candidateUsername });
          if (candidateEmail) viewerOr.push({ email: candidateEmail });
          const verifiedViewer = await User.findOne({
            where: { [Op.or]: viewerOr },
            attributes: ['id', 'username', 'email', 'role', 'status']
          });
          if (verifiedViewer) {
            const vStatus = (verifiedViewer.status || 'active').toString().toLowerCase();
            if (['suspended', 'deactivated', 'banned', 'deleted'].includes(vStatus)) {
              return res.status(403).json({ error: 'Account suspended or deactivated', suspended: true });
            }
            authUser = {
              id: verifiedViewer.id,
              username: verifiedViewer.username,
              email: verifiedViewer.email,
              role: verifiedViewer.role
            };
          }
        } catch (_) {}
      }
    }
    if (reqParams.requireAuth === 'true' && !authUser) {
      return res.status(401).json({ error: 'Authentication required for feed request' });
    }

    // Parse cursor-based pagination token if provided (format: base64 JSON or "offset:id:seed")
    let effectiveOffset = offset;
    let cursorSeed = parseInt(reqParams.sessionSeed, 10) || 0;
    const rawCursor = (reqParams.cursor || '').toString().trim();
    if (rawCursor) {
      try {
        const decodedCursor = JSON.parse(Buffer.from(rawCursor, 'base64').toString('utf8'));
        if (typeof decodedCursor.offset === 'number' && decodedCursor.offset >= 0) {
          effectiveOffset = decodedCursor.offset;
        }
        if (typeof decodedCursor.seed === 'number') {
          cursorSeed = decodedCursor.seed;
        }
      } catch (_) {
        const parts = rawCursor.split(':');
        const parsedOff = parseInt(parts[0], 10);
        if (!isNaN(parsedOff) && parsedOff >= 0) effectiveOffset = parsedOff;
      }
    }

    let totalEligibleCount = reelsJson.length;
    let nextCursor = null;
    let hasMore = false;

    if (useSmartRanking && reelsJson.length > 0) {
      try {
        await ensureUserReelInteractionsTable();

        // Configurable weighted ranking model
        const weights = {
          followedShop: 650,
          nearbyBase: 350,
          nearbyDistanceBonus: 120,
          followedNearbySynergy: 400,
          likeBase: 160,
          likePerCount: 20,
          watchBase: 90,
          watchPerSec: 3.5,
          completionBase: 110,
          completionPerCount: 28,
          shareBase: 95,
          sharePerCount: 25,
          saveBase: 85,
          categoryMatchBase: 80,
          skipReelPenalty: 450,
          skipShopPerCountPenalty: 45,
          freshnessMax: 55,
          coldStartFreshnessMax: 85,
          seenPenalty: 1800,
          creatorDiversityDecay: 110
        };
        if (reqParams.weights) {
          try {
            const customW = typeof reqParams.weights === 'string' ? JSON.parse(reqParams.weights) : reqParams.weights;
            if (customW && typeof customW === 'object') Object.assign(weights, customW);
          } catch (_) {}
        }

        const parseListParam = (val) => {
          if (!val) return [];
          if (Array.isArray(val)) return val.map(v => String(v).trim()).filter(Boolean);
          const s = String(val).trim();
          if (!s) return [];
          if (s.startsWith('[')) {
            try {
              const arr = JSON.parse(s);
              if (Array.isArray(arr)) return arr.map(v => String(v).trim()).filter(Boolean);
            } catch (_) {}
          }
          return s.split(',').map(v => v.trim()).filter(Boolean);
        };

        const normalizeKey = (s) => String(s || '').trim().toLowerCase().replace(/^@/, '');
        const normalizeCompact = (s) => normalizeKey(s).replace(/\s+/g, '');

        const followedSet = new Set();
        const addFollowed = (val) => {
          const k = normalizeKey(val);
          const c = normalizeCompact(val);
          if (k) followedSet.add(k);
          if (c) followedSet.add(c);
        };
        parseListParam(reqParams.followedShops).forEach(addFollowed);

        const shopAffinityMap = {};
        const bumpShopMetric = (shopVal, field, delta) => {
          const c = normalizeCompact(shopVal);
          if (!c) return;
          if (!shopAffinityMap[c]) {
            shopAffinityMap[c] = { likes: 0, watches: 0, watchTimeMs: 0, completions: 0, skips: 0, shares: 0, saves: 0, comments: 0, dealClaims: 0 };
          }
          shopAffinityMap[c][field] = (shopAffinityMap[c][field] || 0) + delta;
        };

        const likedShopsSet = new Set();
        const addLikedShop = (val, weight = 1) => {
          const k = normalizeKey(val);
          const c = normalizeCompact(val);
          if (k) likedShopsSet.add(k);
          if (c) {
            likedShopsSet.add(c);
            bumpShopMetric(c, 'likes', weight);
          }
        };
        parseListParam(reqParams.likedShops).forEach(v => addLikedShop(v, 1));

        const watchedShopsSet = new Set();
        const addWatchedShop = (val, weight = 1) => {
          const k = normalizeKey(val);
          const c = normalizeCompact(val);
          if (k) watchedShopsSet.add(k);
          if (c) {
            watchedShopsSet.add(c);
            bumpShopMetric(c, 'watches', weight);
          }
        };
        parseListParam(reqParams.watchedShops).forEach(v => addWatchedShop(v, 1));
        parseListParam(reqParams.completedShops).forEach(v => bumpShopMetric(v, 'completions', 1));
        parseListParam(reqParams.skippedShops).forEach(v => bumpShopMetric(v, 'skips', 1));
        parseListParam(reqParams.sharedShops).forEach(v => bumpShopMetric(v, 'shares', 1));
        parseListParam(reqParams.savedShops).forEach(v => bumpShopMetric(v, 'saves', 1));

        const skippedReelIds = new Set(parseListParam(reqParams.skippedReelIds).map(v => String(v).trim()).filter(Boolean));
        const completedReelIds = new Set(parseListParam(reqParams.completedReelIds).map(v => String(v).trim()).filter(Boolean));

        const interestWeights = {};
        const addInterestKeyword = (kw, w = 1) => {
          const clean = normalizeKey(kw);
          if (clean && clean.length >= 3) interestWeights[clean] = (interestWeights[clean] || 0) + w;
        };
        parseListParam(reqParams.categories).forEach(v => addInterestKeyword(v, 2));

        const seenReelIds = new Set(parseListParam(reqParams.seenReelIds).map(v => String(v).trim()).filter(Boolean));
        const impressionCountByReel = {};

        const viewerId = reqParams.viewerId || (authUser && authUser.id) || null;
        const viewerUsername = normalizeKey(reqParams.viewerUsername || (authUser && authUser.username) || '');
        const viewerEmail = normalizeKey(reqParams.viewerEmail || (authUser && authUser.email) || '');
        const viewerKeyCandidates = new Set(
          [viewerId ? `id:${viewerId}` : '', viewerId ? String(viewerId) : '', viewerUsername, normalizeCompact(viewerUsername), viewerEmail].filter(Boolean)
        );

        // 1. Enrich Followed shops from DB for this authenticated user
        if (viewerId) {
          try {
            const follows = await Follower.findAll({ where: { followerId: viewerId }, attributes: ['followingId'] });
            const followingIds = follows.map(f => f.followingId).filter(Boolean);
            if (followingIds.length > 0) {
              followingIds.forEach(id => followedSet.add(`id:${id}`));
              const followedUsers = await User.findAll({ where: { id: { [Op.in]: followingIds } }, attributes: ['id', 'username', 'category'] });
              followedUsers.forEach(u => {
                if (u.username) addFollowed(u.username);
                if (u.category) addInterestKeyword(u.category, 1.5);
              });
            }
          } catch (_) {}
        }

        // 2. Enrich per-user interaction signals from `user_reel_interactions` table
        const reelByIdMap = {};
        reelsJson.forEach(r => { if (r && r.id != null) reelByIdMap[String(r.id)] = r; });

        if (viewerKeyCandidates.size > 0 || viewerId) {
          try {
            const keyList = Array.from(viewerKeyCandidates);
            const whereParts = [];
            const replacements = {};
            if (viewerId && !isNaN(parseInt(viewerId, 10))) {
              whereParts.push('user_id = :viewerId');
              replacements.viewerId = parseInt(viewerId, 10);
            }
            if (keyList.length > 0) {
              whereParts.push('user_key IN (:keyList)');
              replacements.keyList = keyList;
            }
            if (whereParts.length > 0) {
              const [interactionRows] = await sequelize.query(
                `SELECT reel_id, shop_username, category, liked, saved, shared_count,
                        commented_count, deal_claimed, watch_time_ms, completed_count,
                        skip_count, impression_count, last_seen_at
                 FROM user_reel_interactions
                 WHERE ${whereParts.join(' OR ')}
                 ORDER BY updated_at DESC
                 LIMIT 400`,
                { replacements }
              );
              (interactionRows || []).forEach(row => {
                const rid = String(row.reel_id || '');
                const matchedReel = reelByIdMap[rid];
                const shopName = row.shop_username || (matchedReel && matchedReel.username) || '';
                const catText = row.category || (matchedReel && matchedReel.category) || '';

                if (row.liked) {
                  addLikedShop(shopName, 2);
                  if (catText) addInterestKeyword(catText, 3);
                }
                if (row.saved) {
                  bumpShopMetric(shopName, 'saves', 2);
                  if (catText) addInterestKeyword(catText, 3);
                }
                const sharedCnt = parseInt(row.shared_count, 10) || 0;
                if (sharedCnt > 0) {
                  bumpShopMetric(shopName, 'shares', sharedCnt);
                  if (catText) addInterestKeyword(catText, 2.5 * Math.min(sharedCnt, 3));
                }
                const commentedCnt = parseInt(row.commented_count, 10) || 0;
                if (commentedCnt > 0) {
                  bumpShopMetric(shopName, 'comments', commentedCnt);
                  if (catText) addInterestKeyword(catText, 2 * Math.min(commentedCnt, 3));
                }
                if (row.deal_claimed) {
                  bumpShopMetric(shopName, 'dealClaims', 2);
                  if (catText) addInterestKeyword(catText, 3.5);
                }
                const watchMs = parseInt(row.watch_time_ms, 10) || 0;
                if (watchMs > 0) {
                  addWatchedShop(shopName, 1);
                  bumpShopMetric(shopName, 'watchTimeMs', watchMs);
                  if (watchMs >= 4000 && catText) addInterestKeyword(catText, Math.min(4, watchMs / 5000));
                }
                const completedCnt = parseInt(row.completed_count, 10) || 0;
                if (completedCnt > 0) {
                  completedReelIds.add(rid);
                  bumpShopMetric(shopName, 'completions', completedCnt);
                  if (catText) addInterestKeyword(catText, 2.5 * Math.min(completedCnt, 3));
                }
                const skipCnt = parseInt(row.skip_count, 10) || 0;
                if (skipCnt > 0 && !row.liked && !row.saved && completedCnt === 0) {
                  skippedReelIds.add(rid);
                  bumpShopMetric(shopName, 'skips', skipCnt);
                }
                const impCnt = parseInt(row.impression_count, 10) || 0;
                if (impCnt > 0 && rid) impressionCountByReel[rid] = impCnt;
                if ((impCnt > 0 || watchMs >= 2000 || completedCnt > 0) && rid) {
                  seenReelIds.add(rid);
                }
              });
            }
          } catch (_) {}
        }

        // 3. Enrich from ReelLike and reel_swipes tables for this user
        if (viewerUsername || viewerId) {
          try {
            const likeOr = [];
            if (viewerId) likeOr.push({ userId: viewerId });
            if (viewerUsername) likeOr.push({ username: viewerUsername });
            if (likeOr.length > 0) {
              const userLikes = await ReelLike.findAll({ where: { [Op.or]: likeOr }, attributes: ['reelId'], limit: 120 });
              const likedReelIds = new Set(userLikes.map(l => String(l.reelId)));
              reelsJson.forEach(r => {
                if (likedReelIds.has(String(r.id)) && r.username) {
                  addLikedShop(r.username, 1);
                  if (r.category) addInterestKeyword(r.category, 2);
                }
              });
            }
          } catch (_) {}
        }

        if (viewerUsername) {
          reelsJson.forEach(r => {
            if (Array.isArray(r.swipedUsers) && r.swipedUsers.some(u => normalizeKey(u.username) === viewerUsername) && r.username) {
              addWatchedShop(r.username, 1);
              if (r.category) addInterestKeyword(r.category, 1);
            }
          });
        }

        const isColdStartUser =
          followedSet.size === 0 &&
          likedShopsSet.size === 0 &&
          watchedShopsSet.size === 0 &&
          Object.keys(interestWeights).length === 0 &&
          Object.keys(shopAffinityMap).length === 0;

        const locationGranted = reqParams.locationGranted !== 'false';
        const viewerLat = locationGranted && reqParams.lat != null && reqParams.lat !== '' ? parseFloat(reqParams.lat) : NaN;
        const viewerLng = locationGranted && reqParams.lng != null && reqParams.lng !== '' ? parseFloat(reqParams.lng) : NaN;
        const hasViewerCoords = !isNaN(viewerLat) && !isNaN(viewerLng);
        const viewerCity = locationGranted ? normalizeKey(reqParams.city || '') : '';
        const nearbyRadiusKm = parseFloat(reqParams.radiusKm) || 25;
        const isRefreshRequest = reqParams.refresh === 'true' || reqParams.refresh === '1';
        const sessionSeed = cursorSeed;

        const haversineKm = (lat1, lon1, lat2, lon2) => {
          const toRad = (deg) => (deg * Math.PI) / 180;
          const R = 6371;
          const dLat = toRad(lat2 - lat1);
          const dLon = toRad(lon2 - lon1);
          const a = Math.sin(dLat / 2) * Math.sin(dLat / 2) + Math.cos(toRad(lat1)) * Math.cos(toRad(lat2)) * Math.sin(dLon / 2) * Math.sin(dLon / 2);
          return R * 2 * Math.atan2(Math.sqrt(a), Math.sqrt(1 - a));
        };

        const reelCountByShop = {};
        reelsJson.forEach(r => {
          const k = normalizeCompact(r.username);
          if (k) reelCountByShop[k] = (reelCountByShop[k] || 0) + 1;
        });

        // Deduplicate by reel ID and media URL
        const dedupedReels = [];
        const seenIdsInBatch = new Set();
        const seenMediaSigs = new Set();
        for (const r of reelsJson) {
          const rid = String(r.id || '');
          const mediaUrl = String(r.videoUrl || r.url || r.mediaUrl || r.imageUrl || r.productImage || r.dealImage || r.thumbnailUrl || r.coverUrl || '').trim();
          const mediaSig = `${normalizeCompact(r.username)}|${mediaUrl}`;
          if (rid && seenIdsInBatch.has(rid)) continue;
          if (mediaUrl && seenMediaSigs.has(mediaSig)) continue;
          if (rid) seenIdsInBatch.add(rid);
          if (mediaUrl) seenMediaSigs.add(mediaSig);
          dedupedReels.push(r);
        }

        const nowMs = Date.now();
        const sevenDaysMs = 7 * 24 * 60 * 60 * 1000;
        const creatorOccurrenceCount = {};

        const scoredReels = dedupedReels.map(r => {
          const rid = String(r.id || '');
          const shopKey = normalizeKey(r.username);
          const shopCompact = normalizeCompact(r.username);
          const meta = shopMetaByKey[shopKey] || shopMetaByKey[shopCompact] || {};
          const shopStats = shopAffinityMap[shopCompact] || { likes: 0, watches: 0, watchTimeMs: 0, completions: 0, skips: 0, shares: 0, saves: 0, comments: 0, dealClaims: 0 };

          const isFollowed =
            followedSet.has(shopKey) ||
            followedSet.has(shopCompact) ||
            (r.userId && followedSet.has(`id:${r.userId}`)) ||
            (meta.id && followedSet.has(`id:${meta.id}`));

          let distanceKm = null;
          if (hasViewerCoords && meta.latitude != null && meta.longitude != null && !isNaN(meta.latitude) && !isNaN(meta.longitude)) {
            distanceKm = haversineKm(viewerLat, viewerLng, meta.latitude, meta.longitude);
          }

          let isCityMatch = false;
          if (viewerCity && viewerCity.length >= 2) {
            const locText = `${meta.location || ''} ${meta.address || ''} ${r.shopLocation || ''} ${r.location || ''} ${r.caption || ''}`.toLowerCase();
            isCityMatch = locText.includes(viewerCity);
          }

          const isNearby = locationGranted && ((distanceKm !== null && distanceKm <= nearbyRadiusKm) || isCityMatch);
          const isLikedShop = likedShopsSet.has(shopKey) || likedShopsSet.has(shopCompact) || shopStats.likes > 0;
          const isWatchedShop = watchedShopsSet.has(shopKey) || watchedShopsSet.has(shopCompact) || shopStats.watches > 0 || shopStats.watchTimeMs >= 3000;
          const isCompletedShop = shopStats.completions > 0;
          const isSharedOrSavedShop = shopStats.shares > 0 || shopStats.saves > 0 || shopStats.comments > 0 || shopStats.dealClaims > 0;

          const hay = `${meta.category || ''} ${r.category || ''} ${r.caption || ''} ${r.dealTitle || ''}`.toLowerCase();
          let matchedInterestWeight = 0;
          for (const [kw, w] of Object.entries(interestWeights)) {
            if (kw.length >= 3 && hay.includes(kw)) matchedInterestWeight += w;
          }
          const hasInterestMatch = matchedInterestWeight > 0;
          const isPersonalized = isLikedShop || isWatchedShop || isCompletedShop || isSharedOrSavedShop || hasInterestMatch;

          const likesCount = parseInt(r.likes, 10) || 0;
          const commentsCount = parseInt(r.comments, 10) || 0;
          const sharesCount = parseInt(r.shares, 10) || 0;
          const swipesCount = parseInt(r.swipesCount || r.swipes, 10) || 0;
          const viewsCount = parseInt(r.views, 10) || 0;
          const engagementScore = likesCount * 4 + commentsCount * 6 + sharesCount * 8 + swipesCount * 3 + Math.min(viewsCount * 0.2, 100);
          const isTrending = engagementScore >= 25 || likesCount >= 2 || swipesCount >= 5 || viewsCount >= 100;

          let isNewShop = (reelCountByShop[shopCompact] || 0) <= 2 && viewsCount < 250 && swipesCount < 10;
          if (meta.createdAt) {
            const createdMs = Date.parse(meta.createdAt);
            if (!isNaN(createdMs) && nowMs - createdMs <= sevenDaysMs) isNewShop = true;
          }

          let tier = 6;
          let category = 'new_shop';
          if (isFollowed && isNearby) {
            tier = 1;
            category = 'followed_nearby';
          } else if (isFollowed) {
            tier = 2;
            category = 'followed';
          } else if (isNearby) {
            tier = 3;
            category = 'nearby';
          } else if (isPersonalized) {
            tier = 4;
            category = 'personalized';
          } else if (isColdStartUser && (isTrending || r._hasActiveDeal)) {
            tier = 5;
            category = 'trending';
          } else if (isNewShop && !isTrending) {
            tier = 6;
            category = 'new_shop';
          } else if (isTrending) {
            tier = 5;
            category = 'trending';
          }

          let score = 0;
          if (isFollowed) score += weights.followedShop;
          if (isNearby) {
            score += weights.nearbyBase;
            if (distanceKm !== null) {
              score += Math.max(0, weights.nearbyDistanceBonus * (1 - distanceKm / Math.max(nearbyRadiusKm, 1)));
            } else if (isCityMatch) {
              score += 70;
            }
          }
          if (isFollowed && isNearby) score += weights.followedNearbySynergy;

          if (isLikedShop) score += weights.likeBase + Math.min(80, shopStats.likes * weights.likePerCount);
          if (isWatchedShop) {
            const watchSec = (shopStats.watchTimeMs || 0) / 1000;
            score += weights.watchBase + Math.min(110, watchSec * weights.watchPerSec + shopStats.watches * 12);
          }
          if (isCompletedShop) score += weights.completionBase + Math.min(90, shopStats.completions * weights.completionPerCount);
          if (completedReelIds.has(rid)) score += 40;
          if (shopStats.shares > 0) score += weights.shareBase + Math.min(80, shopStats.shares * weights.sharePerCount);
          if (shopStats.saves > 0 || shopStats.comments > 0 || shopStats.dealClaims > 0) {
            score += weights.saveBase + Math.min(75, (shopStats.saves + shopStats.comments + shopStats.dealClaims) * 20);
          }
          if (hasInterestMatch) score += weights.categoryMatchBase + Math.min(90, matchedInterestWeight * 15);

          if (skippedReelIds.has(rid)) score -= weights.skipReelPenalty;
          if (shopStats.skips > 0 && !isFollowed) {
            const netSkipPenalty = Math.max(0, shopStats.skips - (shopStats.likes + shopStats.completions));
            score -= Math.min(220, netSkipPenalty * weights.skipShopPerCountPenalty);
          }

          if (r._hasActiveDeal) score += 50;
          score += Math.min(220, engagementScore * (isColdStartUser ? 3.2 : 2.5));
          if (isNewShop) score += 140;

          const createdMs = r.createdAt ? Date.parse(r.createdAt) : NaN;
          if (!isNaN(createdMs)) {
            const ageDays = Math.max(0, (nowMs - createdMs) / (1000 * 60 * 60 * 24));
            score += Math.max(0, (isColdStartUser ? weights.coldStartFreshnessMax : weights.freshnessMax) - ageDays * 1.8);
          }

          if (isRefreshRequest || sessionSeed > 0) {
            const seedVal = sessionSeed || Math.floor(nowMs / 60000);
            const hashVariation = ((parseInt(rid, 10) || 1) * 2654435761 + seedVal) % 19;
            score += (hashVariation - 9) * 1.2;
          }

          // Creator diversity decay so one shop does not dominate the feed
          const cKey = shopCompact || shopKey || rid;
          const occ = creatorOccurrenceCount[cKey] || 0;
          creatorOccurrenceCount[cKey] = occ + 1;
          if (occ > 0) {
            score -= occ * weights.creatorDiversityDecay;
          }

          // Seen history as a ranking penalty, not an absolute exclusion when content is limited
          const isSeen = seenReelIds.has(rid);
          if (isSeen) {
            const impCount = Math.max(1, impressionCountByReel[rid] || 1);
            score -= weights.seenPenalty + Math.min(600, (impCount - 1) * 120);
          }

          r.recommendationTier = tier;
          r.recommendationCategory = category;
          r.recommendationScore = Math.round(score * 10) / 10;
          r.distanceKm = distanceKm !== null ? Math.round(distanceKm * 10) / 10 : null;
          r.isFollowedShop = isFollowed;
          r.isNearbyShop = isNearby;
          r.isNewShop = isNewShop;
          r.isColdStartRecommendation = isColdStartUser;
          r._isSeen = isSeen;
          r._shopKey = cKey;
          return r;
        });

        const interleavePool = (pool) => {
          const buckets = { 1: [], 2: [], 3: [], 4: [], 5: [], 6: [] };
          pool.forEach(item => {
            const t = buckets[item.recommendationTier] ? item.recommendationTier : 5;
            buckets[t].push(item);
          });
          Object.values(buckets).forEach(arr => {
            arr.sort((a, b) => (b.recommendationScore - a.recommendationScore) || ((parseInt(b.id, 10) || 0) - (parseInt(a.id, 10) || 0)));
          });

          const schedule = isColdStartUser
            ? [[3, 5, 6, 1, 2, 4], [5, 3, 6, 4, 1, 2], [3, 6, 5, 4, 1, 2], [5, 6, 3, 4, 1, 2], [6, 5, 3, 4, 1, 2]]
            : [[1, 2, 3, 4, 5, 6], [1, 2, 4, 3, 5, 6], [3, 1, 2, 4, 5, 6], [4, 1, 2, 3, 5, 6], [1, 2, 3, 5, 4, 6], [5, 4, 3, 2, 1, 6], [6, 4, 5, 3, 2, 1], [2, 1, 3, 4, 5, 6]];

          const result = [];
          const total = pool.length;
          let step = 0;

          const pickDiverseFromBuckets = (prefOrder, recentShops) => {
            // Pass 1: find an item in preferred tier order whose creator is not in recentShops
            for (const tierNum of prefOrder) {
              const bucketArr = buckets[tierNum];
              if (!bucketArr || bucketArr.length === 0) continue;
              const diffIdx = bucketArr.findIndex(item => !recentShops.has(item._shopKey));
              if (diffIdx >= 0) {
                return bucketArr.splice(diffIdx, 1)[0];
              }
            }
            // Pass 2: fallback when only recentShops remain
            for (const tierNum of prefOrder) {
              const bucketArr = buckets[tierNum];
              if (bucketArr && bucketArr.length > 0) {
                return bucketArr.shift();
              }
            }
            return null;
          };

          while (result.length < total) {
            const prefOrder = schedule[step % schedule.length];
            const recentShops = new Set();
            if (result.length > 0) recentShops.add(result[result.length - 1]._shopKey);
            if (result.length > 1) recentShops.add(result[result.length - 2]._shopKey);
            const picked = pickDiverseFromBuckets(prefOrder, recentShops);
            if (!picked) break;
            result.push(picked);
            step++;
          }
          return result;
        };

        const unseenPool = scoredReels.filter(r => !r._isSeen || r.recommendationScore > 0);
        const seenPool = scoredReels.filter(r => r._isSeen && r.recommendationScore <= 0);
        const rankedAll = [...interleavePool(unseenPool), ...interleavePool(seenPool)];

        rankedAll.forEach(r => {
          delete r._isSeen;
          delete r._shopKey;
          delete r._hasExpiredDeal;
          delete r._hasActiveDeal;
        });

        totalEligibleCount = rankedAll.length;
        reelsJson = rankedAll.slice(effectiveOffset, effectiveOffset + limit);
        hasMore = effectiveOffset + reelsJson.length < totalEligibleCount;
        if (hasMore && reelsJson.length > 0) {
          const lastItem = reelsJson[reelsJson.length - 1];
          nextCursor = Buffer.from(
            JSON.stringify({ offset: effectiveOffset + reelsJson.length, lastId: lastItem.id, seed: sessionSeed })
          ).toString('base64');
        }
      } catch (rankErr) {
        console.error('Smart ranking fallback error:', rankErr);
        totalEligibleCount = reelsJson.length;
        reelsJson = reelsJson.slice(effectiveOffset, effectiveOffset + limit);
        hasMore = effectiveOffset + reelsJson.length < totalEligibleCount;
      }
    } else {
      hasMore = reelsJson.length >= limit;
      if (hasMore && reelsJson.length > 0) {
        const lastItem = reelsJson[reelsJson.length - 1];
        nextCursor = Buffer.from(
          JSON.stringify({ offset: effectiveOffset + reelsJson.length, lastId: lastItem.id, seed: cursorSeed })
        ).toString('base64');
      }
    }

    // Optimize video and thumbnail URLs for CDN delivery and normalize metadata
    const optimizeCdnUrl = (rawUrl, isVideo = false) => {
      const s = String(rawUrl || '').trim();
      if (!s || !s.startsWith('http')) return s;
      if (s.includes('res.cloudinary.com') && s.includes('/upload/') && !s.includes('/upload/f_auto') && !s.includes('/upload/q_auto')) {
        return s.replace('/upload/', isVideo ? '/upload/f_auto,q_auto:good/' : '/upload/f_auto,q_auto,w_720/');
      }
      return s;
    };

    reelsJson.forEach(r => {
      if (r.videoUrl) r.videoUrl = optimizeCdnUrl(r.videoUrl, true);
      if (r.url) r.url = optimizeCdnUrl(r.url, true);
      const rawThumb = r.thumbnailUrl || r.imageUrl || r.productImage || r.dealImage || r.coverUrl || '';
      if (rawThumb) {
        r.thumbnailUrl = optimizeCdnUrl(rawThumb, false);
        r.imageUrl = r.imageUrl ? optimizeCdnUrl(r.imageUrl, false) : r.thumbnailUrl;
      }
      if (nextCursor) r.nextCursor = nextCursor;
      r.comments_disabled = r.comments_disabled === true || r.comments_disabled === 1 || r.comments_disabled === '1' || r.comments_disabled === 'true';
      r.likes_disabled = r.likes_disabled === true || r.likes_disabled === 1 || r.likes_disabled === '1' || r.likes_disabled === 'true';
      r.shares_disabled = r.shares_disabled === true || r.shares_disabled === 1 || r.shares_disabled === '1' || r.shares_disabled === 'true';
    });

    const latencyMs = Date.now() - requestStartMs;
    res.set('X-Next-Cursor', nextCursor || '');
    res.set('X-Has-More', hasMore ? 'true' : 'false');
    res.set('X-Feed-Latency-Ms', String(latencyMs));

    if (reqParams.envelope === 'true') {
      return res.status(200).json({
        status: true,
        items: reelsJson,
        reels: reelsJson,
        nextCursor,
        hasMore,
        latencyMs
      });
    }
    res.status(200).json(reelsJson);
  } catch (err) {
    console.error('Fetch reels error:', err);
    res.status(200).json([]);
  }
};

let _interactionsTableReady = false;
async function ensureUserReelInteractionsTable() {
  if (_interactionsTableReady) return;
  try {
    await sequelize.query(`
      CREATE TABLE IF NOT EXISTS user_reel_interactions (
        id INT AUTO_INCREMENT PRIMARY KEY,
        user_key VARCHAR(150) NOT NULL,
        user_id INT NULL,
        reel_id INT NOT NULL,
        shop_username VARCHAR(150) NULL,
        category VARCHAR(255) NULL,
        liked TINYINT(1) DEFAULT 0,
        saved TINYINT(1) DEFAULT 0,
        shared_count INT DEFAULT 0,
        commented_count INT DEFAULT 0,
        deal_claimed TINYINT(1) DEFAULT 0,
        watch_time_ms BIGINT DEFAULT 0,
        completed_count INT DEFAULT 0,
        skip_count INT DEFAULT 0,
        impression_count INT DEFAULT 0,
        last_seen_at DATETIME DEFAULT CURRENT_TIMESTAMP,
        updated_at DATETIME DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
        UNIQUE KEY unique_user_reel (user_key, reel_id),
        INDEX idx_user_key (user_key),
        INDEX idx_user_id (user_id)
      ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;
    `);
    _interactionsTableReady = true;
  } catch (_) {}
}

function resolveAuthenticatedUser(req) {
  const authHeader = req.headers.authorization;
  if (!authHeader || !authHeader.startsWith('Bearer ')) return null;
  const token = authHeader.split(' ')[1];
  try {
    return jwt.verify(token, process.env.JWT_SECRET || 'balt_reels_secret_key_2026');
  } catch (_) {
    try {
      return jwt.verify(token, 'balt_reels_secret');
    } catch (_) {
      return null;
    }
  }
}

const handlePostUserInteractions = async (req, res) => {
  try {
    await ensureUserReelInteractionsTable();
    const authUser = resolveAuthenticatedUser(req);
    const body = req.body || {};
    const rawUserId = body.userId || body.viewerId || (authUser && authUser.id) || null;
    const parsedUserId = rawUserId != null && !isNaN(parseInt(rawUserId, 10)) ? parseInt(rawUserId, 10) : null;
    const rawUsername = (body.username || body.viewerUsername || (authUser && authUser.username) || '').toString().trim();
    const rawEmail = (body.email || body.viewerEmail || (authUser && authUser.email) || '').toString().trim();
    const userKey = (
      body.userKey ||
      (parsedUserId ? `id:${parsedUserId}` : '') ||
      rawUsername.toLowerCase() ||
      rawEmail.toLowerCase()
    ).toString().trim().toLowerCase();

    if (!userKey) {
      return res.status(400).json({ error: 'userKey or authenticated user required' });
    }

    const events = Array.isArray(body.events) ? body.events : [body];
    let processed = 0;

    for (const ev of events) {
      if (!ev) continue;
      const reelId = parseInt(ev.reelId || ev.id || ev.serverId, 10);
      if (isNaN(reelId) || reelId <= 0) continue;

      const eventType = (ev.type || ev.action || 'watch').toString().trim().toLowerCase();
      const shopUsername = (ev.shopUsername || ev.username || '').toString().trim().slice(0, 150) || null;
      const category = (ev.category || '').toString().trim().slice(0, 255) || null;
      const watchTimeMs = Math.max(0, parseInt(ev.watchTimeMs || ev.watchDurationMs || 0, 10) || 0);
      const isLiked = ev.isLiked === true || eventType === 'like' ? 1 : (ev.isLiked === false || eventType === 'unlike' ? 0 : null);
      const isSaved = ev.isSaved === true || eventType === 'save' ? 1 : (ev.isSaved === false || eventType === 'unsave' ? 0 : null);
      const isCompleted = ev.isCompleted === true || eventType === 'complete' || eventType === 'completed' ? 1 : 0;
      const isSkipped = ev.isSkipped === true || eventType === 'skip' || eventType === 'skipped' ? 1 : 0;
      const isShared = ev.isShared === true || eventType === 'share' ? 1 : 0;
      const isCommented = ev.isCommented === true || eventType === 'comment' ? 1 : 0;
      const isDealClaimed = ev.isDealClaimed === true || eventType === 'deal_claim' ? 1 : 0;
      const isImpression = eventType === 'impression' || eventType === 'view' || eventType === 'watch' || watchTimeMs > 0 ? 1 : 0;

      await sequelize.query(
        `INSERT INTO user_reel_interactions (
           user_key, user_id, reel_id, shop_username, category,
           liked, saved, shared_count, commented_count, deal_claimed,
           watch_time_ms, completed_count, skip_count, impression_count,
           last_seen_at, updated_at
         ) VALUES (
           :userKey, :userId, :reelId, :shopUsername, :category,
           :initLiked, :initSaved, :isShared, :isCommented, :isDealClaimed,
           :watchTimeMs, :isCompleted, :isSkipped, :isImpression,
           NOW(), NOW()
         )
         ON DUPLICATE KEY UPDATE
           user_id = COALESCE(:userId, user_id),
           shop_username = COALESCE(:shopUsername, shop_username),
           category = COALESCE(:category, category),
           liked = CASE WHEN :isLiked IS NOT NULL THEN :isLiked ELSE liked END,
           saved = CASE WHEN :isSaved IS NOT NULL THEN :isSaved ELSE saved END,
           shared_count = shared_count + :isShared,
           commented_count = commented_count + :isCommented,
           deal_claimed = GREATEST(deal_claimed, :isDealClaimed),
           watch_time_ms = watch_time_ms + :watchTimeMs,
           completed_count = completed_count + :isCompleted,
           skip_count = skip_count + :isSkipped,
           impression_count = impression_count + :isImpression,
           last_seen_at = NOW(),
           updated_at = NOW()`,
        {
          replacements: {
            userKey,
            userId: parsedUserId,
            reelId,
            shopUsername,
            category,
            initLiked: isLiked === 1 ? 1 : 0,
            initSaved: isSaved === 1 ? 1 : 0,
            isLiked,
            isSaved,
            isShared,
            isCommented,
            isDealClaimed,
            watchTimeMs,
            isCompleted,
            isSkipped,
            isImpression
          }
        }
      );
      processed++;
    }

    return res.status(200).json({ status: 'success', processed });
  } catch (err) {
    console.error('Record user reel interactions error:', err);
    return res.status(200).json({ status: 'error', message: err.message });
  }
};

const handleGetUserInteractions = async (req, res) => {
  try {
    await ensureUserReelInteractionsTable();
    const authUser = resolveAuthenticatedUser(req);
    const q = { ...(req.query || {}), ...(req.body || {}) };
    const rawUserId = q.userId || q.viewerId || (authUser && authUser.id) || null;
    const parsedUserId = rawUserId != null && !isNaN(parseInt(rawUserId, 10)) ? parseInt(rawUserId, 10) : null;
    const rawUsername = (q.username || q.viewerUsername || (authUser && authUser.username) || '').toString().trim().toLowerCase();
    const rawEmail = (q.email || q.viewerEmail || (authUser && authUser.email) || '').toString().trim().toLowerCase();
    const candidateKeys = [
      q.userKey ? String(q.userKey).trim().toLowerCase() : '',
      parsedUserId ? `id:${parsedUserId}` : '',
      rawUsername,
      rawEmail
    ].filter(Boolean);

    if (candidateKeys.length === 0 && !parsedUserId) {
      return res.status(200).json({ interactions: [] });
    }

    const whereParts = [];
    const replacements = {};
    if (parsedUserId) {
      whereParts.push('user_id = :userId');
      replacements.userId = parsedUserId;
    }
    if (candidateKeys.length > 0) {
      whereParts.push('user_key IN (:candidateKeys)');
      replacements.candidateKeys = candidateKeys;
    }

    const [rows] = await sequelize.query(
      `SELECT reel_id AS reelId, shop_username AS shopUsername, category,
              liked, saved, shared_count AS sharedCount, commented_count AS commentedCount,
              deal_claimed AS dealClaimed, watch_time_ms AS watchTimeMs,
              completed_count AS completedCount, skip_count AS skipCount,
              impression_count AS impressionCount, last_seen_at AS lastSeenAt
       FROM user_reel_interactions
       WHERE ${whereParts.join(' OR ')}
       ORDER BY updated_at DESC
       LIMIT 300`,
      { replacements }
    );

    return res.status(200).json({ status: 'success', interactions: rows || [] });
  } catch (err) {
    console.error('Get user reel interactions error:', err);
    return res.status(200).json({ status: 'error', interactions: [] });
  }
};

router.post('/user/reels/interactions', handlePostUserInteractions);
router.post('/reels/interactions', handlePostUserInteractions);
router.get('/user/reels/interactions', handleGetUserInteractions);
router.get('/reels/interactions', handleGetUserInteractions);

router.get('/user/reels', handleGetReels);
router.post('/user/reels', handleGetReels);
router.get('/reels', handleGetReels);
router.post('/reels', handleGetReels);

// Shop publish/unpublish toggle & set endpoint
const handleShopPublishStatus = async (req, res) => {
  try {
    const reelId = req.params.id;
    const reel = await Reel.findByPk(reelId);
    if (!reel) {
      return res.status(404).json({ error: 'Reel not found' });
    }

    // Authenticate user
    const authHeader = req.headers['authorization'];
    if (!authHeader || !authHeader.startsWith('Bearer ')) {
      return res.status(401).json({ error: 'Authentication required' });
    }

    let user;
    try {
      const token = authHeader.split(' ')[1];
      user = jwt.verify(token, process.env.JWT_SECRET || 'balt_reels_secret_key_2026');
    } catch (_) {
      try {
        const token = authHeader.split(' ')[1];
        user = jwt.verify(token, 'balt_reels_secret');
      } catch (_) {
        return res.status(401).json({ error: 'Invalid or expired token' });
      }
    }

    // Verify user is not suspended or deactivated
    const dbUser = await User.findByPk(user.id);
    if (!dbUser) {
      return res.status(401).json({ error: 'ACCOUNT_DELETED', message: 'User not found' });
    }
    if (dbUser.status === 'suspended' || dbUser.status === 'deactivated') {
      const isSusp = dbUser.status === 'suspended';
      return res.status(403).json({
        success: false,
        code: isSusp ? 'SHOP_ACCOUNT_SUSPENDED' : 'SHOP_ACCOUNT_DEACTIVATED',
        error: isSusp ? 'ACCOUNT_SUSPENDED' : 'ACCOUNT_DEACTIVATED',
        accountStatus: dbUser.status,
        reason: dbUser.statusReason || null,
        message: dbUser.statusReason
          ? `Your shop account has been ${isSusp ? 'suspended' : 'deactivated'} by Admin. Reason: ${dbUser.statusReason}`
          : `Your shop account has been ${isSusp ? 'suspended' : 'deactivated'} by Admin. You have been logged out. Please contact support for assistance.`
      });
    }

    // Role & Ownership check (test 7: One shop attempts to modify another shop's reel -> rejected)
    const isOwner = (reel.userId && reel.userId === dbUser.id) ||
      (reel.username && reel.username.trim().toLowerCase() === dbUser.username.trim().toLowerCase());
    const isAdmin = dbUser.role === 'admin' || user.role === 'admin';

    if (!isOwner && !isAdmin) {
      return res.status(403).json({
        error: 'FORBIDDEN',
        message: 'You can only publish or unpublish your own reels'
      });
    }

    // Check requested publish state:
    let targetShopPublished;
    if (req.body.shopPublished !== undefined) {
      targetShopPublished = req.body.shopPublished === true || req.body.shopPublished === 'true' || req.body.shopPublished === 1;
    } else if (req.body.isPublished !== undefined) {
      targetShopPublished = req.body.isPublished === true || req.body.isPublished === 'true' || req.body.isPublished === 1;
    } else {
      targetShopPublished = !reel.shopPublished;
    }

    // CRITICAL: If Admin unpublished this reel, shop CANNOT publish it (Requirement 2 & test 4)
    if (targetShopPublished && !reel.adminPublished && !isAdmin) {
      return res.status(403).json({
        error: 'ADMIN_BLOCKED',
        adminPublished: false,
        message: 'This reel was unpublished by Admin. Please contact Admin to publish it again.'
      });
    }

    reel.shopPublished = targetShopPublished;
    if (!targetShopPublished) {
      reel.unpublishedReason = req.body.reason || 'Unpublished by Shop';
      reel.unpublishedAt = new Date();
    } else if (reel.adminPublished) {
      reel.unpublishedReason = null;
      reel.unpublishedAt = null;
    }

    reel.isPublished = !!(reel.adminPublished && reel.shopPublished);
    reel.status = !reel.adminPublished ? 'unpublished_by_admin' : (!reel.shopPublished ? 'unpublished_by_shop' : 'published');

    await reel.save();

    res.json({
      success: true,
      message: targetShopPublished ? 'Reel published successfully' : 'Reel unpublished by Shop',
      reel: {
        id: reel.id,
        adminPublished: reel.adminPublished,
        shopPublished: reel.shopPublished,
        isPublished: reel.isPublished,
        status: reel.status,
        unpublishedReason: reel.unpublishedReason,
        unpublishedAt: reel.unpublishedAt
      }
    });
  } catch (err) {
    console.error('Shop publish-status error:', err);
    res.status(500).json({ error: 'Internal server error', details: err.message });
  }
};

router.put('/user/reels/:id/publish-status', handleShopPublishStatus);
router.put('/reels/:id/publish-status', handleShopPublishStatus);
router.post('/user/reels/:id/publish-status', handleShopPublishStatus);
router.post('/reels/:id/publish-status', handleShopPublishStatus);
router.post('/user/reels/:id/toggle-publish', handleShopPublishStatus);
router.post('/reels/:id/toggle-publish', handleShopPublishStatus);

// Shop interaction settings toggle (comments_disabled, likes_disabled, shares_disabled)
const handleToggleReelSettings = async (req, res) => {
  try {
    const rawId = (req.params.id || '').toString().trim();
    const body = req.body || {};
    let reel = null;

    if (rawId && /^\d+$/.test(rawId)) {
      reel = await Reel.findByPk(rawId).catch(() => null);
    }
    if (!reel && body.serverId && /^\d+$/.test(String(body.serverId).trim())) {
      reel = await Reel.findByPk(String(body.serverId).trim()).catch(() => null);
    }
    if (!reel && (body.videoUrl || body.imageUrl)) {
      const orConds = [];
      if (body.videoUrl && String(body.videoUrl).startsWith('http')) {
        orConds.push({ videoUrl: String(body.videoUrl).trim() });
      }
      if (body.imageUrl && String(body.imageUrl).startsWith('http')) {
        orConds.push({ imageUrl: String(body.imageUrl).trim() });
      }
      if (orConds.length > 0) {
        reel = await Reel.findOne({
          where: { [Op.or]: orConds },
          order: [['id', 'DESC']]
        }).catch(() => null);
      }
    }

    if (!reel) {
      return res.status(404).json({ error: 'Reel not found' });
    }

    const toBool = (v) => v === true || v === 'true' || v === 1 || v === '1';

    if (body.comments_disabled !== undefined) {
      reel.comments_disabled = toBool(body.comments_disabled);
    } else if (body.setting === 'comments' && body.value !== undefined) {
      reel.comments_disabled = toBool(body.value);
    }

    if (body.likes_disabled !== undefined) {
      reel.likes_disabled = toBool(body.likes_disabled);
    } else if (body.setting === 'likes' && body.value !== undefined) {
      reel.likes_disabled = toBool(body.value);
    }

    if (body.shares_disabled !== undefined) {
      reel.shares_disabled = toBool(body.shares_disabled);
    } else if (body.setting === 'shares' && body.value !== undefined) {
      reel.shares_disabled = toBool(body.value);
    }

    await reel.save();

    broadcastRealtimeEvent('reel_settings_updated', {
      id: reel.id,
      reelId: reel.id,
      comments_disabled: !!reel.comments_disabled,
      likes_disabled: !!reel.likes_disabled,
      shares_disabled: !!reel.shares_disabled
    });

    return res.json({
      status: 'success',
      success: true,
      reel: {
        id: reel.id,
        comments_disabled: !!reel.comments_disabled,
        likes_disabled: !!reel.likes_disabled,
        shares_disabled: !!reel.shares_disabled
      }
    });
  } catch (err) {
    console.error('Toggle reel settings error:', err);
    return res.status(500).json({ error: 'Internal server error', details: err.message });
  }
};

router.post('/user/reels/:id/toggle-settings', handleToggleReelSettings);
router.post('/reels/:id/toggle-settings', handleToggleReelSettings);
router.put('/user/reels/:id/toggle-settings', handleToggleReelSettings);
router.put('/reels/:id/toggle-settings', handleToggleReelSettings);

// GET /api/auth/shop/:id or /api/user/shop/:id — Dedicated Complete Shop Details for Mobile App
const handleGetShopDetails = async (req, res) => {
  try {
    const param = req.params.id;
    let user = null;
    const { Op } = require('sequelize');

    if (!isNaN(param)) {
      user = await User.findByPk(param);
    }
    if (!user) {
      user = await User.findOne({
        where: sequelize.where(
          sequelize.fn('LOWER', sequelize.fn('TRIM', sequelize.col('username'))),
          param.toString().trim().toLowerCase()
        )
      });
    }
    if (!user) {
      const cleanParam = param.toString().trim().replace(/[@\s]+/g, '').toLowerCase();
      user = await User.findOne({
        where: sequelize.where(
          sequelize.fn('REPLACE', sequelize.fn('LOWER', sequelize.fn('TRIM', sequelize.col('username'))), ' ', ''),
          cleanParam
        )
      });
    }

    if (!user) {
      return res.status(404).json({ error: 'Shop not found' });
    }

    // Followers and Following counts
    const followersCount = await Follower.count({ where: { followingId: user.id } }).catch(() => 0);
    const followingCount = await Follower.count({ where: { followerId: user.id } }).catch(() => 0);

    // Check if the requesting user is following this shop or is the shop owner or admin
    let isFollowing = false;
    let isRequesterOwner = false;
    let isAdmin = false;
    const authHeader = req.headers.authorization;
    if (authHeader) {
      try {
        const token = authHeader.split(' ')[1];
        let decoded;
        try {
          decoded = jwt.verify(token, process.env.JWT_SECRET || 'balt_reels_secret_key_2026');
        } catch (_) {
          decoded = jwt.verify(token, 'balt_reels_secret');
        }
        if (decoded) {
          if (decoded.role === 'admin' || decoded.username === 'admin123') isAdmin = true;
          if (decoded.id && decoded.id === user.id) isRequesterOwner = true;
          if (decoded.id) {
            const followRecord = await Follower.findOne({
              where: { followerId: decoded.id, followingId: user.id }
            });
            isFollowing = !!followRecord;
          }
        }
      } catch (_) {}
    }

    // Completely block public access if shop is suspended or deactivated
    if ((user.status === 'suspended' || user.status === 'deactivated') && !isAdmin && !isRequesterOwner) {
      return res.status(404).json({
        error: 'SHOP_UNAVAILABLE',
        code: user.status === 'suspended' ? 'SHOP_ACCOUNT_SUSPENDED' : 'SHOP_ACCOUNT_DEACTIVATED',
        message: 'This shop is currently unavailable.'
      });
    }

    // Published Posts and Reels counts condition
    const pubCondition = isRequesterOwner ? {} : {
      [Op.and]: [
        { [Op.or]: [{ adminPublished: true }, { adminPublished: 1 }] },
        { [Op.or]: [{ shopPublished: true }, { shopPublished: 1 }] },
        { [Op.or]: [{ isPublished: true }, { isPublished: 1 }] },
        { status: { [Op.ne]: 'removed' } }
      ]
    };

    const postsCount = await Reel.count({
      where: {
        [Op.and]: [
          {
            [Op.or]: [
              { userId: user.id },
              sequelize.where(sequelize.fn('LOWER', sequelize.fn('TRIM', sequelize.col('username'))), user.username.trim().toLowerCase())
            ]
          },
          pubCondition
        ],
        type: 'POST'
      }
    }).catch(() => 0);

    const reelsCount = await Reel.count({
      where: {
        [Op.and]: [
          {
            [Op.or]: [
              { userId: user.id },
              sequelize.where(sequelize.fn('LOWER', sequelize.fn('TRIM', sequelize.col('username'))), user.username.trim().toLowerCase())
            ]
          },
          pubCondition
        ],
        type: 'REEL'
      }
    }).catch(() => 0);

    const shopReelsList = await Reel.findAll({
      where: {
        [Op.and]: [
          {
            [Op.or]: [
              { userId: user.id },
              sequelize.where(sequelize.fn('LOWER', sequelize.fn('TRIM', sequelize.col('username'))), user.username.trim().toLowerCase())
            ]
          },
          pubCondition
        ]
      },
      attributes: ['id', 'type', 'swipes', 'views']
    }).catch(() => []);

    let reelSwipes = 0;
    let postSwipes = 0;
    const itemTypeById = {};
    shopReelsList.forEach(item => {
      const sw = parseInt(item.swipes) || 0;
      const t = (item.type || 'REEL').toUpperCase();
      itemTypeById[item.id] = t;
      if (t === 'POST') {
        postSwipes += sw;
      } else {
        reelSwipes += sw;
      }
    });
    const totalSwipes = reelSwipes + postSwipes;

    let swipedUsers = [];
    if (shopReelsList.length > 0) {
      try {
        const shopReelIds = shopReelsList.map(item => parseInt(item.id, 10) || 0).filter(Boolean);
        const [rows] = await sequelize.query(`
          SELECT rs.reel_id AS reelId, rs.user_key AS userKey, rs.username, rs.user_photo AS userPhoto,
                 rs.swipe_count AS swipeCount, rs.deal_swipe_count AS dealSwipeCount, rs.updated_at AS updatedAt,
                 u.userPhoto AS dbUserPhoto
          FROM reel_swipes rs
          LEFT JOIN reels_users u ON LOWER(TRIM(u.username)) = rs.user_key OR LOWER(TRIM(u.email)) = rs.user_key
          WHERE rs.reel_id IN (${shopReelIds.join(',')})
          ORDER BY rs.updated_at DESC
        `);
        const aggMap = new Map();
        (rows || []).forEach(r => {
          const key = (r.userKey || r.username || 'user').toString().trim().toLowerCase();
          const sw = parseInt(r.swipeCount, 10) || 1;
          const dsw = parseInt(r.dealSwipeCount, 10) || 0;
          const isPost = itemTypeById[r.reelId] === 'POST';
          if (!aggMap.has(key)) {
            aggMap.set(key, {
              username: r.username || key,
              userPhoto: r.dbUserPhoto || r.userPhoto || '',
              reelSwipes: isPost ? 0 : sw,
              postSwipes: isPost ? sw : 0,
              swipeCount: sw,
              dealSwipeCount: dsw,
              updatedAt: r.updatedAt
            });
          } else {
            const existing = aggMap.get(key);
            if (isPost) existing.postSwipes += sw;
            else existing.reelSwipes += sw;
            existing.swipeCount += sw;
            existing.dealSwipeCount += dsw;
            if (!existing.userPhoto && (r.dbUserPhoto || r.userPhoto)) {
              existing.userPhoto = r.dbUserPhoto || r.userPhoto;
            }
          }
        });
        swipedUsers = Array.from(aggMap.values());
      } catch (_) {}
    }

    let resolvedCover = user.coverImage || user.cover || '';
    if (!resolvedCover) {
      const latestReel = await Reel.findOne({
        where: {
          [Op.or]: [
            { userId: user.id },
            sequelize.where(sequelize.fn('LOWER', sequelize.fn('TRIM', sequelize.col('username'))), user.username.trim().toLowerCase())
          ],
          imageUrl: { [Op.ne]: null },
          adminPublished: true,
          shopPublished: true,
          isPublished: true,
          status: { [Op.ne]: 'removed' }
        },
        order: [['created_at', 'DESC']]
      }).catch(() => null);
      if (latestReel && latestReel.imageUrl) {
        resolvedCover = latestReel.imageUrl;
      }
    }

    let ddFollowersCount = 0;
    let ddVisitCount = 0;
    if (user.shopId && (user.isRewardEnabled !== false && user.isRewardEnabled !== 0)) {
      try {
        const postParams = new URLSearchParams({
          agentId: user.shopId.toString().trim(),
          latitude: user.latitude ? user.latitude.toString() : '51.5074',
          long: user.longitude ? user.longitude.toString() : '-0.1278'
        });
        for (const baseUrl of ['https://dealdio.com/ddapp_v3_test/', 'https://dealdio.com/ddapp_v3/']) {
          try {
            const resp = await fetch(baseUrl + 'getAgentDetailsV3', {
              method: 'POST',
              headers: { 'Content-Type': 'application/x-www-form-urlencoded' },
              body: postParams.toString(),
              signal: AbortSignal.timeout(3000)
            });
            if (resp.ok) {
              const ddRes = await resp.json();
              if (ddRes && ddRes.response && ddRes.response.agentDetails && ddRes.response.agentDetails[0]) {
                const rawAgent = ddRes.response.agentDetails[0];
                ddFollowersCount = parseInt(rawAgent.followingCount) || 0;
                ddVisitCount = parseInt(rawAgent.visitCount) || 0;
                break;
              }
            }
          } catch (_) {}
        }
      } catch (_) {}
    }

    const bioParsed = parseAndCleanBio(user.bio, user.category, user.website, user.email);
    res.json({
      id: user.id,
      username: user.username,
      email: bioParsed.email || user.email,
      phoneNumber: user.phoneNumber,
      role: user.role,
      bio: bioParsed.cleanBio,
      category: bioParsed.category || user.category,
      website: bioParsed.website || user.website,
      userPhoto: user.userPhoto,
      coverImage: resolvedCover,
      cover: resolvedCover,
      address: user.address,
      location: user.location,
      latitude: user.latitude,
      longitude: user.longitude,
      openingHours: user.openingHours || 'Mon - Sun: 10:00 AM - 11:00 PM',
      status: user.status || 'active',
      isVerified: !!user.isVerified,
      shopId: user.shopId || null,
      isRewardEnabled: user.isRewardEnabled !== false && user.isRewardEnabled !== 0,
      createdAt: user.created_at,
      followersCount,
      followingCount,
      ddFollowersCount,
      ddVisitCount,
      postsCount,
      reelsCount,
      reelSwipes,
      postSwipes,
      totalSwipes,
      swipedUsers,
      isFollowing
    });
  } catch (err) {
    console.error('Get shop details error:', err);
    res.status(500).json({ error: 'Failed to fetch shop details', details: err.message });
  }
};

// Dedicated Shop Rewards & Deals endpoint (MyDD Point + Reel Store Offers)
const handleGetShopRewards = async (req, res) => {
  try {
    const param = req.params.id;
    let user = null;
    const { Op } = require('sequelize');

    if (/^\d+$/.test(param)) {
      user = await User.findByPk(param);
    }
    if (!user) {
      user = await User.findOne({
        where: {
          [Op.or]: [
            { username: param },
            sequelize.where(sequelize.fn('LOWER', sequelize.fn('TRIM', sequelize.col('username'))), param.trim().toLowerCase())
          ]
        }
      });
    }

    if (!user) {
      return res.status(404).json({ error: 'Shop not found' });
    }

    const shopId = user.shopId ? user.shopId.toString().trim() : null;
    const isRewardEnabled = user.isRewardEnabled !== false && user.isRewardEnabled !== 0;

    if (!shopId || !isRewardEnabled) {
      return res.json({
        hasShopId: false,
        shopId: null,
        isRewardEnabled,
        agentDetails: null,
        deals: [],
        banners: [],
        giftCards: []
      });
    }

    let agentDetails = null;
    let deals = [];
    let banners = [];
    let giftCards = [];

    // 1. Fetch MyDD Point agent details & deals
    try {
      const postParams = new URLSearchParams({
        agentId: shopId,
        latitude: user.latitude ? user.latitude.toString() : '51.5074',
        long: user.longitude ? user.longitude.toString() : '-0.1278'
      });

      let ddRes = null;
      for (const baseUrl of ['https://dealdio.com/ddapp_v3_test/', 'https://dealdio.com/ddapp_v3/']) {
        try {
          const resp = await fetch(baseUrl + 'getAgentDetailsV3', {
            method: 'POST',
            headers: { 'Content-Type': 'application/x-www-form-urlencoded' },
            body: postParams.toString(),
            signal: AbortSignal.timeout(4000)
          });
          if (resp.ok) {
            ddRes = await resp.json();
            if (ddRes && ddRes.response && ddRes.response.agentDetails && ddRes.response.agentDetails[0]) {
              break;
            }
          }
        } catch (_) {}
      }

      if (ddRes && ddRes.response && ddRes.response.agentDetails && ddRes.response.agentDetails[0]) {
        const rawAgent = ddRes.response.agentDetails[0];
        agentDetails = {
          agentId: rawAgent.agentId,
          agentCompanyName: rawAgent.agentCompanyName,
          agentAddress: rawAgent.agentAddress,
          agentLocation: rawAgent.agentLocation,
          agentRating: rawAgent.agentRating,
          agentEmail: rawAgent.agentEmail || rawAgent.agentContactEmailId,
          agentMobile: rawAgent.agentMobile || rawAgent.agentContactNumber,
          timingList: rawAgent.timingList || [],
          ddPointsEnabled: rawAgent.ddPointsEnabled !== '0',
          followingCount: parseInt(rawAgent.followingCount) || 0,
          followingStatus: parseInt(rawAgent.followingStatus) || 0,
          visitCount: parseInt(rawAgent.visitCount) || 0
        };
        if (Array.isArray(rawAgent.dealsList)) {
          rawAgent.dealsList.forEach(d => deals.push({
            dealId: (d.dealId || d.productId || '').toString(),
            dealName: (d.dealName || d.productName || 'Special Offer').toUpperCase(),
            dealImage: d.dealImage || d.productImage || '',
            dealDescription: d.dealDescription || d.offerType || '',
            productPrice: (d.productPrice || d.dealPrice || '').toString(),
            productFinalPrice: (d.productFinalPrice || d.dealFinalPrice || d.productPrice || '').toString(),
            productDiscountPercentage: (d.productDiscountPercentage || '').toString().replace('%', '').trim(),
            productCurrency: d.productCurrency || '£',
            dealExpiredDate: d.dealExpiredDate || '',
            source: 'mydd_points_agent'
          }));
        }
        if (Array.isArray(rawAgent.bannerList)) {
          banners = rawAgent.bannerList;
        }
        if (Array.isArray(rawAgent.giftCardList)) {
          giftCards = rawAgent.giftCardList;
        }
      }
    } catch (e) {
      console.warn('Failed to query MyDD API for shopId ' + shopId + ':', e.message);
    }

    // 2. Fetch live deals directly from MyDD Points API (getCategoryDealsList)
    try {
      for (const base of ['https://dealdio.com/ddapp_v3_test/', 'https://dealdio.com/ddapp_v3/']) {
        const catParams = new URLSearchParams({
          catId: '0',
          categoryId: '0',
          latitude: user.latitude ? user.latitude.toString() : '51.5074',
          long: user.longitude ? user.longitude.toString() : '-0.1278',
          offset: '0',
          count: '30',
          type: '1'
        });
        const catRes = await fetch(base + 'getCategoryDealsList', {
          method: 'POST',
          headers: { 'Content-Type': 'application/x-www-form-urlencoded' },
          body: catParams.toString(),
          signal: AbortSignal.timeout(4000)
        });
        if (catRes.ok) {
          const catJson = await catRes.json();
          const list = catJson?.response?.dealsList || [];
          const agentDeals = list.filter(d => d.productAgentId && d.productAgentId.toString() === shopId.toString());
          const candidates = agentDeals.length > 0 ? agentDeals : (deals.length === 0 ? list : []);

          candidates.forEach(d => {
            const rawImg = d.productImage || d.dealImage || '';
            const validImg = (rawImg && !rawImg.includes('empty_deal'))
              ? rawImg
              : (d.productAgentImage || 'https://res.cloudinary.com/ddpoints/f_auto,q_auto,w_800/agent/banner/1669644441922.jpg');

            deals.push({
              dealId: 'dd_' + (d.productId || d.dealId),
              dealName: (d.productName || d.dealName || 'Special Offer').toUpperCase(),
              dealImage: validImg,
              dealDescription: d.offerType ? (d.offerType + ' - MyDD Points Deal') : (d.productName || ''),
              productPrice: (d.productPrice || '').toString(),
              productFinalPrice: (d.productFinalPrice || d.productPrice || '').toString(),
              productDiscountPercentage: (d.productDiscountPercentage || '').toString().replace('%', '').trim(),
              productCurrency: d.productCurrency || '£',
              dealExpiredDate: d.dealExpiredDate || 'Nov 30, 2026',
              agentId: d.productAgentId,
              agentName: d.productAgentName,
              source: 'mydd_points_api'
            });
          });
          if (deals.length > 0) break;
        }
      }
    } catch (e) {
      console.warn('Failed querying MyDD category deals:', e.message);
    }

    // 3. For shop 18576 (Makkal Kadai), prepend store catalog deals
    if (shopId === '18576' || (user.username && user.username.toLowerCase().includes('makkal'))) {
      deals.unshift(...MAKKAL_CATALOG_DEALS);
    }

    return res.json({
      hasShopId: true,
      shopId,
      isRewardEnabled,
      agentDetails,
      ddFollowersCount: agentDetails ? (agentDetails.followingCount || 0) : 0,
      ddVisitCount: agentDetails ? (agentDetails.visitCount || 0) : 0,
      deals,
      banners,
      giftCards
    });
  } catch (err) {
    console.error('Get shop rewards error:', err);
    res.status(500).json({ error: 'Failed to fetch shop rewards', details: err.message });
  }
};

const MAKKAL_CATALOG_DEALS = [
  {
    dealId: 'makkal_deal_munchee', productId: '677050', dealName: 'MUNCHEE SUPER CREAM CRACKER 190G',
    dealImage: 'https://m.media-amazon.com/images/I/71RNJ4NIXGL.jpg', dealDescription: 'Munchee Super Cream Cracker 190g',
    productPrice: '200', productDiscountPercentage: '30', productFinalPrice: '140', productCurrency: 'Rs',
    dealExpiredDate: '277 days left', dealAvailability: '27.10.2026 - 31.07.2027',
    agentName: 'SPAR Supermarket - Thalawathugoda', agentDistance: '685.14km', source: 'mydd_points_catalog'
  },
  {
    dealId: 'makkal_deal_1', productId: '677051', dealName: 'STEUARTS ORIGINAL BOPF TEA 400G',
    dealImage: 'https://res.cloudinary.com/ddpoints/f_auto,q_auto,w_800/agent/banner/1669644441922.jpg',
    dealDescription: 'Finest Ceylon BOPF Black Tea from Steuarts. Pure Ceylon richness in every cup.',
    productPrice: '650', productDiscountPercentage: '29', productFinalPrice: '460', productCurrency: 'Rs',
    dealExpiredDate: '277 days left', dealAvailability: '27.10.2026 - 31.07.2027',
    agentName: 'SPAR Supermarket - Thalawathugoda', agentDistance: '685.14km', source: 'mydd_points_catalog'
  },
  {
    dealId: 'makkal_deal_2', productId: '677052', dealName: 'MAGGI COCONUT MILK POWDER 300G',
    dealImage: 'https://res.cloudinary.com/ddpoints/f_auto,q_auto,w_800/agent/banner/1669644546349.jpg',
    dealDescription: 'Authentic Sri Lankan Coconut Milk Powder for curries, desserts and cooking.',
    productPrice: '750', productDiscountPercentage: '15', productFinalPrice: '640', productCurrency: 'Rs',
    dealExpiredDate: '277 days left', dealAvailability: '27.10.2026 - 31.07.2027',
    agentName: 'SPAR Supermarket - Thalawathugoda', agentDistance: '685.14km', source: 'mydd_points_catalog'
  },
  {
    dealId: 'makkal_deal_3', productId: '677053', dealName: 'CEYLON SPICES & CURRY POWDER COMBO',
    dealImage: 'https://res.cloudinary.com/ddpoints/f_auto,q_auto,w_800/agent/banner/1669644615949.jpg',
    dealDescription: 'Roasted curry powder and selected spices combo for aromatic traditional curry.',
    productPrice: '1600', productDiscountPercentage: '31', productFinalPrice: '1100', productCurrency: 'Rs',
    dealExpiredDate: '277 days left', dealAvailability: '27.10.2026 - 31.07.2027',
    agentName: 'SPAR Supermarket - Thalawathugoda', agentDistance: '685.14km', source: 'mydd_points_catalog'
  }
];

router.get('/auth/shop/:id', handleGetShopDetails);
router.get('/user/shop/:id', handleGetShopDetails);
router.get('/shop/:id', handleGetShopDetails);
const handleGetDealDetails = async (req, res) => {
  try {
    const { productId, dealId, agentId, shopId } = req.query;
    const catalogDeals = MAKKAL_CATALOG_DEALS;

    let found = catalogDeals.find(d => 
      (dealId && d.dealId === dealId) || 
      (productId && d.productId === productId)
    );

    let related = catalogDeals.filter(d => !found || d.dealId !== found.dealId);

    // If not found in catalog, fetch from MyDD Points category deals
    if (!found) {
      try {
        for (const base of ['https://dealdio.com/ddapp_v3_test/', 'https://dealdio.com/ddapp_v3/']) {
          const catParams = new URLSearchParams({
            catId: '0', categoryId: '0', latitude: '51.5074', long: '-0.1278', offset: '0', count: '30', type: '1'
          });
          const catRes = await fetch(base + 'getCategoryDealsList', {
            method: 'POST',
            headers: { 'Content-Type': 'application/x-www-form-urlencoded' },
            body: catParams.toString(),
            signal: AbortSignal.timeout(3000)
          });
          if (catRes.ok) {
            const catJson = await catRes.json();
            const list = catJson?.response?.dealsList || [];
            const cleanId = (productId || dealId || '').toString().replace(/^dd_/, '');
            const match = list.find(d => d.productId && d.productId.toString() === cleanId);
            if (match) {
              found = {
                dealId: 'dd_' + match.productId,
                productId: match.productId.toString(),
                dealName: (match.productName || 'Special Offer').toUpperCase(),
                dealImage: match.productImage || match.productAgentImage || '',
                dealDescription: match.offerType ? (match.offerType + ' - MyDD Points Deal') : match.productName,
                productPrice: (match.productPrice || '').toString(),
                productFinalPrice: (match.productFinalPrice || match.productPrice || '').toString(),
                productDiscountPercentage: (match.productDiscountPercentage || '').toString().replace('%', '').trim(),
                productCurrency: match.productCurrency || '£',
                dealExpiredDate: match.dealExpiredDate || 'Nov 30, 2026',
                dealAvailability: '27.10.2026 - 31.07.2027',
                agentName: match.productAgentName || 'Partner Merchant',
                agentDistance: match.productDistance || '0.5km',
                source: 'mydd_points_api'
              };
              related = list.filter(d => d.productId !== match.productId).slice(0, 10).map(d => ({
                dealId: 'dd_' + d.productId,
                productId: d.productId.toString(),
                dealName: (d.productName || 'Special Offer').toUpperCase(),
                dealImage: d.productImage || d.productAgentImage || '',
                productPrice: (d.productPrice || '').toString(),
                productFinalPrice: (d.productFinalPrice || d.productPrice || '').toString(),
                productDiscountPercentage: (d.productDiscountPercentage || '').toString().replace('%', '').trim(),
                productCurrency: d.productCurrency || '£',
                dealExpiredDate: d.dealExpiredDate || 'Nov 30, 2026',
                agentName: d.productAgentName,
                agentDistance: d.productDistance
              }));
              break;
            }
          }
        }
      } catch (_) {}
    }

    if (!found) {
      found = catalogDeals[0];
    }

    return res.json({
      success: true,
      productDetails: found,
      relatedProducts: related
    });
  } catch (e) {
    res.status(500).json({ error: e.message });
  }
};

router.get('/auth/shop/:id/rewards', handleGetShopRewards);
router.get('/user/shop/:id/rewards', handleGetShopRewards);
router.get('/shop/:id/rewards', handleGetShopRewards);
router.get('/auth/deal-details', handleGetDealDetails);
router.get('/user/deal-details', handleGetDealDetails);
router.get('/deal-details', handleGetDealDetails);


require('./reelChatNotificationRoutes')(router);

module.exports = router;
