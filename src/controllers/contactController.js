import pool from '../config/database.js'

export async function submit(req, res) {
  const { name, email, subject, message } = req.body

  try {
    await pool.query(
      'INSERT INTO contact_messages (name, email, subject, message) VALUES ($1, $2, $3, $4)',
      [name, email, subject || '', message]
    )

    res.status(201).json({ message: 'Message sent successfully' })
  } catch (err) {
    console.error('Contact submit error:', err)
    res.status(500).json({ error: 'Server error' })
  }
}
