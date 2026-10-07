const express = require('express');
const router = express.Router();
const fs = require('fs');
const path = require('path');
const jwt = require('jsonwebtoken');
const { User, Reel } = require('../models');
const ChatMessage = require('../models/ChatMessage');

// POST /api/auth/login — Handles Firebase login for customers OR email/password login for Shop Owners
router.post('/login', async (req, res) => {
  try {
    const { firebaseUid, email, username, password } = req.body;

    // Direct email/password login for Shop Owners
    if (password && email && !firebaseUid) {
      const user = await User.findOne({ where: { email } });
      if (!user || user.password !== password) {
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
          role: user.role
        }
      });
    }

    if (!firebaseUid || !email) {
      return res.status(400).json({ error: 'firebaseUid and email are required' });
    }

    // Check if user already exists
    let user = await User.findOne({ where: { firebaseUid } });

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

    if (username !== adminUser || password !== adminPass) {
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

    // 5. Fallback search by email
    if (!user && email) {
      user = await User.findOne({ where: { email } });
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

    // Account exists and is valid
    return res.json({
      valid: true,
      deleted: false,
      user: {
        id: user.id,
        username: user.username,
        email: user.email,
        role: user.role
      }
    });
  } catch (err) {
    console.error('Session verify error:', err);
    res.status(500).json({ error: 'Failed to verify session', details: err.message });
  }
});

// Expose models
const { Follower } = require('../models');

// GET /api/auth/user-by-name/:name — Resolves username/brandName to ID and Role
router.get('/user-by-name/:name', async (req, res) => {
  try {
    const user = await User.findOne({ where: { username: req.params.name } });
    if (!user) {
      return res.status(404).json({ error: 'User not found' });
    }
    res.json({ id: user.id, username: user.username, role: user.role });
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
      where: { role: 'shopowner' },
      attributes: ['id', 'username', 'email', 'phoneNumber', 'role', 'bio', 'created_at'],
      order: [['created_at', 'DESC']]
    });
    res.json(restaurants);
  } catch (err) {
    console.error('Get restaurants error:', err);
    res.status(500).json({ error: 'Internal server error' });
  }
});

