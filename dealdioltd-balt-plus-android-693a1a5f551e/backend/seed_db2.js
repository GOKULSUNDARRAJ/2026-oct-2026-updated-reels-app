const { Sequelize, DataTypes } = require('sequelize');

const sequelize = new Sequelize(
  'defaultdb',
  'avnadmin',
  'AVNS_VXtQ3TfRVS_8uugWjuk',
  {
    host: 'mysql-11e08a86-gokulsundar4545-d8e6.a.aivencloud.com',
    port: 11934,
    dialect: 'mysql',
    dialectOptions: {
      ssl: {
        require: true,
        rejectUnauthorized: false
      }
    },
    logging: false,
  }
);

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
    defaultValue: false
  },
  likes: {
    type: DataTypes.STRING(50),
    defaultValue: '0'
  },
  comments: {
    type: DataTypes.STRING(50),
    defaultValue: '0'
  },
  shares: {
    type: DataTypes.STRING(50),
    defaultValue: '0'
  },
  userPhoto: {
    type: DataTypes.STRING(512),
    allowNull: true
  }
}, {
  tableName: 'Reels',
  timestamps: true,
  createdAt: 'created_at',
  updatedAt: 'updated_at'
});

async function run() {
  try {
    await sequelize.authenticate();
    console.log('Connected to mysql-11e08a86 successfully.');
    
    // Sync model/table
    await Reel.sync({ alter: true });
    
    // Clear old reels
    await Reel.destroy({ where: {}, truncate: true });
    console.log('Cleared existing reels.');

    // Seed sample reels
    const sampleReels = [
      {
        type: 'REEL',
        videoUrl: 'https://assets.mixkit.co/videos/preview/mixkit-girl-in-neon-sign-light-in-a-wet-street-40182-large.mp4',
        imageUrl: 'https://images.unsplash.com/photo-1511671782779-c97d3d27a1d4?w=500',
        username: 'Cyberpunk Cafe ⚡',
        caption: 'Enjoying the late night neon vibes! 🌌 #cyberpunk #aesthetic',
        musicName: 'Midnight Neon City Beats',
        audioUrl: 'https://www.soundhelix.com/examples/mp3/SoundHelix-Song-1.mp3',
        isMuted: false,
        likes: '124',
        comments: '18',
        shares: '9',
        userPhoto: 'https://res.cloudinary.com/ddpoints/f_auto,q_auto,w_100/empty_user.png'
      },
      {
        type: 'REEL',
        videoUrl: 'https://assets.mixkit.co/videos/preview/mixkit-mother-and-daughter-preparing-pizza-in-the-kitchen-40742-large.mp4',
        imageUrl: 'https://images.unsplash.com/photo-1546069901-ba9599a7e63c?w=500',
        username: 'Pizza Bistro 🍕',
        caption: 'Freshly baked artisanal pizzas right from the woodfired oven! 😋 #pizza #foodie',
        musicName: 'Italian Kitchen Acoustic Guitar',
        audioUrl: 'https://www.soundhelix.com/examples/mp3/SoundHelix-Song-2.mp3',
        isMuted: false,
        likes: '345',
        comments: '42',
        shares: '27',
        userPhoto: 'https://res.cloudinary.com/ddpoints/f_auto,q_auto,w_100/empty_user.png'
      },
      {
        type: 'REEL',
        videoUrl: 'https://assets.mixkit.co/videos/preview/mixkit-riding-a-motorcycle-on-the-highway-at-sunset-39870-large.mp4',
        imageUrl: 'https://images.unsplash.com/photo-1470071459604-3b5ec3a7fe05?w=500',
        username: 'Biker Vlogs 🏍️',
        caption: 'Chasing sunsets on the open road. Nothing beats this feeling. 🌅 #sunset #bikerlife',
        musicName: 'Summer Horizon Rock Ride',
        audioUrl: 'https://www.soundhelix.com/examples/mp3/SoundHelix-Song-3.mp3',
        isMuted: false,
        likes: '512',
        comments: '63',
        shares: '48',
        userPhoto: 'https://res.cloudinary.com/ddpoints/f_auto,q_auto,w_100/empty_user.png'
      }
    ];

    await Reel.bulkCreate(sampleReels);
    console.log('Seeded 3 reels successfully!');
    process.exit(0);
  } catch (err) {
    console.error('Error:', err);
    process.exit(1);
  }
}

run();
