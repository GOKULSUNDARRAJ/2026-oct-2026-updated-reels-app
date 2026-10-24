const sequelize = require('../config/database');
const User = require('./User');
const Follower = require('./Follower');
const Reel = require('./Reel');
const ChatMessage = require('./ChatMessage');

const ReelLike = require('./ReelLike');
const ReelComment = require('./ReelComment');

// Setup associations
User.belongsToMany(User, { as: 'Followers', through: Follower, foreignKey: 'followingId', otherKey: 'followerId' });
User.belongsToMany(User, { as: 'Following', through: Follower, foreignKey: 'followerId', otherKey: 'followingId' });

User.hasMany(Reel, { foreignKey: 'userId', as: 'reels' });
Reel.belongsTo(User, { foreignKey: 'userId', as: 'user' });

Reel.hasMany(ReelLike, { foreignKey: 'reel_id', as: 'reelLikes' });
ReelLike.belongsTo(Reel, { foreignKey: 'reel_id', as: 'reel' });

Reel.hasMany(ReelComment, { foreignKey: 'reel_id', as: 'reelComments' });
ReelComment.belongsTo(Reel, { foreignKey: 'reel_id', as: 'reel' });

module.exports = { sequelize, User, Follower, Reel, ChatMessage, ReelLike, ReelComment };
