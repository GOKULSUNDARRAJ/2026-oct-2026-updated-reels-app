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
    type: DataTypes.STRING(255),
    allowNull: true,
    defaultValue: 'Welcome to our restaurant profile!'
  },
  category: {
    type: DataTypes.STRING(100),
    allowNull: true,
    defaultValue: 'American - Chicken Burger'
  },
  website: {
    type: DataTypes.STRING(255),
    allowNull: true,
    defaultValue: 'www.mcdonalds.com'
  },
  userPhoto: {
    type: DataTypes.STRING(255),
    allowNull: true,
    defaultValue: 'https://images.unsplash.com/photo-1568901346375-23c9450c58cd?w=150'
  },
  fcmToken: {
    type: DataTypes.STRING(512),
    allowNull: true
  }
}, {
  tableName: 'reels_users',
  timestamps: true,
  createdAt: 'created_at',
  updatedAt: 'updated_at'
});

module.exports = User;
