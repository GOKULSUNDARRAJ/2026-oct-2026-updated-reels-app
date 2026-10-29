const express = require('express');
const router = express.Router();
const https = require('https');
const jwt = require('jsonwebtoken');
const { Op } = require('sequelize');
const { User, Follower, Reel, ReelComment, ReelLike, sequelize } = require('../models');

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
    const allReels = await Reel.findAll({
      attributes: ['id', 'userId', 'username', 'type', 'swipes', 'views', 'imageUrl', 'created_at'],
      order: [['created_at', 'DESC']]
    }).catch(() => []);

    const mapped = await Promise.all(users.map(async u => {
      const plain = u.toJSON();
      const pb = parseBioMetadata(plain.bio || '');
      if (!plain.coverImage && plain.cover) plain.coverImage = plain.cover;
      if (!plain.coverImage && pb.coverImage) plain.coverImage = pb.coverImage;
      const uNameLower = (u.username || '').trim().toLowerCase();
      const userContent = allReels.filter(r =>
        r.userId === u.id || ((r.username || '').trim().toLowerCase() === uNameLower && uNameLower.length > 0)
      );
      if (!plain.coverImage && userContent.length > 0) {
        const latestWithImg = userContent.find(r => r.imageUrl);
        if (latestWithImg && latestWithImg.imageUrl) {
          plain.coverImage = latestWithImg.imageUrl;
          plain.cover = latestWithImg.imageUrl;
        }
      }
      let reelSwipes = 0;
      let postSwipes = 0;
      userContent.forEach(r => {
        const sw = parseInt(r.swipes, 10) || 0;
        if ((r.type || 'REEL').toUpperCase() === 'POST') {
          postSwipes += sw;
        } else {
          reelSwipes += sw;
        }
      });
      plain.reelSwipes = reelSwipes;
      plain.postSwipes = postSwipes;
      plain.totalSwipes = reelSwipes + postSwipes;
      if (!plain.category && pb.category) plain.category = pb.category;
      if (!plain.website && pb.website) plain.website = pb.website;
      if (!plain.email && pb.email) plain.email = pb.email;
      plain.cleanBio = pb.bio || plain.bio || '';
      return plain;
    }));
    res.json(mapped);
  } catch (err) {
    console.error('Fetch users error:', err);
    res.status(500).json({ error: err.message || 'Failed to fetch users' });
  }
});

// Helper to query MyDD Point endpoints with form-url-encoded POST
function postMyDDEndpoint(urlStr, params, timeoutMs = 5000) {
  return new Promise((resolve) => {
    try {
      const data = new URLSearchParams(params).toString();
      const url = new URL(urlStr);
      const req = https.request({
        hostname: url.hostname,
        path: url.pathname,
        method: 'POST',
        headers: {
          'Content-Type': 'application/x-www-form-urlencoded',
          'Content-Length': Buffer.byteLength(data),
          'Accept': 'application/json'
        },
        timeout: timeoutMs
      }, (res) => {
        let body = '';
        res.on('data', chunk => body += chunk);
        res.on('end', () => {
          try {
            resolve(JSON.parse(body));
          } catch (_) {
            resolve(null);
          }
        });
      });
      req.on('error', () => resolve(null));
      req.on('timeout', () => { req.destroy(); resolve(null); });
      req.write(data);
      req.end();
    } catch (_) {
      resolve(null);
    }
  });
}

// GET /api/admin/mydd-branches — Fetch all available MyDD Point merchant branches & shop IDs
router.get(['/mydd-branches', '/mydd-shops'], requireAdmin, async (req, res) => {
  try {
    const coords = [
      { latitude: '51.5074', long: '-0.1278', offset: '0', count: '50' },
      { latitude: '13.0827', long: '80.2707', offset: '0', count: '50' }
    ];
    const baseUrls = [
      'https://dealdio.com/ddapp_v3_test/',
      'https://dealdio.com/ddapp_v3/',
      'https://www.dealdio.com/ddapp_v3/'
    ];
    const branchesMap = new Map();

    for (const c of coords) {
      for (const baseUrl of baseUrls) {
        const result = await postMyDDEndpoint(`${baseUrl}getAllMerchantsList`, c);
        if (result && result.response && Array.isArray(result.response.agentList) && result.response.agentList.length > 0) {
          result.response.agentList.forEach(a => {
            if (a && a.agentId) {
              const idStr = String(a.agentId).trim();
              if (!branchesMap.has(idStr)) {
                branchesMap.set(idStr, {
                  shopId: idStr,
                  shopName: a.agentCompanyName || a.agentName || `Store #${idStr}`,
                  category: a.categoryName || a.agentCategory || 'Restaurant & Food',
                  address: a.agentAddress || '',
                  location: a.agentAddress ? a.agentAddress.split(',').slice(-2).join(', ').trim() : 'London',
                  phone: a.agentMobile || '',
                  email: a.agentEmail || '',
                  website: a.agentURL || '',
                  userPhoto: a.agentImage || '',
                  latitude: parseFloat(a.agentLatitude) || (c.latitude === '13.0827' ? 13.0827 : 51.5074),
                  longitude: parseFloat(a.agentLongitude) || (c.long === '80.2707' ? 80.2707 : -0.1278),
                  ddPointsEnabled: a.ddPointsEnabled === 1 || a.ddPointsEnabled === '1'
                });
              }
            }
          });
          break; // successfully fetched for this coordinate
        }
      }
    }

    // Also fallback / supplement with searchMerchants
    if (branchesMap.size < 10) {
      for (const c of coords) {
        for (const baseUrl of baseUrls) {
          const result = await postMyDDEndpoint(`${baseUrl}searchMerchants`, { latitude: c.latitude, long: c.long });
          if (result && result.response && Array.isArray(result.response.agentList)) {
            result.response.agentList.forEach(a => {
              if (a && a.agentId) {
                const idStr = String(a.agentId).trim();
                if (!branchesMap.has(idStr)) {
                  branchesMap.set(idStr, {
                    shopId: idStr,
                    shopName: a.agentCompanyName || a.agentName || `Store #${idStr}`,
                    category: 'Restaurant & Food',
                    address: a.agentAddress || '',
                    location: a.agentAddress ? a.agentAddress.split(',').slice(-2).join(', ').trim() : 'London',
                    phone: a.agentMobile || '',
                    email: a.agentEmail || '',
                    website: a.agentURL || '',
                    userPhoto: a.agentImage || '',
                    latitude: parseFloat(a.agentLatitude) || 51.5074,
                    longitude: parseFloat(a.agentLongitude) || -0.1278
                  });
                }
              }
            });
            break;
          }
        }
      }
    }

    const branches = Array.from(branchesMap.values()).sort((a, b) => a.shopName.localeCompare(b.shopName));
    res.json({ success: true, count: branches.length, branches });
  } catch (err) {
    console.error('Fetch MyDD branches error:', err);
    res.status(500).json({ error: err.message || 'Failed to fetch MyDD branches' });
  }
});

