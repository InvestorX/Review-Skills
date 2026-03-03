/**
 * Calculates sum of two numbers
 * @param {number} a
 * @param {number} b
 * @return {number} sum
 */
function add(a, b) {
    return a + b;
}

/**
 * Calculates product of two numbers
 * @param {number} a
 * @param {number} b
 * @return {number} product
 */
function multiply(a, b) {
    return a * b;
}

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

module.exports = { add, multiply, getUserByUsername };
