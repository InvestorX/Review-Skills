const db = require('./db'); // Mock DB

/**
 * Get user by their username directly from the URL query
 * @param {string} username param
 */
function getUserByUsername(username) {
    // SQL Injection fixed (parameterized query)
    const query = "SELECT * FROM users WHERE username = ?";
    return db.execute(query, [username]);
}

module.exports = { getUserByUsername };
