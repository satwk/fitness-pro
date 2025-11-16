import mysql.connector
from flask import Flask, render_template, request, redirect, url_for, flash, session, g
# New imports for password hashing
from werkzeug.security import generate_password_hash, check_password_hash

app = Flask(__name__)
app.secret_key = 'your_project_secret_key' # Keep this secret!

db_config = {
    'user': 'fitness_app',
    'password': 'your_strong_password_123', # Make sure this matches db_setup.sql
    'host': 'localhost',
    'database': 'fitness_db',
    'autocommit': False # We will manage transactions manually
}


def get_db_connection():
    """Gets a new database connection for the current request."""
    if 'db' not in g:
        g.db = mysql.connector.connect(**db_config)
        g.cursor = g.db.cursor(dictionary=True) # Use dictionary cursor
    return g.db, g.cursor

@app.teardown_appcontext
def close_db_connection(exception):
    """Closes the database connection at the end of the request."""
    db = g.pop('db', None)
    if db is not None:
        db.close()


@app.route('/register', methods=['GET', 'POST'])
def register():
    """Handles new member registration."""
    if request.method == 'POST':
        # Get form data
        first_name = request.form['first_name']
        last_name = request.form['last_name']
        email = request.form['email']
        password = request.form['password']

        # Securely hash the password
        password_hash = generate_password_hash(password)
        
        conn, cursor = get_db_connection()
        try:
            # This ensures both inserts succeed or fail together.
            conn.start_transaction()
            
            # 1. Insert into base Users table
            cursor.execute(
                "INSERT INTO Users (first_name, last_name, email, password_hash, role) VALUES (%s, %s, %s, %s, 'member')",
                (first_name, last_name, email, password_hash)
            )
            
            # Get the new user_id that was just created
            new_user_id = cursor.lastrowid
            
            cursor.execute(
                "INSERT INTO Members (member_id, join_date) VALUES (%s, NOW())",
                (new_user_id,)
            )
            
            conn.commit() 
            flash('Registration successful! Please log in.', 'success')
            return redirect(url_for('login'))

        except mysql.connector.Error as err:
            conn.rollback() 
            if err.errno == 1062: # Duplicate entry (for UNIQUE email)
                flash('Email address already in use.', 'danger')
            else:
                flash(f'An error occurred: {err.msg}', 'danger')
            return redirect(url_for('register'))

    return render_template('register.html')


@app.route('/login', methods=['GET', 'POST'])
def login():
    """Handles member login."""
    if request.method == 'POST':
        email = request.form['email']
        password = request.form['password']
        
        conn, cursor = get_db_connection()
        
        # Find the user by their unique email
        cursor.execute("SELECT * FROM Users WHERE email = %s", (email,))
        user = cursor.fetchone()

        # Check if user exists and password hash matches
        if user and check_password_hash(user['password_hash'], password):
            
            # If they are a 'member', get their member details
            if user['role'] == 'member':
                # We fetch from Members table using the user_id
                cursor.execute("SELECT * FROM Members WHERE member_id = %s", (user['user_id'],))
                member = cursor.fetchone()
                
                if member:
                    session['member_id'] = member['member_id']
                    session['first_name'] = user['first_name']
                    flash(f"Welcome back, {session['first_name']}!", 'success')
                    return redirect(url_for('view_schedule'))
                else:
                    flash('User is not a valid member.', 'danger')
            else:
                flash('Login successful, but this portal is for members.', 'info')
                
        else:
            flash('Login failed. Check your email and/or password.', 'danger')

    return render_template('login.html')


@app.route('/logout')
def logout():
    """Clears the session to log the user out."""
    session.clear()
    flash('You have been logged out.', 'info')
    return redirect(url_for('view_schedule'))


@app.route('/')
@app.route('/schedule')
def view_schedule():
    """Displays the upcoming class schedule."""
    conn, cursor = get_db_connection()
    
    query = """
    SELECT
        cs.schedule_id, 
        c.name, 
        cs.class_time,
        CONCAT(u.first_name, ' ', u.last_name) AS trainer_name,
        cs.spots_available
    FROM ClassSchedule cs
    JOIN Classes c ON cs.class_id = c.class_id
    JOIN Users u ON cs.trainer_id = u.user_id
    WHERE cs.class_time > NOW() AND cs.spots_available > 0
    ORDER BY cs.class_time;
    """
    cursor.execute(query)
    classes = cursor.fetchall()
    return render_template('schedule.html', classes=classes)


@app.route('/book/<int:schedule_id>', methods=['POST'])
def book_class(schedule_id):
    """Handles a member booking a class."""
    if 'member_id' not in session:
        flash('You must be logged in to book!', 'danger')
        return redirect(url_for('login'))
        
    member_id = session['member_id']
    conn, cursor = get_db_connection()

    try:
        # This locks the row in ClassSchedule to prevent a race condition
        # where two people book the last spot at the same time.
        conn.start_transaction()
        
        # Lock the row and check spots
        cursor.execute("SELECT spots_available FROM ClassSchedule WHERE schedule_id = %s FOR UPDATE", (schedule_id,))
        spots_result = cursor.fetchone()
        
        if spots_result and spots_result['spots_available'] > 0:
            # If spots are available, create the booking
            cursor.execute("INSERT INTO Bookings (member_id, schedule_id, status) VALUES (%s, %s, 'confirmed')", (member_id, schedule_id))
            
            # The database TRIGGER 'after_booking_insert' will automatically
            # decrement 'spots_available' in ClassSchedule.
            
            conn.commit() 
            flash('Booking successful!', 'success')
        else:
            # No spots were available, or class doesn't exist
            conn.rollback() 
            flash('Booking failed: Class is full or no longer available.', 'danger')
            
    except mysql.connector.Error as err:
        conn.rollback()
        if err.errno == 1062: # Duplicate entry
            flash('Booking failed: You have already booked this class.', 'danger')
        else:
            flash(f'An error occurred: {err.msg}', 'danger')

    return redirect(url_for('view_schedule'))


@app.route('/progress', methods=['GET', 'POST'])
def view_progress():
    """Displays progress logs and allows new log submission."""
    if 'member_id' not in session:
        flash('You must be logged in to view progress.', 'danger')
        return redirect(url_for('login'))

    member_id = session['member_id']
    conn, cursor = get_db_connection()

    if request.method == 'POST':
        try:
            # Get data and cast to correct types
            exercise_name = request.form['exercise_name']
            sets = int(request.form['sets'])
            reps = int(request.form['reps'])
            weight_kg = float(request.form['weight_kg'])

            # The database CHECK constraints will also validate
            # (sets > 0, reps > 0, weight_kg >= 0)
            
            insert_query = """
            INSERT INTO WorkoutLogs (member_id, exercise_name, sets, reps, weight_kg, log_date)
            VALUES (%s, %s, %s, %s, %s, NOW())
            """
            cursor.execute(insert_query, (
                member_id, exercise_name, sets, reps, weight_kg
            ))
            conn.commit()
            flash('Workout logged!', 'success')
        
        except (mysql.connector.Error, ValueError) as err:
            # Catch bad form data (e.g., "abc" for sets) or DB errors
            conn.rollback()
            flash(f'Log failed: Invalid data. {err}', 'danger')

    # Fetch all existing logs for this member
    cursor.execute("SELECT * FROM WorkoutLogs WHERE member_id = %s ORDER BY log_date DESC", (member_id,))
    logs = cursor.fetchall()
    
    return render_template('progress.html', logs=logs)

if __name__ == '__main__':
    app.run(debug=True) # Debug=True shows errors in the browser