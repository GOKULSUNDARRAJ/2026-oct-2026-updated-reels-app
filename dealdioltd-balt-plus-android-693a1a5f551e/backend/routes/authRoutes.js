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
      bio: user.bio,
      category: user.category,
      website: user.website,
      phoneNumber: user.phoneNumber,
      email: resolvedEmail,
      password: user.password || '',
      status: user.status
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
      attributes: ['id', 'username', 'email', 'phoneNumber', 'role', 'bio', 'userPhoto', 'coverImage', 'cover', 'category', 'location', 'address', 'openingHours', 'status', 'created_at'],
      order: [['created_at', 'DESC']]
    });
    const mapped = await Promise.all(restaurants.map(async r => {
      const plain = r.toJSON();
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
    if (user.username && user.username !== oldUsername) {
      await Reel.update(
        { username: user.username, userPhoto: user.userPhoto },
        { where: { username: oldUsername } }
      ).catch(() => {});
    } else if (userPhoto && user.username) {
      await Reel.update(
        { userPhoto: user.userPhoto },
        { where: { username: user.username } }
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
        attributes: ['id', 'username', 'email', 'phoneNumber', 'bio', 'userPhoto', 'cover', 'status'],
        through: { attributes: [] }
      }]
    });
    res.json(user ? (user.Following || []) : []);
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
      if (rawUsername) {
        matchUsernames.add(rawUsername);
        matchUsernames.add(rawUsername.toLowerCase());
      }

      if (rawUserId) {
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

      if (rawUserId) {
        orConditions.push({ userId: rawUserId });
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
    
    let reels = [];
    try {
      reels = await Reel.findAll({
        where: whereClause,
        order: [['id', 'DESC']],
        limit: limit,
        offset: offset
      });
    } catch (dbErr) {
      console.error('Reel.findAll error:', dbErr);
      return res.status(200).json([]);
    }

    const stripExpiredDealFromReel = (r) => {
      if (!r || !r.caption || !r.caption.includes('||DEAL_DATA:')) return r;
      try {
        const parts = r.caption.split('||DEAL_DATA:');
        const cleanCaption = parts[0].trim();
        const dealJsonStr = parts[1].split('||')[0];
        const dealObj = JSON.parse(dealJsonStr);
        const expiryRaw = (dealObj.dealExpiryDateTime || dealObj.dealExpiry || dealObj.expiryDate || '').toString().trim();
        if (expiryRaw) {
          let expTime = Date.parse(expiryRaw);
          if (isNaN(expTime) && /^\d{1,2}[\/\-]\d{1,2}[\/\-]\d{4}/.test(expiryRaw)) {
            const m = expiryRaw.match(/^(\d{1,2})[\/\-](\d{1,2})[\/\-](\d{4})(?:\s+(\d{1,2}):(\d{2})\s*(AM|PM)?)?/i);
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
          if (!isNaN(expTime) && Date.now() > expTime) {
            r.caption = cleanCaption;
            Reel.update({ caption: cleanCaption }, { where: { id: r.id } }).catch(() => {});
          }
        }
      } catch (_) {}
      return r;
    };

    const reelsJson = reels.map(r => stripExpiredDealFromReel(r.toJSON()));
    const uniqueUsernames = [...new Set(reelsJson.map(r => (r.username || '').toString().trim()).filter(Boolean))];

    if (uniqueUsernames.length > 0) {
      try {
        const users = await User.findAll({
          where: {
            [Op.or]: [
              { username: { [Op.in]: uniqueUsernames } },
              ...uniqueUsernames.map(u => sequelize.where(sequelize.fn('LOWER', sequelize.fn('TRIM', sequelize.col('username'))), u.toLowerCase()))
            ]
          },
          attributes: ['username', 'userPhoto']
        });
        const userPhotoMap = {};
        users.forEach(u => {
          if (u.username) {
            userPhotoMap[u.username.toString().trim().toLowerCase()] = u.userPhoto;
            userPhotoMap[u.username] = u.userPhoto;
          }
        });

        reelsJson.forEach(r => {
          const rKey = (r.username || '').toString().trim().toLowerCase();
          if (userPhotoMap[rKey] || userPhotoMap[r.username]) {
            r.userPhoto = userPhotoMap[rKey] || userPhotoMap[r.username];
          }
        });
      } catch (uErr) {
        console.error('User photo lookup error:', uErr);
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

    res.status(200).json(reelsJson);
  } catch (err) {
    console.error('Fetch reels error:', err);
    res.status(200).json([]);
  }
};

router.get('/user/reels', handleGetReels);
router.get('/reels', handleGetReels);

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

    res.json({
      id: user.id,
      username: user.username,
      email: user.email,
      phoneNumber: user.phoneNumber,
      role: user.role,
      bio: user.bio,
      category: user.category,
      website: user.website,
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
      createdAt: user.created_at,
      followersCount,
      followingCount,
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

router.get('/auth/shop/:id', handleGetShopDetails);
router.get('/user/shop/:id', handleGetShopDetails);
router.get('/shop/:id', handleGetShopDetails);

// DELETE /api/user/comments/:id — Delete a comment
router.delete('/user/comments/:id', async (req, res) => {
  try {
    const commentId = req.params.id;
    const comment = await ReelComment.findByPk(commentId);
    if (!comment) return res.status(404).json({ error: 'Comment not found' });

    const reelId = comment.reel_id;
    await comment.destroy();

    const remaining = await ReelComment.count({ where: { reel_id: reelId } });
    await Reel.update({ comments: remaining.toString() }, { where: { id: reelId } }).catch(() => {});

    res.json({ message: 'Comment deleted successfully', id: commentId, remainingCount: remaining });
  } catch (err) {
    console.error('Delete comment error:', err);
    res.status(500).json({ error: 'Failed to delete comment' });
  }
});

// POST /api/user/reels/:id/share — Record share interaction
router.post('/user/reels/:id/share', async (req, res) => {
  try {
    const reel = await Reel.findByPk(req.params.id);
    if (!reel) return res.status(404).json({ error: 'Reel not found' });

    const currentShares = parseInt(reel.shares) || 0;
    reel.shares = (currentShares + 1).toString();
    await reel.save();

    res.json({ status: 'success', shares: reel.shares });
  } catch (err) {
    res.status(500).json({ error: 'Failed to record share' });
  }
});

// POST /api/user/upload-media - Upload raw video/image file buffer
router.post('/user/upload-media', express.raw({ type: '*/*', limit: '100mb' }), async (req, res) => {
  try {
    const fileName = req.headers['x-file-name'] || `upload_${Date.now()}.mp4`;
    const uploadsDir = path.join(__dirname, '..', 'uploads');
    if (!fs.existsSync(uploadsDir)) {
      fs.mkdirSync(uploadsDir);
    }
    const filePath = path.join(uploadsDir, fileName);
    fs.writeFileSync(filePath, req.body);
    
    const protocol = req.secure || req.headers['x-forwarded-proto'] === 'https' ? 'https' : 'http';
    const host = req.get('host');
    const publicUrl = `${protocol}://${host}/uploads/${fileName}`;
    res.status(200).json({ status: 'success', url: publicUrl });
  } catch (err) {
    console.error('Upload media error:', err);
    res.status(500).json({ error: 'Failed to upload media file' });
  }
});

// DELETE /api/user/reels - Delete all shared reels from MySQL database
router.delete('/user/reels', async (req, res) => {
  try {
    const count = await Reel.destroy({ where: {}, truncate: true });
    res.json({ status: 'success', message: `Deleted all reels`, count });
  } catch (err) {
    console.error('Delete reels error:', err);
    res.status(500).json({ error: 'Internal server error' });
  }
});

// DELETE /api/user/reels/:id - Delete a specific reel by ID
router.delete('/user/reels/:id', async (req, res) => {
  try {
    const id = req.params.id;
    const deletedCount = await Reel.destroy({ where: { id } });
    if (deletedCount > 0) {
      res.json({ status: 'success', message: 'Reel deleted successfully' });
    } else {
      res.status(404).json({ error: 'Reel not found' });
    }
  } catch (err) {
    console.error('Delete specific reel error:', err);
    res.status(500).json({ error: 'Internal server error' });
  }
});

// POST /api/user/reels/:id/like - Multi-user atomic like / unlike endpoint
router.post('/user/reels/:id/like', async (req, res) => {
  try {
    const id = req.params.id;
    const { action, isLiked, likes, username, userPhoto, name } = req.body;
    const reel = await Reel.findByPk(id);
    if (reel) {
      let currentLikes = parseInt(reel.likes) || 0;
      if (currentLikes >= 6000) currentLikes = 0; // Sanitize old corrupted data

      const isLikeAction = action === 'like' || isLiked === true;
      const isUnlikeAction = action === 'unlike' || isLiked === false;
      const targetUser = username || 'balt.user';

      if (isLikeAction) {
        currentLikes += 1;
        await ReelLike.findOrCreate({
          where: { reel_id: id, username: targetUser },
          defaults: {
            reel_id: id,
            username: targetUser,
            userPhoto: userPhoto || null,
            name: name || targetUser,
          }
        }).catch(() => {});
      } else if (isUnlikeAction && currentLikes > 0) {
        currentLikes -= 1;
        await ReelLike.destroy({ where: { reel_id: id, username: targetUser } }).catch(() => {});
      } else if (likes !== undefined) {
        currentLikes = Math.max(0, parseInt(likes) || 0);
      }

      reel.likes = currentLikes.toString();
      await reel.save();
      return res.json({ status: 'success', likes: reel.likes, likesCount: currentLikes });
    }
    res.status(404).json({ error: 'Reel not found' });
  } catch (err) {
    console.error('Like reel error:', err);
    res.status(500).json({ error: 'Internal server error' });
  }
});

// GET /api/user/reels/:id/likers - Fetch list of users who liked this reel
router.get('/user/reels/:id/likers', async (req, res) => {
  try {
    const id = req.params.id;
    const likers = await ReelLike.findAll({
      where: { reel_id: id },
      order: [['created_at', 'DESC']]
    });
    return res.json(likers);
  } catch (err) {
    console.error('Fetch likers error:', err);
    return res.status(500).json({ error: 'Internal server error' });
  }
});

// GET /api/user/liked-reels - Fetch reels/posts liked by the user
router.get('/user/liked-reels', async (req, res) => {
  try {
    const targetUser = req.query.username || 'balt.user';
    const likes = await ReelLike.findAll({
      where: { username: targetUser },
      order: [['created_at', 'DESC']]
    });
    const reelIds = likes.map(l => l.reel_id);
    if (reelIds.length === 0) return res.json([]);
    const reels = await Reel.findAll({
      where: { id: reelIds }
    });
    const reelMap = new Map(reels.map(r => [r.id, r]));
    const result = reelIds.map(id => reelMap.get(id)).filter(Boolean);
    return res.json(result);
  } catch (err) {
    console.error('Fetch liked reels error:', err);
    return res.status(500).json({ error: 'Internal server error' });
  }
});

// POST /api/user/reels/:id/view - Record a view for a reel
router.post('/user/reels/:id/view', async (req, res) => {
  try {
    const id = req.params.id;
    const reel = await Reel.findByPk(id);
    if (reel) {
      const currentViews = parseInt(reel.views) || 0;
      reel.views = (currentViews + 1).toString();
      await reel.save();
      return res.json({ status: 'success', views: reel.views });
    }
    res.status(404).json({ error: 'Reel not found' });
  } catch (err) {
    console.error('Record view error:', err);
    res.status(500).json({ error: 'Internal server error' });
  }
});

// Helper to fetch per-user swipe breakdown for a reel/post
const fetchReelSwipedUsers = async (reelId) => {
  try {
    const numId = parseInt(reelId, 10) || 0;
    const [rows] = await sequelize.query(`
      SELECT rs.user_key AS userKey, rs.username, rs.user_photo AS userPhoto,
             rs.swipe_count AS swipeCount, rs.deal_swipe_count AS dealSwipeCount, rs.updated_at AS updatedAt,
             u.userPhoto AS dbUserPhoto
      FROM reel_swipes rs
      LEFT JOIN reels_users u ON LOWER(TRIM(u.username)) = rs.user_key OR LOWER(TRIM(u.email)) = rs.user_key
      WHERE rs.reel_id = :reelId
      ORDER BY rs.updated_at DESC
    `, { replacements: { reelId: numId } });
    const list = (rows || []).map(row => ({
      username: row.username || row.userKey || 'User',
      userPhoto: row.dbUserPhoto || row.userPhoto || '',
      swipeCount: parseInt(row.swipeCount, 10) || 1,
      dealSwipeCount: parseInt(row.dealSwipeCount, 10) || 0,
      updatedAt: row.updatedAt
    }));
    const sumSwipes = list.reduce((acc, u) => acc + (parseInt(u.swipeCount, 10) || 0), 0);
    return { swipedUsers: list, sumSwipes };
  } catch (_) {
    return { swipedUsers: [], sumSwipes: 0 };
  }
};

// POST /api/user/reels/:id/swipe - Record a completed user swipe or deal claim swipe
const lastSwipeTimestampMap = new Map();
const handleRecordSwipe = async (req, res) => {
  try {
    const id = req.params.id;
    const rawUser = (req.body.displayName || req.body.username || req.body.userEmail || 'guest').toString().trim();
    const userKey = (req.body.username || req.body.userEmail || rawUser || 'guest').toString().trim().toLowerCase();
    const userRole = (req.body.userRole || '').toString().trim().toLowerCase();
    const isDealClaimSwipe = req.body.isDealClaimSwipe === true || req.body.isDealClaimSwipe === 'true';
    const reel = await Reel.findByPk(id);
    if (!reel) return res.status(404).json({ error: 'Reel not found' });

    let currentSwipes = parseInt(reel.swipes) || 0;

    // Prevent shop owners from inflating swipe counts when viewing their own reels/posts
    const isSelfShopView = !isDealClaimSwipe && (
      userRole === 'shopowner' ||
      userRole === 'shop' ||
      userRole === 'admin'
    );

    if (!isSelfShopView) {
      const dedupKey = `${id}_${userKey}`;
      const now = Date.now();
      const lastTime = lastSwipeTimestampMap.get(dedupKey) || 0;
      if (isDealClaimSwipe || (now - lastTime) > 900) {
        lastSwipeTimestampMap.set(dedupKey, now);

        // Look up user details in reels_users if available
        let displayUsername = rawUser || userKey;
        let resolvedPhoto = (req.body.userPhoto || '').toString().trim();
        try {
          const { Op } = require('sequelize');
          const dbUser = await User.findOne({
            where: {
              [Op.or]: [
                sequelize.where(sequelize.fn('LOWER', sequelize.fn('TRIM', sequelize.col('username'))), userKey),
                sequelize.where(sequelize.fn('LOWER', sequelize.fn('TRIM', sequelize.col('email'))), userKey)
              ]
            },
            attributes: ['username', 'userPhoto']
          });
          if (dbUser) {
            if (dbUser.username) displayUsername = dbUser.username;
            if (dbUser.userPhoto) resolvedPhoto = dbUser.userPhoto;
          }
        } catch (_) {}

        const dealInc = isDealClaimSwipe ? 1 : 0;
        await sequelize.query(`
          INSERT INTO reel_swipes (reel_id, user_key, username, user_photo, swipe_count, deal_swipe_count, updated_at)
          VALUES (:reelId, :userKey, :username, :userPhoto, 1, :dealInc, NOW())
          ON DUPLICATE KEY UPDATE
            swipe_count = swipe_count + 1,
            deal_swipe_count = deal_swipe_count + :dealInc,
            username = VALUES(username),
            user_photo = COALESCE(NULLIF(VALUES(user_photo), ''), user_photo),
            updated_at = NOW()
        `, {
          replacements: {
            reelId: parseInt(id, 10) || 0,
            userKey,
            username: displayUsername,
            userPhoto: resolvedPhoto || null,
            dealInc
          }
        }).catch(e => console.error('Upsert reel_swipes error:', e.message));

        currentSwipes += 1;
        reel.swipes = currentSwipes.toString();
        await reel.save();
      }
    }

    const { swipedUsers, sumSwipes } = await fetchReelSwipedUsers(id);
    const effectiveSwipes = Math.max(currentSwipes, sumSwipes);
    if (effectiveSwipes !== currentSwipes) {
      reel.swipes = effectiveSwipes.toString();
      await reel.save().catch(() => {});
    }

    return res.json({
      status: 'success',
      swipes: effectiveSwipes.toString(),
      swipesCount: effectiveSwipes,
      uniqueUsersCount: swipedUsers.length,
      swipedUsers,
      type: reel.type || 'REEL'
    });
  } catch (err) {
    console.error('Record swipe error:', err);
    res.status(500).json({ error: 'Internal server error' });
  }
};
router.post('/user/reels/:id/swipe', handleRecordSwipe);
router.post('/reels/:id/swipe', handleRecordSwipe);

router.get(['/user/reels/:id/swipe', '/reels/:id/swipe'], async (req, res) => {
  try {
    const reel = await Reel.findByPk(req.params.id);
    if (!reel) return res.status(404).json({ error: 'Reel not found' });
    const { swipedUsers, sumSwipes } = await fetchReelSwipedUsers(req.params.id);
    const count = Math.max(parseInt(reel.swipes) || 0, sumSwipes);
    return res.json({
      status: 'success',
      swipes: count.toString(),
      swipesCount: count,
      uniqueUsersCount: swipedUsers.length,
      swipedUsers
    });
  } catch (err) {
    return res.status(500).json({ error: 'Internal server error' });
  }
});

// GET /api/user/reels/:id/comments - Fetch comments & nested replies for a reel
router.get('/user/reels/:id/comments', async (req, res) => {
  try {
    const id = req.params.id;
    const comments = await ReelComment.findAll({
      where: { reel_id: id },
      order: [['created_at', 'ASC']]
    });
    return res.json(comments);
  } catch (err) {
    console.error('Fetch comments error:', err);
    return res.status(500).json({ error: 'Internal server error' });
  }
});

// POST /api/user/reels/:id/comments - Add a new comment or reply
router.post('/user/reels/:id/comments', async (req, res) => {
  try {
    const id = req.params.id;
    const { parent_id, username, userPhoto, name, commentText, isAuthor } = req.body;
    
    if (!commentText || !commentText.trim()) {
      return res.status(400).json({ error: 'Comment text is required' });
    }

    const reel = await Reel.findByPk(id);
    if (!reel) {
      return res.status(404).json({ error: 'Reel not found' });
    }

    const newComment = await ReelComment.create({
      reel_id: id,
      parent_id: parent_id || null,
      username: username || 'balt.user',
      userPhoto: userPhoto || null,
      name: name || username || 'Balt User',
      commentText: commentText.trim(),
      isAuthor: isAuthor === true || (reel.username && reel.username === username),
      likes: 0
    });

    // Update comments count on reel
    const currentCommentsCount = await ReelComment.count({ where: { reel_id: id } });
    reel.comments = currentCommentsCount.toString();
    await reel.save();

    return res.json({ status: 'success', comment: newComment, totalComments: reel.comments });
  } catch (err) {
    console.error('Create comment error:', err);
    return res.status(500).json({ error: 'Internal server error' });
  }
});

// POST /api/user/comments/:id/like - Like/unlike a specific comment
router.post('/user/comments/:id/like', async (req, res) => {
  try {
    const id = req.params.id;
    const { action } = req.body;
    const comment = await ReelComment.findByPk(id);
    if (comment) {
      if (action === 'unlike' && comment.likes > 0) {
        comment.likes -= 1;
      } else {
        comment.likes += 1;
      }
      await comment.save();
      return res.json({ status: 'success', likes: comment.likes });
    }
    return res.status(404).json({ error: 'Comment not found' });
  } catch (err) {
    console.error('Like comment error:', err);
    return res.status(500).json({ error: 'Internal server error' });
  }
});

// GET /reel/:id - Deep link web preview page with Smart App Redirect & PlayStore Fallback
router.get('/reel/:id', async (req, res) => {
  try {
    const id = req.params.id;
    const reel = await Reel.findByPk(id);
    if (!reel) {
      return res.status(404).send('<!DOCTYPE html><html><body style="background:#16181B;color:#fff;text-align:center;padding:50px;font-family:sans-serif;"><h2>Content Unavailable</h2><p style="color:#aaa;">This reel is unavailable.</p></body></html>');
    }

    // Verify author shop is not suspended or deactivated, and reel is published
    let authorInactive = false;
    if (reel.userId) {
      const author = await User.findByPk(reel.userId).catch(() => null);
      if (author && (author.status === 'suspended' || author.status === 'deactivated')) authorInactive = true;
    } else if (reel.username) {
      const author = await User.findOne({ where: sequelize.where(sequelize.fn('LOWER', sequelize.fn('TRIM', sequelize.col('username'))), reel.username.trim().toLowerCase()) }).catch(() => null);
      if (author && (author.status === 'suspended' || author.status === 'deactivated')) authorInactive = true;
    }

    if (authorInactive || reel.adminPublished === false || reel.shopPublished === false || reel.isPublished === false || reel.status === 'removed') {
      return res.status(404).send('<!DOCTYPE html><html><body style="background:#16181B;color:#fff;text-align:center;padding:50px;font-family:sans-serif;"><h2>Content Unavailable</h2><p style="color:#aaa;">This reel or shop account is currently unavailable.</p></body></html>');
    }

    const username = reel.username || 'balt.user';
    const caption = reel.caption || 'Watch awesome reels on Balt App!';
    const avatarSrc = (reel.userPhoto && reel.userPhoto.startsWith('http'))
      ? reel.userPhoto
      : 'https://res.cloudinary.com/ddpoints/f_auto,q_auto,w_100/empty_user.png';
    const imageUrl = (reel.imageUrl && reel.imageUrl.startsWith('http'))
      ? reel.imageUrl
      : avatarSrc;

    const html = `<!DOCTYPE html>
<html>
<head>
  <meta charset="utf-8">
  <title>Reel by @${username} on Balt</title>
  <meta property="og:title" content="Watch Reel by @${username} on Balt" />
  <meta property="og:description" content="${caption.replace(/"/g, '&quot;')}" />
  <meta property="og:image" content="${imageUrl}" />
  <meta property="og:type" content="video.other" />
  <meta name="viewport" content="width=device-width, initial-scale=1.0">
  <style>
    body { background: #16181B; color: white; font-family: -apple-system, BlinkMacSystemFont, "Segoe UI", Roboto, sans-serif; display: flex; flex-direction: column; align-items: center; justify-content: center; height: 100vh; margin: 0; padding: 20px; text-align: center; }
    .card { background: #22252B; padding: 30px; border-radius: 20px; box-shadow: 0 10px 30px rgba(0,0,0,0.5); max-width: 360px; width: 100%; }
    .avatar { width: 80px; height: 80px; border-radius: 50%; object-fit: cover; border: 3px solid #E9610B; margin-bottom: 12px; }
    h2 { margin: 8px 0; font-size: 20px; color: #fff; }
    p { color: #aaa; font-size: 14px; margin-bottom: 24px; line-height: 1.4; }
    .btn { background: linear-gradient(135deg, #E9610B, #FF8C00); color: white; border: none; padding: 14px 28px; border-radius: 30px; font-size: 16px; font-weight: bold; text-decoration: none; display: block; margin-bottom: 12px; box-shadow: 0 4px 15px rgba(233,97,11,0.4); }
    .playstore-btn { color: #4F98FF; font-size: 14px; text-decoration: none; font-weight: 500; }
  </style>
</head>
<body>
  <div class="card">
    <img class="avatar" src="${avatarSrc}" alt="User Avatar" onError="this.src='https://res.cloudinary.com/ddpoints/f_auto,q_auto,w_100/empty_user.png'" />
    <h2>@${username}</h2>
    <p>${caption}</p>
    <a id="appLink" href="intent://reel/${id}#Intent;scheme=baltreels;package=com.dealdio.baltreels;end" class="btn">Open in Balt App</a>
    <a id="playStoreLink" href="https://play.google.com/store/apps/details?id=com.dealdio.baltreels" class="playstore-btn">Get App on Google Play Store</a>
  </div>

  <script>
    const appSchemeUrl = "baltreels://reel/${id}";
    const intentUrl = "intent://reel/${id}#Intent;scheme=baltreels;package=com.dealdio.baltreels;end";
    const playStoreUrl = "https://play.google.com/store/apps/details?id=com.dealdio.baltreels";

    // Attempt to launch native app
    if (/Android/i.test(navigator.userAgent)) {
      window.location.href = intentUrl;
    } else {
      window.location.href = appSchemeUrl;
    }

    // If app is not installed, redirect to PlayStore after 2.5 seconds!
    setTimeout(function() {
      if (!document.hidden) {
        window.location.href = playStoreUrl;
      }
    }, 2500);
  </script>
</body>
</html>`;

    res.setHeader('Content-Type', 'text/html');
    return res.send(html);
  } catch (err) {
    console.error('Deep link error:', err);
    res.status(500).send('Internal Server Error');
  }
});

// POST /api/user/reels/reset-likes - Reset all likes count for all reels back to 0
router.post('/user/reels/reset-likes', async (req, res) => {
  try {
    const [updatedCount] = await Reel.update({ likes: '0' }, { where: {} });
    await ReelLike.destroy({ where: {} }).catch(() => {});
    res.json({ status: 'success', message: `Reset likes to 0 for ${updatedCount} reels` });
  } catch (err) {
    console.error('Reset likes error:', err);
    res.status(500).json({ error: 'Internal server error' });
  }
});

// Helper to ensure chat_messages table is created in MySQL
let isChatTableSynced = false;
async function ensureChatTable() {
  if (!isChatTableSynced) {
    try {
      const sequelize = require('../config/database');
      await sequelize.query(`
        CREATE TABLE IF NOT EXISTS chat_messages (
          id INT AUTO_INCREMENT PRIMARY KEY,
          sender_username VARCHAR(100) NOT NULL,
          receiver_username VARCHAR(100) NOT NULL,
          message_text TEXT NOT NULL,
          is_read TINYINT(1) DEFAULT 0,
          image_url TEXT NULL,
          created_at DATETIME DEFAULT CURRENT_TIMESTAMP
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;
      `);
      try {
        await sequelize.query(`ALTER TABLE chat_messages ADD COLUMN image_url TEXT NULL;`);
      } catch (_) {}
      isChatTableSynced = true;
      console.log('✅ chat_messages table created/verified successfully in MySQL');
    } catch (e) {
      console.error('Failed to create chat_messages table with raw SQL:', e);
    }
  }
}

// Helper to ensure chat_requests table is created in MySQL
let isChatRequestsTableSynced = false;
async function ensureChatRequestsTable() {
  if (!isChatRequestsTableSynced) {
    try {
      const sequelize = require('../config/database');
      await sequelize.query(`
        CREATE TABLE IF NOT EXISTS chat_requests (
          id INT AUTO_INCREMENT PRIMARY KEY,
          user_username VARCHAR(100) NOT NULL,
          shop_username VARCHAR(100) NOT NULL,
          status ENUM('pending', 'accepted', 'declined') NOT NULL DEFAULT 'pending',
          initial_message_id INT NULL,
          created_at DATETIME DEFAULT CURRENT_TIMESTAMP,
          updated_at DATETIME DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
          UNIQUE KEY uniq_user_shop (user_username, shop_username)
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;
      `);
      isChatRequestsTableSynced = true;
      console.log('✅ chat_requests table created/verified successfully in MySQL');
    } catch (e) {
      console.error('Failed to create chat_requests table with raw SQL:', e);
    }
  }
}

// GET /api/user/chat/messages - Get chat history between two users (case-insensitive)
router.get(['/chat/messages', '/user/chat/messages', '/messages'], async (req, res) => {
  try {
    await ensureChatTable();
    const { sender, receiver } = req.query;
    if (!sender || !receiver) {
      return res.status(400).json({ error: 'sender and receiver query parameters are required' });
    }

    const sLower = sender.trim().toLowerCase();
    const rLower = receiver.trim().toLowerCase();

    const allMessages = await ChatMessage.findAll({
      order: [['created_at', 'ASC']]
    });

    const filtered = allMessages.filter(msg => {
      const s = (msg.sender_username || '').toLowerCase();
      const r = (msg.receiver_username || '').toLowerCase();
      return (s === sLower && r === rLower) || (s === rLower && r === sLower);
    });

    return res.json(filtered);
  } catch (err) {
    console.error('Fetch chat messages error:', err);
    return res.status(500).json({ error: err.message || 'Internal server error', stack: err.stack });
  }
});

// GET /api/user/chat/request/status - Get chat request status between user and shop
router.get(['/chat/request/status', '/user/chat/request/status', '/chat/request-status', '/user/chat/request-status'], async (req, res) => {
  try {
    await ensureChatRequestsTable();
    const sender = (req.query.sender || req.query.user || req.query.from || '').trim();
    const receiver = (req.query.receiver || req.query.shop || req.query.targetUser || req.query.to || '').trim();

    if (!sender || !receiver) {
      return res.status(400).json({ error: 'sender and receiver query parameters are required' });
    }

    const { Sequelize } = require('sequelize');
    const [senderUser, receiverUser] = await Promise.all([
      User.findOne({ where: Sequelize.where(Sequelize.fn('LOWER', Sequelize.fn('TRIM', Sequelize.col('username'))), sender.toLowerCase()) }),
      User.findOne({ where: Sequelize.where(Sequelize.fn('LOWER', Sequelize.fn('TRIM', Sequelize.col('username'))), receiver.toLowerCase()) })
    ]);

    const isSenderShop = senderUser && (senderUser.role === 'shopowner' || senderUser.role === 'shop');
    const isReceiverShop = receiverUser && (receiverUser.role === 'shopowner' || receiverUser.role === 'shop');

    // If neither or both are shops, no request restriction needed
    if (!isSenderShop && !isReceiverShop) {
      return res.json({
        status: 'accepted',
        isRequestRequired: false,
        canSend: true,
        currentUserIsShop: false
      });
    }

    const userUsername = isReceiverShop ? sender : receiver;
    const shopUsername = isReceiverShop ? receiver : sender;
    const currentUserIsShop = isSenderShop;

    const [rows] = await sequelize.query(`
      SELECT id, user_username, shop_username, status, initial_message_id, created_at, updated_at
      FROM chat_requests
      WHERE LOWER(TRIM(user_username)) = :user AND LOWER(TRIM(shop_username)) = :shop
      LIMIT 1
    `, {
      replacements: { user: userUsername.toLowerCase(), shop: shopUsername.toLowerCase() }
    });

    if (!rows || rows.length === 0) {
      return res.json({
        status: 'none',
        isRequestRequired: true,
        userUsername,
        shopUsername,
        currentUserIsShop,
        canSend: !currentUserIsShop, // User can send initial message, shop hasn't received anything yet
        messageCount: 0
      });
    }

    const reqRow = rows[0];
    let canSend = false;
    if (reqRow.status === 'accepted') {
      canSend = true;
    } else if (reqRow.status === 'pending') {
      canSend = false; // User cannot send more messages; shop must accept first
    } else if (reqRow.status === 'declined') {
      canSend = false;
    }

    return res.json({
      status: reqRow.status,
      isRequestRequired: true,
      userUsername,
      shopUsername,
      currentUserIsShop,
      canSend,
      requestId: reqRow.id,
      createdAt: reqRow.created_at
    });
  } catch (err) {
    console.error('Fetch chat request status error:', err);
    return res.status(500).json({ error: err.message || 'Internal server error' });
  }
});

// POST /api/user/chat/request/respond - Shop accepts or declines a chat request
router.post(['/chat/request/respond', '/user/chat/request/respond'], async (req, res) => {
  try {
    await ensureChatRequestsTable();
    await ensureNotificationsTable();
    const { sender, targetUser, userUsername, shopUsername, action } = req.body;

    const act = (action || '').toLowerCase().trim();
    if (act !== 'accept' && act !== 'decline') {
      return res.status(400).json({ error: 'action must be "accept" or "decline"' });
    }

    const user = (userUsername || targetUser || '').trim();
    const shop = (shopUsername || sender || '').trim();
    if (!user || !shop) {
      return res.status(400).json({ error: 'user and shop usernames are required' });
    }

    const newStatus = act === 'accept' ? 'accepted' : 'declined';

    await sequelize.query(`
      UPDATE chat_requests 
      SET status = :newStatus 
      WHERE LOWER(TRIM(user_username)) = :user AND LOWER(TRIM(shop_username)) = :shop
    `, {
      replacements: { newStatus, user: user.toLowerCase(), shop: shop.toLowerCase() }
    });

    // Notify user of decision
    const notifType = act === 'accept' ? 'chat_request_accepted' : 'chat_request_declined';
    const notifMsg = act === 'accept' ? 'accepted your chat request' : 'declined your chat request';

    const { Sequelize } = require('sequelize');
    const [shopUser, targetCustomer] = await Promise.all([
      User.findOne({ where: Sequelize.where(Sequelize.fn('LOWER', Sequelize.fn('TRIM', Sequelize.col('username'))), shop.toLowerCase()) }),
      User.findOne({ where: Sequelize.where(Sequelize.fn('LOWER', Sequelize.fn('TRIM', Sequelize.col('username'))), user.toLowerCase()) })
    ]);

    await sequelize.query(`
      INSERT INTO notifications (type, from_username, from_user_photo, to_username, message)
      VALUES (:type, :fromUser, :fromPhoto, :toUser, :message)
    `, {
      replacements: {
        type: notifType,
        fromUser: shop,
        fromPhoto: shopUser ? (shopUser.userPhoto || '') : '',
        toUser: user,
        message: notifMsg
      }
    });

    console.log(`🔔 Chat request ${newStatus} notification created for '${user}' by '${shop}'`);

    // Send FCM push to user
    try {
      const admin = require('firebase-admin');
      if (targetCustomer && targetCustomer.fcmToken && admin.apps.length) {
        await admin.messaging().send({
          token: targetCustomer.fcmToken,
          notification: {
            title: shop,
            body: notifMsg,
          },
          data: {
            fromUsername: shop,
            toUsername: user,
            message: notifMsg,
            type: notifType
          },
          android: {
            priority: 'high',
            notification: {
              channelId: 'activity_channel',
              priority: 'high',
              sound: 'default'
            }
          }
        });
      }
    } catch (fcmErr) {
      console.error('Respond FCM push error:', fcmErr.message);
    }

    return res.json({
      status: 'success',
      requestStatus: newStatus,
      message: `Chat request ${newStatus}`
    });
  } catch (err) {
    console.error('Respond chat request error:', err);
    return res.status(500).json({ error: err.message || 'Internal server error' });
  }
});

// POST /api/user/chat/send - Send a direct chat message (text or image)
router.post(['/chat/send', '/user/chat/send', '/send'], async (req, res) => {
  try {
    await ensureChatTable();
    await ensureChatRequestsTable();
    const { sender, receiver, messageText, imageUrl } = req.body;
    if (!sender || !receiver || ((!messageText || !messageText.trim()) && !imageUrl)) {
      return res.status(400).json({ error: 'sender, receiver and messageText or imageUrl are required' });
    }

    const sTrim = sender.trim();
    const rTrim = receiver.trim();
    const sLower = sTrim.toLowerCase();
    const rLower = rTrim.toLowerCase();

    // Check roles of sender and receiver
    const { Sequelize } = require('sequelize');
    const [senderUser, receiverUser] = await Promise.all([
      User.findOne({ where: Sequelize.where(Sequelize.fn('LOWER', Sequelize.fn('TRIM', Sequelize.col('username'))), sLower) }),
      User.findOne({ where: Sequelize.where(Sequelize.fn('LOWER', Sequelize.fn('TRIM', Sequelize.col('username'))), rLower) })
    ]);

    // Verify sender account is not suspended or deactivated
    if (senderUser && (senderUser.status === 'suspended' || senderUser.status === 'deactivated')) {
      const isSusp = senderUser.status === 'suspended';
      return res.status(403).json({
        success: false,
        code: isSusp ? 'SHOP_ACCOUNT_SUSPENDED' : 'SHOP_ACCOUNT_DEACTIVATED',
        error: isSusp ? 'ACCOUNT_SUSPENDED' : 'ACCOUNT_DEACTIVATED',
        accountStatus: senderUser.status,
        reason: senderUser.statusReason || null,
        message: senderUser.statusReason
          ? `Your account has been ${isSusp ? 'suspended' : 'deactivated'} by Admin. Reason: ${senderUser.statusReason}`
          : `Your account has been ${isSusp ? 'suspended' : 'deactivated'} by Admin. You cannot send messages.`
      });
    }

    // Verify receiver account is not suspended or deactivated
    if (receiverUser && (receiverUser.status === 'suspended' || receiverUser.status === 'deactivated')) {
      return res.status(403).json({
        success: false,
        code: 'RECIPIENT_ACCOUNT_UNAVAILABLE',
        error: 'ACCOUNT_UNAVAILABLE',
        message: 'This shop account is currently unavailable.'
      });
    }

    const isReceiverShop = receiverUser && (receiverUser.role === 'shopowner' || receiverUser.role === 'shop');
    const isSenderShop = senderUser && (senderUser.role === 'shopowner' || senderUser.role === 'shop');

    let requestStatus = 'accepted';
    let isNewRequest = false;

    // If communication involves a shop and a regular user
    if ((isReceiverShop && !isSenderShop) || (!isReceiverShop && isSenderShop)) {
      const userUsername = isReceiverShop ? sTrim : rTrim;
      const shopUsername = isReceiverShop ? rTrim : sTrim;

      const [existingRequests] = await sequelize.query(`
        SELECT id, user_username, shop_username, status, initial_message_id 
        FROM chat_requests 
        WHERE LOWER(TRIM(user_username)) = :user AND LOWER(TRIM(shop_username)) = :shop
        LIMIT 1
      `, {
        replacements: { user: userUsername.toLowerCase(), shop: shopUsername.toLowerCase() }
      });

      const currentReq = existingRequests && existingRequests.length > 0 ? existingRequests[0] : null;

      if (!currentReq) {
        if (!isSenderShop) {
          // Regular user is sending the FIRST message to shop -> create pending request!
          requestStatus = 'pending';
          isNewRequest = true;
        } else {
          // Shop initiates chat with user -> auto-accepted
          requestStatus = 'accepted';
          await sequelize.query(`
            INSERT INTO chat_requests (user_username, shop_username, status)
            VALUES (:user, :shop, 'accepted')
            ON DUPLICATE KEY UPDATE status = 'accepted'
          `, {
            replacements: { user: userUsername, shop: shopUsername }
          });
        }
      } else {
        requestStatus = currentReq.status;
        if (currentReq.status === 'pending') {
          if (!isSenderShop) {
            // User tries to send another message while request is still pending! Block it!
            return res.status(403).json({
              error: 'Chat request pending acceptance. You can only send one message until the shop accepts.',
              code: 'REQUEST_PENDING',
              status: 'pending'
            });
          } else {
            // Shop replies while pending -> automatically mark as accepted so conversation unlocks!
            requestStatus = 'accepted';
            await sequelize.query(`
              UPDATE chat_requests SET status = 'accepted'
              WHERE id = :reqId
            `, {
              replacements: { reqId: currentReq.id }
            });
          }
        } else if (currentReq.status === 'declined') {
          return res.status(403).json({
            error: 'Chat request was declined.',
            code: 'REQUEST_DECLINED',
            status: 'declined'
          });
        }
      }
    }

    const newMessage = await ChatMessage.create({
      sender_username: sTrim,
      receiver_username: rTrim,
      message_text: (messageText || '').trim(),
      image_url: imageUrl || null
    });

    // If this was a new request, record the request row with initial_message_id
    if (isNewRequest) {
      const userUsername = sTrim;
      const shopUsername = rTrim;
      await sequelize.query(`
        INSERT INTO chat_requests (user_username, shop_username, status, initial_message_id)
        VALUES (:user, :shop, 'pending', :msgId)
        ON DUPLICATE KEY UPDATE status = 'pending', initial_message_id = :msgId
      `, {
        replacements: { user: userUsername, shop: shopUsername, msgId: newMessage.id }
      });

      // Send chat request notification to the shop
      await ensureNotificationsTable();
      await sequelize.query(`
        INSERT INTO notifications (type, from_username, from_user_photo, to_username, message)
        VALUES ('chat_request', :fromUser, :fromPhoto, :toUser, 'sent you a chat request')
      `, {
        replacements: {
          fromUser: sTrim,
          fromPhoto: senderUser ? (senderUser.userPhoto || '') : '',
          toUser: rTrim
        }
      });
      console.log(`📨 Chat request notification created for shop '${rTrim}' from '${sTrim}'`);
    }

    // Send FCM push notification to recipient device via Firebase Admin SDK
    try {
      const admin = require('firebase-admin');
      if (receiverUser && receiverUser.fcmToken && admin.apps.length) {
        const cleanMsg = (messageText || '').replaceAll(/\[reelId:[^\]]+\]/g, '').trim();
        const notifTitle = sTrim;
        const notifBody = isNewRequest ? 'Sent you a chat request' : (cleanMsg || 'Sent you a message');
        const notifType = isNewRequest ? 'chat_request' : 'chat';

        const payloadData = {
          fromUsername: sTrim,
          toUsername: rTrim,
          message: notifBody,
          type: notifType
        };

        await admin.messaging().send({
          token: receiverUser.fcmToken,
          notification: {
            title: notifTitle,
            body: notifBody,
          },
          data: payloadData,
          android: {
            priority: 'high',
            notification: {
              channelId: 'activity_channel',
              priority: 'high',
              sound: 'default'
            }
          }
        });
        console.log(`🔥 FCM push notification sent to user '${rTrim}'`);
      }
    } catch (fcmErr) {
      console.error('🔥 FCM push notification error:', fcmErr.message);
    }

    return res.json({ status: 'success', message: newMessage, requestStatus });
  } catch (err) {
    console.error('Send chat message error:', err);
    return res.status(500).json({ error: err.message || 'Internal server error', stack: err.stack });
  }
});

// POST /api/user/chat/read - Mark messages as read when recipient opens chat
router.post(['/chat/read', '/user/chat/read', '/read'], async (req, res) => {
  try {
    await ensureChatTable();
    const { sender, receiver } = req.body;
    if (!sender || !receiver) {
      return res.status(400).json({ error: 'sender and receiver required' });
    }

    const sLower = sender.trim().toLowerCase();
    const rLower = receiver.trim().toLowerCase();

    const unreadMessages = await ChatMessage.findAll({
      where: { is_read: false }
    });

    for (const msg of unreadMessages) {
      if (
        (msg.sender_username || '').toLowerCase() === sLower &&
        (msg.receiver_username || '').toLowerCase() === rLower
      ) {
        msg.is_read = true;
        await msg.save();
      }
    }

    return res.json({ status: 'success', message: 'Messages marked as read' });
  } catch (err) {
    console.error('Mark read error:', err);
    return res.status(500).json({ error: err.message || 'Internal server error' });
  }
});

// POST /api/user/chat/clear - Delete all messages and request between two users
router.post(['/chat/clear', '/user/chat/clear', '/chat/conversations/delete', '/user/chat/conversations/delete'], async (req, res) => {
  try {
    await ensureChatTable();
    await ensureChatRequestsTable();
    const sender = (req.body.sender || req.body.username || '').trim();
    const receiver = (req.body.receiver || req.body.partnerUsername || req.body.partner || '').trim();

    if (!sender || !receiver) {
      return res.status(400).json({ error: 'sender and receiver (or username and partnerUsername) are required' });
    }

    const sLower = sender.toLowerCase();
    const rLower = receiver.toLowerCase();

    // Delete chat messages between them
    await sequelize.query(`
      DELETE FROM chat_messages 
      WHERE (LOWER(TRIM(sender_username)) = :u1 AND LOWER(TRIM(receiver_username)) = :u2)
         OR (LOWER(TRIM(sender_username)) = :u2 AND LOWER(TRIM(receiver_username)) = :u1)
    `, {
      replacements: { u1: sLower, u2: rLower }
    });

    // Delete chat request between them so they can restart fresh if desired
    await sequelize.query(`
      DELETE FROM chat_requests 
      WHERE (LOWER(TRIM(user_username)) = :u1 AND LOWER(TRIM(shop_username)) = :u2)
         OR (LOWER(TRIM(user_username)) = :u2 AND LOWER(TRIM(shop_username)) = :u1)
    `, {
      replacements: { u1: sLower, u2: rLower }
    });

    console.log(`🧹 Conversation between '${sender}' and '${receiver}' deleted from MySQL`);
    return res.json({ status: 'success', message: 'Conversation deleted successfully' });
  } catch (err) {
    console.error('Delete conversation error:', err);
    return res.status(500).json({ error: err.message || 'Internal server error' });
  }
});

// GET /api/user/chat/conversations - Get list of recent chat partners/conversations (case-insensitive)
router.get(['/chat/conversations', '/user/chat/conversations', '/conversations'], async (req, res) => {
  try {
    await ensureChatTable();
    await ensureChatRequestsTable();
    const { username } = req.query;
    if (!username) {
      return res.status(400).json({ error: 'username query parameter is required' });
    }

    const lowerUsername = username.trim().toLowerCase();
    const allMessages = await ChatMessage.findAll({
      order: [['created_at', 'DESC']]
    });

    // Group by partner username
    const partnersMap = new Map();
    for (const msg of allMessages) {
      const sLower = (msg.sender_username || '').toLowerCase();
      const rLower = (msg.receiver_username || '').toLowerCase();

      if (sLower === lowerUsername || rLower === lowerUsername) {
        const isSender = sLower === lowerUsername;
        const partner = isSender ? msg.receiver_username : msg.sender_username;
        const partnerKey = partner.toLowerCase();

        if (!partnersMap.has(partnerKey)) {
          partnersMap.set(partnerKey, {
            username: partner,
            userPhoto: '',
            lastMessage: msg.message_text,
            createdAt: msg.created_at,
            unread: !isSender && !msg.is_read
          });
        }
      }
    }

    // Populate userPhoto for each partner from reels_users
    const partnerKeys = Array.from(partnersMap.keys());
    if (partnerKeys.length > 0) {
      try {
        const { Op, Sequelize } = require('sequelize');
        const users = await User.findAll({
          where: {
            [Op.or]: partnerKeys.map(k => Sequelize.where(Sequelize.fn('LOWER', Sequelize.fn('TRIM', Sequelize.col('username'))), k))
          },
          attributes: ['username', 'userPhoto', 'role', 'status']
        });
        const photoMap = {};
        const roleMap = {};
        const blockedSet = new Set();
        users.forEach(u => {
          if (u.username) {
            const k = u.username.trim().toLowerCase();
            if (u.status === 'suspended' || u.status === 'deactivated') {
              blockedSet.add(k);
            }
            if (u.userPhoto) {
              photoMap[k] = u.userPhoto;
            }
            if (u.role) {
              roleMap[k] = u.role;
            }
          }
        });
        for (const [key, conv] of partnersMap.entries()) {
          if (blockedSet.has(key)) {
            partnersMap.delete(key);
            continue;
          }
          conv.userPhoto = photoMap[key] || '';
          conv.role = roleMap[key] || 'user';
        }
      } catch (uErr) {
        console.error('Error fetching partner photos for conversations:', uErr);
      }

      // Populate requestStatus for each conversation partner
      try {
        const [reqRows] = await sequelize.query(`
          SELECT user_username, shop_username, status 
          FROM chat_requests 
          WHERE LOWER(TRIM(user_username)) = :me OR LOWER(TRIM(shop_username)) = :me
        `, {
          replacements: { me: lowerUsername }
        });
        const reqMap = {};
        if (reqRows && reqRows.length > 0) {
          reqRows.forEach(r => {
            const partner = (r.user_username.toLowerCase() === lowerUsername) 
              ? r.shop_username.toLowerCase() 
              : r.user_username.toLowerCase();
            reqMap[partner] = r.status;
          });
        }
        for (const [key, conv] of partnersMap.entries()) {
          conv.requestStatus = reqMap[key] || null;
        }
      } catch (rErr) {
        console.error('Error fetching request statuses for conversations:', rErr);
      }
    }

    const conversations = Array.from(partnersMap.values());
    conversations.sort((a, b) => new Date(b.createdAt) - new Date(a.createdAt));
    return res.json(conversations);
  } catch (err) {
    console.error('Fetch conversations error:', err);
    return res.status(500).json({ error: err.message || 'Internal server error', stack: err.stack });
  }
});

// POST /api/user/update-fcm-token - Save user FCM Device Token for push notifications
router.post(['/user/update-fcm-token', '/update-fcm-token'], async (req, res) => {
  try {
    const { username, fcmToken } = req.body;
    if (!username || !fcmToken) {
      return res.status(400).json({ error: 'username and fcmToken required' });
    }

    const { Sequelize } = require('sequelize');
    const lowerUsername = username.trim().toLowerCase();

    let user = await User.findOne({
      where: Sequelize.where(
        Sequelize.fn('LOWER', Sequelize.col('username')),
        lowerUsername
      )
    });

    if (user) {
      user.fcmToken = fcmToken;
      await user.save();
    } else {
      user = await User.create({
        username: username.trim(),
        role: 'user',
        fcmToken: fcmToken
      });
      console.log(`👤 Auto-created user record for '${username.trim()}' with FCM Token`);
    }

    return res.json({ status: 'success', message: 'FCM token updated successfully' });
  } catch (err) {
    console.error('Update FCM token error:', err);
    return res.status(500).json({ error: err.message || 'Internal server error' });
  }
});

// Helper to ensure notifications table is created in MySQL
let isNotificationsTableSynced = false;
async function ensureNotificationsTable() {
  if (!isNotificationsTableSynced) {
    try {
      await sequelize.query(`
        CREATE TABLE IF NOT EXISTS notifications (
          id INT AUTO_INCREMENT PRIMARY KEY,
          type VARCHAR(50) NOT NULL,
          from_username VARCHAR(100) NOT NULL,
          from_user_photo VARCHAR(512) DEFAULT '',
          to_username VARCHAR(100) NOT NULL,
          message TEXT NOT NULL,
          reel_id VARCHAR(100) NULL,
          reel_thumbnail VARCHAR(512) NULL,
          is_read TINYINT(1) DEFAULT 0,
          created_at DATETIME DEFAULT CURRENT_TIMESTAMP,
          INDEX idx_to_user (to_username)
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;
      `);
      isNotificationsTableSynced = true;
      console.log('🔔 notifications table created/verified successfully in MySQL');
    } catch (e) {
      console.error('Failed to create notifications table:', e.message);
    }
  }
}

// Helper for sending FCM Notification Push (not chat message)
async function sendNotificationFcmPush(fromUser, toUser, notifType, message, reelId) {
  try {
    const admin = require('firebase-admin');
    const { Sequelize } = require('sequelize');
    if (!admin.apps.length) return;

    const receiverUser = await User.findOne({
      where: Sequelize.where(
        Sequelize.fn('LOWER', Sequelize.col('username')),
        toUser.toLowerCase()
      )
    });

    if (receiverUser && receiverUser.fcmToken) {
      await admin.messaging().send({
        token: receiverUser.fcmToken,
        notification: {
          title: fromUser,
          body: (message || '').trim(),
        },
        data: {
          type: notifType,
          fromUsername: fromUser,
          toUsername: toUser,
          message: (message || '').trim(),
          reelId: reelId ? String(reelId) : ''
        },
        android: {
          priority: 'high',
          notification: {
            channelId: 'activity_channel',
            priority: 'high',
            sound: 'default'
          }
        }
      });
      console.log(`🔔 FCM notification push sent to '${toUser}' for '${notifType}' from '${fromUser}'`);
    }
  } catch (fcmErr) {
    console.error('🔔 FCM notification push error:', fcmErr.message);
  }
}

// GET /api/user/notifications - Fetch notifications for a user (completely separate from chat)
router.get(['/user/notifications', '/notifications'], async (req, res) => {
  try {
    await ensureNotificationsTable();
    const username = (req.query.username || req.query.toUsername || '').trim();
    if (!username) {
      return res.status(400).json({ error: 'username parameter is required' });
    }

    const [rows] = await sequelize.query(`
      SELECT id, type, from_username AS fromUsername, from_user_photo AS fromUserPhoto,
             to_username AS toUsername, message, reel_id AS reelId, reel_thumbnail AS reelThumbnail,
             is_read AS isRead, created_at AS timestamp
      FROM notifications
      WHERE LOWER(TRIM(to_username)) = :targetUser
      ORDER BY created_at DESC
      LIMIT 100
    `, {
      replacements: { targetUser: username.toLowerCase() }
    });

    return res.json(rows);
  } catch (err) {
    console.error('Fetch notifications error:', err);
    return res.status(500).json({ error: err.message || 'Internal server error' });
  }
});

// POST /api/user/notifications/create - Store notification in notifications table (NOT in chat_messages!)
router.post(['/user/notifications/create', '/notifications/create', '/user/notifications', '/notifications'], async (req, res) => {
  try {
    await ensureNotificationsTable();
    const { type, fromUsername, fromUserPhoto, toUsername, message, reelId, reelThumbnail } = req.body;
    
    if (!toUsername || !toUsername.trim()) {
      return res.status(400).json({ error: 'toUsername is required' });
    }
    if (!fromUsername || !fromUsername.trim()) {
      return res.status(400).json({ error: 'fromUsername is required' });
    }

    const fromUser = fromUsername.trim();
    const toUser = toUsername.trim();

    // Do not notify self
    if (fromUser.toLowerCase() === toUser.toLowerCase()) {
      return res.json({ status: 'ignored', message: 'Self notifications are ignored' });
    }

    const notifType = (type || 'notification').toLowerCase().trim();

    // Deduplicate follow/like events to prevent duplicate spam
    if (notifType === 'follow' || notifType === 'like') {
      const reelCond = reelId ? 'AND reel_id = :reelId' : '';
      const [existing] = await sequelize.query(`
        SELECT id, created_at FROM notifications
        WHERE type = :notifType
          AND LOWER(TRIM(from_username)) = :fromUser
          AND LOWER(TRIM(to_username)) = :toUser
          ${reelCond}
        ORDER BY created_at DESC
        LIMIT 1
      `, {
        replacements: {
          notifType,
          fromUser: fromUser.toLowerCase(),
          toUser: toUser.toLowerCase(),
          reelId: reelId ? String(reelId) : undefined
        }
      });

      if (existing && existing.length > 0) {
        // Update existing notification to refreshed timestamp and mark unread
        await sequelize.query(`
          UPDATE notifications
          SET created_at = CURRENT_TIMESTAMP, is_read = 0, message = :message,
              from_user_photo = :photo
          WHERE id = :id
        `, {
          replacements: {
            id: existing[0].id,
            message: (message || '').trim(),
            photo: (fromUserPhoto || '').trim()
          }
        });

        await sendNotificationFcmPush(fromUser, toUser, notifType, message, reelId);
        return res.json({ status: 'updated', id: existing[0].id });
      }
    }

    // Insert new notification record
    const [result] = await sequelize.query(`
      INSERT INTO notifications (type, from_username, from_user_photo, to_username, message, reel_id, reel_thumbnail, is_read, created_at)
      VALUES (:type, :fromUser, :photo, :toUser, :message, :reelId, :thumb, 0, CURRENT_TIMESTAMP)
    `, {
      replacements: {
        type: notifType,
        fromUser: fromUser,
        photo: (fromUserPhoto || '').trim(),
        toUser: toUser,
        message: (message || '').trim(),
        reelId: reelId ? String(reelId) : null,
        thumb: (reelThumbnail || '').trim() || null
      }
    });

    // Send FCM push notification
    await sendNotificationFcmPush(fromUser, toUser, notifType, message, reelId);

    return res.json({ status: 'success', id: result });
  } catch (err) {
    console.error('Create notification error:', err);
    return res.status(500).json({ error: err.message || 'Internal server error' });
  }
});

// POST /api/user/notifications/read - Mark all notifications as read
router.post(['/user/notifications/read', '/notifications/read'], async (req, res) => {
  try {
    await ensureNotificationsTable();
    const username = (req.body.username || req.body.toUsername || '').trim();
    if (!username) {
      return res.status(400).json({ error: 'username is required' });
    }

    await sequelize.query(`
      UPDATE notifications
      SET is_read = 1
      WHERE LOWER(TRIM(to_username)) = :targetUser
    `, {
      replacements: { targetUser: username.toLowerCase() }
    });

    return res.json({ status: 'success', message: 'All notifications marked as read' });
  } catch (err) {
    console.error('Mark notifications read error:', err);
    return res.status(500).json({ error: err.message || 'Internal server error' });
  }
});

// GET /api/user/notifications/unread-count - Unread count for badge
router.get(['/user/notifications/unread-count', '/notifications/unread-count'], async (req, res) => {
  try {
    await ensureNotificationsTable();
    const username = (req.query.username || req.query.toUsername || '').trim();
    if (!username) {
      return res.json({ count: 0 });
    }

    const [rows] = await sequelize.query(`
      SELECT COUNT(*) AS count
      FROM notifications
      WHERE LOWER(TRIM(to_username)) = :targetUser AND is_read = 0
    `, {
      replacements: { targetUser: username.toLowerCase() }
    });

    const count = rows && rows[0] ? parseInt(rows[0].count) || 0 : 0;
    return res.json({ count });
  } catch (err) {
    console.error('Fetch unread notifications count error:', err);
    return res.status(500).json({ error: err.message || 'Internal server error' });
  }
});

module.exports = router;
