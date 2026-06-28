import bcrypt from 'bcryptjs'
import jwt from 'jsonwebtoken'
import crypto from 'crypto'
import pool from '../config/database.js'
import { sendVerificationEmail } from '../services/email.js'

export async function register(req, res) {
  const { name, email, password } = req.body

  try {
    const existing = await pool.query('SELECT id FROM users WHERE email = $1', [email])
    if (existing.rows.length > 0)
      return res.status(400).json({ error: 'Email already registered' })

    const hashed = await bcrypt.hash(password, 10)
    const verificationToken = crypto.randomBytes(32).toString('hex')
    const tokenExpires = new Date(Date.now() + 24 * 60 * 60 * 1000)

    const result = await pool.query(
      `INSERT INTO users (name, email, password, verification_token, verification_token_expires)
       VALUES ($1, $2, $3, $4, $5) RETURNING id, name, email, created_at`,
      [name, email, hashed, verificationToken, tokenExpires]
    )

    const user = result.rows[0]

    try {
      await sendVerificationEmail(email, name, verificationToken)
    } catch (emailErr) {
      console.error('Failed to send verification email:', emailErr.message)
    }

    res.status(201).json({
      user,
      message: 'Account created. Please check your email to verify your account.',
    })
  } catch (err) {
    console.error('Register error:', err)
    res.status(500).json({ error: 'Server error' })
  }
}

export async function verifyEmail(req, res) {
  const { token } = req.params

  try {
    const result = await pool.query(
      `SELECT id FROM users
       WHERE verification_token = $1
       AND verification_token_expires > NOW()
       AND verified = FALSE`,
      [token]
    )

    if (result.rows.length === 0)
      return res.status(400).json({ error: 'Invalid or expired verification token' })

    await pool.query(
      `UPDATE users SET verified = TRUE, verification_token = NULL, verification_token_expires = NULL
       WHERE id = $1`,
      [result.rows[0].id]
    )

    res.json({ message: 'Email verified successfully. You can now log in.' })
  } catch (err) {
    console.error('Verify email error:', err)
    res.status(500).json({ error: 'Server error' })
  }
}

export async function login(req, res) {
  const { email, password } = req.body

  try {
    const result = await pool.query('SELECT * FROM users WHERE email = $1', [email])
    if (result.rows.length === 0)
      return res.status(400).json({ error: 'Invalid email or password' })

    const user = result.rows[0]
    const valid = await bcrypt.compare(password, user.password)
    if (!valid)
      return res.status(400).json({ error: 'Invalid email or password' })

    if (!user.verified)
      return res.status(403).json({ error: 'Please verify your email before logging in' })

    const token = jwt.sign(
      { id: user.id, name: user.name, email: user.email },
      process.env.JWT_SECRET,
      { expiresIn: process.env.JWT_EXPIRES_IN }
    )

    res.json({
      user: { id: user.id, name: user.name, email: user.email, created_at: user.created_at },
      token,
    })
  } catch (err) {
    console.error('Login error:', err)
    res.status(500).json({ error: 'Server error' })
  }
}

export async function getMe(req, res) {
  try {
    const result = await pool.query(
      'SELECT id, name, email, verified, created_at FROM users WHERE id = $1',
      [req.user.id]
    )
    if (result.rows.length === 0)
      return res.status(404).json({ error: 'User not found' })

    res.json({ user: result.rows[0] })
  } catch (err) {
    console.error('GetMe error:', err)
    res.status(500).json({ error: 'Server error' })
  }
}

export async function resendVerification(req, res) {
  const { email } = req.body

  try {
    const result = await pool.query(
      'SELECT id, name, verified FROM users WHERE email = $1',
      [email]
    )

    if (result.rows.length === 0)
      return res.status(404).json({ error: 'User not found' })

    const user = result.rows[0]

    if (user.verified)
      return res.status(400).json({ error: 'Email is already verified' })

    const verificationToken = crypto.randomBytes(32).toString('hex')
    const tokenExpires = new Date(Date.now() + 24 * 60 * 60 * 1000)

    await pool.query(
      `UPDATE users SET verification_token = $1, verification_token_expires = $2 WHERE id = $3`,
      [verificationToken, tokenExpires, user.id]
    )

    try {
      await sendVerificationEmail(email, user.name, verificationToken)
    } catch (emailErr) {
      console.error('Failed to send verification email:', emailErr.message)
    }

    res.json({ message: 'Verification email sent. Please check your inbox.' })
  } catch (err) {
    console.error('Resend verification error:', err)
    res.status(500).json({ error: 'Server error' })
  }
}