// POST /api/admin/create-shopowner (and /users, /merchants aliases) — Create a shopowner account with full profile details
router.post(['/create-shopowner', '/users', '/merchants'], requireAdmin, async (req, res) => {
  try {
    const {
      shopId,
      isRewardEnabled,
      username,
      email,
      password,
      phoneNumber,
      category,
      bio,
      location,
      address,
      website,
      openingHours,
      status,
      isVerified,
      coverImage,
      userPhoto,
      latitude,
      longitude
    } = req.body;

    if (!email || !username) {
      return res.status(400).json({ error: 'Shop Name and email are required' });
    }

    const cleanUsername = username.trim();
    const cleanEmail = email.trim();
    const cleanWebsite = (website || '').trim();
    const cleanCategory = (category || 'Restaurant & Food').trim();
    const cleanCover = (coverImage || '').trim();

    const finalBio = syncBioMetadata(bio || '', {
      category: cleanCategory,
      website: cleanWebsite,
      email: cleanEmail,
      coverImage: cleanCover
    });

    // Check if email already exists; if so, update/upgrade to shopowner seamlessly
    const existing = await User.findOne({ where: { email: cleanEmail } });
    if (existing) {
      existing.username = cleanUsername;
      if (password && password.trim()) existing.password = password.trim();
      existing.phoneNumber = phoneNumber ? phoneNumber.trim() : (existing.phoneNumber || '');
      existing.role = 'shopowner';
      if (shopId !== undefined) existing.shopId = shopId ? String(shopId).trim() : null;
      if (isRewardEnabled !== undefined) existing.isRewardEnabled = !!isRewardEnabled;
      existing.category = cleanCategory;
      existing.bio = finalBio;
      existing.location = location || existing.location || '';
      existing.address = address || existing.address || '';
      existing.website = cleanWebsite;
      existing.openingHours = openingHours || existing.openingHours || 'Mon - Sun: 10:00 AM - 11:00 PM';
      existing.status = status || existing.status || 'active';
      if (isVerified !== undefined) existing.isVerified = !!isVerified;
      if (coverImage !== undefined) {
        existing.coverImage = cleanCover;
        existing.cover = cleanCover;
      }
      if (userPhoto !== undefined) existing.userPhoto = (userPhoto || '').trim();
      if (latitude !== undefined) existing.latitude = latitude;
      if (longitude !== undefined) existing.longitude = longitude;
      await existing.save();
      return res.json({ message: 'Shop created successfully', user: existing });
    }

    const shopOwner = await User.create({
      shopId: shopId ? String(shopId).trim() : null,
      isRewardEnabled: isRewardEnabled !== undefined ? !!isRewardEnabled : true,
      username: cleanUsername,
      email: cleanEmail,
      password: password || '123456',
      phoneNumber: phoneNumber ? phoneNumber.trim() : '',
      role: 'shopowner',
      category: cleanCategory,
      bio: finalBio,
      location: location || '',
      address: address || '',
      website: cleanWebsite,
      openingHours: openingHours || 'Mon - Sun: 10:00 AM - 11:00 PM',
      status: status || 'active',
      isVerified: !!isVerified,
      coverImage: cleanCover,
      cover: cleanCover,
      userPhoto: (userPhoto || '').trim(),
      latitude: latitude !== undefined ? latitude : 51.5074,
      longitude: longitude !== undefined ? longitude : -0.1278
    });

    res.json({ message: 'Shop created successfully', user: shopOwner });
  } catch (err) {
    console.error('Create shopowner error:', err);
    res.status(500).json({ error: err.message || 'Failed to create shop owner' });
  }
});

// GET /api/admin/dashboard-stats — Dashboard statistics
router.get('/dashboard-stats', requireAdmin, async (req, res) => {
  try {
    const totalUsers = await User.count();
    const allReels = await Reel.findAll({
      attributes: ['id', 'type', 'swipes', 'views']
    }).catch(() => []);
    let reelSwipes = 0;
    let postSwipes = 0;
    allReels.forEach(r => {
      const sw = parseInt(r.swipes, 10) || 0;
      if ((r.type || 'REEL').toUpperCase() === 'POST') {
        postSwipes += sw;
      } else {
        reelSwipes += sw;
      }
    });
    res.json({
      totalUsers,
      reelSwipes,
      postSwipes,
      totalSwipes: reelSwipes + postSwipes
    });
  } catch (err) {
    console.error('Dashboard stats error:', err);
    res.status(500).json({ error: err.message || 'Failed to fetch stats' });
  }
});

