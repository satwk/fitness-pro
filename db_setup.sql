CREATE DATABASE IF NOT EXISTS fitness_db;
USE fitness_db;
CREATE USER IF NOT EXISTS 'fitness_app'@'localhost' IDENTIFIED BY 'your_strong_password_123';
GRANT ALL PRIVILEGES ON fitness_db.* TO 'fitness_app'@'localhost';

CREATE TABLE Users (
user_id INT AUTO_INCREMENT PRIMARY KEY,
first_name VARCHAR(50) NOT NULL,
last_name VARCHAR(50) NOT NULL,
email VARCHAR(100) NOT NULL UNIQUE,
password_hash VARCHAR(255) NOT NULL,
role ENUM('member', 'trainer', 'admin') NOT NULL,
created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);
CREATE TABLE Trainers (
trainer_id INT PRIMARY KEY,
specialization VARCHAR(100),
hire_date DATE NOT NULL,
CONSTRAINT fk_trainer_user FOREIGN KEY (trainer_id) REFERENCES Users(user_id) ON DELETE CASCADE
);
CREATE TABLE Members (
member_id INT PRIMARY KEY,
join_date DATE NOT NULL,
membership_level ENUM('basic', 'premium') DEFAULT 'basic',
CONSTRAINT fk_member_user FOREIGN KEY (member_id) REFERENCES Users(user_id) ON DELETE CASCADE
);
CREATE TABLE Classes (
class_id INT AUTO_INCREMENT PRIMARY KEY,
name VARCHAR(100) NOT NULL UNIQUE,
description TEXT,
duration_minutes INT NOT NULL CHECK (duration_minutes > 0)
);
CREATE TABLE ClassSchedule (
schedule_id INT AUTO_INCREMENT PRIMARY KEY,
class_id INT NOT NULL,
trainer_id INT NOT NULL,
class_time DATETIME NOT NULL,
max_capacity INT NOT NULL CHECK (max_capacity > 0),
spots_available INT NOT NULL,
CONSTRAINT fk_schedule_class FOREIGN KEY (class_id) REFERENCES Classes(class_id),
CONSTRAINT fk_schedule_trainer FOREIGN KEY (trainer_id) REFERENCES Trainers(trainer_id),
CHECK (spots_available <= max_capacity)
);
CREATE TABLE Bookings (
booking_id INT AUTO_INCREMENT PRIMARY KEY,
member_id INT NOT NULL,
schedule_id INT NOT NULL,
booking_time TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
status ENUM('confirmed', 'cancelled') DEFAULT 'confirmed',
CONSTRAINT fk_booking_member FOREIGN KEY (member_id) REFERENCES Members(member_id),
CONSTRAINT fk_booking_schedule FOREIGN KEY (schedule_id) REFERENCES ClassSchedule(schedule_id),
UNIQUE KEY unique_booking (member_id, schedule_id)
);
CREATE TABLE WorkoutLogs (
log_id INT AUTO_INCREMENT PRIMARY KEY,
member_id INT NOT NULL,
exercise_name VARCHAR(100) NOT NULL,
sets INT NOT NULL CHECK (sets > 0),
reps INT NOT NULL CHECK (reps > 0),
weight_kg DECIMAL(5, 2) CHECK (weight_kg >= 0),
log_date DATETIME NOT NULL,
CONSTRAINT fk_log_member FOREIGN KEY (member_id) REFERENCES Members(member_id)
);

DELIMITER $$

CREATE TRIGGER after_booking_insert
AFTER INSERT ON Bookings
FOR EACH ROW

BEGIN
UPDATE ClassSchedule
SET spots_available = spots_available - 1
WHERE schedule_id = NEW.schedule_id;
END$$

CREATE TRIGGER after_booking_cancel
AFTER UPDATE ON Bookings
FOR EACH ROW

