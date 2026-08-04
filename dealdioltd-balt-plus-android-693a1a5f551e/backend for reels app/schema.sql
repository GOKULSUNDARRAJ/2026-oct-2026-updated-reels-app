CREATE DATABASE IF NOT EXISTS reels_app;
USE reels_app;

CREATE TABLE IF NOT EXISTS users (
    id INT AUTO_INCREMENT PRIMARY KEY,
    uid VARCHAR(255) UNIQUE NOT NULL,
    phone_number VARCHAR(50) UNIQUE,
    username VARCHAR(100),
    role ENUM('user', 'admin') DEFAULT 'user',
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

-- Insert a default admin for testing (uid will need to match the firebase user uid)
-- INSERT INTO users (uid, phone_number, username, role) VALUES ('admin_uid_here', '+1234567890', 'Admin', 'admin');