// DELETE /api/admin/merchants/:id & /api/admin/users/:id — Delete a shop/user account with full cascade
const handleDeleteShopOrUser = async (req, res) => {
  try {
    const user = await User.findByPk(req.params.id);
    if (!user) return res.status(404).json({ error: 'Shop/User account not found' });

    const userId = user.id;
    const username = user.username;

    // 1. Clean up followers / following associations
    if (Follower) {
      await Follower.destroy({
        where: { [Op.or]: [{ followerId: userId }, { followingId: userId }] }
      }).catch((e) => console.warn('Follower cleanup error:', e.message));
    }

    // 2. Clean up user reels, posts, likes and comments
    try {
      const ReelLike = require('../models/ReelLike');
      const ReelComment = require('../models/ReelComment');
      if (ReelLike) await ReelLike.destroy({ where: { userId } }).catch(() => {});
      if (ReelComment) await ReelComment.destroy({ where: { userId } }).catch(() => {});

      // Find and delete all content posted by this shop/user
      const userReels = await Reel.findAll({
        where: {
          [Op.or]: [
            { userId },
            sequelize.where(sequelize.fn('LOWER', sequelize.fn('TRIM', sequelize.col('username'))), username.trim().toLowerCase())
          ]
        },
        attributes: ['id']
      }).catch(() => []);

      const userReelIds = userReels.map(r => r.id);
      if (userReelIds.length > 0) {
        if (ReelLike) await ReelLike.destroy({ where: { reel_id: { [Op.in]: userReelIds } } }).catch(() => {});
        if (ReelComment) await ReelComment.destroy({ where: { reel_id: { [Op.in]: userReelIds } } }).catch(() => {});
        await Reel.destroy({ where: { id: { [Op.in]: userReelIds } } }).catch(() => {});
      }
    } catch (e) {
      console.warn('Reel cleanup error:', e.message);
    }

    await user.destroy();
    console.log(`Shop/User ID ${userId} (${username}) deleted successfully by admin`);
    res.json({ message: 'Shop deleted successfully', userId, username });
  } catch (err) {
    console.error('Delete shop error:', err);
    res.status(500).json({ error: 'Failed to delete shop', details: err.message });
  }
};

router.delete('/users/:id', requireAdmin, handleDeleteShopOrUser);
router.delete('/merchants/:id', requireAdmin, handleDeleteShopOrUser);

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

function parseBioMetadata(rawBio) {
  if (!rawBio) return { bio: '', category: '', website: '', email: '', coverImage: '' };
  let bio = rawBio;
  let category = '';
  let website = '';
  let email = '';
  let coverImage = '';

  const extractMarkerVal = (text, markers) => {
    for (const m of markers) {
      const idx = text.indexOf(m);
      if (idx >= 0) {
        const start = idx + m.length;
        let end = text.indexOf('\n', start);
        if (end < 0) end = text.length;
        const val = text.substring(start, end).trim();
        if (val) return val;
      }
    }
    return '';
  };

  const catMarkers = ['[CAT]', '§CAT§', '||CAT||', ' CAT '];
  const webMarkers = ['[WEB]', '§WEB§', '||WEB||', ' WEB '];
  const emaMarkers = ['[EMA]', '§EMA§', '||EMA||', ' EMA '];
  const covMarkers = ['[COV]', '§COV§', '||COV||', ' COV '];

  let firstDelimIdx = rawBio.length;
  for (const markers of [catMarkers, webMarkers, emaMarkers, covMarkers]) {
    for (const m of markers) {
      const idx = rawBio.indexOf(m);
      if (idx >= 0 && idx < firstDelimIdx) {
        firstDelimIdx = idx;
      }
    }
  }

  bio = rawBio.substring(0, firstDelimIdx).trim();
  category = extractMarkerVal(rawBio, catMarkers);
  website = extractMarkerVal(rawBio, webMarkers);
  email = extractMarkerVal(rawBio, emaMarkers);
  coverImage = extractMarkerVal(rawBio, covMarkers);

  return { bio, category, website, email, coverImage };
}

function syncBioMetadata(currentBio, { category, website, email, coverImage }) {
  const pb = parseBioMetadata(currentBio || '');
  const cleanBio = pb.bio;
  const finalCat = category !== undefined ? (category ? String(category).trim() : '') : pb.category;
  const finalWeb = website !== undefined ? (website ? String(website).trim() : '') : pb.website;
  const finalEma = email !== undefined ? (email ? String(email).trim() : '') : pb.email;
  const finalCov = coverImage !== undefined ? (coverImage ? String(coverImage).trim() : '') : pb.coverImage;

  let newBio = cleanBio;
  if (finalCat) newBio += `\n§CAT§${finalCat}`;
  if (finalWeb) newBio += `\n§WEB§${finalWeb}`;
  if (finalEma) newBio += `\n§EMA§${finalEma}`;
  if (finalCov) newBio += `\n§COV§${finalCov}`;
  return newBio;
}