// POST /api/user/update-profile — Update username, bio, phone number, category, website, userPhoto
router.post('/update-profile', authenticateJWT, async (req, res) => {
  try {
    const { username, bio, phoneNumber, category, website, userPhoto } = req.body;
    const user = await User.findByPk(req.user.id);
    if (!user) {
      return res.status(404).json({ error: 'User not found' });
    }

    if (username !== undefined) user.username = username;
    if (bio !== undefined) user.bio = bio;
    if (phoneNumber !== undefined) user.phoneNumber = phoneNumber;
    if (category !== undefined) user.category = category;
    if (website !== undefined) user.website = website;
    if (userPhoto !== undefined) user.userPhoto = userPhoto;

    await user.save();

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
        userPhoto: user.userPhoto
      }
    });
  } catch (err) {
    console.error('Update profile error:', err);
    res.status(500).json({ error: 'Internal server error' });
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
      attributes: ['username', 'email', 'phoneNumber', 'bio', 'role', 'category', 'website', 'userPhoto']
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
        attributes: ['id', 'username', 'email', 'phoneNumber', 'bio'],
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
        attributes: ['id', 'username', 'email', 'phoneNumber', 'bio'],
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
    let reel;
    try {
      reel = await Reel.create({
        type: determinedType,
        videoUrl: payload.videoUrl || null,
        imageUrl: payload.imageUrl,
        username: payload.username,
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
        location: payload.location
      });
    } catch (createErr) {
      console.error('Reel.create with location failed, retrying without location:', createErr);
      reel = await Reel.create({
        type: determinedType,
        videoUrl: payload.videoUrl || null,
        imageUrl: payload.imageUrl,
        username: payload.username,
        caption: payload.caption,
        musicName: payload.musicName,
        likes: payload.likes || '0',
        comments: payload.comments || '0',
        shares: payload.shares || '0',
        userPhoto: payload.userPhoto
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
    const limit = parseInt(req.query.limit) || 20;
    const offset = parseInt(req.query.offset) || 0;
    const username = req.query.username;
    const whereClause = username ? { username } : {};
    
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

    const reelsJson = reels.map(r => r.toJSON());
    const uniqueUsernames = [...new Set(reelsJson.map(r => r.username).filter(Boolean))];

    if (uniqueUsernames.length > 0) {
      try {
        const { Op } = require('sequelize');
        const users = await User.findAll({
          where: { username: { [Op.in]: uniqueUsernames } },
          attributes: ['username', 'userPhoto']
        });
        const userPhotoMap = {};
        users.forEach(u => { userPhotoMap[u.username] = u.userPhoto; });

        reelsJson.forEach(r => {
          if (r.username && userPhotoMap[r.username]) {
            r.userPhoto = userPhotoMap[r.username];
          }
        });
      } catch (uErr) {
        console.error('User photo lookup error:', uErr);
      }
    }

    res.status(200).json(reelsJson);
  } catch (err) {
    console.error('Fetch reels error:', err);
    res.status(200).json([]);
  }
};

router.get('/user/reels', handleGetReels);
router.get('/reels', handleGetReels);

// POST /api/user/upload-media - Upload raw video/image file buffer
router.post('/user/upload-media', express.raw({ type: 'application/octet-stream', limit: '100mb' }), async (req, res) => {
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

const ReelLike = require('../models/ReelLike');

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

const ReelComment = require('../models/ReelComment');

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
    const username = reel ? (reel.username || 'balt.user') : 'balt.user';
    const caption = reel ? (reel.caption || 'Watch awesome reels on Balt App!') : 'Watch awesome reels on Balt App!';
    const avatarSrc = (reel && reel.userPhoto && reel.userPhoto.startsWith('http'))
      ? reel.userPhoto
      : 'https://res.cloudinary.com/ddpoints/f_auto,q_auto,w_100/empty_user.png';
    const imageUrl = (reel && reel.imageUrl && reel.imageUrl.startsWith('http'))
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

// POST /api/user/chat/send - Send a direct chat message (text or image)
router.post(['/chat/send', '/user/chat/send', '/send'], async (req, res) => {
  try {
    await ensureChatTable();
    const { sender, receiver, messageText, imageUrl } = req.body;
    if (!sender || !receiver || ((!messageText || !messageText.trim()) && !imageUrl)) {
      return res.status(400).json({ error: 'sender, receiver and messageText or imageUrl are required' });
    }

    const newMessage = await ChatMessage.create({
      sender_username: sender.trim(),
      receiver_username: receiver.trim(),
      message_text: (messageText || '').trim(),
      image_url: imageUrl || null
    });

    // Send FCM push notification to recipient device via Firebase Admin SDK
    try {
      const admin = require('firebase-admin');
      const { Sequelize } = require('sequelize');
      const receiverUser = await User.findOne({
        where: Sequelize.where(
          Sequelize.fn('LOWER', Sequelize.col('username')),
          receiver.trim().toLowerCase()
        )
      });

      if (receiverUser && receiverUser.fcmToken && admin.apps.length) {
        const cleanMsg = (messageText || '').replaceAll(/\[reelId:[^\]]+\]/g, '').trim();
        const notifType = (cleanMsg && cleanMsg.includes('comment')) || (messageText || '').includes('comment')
            ? 'comment'
            : (messageText || '').includes('follow')
                ? 'follow'
                : 'like';

        const payloadData = {
          fromUsername: sender.trim(),
          toUsername: receiver.trim(),
          message: (messageText || '').trim(),
          type: notifType
        };

        const match = (messageText || '').match(/\[reelId:([^\]]+)\]/);
        if (match) {
          payloadData.reelId = match[1];
        }

        await admin.messaging().send({
          token: receiverUser.fcmToken,
          notification: {
            title: sender.trim(),
            body: cleanMsg || 'Sent you a message',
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
        console.log(`🔥 FCM push notification sent to user '${receiver.trim()}' (token: ${receiverUser.fcmToken.substring(0, 15)}...)`);
      } else if (!receiverUser) {
        console.log(`⚠️ FCM push skipped: User '${receiver.trim()}' not found in database`);
      } else if (!receiverUser.fcmToken) {
        console.log(`⚠️ FCM push skipped: User '${receiver.trim()}' has no registered fcmToken`);
      }
    } catch (fcmErr) {
      console.error('🔥 FCM push notification error:', fcmErr.message);
    }

    return res.json({ status: 'success', message: newMessage });
  } catch (err) {
    console.error('Send chat message error:', err);
    return res.status(500).json({ error: err.message || 'Internal server error', stack: err.stack });
  }
});

// POST /api/user/chat/read - Mark messages as read when recipient opens chat
router.post(['/chat/read', '/user/chat/read', '/read'], async (req, res) => {
  try {
    await ensureChatTable();
    const { sender, receiver } = req.body; // sender: partner who sent messages, receiver: current user who opened chat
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

// GET /api/user/chat/conversations - Get list of recent chat partners/conversations (case-insensitive)
router.get(['/chat/conversations', '/user/chat/conversations', '/conversations'], async (req, res) => {
  try {
    await ensureChatTable();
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
            lastMessage: msg.message_text,
            createdAt: msg.created_at,
            unread: !isSender && !msg.is_read
          });
        }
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

module.exports = router;
