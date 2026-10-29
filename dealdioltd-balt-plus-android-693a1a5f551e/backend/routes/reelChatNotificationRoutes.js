const express = require('express');
const fs = require('fs');
const path = require('path');
const { User, Reel, ReelComment, ReelLike, ChatMessage, sequelize } = require('../models');

module.exports = function registerReelChatNotificationRoutes(router) {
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

    const rawUser = ((req.body && (req.body.username || req.body.userKey || req.body.email)) || '').toString().trim().toLowerCase();
    if (rawUser) {
      await sequelize.query(`
        INSERT INTO user_reel_interactions (user_key, reel_id, shop_username, shared_count, impression_count, last_seen_at, updated_at)
        VALUES (:userKey, :reelId, :shopUsername, 1, 1, NOW(), NOW())
        ON DUPLICATE KEY UPDATE
          shared_count = shared_count + 1,
          shop_username = COALESCE(VALUES(shop_username), shop_username),
          last_seen_at = NOW(),
          updated_at = NOW()
      `, {
        replacements: {
          userKey: rawUser,
          reelId: parseInt(reel.id, 10) || 0,
          shopUsername: reel.username || null
        }
      }).catch(() => {});
    }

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

      if (targetUser && targetUser !== 'balt.user') {
        const likedFlag = isLikeAction ? 1 : (isUnlikeAction ? 0 : 1);
        await sequelize.query(`
          INSERT INTO user_reel_interactions (user_key, reel_id, shop_username, liked, impression_count, last_seen_at, updated_at)
          VALUES (:userKey, :reelId, :shopUsername, :likedFlag, 1, NOW(), NOW())
          ON DUPLICATE KEY UPDATE
            liked = :likedFlag,
            shop_username = COALESCE(VALUES(shop_username), shop_username),
            last_seen_at = NOW(),
            updated_at = NOW()
        `, {
          replacements: {
            userKey: targetUser.toString().trim().toLowerCase(),
            reelId: parseInt(reel.id, 10) || 0,
            shopUsername: reel.username || null,
            likedFlag
          }
        }).catch(() => {});
      }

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

        if (userKey && userKey !== 'guest') {
          await sequelize.query(`
            INSERT INTO user_reel_interactions (user_key, reel_id, shop_username, deal_claimed, impression_count, last_seen_at, updated_at)
            VALUES (:userKey, :reelId, :shopUsername, :dealInc, 1, NOW(), NOW())
            ON DUPLICATE KEY UPDATE
              deal_claimed = GREATEST(deal_claimed, :dealInc),
              impression_count = impression_count + 1,
              shop_username = COALESCE(VALUES(shop_username), shop_username),
              last_seen_at = NOW(),
              updated_at = NOW()
          `, {
            replacements: {
              userKey,
              reelId: parseInt(id, 10) || 0,
              shopUsername: reel.username || null,
              dealInc
            }
          }).catch(() => {});
        }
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
    if (reel.comments_disabled === true || reel.comments_disabled === 1 || reel.comments_disabled === '1' || reel.comments_disabled === 'true') {
      return res.status(403).json({ error: 'Comments are turned off for this post', comments_disabled: true });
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
        canSend: !currentUserIsShop,
        messageCount: 0
      });
    }

    const reqRow = rows[0];
    let canSend = false;
    if (reqRow.status === 'accepted') {
      canSend = true;
    } else if (reqRow.status === 'pending') {
      canSend = false;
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

    const { Sequelize } = require('sequelize');
    const [senderUser, receiverUser] = await Promise.all([
      User.findOne({ where: Sequelize.where(Sequelize.fn('LOWER', Sequelize.fn('TRIM', Sequelize.col('username'))), sLower) }),
      User.findOne({ where: Sequelize.where(Sequelize.fn('LOWER', Sequelize.fn('TRIM', Sequelize.col('username'))), rLower) })
    ]);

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
          requestStatus = 'pending';
          isNewRequest = true;
        } else {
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
            return res.status(403).json({
              error: 'Chat request pending acceptance. You can only send one message until the shop accepts.',
              code: 'REQUEST_PENDING',
              status: 'pending'
            });
          } else {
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

    await sequelize.query(`
      DELETE FROM chat_messages 
      WHERE (LOWER(TRIM(sender_username)) = :u1 AND LOWER(TRIM(receiver_username)) = :u2)
         OR (LOWER(TRIM(sender_username)) = :u2 AND LOWER(TRIM(receiver_username)) = :u1)
    `, {
      replacements: { u1: sLower, u2: rLower }
    });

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

    if (fromUser.toLowerCase() === toUser.toLowerCase()) {
      return res.json({ status: 'ignored', message: 'Self notifications are ignored' });
    }

    const notifType = (type || 'notification').toLowerCase().trim();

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
};