// GET /api/admin/merchants/:id — Full Merchant Details & Content
router.get('/merchants/:id', requireAdmin, async (req, res) => {
  try {
    const merchantId = req.params.id;
    const user = await User.findByPk(merchantId);
    if (!user) return res.status(404).json({ error: 'Merchant account not found' });

    // Fetch posts and reels belonging to this merchant
    const content = await Reel.findAll({
      where: {
        [Op.or]: [
          { userId: user.id },
          sequelize.where(sequelize.fn('LOWER', sequelize.fn('TRIM', sequelize.col('username'))), user.username.trim().toLowerCase())
        ]
      },
      order: [['created_at', 'DESC']]
    });

    const reelIds = content.map(c => c.id);

    // Compute exact like counts per content item from ReelLike
    let likeCountMap = {};
    if (reelIds.length > 0) {
      const likeCounts = await ReelLike.findAll({
        attributes: ['reel_id', [sequelize.fn('COUNT', sequelize.col('id')), 'count']],
        where: { reel_id: { [Op.in]: reelIds } },
        group: ['reel_id'],
        raw: true
      }).catch(() => []);
      likeCounts.forEach(lc => {
        likeCountMap[lc.reel_id] = parseInt(lc.count, 10) || 0;
      });
    }

    // Compute exact comment counts per content item from ReelComment
    let commentCountMap = {};
    if (reelIds.length > 0) {
      const commentCounts = await ReelComment.findAll({
        attributes: ['reel_id', [sequelize.fn('COUNT', sequelize.col('id')), 'count']],
        where: { reel_id: { [Op.in]: reelIds } },
        group: ['reel_id'],
        raw: true
      }).catch(() => []);
      commentCounts.forEach(cc => {
        commentCountMap[cc.reel_id] = parseInt(cc.count, 10) || 0;
      });
    }

    // Fetch per-reel swiped users from reel_swipes
    let swipesByReelMap = {};
    if (reelIds.length > 0) {
      try {
        const [swipeRows] = await sequelize.query(`
          SELECT rs.id, rs.reel_id AS reelId, rs.user_key AS userKey, rs.username,
                 rs.user_photo AS userPhoto, rs.swipe_count AS swipeCount,
                 rs.deal_swipe_count AS dealSwipeCount, rs.updated_at AS updatedAt,
                 u.id AS userId, u.email AS userEmail, u.phoneNumber AS userPhone,
                 u.userPhoto AS dbUserPhoto, u.username AS dbUsername
          FROM reel_swipes rs
          LEFT JOIN reels_users u ON LOWER(TRIM(u.username)) = rs.user_key OR LOWER(TRIM(u.email)) = rs.user_key
          WHERE rs.reel_id IN (:reelIds)
          ORDER BY rs.updated_at DESC
        `, { replacements: { reelIds } });
        (swipeRows || []).forEach(row => {
          const rid = row.reelId;
          if (!swipesByReelMap[rid]) swipesByReelMap[rid] = [];
          swipesByReelMap[rid].push({
            id: row.id,
            userId: row.userId || null,
            userKey: row.userKey || '',
            username: row.dbUsername || row.username || row.userKey || 'User',
            email: row.userEmail || (row.userKey && row.userKey.includes('@') ? row.userKey : ''),
            phoneNumber: row.userPhone || '',
            userPhoto: row.dbUserPhoto || row.userPhoto || '',
            swipeCount: parseInt(row.swipeCount, 10) || 1,
            dealSwipeCount: parseInt(row.dealSwipeCount, 10) || 0,
            updatedAt: row.updatedAt
          });
        });
      } catch (_) {}
    }

    // Map content items with accurate counts
    const contentWithCounts = content.map(item => {
      const plain = item.toJSON();
      const exactLikes = likeCountMap[item.id] !== undefined ? likeCountMap[item.id] : (parseInt(item.likes, 10) || 0);
      const exactComments = commentCountMap[item.id] !== undefined ? commentCountMap[item.id] : (parseInt(item.comments, 10) || 0);
      const exactShares = parseInt(item.shares, 10) || 0;
      const swipedUsersList = swipesByReelMap[item.id] || [];
      const sumUserSwipes = swipedUsersList.reduce((acc, u) => acc + (parseInt(u.swipeCount, 10) || 0), 0);
      const exactSwipes = Math.max(parseInt(item.swipes, 10) || 0, sumUserSwipes);
      return {
        ...plain,
        likesCount: exactLikes,
        commentsCount: exactComments,
        sharesCount: exactShares,
        swipesCount: exactSwipes,
        uniqueSwipedUsersCount: swipedUsersList.length,
        swipedUsers: swipedUsersList
      };
    });

    const posts = contentWithCounts.filter(c => c.type === 'POST');
    const reels = contentWithCounts.filter(c => c.type === 'REEL');

    // Followers count & list
    const followerRecords = await Follower.findAll({
      where: { followingId: user.id }
    });
    const followerIds = followerRecords.map(f => f.followerId);
    let followersList = [];
    if (followerIds.length > 0) {
      followersList = await User.findAll({
        where: { id: { [Op.in]: followerIds } },
        attributes: ['id', 'username', 'email', 'userPhoto', 'created_at']
      });
    }

    const followingCount = await Follower.count({
      where: { followerId: user.id }
    }).catch(() => 0);

    // Calculate accurate aggregate engagement
    let totalLikes = 0;
    let totalComments = 0;
    let totalShares = 0;
    let reelSwipes = 0;
    let postSwipes = 0;
    contentWithCounts.forEach(item => {
      totalLikes += item.likesCount;
      totalComments += item.commentsCount;
      totalShares += item.sharesCount;
      if (item.type === 'POST') {
        postSwipes += item.swipesCount || 0;
      } else {
        reelSwipes += item.swipesCount || 0;
      }
    });
    const totalSwipes = reelSwipes + postSwipes;

    // Content lookup map for recent comments
    const contentMap = {};
    contentWithCounts.forEach(c => { contentMap[c.id] = c; });

    // Recent comments across merchant's content with parent content info
    let recentComments = [];
    if (reelIds.length > 0) {
      const rawComments = await ReelComment.findAll({
        where: { reel_id: { [Op.in]: reelIds } },
        order: [['created_at', 'DESC']],
        limit: 50
      }).catch(() => []);
      recentComments = rawComments.map(rc => {
        const plain = rc.toJSON();
        return {
          ...plain,
          content: contentMap[plain.reel_id] || null
        };
      });
    }

    const merchantData = user.toJSON();
    const pb = parseBioMetadata(merchantData.bio || '');
    if (!merchantData.coverImage && merchantData.cover) merchantData.coverImage = merchantData.cover;
    if (!merchantData.coverImage && pb.coverImage) merchantData.coverImage = pb.coverImage;
    if (!merchantData.coverImage && contentWithCounts.length > 0) {
      const withThumb = contentWithCounts.find(c => c.imageUrl && c.imageUrl.startsWith('http'));
      if (withThumb) {
        merchantData.coverImage = withThumb.imageUrl;
        merchantData.cover = withThumb.imageUrl;
      }
    }
    if (!merchantData.category && pb.category) merchantData.category = pb.category;
    if (!merchantData.website && pb.website) merchantData.website = pb.website;
    if (!merchantData.email && pb.email) merchantData.email = pb.email;
    merchantData.cleanBio = pb.bio || merchantData.bio || '';

    res.json({
      merchant: merchantData,
      stats: {
        followersCount: followerRecords.length,
        followingCount,
        postsCount: posts.length,
        reelsCount: reels.length,
        totalLikes,
        totalComments,
        totalShares,
        reelSwipes,
        postSwipes,
        totalSwipes
      },
      posts,
      reels,
      followers: followersList,
      recentComments
    });
  } catch (err) {
    console.error('Fetch merchant details error:', err);
    res.status(500).json({ error: 'Failed to fetch merchant details', details: err.message });
  }
});

