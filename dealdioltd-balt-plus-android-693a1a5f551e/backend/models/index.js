const sequelize = require('../config/database');
const User = require('./User');
const Follower = require('./Follower');
const Reel = require('./Reel');
const ChatMessage = require('./ChatMessage');

// Setup associations
User.belongsToMany(User, { as: 'Followers', through: Follower, foreignKey: 'followingId', otherKey: 'followerId' });
User.belongsToMany(User, { as: 'Following', through: Follower, foreignKey: 'followerId', otherKey: 'followingId' });

module.exports = { sequelize, User, Follower, Reel, ChatMessage };
