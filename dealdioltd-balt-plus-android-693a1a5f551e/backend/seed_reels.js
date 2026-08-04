require('dotenv').config();
const { Reel } = require('./models');

async function seed() {
  try {
    // Clear existing reels first
    await Reel.destroy({ where: {}, truncate: true });
    console.log('Cleared existing reels.');

    // Seed new reels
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
    console.log('Successfully seeded 3 reels in the database!');
    process.exit(0);
  } catch (err) {
    console.error('Error seeding database:', err);
    process.exit(1);
  }
}

seed();