// PUT /api/admin/merchants/:id — Update complete shop profile
router.put('/merchants/:id', requireAdmin, async (req, res) => {
  try {
    const user = await User.findByPk(req.params.id);
    if (!user) return res.status(404).json({ error: 'Merchant not found' });

    const {
      shopId,
      isRewardEnabled,
      username,
      email,
      password,
      phoneNumber,
      bio,
      category,
      website,
      userPhoto,
      coverImage,
      address,
      location,
      latitude,
      longitude,
      openingHours,
      status,
      isVerified
    } = req.body;

    const oldUsername = (user.username || '').trim();

    if (shopId !== undefined) user.shopId = shopId ? String(shopId).trim() : null;
    if (isRewardEnabled !== undefined) user.isRewardEnabled = !!isRewardEnabled;
    if (username !== undefined) user.username = (username || '').trim();
    if (email !== undefined) user.email = (email || '').trim();
    if (password && typeof password === 'string' && password.trim().length > 0) {
      user.password = password.trim();
    }
    if (phoneNumber !== undefined) user.phoneNumber = (phoneNumber || '').trim();
    if (bio !== undefined) user.bio = bio;
    if (category !== undefined) user.category = (category || '').trim();
    if (website !== undefined) user.website = (website || '').trim();
    if (userPhoto !== undefined) user.userPhoto = (userPhoto || '').trim();
    if (coverImage !== undefined) {
      user.coverImage = (coverImage || '').trim();
      user.cover = (coverImage || '').trim();
    }
    if (address !== undefined) user.address = address;
    if (location !== undefined) user.location = location;
    if (latitude !== undefined) user.latitude = latitude;
    if (longitude !== undefined) user.longitude = longitude;
    if (openingHours !== undefined) user.openingHours = openingHours;
    if (isVerified !== undefined) user.isVerified = isVerified;
    if (status !== undefined) {
      const effectiveStatus = status.toString().toLowerCase().trim();
      if (['active', 'suspended', 'deactivated'].includes(effectiveStatus)) {
        user.status = effectiveStatus;
        if (effectiveStatus === 'active') {
          user.statusReason = null;
        } else if (req.body.reason !== undefined || req.body.statusReason !== undefined) {
          user.statusReason = (req.body.reason || req.body.statusReason || '').toString().trim() || null;
        }
        user.statusUpdatedAt = new Date();
        user.statusUpdatedBy = req.admin?.username || 'admin';
      }
    }

    // Keep user.bio synchronized with Flutter-compatible metadata tags
    user.bio = syncBioMetadata(user.bio, {
      category: user.category,
      website: user.website,
      email: user.email,
      coverImage: user.coverImage
    });

    await user.save();

    if (status !== undefined) {
      try {
        const authRoutes = require('./authRoutes');
        if (authRoutes.broadcastRealtimeEvent) {
          authRoutes.broadcastRealtimeEvent('account_status_changed', {
            shopId: user.id,
            userId: user.id,
            username: user.username,
            status: user.status,
            reason: user.statusReason || null,
            updatedAt: user.statusUpdatedAt,
            updatedBy: user.statusUpdatedBy
          });
          authRoutes.broadcastRealtimeEvent('shop_status_changed', {
            shopId: user.id,
            userId: user.id,
            username: user.username,
            status: user.status
          });
        }
      } catch (_) {}
    }

    // If username or userPhoto updated, propagate to associated reels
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

    res.json({ message: 'Merchant profile updated successfully', merchant: user });
  } catch (err) {
    console.error('Update merchant error:', err);
    res.status(500).json({ error: 'Failed to update merchant', details: err.message });
  }
});

// PUT /api/admin/merchants/:id/toggle-rewards — Toggle Loyalty Rewards enabled/disabled
router.put('/merchants/:id/toggle-rewards', requireAdmin, async (req, res) => {
  try {
    const user = await User.findByPk(req.params.id);
    if (!user) return res.status(404).json({ error: 'Shop/Merchant not found' });
    user.isRewardEnabled = user.isRewardEnabled === false ? true : false;
    await user.save();
    res.json({
      success: true,
      id: user.id,
      isRewardEnabled: user.isRewardEnabled,
      message: `Rewards ${user.isRewardEnabled ? 'enabled' : 'disabled'} for ${user.username}`
    });
  } catch (err) {
    console.error('Toggle rewards error:', err);
    res.status(500).json({ error: 'Failed to toggle rewards' });
  }
});

// PUT /api/admin/merchants/:id/status & /api/admin/users/:id/status — Activate, suspend, or deactivate merchant/user account
router.put(['/merchants/:id/status', '/users/:id/status'], requireAdmin, async (req, res) => {
  try {
    const user = await User.findByPk(req.params.id);
    if (!user) return res.status(404).json({ error: 'Shop/User account not found' });

    const { status, reason, statusReason } = req.body;
    const effectiveStatus = (status || '').toString().toLowerCase().trim();
    if (!effectiveStatus || !['active', 'suspended', 'deactivated'].includes(effectiveStatus)) {
      return res.status(400).json({ error: 'Invalid status. Must be active, suspended, or deactivated' });
    }

    user.status = effectiveStatus;
    if (effectiveStatus === 'active') {
      user.statusReason = null;
    } else {
      const finalReason = (reason || statusReason || '').toString().trim();
      user.statusReason = finalReason || user.statusReason || null;
    }
    user.statusUpdatedAt = new Date();
    user.statusUpdatedBy = req.admin?.username || 'admin';
    await user.save();

    // 1. Broadcast SSE event to all connected clients (affected shop + all user apps)
    try {
      const authRoutes = require('./authRoutes');
      if (authRoutes.broadcastRealtimeEvent) {
        authRoutes.broadcastRealtimeEvent('account_status_changed', {
          shopId: user.id,
          userId: user.id,
          username: user.username,
          status: effectiveStatus,
          reason: user.statusReason || null,
          updatedAt: user.statusUpdatedAt,
          updatedBy: user.statusUpdatedBy
        });
        authRoutes.broadcastRealtimeEvent('shop_status_changed', {
          shopId: user.id,
          userId: user.id,
          username: user.username,
          status: effectiveStatus
        });
      }
    } catch (e) {
      console.warn('Realtime event broadcast error:', e.message);
    }

    // 2. Send FCM High-Priority Data Push directly to shop owner device
    try {
      const admin = require('firebase-admin');
      if (admin.apps.length && user.fcmToken) {
        await admin.messaging().send({
          token: user.fcmToken,
          data: {
            type: 'SHOP_STATUS_CHANGED',
            status: effectiveStatus,
            reason: user.statusReason || '',
            shopId: String(user.id),
            username: user.username
          },
          android: {
            priority: 'high'
          }
        }).catch(fcmErr => console.warn('FCM status change push error:', fcmErr.message));
      }
    } catch (_) {}

    res.json({
      success: true,
      message: effectiveStatus === 'active'
        ? 'Account successfully activated'
        : `Account status changed to ${effectiveStatus}`,
      user: {
        id: user.id,
        username: user.username,
        email: user.email,
        role: user.role,
        status: user.status,
        statusReason: user.statusReason,
        statusUpdatedAt: user.statusUpdatedAt,
        statusUpdatedBy: user.statusUpdatedBy
      }
    });
  } catch (err) {
    console.error('Update account status error:', err);
    res.status(500).json({ error: 'Failed to update account status', details: err.message });
  }
});