BEGIN
IF NEW.status = 'cancelled' AND OLD.status = 'confirmed' THEN
UPDATE ClassSchedule
SET spots_available = spots_available + 1
WHERE schedule_id = NEW.schedule_id;
END IF;
END$$

DELIMITER ;

-- Hash for 'pass123'
SET @pw_hash = 'scrypt:32768:8:1$5XEW8UdhOoiaUo9i$5e3107b8eb2cdfef0a786b8ec826f3f620090ce0d8a5c4433ce61f41134d7b1229fad23586f0f4baee6c12d2424999f1debdb035d14cfcb19edd752ff65ac04d';

INSERT INTO Users (first_name, last_name, email, password_hash, role) VALUES
('Rohan', 'Gupta', 'rohan@gym.com', @pw_hash, 'trainer'),
('Priya', 'Sharma', 'priya@gym.com', @pw_hash, 'trainer'),
('Vikram', 'Singh', 'vikram@gym.com', @pw_hash, 'trainer');

INSERT INTO Users (first_name, last_name, email, password_hash, role) VALUES
('Akash', 'Patel', 'akash@gym.com', @pw_hash, 'member'),
('Meera', 'Iyer', 'meera@gym.com', @pw_hash, 'member'),
('Karan', 'Kumar', 'karan@gym.com', @pw_hash, 'member'),
('Sunita', 'Reddy', 'sunita@gym.com', @pw_hash, 'member'),
('Arjun', 'Desai', 'arjun@gym.com', @pw_hash, 'member');

SET @trainer_rohan_id = (SELECT user_id FROM Users WHERE email = 'rohan@gym.com');
SET @trainer_priya_id = (SELECT user_id FROM Users WHERE email = 'priya@gym.com');
SET @trainer_vikram_id = (SELECT user_id FROM Users WHERE email = 'vikram@gym.com');
SET @member_akash_id = (SELECT user_id FROM Users WHERE email = 'akash@gym.com');
SET @member_meera_id = (SELECT user_id FROM Users WHERE email = 'meera@gym.com');
SET @member_karan_id = (SELECT user_id FROM Users WHERE email = 'karan@gym.com');
SET @member_sunita_id = (SELECT user_id FROM Users WHERE email = 'sunita@gym.com');
SET @member_arjun_id = (SELECT user_id FROM Users WHERE email = 'arjun@gym.com');

INSERT INTO Trainers (trainer_id, specialization, hire_date) VALUES
(@trainer_rohan_id, 'Strength & Conditioning', '2023-01-10'),
(@trainer_priya_id, 'Yoga & Pilates', '2023-03-15'),
(@trainer_vikram_id, 'HIIT & Crossfit', '2022-11-05');

INSERT INTO Members (member_id, join_date, membership_level) VALUES
(@member_akash_id, '2023-05-01', 'premium'),
(@member_meera_id, '2023-07-20', 'basic'),
(@member_karan_id, '2023-09-01', 'basic'),
(@member_sunita_id, '2024-01-10', 'premium'),
(@member_arjun_id, '2024-02-05', 'basic');

INSERT INTO Classes (name, description, duration_minutes) VALUES
('Morning Yoga', 'A refreshing start to your day with vinyasa flows.', 60),
('HIIT Blast', 'High-intensity interval training for maximum calorie burn.', 45),
('Strength 101', 'Focus on compound lifts: squat, bench, and deadlift.', 60),
('Evening Pilates', 'Core strengthening and muscle toning.', 50),
('Crossfit Circuit', 'A challenging mix of cardio, weights, and gymnastics.', 45);

-- We set spots_available = max_capacity. The triggers will reduce this.
INSERT INTO ClassSchedule (class_id, trainer_id, class_time, max_capacity, spots_available) VALUES
(
(SELECT class_id FROM Classes WHERE name = 'Morning Yoga'),
@trainer_priya_id,
NOW() + INTERVAL 3 DAY + INTERVAL 3 HOUR, -- 3 days from now at 9 AM (if run at 6 AM)
20, 20
),

