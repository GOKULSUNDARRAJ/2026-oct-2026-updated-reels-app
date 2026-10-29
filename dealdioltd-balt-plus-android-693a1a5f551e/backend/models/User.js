const { DataTypes } = require('sequelize');
const sequelize = require('../config/database');

const User = sequelize.define('User', {
  id: {
    type: DataTypes.INTEGER,
    autoIncrement: true,
    primaryKey: true
  },
  firebaseUid: {
    type: DataTypes.STRING(128),
    allowNull: true,
    unique: true
  },
  username: {
    type: DataTypes.STRING(100),
    allowNull: false,
    defaultValue: ''
  },
  email: {
    type: DataTypes.STRING(150),
    allowNull: true,
    unique: true
  },
  phoneNumber: {
    type: DataTypes.STRING(20),
    allowNull: true
  },
  role: {
    type: DataTypes.ENUM('user', 'admin', 'shopowner'),
    allowNull: false,
    defaultValue: 'user'
  },
  password: {
    type: DataTypes.STRING(255),
    allowNull: true
  },
  bio: {
    type: DataTypes.TEXT,
    allowNull: true,
    defaultValue: ''
  },
  category: {
    type: DataTypes.STRING(100),
    allowNull: true,
    defaultValue: ''
  },
  website: {
    type: DataTypes.STRING(255),
    allowNull: true,
    defaultValue: ''
  },
  userPhoto: {
    type: DataTypes.TEXT,
    allowNull: true,
    defaultValue: ''
  },
  cover: {
    type: DataTypes.TEXT,
    allowNull: true
  },
  coverImage: {
    type: DataTypes.STRING(1024),
    allowNull: true,
    defaultValue: ''
  },
  address: {
    type: DataTypes.STRING(255),
    allowNull: true
  },
  location: {
    type: DataTypes.STRING(255),
    allowNull: true
  },
  latitude: {
    type: DataTypes.DOUBLE,
    allowNull: true
  },
  longitude: {
    type: DataTypes.DOUBLE,
    allowNull: true
  },
  openingHours: {
    type: DataTypes.TEXT,
    allowNull: true,
    defaultValue: 'Mon - Sun: 10:00 AM - 11:00 PM'
  },
  status: {
    type: DataTypes.STRING(50),
    allowNull: false,
    defaultValue: 'active'
  },
  statusReason: {
    type: DataTypes.TEXT,
    allowNull: true
  },
  statusUpdatedAt: {
    type: DataTypes.DATE,
    allowNull: true
  },
  statusUpdatedBy: {
    type: DataTypes.STRING(150),
    allowNull: true
  },
  isVerified: {
    type: DataTypes.BOOLEAN,
    allowNull: false,
    defaultValue: false
  },
  fcmToken: {
    type: DataTypes.STRING(512),
    allowNull: true
  },
  shopId: {
    type: DataTypes.STRING(100),
    allowNull: true,
    defaultValue: null
  },
  isRewardEnabled: {
    type: DataTypes.BOOLEAN,
    allowNull: false,
    defaultValue: true
  }
}, {
  tableName: 'reels_users',
  timestamps: true,
  createdAt: 'created_at',
  updatedAt: 'updated_at'
});

module.exports = User;