// POST /api/admin/merchants/:id/content — Publish new post or reel for this merchant
router.post('/merchants/:id/content', requireAdmin, async (req, res) => {
  try {
    const user = await User.findByPk(req.params.id);
    if (!user) return res.status(404).json({ error: 'Merchant not found' });

    const {
      type, // 'REEL' or 'POST'
      videoUrl,
      imageUrl,
      caption,
      musicName,
      audioUrl,
      location,
      isPublished,
      status
    } = req.body;

    const contentType = (type && type.toUpperCase() === 'POST') ? 'POST' : 'REEL';
    const isPub = isPublished !== false;
    const adminPub = req.body.adminPublished !== undefined ? !!req.body.adminPublished : isPub;
    const shopPub = req.body.shopPublished !== undefined ? !!req.body.shopPublished : true;
    const finalIsPublished = adminPub && shopPub;
    const initialStatus = !adminPub ? 'unpublished_by_admin' : (!shopPub ? 'unpublished_by_shop' : 'published');

    const newContent = await Reel.create({
      userId: user.id,
      username: user.username,
      userPhoto: user.userPhoto || '',
      type: contentType,
      videoUrl: videoUrl || (contentType === 'REEL' ? 'https://commondatastorage.googleapis.com/gtv-videos-bucket/sample/BigBuckBunny.mp4' : null),
      imageUrl: imageUrl || null,
      caption: caption || '',
      musicName: musicName || 'Original Audio',
      audioUrl: audioUrl || null,
      location: location || user.location || '',
      adminPublished: adminPub,
      shopPublished: shopPub,
      isPublished: finalIsPublished,
      status: initialStatus,
      unpublishedReason: !adminPub ? (req.body.reason || 'Unpublished by Admin') : null,
      unpublishedAt: !adminPub ? new Date() : null,
      likes: '0',
      comments: '0',
      shares: '0',
      views: '0'
    });

    res.json({ message: 'Content created successfully', content: newContent });
  } catch (err) {
    console.error('Create content error:', err);
    res.status(500).json({ error: 'Failed to create content', details: err.message });
  }
});

// PUT /api/admin/content/:id/publish-status — Admin publish/unpublish toggle
router.put('/content/:id/publish-status', requireAdmin, async (req, res) => {
  try {
    const reel = await Reel.findByPk(req.params.id);
    if (!reel) return res.status(404).json({ error: 'Content item not found' });

    let targetAdminPub;
    if (req.body.adminPublished !== undefined) {
      targetAdminPub = !!req.body.adminPublished;
    } else if (req.body.isPublished !== undefined) {
      targetAdminPub = !!req.body.isPublished;
    } else {
      targetAdminPub = !reel.adminPublished;
    }

    reel.adminPublished = targetAdminPub;
    if (!targetAdminPub) {
      reel.unpublishedReason = req.body.reason || 'Unpublished by Admin';
      reel.unpublishedAt = new Date();
    } else {
      reel.unpublishedReason = null;
      reel.unpublishedAt = null;
    }

    reel.isPublished = !!(reel.adminPublished && reel.shopPublished);
    reel.status = !reel.adminPublished ? 'unpublished_by_admin' : (!reel.shopPublished ? 'unpublished_by_shop' : 'published');

    await reel.save();

    res.json({
      message: targetAdminPub ? 'Content published by Admin' : 'Content unpublished by Admin',
      content: reel
    });
  } catch (err) {
    console.error('Admin publish-status error:', err);
    res.status(500).json({ error: 'Failed to update publish status', details: err.message });
  }
});

// PUT /api/admin/content/:id — Edit post/reel captions, thumbnail, video, and visibility
router.put('/content/:id', requireAdmin, async (req, res) => {
  try {
    const reel = await Reel.findByPk(req.params.id);
    if (!reel) return res.status(404).json({ error: 'Content item not found' });

    const { caption, imageUrl, videoUrl, musicName, adminPublished, shopPublished, isPublished, status, type, location, reason } = req.body;

    if (caption !== undefined) reel.caption = caption;
    if (imageUrl !== undefined) reel.imageUrl = imageUrl;
    if (videoUrl !== undefined) reel.videoUrl = videoUrl;
    if (musicName !== undefined) reel.musicName = musicName;
    if (location !== undefined) reel.location = location;
    if (type !== undefined) reel.type = type;

    if (adminPublished !== undefined) {
      reel.adminPublished = !!adminPublished;
      if (!reel.adminPublished) {
        reel.unpublishedReason = reason || 'Unpublished by Admin';
        reel.unpublishedAt = new Date();
      } else {
        reel.unpublishedReason = null;
        reel.unpublishedAt = null;
      }
    } else if (isPublished !== undefined) {
      // Legacy fallback when admin passes isPublished
      reel.adminPublished = !!isPublished;
      if (!reel.adminPublished) {
        reel.unpublishedReason = reason || 'Unpublished by Admin';
        reel.unpublishedAt = new Date();
      } else {
        reel.unpublishedReason = null;
        reel.unpublishedAt = null;
      }
    }

    if (shopPublished !== undefined) {
      reel.shopPublished = !!shopPublished;
    }

    reel.isPublished = !!(reel.adminPublished && reel.shopPublished);
    reel.status = !reel.adminPublished ? 'unpublished_by_admin' : (!reel.shopPublished ? 'unpublished_by_shop' : (status || 'published'));

    await reel.save();
    res.json({ message: 'Content updated successfully', content: reel });
  } catch (err) {
    console.error('Update content error:', err);
    res.status(500).json({ error: 'Failed to update content', details: err.message });
  }
});

