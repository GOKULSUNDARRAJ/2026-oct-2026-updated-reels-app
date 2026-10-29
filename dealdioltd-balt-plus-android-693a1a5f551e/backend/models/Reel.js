const { DataTypes } = require('sequelize');
const sequelize = require('../config/database');

const Reel = sequelize.define('Reel', {
  id: {
    type: DataTypes.INTEGER,
    autoIncrement: true,
    primaryKey: true
  },
  type: {
    type: DataTypes.ENUM('REEL', 'POST'),
    allowNull: false,
    defaultValue: 'REEL'
  },
  videoUrl: {
    type: DataTypes.STRING(512),
    allowNull: true
  },
  imageUrl: {
    type: DataTypes.STRING(512),
    allowNull: true
  },
  username: {
    type: DataTypes.STRING(100),
    allowNull: true
  },
  caption: {
    type: DataTypes.TEXT,
    allowNull: true
  },
  musicName: {
    type: DataTypes.STRING(255),
    allowNull: true
  },
  audioUrl: {
    type: DataTypes.STRING(512),
    allowNull: true
  },
  audioPath: {
    type: DataTypes.STRING(512),
    allowNull: true
  },
  filterName: {
    type: DataTypes.STRING(100),
    allowNull: true
  },
  isMuted: {
    type: DataTypes.BOOLEAN,
    allowNull: false,
    defaultValue: false
  },
  likes: {
    type: DataTypes.STRING(20),
    allowNull: false,
    defaultValue: '0'
  },
  comments: {
    type: DataTypes.STRING(20),
    allowNull: false,
    defaultValue: '0'
  },
  shares: {
    type: DataTypes.STRING(20),
    allowNull: false,
    defaultValue: '0'
  },
  views: {
    type: DataTypes.STRING(20),
    allowNull: false,
    defaultValue: '0'
  },
  swipes: {
    type: DataTypes.STRING(20),
    allowNull: false,
    defaultValue: '0'
  },
  userPhoto: {
    type: DataTypes.STRING(512),
    allowNull: true
  },
  location: {
    type: DataTypes.STRING(255),
    allowNull: true
  },
  userId: {
    type: DataTypes.INTEGER,
    allowNull: true
  },
  isPublished: {
    type: DataTypes.BOOLEAN,
    allowNull: false,
    defaultValue: true
  },
  status: {
    type: DataTypes.STRING(50),
    allowNull: false,
    defaultValue: 'published'
  },
  adminPublished: {
    type: DataTypes.BOOLEAN,
    allowNull: false,
    defaultValue: true
  },
  shopPublished: {
    type: DataTypes.BOOLEAN,
    allowNull: false,
    defaultValue: true
  },
  unpublishedReason: {
    type: DataTypes.STRING(255),
    allowNull: true
  },
  unpublishedAt: {
    type: DataTypes.DATE,
    allowNull: true
  },
  comments_disabled: {
    type: DataTypes.BOOLEAN,
    allowNull: false,
    defaultValue: false
  },
  likes_disabled: {
    type: DataTypes.BOOLEAN,
    allowNull: false,
    defaultValue: false
  },
  shares_disabled: {
    type: DataTypes.BOOLEAN,
    allowNull: false,
    defaultValue: false
  }
}, {
  tableName: 'reels',
  timestamps: true,
  createdAt: 'created_at',
  updatedAt: 'updated_at',
  charset: 'utf8mb4',
  collate: 'utf8mb4_unicode_ci'
});

module.exports = Reel;
