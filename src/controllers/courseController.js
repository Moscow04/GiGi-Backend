import pool from '../config/database.js'

export async function getAll(req, res) {
  try {
    const result = await pool.query('SELECT * FROM courses ORDER BY category, title')
    res.json({ courses: result.rows })
  } catch (err) {
    console.error('Get courses error:', err)
    res.status(500).json({ error: 'Server error' })
  }
}

export async function getOne(req, res) {
  try {
    const result = await pool.query('SELECT * FROM courses WHERE id = $1', [req.params.id])
    if (result.rows.length === 0)
      return res.status(404).json({ error: 'Course not found' })

    res.json({ course: result.rows[0] })
  } catch (err) {
    console.error('Get course error:', err)
    res.status(500).json({ error: 'Server error' })
  }
}

export async function create(req, res) {
  const { title, description, category, level, duration } = req.body

  try {
    const result = await pool.query(
      'INSERT INTO courses (title, description, category, level, duration) VALUES ($1, $2, $3, $4, $5) RETURNING *',
      [title, description, category, level, duration]
    )

    res.status(201).json({ course: result.rows[0] })
  } catch (err) {
    console.error('Create course error:', err)
    res.status(500).json({ error: 'Server error' })
  }
}