// DELETE /api/admin/content/:id — Delete post or reel
router.delete('/content/:id', requireAdmin, async (req, res) => {
  try {
    const reel = await Reel.findByPk(req.params.id);
    if (!reel) return res.status(404).json({ error: 'Content item not found' });

    await ReelLike.destroy({ where: { reel_id: reel.id } }).catch(() => {});
    await ReelComment.destroy({ where: { reel_id: reel.id } }).catch(() => {});
    await reel.destroy();

    res.json({ message: 'Content deleted successfully', id: req.params.id });
  } catch (err) {
    console.error('Delete content error:', err);
    res.status(500).json({ error: 'Failed to delete content', details: err.message });
  }
});

// GET /api/admin/content/:id — Get dedicated post or reel details with exact engagement counts
router.get('/content/:id', requireAdmin, async (req, res) => {
  try {
    const item = await Reel.findByPk(req.params.id);
    if (!item) return res.status(404).json({ error: 'Content item not found' });

    const likesCount = await ReelLike.count({ where: { reel_id: item.id } }).catch(() => 0);
    const commentsCount = await ReelComment.count({ where: { reel_id: item.id } }).catch(() => 0);
    const sharesCount = parseInt(item.shares, 10) || 0;

    res.json({
      content: {
        ...item.toJSON(),
        likesCount,
        commentsCount,
        sharesCount
      }
    });
  } catch (err) {
    console.error('Fetch content details error:', err);
    res.status(500).json({ error: 'Failed to fetch content details', details: err.message });
  }
});

// GET /api/admin/content/:id/likes — Paginated list of users who liked this specific post/reel
router.get('/content/:id/likes', requireAdmin, async (req, res) => {
  try {
    const contentId = req.params.id;
    const page = Math.max(1, parseInt(req.query.page, 10) || 1);
    const limit = Math.max(1, parseInt(req.query.limit, 10) || 20);
    const offset = (page - 1) * limit;

    const { count, rows } = await ReelLike.findAndCountAll({
      where: { reel_id: contentId },
      order: [['created_at', 'DESC']],
      limit,
      offset
    });

    const usernames = rows.map(r => r.username).filter(Boolean);
    let userMap = {};
    if (usernames.length > 0) {
      const users = await User.findAll({
        where: { username: { [Op.in]: usernames } },
        attributes: ['id', 'username', 'userPhoto', 'email', 'name']
      }).catch(() => []);
      users.forEach(u => {
        if (u.username) userMap[u.username.toLowerCase()] = u;
      });
    }

    const likes = rows.map(l => {
      const u = l.username ? userMap[l.username.toLowerCase()] : null;
      return {
        id: l.id,
        reel_id: l.reel_id,
        username: l.username,
        name: l.name || u?.name || l.username,
        userPhoto: l.userPhoto || u?.userPhoto || '',
        email: u?.email || '',
        created_at: l.created_at
      };
    });

    res.json({
      totalLikes: count,
      page,
      limit,
      totalPages: Math.ceil(count / limit) || 1,
      likes
    });
  } catch (err) {
    console.error('Fetch content likes error:', err);
    res.status(500).json({ error: 'Failed to fetch likes', details: err.message });
  }
});

// GET /api/admin/content/:id/comments — Paginated list of comments on this specific post/reel
router.get('/content/:id/comments', requireAdmin, async (req, res) => {
  try {
    const contentId = req.params.id;
    const page = Math.max(1, parseInt(req.query.page, 10) || 1);
    const limit = Math.max(1, parseInt(req.query.limit, 10) || 20);
    const offset = (page - 1) * limit;

    const { count, rows } = await ReelComment.findAndCountAll({
      where: { reel_id: contentId },
      order: [['created_at', 'DESC']],
      limit,
      offset
    });

    const usernames = rows.map(r => r.username).filter(Boolean);
    let userMap = {};
    if (usernames.length > 0) {
      const users = await User.findAll({
        where: { username: { [Op.in]: usernames } },
        attributes: ['id', 'username', 'userPhoto', 'email']
      }).catch(() => []);
      users.forEach(u => {
        if (u.username) userMap[u.username.toLowerCase()] = u;
      });
    }

    const comments = rows.map(c => {
      const u = c.username ? userMap[c.username.toLowerCase()] : null;
      return {
        id: c.id,
        reel_id: c.reel_id,
        parent_id: c.parent_id,
        username: c.username,
        name: c.name || u?.username || c.username,
        userPhoto: c.userPhoto || u?.userPhoto || '',
        commentText: c.commentText,
        likes: c.likes || 0,
        isAuthor: !!c.isAuthor,
        created_at: c.created_at
      };
    });

    res.json({
      totalComments: count,
      page,
      limit,
      totalPages: Math.ceil(count / limit) || 1,
      comments
    });
  } catch (err) {
    console.error('Fetch content comments error:', err);
    res.status(500).json({ error: 'Failed to fetch comments', details: err.message });
  }
});

// GET /api/admin/content/:id/swipes — Detailed list of users who swiped this specific post/reel
router.get('/content/:id/swipes', requireAdmin, async (req, res) => {
  try {
    const contentId = parseInt(req.params.id, 10) || 0;
    const reel = await Reel.findByPk(contentId);
    if (!reel) return res.status(404).json({ error: 'Content item not found' });

    const [rows] = await sequelize.query(`
      SELECT rs.id, rs.reel_id AS reelId, rs.user_key AS userKey, rs.username,
             rs.user_photo AS userPhoto, rs.swipe_count AS swipeCount,
             rs.deal_swipe_count AS dealSwipeCount, rs.updated_at AS updatedAt,
             u.id AS userId, u.email AS userEmail, u.phoneNumber AS userPhone,
             u.userPhoto AS dbUserPhoto, u.username AS dbUsername
      FROM reel_swipes rs
      LEFT JOIN reels_users u ON LOWER(TRIM(u.username)) = rs.user_key OR LOWER(TRIM(u.email)) = rs.user_key
      WHERE rs.reel_id = :reelId
      ORDER BY rs.updated_at DESC
    `, { replacements: { reelId: contentId } });

    const swipedUsers = (rows || []).map((row, idx) => ({
      id: row.id || idx + 1,
      userId: row.userId || null,
      userKey: row.userKey || '',
      username: row.dbUsername || row.username || row.userKey || 'User',
      email: row.userEmail || (row.userKey && row.userKey.includes('@') ? row.userKey : ''),
      phoneNumber: row.userPhone || '',
      userPhoto: row.dbUserPhoto || row.userPhoto || '',
      swipeCount: parseInt(row.swipeCount, 10) || 1,
      dealSwipeCount: parseInt(row.dealSwipeCount, 10) || 0,
      updatedAt: row.updatedAt
    }));

    const sumSwipes = swipedUsers.reduce((acc, u) => acc + (parseInt(u.swipeCount, 10) || 0), 0);
    const totalDealSwipes = swipedUsers.reduce((acc, u) => acc + (parseInt(u.dealSwipeCount, 10) || 0), 0);
    const totalSwipes = Math.max(parseInt(reel.swipes, 10) || 0, sumSwipes);

    res.json({
      totalSwipes,
      uniqueUsersCount: swipedUsers.length,
      totalDealSwipes,
      swipedUsers
    });
  } catch (err) {
    console.error('Fetch content swipes error:', err);
    res.status(500).json({ error: 'Failed to fetch swiped users', details: err.message });
  }
});