(
(SELECT class_id FROM Classes WHERE name = 'HIIT Blast'),
@trainer_vikram_id,
NOW() + INTERVAL 3 DAY + INTERVAL 12 HOUR, -- 3 days from now at 6 PM
15, 15
),

(
(SELECT class_id FROM Classes WHERE name = 'Strength 101'),
@trainer_rohan_id,
NOW() + INTERVAL 4 DAY + INTERVAL 2 HOUR, -- 4 days from now at 8 AM
10, 10
),

(
(SELECT class_id FROM Classes WHERE name = 'Evening Pilates'),
@trainer_priya_id,
NOW() + INTERVAL 4 DAY + INTERVAL 13 HOUR, -- 4 days from now at 7 PM
18, 18
),

(
(SELECT class_id FROM Classes WHERE name = 'Crossfit Circuit'),
@trainer_vikram_id,
NOW() + INTERVAL 5 DAY + INTERVAL 3 HOUR, -- 5 days from now at 9 AM
12, 12
),

(
(SELECT class_id FROM Classes WHERE name = 'HIIT Blast'),
@trainer_vikram_id,
NOW() + INTERVAL 5 DAY + INTERVAL 12 HOUR,
1, 1
);

INSERT INTO WorkoutLogs (member_id, exercise_name, sets, reps, weight_kg, log_date) VALUES
(@member_akash_id, 'Bench Press', 4, 8, 80.0, NOW() - INTERVAL 5 DAY),
(@member_akash_id, 'Squat', 4, 6, 100.0, NOW() - INTERVAL 3 DAY),
(@member_akash_id, 'Overhead Press', 3, 8, 50.0, NOW() - INTERVAL 1 DAY),
(@member_meera_id, 'Deadlift', 3, 5, 70.0, NOW() - INTERVAL 4 DAY),
(@member_meera_id, 'Plank', 3, 1, 0, NOW() - INTERVAL 2 DAY),
(@member_karan_id, 'Bicep Curl', 3, 12, 15.0, NOW() - INTERVAL 2 DAY),
(@member_karan_id, 'Treadmill Run', 1, 20, 0, NOW() - INTERVAL 1 DAY);

-- These INSERTS will automatically fire the 'after_booking_insert'
-- trigger, which will decrement 'spots_available' in ClassSchedule.

SET @schedule_yoga = (SELECT schedule_id FROM ClassSchedule WHERE class_id = (SELECT class_id FROM Classes WHERE name = 'Morning Yoga') ORDER BY class_time ASC LIMIT 1);
SET @schedule_hiit = (SELECT schedule_id FROM ClassSchedule WHERE class_id = (SELECT class_id FROM Classes WHERE name = 'HIIT Blast') ORDER BY class_time ASC LIMIT 1);
SET @schedule_strength = (SELECT schedule_id FROM ClassSchedule WHERE class_id = (SELECT class_id FROM Classes WHERE name = 'Strength 101') ORDER BY class_time ASC LIMIT 1);

-- Akash books Strength 101
INSERT INTO Bookings (member_id, schedule_id, status) VALUES
(@member_akash_id, @schedule_strength, 'confirmed');

-- Meera and Sunita book Morning Yoga
INSERT INTO Bookings (member_id, schedule_id, status) VALUES
(@member_meera_id, @schedule_yoga, 'confirmed'),
(@member_sunita_id, @schedule_yoga, 'confirmed');

-- Karan and Arjun book the first HIIT Blast
INSERT INTO Bookings (member_id, schedule_id, status) VALUES
(@member_karan_id, @schedule_hiit, 'confirmed'),
(@member_arjun_id, @schedule_hiit, 'confirmed');

-- Meera also books Strength 101
INSERT INTO Bookings (member_id, schedule_id, status) VALUES
(@member_meera_id, @schedule_strength, 'confirmed');

USE fitness_db;
SELECT user_id, email, password_hash
FROM Users
WHERE email = 'akash@gym.com';