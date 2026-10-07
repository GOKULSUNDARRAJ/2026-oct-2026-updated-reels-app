-- ========================================================
-- Aiven Database Backup: defaultdb
-- Service: mysql-11e08a86-gokulsundar4545-d8e6.a.aivencloud.com:11934
-- Export Date: 2026-10-07T06:49:52.998Z
-- ========================================================

SET FOREIGN_KEY_CHECKS = 0;

-- --------------------------------------------------------
-- Table structure for table `Reels`
-- --------------------------------------------------------
DROP TABLE IF EXISTS `Reels`;
CREATE TABLE "Reels" (
  "id" int NOT NULL AUTO_INCREMENT,
  "type" enum('REEL','POST') NOT NULL DEFAULT 'REEL',
  "videoUrl" varchar(512) DEFAULT NULL,
  "imageUrl" varchar(512) DEFAULT NULL,
  "username" varchar(100) DEFAULT NULL,
  "caption" text,
  "musicName" varchar(255) DEFAULT NULL,
  "audioUrl" varchar(512) DEFAULT NULL,
  "audioPath" varchar(512) DEFAULT NULL,
  "filterName" varchar(100) DEFAULT NULL,
  "isMuted" tinyint(1) DEFAULT '0',
  "likes" varchar(50) DEFAULT '0',
  "comments" varchar(50) DEFAULT '0',
  "shares" varchar(50) DEFAULT '0',
  "userPhoto" varchar(512) DEFAULT NULL,
  "created_at" datetime NOT NULL,
  "updated_at" datetime NOT NULL,
  PRIMARY KEY ("id")
);

-- --------------------------------------------------------
-- Table structure for table `advertisements`
-- --------------------------------------------------------
DROP TABLE IF EXISTS `advertisements`;
CREATE TABLE "advertisements" (
  "id" int NOT NULL AUTO_INCREMENT,
  "adTitle" varchar(255) NOT NULL,
  "adType" enum('audio','video') NOT NULL DEFAULT 'audio',
  "mediaUrl" varchar(255) NOT NULL,
  "imageUrl" varchar(255) DEFAULT NULL,
  "redirectUrl" varchar(255) DEFAULT NULL,
  "active" tinyint(1) DEFAULT '1',
  "createdAt" datetime NOT NULL,
  "updatedAt" datetime NOT NULL,
  PRIMARY KEY ("id")
);