// GET /api/admin/merchants/:id/comments — Filterable & searchable comments across merchant content
router.get('/merchants/:id/comments', requireAdmin, async (req, res) => {
  try {
    const merchantId = req.params.id;
    const merchant = await User.findByPk(merchantId);
    if (!merchant) return res.status(404).json({ error: 'Merchant not found' });

    let contentWhere = {
      [Op.or]: [
        { userId: merchant.id },
        sequelize.where(sequelize.fn('LOWER', sequelize.fn('TRIM', sequelize.col('username'))), merchant.username.trim().toLowerCase())
      ]
    };
    if (req.query.type && req.query.type !== 'ALL') {
      contentWhere.type = req.query.type.toUpperCase();
    }

    const merchantContent = await Reel.findAll({
      where: contentWhere,
      attributes: ['id', 'type', 'caption', 'imageUrl', 'videoUrl', 'isPublished', 'status', 'created_at']
    });

    const contentMap = {};
    const reelIds = merchantContent.map(c => {
      contentMap[c.id] = c;
      return c.id;
    });

    if (reelIds.length === 0) {
      return res.json({ totalComments: 0, page: 1, limit: 20, totalPages: 1, comments: [] });
    }

    let commentWhere = {
      reel_id: { [Op.in]: reelIds }
    };

    if (req.query.search && req.query.search.trim()) {
      const q = `%${req.query.search.trim().toLowerCase()}%`;
      commentWhere[Op.or] = [
        sequelize.where(sequelize.fn('LOWER', sequelize.col('username')), { [Op.like]: q }),
        sequelize.where(sequelize.fn('LOWER', sequelize.col('commentText')), { [Op.like]: q })
      ];
    }

    const page = Math.max(1, parseInt(req.query.page, 10) || 1);
    const limit = Math.max(1, parseInt(req.query.limit, 10) || 20);
    const offset = (page - 1) * limit;

    const { count, rows } = await ReelComment.findAndCountAll({
      where: commentWhere,
      order: [['created_at', 'DESC']],
      limit,
      offset
    });

    const comments = rows.map(c => {
      const parentContent = contentMap[c.reel_id] || null;
      return {
        id: c.id,
        reel_id: c.reel_id,
        username: c.username,
        name: c.name || c.username,
        userPhoto: c.userPhoto || '',
        commentText: c.commentText,
        created_at: c.created_at,
        content: parentContent
      };
    });

    res.json({
      totalComments: count,
      page,
      limit,
      totalPages: Math.ceil(count / limit) || 1,
      comments
    });
  } catch (err) {
    console.error('Fetch merchant comments error:', err);
    res.status(500).json({ error: 'Failed to fetch merchant comments', details: err.message });
  }
});

// GET /api/admin/comments — List comments for moderation
router.get('/comments', requireAdmin, async (req, res) => {
  try {
    const comments = await ReelComment.findAll({
      order: [['created_at', 'DESC']],
      limit: 100
    });
    res.json(comments);
  } catch (err) {
    res.status(500).json({ error: 'Failed to fetch comments' });
  }
});

// DELETE /api/admin/comments/:id — Moderate / delete a comment
router.delete('/comments/:id', requireAdmin, async (req, res) => {
  try {
    const comment = await ReelComment.findByPk(req.params.id);
    if (!comment) return res.status(404).json({ error: 'Comment not found' });

    const reelId = comment.reel_id;
    await comment.destroy();

    const remaining = await ReelComment.count({ where: { reel_id: reelId } });
    await Reel.update({ comments: remaining.toString() }, { where: { id: reelId } }).catch(() => {});

    res.json({
      message: 'Comment deleted successfully',
      id: req.params.id,
      reel_id: reelId,
      remainingCount: remaining
    });
  } catch (err) {
    res.status(500).json({ error: 'Failed to delete comment' });
  }
});

// POST /api/admin/upload — Upload media file for admin panel
router.post('/upload', requireAdmin, express.json({ limit: '50mb' }), async (req, res) => {
  try {
    const { base64Data, fileName, mimeType } = req.body;
    if (!base64Data) {
      return res.status(400).json({ error: 'base64Data is required' });
    }

    const fs = require('fs');
    const path = require('path');
    const uploadsDir = path.join(__dirname, '..', 'uploads');
    if (!fs.existsSync(uploadsDir)) {
      fs.mkdirSync(uploadsDir, { recursive: true });
    }

    const cleanBase64 = base64Data.replace(/^data:([A-Za-z-+/0-9]+);base64,/, '');
    const buffer = Buffer.from(cleanBase64, 'base64');

    const ext = fileName ? path.extname(fileName) : (mimeType && mimeType.includes('png') ? '.png' : '.jpg');
    const savedName = `admin_${Date.now()}_${Math.floor(Math.random() * 10000)}${ext || '.jpg'}`;
    const filePath = path.join(uploadsDir, savedName);
    fs.writeFileSync(filePath, buffer);

    const protocol = req.secure || req.headers['x-forwarded-proto'] === 'https' ? 'https' : 'http';
    const host = req.get('host');
    const publicUrl = `${protocol}://${host}/uploads/${savedName}`;

    res.json({ status: 'success', url: publicUrl, fileName: savedName });
  } catch (err) {
    console.error('Admin upload error:', err);
    res.status(500).json({ error: 'Failed to upload media', details: err.message });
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