-- Dumping data for table `advertisements` (2 rows)
INSERT INTO `advertisements` (`id`, `adTitle`, `adType`, `mediaUrl`, `imageUrl`, `redirectUrl`, `active`, `createdAt`, `updatedAt`) VALUES (1, 'Bustling Times Square with colorful billboards and diverse crowds', 'video', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_ads%2F1783594474813-561412876.mp4', '', NULL, 1, '2026-07-09 10:54:36', '2026-07-09 10:54:36');
INSERT INTO `advertisements` (`id`, `adTitle`, `adType`, `mediaUrl`, `imageUrl`, `redirectUrl`, `active`, `createdAt`, `updatedAt`) VALUES (2, ' leverage sensory storytelling by combining mouth-watering visual imagery with emotional or occasion-based marketing', 'video', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_ads%2F1783609405125-709681171.mp4', '', NULL, 1, '2026-07-09 15:03:32', '2026-07-09 15:03:32');

-- --------------------------------------------------------
-- Table structure for table `blends`
-- --------------------------------------------------------
DROP TABLE IF EXISTS `blends`;
CREATE TABLE "blends" (
  "id" int NOT NULL AUTO_INCREMENT,
  "user1Id" int NOT NULL,
  "user2Id" int DEFAULT NULL,
  "inviteCode" varchar(255) NOT NULL,
  "status" enum('pending','accepted') DEFAULT 'pending',
  "createdAt" datetime NOT NULL,
  "updatedAt" datetime NOT NULL,
  PRIMARY KEY ("id"),
  UNIQUE KEY "inviteCode" ("inviteCode"),
  UNIQUE KEY "inviteCode_2" ("inviteCode"),
  UNIQUE KEY "inviteCode_3" ("inviteCode"),
  UNIQUE KEY "inviteCode_4" ("inviteCode"),
  UNIQUE KEY "inviteCode_5" ("inviteCode"),
  UNIQUE KEY "inviteCode_6" ("inviteCode"),
  UNIQUE KEY "inviteCode_7" ("inviteCode"),
  UNIQUE KEY "inviteCode_8" ("inviteCode"),
  UNIQUE KEY "inviteCode_9" ("inviteCode"),
  UNIQUE KEY "inviteCode_10" ("inviteCode"),
  UNIQUE KEY "inviteCode_11" ("inviteCode"),
  UNIQUE KEY "inviteCode_12" ("inviteCode"),
  UNIQUE KEY "inviteCode_13" ("inviteCode"),
  UNIQUE KEY "inviteCode_14" ("inviteCode"),
  UNIQUE KEY "inviteCode_15" ("inviteCode"),
  UNIQUE KEY "inviteCode_16" ("inviteCode"),
  UNIQUE KEY "inviteCode_17" ("inviteCode"),
  UNIQUE KEY "inviteCode_18" ("inviteCode"),
  UNIQUE KEY "inviteCode_19" ("inviteCode"),
  UNIQUE KEY "inviteCode_20" ("inviteCode"),
  UNIQUE KEY "inviteCode_21" ("inviteCode"),
  UNIQUE KEY "inviteCode_22" ("inviteCode"),
  UNIQUE KEY "inviteCode_23" ("inviteCode"),
  UNIQUE KEY "inviteCode_24" ("inviteCode"),
  UNIQUE KEY "inviteCode_25" ("inviteCode"),
  UNIQUE KEY "inviteCode_26" ("inviteCode"),
  UNIQUE KEY "inviteCode_27" ("inviteCode"),
  UNIQUE KEY "inviteCode_28" ("inviteCode"),
  UNIQUE KEY "inviteCode_29" ("inviteCode"),
  UNIQUE KEY "inviteCode_30" ("inviteCode"),
  UNIQUE KEY "inviteCode_31" ("inviteCode"),
  UNIQUE KEY "inviteCode_32" ("inviteCode"),
  UNIQUE KEY "inviteCode_33" ("inviteCode"),
  UNIQUE KEY "inviteCode_34" ("inviteCode"),
  UNIQUE KEY "inviteCode_35" ("inviteCode"),
  UNIQUE KEY "inviteCode_36" ("inviteCode"),
  UNIQUE KEY "inviteCode_37" ("inviteCode"),
  UNIQUE KEY "inviteCode_38" ("inviteCode"),
  UNIQUE KEY "inviteCode_39" ("inviteCode"),
  UNIQUE KEY "inviteCode_40" ("inviteCode"),
  UNIQUE KEY "inviteCode_41" ("inviteCode"),
  UNIQUE KEY "inviteCode_42" ("inviteCode"),
  UNIQUE KEY "inviteCode_43" ("inviteCode"),
  UNIQUE KEY "inviteCode_44" ("inviteCode"),
  UNIQUE KEY "inviteCode_45" ("inviteCode"),
  UNIQUE KEY "inviteCode_46" ("inviteCode"),
  UNIQUE KEY "inviteCode_47" ("inviteCode"),
  UNIQUE KEY "inviteCode_48" ("inviteCode"),
  UNIQUE KEY "inviteCode_49" ("inviteCode"),
  UNIQUE KEY "inviteCode_50" ("inviteCode"),
  UNIQUE KEY "inviteCode_51" ("inviteCode"),
  UNIQUE KEY "inviteCode_52" ("inviteCode"),
  UNIQUE KEY "inviteCode_53" ("inviteCode"),
  UNIQUE KEY "inviteCode_54" ("inviteCode"),
  UNIQUE KEY "inviteCode_55" ("inviteCode"),
  UNIQUE KEY "inviteCode_56" ("inviteCode"),
  UNIQUE KEY "inviteCode_57" ("inviteCode"),
  UNIQUE KEY "inviteCode_58" ("inviteCode"),
  UNIQUE KEY "inviteCode_59" ("inviteCode"),
  UNIQUE KEY "inviteCode_60" ("inviteCode"),
  UNIQUE KEY "inviteCode_61" ("inviteCode"),
  KEY "user1Id" ("user1Id"),
  KEY "user2Id" ("user2Id"),
  CONSTRAINT "blends_ibfk_1" FOREIGN KEY ("user1Id") REFERENCES "users" ("id") ON DELETE CASCADE ON UPDATE CASCADE,
  CONSTRAINT "blends_ibfk_2" FOREIGN KEY ("user2Id") REFERENCES "users" ("id") ON DELETE SET NULL ON UPDATE CASCADE
);

-- Dumping data for table `blends` (20 rows)
INSERT INTO `blends` (`id`, `user1Id`, `user2Id`, `inviteCode`, `status`, `createdAt`, `updatedAt`) VALUES (3, 12, NULL, 'fac1531726f37534', 'pending', '2026-07-13 10:48:41', '2026-07-13 10:48:41');
INSERT INTO `blends` (`id`, `user1Id`, `user2Id`, `inviteCode`, `status`, `createdAt`, `updatedAt`) VALUES (4, 12, NULL, '9395eec7293622b3', 'pending', '2026-07-13 10:50:32', '2026-07-13 10:50:32');
INSERT INTO `blends` (`id`, `user1Id`, `user2Id`, `inviteCode`, `status`, `createdAt`, `updatedAt`) VALUES (5, 13, 12, '91a6e8c83bf20579', 'accepted', '2026-07-13 10:54:34', '2026-07-13 10:55:25');
INSERT INTO `blends` (`id`, `user1Id`, `user2Id`, `inviteCode`, `status`, `createdAt`, `updatedAt`) VALUES (6, 12, NULL, 'cacea99c359ee79f', 'pending', '2026-07-13 11:49:03', '2026-07-13 11:49:03');
INSERT INTO `blends` (`id`, `user1Id`, `user2Id`, `inviteCode`, `status`, `createdAt`, `updatedAt`) VALUES (7, 12, NULL, '232b48a24851a666', 'pending', '2026-07-13 11:50:42', '2026-07-13 11:50:42');
INSERT INTO `blends` (`id`, `user1Id`, `user2Id`, `inviteCode`, `status`, `createdAt`, `updatedAt`) VALUES (8, 12, NULL, 'fbbefa8bb653ff1a', 'pending', '2026-07-13 11:55:23', '2026-07-13 11:55:23');
INSERT INTO `blends` (`id`, `user1Id`, `user2Id`, `inviteCode`, `status`, `createdAt`, `updatedAt`) VALUES (9, 12, NULL, 'de7621db9ff6317b', 'pending', '2026-07-13 11:55:29', '2026-07-13 11:55:29');
INSERT INTO `blends` (`id`, `user1Id`, `user2Id`, `inviteCode`, `status`, `createdAt`, `updatedAt`) VALUES (10, 12, NULL, 'ff7bc321269e6fd8', 'pending', '2026-07-13 11:58:36', '2026-07-13 11:58:36');
INSERT INTO `blends` (`id`, `user1Id`, `user2Id`, `inviteCode`, `status`, `createdAt`, `updatedAt`) VALUES (11, 12, NULL, '08399ac67717c3b3', 'pending', '2026-07-13 12:08:02', '2026-07-13 12:08:02');
INSERT INTO `blends` (`id`, `user1Id`, `user2Id`, `inviteCode`, `status`, `createdAt`, `updatedAt`) VALUES (12, 13, NULL, 'cab5b677e3a38dc6', 'pending', '2026-07-13 12:08:58', '2026-07-13 12:08:58');
INSERT INTO `blends` (`id`, `user1Id`, `user2Id`, `inviteCode`, `status`, `createdAt`, `updatedAt`) VALUES (13, 12, NULL, 'be6c58afeb5a8e95', 'pending', '2026-07-13 12:11:09', '2026-07-13 12:11:09');
INSERT INTO `blends` (`id`, `user1Id`, `user2Id`, `inviteCode`, `status`, `createdAt`, `updatedAt`) VALUES (14, 13, NULL, '1bffb10688795109', 'pending', '2026-07-13 12:12:42', '2026-07-13 12:12:42');
INSERT INTO `blends` (`id`, `user1Id`, `user2Id`, `inviteCode`, `status`, `createdAt`, `updatedAt`) VALUES (15, 13, NULL, '11d589ec16b95d6f', 'pending', '2026-07-13 12:13:51', '2026-07-13 12:13:51');
INSERT INTO `blends` (`id`, `user1Id`, `user2Id`, `inviteCode`, `status`, `createdAt`, `updatedAt`) VALUES (16, 13, NULL, '39fa8d85dc2fe0ac', 'pending', '2026-07-13 12:16:03', '2026-07-13 12:16:03');
INSERT INTO `blends` (`id`, `user1Id`, `user2Id`, `inviteCode`, `status`, `createdAt`, `updatedAt`) VALUES (17, 13, NULL, '3d18770e8044fe3b', 'pending', '2026-07-13 12:17:16', '2026-07-13 12:17:16');
INSERT INTO `blends` (`id`, `user1Id`, `user2Id`, `inviteCode`, `status`, `createdAt`, `updatedAt`) VALUES (18, 13, NULL, '70967f567951b8b9', 'pending', '2026-07-13 12:20:02', '2026-07-13 12:20:02');
INSERT INTO `blends` (`id`, `user1Id`, `user2Id`, `inviteCode`, `status`, `createdAt`, `updatedAt`) VALUES (19, 13, NULL, '0b9a214bc34eca19', 'pending', '2026-07-13 12:21:53', '2026-07-13 12:21:53');
INSERT INTO `blends` (`id`, `user1Id`, `user2Id`, `inviteCode`, `status`, `createdAt`, `updatedAt`) VALUES (20, 13, NULL, '58861b37e3a3bcd4', 'pending', '2026-07-13 12:22:05', '2026-07-13 12:22:05');
INSERT INTO `blends` (`id`, `user1Id`, `user2Id`, `inviteCode`, `status`, `createdAt`, `updatedAt`) VALUES (21, 13, NULL, '4d0ea260800e0ada', 'pending', '2026-07-13 12:27:52', '2026-07-13 12:27:52');
INSERT INTO `blends` (`id`, `user1Id`, `user2Id`, `inviteCode`, `status`, `createdAt`, `updatedAt`) VALUES (22, 13, NULL, '417860358fd2eee4', 'pending', '2026-07-13 12:52:20', '2026-07-13 12:52:20');

-- --------------------------------------------------------
-- Table structure for table `categories`
-- --------------------------------------------------------
DROP TABLE IF EXISTS `categories`;
CREATE TABLE "categories" (
  "id" int NOT NULL AUTO_INCREMENT,
  "categoryName" varchar(255) NOT NULL,
  "categoryImage" varchar(255) DEFAULT NULL,
  "adapterType" int DEFAULT '1',
  "sectionId" int DEFAULT NULL,
  "createdAt" datetime NOT NULL,
  "updatedAt" datetime NOT NULL,
  PRIMARY KEY ("id"),
  KEY "sectionId" ("sectionId"),
  CONSTRAINT "categories_ibfk_1" FOREIGN KEY ("sectionId") REFERENCES "sections" ("id") ON DELETE CASCADE ON UPDATE CASCADE
);

-- Dumping data for table `categories` (21 rows)
INSERT INTO `categories` (`id`, `categoryName`, `categoryImage`, `adapterType`, `sectionId`, `createdAt`, `updatedAt`) VALUES (33, 'yuvan', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783584987893-269627710.jpg', 2, NULL, '2026-07-09 08:16:33', '2026-07-09 08:16:33');
INSERT INTO `categories` (`id`, `categoryName`, `categoryImage`, `adapterType`, `sectionId`, `createdAt`, `updatedAt`) VALUES (34, 'fhd', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783585045452-727717325.jpg', 2, 12, '2026-07-09 08:17:31', '2026-07-16 12:52:32');
INSERT INTO `categories` (`id`, `categoryName`, `categoryImage`, `adapterType`, `sectionId`, `createdAt`, `updatedAt`) VALUES (37, 'leo songs', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783585770081-164982892.jpg', 1, 13, '2026-07-09 08:29:43', '2026-07-09 08:29:43');
INSERT INTO `categories` (`id`, `categoryName`, `categoryImage`, `adapterType`, `sectionId`, `createdAt`, `updatedAt`) VALUES (38, 'jenes songs', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783585800324-810059563.jpg', 1, 13, '2026-07-09 08:30:20', '2026-07-09 08:30:20');
INSERT INTO `categories` (`id`, `categoryName`, `categoryImage`, `adapterType`, `sectionId`, `createdAt`, `updatedAt`) VALUES (39, '3 songs', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783585828464-145839065.jpg', 1, 13, '2026-07-09 08:30:36', '2026-07-09 08:30:36');
INSERT INTO `categories` (`id`, `categoryName`, `categoryImage`, `adapterType`, `sectionId`, `createdAt`, `updatedAt`) VALUES (40, 'ok kanmani songs', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783585849056-387727682.jpg', 1, 13, '2026-07-09 08:31:04', '2026-07-09 08:31:04');
INSERT INTO `categories` (`id`, `categoryName`, `categoryImage`, `adapterType`, `sectionId`, `createdAt`, `updatedAt`) VALUES (41, 'anjan songs', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783585894345-789663499.jpg', 1, 12, '2026-07-09 08:31:45', '2026-07-09 08:31:45');
INSERT INTO `categories` (`id`, `categoryName`, `categoryImage`, `adapterType`, `sectionId`, `createdAt`, `updatedAt`) VALUES (42, 'paiya songs', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783585915845-131942932.jpg', 1, 12, '2026-07-09 08:32:04', '2026-07-09 08:32:04');
INSERT INTO `categories` (`id`, `categoryName`, `categoryImage`, `adapterType`, `sectionId`, `createdAt`, `updatedAt`) VALUES (43, 'theri songs', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783585932321-533737706.jpg', 1, 12, '2026-07-09 08:32:20', '2026-07-09 08:32:20');
INSERT INTO `categories` (`id`, `categoryName`, `categoryImage`, `adapterType`, `sectionId`, `createdAt`, `updatedAt`) VALUES (44, 'yuvan', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783586334443-629359360.jpg', 1, 14, '2026-07-09 08:38:56', '2026-07-09 08:38:56');
INSERT INTO `categories` (`id`, `categoryName`, `categoryImage`, `adapterType`, `sectionId`, `createdAt`, `updatedAt`) VALUES (45, 'Aadhalal-Kadhal-Seiveer', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783591363566-141130674.jpg', 1, 13, '2026-07-09 10:03:09', '2026-07-09 10:03:09');
INSERT INTO `categories` (`id`, `categoryName`, `categoryImage`, `adapterType`, `sectionId`, `createdAt`, `updatedAt`) VALUES (46, 'Aaranya-Kaandam', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783591434108-128759642.jpg', 1, 13, '2026-07-09 10:03:59', '2026-07-09 10:03:59');
INSERT INTO `categories` (`id`, `categoryName`, `categoryImage`, `adapterType`, `sectionId`, `createdAt`, `updatedAt`) VALUES (47, 'Agaram', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783591508358-290601656.jpg', 1, 13, '2026-07-09 10:05:13', '2026-07-09 10:05:13');
INSERT INTO `categories` (`id`, `categoryName`, `categoryImage`, `adapterType`, `sectionId`, `createdAt`, `updatedAt`) VALUES (48, 'Aghathiyaa', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783591566181-428898655.jpg', 1, 13, '2026-07-09 10:06:11', '2026-07-09 10:06:11');
INSERT INTO `categories` (`id`, `categoryName`, `categoryImage`, `adapterType`, `sectionId`, `createdAt`, `updatedAt`) VALUES (49, 'Arrambam', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783591634544-248580409.jpg', 1, 13, '2026-07-09 10:07:29', '2026-07-09 10:07:29');
INSERT INTO `categories` (`id`, `categoryName`, `categoryImage`, `adapterType`, `sectionId`, `createdAt`, `updatedAt`) VALUES (50, 'Avan-Ivan', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783591707704-531214075.jpg', 1, 13, '2026-07-09 10:08:42', '2026-07-09 10:08:42');
INSERT INTO `categories` (`id`, `categoryName`, `categoryImage`, `adapterType`, `sectionId`, `createdAt`, `updatedAt`) VALUES (51, 'sirai songs', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783688588254-774445348.jpg', 1, 12, '2026-07-10 13:03:14', '2026-07-10 13:03:14');
INSERT INTO `categories` (`id`, `categoryName`, `categoryImage`, `adapterType`, `sectionId`, `createdAt`, `updatedAt`) VALUES (52, 'mix  songs playlist', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783933654747-997692063.jpg', 1, 12, '2026-07-13 09:01:55', '2026-07-13 09:07:38');
INSERT INTO `categories` (`id`, `categoryName`, `categoryImage`, `adapterType`, `sectionId`, `createdAt`, `updatedAt`) VALUES (53, 'mersel', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783934255563-960927772.jpg', 1, 12, '2026-07-13 09:17:37', '2026-07-16 12:52:21');
INSERT INTO `categories` (`id`, `categoryName`, `categoryImage`, `adapterType`, `sectionId`, `createdAt`, `updatedAt`) VALUES (54, 'AR rahman 90s kits', '', 1, 12, '2026-07-13 15:19:38', '2026-07-13 15:19:38');
INSERT INTO `categories` (`id`, `categoryName`, `categoryImage`, `adapterType`, `sectionId`, `createdAt`, `updatedAt`) VALUES (55, 'AR rahman 90s kits', '', 1, 12, '2026-07-13 15:19:38', '2026-07-13 15:19:38');

-- --------------------------------------------------------
-- Table structure for table `chat_messages`
-- --------------------------------------------------------
DROP TABLE IF EXISTS `chat_messages`;
CREATE TABLE "chat_messages" (
  "id" int NOT NULL AUTO_INCREMENT,
  "sender_username" varchar(100) NOT NULL,
  "receiver_username" varchar(100) NOT NULL,
  "message_text" text NOT NULL,
  "is_read" tinyint(1) DEFAULT '0',
  "created_at" datetime DEFAULT CURRENT_TIMESTAMP,
  "image_url" text,
  PRIMARY KEY ("id")
);

-- Dumping data for table `chat_messages` (293 rows)
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (1, 'balt.user', 'Myddpoints', 'Hello Shop!', 1, '2026-08-05 16:02:16', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (2, 'balt.user', 'Myddpoints', 'Hello Shop!', 1, '2026-08-05 16:02:22', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (3, 'gokulsundar4545', 'Myddpoints', 'Hlo', 1, '2026-08-05 16:03:46', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (4, 'gokulsundar4545', 'Myddpoints', 'Hi', 1, '2026-08-05 16:04:03', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (5, 'Myddpoints', 'gokulsundar4545', 'Yes please', 1, '2026-08-05 16:04:10', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (6, 'Myddpoints', 'balt.user', 'Hi', 0, '2026-08-05 17:57:48', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (7, 'Myddpoints', 'gokulsundar4545', 'Hlo', 1, '2026-08-06 06:54:57', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (8, 'gokulsundar4545', 'Myddpoints', 'Hi', 1, '2026-08-06 06:55:36', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (9, 'Myddpoints', 'gokulsundar4545', 'Yes', 1, '2026-08-06 06:55:55', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (10, 'gokulsundar4545', 'Myddpoints', 'Yes', 1, '2026-08-06 07:03:02', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (11, 'Myddpoints', 'gokulsundar4545', 'Uu', 1, '2026-08-06 07:03:23', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (12, 'gokulsundar4545', 'Myddpoints', 'Ooo', 1, '2026-08-06 07:03:34', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (13, 'gokulsundar4545', 'Myddpoints', 'Gdg', 1, '2026-08-06 07:07:34', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (14, 'Myddpoints', 'gokulsundar4545', 'Bh', 1, '2026-08-06 07:08:03', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (15, 'gokulsundar4545', 'Myddpoints', 'Fff', 1, '2026-08-06 07:08:20', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (16, 'Myddpoints', 'gokulsundar4545', 'Ggmfndnsn', 1, '2026-08-06 07:13:20', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (17, 'Myddpoints', 'gokulsundar4545', 'Hrhejej', 1, '2026-08-06 07:13:39', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (18, 'gokulsundar4545', 'Myddpoints', 'Ggy', 1, '2026-08-06 07:17:49', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (19, 'gokulsundar4545', 'Myddpoints', 'Hgddc', 1, '2026-08-06 07:18:00', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (20, 'Myddpoints', 'gokulsundar4545', 'Rjsjsj', 1, '2026-08-06 07:18:34', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (21, 'Myddpoints', 'gokulsundar4545', '📷 Photo', 1, '2026-08-06 15:27:44', 'https://firebasestorage.googleapis.com/v0/b/thirai-tv.firebasestorage.app/o/chat_images%2Fchat_Myddpoints_1786030059342.jpg?alt=media&token=bed93450-e73d-4a1c-968a-7d3e942f88f1');
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (22, 'Myddpoints', 'gokulsundar4545', '📷 Photo', 1, '2026-08-06 15:27:50', 'https://firebasestorage.googleapis.com/v0/b/thirai-tv.firebasestorage.app/o/chat_images%2Fchat_Myddpoints_1786030065097.jpg?alt=media&token=5cbfe3cf-69df-4de6-bb8e-e6a36cf443bd');
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (23, 'Myddpoints', 'gokulsundar4545', '📷 Photo', 1, '2026-08-06 15:32:55', 'https://firebasestorage.googleapis.com/v0/b/thirai-tv.firebasestorage.app/o/chat_images%2Fchat_Myddpoints_1786030370112.jpg?alt=media&token=0e32649f-dcc3-44b5-8fc7-dd0da293a2dd');
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (24, 'Myddpoints', 'gokulsundar4545', '📷 Photo', 1, '2026-08-06 15:33:20', 'https://firebasestorage.googleapis.com/v0/b/thirai-tv.firebasestorage.app/o/chat_images%2Fchat_Myddpoints_1786030393650.jpg?alt=media&token=6eabccd7-9e33-43b1-8da0-498980b4739a');
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (25, 'Myddpoints', 'gokulsundar4545', '📷 Photo', 1, '2026-08-06 15:33:43', 'https://firebasestorage.googleapis.com/v0/b/thirai-tv.firebasestorage.app/o/chat_images%2Fchat_Myddpoints_1786030418253.jpg?alt=media&token=9b8182e5-99a5-4216-9a34-9d50d499d0ba');
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (26, 'Myddpoints', 'gokulsundar4545', '📷 Photo', 1, '2026-08-06 15:34:03', 'https://firebasestorage.googleapis.com/v0/b/thirai-tv.firebasestorage.app/o/chat_images%2Fchat_Myddpoints_1786030439071.jpg?alt=media&token=f9cf03dd-6a99-49df-b6f0-22fcfcfa3e84');
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (27, 'Myddpoints', 'gokulsundar4545', 'gjhhhgfdfnbb', 1, '2026-08-06 15:38:15', 'https://firebasestorage.googleapis.com/v0/b/thirai-tv.firebasestorage.app/o/chat_images%2Fchat_Myddpoints_1786030690054.jpg?alt=media&token=b6164479-36de-4703-9688-b93f2434c803');
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (28, 'Myddpoints', 'KFC chickens', '🎬 Reel by @Myddpoints: then I will call you later this big day i am cooking with my playlist in the evening ✨ I\nhttps://reels-app-service.onrender.com/api/reel/2', 1, '2026-08-06 15:42:35', 'https://firebasestorage.googleapis.com/v0/b/thirai-tv.firebasestorage.app/o/reels_covers%2Fthumb_Myddpoints_1786029899460.jpg?alt=media&token=7513ec4b-a9f5-4233-85b6-e7ca7c7298d7');
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (29, 'Myddpoints', 'KFC chickens', '📷 Photo', 1, '2026-08-06 15:44:27', 'https://firebasestorage.googleapis.com/v0/b/thirai-tv.firebasestorage.app/o/chat_images%2Fchat_Myddpoints_1786031061529.jpg?alt=media&token=b91fdd07-f34a-4e15-a8cd-bc7fe7d9a4a5');
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (30, 'Myddpoints', 'KFC chickens', '🎬 Reel by @Myddpoints: then I will call you later this big day i am cooking with my playlist in the evening ✨ I\nhttps://reels-app-service.onrender.com/api/reel/2', 1, '2026-08-06 15:45:59', 'https://firebasestorage.googleapis.com/v0/b/thirai-tv.firebasestorage.app/o/reels_covers%2Fthumb_Myddpoints_1786029899460.jpg?alt=media&token=7513ec4b-a9f5-4233-85b6-e7ca7c7298d7');
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (31, 'Myddpoints', 'KFC chickens', '🎬 Reel by @Myddpoints: then I will call you later this big day i am cooking with my playlist in the evening ✨ I\nhttps://reels-app-service.onrender.com/api/reel/2', 1, '2026-08-06 15:47:40', 'https://firebasestorage.googleapis.com/v0/b/thirai-tv.firebasestorage.app/o/reels_covers%2Fthumb_Myddpoints_1786029899460.jpg?alt=media&token=7513ec4b-a9f5-4233-85b6-e7ca7c7298d7');
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (32, 'Myddpoints', 'KFC chickens', '📷 Photo', 1, '2026-08-06 15:48:00', 'https://firebasestorage.googleapis.com/v0/b/thirai-tv.firebasestorage.app/o/chat_images%2Fchat_Myddpoints_1786031274974.jpg?alt=media&token=1461efdd-932f-4dbd-9c81-492041fa3554');
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (33, 'Myddpoints', 'KFC chickens', '📷 Photo', 1, '2026-08-06 15:50:59', 'https://firebasestorage.googleapis.com/v0/b/thirai-tv.firebasestorage.app/o/chat_images%2Fchat_Myddpoints_1786031454223.jpg?alt=media&token=b6f47f87-0c47-4066-9348-765b95fdd314');
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (34, 'Myddpoints', 'KFC chickens', 'good morning sir ji', 1, '2026-08-06 15:51:30', 'https://firebasestorage.googleapis.com/v0/b/thirai-tv.firebasestorage.app/o/chat_images%2Fchat_Myddpoints_1786031485036.jpg?alt=media&token=4f68ce5a-f5ad-4c78-b1dc-b49fe23af2ac');
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (35, 'Myddpoints', 'KFC chickens', '🎬 Reel by @Myddpoints: then I will call you later this big day i am cooking with my playlist in the evening ✨ I\nhttps://reels-app-service.onrender.com/api/reel/2', 1, '2026-08-06 15:54:59', 'https://firebasestorage.googleapis.com/v0/b/thirai-tv.firebasestorage.app/o/reels%2FMyddpoints_1786029899460_final_output.mp4?alt=media&token=b9c4d64c-63f9-4ea3-8bad-667f78ad2d1e');
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (36, 'gokulsundar4545', 'Myddpoints', '🎬 Reel by @Myddpoints: then I will call you later this big day i am cooking with my playlist in the evening ✨ I\nhttps://reels-app-service.onrender.com/api/reel/2', 1, '2026-08-07 07:14:08', 'https://firebasestorage.googleapis.com/v0/b/thirai-tv.firebasestorage.app/o/reels%2FMyddpoints_1786029899460_final_output.mp4?alt=media&token=b9c4d64c-63f9-4ea3-8bad-667f78ad2d1e');
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (37, 'Myddpoints', 'KFC chickens', '🎬 Reel by @Myddpoints: then I will call you later this big day i am cooking with my playlist in the evening ✨ I\nhttps://reels-app-service.onrender.com/api/reel/2', 1, '2026-08-07 07:15:26', 'https://firebasestorage.googleapis.com/v0/b/thirai-tv.firebasestorage.app/o/reels%2FMyddpoints_1786029899460_final_output.mp4?alt=media&token=b9c4d64c-63f9-4ea3-8bad-667f78ad2d1e');
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (38, 'Myddpoints', 'KFC chickens', '🎬 Reel by @Myddpoints: rg to the person 😁😂 manga koodaila enna theriyuthu you only need\nhttps://reels-app-service.onrender.com/api/reel/1', 1, '2026-08-07 07:18:31', 'https://firebasestorage.googleapis.com/v0/b/thirai-tv.firebasestorage.app/o/reels_covers%2Fthumb_Myddpoints_1786029780553.jpg?alt=media&token=7632de52-52ec-4a5b-b37a-9896d9bef55e');
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (39, 'gokulsundar4545', 'Myddpoints', '🎬 Reel by @Myddpoints: rg to the person 😁😂 manga koodaila enna theriyuthu you only need\nhttps://reels-app-service.onrender.com/api/reel/1', 1, '2026-08-07 07:18:53', 'https://firebasestorage.googleapis.com/v0/b/thirai-tv.firebasestorage.app/o/reels%2FMyddpoints_1786029780553_final_output.mp4?alt=media&token=f284c55a-aa92-4691-9801-919cfb312381');
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (40, 'Myddpoints', 'gokulsundar4545', '📷 Photo', 1, '2026-08-07 07:23:56', 'https://firebasestorage.googleapis.com/v0/b/thirai-tv.firebasestorage.app/o/chat_images%2Fchat_Myddpoints_1786087428703.jpg?alt=media&token=ea51f907-ca57-408e-9013-95d4080b7642');
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (41, 'Myddpoints', 'gokulsundar4545', '↪ Replying to @Myddpoints: "📷 Photo"\nNxndmdm', 1, '2026-08-07 07:28:21', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (42, 'Myddpoints', 'gokulsundar4545', '↪ Replying to @gokulsundar4545: "🎬 Reel by @Myddpoints: rg to the person 😁😂 manga koodaila enna theriyuthu you only need\nhttps://reels-app-service.onrender.com/api/reel/1"\nNxndmdm', 1, '2026-08-07 07:29:43', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (43, 'Myddpoints', 'gokulsundar4545', '↪ Replying to @gokulsundar4545: "🎬 Reel by @Myddpoints: rg to the person 😁😂 manga koodaila enna theriyuthu you only need\nhttps://reels-app-service.onrender.com/api/reel/1"\nNxndmdm', 1, '2026-08-07 07:29:51', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (44, 'Myddpoints', 'KFC chickens', '↪ Replying to @Myddpoints: "🎬 Reel by @Myddpoints: rg to the person 😁😂 manga koodaila enna theriyuthu you only need\nhttps://reels-app-service.onrender.com/api/reel/1"\nZnxmxmdk', 1, '2026-08-07 07:34:41', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (45, 'Myddpoints', 'KFC chickens', 'Xnxnx', 1, '2026-08-07 07:36:26', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (46, 'Myddpoints', 'KFC chickens', '📷 Photo', 1, '2026-08-07 07:36:52', 'https://firebasestorage.googleapis.com/v0/b/thirai-tv.firebasestorage.app/o/chat_images%2Fchat_Myddpoints_1786088203637.jpg?alt=media&token=d8662644-6d7f-4a30-b0aa-48073de9e526');
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (47, 'Myddpoints', 'KFC chickens', '↪ Replying to @Myddpoints: "📷 Photo"\nXmdm', 1, '2026-08-07 07:37:02', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (48, 'Myddpoints', 'gokulsundar4545', 'Hi', 1, '2026-08-07 07:45:31', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (49, 'gokulsundar4545', 'Myddpoints', '↪ Replying to @Myddpoints: "Hi"\nHlo', 1, '2026-08-07 07:45:42', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (50, 'gokulsundar4545', 'Myddpoints', '↪ Replying to @gokulsundar4545: "↪ Replying to @Myddpoints: "Hi"\nHlo"\nHlo', 1, '2026-08-07 07:45:58', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (51, 'gokulsundar4545', 'Myddpoints', '↪ Replying to @gokulsundar4545: "↪ Replying to @gokulsundar4545: "↪ Replying to @Myddpoints: "Hi"\nHlo"\nHlo"\nUuuu', 1, '2026-08-07 07:46:21', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (52, 'Myddpoints', 'gokulsundar4545', 'Hi', 1, '2026-08-07 07:50:31', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (53, 'gokulsundar4545', 'Myddpoints', 'Uuuu', 1, '2026-08-07 07:50:38', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (54, 'Myddpoints', 'gokulsundar4545', '↪ Replying to @gokulsundar4545: "Uuuu"\nHi', 1, '2026-08-07 07:50:46', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (55, 'Myddpoints', 'gokulsundar4545', 'Hi', 1, '2026-08-07 07:59:10', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (56, 'gokulsundar4545', 'Myddpoints', '↪ Replying to @Myddpoints: "Hi"\nHk', 1, '2026-08-07 07:59:32', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (57, 'Myddpoints', 'gokulsundar4545', '↪ Replying to @gokulsundar4545: "↪ Replying to @Myddpoints: "Hi"\nHk"\nHic xndn', 1, '2026-08-07 08:00:01', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (58, 'Myddpoints', 'gokulsundar4545', 'Hi', 1, '2026-08-07 08:00:54', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (59, 'gokulsundar4545', 'Myddpoints', 'Hello', 1, '2026-08-07 08:01:19', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (60, 'Myddpoints', 'gokulsundar4545', '↪ Replying to @gokulsundar4545: "Hello"\nHi', 1, '2026-08-07 08:01:33', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (61, 'Myddpoints', 'gokulsundar4545', 'Hi', 1, '2026-08-07 08:05:37', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (62, 'gokulsundar4545', 'Myddpoints', 'Hello', 1, '2026-08-07 08:05:43', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (63, 'Myddpoints', 'gokulsundar4545', '↪ Replying to @gokulsundar4545: "Hello"\nHi', 1, '2026-08-07 08:05:51', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (64, 'Myddpoints', 'gokulsundar4545', 'Hi', 1, '2026-08-07 08:06:25', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (65, 'Myddpoints', 'gokulsundar4545', 'Hi', 1, '2026-08-07 08:06:34', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (66, 'gokulsundar4545', 'Myddpoints', 'Hello', 1, '2026-08-07 08:06:41', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (67, 'Myddpoints', 'gokulsundar4545', '↪ Replying to @gokulsundar4545: "Hello"\nHi', 1, '2026-08-07 08:06:48', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (68, 'Myddpoints', 'gokulsundar4545', '↪ Replying to @Myddpoints: "↪ Replying to @gokulsundar4545: "Hello"\nHi"\nHi', 1, '2026-08-07 08:07:43', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (69, 'Myddpoints', 'gokulsundar4545', 'Hi', 1, '2026-08-07 08:15:53', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (70, 'gokulsundar4545', 'Myddpoints', 'He', 1, '2026-08-07 08:16:02', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (71, 'Myddpoints', 'gokulsundar4545', '↪ Replying to @gokulsundar4545: "He"\nDndjd', 1, '2026-08-07 08:16:12', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (72, 'Myddpoints', 'gokulsundar4545', 'Hi', 1, '2026-08-07 08:16:57', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (73, 'gokulsundar4545', 'Myddpoints', 'Hello', 1, '2026-08-07 08:17:02', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (74, 'Myddpoints', 'gokulsundar4545', '↪ Replying to @gokulsundar4545: "Hello"\nGggg', 1, '2026-08-07 08:17:24', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (75, 'Myddpoints', 'gokulsundar4545', '↪ Replying to @Myddpoints: "Hi"\nXnxm', 1, '2026-08-07 08:17:54', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (76, 'Myddpoints', 'gokulsundar4545', '↪ Replying to @Myddpoints: "↪ Replying to @Myddpoints: "Hi"\nXnxm"\nNxndnd', 1, '2026-08-07 08:25:43', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (77, 'Myddpoints', 'gokulsundar4545', 'Hi', 1, '2026-08-07 08:32:35', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (78, 'gokulsundar4545', 'Myddpoints', 'Hello', 1, '2026-08-07 08:32:45', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (79, 'Myddpoints', 'gokulsundar4545', '↪ Replying to @gokulsundar4545: "Hello"\nHi', 1, '2026-08-07 08:32:50', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (80, 'Myddpoints', 'gokulsundar4545', '↪ Replying to @Myddpoints: "↪ Replying to @gokulsundar4545: "Hello"\nHi"\n.', 1, '2026-08-07 08:33:05', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (81, 'Myddpoints', 'gokulsundar4545', 'Hi', 1, '2026-08-07 08:36:29', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (82, 'gokulsundar4545', 'Myddpoints', 'Hlo', 1, '2026-08-07 08:36:42', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (83, 'Myddpoints', 'gokulsundar4545', '↪ Replying to @gokulsundar4545: "Hlo"\nHi', 1, '2026-08-07 08:36:49', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (84, 'Myddpoints', 'gokulsundar4545', '↪ Replying to @Myddpoints: "Hi"\nH', 1, '2026-08-07 08:36:59', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (85, 'Myddpoints', 'gokulsundar4545', '↪ Replying to @Myddpoints: "H"\nH', 1, '2026-08-07 08:37:07', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (86, 'Myddpoints', 'gokulsundar4545', 'H', 1, '2026-08-07 08:37:11', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (87, 'gokulsundar4545', 'Myddpoints', '↪ Replying to @Myddpoints: "H"\nHlo', 1, '2026-08-07 08:37:26', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (88, 'Myddpoints', 'gokulsundar4545', '📷 Photo', 1, '2026-08-07 08:37:48', 'https://firebasestorage.googleapis.com/v0/b/thirai-tv.firebasestorage.app/o/chat_images%2Fchat_Myddpoints_1786091861608.jpg?alt=media&token=05b5265e-8063-475e-b701-aa10b3f1ca3f');
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (89, 'Myddpoints', 'gokulsundar4545', '↪ Replying to @Myddpoints: "📷 Photo"\nHi', 1, '2026-08-07 08:38:06', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (90, 'gokulsundar4545', 'Myddpoints', '↪ Replying to @Myddpoints: "📷 Photo"\nHlo', 1, '2026-08-07 08:38:17', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (91, 'Myddpoints', 'gokulsundar4545', '↪ Replying to @gokulsundar4545: "Hlo"\nHi', 1, '2026-08-07 08:38:31', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (92, 'gokulsundar4545', 'Myddpoints', 'Hlo', 1, '2026-08-07 08:39:15', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (93, 'gokulsundar4545', 'Myddpoints', '🎬 Reel by @Myddpoints: then I will call you later this big day i am cooking with my playlist in the evening ✨ I\nhttps://reels-app-service.onrender.com/api/reel/2', 1, '2026-08-07 08:40:35', 'https://firebasestorage.googleapis.com/v0/b/thirai-tv.firebasestorage.app/o/reels_covers%2Fthumb_Myddpoints_1786029899460.jpg?alt=media&token=7513ec4b-a9f5-4233-85b6-e7ca7c7298d7');
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (94, 'Myddpoints', 'gokulsundar4545', '↪ Replying to @gokulsundar4545: "Hlo"\nBb', 1, '2026-08-07 08:41:25', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (95, 'Myddpoints', 'gokulsundar4545', '↪ Replying to @Myddpoints: "Bb"\nHi', 1, '2026-08-07 08:44:47', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (96, 'Myddpoints', 'gokulsundar4545', '↪ Replying to @gokulsundar4545: "🎬 Reel by @Myddpoints: then I will call you later this big day i am cooking with my playlist in the evening ✨ I\nhttps://reels-app-service.onrender.com/api/reel/2"\nGh', 1, '2026-08-07 08:44:51', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (97, 'Myddpoints', 'gokulsundar4545', '↪ Replying to @gokulsundar4545: "Hlo"\nBbbn', 1, '2026-08-07 08:45:03', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (98, 'Myddpoints', 'gokulsundar4545', '↪ Replying to @gokulsundar4545: "🎬 Reel by @Myddpoints: then I will call you later this big day i am cooking with my playlist in the evening ✨ I\nhttps://reels-app-service.onrender.com/api/reel/2"\nVbn', 1, '2026-08-07 08:45:17', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (99, 'Myddpoints', 'gokulsundar4545', '↪ Replying to @gokulsundar4545: "🎬 Reel by @Myddpoints: then I will call you later this big day i am cooking with my playlist in the evening ✨ I\nhttps://reels-app-service.onrender.com/api/reel/2"\nHi', 1, '2026-08-07 08:52:59', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (100, 'Myddpoints', 'gokulsundar4545', 'Hi', 1, '2026-08-07 08:53:52', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (101, 'gokulsundar4545', 'Myddpoints', 'Hel', 1, '2026-08-07 08:53:58', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (102, 'Myddpoints', 'gokulsundar4545', '↪ Replying to @gokulsundar4545: "Hel"\nHu', 1, '2026-08-07 08:54:03', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (103, 'Myddpoints', 'gokulsundar4545', '↪ Replying to @Myddpoints: "Hu"\nHh', 1, '2026-08-07 08:57:08', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (104, 'gokulsundar4545', 'Myddpoints', '🎬 Reel by @Myddpoints: then I will call you later this big day i am cooking with my playlist in the evening ✨ I\nhttps://reels-app-service.onrender.com/api/reel/2', 1, '2026-08-07 08:57:23', 'https://firebasestorage.googleapis.com/v0/b/thirai-tv.firebasestorage.app/o/reels_covers%2Fthumb_Myddpoints_1786029899460.jpg?alt=media&token=7513ec4b-a9f5-4233-85b6-e7ca7c7298d7');
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (105, 'gokulsundar4545', 'Myddpoints', '↪ Replying to @gokulsundar4545: "🎬 Reel by @Myddpoints: then I will call you later this big day i am cooking with my playlist in the evening ✨ I\nhttps://reels-app-service.onrender.com/api/reel/2"\nHh', 1, '2026-08-07 08:57:39', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (106, 'Myddpoints', 'gokulsundar4545', '↪ Replying to @gokulsundar4545: "🎬 Reel by @Myddpoints: then I will call you later this big day i am cooking with my playlist in the evening ✨ I\nhttps://reels-app-service.onrender.com/api/reel/2"\nBbn', 1, '2026-08-07 08:57:51', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (107, 'Myddpoints', 'gokulsundar4545', '↪ Replying to @gokulsundar4545: "🎬 Reel by @Myddpoints: then I will call you later this big day i am cooking with my playlist in the evening ✨ I\nhttps://reels-app-service.onrender.com/api/reel/2"\nVbn', 1, '2026-08-07 09:01:29', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (108, 'Myddpoints', 'gokulsundar4545', '↪ Replying to @gokulsundar4545: "🎬 Reel by @Myddpoints: then I will call you later this big day i am cooking with my playlist in the evening ✨ I\nhttps://reels-app-service.onrender.com/api/reel/2"\nBnn', 1, '2026-08-07 09:01:52', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (109, 'Myddpoints', 'gokulsundar4545', 'B', 1, '2026-08-07 09:02:58', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (110, 'Myddpoints', 'gokulsundar4545', 'Ch', 1, '2026-08-07 09:02:59', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (111, 'Myddpoints', 'gokulsundar4545', 'Vbc', 1, '2026-08-07 09:03:02', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (112, 'Myddpoints', 'gokulsundar4545', 'Cb', 1, '2026-08-07 09:03:04', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (113, 'Myddpoints', 'gokulsundar4545', '↪ Replying to @gokulsundar4545: "🎬 Reel by @Myddpoints: then I will call you later this big day i am cooking with my playlist in the evening ✨ I\nhttps://reels-app-service.onrender.com/api/reel/2"\nVbn', 1, '2026-08-07 09:05:24', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (114, 'Myddpoints', 'gokulsundar4545', '↪ Replying to @gokulsundar4545: "🎬 Reel by @Myddpoints: then I will call you later this big day i am cooking with my playlist in the evening ✨ I\nhttps://reels-app-service.onrender.com/api/reel/2"\nVb', 1, '2026-08-07 09:07:16', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (115, 'Myddpoints', 'gokulsundar4545', '↪ Replying to @gokulsundar4545: "🎬 Reel by @Myddpoints: then I will call you later this big day i am cooking with my playlist in the evening ✨ I\nhttps://reels-app-service.onrender.com/api/reel/2"\nGg', 1, '2026-08-07 09:07:40', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (116, 'Myddpoints', 'gokulsundar4545', '↪ Replying to @gokulsundar4545: "🎬 Reel by @Myddpoints: then I will call you later this big day i am cooking with my playlist in the evening ✨ I\nhttps://reels-app-service.onrender.com/api/reel/2"\nFggg', 1, '2026-08-07 09:07:56', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (117, 'Myddpoints', 'gokulsundar4545', '↪ Replying to @gokulsundar4545: "🎬 Reel by @Myddpoints: then I will call you later this big day i am cooking with my playlist in the evening ✨ I\nhttps://reels-app-service.onrender.com/api/reel/2"\nGgg', 1, '2026-08-07 09:08:08', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (118, 'Myddpoints', 'gokulsundar4545', '↪ Replying to @gokulsundar4545: "🎬 Reel by @Myddpoints: then I will call you later this big day i am cooking with my playlist in the evening ✨ I\nhttps://reels-app-service.onrender.com/api/reel/2"\nVv', 1, '2026-08-07 09:11:46', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (119, 'Myddpoints', 'gokulsundar4545', '↪ Replying to @Myddpoints: "https://reels-app-service.onrender.com/api/reel/2"\nVv"\nCvbn', 1, '2026-08-07 09:20:08', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (120, 'Myddpoints', 'gokulsundar4545', '↪ Replying to @gokulsundar4545: "🎬 Reel by @Myddpoints: then I will call you later this big day i am cooking with my playlist in the evening ✨ I\nhttps://reels-app-service.onrender.com/api/reel/2"\nCv', 1, '2026-08-07 09:20:21', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (121, 'Myddpoints', 'gokulsundar4545', '↪ Replying to @Myddpoints: "https://reels-app-service.onrender.com/api/reel/2"\nCv"\nX xnxndn', 1, '2026-08-07 09:21:06', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (122, 'Myddpoints', 'gokulsundar4545', '↪ Replying to @gokulsundar4545: "🎬 Reel by @Myddpoints: then I will call you later this big day i am cooking with my playlist in the evening ✨ I\nhttps://reels-app-service.onrender.com/api/reel/2"\nVbn', 1, '2026-08-07 09:22:06', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (123, 'Myddpoints', 'gokulsundar4545', '↪ Replying to @gokulsundar4545: "🎬 Reel by @Myddpoints: then I will call you later this big day i am cooking with my playlist in the evening ✨ I\nhttps://reels-app-service.onrender.com/api/reel/2"\nVbm', 1, '2026-08-07 09:25:53', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (124, 'gokulsundar4545', 'Myddpoints', '🎬 Reel by @Myddpoints: then I will call you later this big day i am cooking with my playlist in the evening ✨ I\nhttps://reels-app-service.onrender.com/api/reel/2', 1, '2026-08-07 09:30:09', 'https://firebasestorage.googleapis.com/v0/b/thirai-tv.firebasestorage.app/o/reels_covers%2Fthumb_Myddpoints_1786029899460.jpg?alt=media&token=7513ec4b-a9f5-4233-85b6-e7ca7c7298d7');
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (125, 'gokulsundar4545', 'Myddpoints', '↪ Replying to @gokulsundar4545: "🎬 Reel by @Myddpoints: then I will call you later this big day i am cooking with my playlist in the evening ✨ I\nhttps://reels-app-service.onrender.com/api/reel/2"\nGgu', 1, '2026-08-07 09:30:21', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (126, 'gokulsundar4545', 'Myddpoints', '↪ Replying to @gokulsundar4545: "🎬 Reel by @Myddpoints: then I will call you later this big day i am cooking with my playlist in the evening ✨ I\nhttps://reels-app-service.onrender.com/api/reel/2"\nShdjrkrkri', 1, '2026-08-07 09:30:55', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (127, 'Myddpoints', 'KFC chickens', '🎬 Reel by @Myddpoints: dfhhj to the person 😁 you are not 🚭\nhttps://reels-app-service.onrender.com/api/reel/6', 1, '2026-08-08 18:39:26', 'https://firebasestorage.googleapis.com/v0/b/thirai-tv.firebasestorage.app/o/reels_covers%2Fthumb_Myddpoints_1786116307000.jpg?alt=media&token=764a4571-e64d-4110-85fc-98516e5d4c63');
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (128, 'Myddpoints', 'gokulsundar4545', '📷 Photo', 1, '2026-08-08 18:40:00', 'https://firebasestorage.googleapis.com/v0/b/thirai-tv.firebasestorage.app/o/chat_images%2Fchat_Myddpoints_1786214393486.jpg?alt=media&token=0222c980-1a6e-4971-87ca-7f2ca4f9ff5f');
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (129, 'gokulsundar4545', 'KFC chickens', '🎬 Reel by @Myddpoints: ejdmxmsldksk\nhttps://reels-app-service.onrender.com/api/reel/7', 1, '2026-08-10 07:16:56', 'https://firebasestorage.googleapis.com/v0/b/thirai-tv.firebasestorage.app/o/reels_covers%2Fthumb_Myddpoints_1786117668613.jpg?alt=media&token=b9a3c80d-498f-4912-a8a5-57ad3d5b4847');
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (130, 'gokulsundar4545', 'Myddpoints', '🎬 Reel by @Myddpoints: ejdmxmsldksk\nhttps://reels-app-service.onrender.com/api/reel/7', 1, '2026-08-10 07:26:28', 'https://firebasestorage.googleapis.com/v0/b/thirai-tv.firebasestorage.app/o/reels_covers%2Fthumb_Myddpoints_1786117668613.jpg?alt=media&token=b9a3c80d-498f-4912-a8a5-57ad3d5b4847');
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (131, 'gokulsundar4545', 'KFC chickens', '🎬 Reel by @Myddpoints: ejdmxmsldksk\nhttps://reels-app-service.onrender.com/api/reel/7', 1, '2026-08-10 07:26:29', 'https://firebasestorage.googleapis.com/v0/b/thirai-tv.firebasestorage.app/o/reels_covers%2Fthumb_Myddpoints_1786117668613.jpg?alt=media&token=b9a3c80d-498f-4912-a8a5-57ad3d5b4847');
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (132, 'Myddpoints', 'KFC chickens', '🎬 Reel by @Myddpoints: ejdmxmsldksk\nhttps://reels-app-service.onrender.com/api/reel/7', 1, '2026-08-10 07:35:27', 'https://firebasestorage.googleapis.com/v0/b/thirai-tv.firebasestorage.app/o/reels_covers%2Fthumb_Myddpoints_1786117668613.jpg?alt=media&token=b9a3c80d-498f-4912-a8a5-57ad3d5b4847');
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (133, 'gokulsundar4545', 'Myddpoints', '🎬 Reel by @Myddpoints: ejdmxmsldksk\nhttps://reels-app-service.onrender.com/api/reel/7', 1, '2026-08-10 07:36:56', 'https://firebasestorage.googleapis.com/v0/b/thirai-tv.firebasestorage.app/o/reels_covers%2Fthumb_Myddpoints_1786117668613.jpg?alt=media&token=b9a3c80d-498f-4912-a8a5-57ad3d5b4847');
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (134, 'gokulsundar4545', 'Myddpoints', '🎬 Reel by @Myddpoints: ejdmxmsldksk\nhttps://reels-app-service.onrender.com/api/reel/7', 1, '2026-08-10 08:01:20', 'https://firebasestorage.googleapis.com/v0/b/thirai-tv.firebasestorage.app/o/reels_covers%2Fthumb_Myddpoints_1786117668613.jpg?alt=media&token=b9a3c80d-498f-4912-a8a5-57ad3d5b4847');
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (135, 'gokulsundar4545', 'KFC chickens', '🎬 Reel by @Myddpoints: My new Reel 🔥 #balt\nhttps://reels-app-service.onrender.com/api/reel/20', 1, '2026-08-10 14:57:36', 'https://firebasestorage.googleapis.com/v0/b/thirai-tv.firebasestorage.app/o/reels_covers%2Fthumb_Myddpoints_1786367198882.jpg?alt=media&token=f8b34aa4-b65d-4399-aadb-cc8a51881fd6');
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (136, 'Myddpoints', 'KFC chickens', '🎬 Reel by @Myddpoints: th a m m c mmm m m s mmm 🤤 from the person who has offer to the person or room db 😞 and study go to  #sbsbsn #z xndmnsd #dndndn\nhttps://reels-app-service.onrender.com/api/reel/29', 1, '2026-08-10 15:14:47', 'https://images.unsplash.com/photo-1568901346375-23c9450c58cd?w=500');
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (137, 'Myddpoints', 'KFC chickens', '🎬 Reel by @Myddpoints: th a m m c mmm m m s mmm 🤤 from the person who has offer to the person or room db 😞 and study go to  #sbsbsn #z xndmnsd #dndndn\nhttps://reels-app-service.onrender.com/api/reel/29', 1, '2026-08-10 15:20:18', 'https://images.unsplash.com/photo-1568901346375-23c9450c58cd?w=500');
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (138, 'Myddpoints', 'KFC chickens', '🎬 Reel by @Myddpoints: th a m m c mmm m m s mmm 🤤 from the person who has offer to the person or room db 😞 and study go to  #sbsbsn #z xndmnsd #dndndn\nhttps://reels-app-service.onrender.com/api/reel/29', 1, '2026-08-10 15:20:23', 'https://images.unsplash.com/photo-1568901346375-23c9450c58cd?w=500');
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (139, 'Myddpoints', 'KFC chickens', '🎬 Reel by @Myddpoints: th a m m c mmm m m s mmm 🤤 from the person who has offer to the person or room db 😞 and study go to  #sbsbsn #z xndmnsd #dndndn\nhttps://reels-app-service.onrender.com/api/reel/29', 1, '2026-08-10 15:20:36', 'https://images.unsplash.com/photo-1568901346375-23c9450c58cd?w=500');
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (140, 'Myddpoints', 'KFC chickens', '🎬 Reel by @Myddpoints: the food advertisement is this big mistake and study go to the person or room e time illa kelambu kelambu kelambu to the person who  #gggg #rjejrsbsne #jsnsmsmsk #dnsnsn\nhttps://reels-app-service.onrender.com/api/reel/26', 1, '2026-08-10 15:23:20', 'https://images.unsplash.com/photo-1568901346375-23c9450c58cd?w=500');
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (141, 'Myddpoints', 'KFC chickens', '🎬 Reel by @Myddpoints: th a m m c mmm m m s mmm 🤤 from the person who has offer to the person or room db 😞 and study go to  #sbsbsn #z xndmnsd #dndndn\nhttps://reels-app-service.onrender.com/api/reel/29', 1, '2026-08-10 15:40:00', 'https://images.unsplash.com/photo-1568901346375-23c9450c58cd?w=500');
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (142, 'gokulsundar4545', 'KFC chickens', 'Hi', 1, '2026-08-11 13:09:57', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (143, 'KFC chickens', 'Myddpoints', '🎬 Reel by @KFC chickens: tt to the person who wants to the same time I am not in office 😔 I am cooking for the same time I am\nhttps://reels-app-service.onrender.com/api/reel/40', 0, '2026-08-11 15:04:08', 'https://firebasestorage.googleapis.com/v0/b/thirai-tv.firebasestorage.app/o/reels_covers%2Fthumb_KFC_chickens_1786459927027.jpg?alt=media&token=9039fc95-8a99-4ae7-a9f2-522ca6e2d7bf');
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (144, 'KFC chickens', 'Myddpoints', '🎬 Reel by @KFC chickens: tt to the person who wants to the same time I am not in office 😔 I am cooking for the same time I am\nhttps://reels-app-service.onrender.com/api/reel/40', 0, '2026-08-11 15:04:43', 'https://firebasestorage.googleapis.com/v0/b/thirai-tv.firebasestorage.app/o/reels_covers%2Fthumb_KFC_chickens_1786459927027.jpg?alt=media&token=9039fc95-8a99-4ae7-a9f2-522ca6e2d7bf');
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (145, 'KFC chickens', 'Myddpoints', '🎬 Reel by @KFC chickens: tt to the person who wants to the same time I am not in office 😔 I am cooking for the same time I am\nhttps://reels-app-service.onrender.com/api/reel/40', 0, '2026-08-11 15:05:12', 'https://firebasestorage.googleapis.com/v0/b/thirai-tv.firebasestorage.app/o/reels_covers%2Fthumb_KFC_chickens_1786459927027.jpg?alt=media&token=9039fc95-8a99-4ae7-a9f2-522ca6e2d7bf');
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (146, 'gokulsundar4545', 'KFC chickens', '❤️ Liked your reel', 1, '2026-08-12 12:26:38', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (147, 'gokulsundar4545', 'KFC chickens', '❤️ Liked your reel', 1, '2026-08-12 12:27:28', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (148, 'gokulsundar4545', 'KFC chickens', '❤️ Liked your reel', 1, '2026-08-12 12:32:19', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (149, 'gokulsundar4545', 'KFC chickens', '❤️ Liked your reel', 1, '2026-08-12 12:32:46', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (150, 'gokulsundar4545', 'KFC chickens', '❤️ Liked your reel', 1, '2026-08-12 12:47:40', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (151, 'gokulsundar4545', 'KFC chickens', '❤️ Liked your reel', 1, '2026-08-12 12:56:28', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (152, 'gokulsundar4545', 'KFC chickens', '❤️ Liked your reel', 1, '2026-08-12 12:59:30', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (153, 'gokulsundar4545', 'KFC chickens', '❤️ Liked your reel', 1, '2026-08-12 13:05:37', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (154, 'gokulsundar4545', 'KFC chickens', '❤️ Liked your reel', 1, '2026-08-12 13:11:12', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (155, 'gokulsundar4545', 'KFC chickens', '❤️ Liked your reel', 1, '2026-08-12 14:09:13', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (156, 'gokulsundar4545', 'KFC chickens', '❤️ Liked your reel', 1, '2026-08-12 14:09:25', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (157, 'gokulsundar4545', 'KFC chickens', '❤️ Liked your reel', 1, '2026-08-12 14:09:33', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (158, 'gokulsundar4545', 'KFC chickens', '❤️ Liked your reel', 1, '2026-08-12 14:12:08', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (159, 'gokulsundar4545', 'KFC chickens', '👤 Started following you', 1, '2026-08-12 14:13:35', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (160, 'gokulsundar4545', 'KFC chickens', '❤️ Liked your reel', 1, '2026-08-12 14:16:56', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (161, 'gokulsundar4545', 'KFC chickens', '👤 Started following you', 1, '2026-08-12 14:31:15', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (162, 'gokulsundar4545', 'KFC chickens', '❤️ Liked your reel', 1, '2026-08-12 14:31:38', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (163, 'gokulsundar4545', 'KFC chickens', '❤️ Liked your reel', 1, '2026-08-12 14:32:06', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (164, 'gokulsundar4545', 'KFC chickens', '❤️ Liked your reel', 1, '2026-08-12 14:32:20', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (165, 'gokulsundar4545', 'KFC chickens', '❤️ Liked your reel', 1, '2026-08-12 14:32:41', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (166, 'gokulsundar4545', 'KFC chickens', '❤️ Liked your reel', 1, '2026-08-12 14:32:53', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (167, 'gokulsundar4545', 'KFC chickens', '❤️ Liked your reel', 1, '2026-08-12 14:33:04', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (168, 'gokulsundar4545', 'KFC chickens', '❤️ Liked your reel', 1, '2026-08-12 14:33:13', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (169, 'gokulsundar4545', 'KFC chickens', '❤️ Liked your reel', 1, '2026-08-12 14:33:22', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (170, 'gokulsundar4545', 'KFC chickens', '❤️ Liked your reel', 1, '2026-08-12 14:33:40', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (171, 'gokulsundar4545', 'KFC chickens', '👤 Started following you', 1, '2026-08-12 14:33:56', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (172, 'gokulsundar4545', 'KFC chickens', '👤 Started following you', 1, '2026-08-12 14:34:12', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (173, 'gokulsundar4545', 'KFC chickens', '👤 Started following you', 1, '2026-08-12 14:34:33', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (174, 'gokulsundar4545', 'KFC chickens', '❤️ Liked your reel', 1, '2026-08-12 14:34:44', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (175, 'gokulsundar4545', 'KFC chickens', '👤 Started following you', 1, '2026-08-12 14:34:57', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (176, 'gokulsundar4545', 'KFC chickens', '👤 Started following you', 1, '2026-08-12 14:35:04', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (177, 'gokulsundar4545', 'KFC chickens', '💬 Commented: commented on your reel.', 1, '2026-08-12 14:35:32', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (178, 'KFC chickens', 'gokulsundar4545', '↩️ Replied: replied to your comment.', 1, '2026-08-12 14:36:06', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (179, 'gokulsundar4545', 'KFC chickens', '❤️ Liked your reel', 1, '2026-08-12 15:02:46', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (180, 'gokulsundar4545', 'KFC chickens', '❤️ Liked your reel', 1, '2026-08-12 15:03:42', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (181, 'gokulsundar4545', 'KFC chickens', '👤 Started following you', 1, '2026-08-12 15:22:59', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (182, 'gokulsundar4545', 'KFC chickens', '❤️ Liked your reel', 1, '2026-08-12 15:36:19', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (183, 'gokulsundar4545', 'KFC chickens', '❤️ Liked your reel', 1, '2026-08-12 15:37:55', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (184, 'gokulsundar4545', 'KFC chickens', '💬 Commented: commented on your reel.', 1, '2026-08-12 15:38:02', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (185, 'gokulsundar4545', 'KFC chickens', '❤️ Liked your reel', 1, '2026-08-12 15:45:14', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (186, 'gokulsundar4545', 'KFC chickens', '❤️ Liked your reel', 1, '2026-08-12 15:45:29', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (187, 'gokulsundar4545', 'KFC chickens', '❤️ Liked your reel [reelId:50]', 1, '2026-08-12 16:01:51', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (188, 'gokulsundar4545', 'KFC chickens', '💬 Commented: commented on your reel. [reelId:50]', 1, '2026-08-12 16:03:37', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (189, 'KFC chickens', 'gokulsundar4545', '↩️ Replied: replied to your comment. [reelId:50]', 1, '2026-08-12 16:03:58', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (190, 'gokulsundar4545', 'KFC chickens', '❤️ Liked your reel [reelId:51]', 1, '2026-08-13 07:08:44', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (191, 'gokulsundar4545', 'KFC chickens', '❤️ Liked your reel [reelId:51]', 1, '2026-08-13 07:24:36', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (192, 'gokulsundar4545', 'KFC chickens', '❤️ Liked your reel [reelId:49]', 1, '2026-08-13 07:30:31', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (193, 'gokulsundar4545', 'KFC chickens', '❤️ Liked your reel [reelId:44]', 1, '2026-08-13 07:33:56', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (194, 'gokulsundar4545', 'KFC chickens', '❤️ Liked your reel [reelId:50]', 1, '2026-08-13 07:45:55', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (195, 'gokulsundar4545', 'KFC chickens', '👤 Started following you', 1, '2026-08-13 07:50:51', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (196, 'gokulsundar4545', 'KFC chickens', '💬 Commented: commented on your reel. [reelId:50]', 1, '2026-08-13 07:54:14', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (197, 'KFC chickens', 'gokulsundar4545', '↩️ Replied: replied to your comment. [reelId:50]', 1, '2026-08-13 07:57:52', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (198, 'gokulsundar4545', 'KFC chickens', '❤️ Liked your reel [reelId:48]', 1, '2026-08-13 07:58:11', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (199, 'gokulsundar4545', 'KFC chickens', 'Hi', 1, '2026-08-13 08:01:06', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (200, 'gokulsundar4545', 'KFC chickens', '❤️ Liked your reel [reelId:51]', 1, '2026-08-13 08:06:08', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (201, 'gokulsundar4545', 'KFC chickens', 'Hi', 1, '2026-08-13 08:06:37', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (202, 'gokulsundar4545', 'KFC chickens', '❤️ Liked your reel [reelId:50]', 1, '2026-08-13 08:06:53', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (203, 'gokulsundar4545', 'KFC chickens', 'Hi', 1, '2026-08-13 08:09:27', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (204, 'gokulsundar4545', 'KFC chickens', '❤️ Liked your reel [reelId:51]', 1, '2026-08-13 08:09:59', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (205, 'KFC chickens', 'gokulsundar4545', 'Bb', 1, '2026-08-13 08:10:23', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (206, 'gokulsundar4545', 'KFC chickens', '💬 Commented: commented on your reel. [reelId:49]', 1, '2026-08-13 08:10:50', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (207, 'gokulsundar4545', 'KFC chickens', '❤️ Liked your reel [reelId:51]', 1, '2026-08-13 08:11:16', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (208, 'KFC chickens', 'Myddpoints', '🎬 Reel by @KFC chickens: sbsmdkr\nhttps://reels-app-service.onrender.com/api/reel/51', 0, '2026-08-13 08:12:12', 'https://firebasestorage.googleapis.com/v0/b/thirai-tv.firebasestorage.app/o/reels%2FKFC_chickens_1786547483618_IMG-20260811-WA0012.jpg?alt=media&token=3eb11404-c221-406e-8d23-1ffea553f803');
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (209, 'gokulsundar4545', 'KFC chickens', '🎬 Reel by @KFC chickens: sbsmdkr\nhttps://reels-app-service.onrender.com/api/reel/51', 1, '2026-08-13 08:12:35', 'https://firebasestorage.googleapis.com/v0/b/thirai-tv.firebasestorage.app/o/reels%2FKFC_chickens_1786547483618_IMG-20260811-WA0012.jpg?alt=media&token=3eb11404-c221-406e-8d23-1ffea553f803');
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (210, 'gokulsundar4545', 'KFC chickens', '🎬 Reel by @KFC chickens: My new Reel 🔥 #balt\nhttps://reels-app-service.onrender.com/api/reel/50', 1, '2026-08-13 08:13:01', 'https://firebasestorage.googleapis.com/v0/b/thirai-tv.firebasestorage.app/o/reels_covers%2Fthumb_KFC_chickens_1786534872425.jpg?alt=media&token=8053e77a-be52-4d88-b793-a18ad85ccf8b');
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (211, 'gokulsundar4545', 'KFC chickens', '❤️ Liked your reel [reelId:49]', 1, '2026-08-13 08:19:19', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (212, 'gokulsundar4545', 'KFC chickens', '❤️ Liked your reel [reelId:49]', 1, '2026-08-13 08:19:30', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (213, 'gokulsundar4545', 'KFC chickens', '❤️ Liked your reel [reelId:49]', 1, '2026-08-13 08:19:40', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (214, 'gokulsundar4545', 'KFC chickens', '❤️ Liked your reel [reelId:49]', 1, '2026-08-13 08:20:04', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (215, 'gokulsundar4545', 'KFC chickens', '❤️ Liked your reel [reelId:49]', 1, '2026-08-13 08:20:14', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (216, 'gokulsundar4545', 'KFC chickens', '❤️ Liked your reel [reelId:50]', 1, '2026-08-13 08:20:26', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (217, 'gokulsundar4545', 'KFC chickens', '❤️ Liked your reel [reelId:50]', 1, '2026-08-13 08:20:52', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (218, 'gokulsundar4545', 'KFC chickens', '❤️ Liked your reel [reelId:44]', 1, '2026-08-13 08:20:58', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (219, 'gokulsundar4545', 'KFC chickens', '❤️ Liked your reel [reelId:49]', 1, '2026-08-13 08:31:39', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (220, 'gokulsundar4545', 'KFC chickens', '❤️ Liked your reel [reelId:49]', 1, '2026-08-13 08:31:49', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (221, 'gokulsundar4545', 'KFC chickens', '❤️ Liked your reel [reelId:50]', 1, '2026-08-13 08:31:54', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (222, 'gokulsundar4545', 'KFC chickens', '?? Liked your reel [reelId:50]', 1, '2026-08-13 08:58:41', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (223, 'gokulsundar4545', 'KFC chickens', 'started following your shop.', 1, '2026-08-13 09:08:19', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (224, 'gokulsundar4545', 'KFC chickens', 'liked your reel. [reelId:51]', 1, '2026-08-13 09:08:36', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (225, 'gokulsundar4545', 'KFC chickens', 'liked your reel. [reelId:50]', 1, '2026-08-13 09:08:46', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (226, 'KFC chickens', 'gokulsundar4545', 'replied to your comment. [reelId:51]', 1, '2026-08-13 09:09:07', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (227, 'gokulsundar4545', 'KFC chickens', 'commented on your reel. [reelId:51]', 1, '2026-08-13 09:09:48', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (228, 'KFC chickens', 'gokulsundar4545', 'replied to your comment. [reelId:51]', 1, '2026-08-13 09:10:06', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (229, 'gokulsundar4545', 'KFC chickens', 'replied to your comment. [reelId:51]', 1, '2026-08-13 09:11:13', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (230, 'gokulsundar4545', 'KFC chickens', 'started following your shop.', 1, '2026-08-13 09:11:33', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (231, 'gokulsundar4545', 'KFC chickens', 'Nfjdkrk', 1, '2026-08-13 09:13:34', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (232, 'gokulsundar4545', 'KFC chickens', 'Gvhjkhh', 1, '2026-08-13 09:13:46', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (233, 'gokulsundar4545', 'KFC chickens', 'started following your shop.', 1, '2026-08-13 09:18:23', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (234, 'gokulsundar4545', 'KFC chickens', 'started following your shop.', 1, '2026-08-13 09:18:34', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (235, 'gokulsundar4545', 'KFC chickens', 'started following your shop.', 1, '2026-08-13 09:18:40', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (236, 'gokulsundar4545', 'KFC chickens', 'started following your shop.', 1, '2026-08-13 09:18:52', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (237, 'gokulsundar4545', 'KFC chickens', 'liked your reel. [reelId:51]', 1, '2026-08-13 09:19:51', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (238, 'gokulsundar4545', 'KFC chickens', 'started following your shop.', 1, '2026-08-13 09:19:57', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (239, 'gokulsundar4545', 'KFC chickens', 'liked your reel. [reelId:51]', 1, '2026-08-13 09:28:59', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (240, 'gokulsundar4545', 'KFC chickens', 'started following your shop.', 1, '2026-08-13 09:30:01', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (241, 'gokulsundar4545', 'KFC chickens', '?? Liked your reel [reelId:50]', 1, '2026-08-13 09:30:33', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (242, 'gokulsundar4545', 'KFC chickens', 'started following your shop.', 1, '2026-08-13 09:35:14', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (243, 'gokulsundar4545', 'KFC chickens', 'started following your shop.', 1, '2026-08-13 09:35:40', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (244, 'gokulsundar4545', 'KFC chickens', 'started following your shop.', 1, '2026-08-13 09:35:47', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (245, 'gokulsundar4545', 'KFC chickens', 'started following your shop.', 1, '2026-08-13 09:37:57', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (246, 'gokulsundar4545', 'KFC chickens', 'started following your shop.', 1, '2026-08-13 09:38:05', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (247, 'gokulsundar4545', 'KFC chickens', 'started following your shop.', 1, '2026-08-13 09:38:10', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (248, 'gokulsundar4545', 'KFC chickens', 'started following your shop.', 1, '2026-08-13 09:38:40', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (249, 'gokulsundar4545', 'KFC chickens', 'liked your reel. [reelId:51]', 1, '2026-08-13 09:38:50', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (250, 'gokulsundar4545', 'KFC chickens', 'started following your shop.', 1, '2026-08-13 09:41:28', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (251, 'gokulsundar4545', 'KFC chickens', 'liked your reel. [reelId:51]', 1, '2026-08-13 09:41:36', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (252, 'gokulsundar4545', 'KFC chickens', 'started following your shop.', 1, '2026-08-13 09:41:51', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (253, 'gokulsundar4545', 'KFC chickens', 'liked your reel. [reelId:51]', 1, '2026-08-13 09:42:32', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (254, 'gokulsundar4545', 'KFC chickens', 'liked your reel. [reelId:51]', 1, '2026-08-13 09:42:43', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (255, 'gokulsundar4545', 'KFC chickens', 'started following your shop.', 1, '2026-08-13 09:49:18', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (256, 'gokulsundar4545', 'KFC chickens', 'liked your reel. [reelId:51]', 1, '2026-08-13 09:49:28', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (257, 'gokulsundar4545', 'KFC chickens', '?? Liked your reel [reelId:50]', 1, '2026-08-13 10:06:07', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (258, 'gokulsundar4545', 'KFC chickens', '?? Liked your reel [reelId:50]', 1, '2026-08-13 10:06:26', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (259, 'gokulsundar4545', 'KFC chickens', 'liked your reel. [reelId:51]', 1, '2026-08-13 10:06:46', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (260, 'gokulsundar4545', 'KFC chickens', 'started following your shop.', 1, '2026-08-13 10:06:53', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (261, 'gokulsundar4545', 'KFC chickens', 'started following your shop.', 1, '2026-08-13 10:07:01', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (262, 'gokulsundar4545', 'KFC chickens', 'commented on your reel. [reelId:51]', 1, '2026-08-13 10:07:33', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (263, 'KFC chickens', 'gokulsundar4545', 'replied to your comment. [reelId:51]', 1, '2026-08-13 10:07:58', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (264, 'gokulsundar4545', 'KFC chickens', 'replied to your comment. [reelId:51]', 1, '2026-08-13 10:10:56', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (265, 'gokulsundar4545', 'KFC chickens', 'replied to your comment. [reelId:51]', 1, '2026-08-13 10:11:52', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (266, 'gokulsundar4545', 'KFC chickens', 'replied to your comment. [reelId:51]', 1, '2026-08-13 10:12:17', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (267, 'gokulsundar4545', 'KFC chickens', 'commented on your reel. [reelId:51]', 1, '2026-08-13 10:12:52', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (268, 'KFC chickens', 'Myddpoints', '📷 Photo', 0, '2026-08-14 15:18:32', 'https://firebasestorage.googleapis.com/v0/b/thirai-tv.firebasestorage.app/o/chat_images%2Fchat_KFC%20chickens_1786720706844.jpg?alt=media&token=9b4ebb78-8ca7-48dd-9622-216adc3d5f97');
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (269, 'gokulsundar4545', 'KFC chickens', 'commented on your reel. [reelId:74]', 1, '2026-08-17 10:04:47', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (270, 'KFC chickens', 'gokulsundar4545', 'replied to your comment. [reelId:74]', 1, '2026-08-17 10:04:57', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (271, 'KFC chickens', 'Myddpoints', '🎬 Reel by @KFC chickens: My new Reel 🔥 #balt\nhttps://reels-app-service.onrender.com/api/reel/76', 0, '2026-08-17 10:50:15', 'https://firebasestorage.googleapis.com/v0/b/thirai-tv.firebasestorage.app/o/reels_covers%2Fthumb_KFC_chickens_1786963777256.jpg?alt=media&token=8e35b667-f99d-4058-83d9-74435cad73b1');
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (272, 'gokulsundar4545', 'KFC chickens', 'commented on your reel. [reelId:75]', 1, '2026-08-17 11:10:32', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (273, 'Myddpoints', 'KFC chickens', 'started following your shop.', 1, '2026-08-20 11:02:06', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (274, 'KFC chickens', 'Myddpoints', 'started following your shop.', 0, '2026-08-22 06:54:34', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (275, 'KFC chickens', 'Myddpoints', '🎬 Reel by @KFC chickens: My new Reel 🔥 #balt\nhttps://reels-app-service.onrender.com/api/reel/1787402879169', 0, '2026-08-22 12:56:02', 'https://firebasestorage.googleapis.com/v0/b/thirai-tv.firebasestorage.app/o/reels%2Fthumbnails%2Fthumb_KFC_chickens_1787402881021_auto_thumb_KFC_chickens_1787402881021.jpg?alt=media&token=631326c3-a09e-4970-baee-a3133166403a');
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (276, 'KFC chickens', 'Myddpoints', '🎬 Reel by @KFC chickens: My new Reel 🔥 #balt\nhttps://reels-app-service.onrender.com/api/reel/1787561650940', 0, '2026-08-24 09:04:15', 'https://firebasestorage.googleapis.com/v0/b/thirai-tv.firebasestorage.app/o/reels%2Fthumbnails%2Fthumb_KFC_chickens_1787561651155_auto_thumb_KFC_chickens_1787561651155.jpg?alt=media&token=42da8ed5-dcad-4d76-a3aa-b31b2d5218d1');
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (277, 'KFC chickens', 'Myddpoints', '🎬 Reel by @KFC chickens: My new Reel 🔥 #balt\nhttps://reels-app-service.onrender.com/api/reel/259', 0, '2026-08-24 10:27:29', 'https://firebasestorage.googleapis.com/v0/b/thirai-tv.firebasestorage.app/o/reels%2Fthumbnails%2Fthumb_KFC_chickens_1787566321458_auto_thumb_KFC_chickens_1787566321458.jpg?alt=media&token=d6718fab-1356-4d57-b67f-c66e8b9f73f5');
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (278, 'gokulsundar4545', 'KFC chickens', '🎬 Reel by @KFC chickens: My new Reel 🔥 #balt\nhttps://reels-app-service.onrender.com/api/reel/277', 1, '2026-08-24 19:30:20', 'https://firebasestorage.googleapis.com/v0/b/thirai-tv.firebasestorage.app/o/reels%2Fthumbnails%2Fthumb_KFC_chickens_1787587760284_auto_thumb_KFC_chickens_1787587760284.jpg?alt=media&token=d92f7b8b-9b8d-4dce-a9fe-1422d69648c2');
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (279, 'gokulsundar4545', 'Myddpoints', '🎬 Reel by @KFC chickens: My new Reel 🔥 #balt\nhttps://reels-app-service.onrender.com/api/reel/277', 0, '2026-08-24 19:30:21', 'https://firebasestorage.googleapis.com/v0/b/thirai-tv.firebasestorage.app/o/reels%2Fthumbnails%2Fthumb_KFC_chickens_1787587760284_auto_thumb_KFC_chickens_1787587760284.jpg?alt=media&token=d92f7b8b-9b8d-4dce-a9fe-1422d69648c2');
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (280, 'KFC chickens', 'sambal', 'started following your shop.', 1, '2026-08-26 19:10:41', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (281, 'sambal', 'KFC chickens', 'started following your shop.', 1, '2026-09-02 12:45:19', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (282, 'sambal', 'KFC chickens', 'started following your shop.', 1, '2026-09-02 12:48:11', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (283, 'sambal', 'KFC chickens', 'Hi', 1, '2026-09-14 11:20:12', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (284, 'KFC chickens', 'sambal', 'hi', 1, '2026-09-14 11:28:29', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (285, 'gokulsundar4545', 'ladz', 'started following your shop.', 1, '2026-09-14 14:20:02', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (286, 'ladz', 'Myddpoints', '🎬 Reel by @KFC chickens: My new Reel 🔥 #balt\nhttps://reels-app-service.onrender.com/api/reel/299', 0, '2026-09-14 14:29:17', 'https://firebasestorage.googleapis.com/v0/b/thirai-tv.firebasestorage.app/o/reels%2Fthumbnails%2Fthumb_KFC_chickens_1787649121124_IMG-20260824-WA0005.jpg?alt=media&token=646d89ce-2711-4e01-afd6-823911b3bed1');
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (287, 'gokulsundar4545', 'ladz', 'commented on your reel. [reelId:334]', 0, '2026-09-14 14:33:51', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (288, 'gokulsundar4545', 'ladz', 'commented on your reel. [reelId:334]', 0, '2026-09-14 14:35:35', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (289, 'gokulsundar4545', 'sambal', 'liked your reel. [reelId:332]', 0, '2026-09-14 15:23:05', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (290, 'gokulsundar4545', 'KFC chickens', 'liked your reel. [reelId:299]', 1, '2026-09-14 15:23:12', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (291, 'gokulsundar4545', 'ladz', 'liked your reel. [reelId:336]', 0, '2026-09-15 12:26:50', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (292, 'gokulsundar4545', 'ladz', 'liked your reel. [reelId:334]', 0, '2026-09-15 12:26:51', NULL);
INSERT INTO `chat_messages` (`id`, `sender_username`, `receiver_username`, `message_text`, `is_read`, `created_at`, `image_url`) VALUES (293, 'gokulsundar4545', 'ladz', 'started following your shop.', 0, '2026-09-15 12:27:10', NULL);

-- --------------------------------------------------------
-- Table structure for table `collaborative_playlist_songs`
-- --------------------------------------------------------
DROP TABLE IF EXISTS `collaborative_playlist_songs`;
CREATE TABLE "collaborative_playlist_songs" (
  "id" int NOT NULL AUTO_INCREMENT,
  "playlistId" int NOT NULL,
  "songId" int NOT NULL,
  "addedById" int NOT NULL,
  "createdAt" datetime NOT NULL,
  "updatedAt" datetime NOT NULL,
  PRIMARY KEY ("id"),
  UNIQUE KEY "collaborative_playlist_songs_playlist_id_song_id" ("playlistId","songId"),
  KEY "songId" ("songId"),
  KEY "addedById" ("addedById"),
  CONSTRAINT "collaborative_playlist_songs_ibfk_151" FOREIGN KEY ("playlistId") REFERENCES "collaborative_playlists" ("id") ON DELETE CASCADE ON UPDATE CASCADE,
  CONSTRAINT "collaborative_playlist_songs_ibfk_152" FOREIGN KEY ("songId") REFERENCES "songs" ("id") ON DELETE CASCADE ON UPDATE CASCADE,
  CONSTRAINT "collaborative_playlist_songs_ibfk_153" FOREIGN KEY ("addedById") REFERENCES "users" ("id") ON DELETE CASCADE ON UPDATE CASCADE
);

-- Dumping data for table `collaborative_playlist_songs` (15 rows)
INSERT INTO `collaborative_playlist_songs` (`id`, `playlistId`, `songId`, `addedById`, `createdAt`, `updatedAt`) VALUES (1, 1, 398, 13, '2026-07-13 13:17:55', '2026-07-13 13:17:55');
INSERT INTO `collaborative_playlist_songs` (`id`, `playlistId`, `songId`, `addedById`, `createdAt`, `updatedAt`) VALUES (6, 1, 292, 13, '2026-07-13 13:23:16', '2026-07-13 13:23:16');
INSERT INTO `collaborative_playlist_songs` (`id`, `playlistId`, `songId`, `addedById`, `createdAt`, `updatedAt`) VALUES (8, 1, 270, 13, '2026-07-13 13:29:41', '2026-07-13 13:29:41');
INSERT INTO `collaborative_playlist_songs` (`id`, `playlistId`, `songId`, `addedById`, `createdAt`, `updatedAt`) VALUES (9, 1, 269, 12, '2026-07-13 13:38:03', '2026-07-13 13:38:03');
INSERT INTO `collaborative_playlist_songs` (`id`, `playlistId`, `songId`, `addedById`, `createdAt`, `updatedAt`) VALUES (11, 1, 351, 13, '2026-07-13 13:44:25', '2026-07-13 13:44:25');
INSERT INTO `collaborative_playlist_songs` (`id`, `playlistId`, `songId`, `addedById`, `createdAt`, `updatedAt`) VALUES (12, 1, 287, 13, '2026-07-13 14:19:57', '2026-07-13 14:19:57');
INSERT INTO `collaborative_playlist_songs` (`id`, `playlistId`, `songId`, `addedById`, `createdAt`, `updatedAt`) VALUES (13, 1, 298, 13, '2026-07-13 14:20:23', '2026-07-13 14:20:23');
INSERT INTO `collaborative_playlist_songs` (`id`, `playlistId`, `songId`, `addedById`, `createdAt`, `updatedAt`) VALUES (14, 1, 304, 13, '2026-07-13 14:24:58', '2026-07-13 14:24:58');
INSERT INTO `collaborative_playlist_songs` (`id`, `playlistId`, `songId`, `addedById`, `createdAt`, `updatedAt`) VALUES (15, 1, 302, 13, '2026-07-13 14:40:26', '2026-07-13 14:40:26');
INSERT INTO `collaborative_playlist_songs` (`id`, `playlistId`, `songId`, `addedById`, `createdAt`, `updatedAt`) VALUES (16, 2, 268, 13, '2026-07-13 15:50:25', '2026-07-13 15:50:25');
INSERT INTO `collaborative_playlist_songs` (`id`, `playlistId`, `songId`, `addedById`, `createdAt`, `updatedAt`) VALUES (17, 2, 278, 13, '2026-07-13 15:50:27', '2026-07-13 15:50:27');
INSERT INTO `collaborative_playlist_songs` (`id`, `playlistId`, `songId`, `addedById`, `createdAt`, `updatedAt`) VALUES (18, 2, 306, 13, '2026-07-13 15:50:29', '2026-07-13 15:50:29');
INSERT INTO `collaborative_playlist_songs` (`id`, `playlistId`, `songId`, `addedById`, `createdAt`, `updatedAt`) VALUES (20, 2, 287, 13, '2026-07-13 15:50:32', '2026-07-13 15:50:32');
INSERT INTO `collaborative_playlist_songs` (`id`, `playlistId`, `songId`, `addedById`, `createdAt`, `updatedAt`) VALUES (21, 2, 257, 13, '2026-07-13 15:50:33', '2026-07-13 15:50:33');
INSERT INTO `collaborative_playlist_songs` (`id`, `playlistId`, `songId`, `addedById`, `createdAt`, `updatedAt`) VALUES (22, 2, 358, 13, '2026-07-13 15:50:35', '2026-07-13 15:50:35');

-- --------------------------------------------------------
-- Table structure for table `collaborative_playlist_users`
-- --------------------------------------------------------
DROP TABLE IF EXISTS `collaborative_playlist_users`;
CREATE TABLE "collaborative_playlist_users" (
  "id" int NOT NULL AUTO_INCREMENT,
  "playlistId" int NOT NULL,
  "userId" int NOT NULL,
  "createdAt" datetime NOT NULL,
  "updatedAt" datetime NOT NULL,
  PRIMARY KEY ("id"),
  UNIQUE KEY "collaborative_playlist_users_playlist_id_user_id" ("playlistId","userId"),
  KEY "userId" ("userId"),
  CONSTRAINT "collaborative_playlist_users_ibfk_101" FOREIGN KEY ("playlistId") REFERENCES "collaborative_playlists" ("id") ON DELETE CASCADE ON UPDATE CASCADE,
  CONSTRAINT "collaborative_playlist_users_ibfk_102" FOREIGN KEY ("userId") REFERENCES "users" ("id") ON DELETE CASCADE ON UPDATE CASCADE
);

-- Dumping data for table `collaborative_playlist_users` (4 rows)
INSERT INTO `collaborative_playlist_users` (`id`, `playlistId`, `userId`, `createdAt`, `updatedAt`) VALUES (1, 1, 13, '2026-07-13 13:12:33', '2026-07-13 13:12:33');
INSERT INTO `collaborative_playlist_users` (`id`, `playlistId`, `userId`, `createdAt`, `updatedAt`) VALUES (2, 1, 12, '2026-07-13 13:15:04', '2026-07-13 13:15:04');
INSERT INTO `collaborative_playlist_users` (`id`, `playlistId`, `userId`, `createdAt`, `updatedAt`) VALUES (3, 2, 13, '2026-07-13 15:22:43', '2026-07-13 15:22:43');
INSERT INTO `collaborative_playlist_users` (`id`, `playlistId`, `userId`, `createdAt`, `updatedAt`) VALUES (4, 3, 13, '2026-07-14 14:25:14', '2026-07-14 14:25:14');

-- --------------------------------------------------------
-- Table structure for table `collaborative_playlists`
-- --------------------------------------------------------
DROP TABLE IF EXISTS `collaborative_playlists`;
CREATE TABLE "collaborative_playlists" (
  "id" int NOT NULL AUTO_INCREMENT,
  "name" varchar(255) NOT NULL,
  "inviteCode" varchar(255) NOT NULL,
  "ownerId" int NOT NULL,
  "imageUrl" varchar(255) DEFAULT NULL,
  "createdAt" datetime NOT NULL,
  "updatedAt" datetime NOT NULL,
  "adminOnlyRemove" tinyint(1) DEFAULT '0',
  PRIMARY KEY ("id"),
  UNIQUE KEY "inviteCode" ("inviteCode"),
  UNIQUE KEY "inviteCode_2" ("inviteCode"),
  UNIQUE KEY "inviteCode_3" ("inviteCode"),
  UNIQUE KEY "inviteCode_4" ("inviteCode"),
  UNIQUE KEY "inviteCode_5" ("inviteCode"),
  UNIQUE KEY "inviteCode_6" ("inviteCode"),
  UNIQUE KEY "inviteCode_7" ("inviteCode"),
  UNIQUE KEY "inviteCode_8" ("inviteCode"),
  UNIQUE KEY "inviteCode_9" ("inviteCode"),
  UNIQUE KEY "inviteCode_10" ("inviteCode"),
  UNIQUE KEY "inviteCode_11" ("inviteCode"),
  UNIQUE KEY "inviteCode_12" ("inviteCode"),
  UNIQUE KEY "inviteCode_13" ("inviteCode"),
  UNIQUE KEY "inviteCode_14" ("inviteCode"),
  UNIQUE KEY "inviteCode_15" ("inviteCode"),
  UNIQUE KEY "inviteCode_16" ("inviteCode"),
  UNIQUE KEY "inviteCode_17" ("inviteCode"),
  UNIQUE KEY "inviteCode_18" ("inviteCode"),
  UNIQUE KEY "inviteCode_19" ("inviteCode"),
  UNIQUE KEY "inviteCode_20" ("inviteCode"),
  UNIQUE KEY "inviteCode_21" ("inviteCode"),
  UNIQUE KEY "inviteCode_22" ("inviteCode"),
  UNIQUE KEY "inviteCode_23" ("inviteCode"),
  UNIQUE KEY "inviteCode_24" ("inviteCode"),
  UNIQUE KEY "inviteCode_25" ("inviteCode"),
  UNIQUE KEY "inviteCode_26" ("inviteCode"),
  UNIQUE KEY "inviteCode_27" ("inviteCode"),
  UNIQUE KEY "inviteCode_28" ("inviteCode"),
  UNIQUE KEY "inviteCode_29" ("inviteCode"),
  UNIQUE KEY "inviteCode_30" ("inviteCode"),
  UNIQUE KEY "inviteCode_31" ("inviteCode"),
  UNIQUE KEY "inviteCode_32" ("inviteCode"),
  UNIQUE KEY "inviteCode_33" ("inviteCode"),
  UNIQUE KEY "inviteCode_34" ("inviteCode"),
  UNIQUE KEY "inviteCode_35" ("inviteCode"),
  UNIQUE KEY "inviteCode_36" ("inviteCode"),
  UNIQUE KEY "inviteCode_37" ("inviteCode"),
  UNIQUE KEY "inviteCode_38" ("inviteCode"),
  UNIQUE KEY "inviteCode_39" ("inviteCode"),
  UNIQUE KEY "inviteCode_40" ("inviteCode"),
  UNIQUE KEY "inviteCode_41" ("inviteCode"),
  UNIQUE KEY "inviteCode_42" ("inviteCode"),
  UNIQUE KEY "inviteCode_43" ("inviteCode"),
  UNIQUE KEY "inviteCode_44" ("inviteCode"),
  UNIQUE KEY "inviteCode_45" ("inviteCode"),
  UNIQUE KEY "inviteCode_46" ("inviteCode"),
  UNIQUE KEY "inviteCode_47" ("inviteCode"),
  UNIQUE KEY "inviteCode_48" ("inviteCode"),
  UNIQUE KEY "inviteCode_49" ("inviteCode"),
  UNIQUE KEY "inviteCode_50" ("inviteCode"),
  UNIQUE KEY "inviteCode_51" ("inviteCode"),
  KEY "ownerId" ("ownerId"),
  CONSTRAINT "collaborative_playlists_ibfk_1" FOREIGN KEY ("ownerId") REFERENCES "users" ("id") ON DELETE CASCADE ON UPDATE CASCADE
);

-- Dumping data for table `collaborative_playlists` (3 rows)
INSERT INTO `collaborative_playlists` (`id`, `name`, `inviteCode`, `ownerId`, `imageUrl`, `createdAt`, `updatedAt`, `adminOnlyRemove`) VALUES (1, 'trip', 'df910fb722a7283e', 13, 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783933777499-303923964.jpg', '2026-07-13 13:12:33', '2026-07-14 15:44:18', 1);
INSERT INTO `collaborative_playlists` (`id`, `name`, `inviteCode`, `ownerId`, `imageUrl`, `createdAt`, `updatedAt`, `adminOnlyRemove`) VALUES (2, 'gg', 'a61c6ea4bc943941', 13, 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783586053948-985865165.jpg', '2026-07-13 15:22:43', '2026-07-13 15:50:26', 0);
INSERT INTO `collaborative_playlists` (`id`, `name`, `inviteCode`, `ownerId`, `imageUrl`, `createdAt`, `updatedAt`, `adminOnlyRemove`) VALUES (3, 'ytr', '39382fad692caefa', 13, NULL, '2026-07-14 14:25:13', '2026-07-14 14:25:13', 0);

-- --------------------------------------------------------
-- Table structure for table `followers`
-- --------------------------------------------------------
DROP TABLE IF EXISTS `followers`;
CREATE TABLE "followers" (
  "id" int NOT NULL AUTO_INCREMENT,
  "followerId" int NOT NULL,
  "followingId" int NOT NULL,
  "created_at" datetime NOT NULL,
  "updated_at" datetime NOT NULL,
  PRIMARY KEY ("id"),
  UNIQUE KEY "followers_followerId_followingId_unique" ("followerId","followingId"),
  UNIQUE KEY "followers_follower_id_following_id" ("followerId","followingId"),
  KEY "followingId" ("followingId"),
  CONSTRAINT "followers_ibfk_1" FOREIGN KEY ("followerId") REFERENCES "reels_users" ("id") ON DELETE CASCADE ON UPDATE CASCADE,
  CONSTRAINT "followers_ibfk_2" FOREIGN KEY ("followingId") REFERENCES "reels_users" ("id") ON DELETE CASCADE ON UPDATE CASCADE
);

-- Dumping data for table `followers` (5 rows)
INSERT INTO `followers` (`id`, `followerId`, `followingId`, `created_at`, `updated_at`) VALUES (22, 5, 4, '2026-08-10 13:21:12', '2026-08-10 13:21:12');
INSERT INTO `followers` (`id`, `followerId`, `followingId`, `created_at`, `updated_at`) VALUES (72, 5, 6, '2026-08-13 10:07:03', '2026-08-13 10:07:03');
INSERT INTO `followers` (`id`, `followerId`, `followingId`, `created_at`, `updated_at`) VALUES (73, 4, 6, '2026-08-20 11:02:07', '2026-08-20 11:02:07');
INSERT INTO `followers` (`id`, `followerId`, `followingId`, `created_at`, `updated_at`) VALUES (74, 6, 4, '2026-08-22 06:54:36', '2026-08-22 06:54:36');
INSERT INTO `followers` (`id`, `followerId`, `followingId`, `created_at`, `updated_at`) VALUES (81, 5, 22, '2026-09-15 12:27:12', '2026-09-15 12:27:12');

-- --------------------------------------------------------
-- Table structure for table `follows`
-- --------------------------------------------------------
DROP TABLE IF EXISTS `follows`;
CREATE TABLE "follows" (
  "id" int NOT NULL AUTO_INCREMENT,
  "userId" int NOT NULL,
  "artistId" int NOT NULL,
  "createdAt" datetime NOT NULL,
  "updatedAt" datetime NOT NULL,
  PRIMARY KEY ("id"),
  UNIQUE KEY "follows_user_id_artist_id" ("userId","artistId"),
  KEY "artistId" ("artistId"),
  CONSTRAINT "follows_ibfk_115" FOREIGN KEY ("userId") REFERENCES "users" ("id") ON DELETE CASCADE ON UPDATE CASCADE,
  CONSTRAINT "follows_ibfk_116" FOREIGN KEY ("artistId") REFERENCES "categories" ("id") ON DELETE CASCADE ON UPDATE CASCADE
);

-- --------------------------------------------------------
-- Table structure for table `likes`
-- --------------------------------------------------------
DROP TABLE IF EXISTS `likes`;
CREATE TABLE "likes" (
  "id" int NOT NULL AUTO_INCREMENT,
  "userId" int NOT NULL,
  "categoryId" int DEFAULT NULL,
  "songId" int DEFAULT NULL,
  "createdAt" datetime NOT NULL,
  "updatedAt" datetime NOT NULL,
  PRIMARY KEY ("id"),
  UNIQUE KEY "likes_user_id_category_id" ("userId","categoryId"),
  UNIQUE KEY "likes_user_id_song_id" ("userId","songId"),
  KEY "categoryId" ("categoryId"),
  KEY "songId" ("songId"),
  CONSTRAINT "likes_ibfk_172" FOREIGN KEY ("userId") REFERENCES "users" ("id") ON DELETE CASCADE ON UPDATE CASCADE,
  CONSTRAINT "likes_ibfk_173" FOREIGN KEY ("categoryId") REFERENCES "categories" ("id") ON DELETE SET NULL ON UPDATE CASCADE,
  CONSTRAINT "likes_ibfk_174" FOREIGN KEY ("songId") REFERENCES "songs" ("id") ON DELETE SET NULL ON UPDATE CASCADE
);

-- Dumping data for table `likes` (7 rows)
INSERT INTO `likes` (`id`, `userId`, `categoryId`, `songId`, `createdAt`, `updatedAt`) VALUES (11, 12, NULL, 292, '2026-07-13 11:29:36', '2026-07-13 11:29:36');
INSERT INTO `likes` (`id`, `userId`, `categoryId`, `songId`, `createdAt`, `updatedAt`) VALUES (12, 13, NULL, 292, '2026-07-13 11:29:50', '2026-07-13 11:29:50');
INSERT INTO `likes` (`id`, `userId`, `categoryId`, `songId`, `createdAt`, `updatedAt`) VALUES (13, 12, NULL, 293, '2026-07-13 11:30:03', '2026-07-13 11:30:03');
INSERT INTO `likes` (`id`, `userId`, `categoryId`, `songId`, `createdAt`, `updatedAt`) VALUES (14, 13, NULL, 294, '2026-07-13 11:30:21', '2026-07-13 11:30:21');
INSERT INTO `likes` (`id`, `userId`, `categoryId`, `songId`, `createdAt`, `updatedAt`) VALUES (15, 13, NULL, 287, '2026-07-13 11:37:51', '2026-07-13 11:37:51');
INSERT INTO `likes` (`id`, `userId`, `categoryId`, `songId`, `createdAt`, `updatedAt`) VALUES (16, 13, NULL, 291, '2026-07-13 11:42:22', '2026-07-13 11:42:22');
INSERT INTO `likes` (`id`, `userId`, `categoryId`, `songId`, `createdAt`, `updatedAt`) VALUES (17, 13, NULL, 289, '2026-07-13 11:46:57', '2026-07-13 11:46:57');

-- --------------------------------------------------------
-- Table structure for table `menu_items`
-- --------------------------------------------------------
DROP TABLE IF EXISTS `menu_items`;
CREATE TABLE "menu_items" (
  "id" int NOT NULL AUTO_INCREMENT,
  "menuType" enum('top','bottom') NOT NULL,
  "menuName" varchar(255) NOT NULL,
  "menuStatusId" int NOT NULL DEFAULT '1',
  "menuStatus" varchar(255) NOT NULL DEFAULT 'Active',
  "menuActiveIcon" varchar(255) NOT NULL,
  "menuInActiveIcon" varchar(255) NOT NULL,
  "sortOrder" int NOT NULL DEFAULT '1',
  "createdAt" datetime NOT NULL,
  "updatedAt" datetime NOT NULL,
  PRIMARY KEY ("id")
);

-- Dumping data for table `menu_items` (7 rows)
INSERT INTO `menu_items` (`id`, `menuType`, `menuName`, `menuStatusId`, `menuStatus`, `menuActiveIcon`, `menuInActiveIcon`, `sortOrder`, `createdAt`, `updatedAt`) VALUES (1, 'bottom', 'Home', 1, 'Active', 'home', 'home', 1, '2026-04-28 13:15:24', '2026-07-08 15:26:20');
INSERT INTO `menu_items` (`id`, `menuType`, `menuName`, `menuStatusId`, `menuStatus`, `menuActiveIcon`, `menuInActiveIcon`, `sortOrder`, `createdAt`, `updatedAt`) VALUES (2, 'bottom', 'Search', 1, 'Active', 'search', 'search', 2, '2026-04-28 13:15:39', '2026-07-08 15:26:30');
INSERT INTO `menu_items` (`id`, `menuType`, `menuName`, `menuStatusId`, `menuStatus`, `menuActiveIcon`, `menuInActiveIcon`, `sortOrder`, `createdAt`, `updatedAt`) VALUES (3, 'bottom', 'Library', 1, 'Active', 'library', 'library', 1, '2026-04-28 13:16:05', '2026-07-08 15:26:25');
INSERT INTO `menu_items` (`id`, `menuType`, `menuName`, `menuStatusId`, `menuStatus`, `menuActiveIcon`, `menuInActiveIcon`, `sortOrder`, `createdAt`, `updatedAt`) VALUES (4, 'top', 'All', 1, 'Active', 'All', 'all', 1, '2026-04-28 13:17:48', '2026-07-08 15:26:03');
INSERT INTO `menu_items` (`id`, `menuType`, `menuName`, `menuStatusId`, `menuStatus`, `menuActiveIcon`, `menuInActiveIcon`, `sortOrder`, `createdAt`, `updatedAt`) VALUES (5, 'top', 'Artist', 1, 'Active', 'artist', 'artist', 5, '2026-04-28 13:18:26', '2026-07-08 15:25:56');
INSERT INTO `menu_items` (`id`, `menuType`, `menuName`, `menuStatusId`, `menuStatus`, `menuActiveIcon`, `menuInActiveIcon`, `sortOrder`, `createdAt`, `updatedAt`) VALUES (6, 'top', 'Divotional', 1, 'Active', 'divotional', 'divotional', 6, '2026-04-28 13:19:04', '2026-07-08 15:26:08');
INSERT INTO `menu_items` (`id`, `menuType`, `menuName`, `menuStatusId`, `menuStatus`, `menuActiveIcon`, `menuInActiveIcon`, `sortOrder`, `createdAt`, `updatedAt`) VALUES (7, 'bottom', 'Create', 1, 'Active', 'create', 'create', 3, '2026-07-08 10:23:56', '2026-07-08 15:26:37');

-- --------------------------------------------------------
-- Table structure for table `playlist_items`
-- --------------------------------------------------------
DROP TABLE IF EXISTS `playlist_items`;
CREATE TABLE "playlist_items" (
  "id" int NOT NULL AUTO_INCREMENT,
  "playlistId" int NOT NULL,
  "categoryId" int DEFAULT NULL,
  "songId" int DEFAULT NULL,
  "createdAt" datetime NOT NULL,
  "updatedAt" datetime NOT NULL,
  PRIMARY KEY ("id"),
  KEY "playlistId" ("playlistId"),
  KEY "categoryId" ("categoryId"),
  KEY "songId" ("songId"),
  CONSTRAINT "playlist_items_ibfk_172" FOREIGN KEY ("playlistId") REFERENCES "playlists" ("id") ON DELETE CASCADE ON UPDATE CASCADE,
  CONSTRAINT "playlist_items_ibfk_173" FOREIGN KEY ("categoryId") REFERENCES "categories" ("id") ON DELETE SET NULL ON UPDATE CASCADE,
  CONSTRAINT "playlist_items_ibfk_174" FOREIGN KEY ("songId") REFERENCES "songs" ("id") ON DELETE SET NULL ON UPDATE CASCADE
);

-- --------------------------------------------------------
-- Table structure for table `playlists`
-- --------------------------------------------------------
DROP TABLE IF EXISTS `playlists`;
CREATE TABLE "playlists" (
  "id" int NOT NULL AUTO_INCREMENT,
  "userId" int NOT NULL,
  "name" varchar(255) NOT NULL,
  "image" varchar(255) DEFAULT NULL,
  "createdAt" datetime NOT NULL,
  "updatedAt" datetime NOT NULL,
  PRIMARY KEY ("id"),
  KEY "userId" ("userId"),
  CONSTRAINT "playlists_ibfk_1" FOREIGN KEY ("userId") REFERENCES "users" ("id") ON DELETE CASCADE ON UPDATE CASCADE
);

-- --------------------------------------------------------
-- Table structure for table `recently_played`
-- --------------------------------------------------------
DROP TABLE IF EXISTS `recently_played`;
CREATE TABLE "recently_played" (
  "id" int NOT NULL AUTO_INCREMENT,
  "userId" int NOT NULL,
  "categoryId" int NOT NULL,
  "playedAt" datetime DEFAULT NULL,
  PRIMARY KEY ("id"),
  KEY "userId" ("userId"),
  KEY "categoryId" ("categoryId"),
  CONSTRAINT "recently_played_ibfk_115" FOREIGN KEY ("userId") REFERENCES "users" ("id") ON DELETE CASCADE ON UPDATE CASCADE,
  CONSTRAINT "recently_played_ibfk_116" FOREIGN KEY ("categoryId") REFERENCES "categories" ("id") ON DELETE CASCADE ON UPDATE CASCADE
);

-- Dumping data for table `recently_played` (35 rows)
INSERT INTO `recently_played` (`id`, `userId`, `categoryId`, `playedAt`) VALUES (73, 12, 42, '2026-07-13 11:29:08');
INSERT INTO `recently_played` (`id`, `userId`, `categoryId`, `playedAt`) VALUES (74, 12, 41, '2026-07-13 11:11:05');
INSERT INTO `recently_played` (`id`, `userId`, `categoryId`, `playedAt`) VALUES (75, 12, 40, '2026-07-12 11:37:06');
INSERT INTO `recently_played` (`id`, `userId`, `categoryId`, `playedAt`) VALUES (76, 12, 51, '2026-07-12 11:38:49');
INSERT INTO `recently_played` (`id`, `userId`, `categoryId`, `playedAt`) VALUES (77, 12, 39, '2026-07-13 13:37:53');
INSERT INTO `recently_played` (`id`, `userId`, `categoryId`, `playedAt`) VALUES (78, 12, 43, '2026-07-11 17:50:41');
INSERT INTO `recently_played` (`id`, `userId`, `categoryId`, `playedAt`) VALUES (79, 12, 38, '2026-07-10 13:44:39');
INSERT INTO `recently_played` (`id`, `userId`, `categoryId`, `playedAt`) VALUES (80, 12, 44, '2026-07-12 11:39:54');
INSERT INTO `recently_played` (`id`, `userId`, `categoryId`, `playedAt`) VALUES (81, 12, 50, '2026-07-10 15:50:22');
INSERT INTO `recently_played` (`id`, `userId`, `categoryId`, `playedAt`) VALUES (84, 12, 53, '2026-07-13 10:13:28');
INSERT INTO `recently_played` (`id`, `userId`, `categoryId`, `playedAt`) VALUES (85, 13, 43, '2026-07-13 14:40:05');
INSERT INTO `recently_played` (`id`, `userId`, `categoryId`, `playedAt`) VALUES (86, 13, 42, '2026-07-16 18:02:10');
INSERT INTO `recently_played` (`id`, `userId`, `categoryId`, `playedAt`) VALUES (87, 13, 41, '2026-07-16 17:59:31');
INSERT INTO `recently_played` (`id`, `userId`, `categoryId`, `playedAt`) VALUES (88, 13, 52, '2026-07-16 20:02:17');
INSERT INTO `recently_played` (`id`, `userId`, `categoryId`, `playedAt`) VALUES (89, 13, 37, '2026-07-13 13:37:23');
INSERT INTO `recently_played` (`id`, `userId`, `categoryId`, `playedAt`) VALUES (90, 13, 39, '2026-07-16 18:02:34');
INSERT INTO `recently_played` (`id`, `userId`, `categoryId`, `playedAt`) VALUES (91, 13, 51, '2026-07-13 14:33:35');
INSERT INTO `recently_played` (`id`, `userId`, `categoryId`, `playedAt`) VALUES (92, 13, 53, '2026-07-16 20:02:15');
INSERT INTO `recently_played` (`id`, `userId`, `categoryId`, `playedAt`) VALUES (93, 13, 44, '2026-07-16 18:04:08');
INSERT INTO `recently_played` (`id`, `userId`, `categoryId`, `playedAt`) VALUES (94, 15, 38, '2026-07-17 12:05:49');
INSERT INTO `recently_played` (`id`, `userId`, `categoryId`, `playedAt`) VALUES (95, 13, 45, '2026-07-14 14:34:36');
INSERT INTO `recently_played` (`id`, `userId`, `categoryId`, `playedAt`) VALUES (96, 15, 42, '2026-07-15 13:13:27');
INSERT INTO `recently_played` (`id`, `userId`, `categoryId`, `playedAt`) VALUES (97, 15, 41, '2026-07-15 13:44:51');
INSERT INTO `recently_played` (`id`, `userId`, `categoryId`, `playedAt`) VALUES (98, 15, 43, '2026-07-15 13:43:12');
INSERT INTO `recently_played` (`id`, `userId`, `categoryId`, `playedAt`) VALUES (99, 15, 53, '2026-07-15 14:21:53');
INSERT INTO `recently_played` (`id`, `userId`, `categoryId`, `playedAt`) VALUES (100, 13, 55, '2026-07-16 12:54:25');
INSERT INTO `recently_played` (`id`, `userId`, `categoryId`, `playedAt`) VALUES (101, 13, 54, '2026-07-16 12:54:25');
INSERT INTO `recently_played` (`id`, `userId`, `categoryId`, `playedAt`) VALUES (102, 13, 34, '2026-07-16 18:04:04');
INSERT INTO `recently_played` (`id`, `userId`, `categoryId`, `playedAt`) VALUES (103, 13, 34, '2026-07-16 12:54:01');
INSERT INTO `recently_played` (`id`, `userId`, `categoryId`, `playedAt`) VALUES (104, 13, 38, '2026-07-16 17:59:23');
INSERT INTO `recently_played` (`id`, `userId`, `categoryId`, `playedAt`) VALUES (105, 13, 40, '2026-07-16 18:00:15');
INSERT INTO `recently_played` (`id`, `userId`, `categoryId`, `playedAt`) VALUES (106, 13, 48, '2026-07-16 18:01:00');
INSERT INTO `recently_played` (`id`, `userId`, `categoryId`, `playedAt`) VALUES (107, 16, 37, '2026-07-17 13:23:53');
INSERT INTO `recently_played` (`id`, `userId`, `categoryId`, `playedAt`) VALUES (108, 16, 41, '2026-07-17 14:00:55');
INSERT INTO `recently_played` (`id`, `userId`, `categoryId`, `playedAt`) VALUES (109, 16, 43, '2026-07-17 20:24:13');

-- --------------------------------------------------------
-- Table structure for table `reel_comments`
-- --------------------------------------------------------
DROP TABLE IF EXISTS `reel_comments`;
CREATE TABLE "reel_comments" (
  "id" int NOT NULL AUTO_INCREMENT,
  "reel_id" int NOT NULL,
  "parent_id" int DEFAULT NULL,
  "username" varchar(255) NOT NULL,
  "userPhoto" varchar(255) DEFAULT NULL,
  "name" varchar(255) DEFAULT NULL,
  "commentText" text NOT NULL,
  "likes" int NOT NULL DEFAULT '0',
  "isAuthor" tinyint(1) NOT NULL DEFAULT '0',
  "created_at" datetime NOT NULL,
  "updated_at" datetime NOT NULL,
  PRIMARY KEY ("id")
);

-- Dumping data for table `reel_comments` (56 rows)
INSERT INTO `reel_comments` (`id`, `reel_id`, `parent_id`, `username`, `userPhoto`, `name`, `commentText`, `likes`, `isAuthor`, `created_at`, `updated_at`) VALUES (1, 19, NULL, 'Myddpoints', 'https://reels-app-service.onrender.com/uploads/avatar_1785857890776.jpg', 'Myddpoints', 'hi', 0, 1, '2026-08-05 08:11:36', '2026-08-05 08:11:36');
INSERT INTO `reel_comments` (`id`, `reel_id`, `parent_id`, `username`, `userPhoto`, `name`, `commentText`, `likes`, `isAuthor`, `created_at`, `updated_at`) VALUES (2, 19, 1, 'Myddpoints', 'https://reels-app-service.onrender.com/uploads/avatar_1785857890776.jpg', 'Myddpoints', '@Myddpoints hlo', 0, 1, '2026-08-05 08:11:47', '2026-08-05 08:11:47');
INSERT INTO `reel_comments` (`id`, `reel_id`, `parent_id`, `username`, `userPhoto`, `name`, `commentText`, `likes`, `isAuthor`, `created_at`, `updated_at`) VALUES (3, 19, 2, 'gokulsundar4545', 'https://images.unsplash.com/photo-1568901346375-23c9450c58cd?w=150', 'gokulsundar4545', '@Myddpoints ghgh', 0, 0, '2026-08-05 08:12:51', '2026-08-05 08:12:51');
INSERT INTO `reel_comments` (`id`, `reel_id`, `parent_id`, `username`, `userPhoto`, `name`, `commentText`, `likes`, `isAuthor`, `created_at`, `updated_at`) VALUES (4, 19, NULL, 'gokulsundar4545', 'https://images.unsplash.com/photo-1568901346375-23c9450c58cd?w=150', 'gokulsundar4545', 'gg', 0, 0, '2026-08-05 08:12:58', '2026-08-05 08:12:58');
INSERT INTO `reel_comments` (`id`, `reel_id`, `parent_id`, `username`, `userPhoto`, `name`, `commentText`, `likes`, `isAuthor`, `created_at`, `updated_at`) VALUES (5, 19, 2, 'gokulsundar4545', 'https://images.unsplash.com/photo-1568901346375-23c9450c58cd?w=150', 'gokulsundar4545', '@Myddpoints gh', 0, 0, '2026-08-05 08:13:04', '2026-08-05 08:13:04');
INSERT INTO `reel_comments` (`id`, `reel_id`, `parent_id`, `username`, `userPhoto`, `name`, `commentText`, `likes`, `isAuthor`, `created_at`, `updated_at`) VALUES (6, 19, 2, 'gokulsundar4545', 'https://images.unsplash.com/photo-1568901346375-23c9450c58cd?w=150', 'gokulsundar4545', '@Myddpoints gghh', 0, 0, '2026-08-05 08:13:42', '2026-08-05 08:13:42');
INSERT INTO `reel_comments` (`id`, `reel_id`, `parent_id`, `username`, `userPhoto`, `name`, `commentText`, `likes`, `isAuthor`, `created_at`, `updated_at`) VALUES (7, 19, 2, 'Myddpoints', 'https://reels-app-service.onrender.com/uploads/avatar_1785857890776.jpg', 'Myddpoints', '@Myddpoints vvn', 0, 1, '2026-08-05 08:30:17', '2026-08-05 08:30:17');
INSERT INTO `reel_comments` (`id`, `reel_id`, `parent_id`, `username`, `userPhoto`, `name`, `commentText`, `likes`, `isAuthor`, `created_at`, `updated_at`) VALUES (8, 19, 4, 'Myddpoints', 'https://reels-app-service.onrender.com/uploads/avatar_1785857890776.jpg', 'Myddpoints', '@gokulsundar4545 gggh😍👏👏🙌😍😂', 0, 1, '2026-08-05 14:50:32', '2026-08-05 14:50:32');
INSERT INTO `reel_comments` (`id`, `reel_id`, `parent_id`, `username`, `userPhoto`, `name`, `commentText`, `likes`, `isAuthor`, `created_at`, `updated_at`) VALUES (9, 19, 2, 'Myddpoints', 'https://reels-app-service.onrender.com/uploads/avatar_1785857890776.jpg', 'Myddpoints', '@Myddpoints vvb', 0, 1, '2026-08-05 14:51:00', '2026-08-05 14:51:00');
INSERT INTO `reel_comments` (`id`, `reel_id`, `parent_id`, `username`, `userPhoto`, `name`, `commentText`, `likes`, `isAuthor`, `created_at`, `updated_at`) VALUES (10, 19, 4, 'Myddpoints', 'https://reels-app-service.onrender.com/uploads/avatar_1785857890776.jpg', 'Myddpoints', '@gokulsundar4545 ghhh', 0, 1, '2026-08-05 17:58:44', '2026-08-05 17:58:44');
INSERT INTO `reel_comments` (`id`, `reel_id`, `parent_id`, `username`, `userPhoto`, `name`, `commentText`, `likes`, `isAuthor`, `created_at`, `updated_at`) VALUES (11, 20, NULL, 'Myddpoints', 'https://reels-app-service.onrender.com/uploads/avatar_1785857890776.jpg', 'Myddpoints', 'ghh', 0, 1, '2026-08-06 07:52:46', '2026-08-06 07:52:46');
INSERT INTO `reel_comments` (`id`, `reel_id`, `parent_id`, `username`, `userPhoto`, `name`, `commentText`, `likes`, `isAuthor`, `created_at`, `updated_at`) VALUES (12, 7, NULL, 'gokulsundar4545', 'https://images.unsplash.com/photo-1568901346375-23c9450c58cd?w=150', 'gokulsundar4545', 'fgfhgy', 0, 0, '2026-08-10 07:15:14', '2026-08-10 07:15:14');
INSERT INTO `reel_comments` (`id`, `reel_id`, `parent_id`, `username`, `userPhoto`, `name`, `commentText`, `likes`, `isAuthor`, `created_at`, `updated_at`) VALUES (13, 7, NULL, 'gokulsundar4545', 'https://images.unsplash.com/photo-1568901346375-23c9450c58cd?w=150', 'gokulsundar4545', 'ghhhh', 0, 0, '2026-08-10 07:16:13', '2026-08-10 07:16:13');
INSERT INTO `reel_comments` (`id`, `reel_id`, `parent_id`, `username`, `userPhoto`, `name`, `commentText`, `likes`, `isAuthor`, `created_at`, `updated_at`) VALUES (14, 7, NULL, 'gokulsundar4545', 'https://images.unsplash.com/photo-1568901346375-23c9450c58cd?w=150', 'gokulsundar4545', 'bh', 0, 0, '2026-08-10 07:16:30', '2026-08-10 07:16:30');
INSERT INTO `reel_comments` (`id`, `reel_id`, `parent_id`, `username`, `userPhoto`, `name`, `commentText`, `likes`, `isAuthor`, `created_at`, `updated_at`) VALUES (15, 20, NULL, 'gokulsundar4545', 'https://images.unsplash.com/photo-1568901346375-23c9450c58cd?w=150', 'gokulsundar4545', 'vhhm', 0, 0, '2026-08-10 14:57:55', '2026-08-10 14:57:55');
INSERT INTO `reel_comments` (`id`, `reel_id`, `parent_id`, `username`, `userPhoto`, `name`, `commentText`, `likes`, `isAuthor`, `created_at`, `updated_at`) VALUES (16, 20, NULL, 'gokulsundar4545', 'https://images.unsplash.com/photo-1568901346375-23c9450c58cd?w=150', 'gokulsundar4545', 'cv', 0, 0, '2026-08-10 14:57:58', '2026-08-10 14:57:58');
INSERT INTO `reel_comments` (`id`, `reel_id`, `parent_id`, `username`, `userPhoto`, `name`, `commentText`, `likes`, `isAuthor`, `created_at`, `updated_at`) VALUES (17, 26, NULL, 'Myddpoints', 'https://firebasestorage.googleapis.com/v0/b/thirai-tv.firebasestorage.app/o/profile_photos%2Favatar_1786029608931.jpg?alt=media&token=67eea552-4d00-4f2c-abc9-1649ccddc2dd', 'Myddpoints', 'hi', 0, 1, '2026-08-10 15:13:29', '2026-08-10 15:13:29');
INSERT INTO `reel_comments` (`id`, `reel_id`, `parent_id`, `username`, `userPhoto`, `name`, `commentText`, `likes`, `isAuthor`, `created_at`, `updated_at`) VALUES (18, 26, 17, 'Myddpoints', 'https://firebasestorage.googleapis.com/v0/b/thirai-tv.firebasestorage.app/o/profile_photos%2Favatar_1786029608931.jpg?alt=media&token=67eea552-4d00-4f2c-abc9-1649ccddc2dd', 'Myddpoints', '@Myddpoints hlo', 0, 1, '2026-08-10 15:13:47', '2026-08-10 15:13:47');
INSERT INTO `reel_comments` (`id`, `reel_id`, `parent_id`, `username`, `userPhoto`, `name`, `commentText`, `likes`, `isAuthor`, `created_at`, `updated_at`) VALUES (19, 29, NULL, 'Myddpoints', 'https://firebasestorage.googleapis.com/v0/b/thirai-tv.firebasestorage.app/o/profile_photos%2Favatar_1786029608931.jpg?alt=media&token=67eea552-4d00-4f2c-abc9-1649ccddc2dd', 'Myddpoints', 'ghjmg', 0, 1, '2026-08-10 15:39:45', '2026-08-10 15:39:45');
INSERT INTO `reel_comments` (`id`, `reel_id`, `parent_id`, `username`, `userPhoto`, `name`, `commentText`, `likes`, `isAuthor`, `created_at`, `updated_at`) VALUES (20, 40, NULL, 'KFC chickens', 'https://firebasestorage.googleapis.com/v0/b/thirai-tv.firebasestorage.app/o/profile_photos%2Favatar_1786447519607.jpg?alt=media&token=03dcaf86-8b59-458d-80d0-deea79fe88e7', 'KFC chickens', 'hi', 0, 1, '2026-08-11 15:05:32', '2026-08-11 15:05:32');
INSERT INTO `reel_comments` (`id`, `reel_id`, `parent_id`, `username`, `userPhoto`, `name`, `commentText`, `likes`, `isAuthor`, `created_at`, `updated_at`) VALUES (21, 40, 20, 'KFC chickens', 'https://firebasestorage.googleapis.com/v0/b/thirai-tv.firebasestorage.app/o/profile_photos%2Favatar_1786447519607.jpg?alt=media&token=03dcaf86-8b59-458d-80d0-deea79fe88e7', 'KFC chickens', '@KFC chickens yes', 0, 1, '2026-08-11 15:05:46', '2026-08-11 15:05:46');
INSERT INTO `reel_comments` (`id`, `reel_id`, `parent_id`, `username`, `userPhoto`, `name`, `commentText`, `likes`, `isAuthor`, `created_at`, `updated_at`) VALUES (22, 50, NULL, 'gokulsundar4545', 'https://images.unsplash.com/photo-1568901346375-23c9450c58cd?w=150', 'gokulsundar4545', 'hi', 0, 0, '2026-08-12 14:35:30', '2026-08-12 14:35:30');
INSERT INTO `reel_comments` (`id`, `reel_id`, `parent_id`, `username`, `userPhoto`, `name`, `commentText`, `likes`, `isAuthor`, `created_at`, `updated_at`) VALUES (23, 50, 22, 'KFC chickens', 'https://firebasestorage.googleapis.com/v0/b/thirai-tv.firebasestorage.app/o/profile_photos%2Favatar_1786447519607.jpg?alt=media&token=03dcaf86-8b59-458d-80d0-deea79fe88e7', 'KFC chickens', '@gokulsundar4545 cmdmsns', 0, 1, '2026-08-12 14:36:04', '2026-08-12 14:36:04');
INSERT INTO `reel_comments` (`id`, `reel_id`, `parent_id`, `username`, `userPhoto`, `name`, `commentText`, `likes`, `isAuthor`, `created_at`, `updated_at`) VALUES (24, 47, NULL, 'gokulsundar4545', 'https://images.unsplash.com/photo-1568901346375-23c9450c58cd?w=150', 'gokulsundar4545', 'hhyu', 0, 0, '2026-08-12 15:38:01', '2026-08-12 15:38:01');
INSERT INTO `reel_comments` (`id`, `reel_id`, `parent_id`, `username`, `userPhoto`, `name`, `commentText`, `likes`, `isAuthor`, `created_at`, `updated_at`) VALUES (25, 51, NULL, 'KFC chickens', 'https://firebasestorage.googleapis.com/v0/b/thirai-tv.firebasestorage.app/o/profile_photos%2Favatar_1786447519607.jpg?alt=media&token=03dcaf86-8b59-458d-80d0-deea79fe88e7', 'KFC chickens', 'fvb', 0, 1, '2026-08-12 15:41:33', '2026-08-12 15:41:33');
INSERT INTO `reel_comments` (`id`, `reel_id`, `parent_id`, `username`, `userPhoto`, `name`, `commentText`, `likes`, `isAuthor`, `created_at`, `updated_at`) VALUES (26, 50, NULL, 'gokulsundar4545', 'https://images.unsplash.com/photo-1568901346375-23c9450c58cd?w=150', 'gokulsundar4545', 'fhhh', 0, 0, '2026-08-12 16:03:36', '2026-08-12 16:03:36');
INSERT INTO `reel_comments` (`id`, `reel_id`, `parent_id`, `username`, `userPhoto`, `name`, `commentText`, `likes`, `isAuthor`, `created_at`, `updated_at`) VALUES (27, 50, 26, 'KFC chickens', 'https://firebasestorage.googleapis.com/v0/b/thirai-tv.firebasestorage.app/o/profile_photos%2Favatar_1786447519607.jpg?alt=media&token=03dcaf86-8b59-458d-80d0-deea79fe88e7', 'KFC chickens', '@gokulsundar4545 dbsn', 0, 1, '2026-08-12 16:03:56', '2026-08-12 16:03:56');
INSERT INTO `reel_comments` (`id`, `reel_id`, `parent_id`, `username`, `userPhoto`, `name`, `commentText`, `likes`, `isAuthor`, `created_at`, `updated_at`) VALUES (28, 50, NULL, 'gokulsundar4545', 'https://images.unsplash.com/photo-1568901346375-23c9450c58cd?w=150', 'gokulsundar4545', 'hi', 0, 0, '2026-08-13 07:54:13', '2026-08-13 07:54:13');
INSERT INTO `reel_comments` (`id`, `reel_id`, `parent_id`, `username`, `userPhoto`, `name`, `commentText`, `likes`, `isAuthor`, `created_at`, `updated_at`) VALUES (29, 50, 28, 'KFC chickens', 'https://firebasestorage.googleapis.com/v0/b/thirai-tv.firebasestorage.app/o/profile_photos%2Favatar_1786447519607.jpg?alt=media&token=03dcaf86-8b59-458d-80d0-deea79fe88e7', 'KFC chickens', '@gokulsundar4545 cfg', 0, 1, '2026-08-13 07:57:51', '2026-08-13 07:57:51');
INSERT INTO `reel_comments` (`id`, `reel_id`, `parent_id`, `username`, `userPhoto`, `name`, `commentText`, `likes`, `isAuthor`, `created_at`, `updated_at`) VALUES (30, 49, NULL, 'gokulsundar4545', 'https://images.unsplash.com/photo-1568901346375-23c9450c58cd?w=150', 'gokulsundar4545', 'dgh', 0, 0, '2026-08-13 08:10:48', '2026-08-13 08:10:48');
INSERT INTO `reel_comments` (`id`, `reel_id`, `parent_id`, `username`, `userPhoto`, `name`, `commentText`, `likes`, `isAuthor`, `created_at`, `updated_at`) VALUES (31, 49, NULL, 'gokulsundar4545', 'https://images.unsplash.com/photo-1568901346375-23c9450c58cd?w=150', 'gokulsundar4545', 'jdjdj', 0, 0, '2026-08-13 08:35:58', '2026-08-13 08:35:58');
INSERT INTO `reel_comments` (`id`, `reel_id`, `parent_id`, `username`, `userPhoto`, `name`, `commentText`, `likes`, `isAuthor`, `created_at`, `updated_at`) VALUES (32, 51, NULL, 'gokulsundar4545', 'https://images.unsplash.com/photo-1568901346375-23c9450c58cd?w=150', 'gokulsundar4545', 'ffgy', 0, 0, '2026-08-13 09:00:44', '2026-08-13 09:00:44');
INSERT INTO `reel_comments` (`id`, `reel_id`, `parent_id`, `username`, `userPhoto`, `name`, `commentText`, `likes`, `isAuthor`, `created_at`, `updated_at`) VALUES (33, 51, 32, 'KFC chickens', 'https://firebasestorage.googleapis.com/v0/b/thirai-tv.firebasestorage.app/o/profile_photos%2Favatar_1786447519607.jpg?alt=media&token=03dcaf86-8b59-458d-80d0-deea79fe88e7', 'KFC chickens', '@gokulsundar4545 hdndm', 0, 1, '2026-08-13 09:09:06', '2026-08-13 09:09:06');
INSERT INTO `reel_comments` (`id`, `reel_id`, `parent_id`, `username`, `userPhoto`, `name`, `commentText`, `likes`, `isAuthor`, `created_at`, `updated_at`) VALUES (34, 51, NULL, 'gokulsundar4545', 'https://images.unsplash.com/photo-1568901346375-23c9450c58cd?w=150', 'gokulsundar4545', 'fghi', 0, 0, '2026-08-13 09:09:47', '2026-08-13 09:09:47');
INSERT INTO `reel_comments` (`id`, `reel_id`, `parent_id`, `username`, `userPhoto`, `name`, `commentText`, `likes`, `isAuthor`, `created_at`, `updated_at`) VALUES (35, 51, 34, 'KFC chickens', 'https://firebasestorage.googleapis.com/v0/b/thirai-tv.firebasestorage.app/o/profile_photos%2Favatar_1786447519607.jpg?alt=media&token=03dcaf86-8b59-458d-80d0-deea79fe88e7', 'KFC chickens', '@gokulsundar4545 xxgh', 0, 1, '2026-08-13 09:10:05', '2026-08-13 09:10:05');
INSERT INTO `reel_comments` (`id`, `reel_id`, `parent_id`, `username`, `userPhoto`, `name`, `commentText`, `likes`, `isAuthor`, `created_at`, `updated_at`) VALUES (36, 51, NULL, 'KFC chickens', 'https://firebasestorage.googleapis.com/v0/b/thirai-tv.firebasestorage.app/o/profile_photos%2Favatar_1786447519607.jpg?alt=media&token=03dcaf86-8b59-458d-80d0-deea79fe88e7', 'KFC chickens', 'cjdmdkrj', 0, 1, '2026-08-13 09:11:03', '2026-08-13 09:11:03');
INSERT INTO `reel_comments` (`id`, `reel_id`, `parent_id`, `username`, `userPhoto`, `name`, `commentText`, `likes`, `isAuthor`, `created_at`, `updated_at`) VALUES (37, 51, 36, 'gokulsundar4545', 'https://images.unsplash.com/photo-1568901346375-23c9450c58cd?w=150', 'gokulsundar4545', '@KFC chickens cgj', 0, 0, '2026-08-13 09:11:11', '2026-08-13 09:11:11');
INSERT INTO `reel_comments` (`id`, `reel_id`, `parent_id`, `username`, `userPhoto`, `name`, `commentText`, `likes`, `isAuthor`, `created_at`, `updated_at`) VALUES (38, 51, NULL, 'gokulsundar4545', 'https://images.unsplash.com/photo-1568901346375-23c9450c58cd?w=150', 'gokulsundar4545', 'ghu', 0, 0, '2026-08-13 10:07:31', '2026-08-13 10:07:31');
INSERT INTO `reel_comments` (`id`, `reel_id`, `parent_id`, `username`, `userPhoto`, `name`, `commentText`, `likes`, `isAuthor`, `created_at`, `updated_at`) VALUES (39, 51, 38, 'KFC chickens', 'https://firebasestorage.googleapis.com/v0/b/thirai-tv.firebasestorage.app/o/profile_photos%2Favatar_1786447519607.jpg?alt=media&token=03dcaf86-8b59-458d-80d0-deea79fe88e7', 'KFC chickens', '@gokulsundar4545 fffj', 0, 1, '2026-08-13 10:07:56', '2026-08-13 10:07:56');
INSERT INTO `reel_comments` (`id`, `reel_id`, `parent_id`, `username`, `userPhoto`, `name`, `commentText`, `likes`, `isAuthor`, `created_at`, `updated_at`) VALUES (40, 51, 36, 'gokulsundar4545', 'https://images.unsplash.com/photo-1568901346375-23c9450c58cd?w=150', 'gokulsundar4545', '@KFC chickens ggy', 0, 0, '2026-08-13 10:10:55', '2026-08-13 10:10:55');
INSERT INTO `reel_comments` (`id`, `reel_id`, `parent_id`, `username`, `userPhoto`, `name`, `commentText`, `likes`, `isAuthor`, `created_at`, `updated_at`) VALUES (41, 51, 36, 'gokulsundar4545', 'https://images.unsplash.com/photo-1568901346375-23c9450c58cd?w=150', 'gokulsundar4545', '@KFC chickens djdjd', 0, 0, '2026-08-13 10:11:50', '2026-08-13 10:11:50');
INSERT INTO `reel_comments` (`id`, `reel_id`, `parent_id`, `username`, `userPhoto`, `name`, `commentText`, `likes`, `isAuthor`, `created_at`, `updated_at`) VALUES (42, 51, 36, 'gokulsundar4545', 'https://images.unsplash.com/photo-1568901346375-23c9450c58cd?w=150', 'gokulsundar4545', '@KFC chickens fghhh', 0, 0, '2026-08-13 10:12:15', '2026-08-13 10:12:15');
INSERT INTO `reel_comments` (`id`, `reel_id`, `parent_id`, `username`, `userPhoto`, `name`, `commentText`, `likes`, `isAuthor`, `created_at`, `updated_at`) VALUES (43, 51, NULL, 'gokulsundar4545', 'https://images.unsplash.com/photo-1568901346375-23c9450c58cd?w=150', 'gokulsundar4545', 'fkdjr', 0, 0, '2026-08-13 10:12:50', '2026-08-13 10:12:50');
INSERT INTO `reel_comments` (`id`, `reel_id`, `parent_id`, `username`, `userPhoto`, `name`, `commentText`, `likes`, `isAuthor`, `created_at`, `updated_at`) VALUES (44, 74, NULL, 'KFC chickens', 'https://firebasestorage.googleapis.com/v0/b/thirai-tv.firebasestorage.app/o/profile_photos%2Favatar_1786447519607.jpg?alt=media&token=03dcaf86-8b59-458d-80d0-deea79fe88e7', 'KFC chickens', 'cvbn', 0, 1, '2026-08-17 10:03:50', '2026-08-17 10:03:50');
INSERT INTO `reel_comments` (`id`, `reel_id`, `parent_id`, `username`, `userPhoto`, `name`, `commentText`, `likes`, `isAuthor`, `created_at`, `updated_at`) VALUES (45, 74, NULL, 'gokulsundar4545', 'https://images.unsplash.com/photo-1568901346375-23c9450c58cd?w=150', 'gokulsundar4545', 'fghh', 0, 0, '2026-08-17 10:04:45', '2026-08-17 10:04:45');
INSERT INTO `reel_comments` (`id`, `reel_id`, `parent_id`, `username`, `userPhoto`, `name`, `commentText`, `likes`, `isAuthor`, `created_at`, `updated_at`) VALUES (46, 74, 45, 'KFC chickens', 'https://firebasestorage.googleapis.com/v0/b/thirai-tv.firebasestorage.app/o/profile_photos%2Favatar_1786447519607.jpg?alt=media&token=03dcaf86-8b59-458d-80d0-deea79fe88e7', 'KFC chickens', '@gokulsundar4545 vbn', 0, 1, '2026-08-17 10:04:55', '2026-08-17 10:04:55');
INSERT INTO `reel_comments` (`id`, `reel_id`, `parent_id`, `username`, `userPhoto`, `name`, `commentText`, `likes`, `isAuthor`, `created_at`, `updated_at`) VALUES (47, 75, NULL, 'gokulsundar4545', 'https://images.unsplash.com/photo-1568901346375-23c9450c58cd?w=150', 'gokulsundar4545', 'sdgsdgsg', 0, 0, '2026-08-17 11:10:30', '2026-08-17 11:10:30');
INSERT INTO `reel_comments` (`id`, `reel_id`, `parent_id`, `username`, `userPhoto`, `name`, `commentText`, `likes`, `isAuthor`, `created_at`, `updated_at`) VALUES (48, 75, 47, 'gokulsundar4545', 'https://images.unsplash.com/photo-1568901346375-23c9450c58cd?w=150', 'gokulsundar4545', '@gokulsundar4545 fgjfgj', 0, 0, '2026-08-17 11:10:51', '2026-08-17 11:10:51');
INSERT INTO `reel_comments` (`id`, `reel_id`, `parent_id`, `username`, `userPhoto`, `name`, `commentText`, `likes`, `isAuthor`, `created_at`, `updated_at`) VALUES (49, 75, 47, 'gokulsundar4545', 'https://images.unsplash.com/photo-1568901346375-23c9450c58cd?w=150', 'gokulsundar4545', '@gokulsundar4545 ngnjdjnd', 0, 0, '2026-08-17 11:10:58', '2026-08-17 11:10:58');
INSERT INTO `reel_comments` (`id`, `reel_id`, `parent_id`, `username`, `userPhoto`, `name`, `commentText`, `likes`, `isAuthor`, `created_at`, `updated_at`) VALUES (50, 118, NULL, 'KFC chickens', 'https://firebasestorage.googleapis.com/v0/b/thirai-tv.firebasestorage.app/o/profile_photos%2Favatar_1787047471157.jpg?alt=media&token=ab4f096b-0ca1-42b1-8381-0ccde5b47517', 'KFC chickens', 'hi', 0, 1, '2026-08-19 17:40:52', '2026-08-19 17:40:52');
INSERT INTO `reel_comments` (`id`, `reel_id`, `parent_id`, `username`, `userPhoto`, `name`, `commentText`, `likes`, `isAuthor`, `created_at`, `updated_at`) VALUES (51, 118, NULL, 'KFC chickens', 'https://firebasestorage.googleapis.com/v0/b/thirai-tv.firebasestorage.app/o/profile_photos%2Favatar_1787047471157.jpg?alt=media&token=ab4f096b-0ca1-42b1-8381-0ccde5b47517', 'KFC chickens', 'hlo', 0, 1, '2026-08-19 17:40:55', '2026-08-19 17:40:55');
INSERT INTO `reel_comments` (`id`, `reel_id`, `parent_id`, `username`, `userPhoto`, `name`, `commentText`, `likes`, `isAuthor`, `created_at`, `updated_at`) VALUES (52, 259, NULL, 'KFC chickens', 'https://firebasestorage.googleapis.com/v0/b/thirai-tv.firebasestorage.app/o/profile_photos%2Favatar_1787047471157.jpg?alt=media&token=ab4f096b-0ca1-42b1-8381-0ccde5b47517', 'KFC chickens', 'hi', 0, 1, '2026-08-24 14:38:27', '2026-08-24 14:38:27');
INSERT INTO `reel_comments` (`id`, `reel_id`, `parent_id`, `username`, `userPhoto`, `name`, `commentText`, `likes`, `isAuthor`, `created_at`, `updated_at`) VALUES (53, 333, NULL, 'ladz', 'https://images.unsplash.com/photo-1568901346375-23c9450c58cd?w=150', 'ladz', '❤️', 0, 1, '2026-09-14 13:19:51', '2026-09-14 13:19:51');
INSERT INTO `reel_comments` (`id`, `reel_id`, `parent_id`, `username`, `userPhoto`, `name`, `commentText`, `likes`, `isAuthor`, `created_at`, `updated_at`) VALUES (54, 335, NULL, 'ladz', 'https://images.unsplash.com/photo-1568901346375-23c9450c58cd?w=150', 'ladz', '❤️', 0, 1, '2026-09-14 14:32:07', '2026-09-14 14:32:07');
INSERT INTO `reel_comments` (`id`, `reel_id`, `parent_id`, `username`, `userPhoto`, `name`, `commentText`, `likes`, `isAuthor`, `created_at`, `updated_at`) VALUES (55, 334, NULL, 'gokulsundar4545', 'https://images.unsplash.com/photo-1568901346375-23c9450c58cd?w=150', 'gokulsundar4545', 'nice 🔥', 0, 0, '2026-09-14 14:33:50', '2026-09-14 14:33:50');
INSERT INTO `reel_comments` (`id`, `reel_id`, `parent_id`, `username`, `userPhoto`, `name`, `commentText`, `likes`, `isAuthor`, `created_at`, `updated_at`) VALUES (56, 334, NULL, 'gokulsundar4545', 'https://images.unsplash.com/photo-1568901346375-23c9450c58cd?w=150', 'gokulsundar4545', 'gokulsundar4545@gmail.com❤️', 0, 0, '2026-09-14 14:35:33', '2026-09-14 14:35:33');

-- --------------------------------------------------------
-- Table structure for table `reel_likes`
-- --------------------------------------------------------
DROP TABLE IF EXISTS `reel_likes`;
CREATE TABLE "reel_likes" (
  "id" int NOT NULL AUTO_INCREMENT,
  "reel_id" int NOT NULL,
  "username" varchar(255) NOT NULL,
  "userPhoto" varchar(255) DEFAULT NULL,
  "name" varchar(255) DEFAULT NULL,
  "created_at" datetime NOT NULL,
  "updated_at" datetime NOT NULL,
  PRIMARY KEY ("id")
);

-- Dumping data for table `reel_likes` (42 rows)
INSERT INTO `reel_likes` (`id`, `reel_id`, `username`, `userPhoto`, `name`, `created_at`, `updated_at`) VALUES (1, 19, 'Myddpoints', 'https://reels-app-service.onrender.com/uploads/avatar_1785857890776.jpg', 'Myddpoints', '2026-08-05 07:44:49', '2026-08-05 07:44:49');
INSERT INTO `reel_likes` (`id`, `reel_id`, `username`, `userPhoto`, `name`, `created_at`, `updated_at`) VALUES (2, 19, 'gokulsundar4545', 'https://images.unsplash.com/photo-1568901346375-23c9450c58cd?w=150', 'gokulsundar4545', '2026-08-05 07:44:56', '2026-08-05 07:44:56');
INSERT INTO `reel_likes` (`id`, `reel_id`, `username`, `userPhoto`, `name`, `created_at`, `updated_at`) VALUES (3, 17, 'gokulsundar4545', 'https://images.unsplash.com/photo-1568901346375-23c9450c58cd?w=150', 'gokulsundar4545', '2026-08-05 15:05:18', '2026-08-05 15:05:18');
INSERT INTO `reel_likes` (`id`, `reel_id`, `username`, `userPhoto`, `name`, `created_at`, `updated_at`) VALUES (4, 20, 'Myddpoints', 'https://reels-app-service.onrender.com/uploads/avatar_1785857890776.jpg', 'Myddpoints', '2026-08-06 07:52:43', '2026-08-06 07:52:43');
INSERT INTO `reel_likes` (`id`, `reel_id`, `username`, `userPhoto`, `name`, `created_at`, `updated_at`) VALUES (5, 2, 'Myddpoints', 'https://firebasestorage.googleapis.com/v0/b/thirai-tv.firebasestorage.app/o/profile_photos%2Favatar_1786029608931.jpg?alt=media&token=67eea552-4d00-4f2c-abc9-1649ccddc2dd', 'Myddpoints', '2026-08-07 06:57:26', '2026-08-07 06:57:26');
INSERT INTO `reel_likes` (`id`, `reel_id`, `username`, `userPhoto`, `name`, `created_at`, `updated_at`) VALUES (6, 2, 'gokulsundar4545', 'https://images.unsplash.com/photo-1568901346375-23c9450c58cd?w=150', 'gokulsundar4545', '2026-08-07 10:17:29', '2026-08-07 10:17:29');
INSERT INTO `reel_likes` (`id`, `reel_id`, `username`, `userPhoto`, `name`, `created_at`, `updated_at`) VALUES (7, 7, 'gokulsundar4545', 'https://images.unsplash.com/photo-1568901346375-23c9450c58cd?w=150', 'gokulsundar4545', '2026-08-10 07:10:13', '2026-08-10 07:10:13');
INSERT INTO `reel_likes` (`id`, `reel_id`, `username`, `userPhoto`, `name`, `created_at`, `updated_at`) VALUES (8, 7, 'Myddpoints', 'https://firebasestorage.googleapis.com/v0/b/thirai-tv.firebasestorage.app/o/profile_photos%2Favatar_1786029608931.jpg?alt=media&token=67eea552-4d00-4f2c-abc9-1649ccddc2dd', 'Myddpoints', '2026-08-10 07:10:22', '2026-08-10 07:10:22');
INSERT INTO `reel_likes` (`id`, `reel_id`, `username`, `userPhoto`, `name`, `created_at`, `updated_at`) VALUES (9, 5, 'gokulsundar4545', 'https://images.unsplash.com/photo-1568901346375-23c9450c58cd?w=150', 'gokulsundar4545', '2026-08-10 07:14:12', '2026-08-10 07:14:12');
INSERT INTO `reel_likes` (`id`, `reel_id`, `username`, `userPhoto`, `name`, `created_at`, `updated_at`) VALUES (11, 10, 'Myddpoints', 'https://firebasestorage.googleapis.com/v0/b/thirai-tv.firebasestorage.app/o/profile_photos%2Favatar_1786029608931.jpg?alt=media&token=67eea552-4d00-4f2c-abc9-1649ccddc2dd', 'Myddpoints', '2026-08-10 11:20:06', '2026-08-10 11:20:06');
INSERT INTO `reel_likes` (`id`, `reel_id`, `username`, `userPhoto`, `name`, `created_at`, `updated_at`) VALUES (12, 9, 'gokulsundar4545', 'https://images.unsplash.com/photo-1568901346375-23c9450c58cd?w=150', 'gokulsundar4545', '2026-08-10 11:35:01', '2026-08-10 11:35:01');
INSERT INTO `reel_likes` (`id`, `reel_id`, `username`, `userPhoto`, `name`, `created_at`, `updated_at`) VALUES (13, 20, 'gokulsundar4545', 'https://images.unsplash.com/photo-1568901346375-23c9450c58cd?w=150', 'gokulsundar4545', '2026-08-10 14:57:30', '2026-08-10 14:57:30');
INSERT INTO `reel_likes` (`id`, `reel_id`, `username`, `userPhoto`, `name`, `created_at`, `updated_at`) VALUES (14, 26, 'Myddpoints', 'https://firebasestorage.googleapis.com/v0/b/thirai-tv.firebasestorage.app/o/profile_photos%2Favatar_1786029608931.jpg?alt=media&token=67eea552-4d00-4f2c-abc9-1649ccddc2dd', 'Myddpoints', '2026-08-10 15:13:25', '2026-08-10 15:13:25');
INSERT INTO `reel_likes` (`id`, `reel_id`, `username`, `userPhoto`, `name`, `created_at`, `updated_at`) VALUES (15, 35, 'gokulsundar4545', 'https://images.unsplash.com/photo-1568901346375-23c9450c58cd?w=150', 'gokulsundar4545', '2026-08-11 12:11:07', '2026-08-11 12:11:07');
INSERT INTO `reel_likes` (`id`, `reel_id`, `username`, `userPhoto`, `name`, `created_at`, `updated_at`) VALUES (16, 34, 'gokulsundar4545', 'https://images.unsplash.com/photo-1568901346375-23c9450c58cd?w=150', 'gokulsundar4545', '2026-08-11 13:07:39', '2026-08-11 13:07:39');
INSERT INTO `reel_likes` (`id`, `reel_id`, `username`, `userPhoto`, `name`, `created_at`, `updated_at`) VALUES (17, 40, 'KFC chickens', 'https://firebasestorage.googleapis.com/v0/b/thirai-tv.firebasestorage.app/o/profile_photos%2Favatar_1786447519607.jpg?alt=media&token=03dcaf86-8b59-458d-80d0-deea79fe88e7', 'KFC chickens', '2026-08-11 15:05:51', '2026-08-11 15:05:51');
INSERT INTO `reel_likes` (`id`, `reel_id`, `username`, `userPhoto`, `name`, `created_at`, `updated_at`) VALUES (18, 46, 'KFC chickens', 'https://firebasestorage.googleapis.com/v0/b/thirai-tv.firebasestorage.app/o/profile_photos%2Favatar_1786447519607.jpg?alt=media&token=03dcaf86-8b59-458d-80d0-deea79fe88e7', 'KFC chickens', '2026-08-12 10:58:08', '2026-08-12 10:58:08');
INSERT INTO `reel_likes` (`id`, `reel_id`, `username`, `userPhoto`, `name`, `created_at`, `updated_at`) VALUES (19, 48, 'KFC chickens', 'https://firebasestorage.googleapis.com/v0/b/thirai-tv.firebasestorage.app/o/profile_photos%2Favatar_1786447519607.jpg?alt=media&token=03dcaf86-8b59-458d-80d0-deea79fe88e7', 'KFC chickens', '2026-08-12 11:28:53', '2026-08-12 11:28:53');
INSERT INTO `reel_likes` (`id`, `reel_id`, `username`, `userPhoto`, `name`, `created_at`, `updated_at`) VALUES (20, 45, 'gokulsundar4545', 'https://images.unsplash.com/photo-1568901346375-23c9450c58cd?w=150', 'gokulsundar4545', '2026-08-12 11:52:37', '2026-08-12 11:52:37');
INSERT INTO `reel_likes` (`id`, `reel_id`, `username`, `userPhoto`, `name`, `created_at`, `updated_at`) VALUES (40, 50, 'KFC chickens', 'https://firebasestorage.googleapis.com/v0/b/thirai-tv.firebasestorage.app/o/profile_photos%2Favatar_1786447519607.jpg?alt=media&token=03dcaf86-8b59-458d-80d0-deea79fe88e7', 'KFC chickens', '2026-08-12 12:40:44', '2026-08-12 12:40:44');
INSERT INTO `reel_likes` (`id`, `reel_id`, `username`, `userPhoto`, `name`, `created_at`, `updated_at`) VALUES (82, 51, 'KFC chickens', 'https://firebasestorage.googleapis.com/v0/b/thirai-tv.firebasestorage.app/o/profile_photos%2Favatar_1786447519607.jpg?alt=media&token=03dcaf86-8b59-458d-80d0-deea79fe88e7', 'KFC chickens', '2026-08-12 15:36:09', '2026-08-12 15:36:09');
INSERT INTO `reel_likes` (`id`, `reel_id`, `username`, `userPhoto`, `name`, `created_at`, `updated_at`) VALUES (84, 47, 'gokulsundar4545', 'https://images.unsplash.com/photo-1568901346375-23c9450c58cd?w=150', 'gokulsundar4545', '2026-08-12 15:37:57', '2026-08-12 15:37:57');
INSERT INTO `reel_likes` (`id`, `reel_id`, `username`, `userPhoto`, `name`, `created_at`, `updated_at`) VALUES (89, 44, 'KFC chickens', 'https://firebasestorage.googleapis.com/v0/b/thirai-tv.firebasestorage.app/o/profile_photos%2Favatar_1786447519607.jpg?alt=media&token=03dcaf86-8b59-458d-80d0-deea79fe88e7', 'KFC chickens', '2026-08-13 07:34:14', '2026-08-13 07:34:14');
INSERT INTO `reel_likes` (`id`, `reel_id`, `username`, `userPhoto`, `name`, `created_at`, `updated_at`) VALUES (101, 44, 'gokulsundar4545', 'https://images.unsplash.com/photo-1568901346375-23c9450c58cd?w=150', 'gokulsundar4545', '2026-08-13 08:21:00', '2026-08-13 08:21:00');
INSERT INTO `reel_likes` (`id`, `reel_id`, `username`, `userPhoto`, `name`, `created_at`, `updated_at`) VALUES (107, 48, 'gokulsundar4545', 'https://images.unsplash.com/photo-1568901346375-23c9450c58cd?w=150', 'gokulsundar4545', '2026-08-13 08:37:48', '2026-08-13 08:37:48');
INSERT INTO `reel_likes` (`id`, `reel_id`, `username`, `userPhoto`, `name`, `created_at`, `updated_at`) VALUES (114, 49, 'gokulsundar4545', 'https://images.unsplash.com/photo-1568901346375-23c9450c58cd?w=150', 'gokulsundar4545', '2026-08-13 08:59:24', '2026-08-13 08:59:24');
INSERT INTO `reel_likes` (`id`, `reel_id`, `username`, `userPhoto`, `name`, `created_at`, `updated_at`) VALUES (117, 50, 'gokulsundar4545', 'https://images.unsplash.com/photo-1568901346375-23c9450c58cd?w=150', 'gokulsundar4545', '2026-08-13 09:08:47', '2026-08-13 09:08:47');
INSERT INTO `reel_likes` (`id`, `reel_id`, `username`, `userPhoto`, `name`, `created_at`, `updated_at`) VALUES (122, 51, 'gokulsundar4545', 'https://images.unsplash.com/photo-1568901346375-23c9450c58cd?w=150', 'gokulsundar4545', '2026-08-13 09:42:45', '2026-08-13 09:42:45');
INSERT INTO `reel_likes` (`id`, `reel_id`, `username`, `userPhoto`, `name`, `created_at`, `updated_at`) VALUES (123, 67, 'KFC chickens', 'https://firebasestorage.googleapis.com/v0/b/thirai-tv.firebasestorage.app/o/profile_photos%2Favatar_1786447519607.jpg?alt=media&token=03dcaf86-8b59-458d-80d0-deea79fe88e7', 'KFC chickens', '2026-08-17 08:40:33', '2026-08-17 08:40:33');
INSERT INTO `reel_likes` (`id`, `reel_id`, `username`, `userPhoto`, `name`, `created_at`, `updated_at`) VALUES (125, 118, 'KFC chickens', 'https://firebasestorage.googleapis.com/v0/b/thirai-tv.firebasestorage.app/o/profile_photos%2Favatar_1787047471157.jpg?alt=media&token=ab4f096b-0ca1-42b1-8381-0ccde5b47517', 'KFC chickens', '2026-08-19 17:40:41', '2026-08-19 17:40:41');
INSERT INTO `reel_likes` (`id`, `reel_id`, `username`, `userPhoto`, `name`, `created_at`, `updated_at`) VALUES (126, 121, 'KFC chickens', 'https://firebasestorage.googleapis.com/v0/b/thirai-tv.firebasestorage.app/o/profile_photos%2Favatar_1787047471157.jpg?alt=media&token=ab4f096b-0ca1-42b1-8381-0ccde5b47517', 'KFC chickens', '2026-08-20 10:25:35', '2026-08-20 10:25:35');
INSERT INTO `reel_likes` (`id`, `reel_id`, `username`, `userPhoto`, `name`, `created_at`, `updated_at`) VALUES (127, 122, 'Myddpoints', 'https://firebasestorage.googleapis.com/v0/b/thirai-tv.firebasestorage.app/o/profile_photos%2Favatar_1786431650595.jpg?alt=media&token=3b5f65b9-0ea3-48d5-b24f-aff950432590', 'Myddpoints', '2026-08-20 11:41:17', '2026-08-20 11:41:17');
INSERT INTO `reel_likes` (`id`, `reel_id`, `username`, `userPhoto`, `name`, `created_at`, `updated_at`) VALUES (129, 124, 'KFC chickens', 'https://firebasestorage.googleapis.com/v0/b/thirai-tv.firebasestorage.app/o/profile_photos%2Favatar_1787047471157.jpg?alt=media&token=ab4f096b-0ca1-42b1-8381-0ccde5b47517', 'KFC chickens', '2026-08-20 13:04:00', '2026-08-20 13:04:00');
INSERT INTO `reel_likes` (`id`, `reel_id`, `username`, `userPhoto`, `name`, `created_at`, `updated_at`) VALUES (130, 259, 'KFC chickens', 'https://firebasestorage.googleapis.com/v0/b/thirai-tv.firebasestorage.app/o/profile_photos%2Favatar_1787047471157.jpg?alt=media&token=ab4f096b-0ca1-42b1-8381-0ccde5b47517', 'KFC chickens', '2026-08-24 14:38:21', '2026-08-24 14:38:21');
INSERT INTO `reel_likes` (`id`, `reel_id`, `username`, `userPhoto`, `name`, `created_at`, `updated_at`) VALUES (131, 270, 'balt.user', NULL, 'balt.user', '2026-08-24 15:16:29', '2026-08-24 15:16:29');
INSERT INTO `reel_likes` (`id`, `reel_id`, `username`, `userPhoto`, `name`, `created_at`, `updated_at`) VALUES (132, 277, 'balt.user', NULL, 'balt.user', '2026-08-24 19:30:11', '2026-08-24 19:30:11');
INSERT INTO `reel_likes` (`id`, `reel_id`, `username`, `userPhoto`, `name`, `created_at`, `updated_at`) VALUES (133, 290, 'balt.user', NULL, 'balt.user', '2026-09-02 12:46:32', '2026-09-02 12:46:32');
INSERT INTO `reel_likes` (`id`, `reel_id`, `username`, `userPhoto`, `name`, `created_at`, `updated_at`) VALUES (134, 333, 'ladz', 'https://images.unsplash.com/photo-1568901346375-23c9450c58cd?w=150', 'ladz', '2026-09-14 13:23:09', '2026-09-14 13:23:09');
INSERT INTO `reel_likes` (`id`, `reel_id`, `username`, `userPhoto`, `name`, `created_at`, `updated_at`) VALUES (135, 332, 'gokulsundar4545', 'https://images.unsplash.com/photo-1568901346375-23c9450c58cd?w=150', 'gokulsundar4545', '2026-09-14 15:23:06', '2026-09-14 15:23:06');
INSERT INTO `reel_likes` (`id`, `reel_id`, `username`, `userPhoto`, `name`, `created_at`, `updated_at`) VALUES (136, 299, 'gokulsundar4545', 'https://images.unsplash.com/photo-1568901346375-23c9450c58cd?w=150', 'gokulsundar4545', '2026-09-14 15:23:14', '2026-09-14 15:23:14');
INSERT INTO `reel_likes` (`id`, `reel_id`, `username`, `userPhoto`, `name`, `created_at`, `updated_at`) VALUES (137, 336, 'gokulsundar4545', 'https://images.unsplash.com/photo-1568901346375-23c9450c58cd?w=150', 'gokulsundar4545', '2026-09-15 12:26:50', '2026-09-15 12:26:50');
INSERT INTO `reel_likes` (`id`, `reel_id`, `username`, `userPhoto`, `name`, `created_at`, `updated_at`) VALUES (138, 334, 'gokulsundar4545', 'https://images.unsplash.com/photo-1568901346375-23c9450c58cd?w=150', 'gokulsundar4545', '2026-09-15 12:26:51', '2026-09-15 12:26:51');

-- --------------------------------------------------------
-- Table structure for table `reels`
-- --------------------------------------------------------
DROP TABLE IF EXISTS `reels`;
CREATE TABLE "reels" (
  "id" int NOT NULL AUTO_INCREMENT,
  "type" enum('REEL','POST') COLLATE utf8mb4_unicode_ci NOT NULL DEFAULT 'REEL',
  "videoUrl" varchar(512) COLLATE utf8mb4_unicode_ci DEFAULT NULL,
  "imageUrl" varchar(512) COLLATE utf8mb4_unicode_ci DEFAULT NULL,
  "username" varchar(100) COLLATE utf8mb4_unicode_ci DEFAULT NULL,
  "caption" text COLLATE utf8mb4_unicode_ci,
  "musicName" varchar(255) COLLATE utf8mb4_unicode_ci DEFAULT NULL,
  "audioUrl" varchar(512) COLLATE utf8mb4_unicode_ci DEFAULT NULL,
  "audioPath" varchar(512) COLLATE utf8mb4_unicode_ci DEFAULT NULL,
  "filterName" varchar(100) COLLATE utf8mb4_unicode_ci DEFAULT NULL,
  "isMuted" tinyint(1) NOT NULL DEFAULT '0',
  "likes" varchar(20) COLLATE utf8mb4_unicode_ci NOT NULL DEFAULT '0',
  "comments" varchar(20) COLLATE utf8mb4_unicode_ci NOT NULL DEFAULT '0',
  "shares" varchar(20) COLLATE utf8mb4_unicode_ci NOT NULL DEFAULT '0',
  "userPhoto" varchar(512) COLLATE utf8mb4_unicode_ci DEFAULT NULL,
  "created_at" datetime NOT NULL,
  "updated_at" datetime NOT NULL,
  "views" varchar(20) COLLATE utf8mb4_unicode_ci NOT NULL DEFAULT '0',
  "location" varchar(255) COLLATE utf8mb4_unicode_ci DEFAULT NULL,
  PRIMARY KEY ("id")
);

-- Dumping data for table `reels` (9 rows)
INSERT INTO `reels` (`id`, `type`, `videoUrl`, `imageUrl`, `username`, `caption`, `musicName`, `audioUrl`, `audioPath`, `filterName`, `isMuted`, `likes`, `comments`, `shares`, `userPhoto`, `created_at`, `updated_at`, `views`, `location`) VALUES (290, 'REEL', 'https://firebasestorage.googleapis.com/v0/b/thirai-tv.firebasestorage.app/o/reels%2FKFC_chickens_1787646624473_final_acc11d10aa7380d7cbdb2a705a0c5264.mp4?alt=media&token=036e2db7-7475-467c-bac5-eec87fe8eefc', 'https://firebasestorage.googleapis.com/v0/b/thirai-tv.firebasestorage.app/o/reels%2Fthumbnails%2Fthumb_KFC_chickens_1787646624473_auto_thumb_KFC_chickens_1787646624473.jpg?alt=media&token=decf2345-216c-47b2-a84c-5f5a15b2ed78', 'KFC chickens', 'My new Reel 🔥 #balt', 'Original Sound - KFC chickens', NULL, NULL, NULL, 0, '0', '0', '0', 'https://firebasestorage.googleapis.com/v0/b/thirai-tv.firebasestorage.app/o/profile_photos%2Favatar_1787047471157.jpg?alt=media&token=ab4f096b-0ca1-42b1-8381-0ccde5b47517', '2026-08-25 08:30:40', '2026-09-15 12:26:58', '43', NULL);
INSERT INTO `reels` (`id`, `type`, `videoUrl`, `imageUrl`, `username`, `caption`, `musicName`, `audioUrl`, `audioPath`, `filterName`, `isMuted`, `likes`, `comments`, `shares`, `userPhoto`, `created_at`, `updated_at`, `views`, `location`) VALUES (291, 'REEL', 'https://firebasestorage.googleapis.com/v0/b/thirai-tv.firebasestorage.app/o/reels%2FKFC_chickens_1787646651507_final_8f7be90650a1cabe94aa5240d8ef4460.mp4?alt=media&token=8b062f43-0d04-4310-82c8-450b50fc307e', 'https://firebasestorage.googleapis.com/v0/b/thirai-tv.firebasestorage.app/o/reels%2Fthumbnails%2Fthumb_KFC_chickens_1787646651507_IMG-20260822-WA0002.jpeg?alt=media&token=72fb61ce-09c9-4772-b257-72987bef922e', 'KFC chickens', 'My new Post 📸 #balt', NULL, NULL, NULL, NULL, 0, '0', '0', '0', 'https://firebasestorage.googleapis.com/v0/b/thirai-tv.firebasestorage.app/o/profile_photos%2Favatar_1787047471157.jpg?alt=media&token=ab4f096b-0ca1-42b1-8381-0ccde5b47517', '2026-08-25 08:31:05', '2026-09-15 12:26:58', '23', NULL);
INSERT INTO `reels` (`id`, `type`, `videoUrl`, `imageUrl`, `username`, `caption`, `musicName`, `audioUrl`, `audioPath`, `filterName`, `isMuted`, `likes`, `comments`, `shares`, `userPhoto`, `created_at`, `updated_at`, `views`, `location`) VALUES (295, 'REEL', 'https://firebasestorage.googleapis.com/v0/b/thirai-tv.firebasestorage.app/o/reels%2FKFC_chickens_1787648501190_final_acc11d10aa7380d7cbdb2a705a0c5264.mp4?alt=media&token=475bbe49-647b-424e-9ebb-8d12be0a7e8c', 'https://firebasestorage.googleapis.com/v0/b/thirai-tv.firebasestorage.app/o/reels%2Fthumbnails%2Fthumb_KFC_chickens_1787648501190_auto_thumb_KFC_chickens_1787648501190.jpg?alt=media&token=32e57ca6-aa17-4c54-b0cc-a7c0747183ba', 'KFC chickens', 'My new Reel 🔥 #balt', 'Original Sound - KFC chickens', NULL, NULL, NULL, 0, '0', '0', '0', 'https://firebasestorage.googleapis.com/v0/b/thirai-tv.firebasestorage.app/o/profile_photos%2Favatar_1787047471157.jpg?alt=media&token=ab4f096b-0ca1-42b1-8381-0ccde5b47517', '2026-08-25 09:01:55', '2026-09-15 12:26:58', '77', NULL);
INSERT INTO `reels` (`id`, `type`, `videoUrl`, `imageUrl`, `username`, `caption`, `musicName`, `audioUrl`, `audioPath`, `filterName`, `isMuted`, `likes`, `comments`, `shares`, `userPhoto`, `created_at`, `updated_at`, `views`, `location`) VALUES (299, 'REEL', 'https://firebasestorage.googleapis.com/v0/b/thirai-tv.firebasestorage.app/o/reels%2FKFC_chickens_1787649121124_final_composited_1787649104686_1787649120679.mp4?alt=media&token=c65d4d1b-c1b5-4c49-8e66-c9e60d4140f3', 'https://firebasestorage.googleapis.com/v0/b/thirai-tv.firebasestorage.app/o/reels%2Fthumbnails%2Fthumb_KFC_chickens_1787649121124_IMG-20260824-WA0005.jpg?alt=media&token=646d89ce-2711-4e01-afd6-823911b3bed1', 'KFC chickens', 'My new Reel 🔥 #balt', 'Dub-Theri-Step • Single Track', 'http://aruvi.thirai.net/uploads/1785239710199-869862669.mp3', 'http://aruvi.thirai.net/uploads/1785239710199-869862669.mp3', NULL, 0, '0', '0', '0', 'https://firebasestorage.googleapis.com/v0/b/thirai-tv.firebasestorage.app/o/profile_photos%2Favatar_1787047471157.jpg?alt=media&token=ab4f096b-0ca1-42b1-8381-0ccde5b47517', '2026-08-25 09:12:05', '2026-09-15 12:26:58', '54', NULL);
INSERT INTO `reels` (`id`, `type`, `videoUrl`, `imageUrl`, `username`, `caption`, `musicName`, `audioUrl`, `audioPath`, `filterName`, `isMuted`, `likes`, `comments`, `shares`, `userPhoto`, `created_at`, `updated_at`, `views`, `location`) VALUES (332, 'REEL', 'https://firebasestorage.googleapis.com/v0/b/thirai-tv.firebasestorage.app/o/reels%2Fsambal_1788353383153_transform_single_1788353376790_1788353376895.mp4?alt=media&token=2f64ffc9-17af-4edd-808a-046a7459a195', 'https://firebasestorage.googleapis.com/v0/b/thirai-tv.firebasestorage.app/o/reels%2Fthumbnails%2Fthumb_sambal_1788353383153_auto_thumb_sambal_1788353383153.jpg?alt=media&token=7f33efee-0625-4f64-a53b-9a495dcbf8da', 'sambal', 'My new Reel 🔥 #balt ||DEAL_DATA:{"title":"Biryani & Starter Combo","originalPrice":"£14.99","offerType":"Selected biryani and starter","buyProduct":"Chicken Biryani & Samosa","getProduct":"Samosa Starter","description":"A feast of favourites, made for sharing. Biryani & Starter Combo on Chicken Biryani & Samosa. Terms apply.","price":"£14.99","availableThrough":"In restaurant & Takeaway","dealExpiry":"2026-09-09"}||', 'Original Sound - sambal', NULL, NULL, NULL, 0, '0', '0', '0', 'https://images.unsplash.com/photo-1568901346375-23c9450c58cd?w=150', '2026-09-02 12:49:48', '2026-09-15 12:26:58', '21', NULL);
INSERT INTO `reels` (`id`, `type`, `videoUrl`, `imageUrl`, `username`, `caption`, `musicName`, `audioUrl`, `audioPath`, `filterName`, `isMuted`, `likes`, `comments`, `shares`, `userPhoto`, `created_at`, `updated_at`, `views`, `location`) VALUES (333, 'REEL', 'https://firebasestorage.googleapis.com/v0/b/thirai-tv.firebasestorage.app/o/reels%2Fladz_1789386732944_transform_single_1789386700017_1789386700311.mp4?alt=media&token=c6e7d4b3-f98a-4099-aa28-d9896f0e49bd', 'https://firebasestorage.googleapis.com/v0/b/thirai-tv.firebasestorage.app/o/reels%2Fthumbnails%2Fthumb_ladz_1789386732944_auto_thumb_ladz_1789386732944.jpg?alt=media&token=d8a86a6b-4590-40be-962b-c22e57ba60d5', 'ladz', 'My new Reel 🔥 #balt', 'Original Sound - ladz', NULL, NULL, NULL, 0, '0', '1', '0', 'https://images.unsplash.com/photo-1568901346375-23c9450c58cd?w=150', '2026-09-14 11:52:20', '2026-09-15 12:26:58', '6', NULL);
INSERT INTO `reels` (`id`, `type`, `videoUrl`, `imageUrl`, `username`, `caption`, `musicName`, `audioUrl`, `audioPath`, `filterName`, `isMuted`, `likes`, `comments`, `shares`, `userPhoto`, `created_at`, `updated_at`, `views`, `location`) VALUES (334, 'REEL', 'https://firebasestorage.googleapis.com/v0/b/thirai-tv.firebasestorage.app/o/reels%2Fladz_1789386807288_transform_single_1789386795972_1789386795984.mp4?alt=media&token=a3a08775-7cb1-402c-a4a6-012f62d34205', 'https://firebasestorage.googleapis.com/v0/b/thirai-tv.firebasestorage.app/o/reels%2Fthumbnails%2Fthumb_ladz_1789386807288_auto_thumb_ladz_1789386807288.jpg?alt=media&token=1b831968-0cfa-4c60-9edc-fe04fbe2ba64', 'ladz', 'My new Reel 🔥 #balt ||DEAL_DATA:{"title":"Free Soft Drink with Meal","originalPrice":"£8.99","offerType":"Refreshing drink add-on","buyProduct":"Garlic Naan","getProduct":"Soft Drink","description":"A feast of favourites, made for sharing. Free Soft Drink with Meal on Garlic Naan. Terms apply.","price":"£8.99","availableThrough":"App, delivery & collection","dealExpiry":"2026-09-15"}||', 'Original Sound - ladz', NULL, NULL, NULL, 0, '0', '2', '0', 'https://images.unsplash.com/photo-1568901346375-23c9450c58cd?w=150', '2026-09-14 11:53:32', '2026-09-15 12:27:04', '33', 'Chennai, India');
INSERT INTO `reels` (`id`, `type`, `videoUrl`, `imageUrl`, `username`, `caption`, `musicName`, `audioUrl`, `audioPath`, `filterName`, `isMuted`, `likes`, `comments`, `shares`, `userPhoto`, `created_at`, `updated_at`, `views`, `location`) VALUES (335, 'REEL', 'https://firebasestorage.googleapis.com/v0/b/thirai-tv.firebasestorage.app/o/reels%2Fladz_1789388851986_transform_single_1789388851716_1789388851787.mp4?alt=media&token=cf8756e8-642e-4bb8-9d13-5dce23efbe73', 'https://firebasestorage.googleapis.com/v0/b/thirai-tv.firebasestorage.app/o/reels%2Fthumbnails%2Fthumb_ladz_1789388851986_auto_thumb_ladz_1789388851986.jpg?alt=media&token=5a239aec-1ff9-47f2-a425-d344caedf909', 'ladz', 'My new Reel 🔥 #balt ||DEAL_DATA:{"title":"Pizza & Wings Combo","originalPrice":"£16.99","offerType":"Medium Pizza + 6 Wings","buyProduct":"Pepperoni Pizza & Wings","getProduct":"6 Wings","description":"A feast of favourites, made for sharing. Pizza & Wings Combo on Pepperoni Pizza & Wings. Terms apply.","price":"£16.99","availableThrough":"In restaurant & Takeaway","dealExpiry":"2026-09-21"}||', 'Original Sound - ladz', NULL, NULL, NULL, 0, '0', '1', '0', 'https://images.unsplash.com/photo-1568901346375-23c9450c58cd?w=150', '2026-09-14 12:27:34', '2026-09-15 12:26:58', '20', NULL);
INSERT INTO `reels` (`id`, `type`, `videoUrl`, `imageUrl`, `username`, `caption`, `musicName`, `audioUrl`, `audioPath`, `filterName`, `isMuted`, `likes`, `comments`, `shares`, `userPhoto`, `created_at`, `updated_at`, `views`, `location`) VALUES (336, 'POST', NULL, 'https://firebasestorage.googleapis.com/v0/b/thirai-tv.firebasestorage.app/o/reels%2Fladz_1789396222234_IMG-20260909-WA0105.jpg?alt=media&token=a4d25798-dfd2-4f72-88e3-f742cc11fa63', 'ladz', 'My new Post 📸 #balt ||DEAL_DATA:{"title":"Biryani & Starter Combo","originalPrice":"£14.99","offerType":"Selected biryani and starter","buyProduct":"Chicken Biryani & Samosa","getProduct":"Samosa Starter","description":"A feast of favourites, made for sharing. Biryani & Starter Combo on Chicken Biryani & Samosa. Terms apply.","price":"£14.99","availableThrough":"In restaurant & Takeaway","dealExpiry":"2026-09-21"}||', NULL, NULL, NULL, NULL, 0, '0', '0', '0', 'https://images.unsplash.com/photo-1568901346375-23c9450c58cd?w=150', '2026-09-14 14:30:25', '2026-10-06 16:34:47', '26', NULL);

-- --------------------------------------------------------
-- Table structure for table `reels_users`
-- --------------------------------------------------------
DROP TABLE IF EXISTS `reels_users`;
CREATE TABLE "reels_users" (
  "id" int NOT NULL AUTO_INCREMENT,
  "firebaseUid" varchar(128) DEFAULT NULL,
  "username" varchar(100) NOT NULL DEFAULT '',
  "email" varchar(150) DEFAULT NULL,
  "phoneNumber" varchar(20) DEFAULT NULL,
  "role" enum('user','admin','shopowner') NOT NULL DEFAULT 'user',
  "password" varchar(255) DEFAULT NULL,
  "bio" varchar(255) DEFAULT 'Welcome to our restaurant profile!',
  "created_at" datetime NOT NULL,
  "updated_at" datetime NOT NULL,
  "category" varchar(100) DEFAULT 'American - Chicken Burger',
  "website" varchar(255) DEFAULT 'www.mcdonalds.com',
  "userPhoto" varchar(255) DEFAULT 'https://images.unsplash.com/photo-1568901346375-23c9450c58cd?w=150',
  "fcmToken" varchar(512) DEFAULT NULL,
  PRIMARY KEY ("id"),
  UNIQUE KEY "firebaseUid" ("firebaseUid"),
  UNIQUE KEY "email" ("email"),
  UNIQUE KEY "firebaseUid_2" ("firebaseUid"),
  UNIQUE KEY "email_2" ("email"),
  UNIQUE KEY "firebaseUid_3" ("firebaseUid"),
  UNIQUE KEY "email_3" ("email"),
  UNIQUE KEY "firebaseUid_4" ("firebaseUid"),
  UNIQUE KEY "email_4" ("email"),
  UNIQUE KEY "firebaseUid_5" ("firebaseUid"),
  UNIQUE KEY "email_5" ("email"),
  UNIQUE KEY "firebaseUid_6" ("firebaseUid"),
  UNIQUE KEY "email_6" ("email"),
  UNIQUE KEY "firebaseUid_7" ("firebaseUid"),
  UNIQUE KEY "email_7" ("email"),
  UNIQUE KEY "firebaseUid_8" ("firebaseUid"),
  UNIQUE KEY "email_8" ("email"),
  UNIQUE KEY "firebaseUid_9" ("firebaseUid"),
  UNIQUE KEY "email_9" ("email"),
  UNIQUE KEY "firebaseUid_10" ("firebaseUid"),
  UNIQUE KEY "email_10" ("email"),
  UNIQUE KEY "firebaseUid_11" ("firebaseUid"),
  UNIQUE KEY "email_11" ("email"),
  UNIQUE KEY "firebaseUid_12" ("firebaseUid"),
  UNIQUE KEY "email_12" ("email"),
  UNIQUE KEY "firebaseUid_13" ("firebaseUid"),
  UNIQUE KEY "email_13" ("email"),
  UNIQUE KEY "firebaseUid_14" ("firebaseUid"),
  UNIQUE KEY "email_14" ("email"),
  UNIQUE KEY "firebaseUid_15" ("firebaseUid"),
  UNIQUE KEY "email_15" ("email"),
  UNIQUE KEY "firebaseUid_16" ("firebaseUid"),
  UNIQUE KEY "email_16" ("email"),
  UNIQUE KEY "firebaseUid_17" ("firebaseUid"),
  UNIQUE KEY "email_17" ("email"),
  UNIQUE KEY "firebaseUid_18" ("firebaseUid"),
  UNIQUE KEY "email_18" ("email"),
  UNIQUE KEY "firebaseUid_19" ("firebaseUid"),
  UNIQUE KEY "email_19" ("email"),
  UNIQUE KEY "firebaseUid_20" ("firebaseUid"),
  UNIQUE KEY "email_20" ("email"),
  UNIQUE KEY "firebaseUid_21" ("firebaseUid"),
  UNIQUE KEY "email_21" ("email"),
  UNIQUE KEY "firebaseUid_22" ("firebaseUid"),
  UNIQUE KEY "email_22" ("email"),
  UNIQUE KEY "firebaseUid_23" ("firebaseUid"),
  UNIQUE KEY "email_23" ("email"),
  UNIQUE KEY "firebaseUid_24" ("firebaseUid"),
  UNIQUE KEY "email_24" ("email"),
  UNIQUE KEY "firebaseUid_25" ("firebaseUid"),
  UNIQUE KEY "email_25" ("email"),
  UNIQUE KEY "firebaseUid_26" ("firebaseUid"),
  UNIQUE KEY "email_26" ("email"),
  UNIQUE KEY "firebaseUid_27" ("firebaseUid"),
  UNIQUE KEY "email_27" ("email"),
  UNIQUE KEY "firebaseUid_28" ("firebaseUid"),
  UNIQUE KEY "email_28" ("email"),
  UNIQUE KEY "firebaseUid_29" ("firebaseUid"),
  UNIQUE KEY "email_29" ("email"),
  UNIQUE KEY "firebaseUid_30" ("firebaseUid"),
  UNIQUE KEY "email_30" ("email"),
  UNIQUE KEY "firebaseUid_31" ("firebaseUid"),
  UNIQUE KEY "email_31" ("email"),
  UNIQUE KEY "firebaseUid_32" ("firebaseUid")
);

-- Dumping data for table `reels_users` (4 rows)
INSERT INTO `reels_users` (`id`, `firebaseUid`, `username`, `email`, `phoneNumber`, `role`, `password`, `bio`, `created_at`, `updated_at`, `category`, `website`, `userPhoto`, `fcmToken`) VALUES (4, NULL, 'Myddpoints', 'gokulchatbackup@gmail.com', '62649461', 'shopowner', '123456', 'Welcome to our restaurant profile!\n§CAT§American - Chicken Burger\n§WEB§www.mcdonalds.com\n§EMA§gokulchatbackup@gmail.com', '2026-08-04 10:35:37', '2026-09-15 11:08:04', 'American - Chicken Burger', 'www.mcdonalds.com', 'https://firebasestorage.googleapis.com/v0/b/thirai-tv.firebasestorage.app/o/profile_photos%2Favatar_1786431650595.jpg?alt=media&token=3b5f65b9-0ea3-48d5-b24f-aff950432590', 'dnv8tILOQLGwGkxaS5nEr9:APA91bGKAQQWTbDYXeLR8lwQBWpXYVkvh7lzV3Sl3oqyeA6L7eJi21NqGHKo1jgtklwpJLfIqpi1_S1k8pi5ClctYogHfuVluWVoPGfhWo2eMFc1MIVNjag');
INSERT INTO `reels_users` (`id`, `firebaseUid`, `username`, `email`, `phoneNumber`, `role`, `password`, `bio`, `created_at`, `updated_at`, `category`, `website`, `userPhoto`, `fcmToken`) VALUES (5, NULL, 'gokulsundar4545', 'gokulsundar4545@gmail.com', NULL, 'user', NULL, 'Welcome to our restaurant profile!', '2026-08-04 12:20:50', '2026-10-06 16:37:49', 'American - Chicken Burger', 'www.mcdonalds.com', 'https://images.unsplash.com/photo-1568901346375-23c9450c58cd?w=150', 'ceyi7p54TcCCAZGQYMm0oE:APA91bFlX-aqdBdnsdbY8owb5r5A6yIB0Gs_a2lrUH6ctjrxL81WYNifZz6IUhmCLkhmbTlVCBT9ItaiTnvW3lFxzcK-SzAMihwOo9ymeZElDmzK5ndPkbM');
INSERT INTO `reels_users` (`id`, `firebaseUid`, `username`, `email`, `phoneNumber`, `role`, `password`, `bio`, `created_at`, `updated_at`, `category`, `website`, `userPhoto`, `fcmToken`) VALUES (6, NULL, 'KFC chickens', 'dropmusic2024@gmail.com', '254949494946', 'shopowner', '123456', 'Welcome\n§CAT§American - Chicken\n§WEB§www.mcdonalds.com\n§EMA§dropmusic2024@gmail.com\n§COV§cover_1787572063826.jpg?alt=media&token=dbc7c25d-7549-4032-afba-688c59be248e', '2026-08-04 12:36:58', '2026-09-15 10:41:31', 'American - Chicken', 'www.mcdonalds.com', 'https://firebasestorage.googleapis.com/v0/b/thirai-tv.firebasestorage.app/o/profile_photos%2Favatar_1787047471157.jpg?alt=media&token=ab4f096b-0ca1-42b1-8381-0ccde5b47517', 'dnv8tILOQLGwGkxaS5nEr9:APA91bGKAQQWTbDYXeLR8lwQBWpXYVkvh7lzV3Sl3oqyeA6L7eJi21NqGHKo1jgtklwpJLfIqpi1_S1k8pi5ClctYogHfuVluWVoPGfhWo2eMFc1MIVNjag');
INSERT INTO `reels_users` (`id`, `firebaseUid`, `username`, `email`, `phoneNumber`, `role`, `password`, `bio`, `created_at`, `updated_at`, `category`, `website`, `userPhoto`, `fcmToken`) VALUES (22, NULL, 'ladz', 'danuja@mydd.app', '', 'shopowner', '123456', 'Welcome to our restaurant profile!\n§CAT§American - Chicken Burger\n§WEB§www.mcdonalds.com\n§EMA§danuja@mydd.app', '2026-09-14 11:39:56', '2026-09-14 15:11:36', 'American - Chicken Burger', 'www.mcdonalds.com', 'https://firebasestorage.googleapis.com/v0/b/thirai-tv.firebasestorage.app/o/profile_photos%2Favatar_1789398659879.jpg?alt=media&token=42206b5c-b78f-45a1-8444-72a40d05fcc2', 'eF2IRa8-SKazdrxJtMe6Zl:APA91bHBpx8dGdeBXRhVmJs1L5b2HsL-bHYdnReBV-r6nmolhhfYrVJTjc7BEB5R9EmdO99y2-nYu6ZTefUk1RrbByEN_1r0mwh8hi4sMBN9t4bTI8acJmE');

-- --------------------------------------------------------
-- Table structure for table `sections`
-- --------------------------------------------------------
DROP TABLE IF EXISTS `sections`;
CREATE TABLE "sections" (
  "id" int NOT NULL AUTO_INCREMENT,
  "sectionTitle" varchar(255) NOT NULL,
  "layoutType" int DEFAULT '1',
  "spanCount" int DEFAULT '1',
  "contentType" varchar(255) NOT NULL DEFAULT 'all',
  "createdAt" datetime NOT NULL,
  "updatedAt" datetime NOT NULL,
  PRIMARY KEY ("id")
);

-- Dumping data for table `sections` (3 rows)
INSERT INTO `sections` (`id`, `sectionTitle`, `layoutType`, `spanCount`, `contentType`, `createdAt`, `updatedAt`) VALUES (12, ' trensding playlist 📱🎶', 1, 1, 'home', '2026-07-09 08:29:15', '2026-07-09 15:33:10');
INSERT INTO `sections` (`id`, `sectionTitle`, `layoutType`, `spanCount`, `contentType`, `createdAt`, `updatedAt`) VALUES (13, 'U1 Drug playlist🎧⚡', 1, 1, 'home', '2026-07-09 08:29:23', '2026-07-09 15:32:47');
INSERT INTO `sections` (`id`, `sectionTitle`, `layoutType`, `spanCount`, `contentType`, `createdAt`, `updatedAt`) VALUES (14, 'yuvan', 1, 1, 'artist', '2026-07-09 08:38:43', '2026-07-09 08:38:43');

-- --------------------------------------------------------
-- Table structure for table `song_attributes`
-- --------------------------------------------------------
DROP TABLE IF EXISTS `song_attributes`;
CREATE TABLE "song_attributes" (
  "id" int NOT NULL AUTO_INCREMENT,
  "type" varchar(255) NOT NULL,
  "name" varchar(255) NOT NULL,
  "createdAt" datetime NOT NULL,
  "updatedAt" datetime NOT NULL,
  PRIMARY KEY ("id"),
  UNIQUE KEY "song_attributes_type_name" ("type","name")
);

-- Dumping data for table `song_attributes` (60 rows)
INSERT INTO `song_attributes` (`id`, `type`, `name`, `createdAt`, `updatedAt`) VALUES (1, 'Actor', 'Rajinikanth', '2026-07-10 15:09:40', '2026-07-10 15:09:40');
INSERT INTO `song_attributes` (`id`, `type`, `name`, `createdAt`, `updatedAt`) VALUES (2, 'Actor', 'Kamal Haasan', '2026-07-10 15:09:41', '2026-07-10 15:09:41');
INSERT INTO `song_attributes` (`id`, `type`, `name`, `createdAt`, `updatedAt`) VALUES (3, 'Actor', 'Vijay', '2026-07-10 15:09:42', '2026-07-10 15:09:42');
INSERT INTO `song_attributes` (`id`, `type`, `name`, `createdAt`, `updatedAt`) VALUES (4, 'Actor', 'Ajith Kumar', '2026-07-10 15:09:43', '2026-07-10 15:09:43');
INSERT INTO `song_attributes` (`id`, `type`, `name`, `createdAt`, `updatedAt`) VALUES (5, 'Actor', 'Suriya', '2026-07-10 15:09:44', '2026-07-10 15:09:44');
INSERT INTO `song_attributes` (`id`, `type`, `name`, `createdAt`, `updatedAt`) VALUES (6, 'Actor', 'Dhanush', '2026-07-10 15:09:45', '2026-07-10 15:09:45');
INSERT INTO `song_attributes` (`id`, `type`, `name`, `createdAt`, `updatedAt`) VALUES (7, 'Actor', 'Sivakarthikeyan', '2026-07-10 15:09:46', '2026-07-10 15:09:46');
INSERT INTO `song_attributes` (`id`, `type`, `name`, `createdAt`, `updatedAt`) VALUES (8, 'Actor', 'Vikram', '2026-07-10 15:09:46', '2026-07-10 15:09:46');
INSERT INTO `song_attributes` (`id`, `type`, `name`, `createdAt`, `updatedAt`) VALUES (9, 'Actor', 'Karthi', '2026-07-10 15:09:47', '2026-07-10 15:09:47');
INSERT INTO `song_attributes` (`id`, `type`, `name`, `createdAt`, `updatedAt`) VALUES (10, 'Actor', 'Jayam Ravi', '2026-07-10 15:09:48', '2026-07-10 15:09:48');
INSERT INTO `song_attributes` (`id`, `type`, `name`, `createdAt`, `updatedAt`) VALUES (11, 'Heroine', 'Nayanthara', '2026-07-10 15:09:49', '2026-07-10 15:09:49');
INSERT INTO `song_attributes` (`id`, `type`, `name`, `createdAt`, `updatedAt`) VALUES (12, 'Heroine', 'Trisha', '2026-07-10 15:09:50', '2026-07-10 15:09:50');
INSERT INTO `song_attributes` (`id`, `type`, `name`, `createdAt`, `updatedAt`) VALUES (13, 'Heroine', 'Keerthy Suresh', '2026-07-10 15:09:51', '2026-07-10 15:09:51');
INSERT INTO `song_attributes` (`id`, `type`, `name`, `createdAt`, `updatedAt`) VALUES (14, 'Heroine', 'Samantha', '2026-07-10 15:09:52', '2026-07-10 15:09:52');
INSERT INTO `song_attributes` (`id`, `type`, `name`, `createdAt`, `updatedAt`) VALUES (15, 'Heroine', 'Sai Pallavi', '2026-07-10 15:09:53', '2026-07-10 15:09:53');
INSERT INTO `song_attributes` (`id`, `type`, `name`, `createdAt`, `updatedAt`) VALUES (16, 'Heroine', 'Tamannaah', '2026-07-10 15:09:54', '2026-07-10 15:09:54');
INSERT INTO `song_attributes` (`id`, `type`, `name`, `createdAt`, `updatedAt`) VALUES (17, 'Heroine', 'Anushka Shetty', '2026-07-10 15:09:55', '2026-07-10 15:09:55');
INSERT INTO `song_attributes` (`id`, `type`, `name`, `createdAt`, `updatedAt`) VALUES (18, 'Heroine', 'Aishwarya Rajesh', '2026-07-10 15:09:56', '2026-07-10 15:09:56');
INSERT INTO `song_attributes` (`id`, `type`, `name`, `createdAt`, `updatedAt`) VALUES (19, 'Heroine', 'Priya Bhavani Shankar', '2026-07-10 15:09:57', '2026-07-10 15:09:57');
INSERT INTO `song_attributes` (`id`, `type`, `name`, `createdAt`, `updatedAt`) VALUES (20, 'Heroine', 'Rashmika Mandanna', '2026-07-10 15:09:58', '2026-07-10 15:09:58');
INSERT INTO `song_attributes` (`id`, `type`, `name`, `createdAt`, `updatedAt`) VALUES (21, 'Singer', 'S. P. Balasubrahmanyam', '2026-07-10 15:09:58', '2026-07-10 15:09:58');
INSERT INTO `song_attributes` (`id`, `type`, `name`, `createdAt`, `updatedAt`) VALUES (22, 'Singer', 'K. S. Chithra', '2026-07-10 15:09:59', '2026-07-10 15:09:59');
INSERT INTO `song_attributes` (`id`, `type`, `name`, `createdAt`, `updatedAt`) VALUES (23, 'Singer', 'Shreya Ghoshal', '2026-07-10 15:10:00', '2026-07-10 15:10:00');
INSERT INTO `song_attributes` (`id`, `type`, `name`, `createdAt`, `updatedAt`) VALUES (24, 'Singer', 'Sid Sriram', '2026-07-10 15:10:01', '2026-07-10 15:10:01');
INSERT INTO `song_attributes` (`id`, `type`, `name`, `createdAt`, `updatedAt`) VALUES (25, 'Singer', 'Hariharan', '2026-07-10 15:10:02', '2026-07-10 15:10:02');
INSERT INTO `song_attributes` (`id`, `type`, `name`, `createdAt`, `updatedAt`) VALUES (26, 'Singer', 'S. Janaki', '2026-07-10 15:10:03', '2026-07-10 15:10:03');
INSERT INTO `song_attributes` (`id`, `type`, `name`, `createdAt`, `updatedAt`) VALUES (27, 'Singer', 'Unnikrishnan', '2026-07-10 15:10:04', '2026-07-10 15:10:04');
INSERT INTO `song_attributes` (`id`, `type`, `name`, `createdAt`, `updatedAt`) VALUES (28, 'Singer', 'Chinmayi', '2026-07-10 15:10:05', '2026-07-10 15:10:05');
INSERT INTO `song_attributes` (`id`, `type`, `name`, `createdAt`, `updatedAt`) VALUES (29, 'Singer', 'Anirudh Ravichander', '2026-07-10 15:10:06', '2026-07-10 15:10:06');
INSERT INTO `song_attributes` (`id`, `type`, `name`, `createdAt`, `updatedAt`) VALUES (30, 'Singer', 'Haricharan', '2026-07-10 15:10:07', '2026-07-10 15:10:07');
INSERT INTO `song_attributes` (`id`, `type`, `name`, `createdAt`, `updatedAt`) VALUES (31, 'Movie', 'Baasha', '2026-07-10 15:10:08', '2026-07-10 15:10:08');
INSERT INTO `song_attributes` (`id`, `type`, `name`, `createdAt`, `updatedAt`) VALUES (32, 'Movie', 'Thalapathi', '2026-07-10 15:10:09', '2026-07-10 15:10:09');
INSERT INTO `song_attributes` (`id`, `type`, `name`, `createdAt`, `updatedAt`) VALUES (33, 'Movie', 'Ghilli', '2026-07-10 15:10:09', '2026-07-10 15:10:09');
INSERT INTO `song_attributes` (`id`, `type`, `name`, `createdAt`, `updatedAt`) VALUES (34, 'Movie', 'Vikram', '2026-07-10 15:10:10', '2026-07-10 15:10:10');
INSERT INTO `song_attributes` (`id`, `type`, `name`, `createdAt`, `updatedAt`) VALUES (35, 'Movie', 'Soorarai Pottru', '2026-07-10 15:10:11', '2026-07-10 15:10:11');
INSERT INTO `song_attributes` (`id`, `type`, `name`, `createdAt`, `updatedAt`) VALUES (36, 'Movie', 'Asuran', '2026-07-10 15:10:12', '2026-07-10 15:10:12');
INSERT INTO `song_attributes` (`id`, `type`, `name`, `createdAt`, `updatedAt`) VALUES (37, 'Movie', 'Kaithi', '2026-07-10 15:10:13', '2026-07-10 15:10:13');
INSERT INTO `song_attributes` (`id`, `type`, `name`, `createdAt`, `updatedAt`) VALUES (38, 'Movie', 'Mersal', '2026-07-10 15:10:14', '2026-07-10 15:10:14');
INSERT INTO `song_attributes` (`id`, `type`, `name`, `createdAt`, `updatedAt`) VALUES (39, 'Movie', 'Jai Bhim', '2026-07-10 15:10:15', '2026-07-10 15:10:15');
INSERT INTO `song_attributes` (`id`, `type`, `name`, `createdAt`, `updatedAt`) VALUES (40, 'Movie', 'Love Today', '2026-07-10 15:10:16', '2026-07-10 15:10:16');
INSERT INTO `song_attributes` (`id`, `type`, `name`, `createdAt`, `updatedAt`) VALUES (41, 'MusicDirector', 'A. R. Rahman', '2026-07-10 15:10:17', '2026-07-10 15:10:17');
INSERT INTO `song_attributes` (`id`, `type`, `name`, `createdAt`, `updatedAt`) VALUES (42, 'MusicDirector', 'Ilaiyaraaja', '2026-07-10 15:10:18', '2026-07-10 15:10:18');
INSERT INTO `song_attributes` (`id`, `type`, `name`, `createdAt`, `updatedAt`) VALUES (43, 'MusicDirector', 'Anirudh Ravichander', '2026-07-10 15:10:19', '2026-07-10 15:10:19');
INSERT INTO `song_attributes` (`id`, `type`, `name`, `createdAt`, `updatedAt`) VALUES (44, 'MusicDirector', 'Yuvan Shankar Raja', '2026-07-10 15:10:20', '2026-07-10 15:10:20');
INSERT INTO `song_attributes` (`id`, `type`, `name`, `createdAt`, `updatedAt`) VALUES (45, 'MusicDirector', 'Harris Jayaraj', '2026-07-10 15:10:20', '2026-07-10 15:10:20');
INSERT INTO `song_attributes` (`id`, `type`, `name`, `createdAt`, `updatedAt`) VALUES (46, 'MusicDirector', 'G. V. Prakash Kumar', '2026-07-10 15:10:21', '2026-07-10 15:10:21');
INSERT INTO `song_attributes` (`id`, `type`, `name`, `createdAt`, `updatedAt`) VALUES (47, 'MusicDirector', 'D. Imman', '2026-07-10 15:10:22', '2026-07-10 15:10:22');
INSERT INTO `song_attributes` (`id`, `type`, `name`, `createdAt`, `updatedAt`) VALUES (48, 'MusicDirector', 'Santhosh Narayanan', '2026-07-10 15:10:23', '2026-07-10 15:10:23');
INSERT INTO `song_attributes` (`id`, `type`, `name`, `createdAt`, `updatedAt`) VALUES (49, 'MusicDirector', 'Vidyasagar', '2026-07-10 15:10:24', '2026-07-10 15:10:24');
INSERT INTO `song_attributes` (`id`, `type`, `name`, `createdAt`, `updatedAt`) VALUES (50, 'MusicDirector', 'Deva', '2026-07-10 15:10:25', '2026-07-10 15:10:25');
INSERT INTO `song_attributes` (`id`, `type`, `name`, `createdAt`, `updatedAt`) VALUES (51, 'Genre', 'Melody', '2026-07-10 15:10:26', '2026-07-10 15:10:26');
INSERT INTO `song_attributes` (`id`, `type`, `name`, `createdAt`, `updatedAt`) VALUES (52, 'Genre', 'Romantic', '2026-07-10 15:10:27', '2026-07-10 15:10:27');
INSERT INTO `song_attributes` (`id`, `type`, `name`, `createdAt`, `updatedAt`) VALUES (53, 'Genre', 'Folk', '2026-07-10 15:10:28', '2026-07-10 15:10:28');
INSERT INTO `song_attributes` (`id`, `type`, `name`, `createdAt`, `updatedAt`) VALUES (54, 'Genre', 'Devotional', '2026-07-10 15:10:29', '2026-07-10 15:10:29');
INSERT INTO `song_attributes` (`id`, `type`, `name`, `createdAt`, `updatedAt`) VALUES (55, 'Genre', 'Classical', '2026-07-10 15:10:30', '2026-07-10 15:10:30');
INSERT INTO `song_attributes` (`id`, `type`, `name`, `createdAt`, `updatedAt`) VALUES (56, 'Genre', 'Mass', '2026-07-10 15:10:31', '2026-07-10 15:10:31');
INSERT INTO `song_attributes` (`id`, `type`, `name`, `createdAt`, `updatedAt`) VALUES (57, 'Genre', 'Dance', '2026-07-10 15:10:31', '2026-07-10 15:10:31');
INSERT INTO `song_attributes` (`id`, `type`, `name`, `createdAt`, `updatedAt`) VALUES (58, 'Genre', 'Sad', '2026-07-10 15:10:32', '2026-07-10 15:10:32');
INSERT INTO `song_attributes` (`id`, `type`, `name`, `createdAt`, `updatedAt`) VALUES (59, 'Genre', 'Hip Hop', '2026-07-10 15:10:33', '2026-07-10 15:10:33');
INSERT INTO `song_attributes` (`id`, `type`, `name`, `createdAt`, `updatedAt`) VALUES (60, 'Genre', 'Gaana', '2026-07-10 15:10:34', '2026-07-10 15:10:34');

-- --------------------------------------------------------
-- Table structure for table `songs`
-- --------------------------------------------------------
DROP TABLE IF EXISTS `songs`;
CREATE TABLE "songs" (
  "id" int NOT NULL AUTO_INCREMENT,
  "audioName" varchar(255) NOT NULL,
  "audioUrl" varchar(255) NOT NULL,
  "imageUrl" varchar(255) DEFAULT NULL,
  "categoryId" int DEFAULT NULL,
  "createdAt" datetime NOT NULL,
  "updatedAt" datetime NOT NULL,
  "lyrics" text,
  "actorName" varchar(255) DEFAULT NULL,
  "heroineName" varchar(255) DEFAULT NULL,
  "singerName" varchar(255) DEFAULT NULL,
  "movieName" varchar(255) DEFAULT NULL,
  "musicDirector" varchar(255) DEFAULT NULL,
  "releaseYear" varchar(255) DEFAULT NULL,
  "genre" varchar(255) DEFAULT NULL,
  PRIMARY KEY ("id"),
  KEY "categoryId" ("categoryId"),
  CONSTRAINT "songs_ibfk_1" FOREIGN KEY ("categoryId") REFERENCES "categories" ("id") ON DELETE SET NULL ON UPDATE CASCADE
);

-- Dumping data for table `songs` (145 rows)
INSERT INTO `songs` (`id`, `audioName`, `audioUrl`, `imageUrl`, `categoryId`, `createdAt`, `updatedAt`, `lyrics`, `actorName`, `heroineName`, `singerName`, `movieName`, `musicDirector`, `releaseYear`, `genre`) VALUES (255, 'Anbenum', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783585967387-157357753.mp3', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783585969253-194632002.jpg', 37, '2026-07-09 08:32:51', '2026-07-09 08:32:51', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL);
INSERT INTO `songs` (`id`, `audioName`, `audioUrl`, `imageUrl`, `categoryId`, `createdAt`, `updatedAt`, `lyrics`, `actorName`, `heroineName`, `singerName`, `movieName`, `musicDirector`, `releaseYear`, `genre`) VALUES (256, 'Badass', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783585972611-256393831.mp3', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783585974051-916111303.jpg', 37, '2026-07-09 08:32:55', '2026-07-09 08:32:55', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL);
INSERT INTO `songs` (`id`, `audioName`, `audioUrl`, `imageUrl`, `categoryId`, `createdAt`, `updatedAt`, `lyrics`, `actorName`, `heroineName`, `singerName`, `movieName`, `musicDirector`, `releaseYear`, `genre`) VALUES (257, 'Bloody-Sweet', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783585975870-216625048.mp3', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783585978614-519253295.jpg', 37, '2026-07-09 08:32:59', '2026-07-09 08:32:59', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL);
INSERT INTO `songs` (`id`, `audioName`, `audioUrl`, `imageUrl`, `categoryId`, `createdAt`, `updatedAt`, `lyrics`, `actorName`, `heroineName`, `singerName`, `movieName`, `musicDirector`, `releaseYear`, `genre`) VALUES (258, 'Glimpse-of-Antony-Das', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783585980127-259006136.mp3', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783585981798-679731060.jpg', 37, '2026-07-09 08:33:02', '2026-07-09 08:33:02', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL);
INSERT INTO `songs` (`id`, `audioName`, `audioUrl`, `imageUrl`, `categoryId`, `createdAt`, `updatedAt`, `lyrics`, `actorName`, `heroineName`, `singerName`, `movieName`, `musicDirector`, `releaseYear`, `genre`) VALUES (259, 'Glimpse-of-Harold-Das', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783585983324-595987136.mp3', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783585984628-25041245.jpg', 37, '2026-07-09 08:33:05', '2026-07-09 08:33:05', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL);
INSERT INTO `songs` (`id`, `audioName`, `audioUrl`, `imageUrl`, `categoryId`, `createdAt`, `updatedAt`, `lyrics`, `actorName`, `heroineName`, `singerName`, `movieName`, `musicDirector`, `releaseYear`, `genre`) VALUES (260, 'Lokiverse-2.0', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783585986169-203958114.mp3', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783585987496-695623100.jpg', 37, '2026-07-09 08:33:08', '2026-07-09 08:33:08', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL);
INSERT INTO `songs` (`id`, `audioName`, `audioUrl`, `imageUrl`, `categoryId`, `createdAt`, `updatedAt`, `lyrics`, `actorName`, `heroineName`, `singerName`, `movieName`, `musicDirector`, `releaseYear`, `genre`) VALUES (261, 'Naa-Ready', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783585988959-252277467.mp3', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783585990951-315345601.jpg', 37, '2026-07-09 08:33:11', '2026-07-09 08:33:11', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL);
INSERT INTO `songs` (`id`, `audioName`, `audioUrl`, `imageUrl`, `categoryId`, `createdAt`, `updatedAt`, `lyrics`, `actorName`, `heroineName`, `singerName`, `movieName`, `musicDirector`, `releaseYear`, `genre`) VALUES (262, 'Anbe-Anbe', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783586008393-792127115.mp3', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783586011823-625617889.jpg', 38, '2026-07-09 08:33:33', '2026-07-09 08:33:33', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL);
INSERT INTO `songs` (`id`, `audioName`, `audioUrl`, `imageUrl`, `categoryId`, `createdAt`, `updatedAt`, `lyrics`, `actorName`, `heroineName`, `singerName`, `movieName`, `musicDirector`, `releaseYear`, `genre`) VALUES (263, 'Columbus-Columbu', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783586014964-618035311.mp3', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783586017947-285869177.jpg', 38, '2026-07-09 08:33:38', '2026-07-09 08:33:38', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL);
INSERT INTO `songs` (`id`, `audioName`, `audioUrl`, `imageUrl`, `categoryId`, `createdAt`, `updatedAt`, `lyrics`, `actorName`, `heroineName`, `singerName`, `movieName`, `musicDirector`, `releaseYear`, `genre`) VALUES (264, 'Ennake-Ennaka', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783586019496-646715694.mp3', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783586023426-77300906.jpg', 38, '2026-07-09 08:33:44', '2026-07-09 08:33:44', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL);
INSERT INTO `songs` (`id`, `audioName`, `audioUrl`, `imageUrl`, `categoryId`, `createdAt`, `updatedAt`, `lyrics`, `actorName`, `heroineName`, `singerName`, `movieName`, `musicDirector`, `releaseYear`, `genre`) VALUES (265, 'Kannodu-Kaanberallam', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783586025128-26322447.mp3', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783586028253-900967235.jpg', 38, '2026-07-09 08:33:48', '2026-07-09 08:33:48', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL);
INSERT INTO `songs` (`id`, `audioName`, `audioUrl`, `imageUrl`, `categoryId`, `createdAt`, `updatedAt`, `lyrics`, `actorName`, `heroineName`, `singerName`, `movieName`, `musicDirector`, `releaseYear`, `genre`) VALUES (266, 'Poovukkul', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783586030154-116394876.mp3', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783586032856-258626547.jpg', 38, '2026-07-09 08:33:53', '2026-07-09 08:33:53', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL);
INSERT INTO `songs` (`id`, `audioName`, `audioUrl`, `imageUrl`, `categoryId`, `createdAt`, `updatedAt`, `lyrics`, `actorName`, `heroineName`, `singerName`, `movieName`, `musicDirector`, `releaseYear`, `genre`) VALUES (267, 'Varaya-Thozhi', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783586034367-81070697.mp3', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783586036247-240519454.jpg', 38, '2026-07-09 08:33:56', '2026-07-09 08:33:56', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL);
INSERT INTO `songs` (`id`, `audioName`, `audioUrl`, `imageUrl`, `categoryId`, `createdAt`, `updatedAt`, `lyrics`, `actorName`, `heroineName`, `singerName`, `movieName`, `musicDirector`, `releaseYear`, `genre`) VALUES (268, 'A Life Full of Love Theme (Instrumental)', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783586052632-657249272.mp3', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783586053948-985865165.jpg', 39, '2026-07-09 08:34:16', '2026-07-09 08:34:16', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL);
INSERT INTO `songs` (`id`, `audioName`, `audioUrl`, `imageUrl`, `categoryId`, `createdAt`, `updatedAt`, `lyrics`, `actorName`, `heroineName`, `singerName`, `movieName`, `musicDirector`, `releaseYear`, `genre`) VALUES (269, 'Come on Girls (The Celebration of Love)', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783586057120-949009854.mp3', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783586059077-272858774.jpg', 39, '2026-07-09 08:34:20', '2026-07-09 08:34:20', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL);
INSERT INTO `songs` (`id`, `audioName`, `audioUrl`, `imageUrl`, `categoryId`, `createdAt`, `updatedAt`, `lyrics`, `actorName`, `heroineName`, `singerName`, `movieName`, `musicDirector`, `releaseYear`, `genre`) VALUES (270, 'Idhazhin Oram (The Innocence of Love)', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783586060832-118344386.mp3', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783586061847-585440851.jpg', 39, '2026-07-09 08:34:22', '2026-07-09 08:34:22', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL);
INSERT INTO `songs` (`id`, `audioName`, `audioUrl`, `imageUrl`, `categoryId`, `createdAt`, `updatedAt`, `lyrics`, `actorName`, `heroineName`, `singerName`, `movieName`, `musicDirector`, `releaseYear`, `genre`) VALUES (271, 'Kannazhaga (The Kiss of Love)', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783586063366-268513418.mp3', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783586064452-955556887.jpg', 39, '2026-07-09 08:34:25', '2026-07-09 08:34:25', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL);
INSERT INTO `songs` (`id`, `audioName`, `audioUrl`, `imageUrl`, `categoryId`, `createdAt`, `updatedAt`, `lyrics`, `actorName`, `heroineName`, `singerName`, `movieName`, `musicDirector`, `releaseYear`, `genre`) VALUES (272, 'Nee Paartha Vizhigal (The Touch of Love)', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783586065940-334880697.mp3', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783586068363-498163565.jpg', 39, '2026-07-09 08:34:29', '2026-07-09 08:34:29', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL);
INSERT INTO `songs` (`id`, `audioName`, `audioUrl`, `imageUrl`, `categoryId`, `createdAt`, `updatedAt`, `lyrics`, `actorName`, `heroineName`, `singerName`, `movieName`, `musicDirector`, `releaseYear`, `genre`) VALUES (273, 'Po Nee Po (Remix - The Scream of Love)', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783586069857-423389587.mp3', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783586071060-895722862.jpg', 39, '2026-07-09 08:34:31', '2026-07-09 08:34:31', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL);
INSERT INTO `songs` (`id`, `audioName`, `audioUrl`, `imageUrl`, `categoryId`, `createdAt`, `updatedAt`, `lyrics`, `actorName`, `heroineName`, `singerName`, `movieName`, `musicDirector`, `releaseYear`, `genre`) VALUES (274, 'Po Nee Po (The Pain of Love)', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783586072633-693707850.mp3', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783586075028-120391403.jpg', 39, '2026-07-09 08:34:35', '2026-07-09 08:34:35', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL);
INSERT INTO `songs` (`id`, `audioName`, `audioUrl`, `imageUrl`, `categoryId`, `createdAt`, `updatedAt`, `lyrics`, `actorName`, `heroineName`, `singerName`, `movieName`, `musicDirector`, `releaseYear`, `genre`) VALUES (275, 'The Rhythm of Love Theme (Theme)', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783586076594-815136135.mp3', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783586077402-9635305.jpg', 39, '2026-07-09 08:34:38', '2026-07-09 08:34:38', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL);
INSERT INTO `songs` (`id`, `audioName`, `audioUrl`, `imageUrl`, `categoryId`, `createdAt`, `updatedAt`, `lyrics`, `actorName`, `heroineName`, `singerName`, `movieName`, `musicDirector`, `releaseYear`, `genre`) VALUES (276, 'Theme of 3', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783586078891-483564456.mp3', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783586079976-982027115.jpg', 39, '2026-07-09 08:34:40', '2026-07-09 08:34:40', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL);
INSERT INTO `songs` (`id`, `audioName`, `audioUrl`, `imageUrl`, `categoryId`, `createdAt`, `updatedAt`, `lyrics`, `actorName`, `heroineName`, `singerName`, `movieName`, `musicDirector`, `releaseYear`, `genre`) VALUES (277, 'Why This Kolaveri Di (The Soup of Love)', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783586081483-271316382.mp3', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783586083352-200352496.jpg', 39, '2026-07-09 08:34:44', '2026-07-09 08:34:44', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL);
INSERT INTO `songs` (`id`, `audioName`, `audioUrl`, `imageUrl`, `categoryId`, `createdAt`, `updatedAt`, `lyrics`, `actorName`, `heroineName`, `singerName`, `movieName`, `musicDirector`, `releaseYear`, `genre`) VALUES (278, 'Aye-Sinamika', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783586101383-656544789.mp3', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783586105149-254911882.jpg', 40, '2026-07-09 08:35:07', '2026-07-09 08:35:07', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL);
INSERT INTO `songs` (`id`, `audioName`, `audioUrl`, `imageUrl`, `categoryId`, `createdAt`, `updatedAt`, `lyrics`, `actorName`, `heroineName`, `singerName`, `movieName`, `musicDirector`, `releaseYear`, `genre`) VALUES (279, 'Kaara-Aattakkaara', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783586108433-705543443.mp3', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783586111648-94941488.jpg', 40, '2026-07-09 08:35:12', '2026-07-09 08:35:12', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL);
INSERT INTO `songs` (`id`, `audioName`, `audioUrl`, `imageUrl`, `categoryId`, `createdAt`, `updatedAt`, `lyrics`, `actorName`, `heroineName`, `singerName`, `movieName`, `musicDirector`, `releaseYear`, `genre`) VALUES (280, 'Malargal-Kaettaen', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783586113236-681712509.mp3', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783586115249-230376667.jpg', 40, '2026-07-09 08:35:15', '2026-07-09 08:35:15', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL);
INSERT INTO `songs` (`id`, `audioName`, `audioUrl`, `imageUrl`, `categoryId`, `createdAt`, `updatedAt`, `lyrics`, `actorName`, `heroineName`, `singerName`, `movieName`, `musicDirector`, `releaseYear`, `genre`) VALUES (281, 'Maula-Wa-Sallim', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783586116707-673995641.mp3', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783586118564-31055041.jpg', 40, '2026-07-09 08:35:19', '2026-07-09 08:35:19', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL);
INSERT INTO `songs` (`id`, `audioName`, `audioUrl`, `imageUrl`, `categoryId`, `createdAt`, `updatedAt`, `lyrics`, `actorName`, `heroineName`, `singerName`, `movieName`, `musicDirector`, `releaseYear`, `genre`) VALUES (282, 'Mental-Manadhil', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783586120024-715706123.mp3', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783586121448-157419159.jpg', 40, '2026-07-09 08:35:22', '2026-07-09 08:35:22', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL);
INSERT INTO `songs` (`id`, `audioName`, `audioUrl`, `imageUrl`, `categoryId`, `createdAt`, `updatedAt`, `lyrics`, `actorName`, `heroineName`, `singerName`, `movieName`, `musicDirector`, `releaseYear`, `genre`) VALUES (283, 'Mental-Manadhil-Female', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783586123089-72134827.mp3', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783586130647-171894084.jpg', 40, '2026-07-09 08:35:31', '2026-07-09 08:35:31', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL);
INSERT INTO `songs` (`id`, `audioName`, `audioUrl`, `imageUrl`, `categoryId`, `createdAt`, `updatedAt`, `lyrics`, `actorName`, `heroineName`, `singerName`, `movieName`, `musicDirector`, `releaseYear`, `genre`) VALUES (284, 'Naane-Varugiraen', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783586132307-20739941.mp3', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783586135547-57312984.jpg', 40, '2026-07-09 08:35:36', '2026-07-09 08:35:36', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL);
INSERT INTO `songs` (`id`, `audioName`, `audioUrl`, `imageUrl`, `categoryId`, `createdAt`, `updatedAt`, `lyrics`, `actorName`, `heroineName`, `singerName`, `movieName`, `musicDirector`, `releaseYear`, `genre`) VALUES (285, 'Parandhu-Sella-Vaa', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783586137053-749445284.mp3', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783586138654-252914541.jpg', 40, '2026-07-09 08:35:39', '2026-07-09 08:35:39', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL);
INSERT INTO `songs` (`id`, `audioName`, `audioUrl`, `imageUrl`, `categoryId`, `createdAt`, `updatedAt`, `lyrics`, `actorName`, `heroineName`, `singerName`, `movieName`, `musicDirector`, `releaseYear`, `genre`) VALUES (286, 'Theera-Ulaa', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783586140123-219484064.mp3', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783586143029-239379915.jpg', 40, '2026-07-09 08:35:43', '2026-07-09 08:35:43', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL);
INSERT INTO `songs` (`id`, `audioName`, `audioUrl`, `imageUrl`, `categoryId`, `createdAt`, `updatedAt`, `lyrics`, `actorName`, `heroineName`, `singerName`, `movieName`, `musicDirector`, `releaseYear`, `genre`) VALUES (287, 'Bang-Bang-Bang', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783586164592-116448533.mp3', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783586166358-136217238.jpg', 41, '2026-07-09 08:36:08', '2026-07-09 08:36:08', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL);
INSERT INTO `songs` (`id`, `audioName`, `audioUrl`, `imageUrl`, `categoryId`, `createdAt`, `updatedAt`, `lyrics`, `actorName`, `heroineName`, `singerName`, `movieName`, `musicDirector`, `releaseYear`, `genre`) VALUES (288, 'Ek-Do-Theen', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783586169894-863133298.mp3', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783586172349-58916323.jpg', 41, '2026-07-09 08:36:13', '2026-07-09 08:36:13', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL);
INSERT INTO `songs` (`id`, `audioName`, `audioUrl`, `imageUrl`, `categoryId`, `createdAt`, `updatedAt`, `lyrics`, `actorName`, `heroineName`, `singerName`, `movieName`, `musicDirector`, `releaseYear`, `genre`) VALUES (289, 'Kadhal-Aasai', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783586173912-251896331.mp3', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783586174771-296144488.jpg', 52, '2026-07-09 08:36:15', '2026-07-13 09:02:21', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL);
INSERT INTO `songs` (`id`, `audioName`, `audioUrl`, `imageUrl`, `categoryId`, `createdAt`, `updatedAt`, `lyrics`, `actorName`, `heroineName`, `singerName`, `movieName`, `musicDirector`, `releaseYear`, `genre`) VALUES (290, 'Oru-Kan-Jaadai', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783586176281-888599385.mp3', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783586179233-71681944.jpg', 52, '2026-07-09 08:36:19', '2026-07-13 09:02:21', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL);
INSERT INTO `songs` (`id`, `audioName`, `audioUrl`, `imageUrl`, `categoryId`, `createdAt`, `updatedAt`, `lyrics`, `actorName`, `heroineName`, `singerName`, `movieName`, `musicDirector`, `releaseYear`, `genre`) VALUES (291, 'Sirippu-En', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783586180723-840731281.mp3', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783586182549-365638447.jpg', 41, '2026-07-09 08:36:23', '2026-07-09 08:36:23', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL);
INSERT INTO `songs` (`id`, `audioName`, `audioUrl`, `imageUrl`, `categoryId`, `createdAt`, `updatedAt`, `lyrics`, `actorName`, `heroineName`, `singerName`, `movieName`, `musicDirector`, `releaseYear`, `genre`) VALUES (292, 'Adada-Mazhaida', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783586221797-38796128.mp3', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783586224740-830590904.jpg', 42, '2026-07-09 08:37:06', '2026-07-09 08:37:06', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL);
INSERT INTO `songs` (`id`, `audioName`, `audioUrl`, `imageUrl`, `categoryId`, `createdAt`, `updatedAt`, `lyrics`, `actorName`, `heroineName`, `singerName`, `movieName`, `musicDirector`, `releaseYear`, `genre`) VALUES (293, 'En-Kadhal-Solla', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783586227963-542590540.mp3', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783586229846-99407587.jpg', 42, '2026-07-09 08:37:10', '2026-07-09 08:37:10', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL);
INSERT INTO `songs` (`id`, `audioName`, `audioUrl`, `imageUrl`, `categoryId`, `createdAt`, `updatedAt`, `lyrics`, `actorName`, `heroineName`, `singerName`, `movieName`, `musicDirector`, `releaseYear`, `genre`) VALUES (294, 'Poongatre-Poongatre', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783586231336-716458695.mp3', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783586232856-26846845.jpg', 42, '2026-07-09 08:37:13', '2026-07-09 08:37:13', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL);
INSERT INTO `songs` (`id`, `audioName`, `audioUrl`, `imageUrl`, `categoryId`, `createdAt`, `updatedAt`, `lyrics`, `actorName`, `heroineName`, `singerName`, `movieName`, `musicDirector`, `releaseYear`, `genre`) VALUES (295, 'Suthuthe-Suthuthe-Bhoomi', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783586234457-476863598.mp3', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783586237475-175857582.jpg', 42, '2026-07-09 08:37:18', '2026-07-09 08:37:18', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL);
INSERT INTO `songs` (`id`, `audioName`, `audioUrl`, `imageUrl`, `categoryId`, `createdAt`, `updatedAt`, `lyrics`, `actorName`, `heroineName`, `singerName`, `movieName`, `musicDirector`, `releaseYear`, `genre`) VALUES (296, 'Thuli-Thuli-Mazhaiyaai', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783586238954-724215380.mp3', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783586240459-313406797.jpg', 42, '2026-07-09 08:37:21', '2026-07-09 08:37:21', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL);
INSERT INTO `songs` (`id`, `audioName`, `audioUrl`, `imageUrl`, `categoryId`, `createdAt`, `updatedAt`, `lyrics`, `actorName`, `heroineName`, `singerName`, `movieName`, `musicDirector`, `releaseYear`, `genre`) VALUES (297, 'Yedho-Ondru-Ennai', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783586241930-367192592.mp3', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783586243350-595083545.jpg', 42, '2026-07-09 08:37:24', '2026-07-09 08:37:24', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL);
INSERT INTO `songs` (`id`, `audioName`, `audioUrl`, `imageUrl`, `categoryId`, `createdAt`, `updatedAt`, `lyrics`, `actorName`, `heroineName`, `singerName`, `movieName`, `musicDirector`, `releaseYear`, `genre`) VALUES (298, 'Chella-Kutti', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783586260551-409875355.mp3', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783586261899-177233442.jpg', 43, '2026-07-09 08:37:45', '2026-07-09 08:37:45', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL);
INSERT INTO `songs` (`id`, `audioName`, `audioUrl`, `imageUrl`, `categoryId`, `createdAt`, `updatedAt`, `lyrics`, `actorName`, `heroineName`, `singerName`, `movieName`, `musicDirector`, `releaseYear`, `genre`) VALUES (299, 'Dub-Theri-Step', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783586266413-747185943.mp3', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783586268029-549456849.jpg', 52, '2026-07-09 08:37:48', '2026-07-13 09:02:21', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL);
INSERT INTO `songs` (`id`, `audioName`, `audioUrl`, `imageUrl`, `categoryId`, `createdAt`, `updatedAt`, `lyrics`, `actorName`, `heroineName`, `singerName`, `movieName`, `musicDirector`, `releaseYear`, `genre`) VALUES (300, 'Eena-Meena-Teeka', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783586269601-660390330.mp3', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783586270956-662399953.jpg', 43, '2026-07-09 08:37:51', '2026-07-09 08:37:51', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL);
INSERT INTO `songs` (`id`, `audioName`, `audioUrl`, `imageUrl`, `categoryId`, `createdAt`, `updatedAt`, `lyrics`, `actorName`, `heroineName`, `singerName`, `movieName`, `musicDirector`, `releaseYear`, `genre`) VALUES (301, 'En-Jeevan', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783586272397-288398538.mp3', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783586276179-546996882.jpg', 43, '2026-07-09 08:37:57', '2026-07-09 08:37:57', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL);
INSERT INTO `songs` (`id`, `audioName`, `audioUrl`, `imageUrl`, `categoryId`, `createdAt`, `updatedAt`, `lyrics`, `actorName`, `heroineName`, `singerName`, `movieName`, `musicDirector`, `releaseYear`, `genre`) VALUES (302, 'Jitthu-Jiladi', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783586277985-533041394.mp3', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783586281192-930314888.jpg', 43, '2026-07-09 08:38:01', '2026-07-09 08:38:01', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL);
INSERT INTO `songs` (`id`, `audioName`, `audioUrl`, `imageUrl`, `categoryId`, `createdAt`, `updatedAt`, `lyrics`, `actorName`, `heroineName`, `singerName`, `movieName`, `musicDirector`, `releaseYear`, `genre`) VALUES (303, 'Raangu', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783586282703-91605954.mp3', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783586283746-644964500.jpg', 43, '2026-07-09 08:38:04', '2026-07-09 08:38:04', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL);
INSERT INTO `songs` (`id`, `audioName`, `audioUrl`, `imageUrl`, `categoryId`, `createdAt`, `updatedAt`, `lyrics`, `actorName`, `heroineName`, `singerName`, `movieName`, `musicDirector`, `releaseYear`, `genre`) VALUES (304, 'Thaimai', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783586285418-70431784.mp3', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783586287850-186666560.jpg', 43, '2026-07-09 08:38:08', '2026-07-09 08:38:08', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL);
INSERT INTO `songs` (`id`, `audioName`, `audioUrl`, `imageUrl`, `categoryId`, `createdAt`, `updatedAt`, `lyrics`, `actorName`, `heroineName`, `singerName`, `movieName`, `musicDirector`, `releaseYear`, `genre`) VALUES (305, 'Anbenum', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783586369030-180422898.mp3', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783586371253-300513359.jpg', 44, '2026-07-09 08:39:34', '2026-07-09 08:39:34', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL);
INSERT INTO `songs` (`id`, `audioName`, `audioUrl`, `imageUrl`, `categoryId`, `createdAt`, `updatedAt`, `lyrics`, `actorName`, `heroineName`, `singerName`, `movieName`, `musicDirector`, `releaseYear`, `genre`) VALUES (306, 'Badass', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783586375812-313775682.mp3', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783586378052-833055590.jpg', 44, '2026-07-09 08:39:38', '2026-07-09 08:39:38', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL);
INSERT INTO `songs` (`id`, `audioName`, `audioUrl`, `imageUrl`, `categoryId`, `createdAt`, `updatedAt`, `lyrics`, `actorName`, `heroineName`, `singerName`, `movieName`, `musicDirector`, `releaseYear`, `genre`) VALUES (307, 'Bloody-Sweet', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783586379592-894556090.mp3', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783586380756-233892565.jpg', 44, '2026-07-09 08:39:41', '2026-07-09 08:39:41', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL);
INSERT INTO `songs` (`id`, `audioName`, `audioUrl`, `imageUrl`, `categoryId`, `createdAt`, `updatedAt`, `lyrics`, `actorName`, `heroineName`, `singerName`, `movieName`, `musicDirector`, `releaseYear`, `genre`) VALUES (308, 'Glimpse-of-Antony-Das', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783586382195-413076963.mp3', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783586383044-686872720.jpg', 44, '2026-07-09 08:39:43', '2026-07-09 08:39:43', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL);
INSERT INTO `songs` (`id`, `audioName`, `audioUrl`, `imageUrl`, `categoryId`, `createdAt`, `updatedAt`, `lyrics`, `actorName`, `heroineName`, `singerName`, `movieName`, `musicDirector`, `releaseYear`, `genre`) VALUES (309, 'Glimpse-of-Harold-Das', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783586384507-816666733.mp3', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783586385969-361384765.jpg', 44, '2026-07-09 08:39:46', '2026-07-09 08:39:46', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL);
INSERT INTO `songs` (`id`, `audioName`, `audioUrl`, `imageUrl`, `categoryId`, `createdAt`, `updatedAt`, `lyrics`, `actorName`, `heroineName`, `singerName`, `movieName`, `musicDirector`, `releaseYear`, `genre`) VALUES (310, 'Lokiverse-2.0', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783586387438-529597883.mp3', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783586389081-618237051.jpg', 44, '2026-07-09 08:39:49', '2026-07-09 08:39:49', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL);
INSERT INTO `songs` (`id`, `audioName`, `audioUrl`, `imageUrl`, `categoryId`, `createdAt`, `updatedAt`, `lyrics`, `actorName`, `heroineName`, `singerName`, `movieName`, `musicDirector`, `releaseYear`, `genre`) VALUES (311, 'Naa-Ready', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783586390598-5592477.mp3', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783586393051-449459782.jpg', 44, '2026-07-09 08:39:53', '2026-07-09 08:39:53', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL);
INSERT INTO `songs` (`id`, `audioName`, `audioUrl`, `imageUrl`, `categoryId`, `createdAt`, `updatedAt`, `lyrics`, `actorName`, `heroineName`, `singerName`, `movieName`, `musicDirector`, `releaseYear`, `genre`) VALUES (312, 'Alai-Paayum', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783591400907-328766606.mp3', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783591404566-367541931.jpg', 45, '2026-07-09 10:03:26', '2026-07-09 10:03:26', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL);
INSERT INTO `songs` (`id`, `audioName`, `audioUrl`, `imageUrl`, `categoryId`, `createdAt`, `updatedAt`, `lyrics`, `actorName`, `heroineName`, `singerName`, `movieName`, `musicDirector`, `releaseYear`, `genre`) VALUES (313, 'Mella-Sirithal', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783591407848-750181769.mp3', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783591409445-123781861.jpg', 45, '2026-07-09 10:03:30', '2026-07-09 10:03:30', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL);
INSERT INTO `songs` (`id`, `audioName`, `audioUrl`, `imageUrl`, `categoryId`, `createdAt`, `updatedAt`, `lyrics`, `actorName`, `heroineName`, `singerName`, `movieName`, `musicDirector`, `releaseYear`, `genre`) VALUES (314, 'Poovum-Poovum', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783591410947-873631835.mp3', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783591413683-575681010.jpg', 45, '2026-07-09 10:03:34', '2026-07-09 10:03:34', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL);
INSERT INTO `songs` (`id`, `audioName`, `audioUrl`, `imageUrl`, `categoryId`, `createdAt`, `updatedAt`, `lyrics`, `actorName`, `heroineName`, `singerName`, `movieName`, `musicDirector`, `releaseYear`, `genre`) VALUES (315, 'Thappu-Thanda', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783591415226-775059884.mp3', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783591417148-806051207.jpg', 45, '2026-07-09 10:03:37', '2026-07-09 10:03:37', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL);
INSERT INTO `songs` (`id`, `audioName`, `audioUrl`, `imageUrl`, `categoryId`, `createdAt`, `updatedAt`, `lyrics`, `actorName`, `heroineName`, `singerName`, `movieName`, `musicDirector`, `releaseYear`, `genre`) VALUES (316, 'A walk in the Park', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783591453116-585557041.mp3', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783591454251-666156664.jpg', 46, '2026-07-09 10:04:17', '2026-07-09 10:04:17', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL);
INSERT INTO `songs` (`id`, `audioName`, `audioUrl`, `imageUrl`, `categoryId`, `createdAt`, `updatedAt`, `lyrics`, `actorName`, `heroineName`, `singerName`, `movieName`, `musicDirector`, `releaseYear`, `genre`) VALUES (317, 'All at once', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783591458776-531521763.mp3', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783591460942-231635583.jpg', 46, '2026-07-09 10:04:21', '2026-07-09 10:04:21', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL);
INSERT INTO `songs` (`id`, `audioName`, `audioUrl`, `imageUrl`, `categoryId`, `createdAt`, `updatedAt`, `lyrics`, `actorName`, `heroineName`, `singerName`, `movieName`, `musicDirector`, `releaseYear`, `genre`) VALUES (318, 'Bruised Ego', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783591462470-984134231.mp3', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783591463358-357015205.jpg', 46, '2026-07-09 10:04:24', '2026-07-09 10:04:24', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL);
INSERT INTO `songs` (`id`, `audioName`, `audioUrl`, `imageUrl`, `categoryId`, `createdAt`, `updatedAt`, `lyrics`, `actorName`, `heroineName`, `singerName`, `movieName`, `musicDirector`, `releaseYear`, `genre`) VALUES (319, 'Chosen One', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783591464814-341404673.mp3', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783591465661-642363388.jpg', 46, '2026-07-09 10:04:26', '2026-07-09 10:04:26', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL);
INSERT INTO `songs` (`id`, `audioName`, `audioUrl`, `imageUrl`, `categoryId`, `createdAt`, `updatedAt`, `lyrics`, `actorName`, `heroineName`, `singerName`, `movieName`, `musicDirector`, `releaseYear`, `genre`) VALUES (320, 'Dancing with Death', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783591467144-820948020.mp3', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783591467932-201912316.jpg', 46, '2026-07-09 10:04:28', '2026-07-09 10:04:28', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL);
INSERT INTO `songs` (`id`, `audioName`, `audioUrl`, `imageUrl`, `categoryId`, `createdAt`, `updatedAt`, `lyrics`, `actorName`, `heroineName`, `singerName`, `movieName`, `musicDirector`, `releaseYear`, `genre`) VALUES (321, 'Friends for life', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783591469437-374218791.mp3', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783591471071-469977865.jpg', 52, '2026-07-09 10:04:31', '2026-07-13 09:02:21', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL);
INSERT INTO `songs` (`id`, `audioName`, `audioUrl`, `imageUrl`, `categoryId`, `createdAt`, `updatedAt`, `lyrics`, `actorName`, `heroineName`, `singerName`, `movieName`, `musicDirector`, `releaseYear`, `genre`) VALUES (322, 'Hide - Seek', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783591472543-187867176.mp3', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783591473616-115355889.jpg', 46, '2026-07-09 10:04:34', '2026-07-09 10:04:34', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL);
INSERT INTO `songs` (`id`, `audioName`, `audioUrl`, `imageUrl`, `categoryId`, `createdAt`, `updatedAt`, `lyrics`, `actorName`, `heroineName`, `singerName`, `movieName`, `musicDirector`, `releaseYear`, `genre`) VALUES (323, 'Impending Doom with Voice', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783591475095-966553790.mp3', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783591475779-412786307.jpg', 46, '2026-07-09 10:04:36', '2026-07-09 10:04:36', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL);
INSERT INTO `songs` (`id`, `audioName`, `audioUrl`, `imageUrl`, `categoryId`, `createdAt`, `updatedAt`, `lyrics`, `actorName`, `heroineName`, `singerName`, `movieName`, `musicDirector`, `releaseYear`, `genre`) VALUES (324, 'Impending Doom', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783591477218-121003568.mp3', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783591477653-316509384.jpg', 46, '2026-07-09 10:04:38', '2026-07-09 10:04:38', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL);
INSERT INTO `songs` (`id`, `audioName`, `audioUrl`, `imageUrl`, `categoryId`, `createdAt`, `updatedAt`, `lyrics`, `actorName`, `heroineName`, `singerName`, `movieName`, `musicDirector`, `releaseYear`, `genre`) VALUES (325, 'Inner Peace', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783591479156-445810585.mp3', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783591480306-188841352.jpg', 46, '2026-07-09 10:04:41', '2026-07-09 10:04:41', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL);
INSERT INTO `songs` (`id`, `audioName`, `audioUrl`, `imageUrl`, `categoryId`, `createdAt`, `updatedAt`, `lyrics`, `actorName`, `heroineName`, `singerName`, `movieName`, `musicDirector`, `releaseYear`, `genre`) VALUES (326, 'Stranger in a new town', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783591482004-546577667.mp3', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783591482435-259975788.jpg', 46, '2026-07-09 10:04:43', '2026-07-09 10:04:43', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL);
INSERT INTO `songs` (`id`, `audioName`, `audioUrl`, `imageUrl`, `categoryId`, `createdAt`, `updatedAt`, `lyrics`, `actorName`, `heroineName`, `singerName`, `movieName`, `musicDirector`, `releaseYear`, `genre`) VALUES (327, 'Tusker Lords', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783591484199-482387030.mp3', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783591484948-432535331.jpg', 46, '2026-07-09 10:04:45', '2026-07-09 10:04:45', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL);
INSERT INTO `songs` (`id`, `audioName`, `audioUrl`, `imageUrl`, `categoryId`, `createdAt`, `updatedAt`, `lyrics`, `actorName`, `heroineName`, `singerName`, `movieName`, `musicDirector`, `releaseYear`, `genre`) VALUES (328, 'Adadaa Adadaa Ennai', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783591525690-872663734.mp3', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783591528865-519155034.jpg', 47, '2026-07-09 10:05:32', '2026-07-09 10:05:32', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL);
INSERT INTO `songs` (`id`, `audioName`, `audioUrl`, `imageUrl`, `categoryId`, `createdAt`, `updatedAt`, `lyrics`, `actorName`, `heroineName`, `singerName`, `movieName`, `musicDirector`, `releaseYear`, `genre`) VALUES (329, 'Line Kidaichuduche', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783591533481-285660872.mp3', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783591535852-532693418.jpg', 47, '2026-07-09 10:05:36', '2026-07-09 10:05:36', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL);
INSERT INTO `songs` (`id`, `audioName`, `audioUrl`, `imageUrl`, `categoryId`, `createdAt`, `updatedAt`, `lyrics`, `actorName`, `heroineName`, `singerName`, `movieName`, `musicDirector`, `releaseYear`, `genre`) VALUES (330, 'Ponnu Thotha', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783591537472-78735689.mp3', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783591539943-267228108.jpg', 47, '2026-07-09 10:05:40', '2026-07-09 10:05:40', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL);
INSERT INTO `songs` (`id`, `audioName`, `audioUrl`, `imageUrl`, `categoryId`, `createdAt`, `updatedAt`, `lyrics`, `actorName`, `heroineName`, `singerName`, `movieName`, `musicDirector`, `releaseYear`, `genre`) VALUES (331, 'Toppu Yegiri Pogum', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783591541643-276713978.mp3', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783591543241-948247187.jpg', 47, '2026-07-09 10:05:44', '2026-07-09 10:05:44', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL);
INSERT INTO `songs` (`id`, `audioName`, `audioUrl`, `imageUrl`, `categoryId`, `createdAt`, `updatedAt`, `lyrics`, `actorName`, `heroineName`, `singerName`, `movieName`, `musicDirector`, `releaseYear`, `genre`) VALUES (332, 'Unnai Naan Paarthen', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783591544935-667930141.mp3', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783591548057-467826746.jpg', 52, '2026-07-09 10:05:48', '2026-07-13 09:02:21', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL);
INSERT INTO `songs` (`id`, `audioName`, `audioUrl`, `imageUrl`, `categoryId`, `createdAt`, `updatedAt`, `lyrics`, `actorName`, `heroineName`, `singerName`, `movieName`, `musicDirector`, `releaseYear`, `genre`) VALUES (333, 'Amma', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783591585968-593958081.mp3', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783591587352-636260073.jpg', 48, '2026-07-09 10:06:29', '2026-07-09 10:06:29', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL);
INSERT INTO `songs` (`id`, `audioName`, `audioUrl`, `imageUrl`, `categoryId`, `createdAt`, `updatedAt`, `lyrics`, `actorName`, `heroineName`, `singerName`, `movieName`, `musicDirector`, `releaseYear`, `genre`) VALUES (334, 'Dhoni Ennum Gnayani Sonna', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783591590965-269397079.mp3', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783591592354-51103463.jpg', 48, '2026-07-09 10:06:33', '2026-07-09 10:06:33', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL);
INSERT INTO `songs` (`id`, `audioName`, `audioUrl`, `imageUrl`, `categoryId`, `createdAt`, `updatedAt`, `lyrics`, `actorName`, `heroineName`, `singerName`, `movieName`, `musicDirector`, `releaseYear`, `genre`) VALUES (335, 'Kaatrin Viral', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783591593876-240349347.mp3', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783591595247-782662269.jpg', 48, '2026-07-09 10:06:36', '2026-07-09 10:06:36', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL);
INSERT INTO `songs` (`id`, `audioName`, `audioUrl`, `imageUrl`, `categoryId`, `createdAt`, `updatedAt`, `lyrics`, `actorName`, `heroineName`, `singerName`, `movieName`, `musicDirector`, `releaseYear`, `genre`) VALUES (336, 'Semmannu Thaane', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783591596994-791551262.mp3', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783591599541-114358917.jpg', 48, '2026-07-09 10:06:40', '2026-07-09 10:06:40', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL);
INSERT INTO `songs` (`id`, `audioName`, `audioUrl`, `imageUrl`, `categoryId`, `createdAt`, `updatedAt`, `lyrics`, `actorName`, `heroineName`, `singerName`, `movieName`, `musicDirector`, `releaseYear`, `genre`) VALUES (337, 'Thurigaiye Thurigaiye', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783591601258-171092747.mp3', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783591603688-560892668.jpg', 48, '2026-07-09 10:06:44', '2026-07-09 10:06:44', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL);
INSERT INTO `songs` (`id`, `audioName`, `audioUrl`, `imageUrl`, `categoryId`, `createdAt`, `updatedAt`, `lyrics`, `actorName`, `heroineName`, `singerName`, `movieName`, `musicDirector`, `releaseYear`, `genre`) VALUES (338, 'Adadada-Arrambame', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783591679358-796708284.mp3', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783591681154-585173175.jpg', 49, '2026-07-09 10:08:03', '2026-07-09 10:08:03', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL);
INSERT INTO `songs` (`id`, `audioName`, `audioUrl`, `imageUrl`, `categoryId`, `createdAt`, `updatedAt`, `lyrics`, `actorName`, `heroineName`, `singerName`, `movieName`, `musicDirector`, `releaseYear`, `genre`) VALUES (339, 'En-Fuse-Pochu', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783591684489-249283359.mp3', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783591687161-897270121.jpg', 49, '2026-07-09 10:08:08', '2026-07-09 10:08:08', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL);
INSERT INTO `songs` (`id`, `audioName`, `audioUrl`, `imageUrl`, `categoryId`, `createdAt`, `updatedAt`, `lyrics`, `actorName`, `heroineName`, `singerName`, `movieName`, `musicDirector`, `releaseYear`, `genre`) VALUES (340, 'Hare-Rama', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783591688842-173816199.mp3', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783591691648-679402990.jpg', 49, '2026-07-09 10:08:12', '2026-07-09 10:08:12', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL);
INSERT INTO `songs` (`id`, `audioName`, `audioUrl`, `imageUrl`, `categoryId`, `createdAt`, `updatedAt`, `lyrics`, `actorName`, `heroineName`, `singerName`, `movieName`, `musicDirector`, `releaseYear`, `genre`) VALUES (341, 'Melala-Vedikudhu', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783591693149-128697138.mp3', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783591695842-518318181.jpg', 49, '2026-07-09 10:08:16', '2026-07-09 10:08:16', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL);
INSERT INTO `songs` (`id`, `audioName`, `audioUrl`, `imageUrl`, `categoryId`, `createdAt`, `updatedAt`, `lyrics`, `actorName`, `heroineName`, `singerName`, `movieName`, `musicDirector`, `releaseYear`, `genre`) VALUES (342, 'Stylish-Thamizhachi', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783591697326-105294674.mp3', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783591698643-225166399.jpg', 49, '2026-07-09 10:08:19', '2026-07-09 10:08:19', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL);
INSERT INTO `songs` (`id`, `audioName`, `audioUrl`, `imageUrl`, `categoryId`, `createdAt`, `updatedAt`, `lyrics`, `actorName`, `heroineName`, `singerName`, `movieName`, `musicDirector`, `releaseYear`, `genre`) VALUES (343, 'Adi-Kavakara-Kiliye', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783591737092-970157060.mp3', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783591737389-865582422.jpg', 50, '2026-07-09 10:08:59', '2026-07-10 15:47:13', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL);
INSERT INTO `songs` (`id`, `audioName`, `audioUrl`, `imageUrl`, `categoryId`, `createdAt`, `updatedAt`, `lyrics`, `actorName`, `heroineName`, `singerName`, `movieName`, `musicDirector`, `releaseYear`, `genre`) VALUES (344, 'Avanapathi', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783591740630-399110468.mp3', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783591743147-518914729.jpg', 52, '2026-07-09 10:09:04', '2026-07-13 09:02:21', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL);
INSERT INTO `songs` (`id`, `audioName`, `audioUrl`, `imageUrl`, `categoryId`, `createdAt`, `updatedAt`, `lyrics`, `actorName`, `heroineName`, `singerName`, `movieName`, `musicDirector`, `releaseYear`, `genre`) VALUES (345, 'Dia-Dia-Dole', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783591744800-994179262.mp3', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783591747498-756855218.jpg', 50, '2026-07-09 10:09:08', '2026-07-10 15:47:13', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL);
INSERT INTO `songs` (`id`, `audioName`, `audioUrl`, `imageUrl`, `categoryId`, `createdAt`, `updatedAt`, `lyrics`, `actorName`, `heroineName`, `singerName`, `movieName`, `musicDirector`, `releaseYear`, `genre`) VALUES (346, 'Mudhal-Murai', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783591749046-451604760.mp3', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783591751223-617635509.jpg', 50, '2026-07-09 10:09:11', '2026-07-10 15:47:13', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL);
INSERT INTO `songs` (`id`, `audioName`, `audioUrl`, `imageUrl`, `categoryId`, `createdAt`, `updatedAt`, `lyrics`, `actorName`, `heroineName`, `singerName`, `movieName`, `musicDirector`, `releaseYear`, `genre`) VALUES (347, 'Oru-Malayoram', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783591752769-603798206.mp3', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783591755694-978063106.jpg', 50, '2026-07-09 10:09:16', '2026-07-10 15:47:13', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL);
INSERT INTO `songs` (`id`, `audioName`, `audioUrl`, `imageUrl`, `categoryId`, `createdAt`, `updatedAt`, `lyrics`, `actorName`, `heroineName`, `singerName`, `movieName`, `musicDirector`, `releaseYear`, `genre`) VALUES (348, 'Rasathi-A-Different-Start', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783591757217-898792330.mp3', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783591758640-687227452.jpg', 50, '2026-07-09 10:09:19', '2026-07-10 15:47:13', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL);
INSERT INTO `songs` (`id`, `audioName`, `audioUrl`, `imageUrl`, `categoryId`, `createdAt`, `updatedAt`, `lyrics`, `actorName`, `heroineName`, `singerName`, `movieName`, `musicDirector`, `releaseYear`, `genre`) VALUES (349, 'Rasathi-Pola', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783591760211-449691085.mp3', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783591761545-261679842.jpg', 50, '2026-07-09 10:09:22', '2026-07-10 15:47:13', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL);
INSERT INTO `songs` (`id`, `audioName`, `audioUrl`, `imageUrl`, `categoryId`, `createdAt`, `updatedAt`, `lyrics`, `actorName`, `heroineName`, `singerName`, `movieName`, `musicDirector`, `releaseYear`, `genre`) VALUES (350, 'A walk in the Park', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783591843643-515451633.mp3', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783591844473-281946961.jpg', 44, '2026-07-09 10:10:48', '2026-07-09 10:10:48', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL);
INSERT INTO `songs` (`id`, `audioName`, `audioUrl`, `imageUrl`, `categoryId`, `createdAt`, `updatedAt`, `lyrics`, `actorName`, `heroineName`, `singerName`, `movieName`, `musicDirector`, `releaseYear`, `genre`) VALUES (351, 'Adadaa Adadaa Ennai', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783591849633-331624820.mp3', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783591853263-887415528.jpg', 44, '2026-07-09 10:10:54', '2026-07-09 10:10:54', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL);
INSERT INTO `songs` (`id`, `audioName`, `audioUrl`, `imageUrl`, `categoryId`, `createdAt`, `updatedAt`, `lyrics`, `actorName`, `heroineName`, `singerName`, `movieName`, `musicDirector`, `releaseYear`, `genre`) VALUES (352, 'Adadada-Arrambame', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783591854878-536773472.mp3', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783591856734-819575993.jpg', 44, '2026-07-09 10:10:57', '2026-07-09 10:10:57', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL);
INSERT INTO `songs` (`id`, `audioName`, `audioUrl`, `imageUrl`, `categoryId`, `createdAt`, `updatedAt`, `lyrics`, `actorName`, `heroineName`, `singerName`, `movieName`, `musicDirector`, `releaseYear`, `genre`) VALUES (353, 'Adi-Kavakara-Kiliye', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783591858480-695237149.mp3', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783591858742-14762806.jpg', 44, '2026-07-09 10:10:59', '2026-07-09 10:10:59', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL);
INSERT INTO `songs` (`id`, `audioName`, `audioUrl`, `imageUrl`, `categoryId`, `createdAt`, `updatedAt`, `lyrics`, `actorName`, `heroineName`, `singerName`, `movieName`, `musicDirector`, `releaseYear`, `genre`) VALUES (354, 'Alai-Paayum', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783591860976-349321117.mp3', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783591862943-301589381.jpg', 44, '2026-07-09 10:11:03', '2026-07-09 10:11:03', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL);
INSERT INTO `songs` (`id`, `audioName`, `audioUrl`, `imageUrl`, `categoryId`, `createdAt`, `updatedAt`, `lyrics`, `actorName`, `heroineName`, `singerName`, `movieName`, `musicDirector`, `releaseYear`, `genre`) VALUES (355, 'All at once', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783591864822-506054233.mp3', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783591866947-445267646.jpg', 44, '2026-07-09 10:11:07', '2026-07-09 10:11:07', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL);
INSERT INTO `songs` (`id`, `audioName`, `audioUrl`, `imageUrl`, `categoryId`, `createdAt`, `updatedAt`, `lyrics`, `actorName`, `heroineName`, `singerName`, `movieName`, `musicDirector`, `releaseYear`, `genre`) VALUES (356, 'Amma', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783591868564-977122669.mp3', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783591870243-62455835.jpg', 52, '2026-07-09 10:11:11', '2026-07-13 09:02:21', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL);
INSERT INTO `songs` (`id`, `audioName`, `audioUrl`, `imageUrl`, `categoryId`, `createdAt`, `updatedAt`, `lyrics`, `actorName`, `heroineName`, `singerName`, `movieName`, `musicDirector`, `releaseYear`, `genre`) VALUES (357, 'Avanapathi', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783591871921-159434064.mp3', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783591874554-136709574.jpg', 44, '2026-07-09 10:11:15', '2026-07-09 10:11:15', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL);
INSERT INTO `songs` (`id`, `audioName`, `audioUrl`, `imageUrl`, `categoryId`, `createdAt`, `updatedAt`, `lyrics`, `actorName`, `heroineName`, `singerName`, `movieName`, `musicDirector`, `releaseYear`, `genre`) VALUES (358, 'Bruised Ego', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783591876137-335986538.mp3', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783591876409-889415811.jpg', 44, '2026-07-09 10:11:17', '2026-07-09 10:11:17', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL);
INSERT INTO `songs` (`id`, `audioName`, `audioUrl`, `imageUrl`, `categoryId`, `createdAt`, `updatedAt`, `lyrics`, `actorName`, `heroineName`, `singerName`, `movieName`, `musicDirector`, `releaseYear`, `genre`) VALUES (359, 'Chosen One', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783591877984-77422935.mp3', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783591878212-156915050.jpg', 44, '2026-07-09 10:11:19', '2026-07-09 10:11:19', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL);
INSERT INTO `songs` (`id`, `audioName`, `audioUrl`, `imageUrl`, `categoryId`, `createdAt`, `updatedAt`, `lyrics`, `actorName`, `heroineName`, `singerName`, `movieName`, `musicDirector`, `releaseYear`, `genre`) VALUES (360, 'Dancing with Death', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783591879889-405266089.mp3', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783591880955-242341094.jpg', 44, '2026-07-09 10:11:21', '2026-07-09 10:11:21', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL);
INSERT INTO `songs` (`id`, `audioName`, `audioUrl`, `imageUrl`, `categoryId`, `createdAt`, `updatedAt`, `lyrics`, `actorName`, `heroineName`, `singerName`, `movieName`, `musicDirector`, `releaseYear`, `genre`) VALUES (361, 'Dhoni Ennum Gnayani Sonna', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783591882844-32246509.mp3', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783591885257-538168281.jpg', 44, '2026-07-09 10:11:26', '2026-07-09 10:11:26', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL);
INSERT INTO `songs` (`id`, `audioName`, `audioUrl`, `imageUrl`, `categoryId`, `createdAt`, `updatedAt`, `lyrics`, `actorName`, `heroineName`, `singerName`, `movieName`, `musicDirector`, `releaseYear`, `genre`) VALUES (362, 'Dia-Dia-Dole', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783591886873-768518361.mp3', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783591888745-794344249.jpg', 44, '2026-07-09 10:11:29', '2026-07-09 10:11:29', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL);
INSERT INTO `songs` (`id`, `audioName`, `audioUrl`, `imageUrl`, `categoryId`, `createdAt`, `updatedAt`, `lyrics`, `actorName`, `heroineName`, `singerName`, `movieName`, `musicDirector`, `releaseYear`, `genre`) VALUES (363, 'En-Fuse-Pochu', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783591890207-477510746.mp3', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783591892244-362231246.jpg', 44, '2026-07-09 10:11:32', '2026-07-09 10:11:32', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL);
INSERT INTO `songs` (`id`, `audioName`, `audioUrl`, `imageUrl`, `categoryId`, `createdAt`, `updatedAt`, `lyrics`, `actorName`, `heroineName`, `singerName`, `movieName`, `musicDirector`, `releaseYear`, `genre`) VALUES (364, 'Friends for life', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783591893677-258766817.mp3', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783591894918-617852152.jpg', 44, '2026-07-09 10:11:35', '2026-07-09 10:11:35', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL);
INSERT INTO `songs` (`id`, `audioName`, `audioUrl`, `imageUrl`, `categoryId`, `createdAt`, `updatedAt`, `lyrics`, `actorName`, `heroineName`, `singerName`, `movieName`, `musicDirector`, `releaseYear`, `genre`) VALUES (365, 'Hare-Rama', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783591896351-541241925.mp3', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783591899343-221647641.jpg', 44, '2026-07-09 10:11:40', '2026-07-09 10:11:40', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL);
INSERT INTO `songs` (`id`, `audioName`, `audioUrl`, `imageUrl`, `categoryId`, `createdAt`, `updatedAt`, `lyrics`, `actorName`, `heroineName`, `singerName`, `movieName`, `musicDirector`, `releaseYear`, `genre`) VALUES (366, 'Hide - Seek', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783591900811-75502828.mp3', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783591901792-877770519.jpg', 52, '2026-07-09 10:11:42', '2026-07-13 09:02:21', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL);
INSERT INTO `songs` (`id`, `audioName`, `audioUrl`, `imageUrl`, `categoryId`, `createdAt`, `updatedAt`, `lyrics`, `actorName`, `heroineName`, `singerName`, `movieName`, `musicDirector`, `releaseYear`, `genre`) VALUES (367, 'Impending Doom with Voice', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783591903253-114718668.mp3', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783591903796-427895375.jpg', 44, '2026-07-09 10:11:44', '2026-07-09 10:11:44', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL);
INSERT INTO `songs` (`id`, `audioName`, `audioUrl`, `imageUrl`, `categoryId`, `createdAt`, `updatedAt`, `lyrics`, `actorName`, `heroineName`, `singerName`, `movieName`, `musicDirector`, `releaseYear`, `genre`) VALUES (368, 'Impending Doom', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783591905276-856423935.mp3', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783591905806-939862522.jpg', 44, '2026-07-09 10:11:46', '2026-07-09 10:11:46', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL);
INSERT INTO `songs` (`id`, `audioName`, `audioUrl`, `imageUrl`, `categoryId`, `createdAt`, `updatedAt`, `lyrics`, `actorName`, `heroineName`, `singerName`, `movieName`, `musicDirector`, `releaseYear`, `genre`) VALUES (369, 'Inner Peace', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783591907292-936051102.mp3', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783591908352-661950196.jpg', 44, '2026-07-09 10:11:49', '2026-07-09 10:11:49', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL);
INSERT INTO `songs` (`id`, `audioName`, `audioUrl`, `imageUrl`, `categoryId`, `createdAt`, `updatedAt`, `lyrics`, `actorName`, `heroineName`, `singerName`, `movieName`, `musicDirector`, `releaseYear`, `genre`) VALUES (370, 'Kaatrin Viral', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783591909815-160246901.mp3', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783591911903-227408853.jpg', 44, '2026-07-09 10:11:52', '2026-07-09 10:11:52', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL);
INSERT INTO `songs` (`id`, `audioName`, `audioUrl`, `imageUrl`, `categoryId`, `createdAt`, `updatedAt`, `lyrics`, `actorName`, `heroineName`, `singerName`, `movieName`, `musicDirector`, `releaseYear`, `genre`) VALUES (371, 'Line Kidaichuduche', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783591913386-131785416.mp3', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783591916250-651516168.jpg', 44, '2026-07-09 10:11:56', '2026-07-09 10:11:56', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL);
INSERT INTO `songs` (`id`, `audioName`, `audioUrl`, `imageUrl`, `categoryId`, `createdAt`, `updatedAt`, `lyrics`, `actorName`, `heroineName`, `singerName`, `movieName`, `musicDirector`, `releaseYear`, `genre`) VALUES (372, 'Melala-Vedikudhu', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783591917747-143348531.mp3', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783591920442-208686880.jpg', 44, '2026-07-09 10:12:01', '2026-07-09 10:12:01', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL);
INSERT INTO `songs` (`id`, `audioName`, `audioUrl`, `imageUrl`, `categoryId`, `createdAt`, `updatedAt`, `lyrics`, `actorName`, `heroineName`, `singerName`, `movieName`, `musicDirector`, `releaseYear`, `genre`) VALUES (373, 'Mella-Sirithal', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783591921954-406946477.mp3', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783591924065-70516266.jpg', 44, '2026-07-09 10:12:04', '2026-07-09 10:12:04', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL);
INSERT INTO `songs` (`id`, `audioName`, `audioUrl`, `imageUrl`, `categoryId`, `createdAt`, `updatedAt`, `lyrics`, `actorName`, `heroineName`, `singerName`, `movieName`, `musicDirector`, `releaseYear`, `genre`) VALUES (374, 'Mudhal-Murai', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783591925601-613444794.mp3', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783591927459-372171737.jpg', 44, '2026-07-09 10:12:08', '2026-07-09 10:12:08', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL);
INSERT INTO `songs` (`id`, `audioName`, `audioUrl`, `imageUrl`, `categoryId`, `createdAt`, `updatedAt`, `lyrics`, `actorName`, `heroineName`, `singerName`, `movieName`, `musicDirector`, `releaseYear`, `genre`) VALUES (375, 'Oru-Malayoram', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783591928925-131069885.mp3', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783591931822-971544090.jpg', 44, '2026-07-09 10:12:12', '2026-07-09 10:12:12', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL);
INSERT INTO `songs` (`id`, `audioName`, `audioUrl`, `imageUrl`, `categoryId`, `createdAt`, `updatedAt`, `lyrics`, `actorName`, `heroineName`, `singerName`, `movieName`, `musicDirector`, `releaseYear`, `genre`) VALUES (376, 'Ponnu Thotha', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783591933288-452456912.mp3', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783591934560-82299545.jpg', 52, '2026-07-09 10:12:15', '2026-07-13 09:02:21', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL);
INSERT INTO `songs` (`id`, `audioName`, `audioUrl`, `imageUrl`, `categoryId`, `createdAt`, `updatedAt`, `lyrics`, `actorName`, `heroineName`, `singerName`, `movieName`, `musicDirector`, `releaseYear`, `genre`) VALUES (377, 'Poovum-Poovum', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783591936153-619050499.mp3', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783591937742-737570669.jpg', 44, '2026-07-09 10:12:18', '2026-07-09 10:12:18', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL);
INSERT INTO `songs` (`id`, `audioName`, `audioUrl`, `imageUrl`, `categoryId`, `createdAt`, `updatedAt`, `lyrics`, `actorName`, `heroineName`, `singerName`, `movieName`, `musicDirector`, `releaseYear`, `genre`) VALUES (378, 'Rasathi-A-Different-Start', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783591939513-753831134.mp3', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783591939776-336148282.jpg', 44, '2026-07-09 10:12:20', '2026-07-09 10:12:20', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL);
INSERT INTO `songs` (`id`, `audioName`, `audioUrl`, `imageUrl`, `categoryId`, `createdAt`, `updatedAt`, `lyrics`, `actorName`, `heroineName`, `singerName`, `movieName`, `musicDirector`, `releaseYear`, `genre`) VALUES (379, 'Rasathi-Pola', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783591941402-331709237.mp3', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783591944013-544528668.jpg', 44, '2026-07-09 10:12:24', '2026-07-09 10:12:24', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL);
INSERT INTO `songs` (`id`, `audioName`, `audioUrl`, `imageUrl`, `categoryId`, `createdAt`, `updatedAt`, `lyrics`, `actorName`, `heroineName`, `singerName`, `movieName`, `musicDirector`, `releaseYear`, `genre`) VALUES (380, 'Semmannu Thaane', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783591945508-812462338.mp3', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783591947652-632034647.jpg', 44, '2026-07-09 10:12:28', '2026-07-09 10:12:28', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL);
INSERT INTO `songs` (`id`, `audioName`, `audioUrl`, `imageUrl`, `categoryId`, `createdAt`, `updatedAt`, `lyrics`, `actorName`, `heroineName`, `singerName`, `movieName`, `musicDirector`, `releaseYear`, `genre`) VALUES (381, 'Stranger in a new town', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783591949122-974937510.mp3', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783591949649-447865149.jpg', 44, '2026-07-09 10:12:30', '2026-07-09 10:12:30', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL);
INSERT INTO `songs` (`id`, `audioName`, `audioUrl`, `imageUrl`, `categoryId`, `createdAt`, `updatedAt`, `lyrics`, `actorName`, `heroineName`, `singerName`, `movieName`, `musicDirector`, `releaseYear`, `genre`) VALUES (382, 'Stylish-Thamizhachi', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783591951156-66928935.mp3', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783591953842-463263879.jpg', 44, '2026-07-09 10:12:34', '2026-07-09 10:12:34', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL);
INSERT INTO `songs` (`id`, `audioName`, `audioUrl`, `imageUrl`, `categoryId`, `createdAt`, `updatedAt`, `lyrics`, `actorName`, `heroineName`, `singerName`, `movieName`, `musicDirector`, `releaseYear`, `genre`) VALUES (383, 'Thappu-Thanda', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783591955318-119346556.mp3', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783591957744-63904818.jpg', 44, '2026-07-09 10:12:38', '2026-07-09 10:12:38', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL);
INSERT INTO `songs` (`id`, `audioName`, `audioUrl`, `imageUrl`, `categoryId`, `createdAt`, `updatedAt`, `lyrics`, `actorName`, `heroineName`, `singerName`, `movieName`, `musicDirector`, `releaseYear`, `genre`) VALUES (384, 'Thurigaiye Thurigaiye', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783591959234-474630769.mp3', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783591961364-486846338.jpg', 44, '2026-07-09 10:12:42', '2026-07-09 10:12:42', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL);
INSERT INTO `songs` (`id`, `audioName`, `audioUrl`, `imageUrl`, `categoryId`, `createdAt`, `updatedAt`, `lyrics`, `actorName`, `heroineName`, `singerName`, `movieName`, `musicDirector`, `releaseYear`, `genre`) VALUES (385, 'Toppu Yegiri Pogum', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783591962856-528995813.mp3', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783591964552-193048452.jpg', 44, '2026-07-09 10:12:45', '2026-07-09 10:12:45', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL);
INSERT INTO `songs` (`id`, `audioName`, `audioUrl`, `imageUrl`, `categoryId`, `createdAt`, `updatedAt`, `lyrics`, `actorName`, `heroineName`, `singerName`, `movieName`, `musicDirector`, `releaseYear`, `genre`) VALUES (386, 'Tusker Lords', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783591966002-313607442.mp3', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783591966574-185495055.jpg', 52, '2026-07-09 10:12:47', '2026-07-13 09:02:21', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL);
INSERT INTO `songs` (`id`, `audioName`, `audioUrl`, `imageUrl`, `categoryId`, `createdAt`, `updatedAt`, `lyrics`, `actorName`, `heroineName`, `singerName`, `movieName`, `musicDirector`, `releaseYear`, `genre`) VALUES (387, 'Unnai Naan Paarthen', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783591968464-514417766.mp3', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783591971346-966633363.jpg', 52, '2026-07-09 10:12:52', '2026-07-13 09:02:21', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL);
INSERT INTO `songs` (`id`, `audioName`, `audioUrl`, `imageUrl`, `categoryId`, `createdAt`, `updatedAt`, `lyrics`, `actorName`, `heroineName`, `singerName`, `movieName`, `musicDirector`, `releaseYear`, `genre`) VALUES (388, 'Kanne Kalangadha', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783688604029-732309463.mp3', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783688605097-63834957.jpg', 52, '2026-07-10 13:03:25', '2026-07-13 09:02:21', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL);
INSERT INTO `songs` (`id`, `audioName`, `audioUrl`, `imageUrl`, `categoryId`, `createdAt`, `updatedAt`, `lyrics`, `actorName`, `heroineName`, `singerName`, `movieName`, `musicDirector`, `releaseYear`, `genre`) VALUES (389, 'Mannichiru', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783688606872-732532747.mp3', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783688616256-176271978.jpg', 52, '2026-07-10 13:03:38', '2026-07-13 09:02:21', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL);
INSERT INTO `songs` (`id`, `audioName`, `audioUrl`, `imageUrl`, `categoryId`, `createdAt`, `updatedAt`, `lyrics`, `actorName`, `heroineName`, `singerName`, `movieName`, `musicDirector`, `releaseYear`, `genre`) VALUES (390, 'Minnu Vattaam Poochi', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783688619488-97697563.mp3', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783688621409-499210751.jpg', 52, '2026-07-10 13:03:42', '2026-07-13 09:02:21', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL);
INSERT INTO `songs` (`id`, `audioName`, `audioUrl`, `imageUrl`, `categoryId`, `createdAt`, `updatedAt`, `lyrics`, `actorName`, `heroineName`, `singerName`, `movieName`, `musicDirector`, `releaseYear`, `genre`) VALUES (391, 'Neelothi', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783688623031-545446864.mp3', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783688633307-881971727.jpg', 52, '2026-07-10 13:03:54', '2026-07-13 09:02:21', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL);
INSERT INTO `songs` (`id`, `audioName`, `audioUrl`, `imageUrl`, `categoryId`, `createdAt`, `updatedAt`, `lyrics`, `actorName`, `heroineName`, `singerName`, `movieName`, `musicDirector`, `releaseYear`, `genre`) VALUES (392, 'Kanne Kalangadha', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783697516114-670061985.mp3', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783697518502-363693116.jpg', 55, '2026-07-10 15:31:59', '2026-07-13 15:20:42', NULL, 'Ajith Kumar', 'Anushka Shetty', NULL, 'Asuran', 'Anirudh Ravichander', '2026', 'Classical');
INSERT INTO `songs` (`id`, `audioName`, `audioUrl`, `imageUrl`, `categoryId`, `createdAt`, `updatedAt`, `lyrics`, `actorName`, `heroineName`, `singerName`, `movieName`, `musicDirector`, `releaseYear`, `genre`) VALUES (393, 'Mannichiru', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783697521039-905203470.mp3', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783697523802-938150560.jpg', 55, '2026-07-10 15:32:04', '2026-07-13 15:20:42', NULL, 'Ajith Kumar', 'Anushka Shetty', NULL, 'Asuran', 'Anirudh Ravichander', '2026', 'Classical');
INSERT INTO `songs` (`id`, `audioName`, `audioUrl`, `imageUrl`, `categoryId`, `createdAt`, `updatedAt`, `lyrics`, `actorName`, `heroineName`, `singerName`, `movieName`, `musicDirector`, `releaseYear`, `genre`) VALUES (394, 'Minnu Vattaam Poochi', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783697525213-936423179.mp3', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783697527004-158253576.jpg', 55, '2026-07-10 15:32:07', '2026-07-13 15:20:42', NULL, 'Ajith Kumar', 'Anushka Shetty', NULL, 'Asuran', 'Anirudh Ravichander', '2026', 'Classical');
INSERT INTO `songs` (`id`, `audioName`, `audioUrl`, `imageUrl`, `categoryId`, `createdAt`, `updatedAt`, `lyrics`, `actorName`, `heroineName`, `singerName`, `movieName`, `musicDirector`, `releaseYear`, `genre`) VALUES (395, 'Neelothi', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783697528535-180542697.mp3', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783697531154-119365227.jpg', 55, '2026-07-10 15:32:11', '2026-07-13 15:20:42', NULL, 'Ajith Kumar', 'Anushka Shetty', NULL, 'Asuran', 'Anirudh Ravichander', '2026', 'Classical');
INSERT INTO `songs` (`id`, `audioName`, `audioUrl`, `imageUrl`, `categoryId`, `createdAt`, `updatedAt`, `lyrics`, `actorName`, `heroineName`, `singerName`, `movieName`, `musicDirector`, `releaseYear`, `genre`) VALUES (396, 'Aalaporan-Thamizhan', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783933764782-552694779.mp3', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783933766604-857247670.jpg', 55, '2026-07-13 09:09:28', '2026-07-13 15:20:42', NULL, 'Vijay', 'Samantha', 'Anirudh Ravichander', NULL, 'Anirudh Ravichander', '2020', 'Romantic');
INSERT INTO `songs` (`id`, `audioName`, `audioUrl`, `imageUrl`, `categoryId`, `createdAt`, `updatedAt`, `lyrics`, `actorName`, `heroineName`, `singerName`, `movieName`, `musicDirector`, `releaseYear`, `genre`) VALUES (397, 'Maacho-Ennacho', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783933769705-791566564.mp3', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783933772499-857004141.jpg', 55, '2026-07-13 09:09:33', '2026-07-13 15:20:42', NULL, 'Vijay', 'Samantha', 'Anirudh Ravichander', NULL, 'Anirudh Ravichander', '2020', 'Romantic');
INSERT INTO `songs` (`id`, `audioName`, `audioUrl`, `imageUrl`, `categoryId`, `createdAt`, `updatedAt`, `lyrics`, `actorName`, `heroineName`, `singerName`, `movieName`, `musicDirector`, `releaseYear`, `genre`) VALUES (398, 'Mersal-Arasan', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783933774448-410943684.mp3', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783933777499-303923964.jpg', 55, '2026-07-13 09:09:38', '2026-07-15 08:05:50', 'Dum dum dum dududum\nDum dum dum ..dum dum\nDum dum dum dududum\nDum dum dum ..dum dum\n\nChild : Adichu kaali pannum\nDhillu dhillu\nHoi\nPudichu kooda nippom\nSollu sollu\n\nMale Part\nHei\nChild : Ishthuu keela udum\nAllu sillu\nHey allu sillu setharu\nSetharu\n\nMale Part\nAda vaaran vaaran ma\nAllu\nSolli vechukko\nSillu\nThalapathi entry ithu\nSetharu setharu\n\nMale Part\nHeeiiii\nScene ah avan vantaana\nPodi ischool u pulaingo ellam setharu\nTheatteru therikka\nYaringu galikka\nSolatti bigiladi\nMersal arasan vaaraan\nVaaraan vaaraan\nIndhaaa vaaran\n\nMale Part\nScene uu\nSuguraa polappaan\nPeriya kai naalum\nThatti eduppan\n\nMale Part\nThottu steppa vasta\nAal centeru\nAdhagalam thaan\nEduthu keesi paatha\nKathi sharpu than\n\nFemale Part\nKaththi aana keechathilla\nNoi vettum saami thaan\nEzhai paazha vaazha vaipaan\nKeencha vazhkai thaippaan\nAnaichu nippan\nThalaivan ada isaipuyal onnu\n\nPirikkudhu\n\nMale Part\n{Eguru\nFemale : Allu sillu\nMale : Yetti\nFemale : Sidharanum}(3)\n\nMale Part\nAllu sillu\nSidharanum daa\nHei adraa adraa\nAdraa adraa\n\nChorus\nHei hei hei hei\nThak thak thak thak\nThak thak\n\nMale Part\nManusan undakkum\nElla saayam\nPanam mattum enna\nAdhu verum mayam\n\nMale Part\nEzhutha thaandi\nUththu paatha\nAdhuvm paper thaan\nVanangi santhosam\nKekkura neeyum\nThirumpi paar suththi\nAayiram kaayam\n\nMale Part\nThavicha manasil\nSirippa vidhaichaa\nManusan nee thaandaa\nPaasam kaatti pinaal vanthaa\nKaiyya anbaa korpendaa\nAduththa usura vaazha vacha\nKannil vachu kaapendaa\n\nMale Part\nHeeiiii\nScene ah avan vantaana\nPodi ischool u pulaingo ellam setharu\nTheatteru therikka\nYaringu galikka\nSolatti bigiladi\nMersal arasan vaaraan\nVaaraan vaaraan\nIndhaa vaaran\n\nMale Part\nScene uu\nSuguraa polappaan\nPeriya kai naalum\nThatti eduppan\n\nMale Part\nThottu steppa vasta\nAal centeru\nAdhagalam thaan\nEduthu keesi paatha\nKathi sharpu than\n\nMale Part\n{Eguru\nFemale : Allu sillu\nMale : Yetti\nFemale : Sidharanum}(3)\n\nMale Part\nAllu sillu\nSidharanum daa\nChorus : Hei adraa adraa\nAdraa adraa\nhei ehi hei hei\n\n ', 'Vijay', 'Samantha', 'Anirudh Ravichander', NULL, 'Anirudh Ravichander', '2020', 'Romantic');
INSERT INTO `songs` (`id`, `audioName`, `audioUrl`, `imageUrl`, `categoryId`, `createdAt`, `updatedAt`, `lyrics`, `actorName`, `heroineName`, `singerName`, `movieName`, `musicDirector`, `releaseYear`, `genre`) VALUES (399, 'Neethanae-Neethane', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783933779026-35608551.mp3', 'https://storage.googleapis.com/thirai-tv.firebasestorage.app/music_app_uploads%2F1783933781107-492790488.jpg', 55, '2026-07-13 09:09:41', '2026-07-13 15:20:42', NULL, 'Vijay', 'Samantha', 'Anirudh Ravichander', NULL, 'Anirudh Ravichander', '2020', 'Romantic');

-- --------------------------------------------------------
-- Table structure for table `users`
-- --------------------------------------------------------
DROP TABLE IF EXISTS `users`;
CREATE TABLE "users" (
  "id" int NOT NULL AUTO_INCREMENT,
  "userName" varchar(100) NOT NULL DEFAULT '',
  "userEmail" varchar(150) DEFAULT NULL,
  "userMobile" varchar(20) DEFAULT NULL,
  "userPassword" varchar(255) DEFAULT NULL,
  "userCountry" varchar(100) DEFAULT '',
  "userCountryId" varchar(10) DEFAULT '',
  "userCountryCode" varchar(10) DEFAULT '',
  "deviceID" varchar(255) DEFAULT NULL,
  "mobileType" varchar(5) DEFAULT NULL,
  "device_token" text,
  "referalCode" varchar(50) DEFAULT NULL,
  "isVerified" tinyint(1) NOT NULL DEFAULT '0',
  "userCreatedDate" datetime NOT NULL,
  "userUpdatedDate" datetime NOT NULL,
  PRIMARY KEY ("id"),
  UNIQUE KEY "userMobile" ("userMobile"),
  UNIQUE KEY "userMobile_2" ("userMobile"),
  UNIQUE KEY "userMobile_3" ("userMobile"),
  UNIQUE KEY "userMobile_4" ("userMobile"),
  UNIQUE KEY "userMobile_5" ("userMobile"),
  UNIQUE KEY "userMobile_6" ("userMobile"),
  UNIQUE KEY "userMobile_7" ("userMobile"),
  UNIQUE KEY "userMobile_8" ("userMobile"),
  UNIQUE KEY "userMobile_9" ("userMobile"),
  UNIQUE KEY "userMobile_10" ("userMobile"),
  UNIQUE KEY "userMobile_11" ("userMobile"),
  UNIQUE KEY "userMobile_12" ("userMobile"),
  UNIQUE KEY "userMobile_13" ("userMobile"),
  UNIQUE KEY "userMobile_14" ("userMobile"),
  UNIQUE KEY "userMobile_15" ("userMobile"),
  UNIQUE KEY "userMobile_16" ("userMobile"),
  UNIQUE KEY "userMobile_17" ("userMobile"),
  UNIQUE KEY "userMobile_18" ("userMobile"),
  UNIQUE KEY "userMobile_19" ("userMobile"),
  UNIQUE KEY "userMobile_20" ("userMobile"),
  UNIQUE KEY "userMobile_21" ("userMobile"),
  UNIQUE KEY "userMobile_22" ("userMobile"),
  UNIQUE KEY "userMobile_23" ("userMobile"),
  UNIQUE KEY "userMobile_24" ("userMobile"),
  UNIQUE KEY "userMobile_25" ("userMobile"),
  UNIQUE KEY "userMobile_26" ("userMobile"),
  UNIQUE KEY "userMobile_27" ("userMobile"),
  UNIQUE KEY "userMobile_28" ("userMobile"),
  UNIQUE KEY "userMobile_29" ("userMobile"),
  UNIQUE KEY "userMobile_30" ("userMobile"),
  UNIQUE KEY "userMobile_31" ("userMobile"),
  UNIQUE KEY "userMobile_32" ("userMobile"),
  UNIQUE KEY "userMobile_33" ("userMobile"),
  UNIQUE KEY "userMobile_34" ("userMobile"),
  UNIQUE KEY "userMobile_35" ("userMobile"),
  UNIQUE KEY "userMobile_36" ("userMobile"),
  UNIQUE KEY "userMobile_37" ("userMobile"),
  UNIQUE KEY "userMobile_38" ("userMobile"),
  UNIQUE KEY "userMobile_39" ("userMobile"),
  UNIQUE KEY "userMobile_40" ("userMobile"),
  UNIQUE KEY "userMobile_41" ("userMobile"),
  UNIQUE KEY "userMobile_42" ("userMobile"),
  UNIQUE KEY "userMobile_43" ("userMobile"),
  UNIQUE KEY "userMobile_44" ("userMobile"),
  UNIQUE KEY "userMobile_45" ("userMobile"),
  UNIQUE KEY "userMobile_46" ("userMobile"),
  UNIQUE KEY "userMobile_47" ("userMobile"),
  UNIQUE KEY "userMobile_48" ("userMobile"),
  UNIQUE KEY "userMobile_49" ("userMobile"),
  UNIQUE KEY "userMobile_50" ("userMobile"),
  UNIQUE KEY "userMobile_51" ("userMobile"),
  UNIQUE KEY "userMobile_52" ("userMobile"),
  UNIQUE KEY "userMobile_53" ("userMobile"),
  UNIQUE KEY "userEmail" ("userEmail"),
  UNIQUE KEY "userMobile_54" ("userMobile"),
  UNIQUE KEY "userEmail_2" ("userEmail"),
  UNIQUE KEY "userMobile_55" ("userMobile"),
  UNIQUE KEY "userEmail_3" ("userEmail"),
  UNIQUE KEY "userMobile_56" ("userMobile"),
  UNIQUE KEY "userEmail_4" ("userEmail"),
  UNIQUE KEY "userMobile_57" ("userMobile"),
  UNIQUE KEY "userEmail_5" ("userEmail"),
  UNIQUE KEY "userMobile_58" ("userMobile")
);

-- Dumping data for table `users` (7 rows)
INSERT INTO `users` (`id`, `userName`, `userEmail`, `userMobile`, `userPassword`, `userCountry`, `userCountryId`, `userCountryCode`, `deviceID`, `mobileType`, `device_token`, `referalCode`, `isVerified`, `userCreatedDate`, `userUpdatedDate`) VALUES (12, 'gokul', 'gokul@mydd.app', NULL, '$2b$10$1b.M66INT/bw7zC0iPvzD.ynmTybbPlfLiSS.p6riGuxAdA6IjGIW', '', '', '', 'a43c5951b27652d123', 'A', NULL, '', 1, '2026-07-10 12:13:51', '2026-07-10 12:13:51');
INSERT INTO `users` (`id`, `userName`, `userEmail`, `userMobile`, `userPassword`, `userCountry`, `userCountryId`, `userCountryCode`, `deviceID`, `mobileType`, `device_token`, `referalCode`, `isVerified`, `userCreatedDate`, `userUpdatedDate`) VALUES (13, 'p', 'gokulsundar4545@gmail.com', NULL, '$2b$10$F1T4Dekg80Y3J3a3.aqInuza2/qJTQSt8tq1Q5MyqBwt/5qXt5/IW', '', '', '', 'a43c5951b27652d123', 'A', NULL, '', 1, '2026-07-13 10:54:22', '2026-07-13 10:54:22');
INSERT INTO `users` (`id`, `userName`, `userEmail`, `userMobile`, `userPassword`, `userCountry`, `userCountryId`, `userCountryCode`, `deviceID`, `mobileType`, `device_token`, `referalCode`, `isVerified`, `userCreatedDate`, `userUpdatedDate`) VALUES (14, 'TestAdmin', 'test_admin_remove@example.com', '1234567890', '$2b$10$anGKQ.xKjiuiZvwpYSKTrOWnuMvif2kJpq4mEIpnCH4LJuivZcQgK', '', '', '', NULL, NULL, NULL, NULL, 0, '2026-07-13 14:00:36', '2026-07-13 14:00:36');
INSERT INTO `users` (`id`, `userName`, `userEmail`, `userMobile`, `userPassword`, `userCountry`, `userCountryId`, `userCountryCode`, `deviceID`, `mobileType`, `device_token`, `referalCode`, `isVerified`, `userCreatedDate`, `userUpdatedDate`) VALUES (15, 'Robin', 'robin@hnfuk.com', NULL, '$2b$10$sf.FbK5CDwDOaK7wsIlh.Odzg1.FTH8x4d4nel0a3FXUtW.lJ8NPa', '', '', '', 'a43c5951b27652d123', 'A', NULL, '', 1, '2026-07-14 13:24:35', '2026-07-14 13:24:35');
INSERT INTO `users` (`id`, `userName`, `userEmail`, `userMobile`, `userPassword`, `userCountry`, `userCountryId`, `userCountryCode`, `deviceID`, `mobileType`, `device_token`, `referalCode`, `isVerified`, `userCreatedDate`, `userUpdatedDate`) VALUES (16, 'Niru', 'niru@hnfuk.com', NULL, '$2b$10$uvkL2NzTfSV4ZsEhsv0r4.F93Za9XcLBVL40PL.9jOth7o4zCXc1u', '', '', '', 'a43c5951b27652d123', 'A', NULL, '', 1, '2026-07-17 13:23:14', '2026-07-17 13:23:14');
INSERT INTO `users` (`id`, `userName`, `userEmail`, `userMobile`, `userPassword`, `userCountry`, `userCountryId`, `userCountryCode`, `deviceID`, `mobileType`, `device_token`, `referalCode`, `isVerified`, `userCreatedDate`, `userUpdatedDate`) VALUES (17, 'Robin', NULL, '9944510661', NULL, '', '228', '', 'a43c5951b27652d123', 'A', NULL, '', 0, '2026-08-05 11:21:48', '2026-08-05 11:21:48');
INSERT INTO `users` (`id`, `userName`, `userEmail`, `userMobile`, `userPassword`, `userCountry`, `userCountryId`, `userCountryCode`, `deviceID`, `mobileType`, `device_token`, `referalCode`, `isVerified`, `userCreatedDate`, `userUpdatedDate`) VALUES (18, 'Robin', NULL, '7339115644', NULL, '', '228', '', 'a43c5951b27652d123', 'A', NULL, '', 0, '2026-08-05 11:22:06', '2026-08-05 11:22:06');

SET FOREIGN_KEY_CHECKS = 1;
